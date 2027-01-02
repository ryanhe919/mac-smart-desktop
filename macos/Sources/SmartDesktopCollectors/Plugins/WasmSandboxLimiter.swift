// 定义 WasmKit 0.5.1 内存与表硬限制器、WASI 能力白名单策略与独立沙箱单步求值入口。
import Foundation
import SmartDesktopCore
@_spi(Fuzzing) import WasmKit
import WasmKitWASI

/// 实现 WasmKit ResourceLimiter 协议以强制限制线性内存字节上限与表元素增长上限。
public final class WasmMemoryResourceLimiter: ResourceLimiter {
    public let maxMemoryBytes: Int
    public let maxTableElements: Int

    /// 使用线性内存字节上限与表元素数量上限初始化 WASM 资源限制器。
    public init(
        maxMemoryBytes: Int = CollectorsConstants.wasmMemoryLimitBytes,
        maxTableElements: Int = CollectorsConstants.wasmTableElementLimit
    ) {
        self.maxMemoryBytes = max(0, maxMemoryBytes)
        self.maxTableElements = max(0, maxTableElements)
    }

    /// 校验目标线性内存字节数是否在允许的硬上限闭区间内。
    public func limitMemoryGrowth(to desired: Int) throws -> Bool {
        desired >= 0 && desired <= maxMemoryBytes
    }

    /// 校验目标表元素总数是否在允许的硬上限闭区间内。
    public func limitTableGrowth(to desired: Int) throws -> Bool {
        desired >= 0 && desired <= maxTableElements
    }
}

/// 封装单个 WASM 沙箱运行器的内存上限、表上限、单步 Fuel 预算、超时与只读目录配置。
public struct WasmSandboxConfiguration: Sendable, Equatable {
    public let memoryLimitBytes: Int
    public let tableElementLimit: Int
    public let fuelBudgetPerStep: UInt64
    public let stepTimeoutSeconds: TimeInterval
    public let readFilesystemPaths: [String]

    /// 使用自定义或默认沙箱资源配额与只读路径白名单初始化 WASM 沙箱配置。
    public init(
        memoryLimitBytes: Int = CollectorsConstants.wasmMemoryLimitBytes,
        tableElementLimit: Int = CollectorsConstants.wasmTableElementLimit,
        fuelBudgetPerStep: UInt64 = CollectorsConstants.wasmFuelBudgetPerStep,
        stepTimeoutSeconds: TimeInterval = CollectorsConstants.wasmStepTimeoutSeconds,
        readFilesystemPaths: [String] = []
    ) {
        self.memoryLimitBytes = memoryLimitBytes
        self.tableElementLimit = tableElementLimit
        self.fuelBudgetPerStep = fuelBudgetPerStep
        self.stepTimeoutSeconds = max(CollectorsConstants.wasmEpochMinTimeoutSeconds, stepTimeoutSeconds)
        self.readFilesystemPaths = readFilesystemPaths
    }
}

/// 根据插件声明的只读目录白名单生成最小权限 WASI 能力集合与合法预打开目录列表。
public enum WasmWASICapabilityPolicy {
    /// 返回永不包含 sockets 且仅在存在合法预打开目录时才启用 fileSystem 的 WASI 能力列表。
    public static func allowedCapabilities(
        for readFilesystemPaths: [String],
        homeDirectoryPath: String = FileManager.default.homeDirectoryForCurrentUser.path
    ) -> [WASICapability] {
        var capabilities: [WASICapability] = [
            .environment,
            .clocks,
            .random,
            .process,
            .stdio,
            .poll,
        ]
        if !validPreopenPaths(for: readFilesystemPaths, homeDirectoryPath: homeDirectoryPath).isEmpty {
            capabilities.append(.fileSystem)
        }
        return capabilities
    }

    /// 过滤非法、系统敏感或不存在的路径并返回去重后的合法只读目录绝对路径列表。
    public static func validPreopenPaths(
        for readFilesystemPaths: [String],
        homeDirectoryPath: String = FileManager.default.homeDirectoryForCurrentUser.path
    ) -> [String] {
        var seen: Set<String> = []
        var paths: [String] = []
        for rawPath in readFilesystemPaths.prefix(CoreConstants.pluginMaxFilesystemPaths) {
            guard let normalized = normalizeSafeDirectoryPath(rawPath, homeDirectoryPath: homeDirectoryPath),
                  !seen.contains(normalized) else {
                continue
            }
            seen.insert(normalized)
            paths.append(normalized)
        }
        return paths
    }

    /// 基于校验后的只读目录路径白名单构造 WASI 宿主桥接实例。
    static func makeWASIBridge(
        args: [String],
        environment: [String: String],
        readFilesystemPaths: [String],
        homeDirectoryPath: String = FileManager.default.homeDirectoryForCurrentUser.path
    ) throws -> WASIBridgeToHost {
        let paths = validPreopenPaths(for: readFilesystemPaths, homeDirectoryPath: homeDirectoryPath)
        return try WASIBridgeToHost(
            args: args,
            environment: environment,
            preopens: paths.map { .init(guestPath: $0, hostPath: $0) }
        )
    }

