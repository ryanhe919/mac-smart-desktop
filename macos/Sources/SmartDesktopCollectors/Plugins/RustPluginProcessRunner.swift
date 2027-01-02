// 管理单个已批准 Rust 插件子进程的清洗环境启动、双向 v2/v1 NDJSON 边界解析、按主题限流与优雅终止。
import Foundation
import OSLog
import SmartDesktopCore

/// 为单个插件主题流提供基于令牌桶算法的最小推送间隔限流器。
struct PluginSignalRateLimiter {
    private let minIntervalSeconds: Double
    private let capacity: Double
    private var tokens: Double
    private var lastRefillTime: TimeInterval

    /// 按名义采样间隔（下限 500ms）与初始时间戳构造令牌桶限流器。
    init(intervalMs: Int, nowSeconds: TimeInterval) {
        let clampedMs = max(CoreConstants.pluginMinIntervalMs, intervalMs)
        minIntervalSeconds = Double(clampedMs) / CoreConstants.millisecondsPerSecond
        capacity = CollectorsConstants.pluginTokenBucketBurst
        tokens = capacity
        lastRefillTime = nowSeconds
    }

    /// 在当前时刻尝试消耗一个令牌，返回是否允许透传当前信号帧。
    mutating func allow(at nowSeconds: TimeInterval) -> Bool {
        let elapsed = max(0, nowSeconds - lastRefillTime)
        lastRefillTime = nowSeconds
        tokens = min(capacity, tokens + elapsed / minIntervalSeconds)
        guard tokens >= 1.0 else {
            return false
        }
        tokens -= 1.0
        return true
    }
}

/// 隔离单个运行中 Rust 插件子进程的双向管道读写、丢帧告警限流与安全进程回收。
final class RustPluginProcessRunner: PluginExecutingRunner, @unchecked Sendable {
    let pluginId: String
    let generation: UInt64
    let startedAtMs: Int64

    private let binaryURL: URL
    private let workingDirectory: URL
    private let allowedTopics: Set<String>
    private let intervalMs: Int
    private let homeDirectoryPath: String
    let clock: any ClockProtocol
    let heartbeatIntervalSeconds: TimeInterval
    private let onSignal: @Sendable (PluginSignalData) -> Void
    private let onFrame: (@Sendable (PluginInboundFrame) -> Void)?
    private let onDropWarning: (@Sendable (String) -> Void)?
    let onHeartbeatStall: (@Sendable (UInt64, Int) -> Void)?
    private let onExit: @Sendable (UInt64, Int32, String?, Bool) -> Void
    let logger = AppLogger.logger(for: .collectors)

    let lock = NSLock()
    let stdoutIOLock = NSLock()
    let stderrIOLock = NSLock()
    var stdoutDrained = false
    var stderrDrained = false
    var process: Process?
    private var stdinPipe: Pipe?
    private var stdoutPipe: Pipe?
    private var stderrPipe: Pipe?
    private var stdoutBuffer = Data()
    private var discardingOversizedLine = false
    private var stderrTail = ""
    private var topicRateLimiters: [String: PluginSignalRateLimiter] = [:]
    private var dropWarningLimiter = PluginDropWarningRateLimiter()
    private var stoppedIntentionally = false
    var v2ReadyState = false
    var pendingCommands: [String: PendingCommandEntry] = [:]
    var heartbeatTask: Task<Void, Never>?
    var heartbeatSeq: Int64 = 0
    var lastAckedPongSeq: Int64 = 0
    var missedPongCount = 0

    /// 返回当前插件子进程是否已完成 v2 ready 握手并可接受双向交互命令。
    var isV2Ready: Bool {
        lock.withLock { v2ReadyState }
    }

