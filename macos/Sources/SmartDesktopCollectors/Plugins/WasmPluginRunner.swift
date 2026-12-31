// 在进程内基于 WasmKit 0.5.1 与 WASI 最小权限白名单安全调度 wasm32-wasip1 Reactor 插件。
import Foundation
import OSLog
import SmartDesktopCore
@_spi(Fuzzing) import WasmKit
import WasmKitWASI

/// 封装绑定于单一串行执行线程的 WasmKit 引擎、存储、WASI 桥接与 Reactor 导出函数句柄。
final class WasmPluginRuntimeHandle {
    let engine: Engine
    let store: Store
    let wasi: WASIBridgeToHost
    let instance: Instance
    let memory: Memory
    let allocFn: Function
    let deallocFn: Function
    let freeOutputFn: Function
    let stepFn: Function

    /// 使用完成实例化并校验齐备的 WasmKit 组件初始化运行时句柄。
    init(
        engine: Engine,
        store: Store,
        wasi: WASIBridgeToHost,
        instance: Instance,
        memory: Memory,
        allocFn: Function,
        deallocFn: Function,
        freeOutputFn: Function,
        stepFn: Function
    ) {
        self.engine = engine
        self.store = store
        self.wasi = wasi
        self.instance = instance
        self.memory = memory
        self.allocFn = allocFn
        self.deallocFn = deallocFn
        self.freeOutputFn = freeOutputFn
        self.stepFn = stepFn
    }

    /// 安全关闭关联的 WASI 预打开目录与文件描述符。
    func closeWASI() {
        try? wasi.close()
    }
}

/// 隔离单个运行中 WASM 沙箱插件的 Reactor 单步执行、周期采样、双向命令与资源熔断回收。
public final class WasmPluginRunner: PluginExecutingRunner, @unchecked Sendable {
    public let pluginId: String
    public let generation: UInt64
    public let startedAtMs: Int64

    let wasmURL: URL
    let allowedTopics: Set<String>
    let sandboxConfiguration: WasmSandboxConfiguration
    let homeDirectoryPath: String
    let clock: any ClockProtocol
    let onSignal: @Sendable (PluginSignalData) -> Void
    let onFrame: (@Sendable (PluginInboundFrame) -> Void)?
    let onDropWarning: (@Sendable (String) -> Void)?
    let onExit: @Sendable (UInt64, Int32, String?, Bool) -> Void
    let logger = AppLogger.logger(for: .collectors)

    let executionQueue: DispatchQueue
    let lock = NSLock()
    var runtimeHandle: WasmPluginRuntimeHandle?
    var currentIntervalMs: Int
    var topicRateLimiters: [String: PluginSignalRateLimiter] = [:]
    var dropWarningLimiter = PluginDropWarningRateLimiter()
    var isRunningState = false
    var v2ReadyState = false
    var stoppedIntentionally = false
    var exitEmitted = false
    var inFlightCommandCount = 0
    var tickTimer: DispatchSourceTimer?

    /// 返回当前 WASM 插件实例是否已完成 v2 ready 握手并可接受双向交互命令。
    public var isV2Ready: Bool {
        lock.withLock { v2ReadyState }
    }

    /// 使用插件标识、代际号、启动时间戳、WASM 产物路径、沙箱配额与事件回调初始化运行器。
    public init(
        pluginId: String,
        generation: UInt64,
        startedAtMs: Int64,
        wasmURL: URL,
        allowedTopics: Set<String>,
        intervalMs: Int,
        sandboxConfiguration: WasmSandboxConfiguration = WasmSandboxConfiguration(),
        homeDirectoryPath: String = FileManager.default.homeDirectoryForCurrentUser.path,
        clock: any ClockProtocol = SystemClock(),
        onSignal: @escaping @Sendable (PluginSignalData) -> Void,
        onFrame: (@Sendable (PluginInboundFrame) -> Void)? = nil,
        onDropWarning: (@Sendable (String) -> Void)? = nil,
        onExit: @escaping @Sendable (UInt64, Int32, String?, Bool) -> Void
    ) {
        self.pluginId = pluginId
        self.generation = generation
        self.startedAtMs = startedAtMs
        self.wasmURL = wasmURL
        self.allowedTopics = allowedTopics
        currentIntervalMs = max(CoreConstants.pluginMinIntervalMs, intervalMs)
        self.sandboxConfiguration = sandboxConfiguration
        self.homeDirectoryPath = homeDirectoryPath
        self.clock = clock
        self.onSignal = onSignal
        self.onFrame = onFrame
        self.onDropWarning = onDropWarning
        self.onExit = onExit
        executionQueue = DispatchQueue(
            label: "\(CollectorsConstants.wasmRunnerQueueLabelPrefix)\(pluginId).\(generation)"
        )
    }

    /// 确保对象释放时关闭尚未释放的 WASI 桥接句柄并取消定时器。
    deinit {
        tickTimer?.cancel()
        runtimeHandle?.closeWASI()
    }