    /// 校验单条声明路径合法性、展开波浪号、解析符号链接并拦截系统敏感目录与用户主目录敏感子路径。
    private static func normalizeSafeDirectoryPath(
        _ rawPath: String,
        homeDirectoryPath: String
    ) -> String? {
        let trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              trimmed.count <= CoreConstants.pluginMaxPathLength,
              !trimmed.contains("\0"),
              trimmed != "~",
              trimmed != "~/" else {
            return nil
        }
        let expanded = trimmed.hasPrefix("~/")
            ? homeDirectoryPath + String(trimmed.dropFirst())
            : trimmed
        guard expanded.hasPrefix("/"),
              !(expanded as NSString).pathComponents.contains("..") else {
            return nil
        }
        let standardized = URL(fileURLWithPath: expanded, isDirectory: true).standardizedFileURL.path
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: standardized, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            return nil
        }
        let resolved = URL(fileURLWithPath: standardized, isDirectory: true).resolvingSymlinksInPath().path
        var resolvedIsDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: resolved, isDirectory: &resolvedIsDir),
              resolvedIsDir.boolValue else {
            return nil
        }
        let homeRoots = normalizedHomeRoots(homeDirectoryPath: homeDirectoryPath)
        guard !isDeniedPath(standardized, homeRoots: homeRoots),
              !isDeniedPath(resolved, homeRoots: homeRoots) else {
            return nil
        }
        return resolved
    }

    /// 计算标准化与符号链接解析后的用户主目录集合以防直接挂载主目录或其敏感子目录。
    private static func normalizedHomeRoots(homeDirectoryPath: String) -> [String] {
        let trimmed = homeDirectoryPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return []
        }
        let standardized = URL(fileURLWithPath: trimmed, isDirectory: true).standardizedFileURL.path
        let resolved = URL(fileURLWithPath: standardized, isDirectory: true).resolvingSymlinksInPath().path
        let candidates = Set([standardized, resolved]).filter { !$0.isEmpty && $0 != "/" }
        return Array(candidates)
    }

    /// 综合校验路径是否命中禁止精确路径、系统敏感前缀、用户主目录根或用户主目录敏感子路径。
    private static func isDeniedPath(_ path: String, homeRoots: [String]) -> Bool {
        let lowerPath = path.lowercased()
        let matchesExact = CollectorsConstants.wasmDeniedExactPaths.contains { $0.lowercased() == lowerPath }
        if matchesExact || isDeniedSystemPath(lowerPath) {
            return true
        }
        return isDeniedHomePath(lowerPath, homeRoots: homeRoots)
    }

    /// 判断小写标准化路径是否命中受保护的 macOS 系统敏感目录前缀。
    private static func isDeniedSystemPath(_ lowerPath: String) -> Bool {
        CollectorsConstants.wasmDeniedPathPrefixes.contains { prefix in
            let lowerPrefix = prefix.lowercased()
            return lowerPath == lowerPrefix || lowerPath.hasPrefix("\(lowerPrefix)/")
        }
    }

    /// 判断小写标准化路径是否等于用户主目录自身或落入其敏感凭据与应用支持子路径。
    private static func isDeniedHomePath(_ lowerPath: String, homeRoots: [String]) -> Bool {
        for homeRoot in homeRoots {
            let lowerHome = homeRoot.lowercased()
            if lowerPath == lowerHome {
                return true
            }
            for subpath in CollectorsConstants.wasmDeniedHomeSubpaths {
                let denied = "\(lowerHome)/\(subpath.lowercased())"
                if lowerPath == denied || lowerPath.hasPrefix("\(denied)/") {
                    return true
                }
            }
        }
        return false
    }
}

/// 封装 WasmSandboxEvaluator 执行单次导出函数调用后的结果值、内存占用与剩余 Fuel 快照。
public struct WasmSandboxCallResult: Sendable, Equatable {
    public let i32Values: [UInt32]
    public let i64Values: [UInt64]
    public let memoryByteCount: Int
    public let remainingFuel: UInt64?

    /// 使用导出函数返回的整型值列表、线性内存字节数与剩余 Fuel 初始化求值结果。
    public init(
        i32Values: [UInt32],
        i64Values: [UInt64],
        memoryByteCount: Int,
        remainingFuel: UInt64?
    ) {
        self.i32Values = i32Values
        self.i64Values = i64Values
        self.memoryByteCount = memoryByteCount
        self.remainingFuel = remainingFuel
    }
}