    /// 使用插件标识、代际号、启动时间戳、产物路径、允许主题、时钟、心跳参数与回调初始化进程运行器。
    init(
        pluginId: String,
        generation: UInt64,
        startedAtMs: Int64,
        binaryURL: URL,
        workingDirectory: URL,
        allowedTopics: Set<String>,
        intervalMs: Int,
        homeDirectoryPath: String = FileManager.default.homeDirectoryForCurrentUser.path,
        clock: any ClockProtocol = SystemClock(),
        heartbeatIntervalSeconds: TimeInterval = CollectorsConstants.pluginHeartbeatIntervalSeconds,
        onSignal: @escaping @Sendable (PluginSignalData) -> Void,
        onFrame: (@Sendable (PluginInboundFrame) -> Void)? = nil,
        onDropWarning: (@Sendable (String) -> Void)? = nil,
        onHeartbeatStall: (@Sendable (UInt64, Int) -> Void)? = nil,
        onExit: @escaping @Sendable (UInt64, Int32, String?, Bool) -> Void
    ) {
        self.pluginId = pluginId
        self.generation = generation
        self.startedAtMs = startedAtMs
        self.binaryURL = binaryURL
        self.workingDirectory = workingDirectory
        self.allowedTopics = allowedTopics
        self.intervalMs = intervalMs
        self.homeDirectoryPath = homeDirectoryPath
        self.clock = clock
        self.heartbeatIntervalSeconds = heartbeatIntervalSeconds
        self.onSignal = onSignal
        self.onFrame = onFrame
        self.onDropWarning = onDropWarning
        self.onHeartbeatStall = onHeartbeatStall
        self.onExit = onExit
    }

    /// 使用清洗白名单环境直接拉起插件二进制并挂载非阻塞双向管道读取回调。
    func start() throws {
        let configured = makeConfiguredProcess()
        stdoutIOLock.withLock { stdoutDrained = false }
        stderrIOLock.withLock { stderrDrained = false }
        lock.withLock {
            process = configured.process
            stdinPipe = configured.stdinPipe
            stdoutPipe = configured.stdoutPipe
            stderrPipe = configured.stderrPipe
            stoppedIntentionally = false
            stdoutBuffer.removeAll(keepingCapacity: false)
            discardingOversizedLine = false
            stderrTail = ""
            topicRateLimiters.removeAll(keepingCapacity: false)
            dropWarningLimiter = PluginDropWarningRateLimiter()
            v2ReadyState = false
            heartbeatSeq = 0
            lastAckedPongSeq = 0
            missedPongCount = 0
        }
        attachProcessHandlers(
            process: configured.process,
            stdoutPipe: configured.stdoutPipe,
            stderrPipe: configured.stderrPipe
        )
        do {
            try configured.process.run()
            try? configured.stdoutPipe.fileHandleForWriting.close()
            try? configured.stderrPipe.fileHandleForWriting.close()
        } catch {
            clearHandlesOnLaunchFailure(configured)
            throw error
        }
    }

    /// 向运行中插件子进程 stdin 发送单条 v2 NDJSON 帧，管道关闭或失败时安全返回 false。
    @discardableResult
    func sendFrame(_ frame: PluginOutboundFrame) -> Bool {
        guard let lineData = try? frame.encodeNDJSONLine() else {
            return false
        }
        let writer: FileHandle? = lock.withLock {
            guard process?.isRunning == true else {
                return nil
            }
            return stdinPipe?.fileHandleForWriting
        }
        guard let writer else {
            return false
        }
        do {
            try writer.write(contentsOf: lineData)
            return true
        } catch {
            return false
        }
    }

    /// 先通过 stdin 发送 v2 shutdown 帧等待最多 1s 刷盘，同时清理挂起命令与心跳并按 SIGTERM → SIGKILL 优雅终止子进程。
    func stopGracefully(reason: String = CollectorsConstants.pluginShutdownReasonDisabled) async {
        stopHeartbeat()
        failAllPendingCommands(reason: "Plugin '\(pluginId)' stopped (\(reason))")
        _ = sendFrame(.shutdown(reason: reason))
        let target: Process? = lock.withLock {
            stoppedIntentionally = true
            v2ReadyState = false
            try? stdinPipe?.fileHandleForWriting.close()
            stdinPipe = nil
            return process
        }
        guard let target, target.isRunning else {
            detachReadHandlers()
            return
        }
        await waitForProcessExit(target, timeoutSeconds: CollectorsConstants.pluginShutdownFlushSeconds)
        detachReadHandlers()
        guard target.isRunning else {
            return
        }
        target.terminate()
        await waitForProcessExit(target, timeoutSeconds: CollectorsConstants.pluginShutdownGraceSeconds)
        if target.isRunning {
            let pid = target.processIdentifier
            if pid > 0 {
                _ = kill(pid, SIGKILL)
            }
        }
    }