    /// 读取 .wasm 字节码并在专有串行线程上实例化受内存、Fuel 与 WASI 约束的 Reactor 模块。
    public func start() throws {
        let wasmBytes = try Array(Data(contentsOf: wasmURL))
        let handle = try executionQueue.sync {
            try instantiateSandboxHandle(wasmBytes: wasmBytes)
        }
        lock.withLock {
            runtimeHandle = handle
            isRunningState = true
            v2ReadyState = false
            stoppedIntentionally = false
            exitEmitted = false
            inFlightCommandCount = 0
            topicRateLimiters.removeAll(keepingCapacity: false)
            dropWarningLimiter = PluginDropWarningRateLimiter()
        }
    }

    /// 将出站 v2 控制帧编码并异步投递至专有串行队列驱动一次 sd_wasm_step 执行。
    @discardableResult
    public func sendFrame(_ frame: PluginOutboundFrame) -> Bool {
        guard let lineData = try? frame.encodeNDJSONLine() else {
            return false
        }
        let running = lock.withLock { isRunningState }
        guard running else {
            return false
        }
        executionQueue.async { [weak self] in
            self?.runBackgroundStep(lineData: lineData)
        }
        return true
    }

    /// 在 8 并发上限与毫秒级 Epoch 超时保护下向已就绪的 WASM 插件派发双向指令并返回结果。
    public func sendCommand(
        command: String,
        params: JSONObject,
        timeoutMs: Int
    ) async throws -> (data: JSONObject, durationMs: Int) {
        let clampedTimeoutMs = max(
            CollectorsConstants.pluginCommandTimeoutMinMs,
            min(timeoutMs, CollectorsConstants.pluginCommandTimeoutMaxMs)
        )
        try reserveCommandSlot()
        let reqId = UUID().uuidString
        let startedAtMs = clock.nowTimestampMs()
        let frame = PluginOutboundFrame.command(
            reqId: reqId,
            command: command,
            params: params,
            timeoutMs: clampedTimeoutMs,
            ts: startedAtMs
        )
        guard let lineData = try? frame.encodeNDJSONLine() else {
            releaseCommandSlot()
            throw SmartDesktopError.pluginCommandFailed("Failed encoding WASM command frame")
        }
        return try await dispatchCommandStep(
            reqId: reqId,
            lineData: lineData,
            startedAtMs: startedAtMs,
            timeoutMs: clampedTimeoutMs
        )
    }

    /// 更新周期采样间隔并向已就绪的 WASM 插件热推送 config.updated 控制帧。
    @discardableResult
    public func sendConfigUpdate(config: JSONObject, intervalMs: Int?) -> Bool {
        let shouldReschedule: Bool = lock.withLock {
            guard isRunningState, v2ReadyState else {
                return false
            }
            if let intervalMs {
                currentIntervalMs = max(CoreConstants.pluginMinIntervalMs, intervalMs)
                return true
            }
            return false
        }
        guard isV2Ready else {
            return false
        }
        if shouldReschedule {
            restartTickTimer()
        }
        return sendFrame(.configUpdated(config: config, intervalMs: intervalMs))
    }

    /// 停止周期采样、下发末次 shutdown 帧刷盘并彻底关闭 WASI 句柄与释放全部沙箱内存。
    public func stopGracefully(reason: String = CollectorsConstants.pluginShutdownReasonDisabled) async {
        cancelTickTimer()
        let shouldRunShutdown: Bool = lock.withLock {
            let wasRunning = isRunningState
            stoppedIntentionally = true
            isRunningState = false
            v2ReadyState = false
            return wasRunning
        }
        let shutdownLine = try? PluginOutboundFrame.shutdown(reason: reason).encodeNDJSONLine()
        await withCheckedContinuation { continuation in
            executionQueue.async { [weak self] in
                self?.performShutdownOnExecutionQueue(
                    shouldRunShutdown: shouldRunShutdown,
                    shutdownLine: shutdownLine
                )
                continuation.resume()
            }
        }
    }

    /// 在锁保护下校验运行与就绪状态并登记在途并发命令计数。
    private func reserveCommandSlot() throws {
        let rejectError: SmartDesktopError? = lock.withLock {
            guard isRunningState, v2ReadyState else {
                return .pluginNotRunning("Plugin '\(pluginId)' is not running or not v2 ready")
            }
            guard inFlightCommandCount < CollectorsConstants.pluginMaxConcurrentCommands else {
                return .pluginCommandFailed(CollectorsConstants.pluginCommandBusyErrorCode)
            }
            inFlightCommandCount += 1
            return nil
        }
        if let rejectError {
            throw rejectError
        }
    }

    /// 递减在途并发命令计数并防止下溢。
    func releaseCommandSlot() {
        lock.withLock {
            inFlightCommandCount = max(0, inFlightCommandCount - 1)
        }
    }
}