/// 提供加载任意原始 .wasm 字节并在完整 Fuel、Epoch 与内存限制下执行单次导出函数的独立沙箱入口。
public enum WasmSandboxEvaluator {
    /// 在隔离的 WasmKit 引擎与 WASI 能力白名单中实例化字节码并调用指定导出函数。
    public static func evaluate(
        wasmBytes: [UInt8],
        exportName: String,
        i32Arguments: [UInt32] = [],
        configuration: WasmSandboxConfiguration = WasmSandboxConfiguration(),
        environment: [String: String] = [:]
    ) async throws -> WasmSandboxCallResult {
        let queue = DispatchQueue(
            label: "\(CollectorsConstants.wasmRunnerQueueLabelPrefix)eval.\(UUID().uuidString)"
        )
        return try await withCheckedThrowingContinuation { continuation in
            queue.async {
                do {
                    let result = try runSynchronously(
                        wasmBytes: wasmBytes,
                        exportName: exportName,
                        i32Arguments: i32Arguments,
                        configuration: configuration,
                        environment: environment
                    )
                    continuation.resume(returning: result)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    /// 在当前专有线程上实例化模块、挂载资源限制与 Epoch 中断并同步执行目标导出函数。
    private static func runSynchronously(
        wasmBytes: [UInt8],
        exportName: String,
        i32Arguments: [UInt32],
        configuration: WasmSandboxConfiguration,
        environment: [String: String]
    ) throws -> WasmSandboxCallResult {
        let engine = Engine(
            configuration: EngineConfiguration(fuelMetering: true, epochInterruption: true)
        )
        let module = try parseWasm(bytes: wasmBytes)
        let store = Store(engine: engine)
        store.resourceLimiter = WasmMemoryResourceLimiter(
            maxMemoryBytes: configuration.memoryLimitBytes,
            maxTableElements: configuration.tableElementLimit
        )
        let wasi = try WasmWASICapabilityPolicy.makeWASIBridge(
            args: [],
            environment: environment,
            readFilesystemPaths: configuration.readFilesystemPaths
        )
        defer { try? wasi.close() }
        var imports = Imports()
        let capabilities = WasmWASICapabilityPolicy.allowedCapabilities(for: configuration.readFilesystemPaths)
        WasmWASICapabilityPolicy.linkReadOnly(
            wasi: wasi,
            to: &imports,
            store: store,
            capabilities: capabilities,
            stubUnlinked: true
        )
        let instance = try module.instantiate(store: store, imports: imports)
        guard let targetFunction = instance.exports[function: exportName] else {
            throw SmartDesktopError.actionFailed("Missing WASM export '\(exportName)'")
        }
        return try invokeWithLimits(
            engine: engine,
            store: store,
            wasi: wasi,
            instance: instance,
            targetFunction: targetFunction,
            i32Arguments: i32Arguments,
            configuration: configuration
        )
    }

    /// 配置 Fuel 预算与 Epoch 定时中断器后依次初始化反应器并调用目标导出函数。
    private static func invokeWithLimits(
        engine: Engine,
        store: Store,
        wasi: WASIBridgeToHost,
        instance: Instance,
        targetFunction: Function,
        i32Arguments: [UInt32],
        configuration: WasmSandboxConfiguration
    ) throws -> WasmSandboxCallResult {
        let timer = scheduleEpochTimeout(engine: engine, timeoutSeconds: configuration.stepTimeoutSeconds)
        defer { timer.cancel() }
        store.fuel = Fuel(remaining: configuration.fuelBudgetPerStep)
        store.setEpochDeadline(ticksBeyondCurrent: 1)
        try wasi.initialize(instance)
        store.fuel = Fuel(remaining: configuration.fuelBudgetPerStep)
        store.setEpochDeadline(ticksBeyondCurrent: 1)
        let values = try targetFunction.invoke(i32Arguments.map(Value.i32))
        let i32Values = values.compactMap { value -> UInt32? in
            if case let .i32(raw) = value { return raw }
            return nil
        }
        let i64Values = values.compactMap { value -> UInt64? in
            if case let .i64(raw) = value { return raw }
            return nil
        }
        let memoryBytes = instance.exports[memory: CollectorsConstants.wasmExportMemoryName]?.byteCount ?? 0
        return WasmSandboxCallResult(
            i32Values: i32Values,
            i64Values: i64Values,
            memoryByteCount: memoryBytes,
            remainingFuel: store.fuel?.remaining
        )
    }

    /// 创建单次触发的并发 Epoch 定时器以在超出设定时长后确定性中断 WASM 死循环。
    static func scheduleEpochTimeout(engine: Engine, timeoutSeconds: TimeInterval) -> DispatchSourceTimer {
        let clamped = max(CollectorsConstants.wasmEpochMinTimeoutSeconds, timeoutSeconds)
        let ticker = engine.epochTicker
        let timerQueue = DispatchQueue(
            label: "\(CollectorsConstants.wasmEpochQueueLabelPrefix)\(UUID().uuidString)",
            qos: .utility
        )
        let timer = DispatchSource.makeTimerSource(queue: timerQueue)
        timer.schedule(deadline: .now() + clamped, repeating: .never)
        timer.setEventHandler {
            ticker.increment()
        }
        timer.resume()
        return timer
    }
}