    /// 解除标准输出与标准错误管道的非阻塞可读监听回调。
    private func detachReadHandlers() {
        let handles: (stdout: FileHandle?, stderr: FileHandle?) = lock.withLock {
            (stdoutPipe?.fileHandleForReading, stderrPipe?.fileHandleForReading)
        }
        stdoutIOLock.withLock {
            handles.stdout?.readabilityHandler = nil
        }
        stderrIOLock.withLock {
            handles.stderr?.readabilityHandler = nil
        }
    }

    /// 短轮询等待子进程在指定时间窗内退出。
    private func waitForProcessExit(_ target: Process, timeoutSeconds: TimeInterval) async {
        let deadline = Date().addingTimeInterval(timeoutSeconds)
        while target.isRunning, Date() < deadline {
            try? await Task.sleep(nanoseconds: CollectorsConstants.pluginShutdownPollIntervalMs * 1_000_000)
        }
    }

    /// 构造配置好二进制路径、工作目录、白名单清洗环境与双向标准管道的子进程对象。
    private func makeConfiguredProcess() -> (process: Process, stdinPipe: Pipe, stdoutPipe: Pipe, stderrPipe: Pipe) {
        let proc = Process()
        let inPipe = Pipe()
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.executableURL = binaryURL
        proc.arguments = []
        proc.currentDirectoryURL = workingDirectory
        proc.environment = PluginEnvironmentSanitizer.sanitizedEnvironment(pluginId: pluginId)
        proc.standardInput = inPipe
        proc.standardOutput = outPipe
        proc.standardError = errPipe
        return (proc, inPipe, outPipe, errPipe)
    }

    /// 启动失败时清理管道句柄与进程引用。
    private func clearHandlesOnLaunchFailure(
        _ configured: (process: Process, stdinPipe: Pipe, stdoutPipe: Pipe, stderrPipe: Pipe)
    ) {
        configured.stdoutPipe.fileHandleForReading.readabilityHandler = nil
        configured.stderrPipe.fileHandleForReading.readabilityHandler = nil
        configured.process.terminationHandler = nil
        try? configured.stdinPipe.fileHandleForWriting.close()
        lock.withLock {
            process = nil
            stdinPipe = nil
            stdoutPipe = nil
            stderrPipe = nil
        }
    }

    /// 为插件子进程绑定 stdout/stderr 非阻塞管道读取与退出回调。
    private func attachProcessHandlers(process proc: Process, stdoutPipe outPipe: Pipe, stderrPipe errPipe: Pipe) {
        outPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            self?.drainAvailableStdout(from: handle)
        }
        errPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            self?.drainAvailableStderr(from: handle)
        }
        proc.terminationHandler = { [weak self] terminated in
            self?.handleTermination(exitCode: terminated.terminationStatus)
        }
    }

    /// 逐块切分 stdout NDJSON 行并在超 64KB 时丢弃整行且按限流记录告警日志。
    func ingestStdoutChunk(_ chunk: Data) {
        let extraction = lock.withLock { () -> (lines: [Data], droppedOversized: Bool) in
            var lines: [Data] = []
            var dropped = false
            for byte in chunk {
                if byte == CollectorsConstants.pluginNewlineByte {
                    if !discardingOversizedLine, !stdoutBuffer.isEmpty {
                        lines.append(stdoutBuffer)
                    }
                    stdoutBuffer.removeAll(keepingCapacity: true)
                    discardingOversizedLine = false
                } else if !discardingOversizedLine {
                    if stdoutBuffer.count < CollectorsConstants.pluginMaxNDJSONLineBytes {
                        if byte != CollectorsConstants.pluginCarriageReturnByte {
                            stdoutBuffer.append(byte)
                        }
                    } else {
                        discardingOversizedLine = true
                        stdoutBuffer.removeAll(keepingCapacity: false)
                        dropped = true
                    }
                }
            }
            return (lines, dropped)
        }
        if extraction.droppedOversized {
            emitRateLimitedDropWarning("Dropped oversized NDJSON frame (>64KB)")
        }
        for line in extraction.lines {
            processValidatedLine(line)
        }
    }

    /// 在单一信任边界校验解析 v2/v1 NDJSON 帧，信号帧走按主题令牌桶限流，控制帧直通旁路。
    private func processValidatedLine(_ lineData: Data) {
        guard let inbound = PluginNDJSONBoundaryParser.parseInboundFrame(
            lineData,
            pluginId: pluginId,
            allowedTopics: allowedTopics
        ) else {
            let preview = String(data: lineData.prefix(120), encoding: .utf8) ?? "<binary>"
            emitRateLimitedDropWarning("Dropped malformed or unauthorized NDJSON frame: \(preview)")
            return
        }
        switch inbound {
        case let .signal(frame):
            let nowSeconds = Date().timeIntervalSince1970
            let allowed = lock.withLock { () -> Bool in
                var limiter = topicRateLimiters[frame.topic]
                    ?? PluginSignalRateLimiter(intervalMs: intervalMs, nowSeconds: nowSeconds)
                let pass = limiter.allow(at: nowSeconds)
                topicRateLimiters[frame.topic] = limiter
                return pass
            }
            if allowed {
                onSignal(frame)
            }
        case .ready:
            markV2ReadyAndStartHeartbeat()
            onFrame?(inbound)
        case let .response(reqId, ok, data, errorCode, errorMessage):
            completePendingCommand(
                reqId: reqId,
                ok: ok,
                data: data,
                errorCode: errorCode,
                errorMessage: errorMessage
            )
            onFrame?(inbound)
        case let .pong(seq, _):
            recordPong(seq: seq)
            onFrame?(inbound)
        case .kvSet, .kvDelete, .log:
            onFrame?(inbound)
        }
    }

    /// 在每分钟最多三条的限流保护下同时向 AppLogger 与插件运行日志输出丢帧告警。
    private func emitRateLimitedDropWarning(_ message: String) {
        PluginRunnerSupport.emitRateLimitedDropWarning(
            pluginId: pluginId,
            label: CollectorsConstants.pluginNativeLogLabel,
            message: message,
            logger: logger,
            onDropWarning: onDropWarning
        ) { nowSeconds in
            lock.withLock { dropWarningLimiter.allow(at: nowSeconds) }
        }
    }

    /// 追加并截断保留最近 500 字符脱敏标准错误摘要供诊断与熔断展示。
    func ingestStderrChunk(_ chunk: Data) {
        guard let text = String(data: chunk, encoding: .utf8), !text.isEmpty else {
            return
        }
        lock.withLock {
            let combined = stderrTail + text
            if combined.count > CoreConstants.pluginMaxLastErrorLength {
                stderrTail = String(combined.suffix(CoreConstants.pluginMaxLastErrorLength))
            } else {
                stderrTail = combined
            }
        }
    }

    /// 退出前先同步排空 stdout/stderr 残留数据，再清理心跳与在途续体并携带代际号上报退出状态。
    private func handleTermination(exitCode: Int32) {
        stopHeartbeat()
        let handles: (stdout: FileHandle?, stderr: FileHandle?) = lock.withLock {
            (stdoutPipe?.fileHandleForReading, stderrPipe?.fileHandleForReading)
        }
        if let stdoutHandle = handles.stdout {
            drainRemainingStdout(from: stdoutHandle)
        }
        if let stderrHandle = handles.stderr {
            drainRemainingStderr(from: stderrHandle)
        }
        let info = lock.withLock { () -> (String?, Bool) in
            try? stdinPipe?.fileHandleForWriting.close()
            process = nil
            stdinPipe = nil
            stdoutPipe = nil
            stderrPipe = nil
            v2ReadyState = false
            let sanitized = stderrTail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? nil
                : RustPluginCompiler.sanitizeCompilerError(stderrTail, homeDirectoryPath: homeDirectoryPath)
            return (sanitized, stoppedIntentionally)
        }
        failAllPendingCommands(reason: "Plugin '\(pluginId)' exited (exit=\(exitCode))")
        onExit(generation, exitCode, info.0, info.1)
    }
}
