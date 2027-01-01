// 提供 Rust 工具链、编译器与插件宿主测试共用的确定性时钟、进程桩、事件收集器与夹具工厂。
import Foundation
import SmartDesktopCollectors
import SmartDesktopCore

/// 提供固定确定性时刻的测试时钟桩。
struct FixedPluginClock: ClockProtocol {
    let seconds: TimeInterval

    /// 返回预设的固定时间戳日期。
    func now() -> Date {
        Date(timeIntervalSince1970: seconds)
    }
}

/// 在本机文件系统之上叠加虚拟存在路径以验证 App Bundle 资源查找优先级的文件系统桩。
struct BundleResourceOverlayFileSystem: FileSystemProtocol {
    private let base = LocalFileSystem()
    private let virtualExistingPaths: Set<String>

    /// 使用需视为存在的虚拟路径集合初始化叠加文件系统桩。
    init(virtualExistingPaths: Set<String>) {
        self.virtualExistingPaths = virtualExistingPaths
    }

    /// 命中虚拟路径时直接返回存在，否则委托本机文件系统判断。
    func fileExists(atPath path: String) -> Bool {
        virtualExistingPaths.contains(path) || base.fileExists(atPath: path)
    }

    /// 委托本机文件系统判断指定路径是否为目录。
    func directoryExists(atPath path: String) -> Bool {
        base.directoryExists(atPath: path)
    }

    /// 委托本机文件系统枚举目录直接子条目。
    func contentsOfDirectory(at url: URL, includingHidden: Bool) throws -> [URL] {
        try base.contentsOfDirectory(at: url, includingHidden: includingHidden)
    }

    /// 委托本机文件系统读取文件属性元数据。
    func attributes(at url: URL) throws -> FileAttributes {
        try base.attributes(at: url)
    }

    /// 委托本机文件系统按 UTF-8 读取文件正文。
    func readUTF8String(at url: URL) throws -> String {
        try base.readUTF8String(at: url)
    }

    /// 委托本机文件系统递归创建目标目录。
    func createDirectory(at url: URL) throws {
        try base.createDirectory(at: url)
    }
}

/// 通过 terminationHandler 线程安全记录子进程退出码并支持异步等待的协调器。
final class ProcessExitWaiter: @unchecked Sendable {
    private let lock = NSLock()
    private var terminationStatus: Int32?
    private var isCancelled = false
    private var continuation: CheckedContinuation<Int32?, Never>?

    /// 读取已记录的退出码，进程尚未退出时返回 nil。
    func currentStatus() -> Int32? {
        lock.withLock { terminationStatus }
    }

    /// 记录子进程退出码并唤醒挂起中的异步等待者。
    func recordExit(status: Int32) {
        let pending = lock.withLock { () -> CheckedContinuation<Int32?, Never>? in
            terminationStatus = status
            let current = continuation
            continuation = nil
            return current
        }
        pending?.resume(returning: status)
    }

    /// 主动取消挂起中的等待并以 nil 唤醒等待者。
    func cancelWaiting() {
        let pending = lock.withLock { () -> CheckedContinuation<Int32?, Never>? in
            isCancelled = true
            let current = continuation
            continuation = nil
            return current
        }
        pending?.resume(returning: nil)
    }

    /// 挂起等待子进程退出并在已退出或已取消时立即返回结果。
    func waitForExit() async -> Int32? {
        if let status = lock.withLock({ terminationStatus }) {
            return status
        }
        return await withCheckedContinuation { cont in
            let decision = lock.withLock { () -> (shouldResume: Bool, value: Int32?) in
                if let status = terminationStatus {
                    return (true, status)
                }
                if isCancelled {
                    return (true, nil)
                }
                continuation = cont
                return (false, nil)
            }
            if decision.shouldResume {
                cont.resume(returning: decision.value)
            }
        }
    }
}

/// 记录单次子进程调用的可执行路径、参数、工作目录与环境变量快照。
struct RecordedPluginInvocation: Sendable {
    let path: String
    let args: [String]
    let workingDirectory: URL?
    let environment: [String: String]?
}

/// 拦截外部进程调用并按自定义回调返回模拟结果或落盘模拟产物的进程执行器桩。
final class ScriptedPluginProcessRunner: ProcessRunnerProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var detailedInvocations: [RecordedPluginInvocation] = []
    private let handler: @Sendable (String, [String], URL?, [String: String]?) throws -> ProcessOutput

    /// 使用三参数执行拦截回调初始化脚本化进程执行器桩。
    init(handler: @escaping @Sendable (String, [String], URL?) throws -> ProcessOutput) {
        self.handler = { path, args, workDir, _ in
            try handler(path, args, workDir)
        }
    }

    /// 使用包含环境变量的四参数执行拦截回调初始化脚本化进程执行器桩。
    init(detailedHandler: @escaping @Sendable (String, [String], URL?, [String: String]?) throws -> ProcessOutput) {
        handler = detailedHandler
    }

    /// 转发四参数进程调用至统一六参数实现。
    func run(
        executablePath: String,
        arguments: [String],
        currentDirectoryURL: URL?,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput {
        try await run(
            executablePath: executablePath,
            arguments: arguments,
            workingDirectory: currentDirectoryURL,
            stdinData: nil,
            environment: nil,
            timeoutSeconds: timeoutSeconds
        )
    }

    /// 记录调用参数与环境变量并执行测试回调返回确定性子进程输出。
    func run(
        executablePath: String,
        arguments: [String],
        workingDirectory: URL?,
        stdinData: Data?,
        environment: [String: String]?,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput {
        let record = RecordedPluginInvocation(
            path: executablePath,
            args: arguments,
            workingDirectory: workingDirectory,
            environment: environment
        )
        lock.withLock { detailedInvocations.append(record) }
        return try handler(executablePath, arguments, workingDirectory, environment)
    }

    /// 返回迄今记录的全部子进程调用路径与参数序列。
    func recordedInvocations() -> [(path: String, args: [String])] {
        lock.withLock { detailedInvocations.map { ($0.path, $0.args) } }
    }

    /// 返回迄今记录的包含工作目录与环境变量在内的完整子进程调用列表。
    func recordedDetailedInvocations() -> [RecordedPluginInvocation] {
        lock.withLock { detailedInvocations }
    }
}

/// 线程安全收集 SignalBus 异步流推送的插件实时信号帧与状态变更事件。
final class PluginSignalCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var signals: [PluginSignalData] = []
    private var stateChanges: [PluginStateChangedPayload] = []

    /// 记录单条收到的插件遥测信号帧。
    func appendSignal(_ frame: PluginSignalData) {
        lock.withLock { signals.append(frame) }
    }

    /// 记录单次收到的插件状态变更事件负载。
    func appendStateChange(_ payload: PluginStateChangedPayload) {
        lock.withLock { stateChanges.append(payload) }
    }

    /// 返回当前收集到的全部插件信号帧快照。
    func allSignals() -> [PluginSignalData] {
        lock.withLock { signals }
    }

    /// 返回当前收集到的全部插件状态变更事件快照。
    func allStateChanges() -> [PluginStateChangedPayload] {
        lock.withLock { stateChanges }
    }
}

/// 创建隔离的临时 Rust 插件根目录。
func makeTempPluginsRoot() throws -> URL {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
        "\(CollectorsTestConstants.pluginTempPrefix)\(UUID().uuidString)",
        isDirectory: true
    )
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
}

/// 创建包含真实开发者目录与可选可执行 clang 的临时 Xcode CLT 测试夹具目录。
func makeMockCLTDirectory(
    withExecutableClang: Bool = true,
    useXcodeToolchainSubpath: Bool = false
) throws -> (devDir: URL, clangPath: String) {
    let devDir = FileManager.default.temporaryDirectory.appendingPathComponent(
        "\(CollectorsTestConstants.pluginCLTTempPrefix)\(UUID().uuidString)",
        isDirectory: true
    )
    let subpath = useXcodeToolchainSubpath
        ? CollectorsConstants.cltToolchainClangSubpath
        : CollectorsConstants.cltDirectClangSubpath
    let clangURL = devDir.appendingPathComponent(subpath, isDirectory: false)
    try FileManager.default.createDirectory(
        at: clangURL.deletingLastPathComponent(),
        withIntermediateDirectories: true
    )
    try CollectorsTestConstants.pluginMockShellScript.write(to: clangURL, atomically: true, encoding: .utf8)
    let mode = withExecutableClang
        ? CollectorsTestConstants.pluginExecutableMode
        : CollectorsTestConstants.pluginNonExecutableMode
    try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: clangURL.path)
    return (devDir, clangURL.path)
}

/// 构造带确定性可执行路径判定回调并可选挂载真实 CLT 临时目录的 RustToolchainDetector 实例。
func makeMockToolchainDetector(
    runner: ScriptedPluginProcessRunner,
    rustcPath: String?,
    cargoPath: String?,
    cltDirectoryURL: URL? = nil
) -> RustToolchainDetector {
    let directClang = cltDirectoryURL?.appendingPathComponent(CollectorsConstants.cltDirectClangSubpath).path
    let xcodeClang = cltDirectoryURL?.appendingPathComponent(CollectorsConstants.cltToolchainClangSubpath).path
    return RustToolchainDetector(
        processRunner: runner,
        clock: FixedPluginClock(seconds: CollectorsTestConstants.pluginClockSeconds),
        homeDirectoryPath: CollectorsTestConstants.pluginFakeHomeDir,
        environment: ["PATH": ""],
        isExecutable: { path in
            if path == rustcPath || path == cargoPath {
                return true
            }
            if path == directClang || path == xcodeClang {
                return FileManager.default.isExecutableFile(atPath: path)
            }
            return false
        },
        bundledToolchainDirectoryURL: nil
    )
}

/// 构造标准测试插件清单元数据模型。
func makeTestPluginManifest(id: String, buildKind: PluginBuildKind, topic: String) -> RustPluginManifest {
    RustPluginManifest(
        id: id,
        name: CollectorsTestConstants.pluginName,
        description: CollectorsTestConstants.pluginDesc,
        buildKind: buildKind,
        source: .aiGenerated,
        topics: [topic],
        permissions: PluginPermissions(readSystemMetrics: true),
        intervalMs: CollectorsTestConstants.pluginIntervalMs
    )
}

/// 在临时插件目录落盘含合法与非法突发 NDJSON 输出的零外部依赖可执行脚本并返回编译输出模型。
func seedRunnableMockPlugin(in rootDir: URL) throws -> RustPluginCompileOutput {
    let pluginDir = rootDir.appendingPathComponent(CollectorsTestConstants.pluginId, isDirectory: true)
    let srcDir = pluginDir.appendingPathComponent("src", isDirectory: true)
    let binDir = pluginDir.appendingPathComponent("bin", isDirectory: true)
    try FileManager.default.createDirectory(at: srcDir, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: binDir, withIntermediateDirectories: true)

    let mainFile = srcDir.appendingPathComponent("main.rs")
    try CollectorsTestConstants.pluginSourceBody.write(to: mainFile, atomically: true, encoding: .utf8)
    let manifest = makeTestPluginManifest(
        id: CollectorsTestConstants.pluginId,
        buildKind: .rustcSingle,
        topic: CollectorsTestConstants.pluginTopic
    )
    let hash = try RustPluginCompiler.computeSourceHash(pluginDir: pluginDir, buildKind: .rustcSingle)
    try JSONEncoder().encode(manifest).write(to: pluginDir.appendingPathComponent("manifest.json"))
    try "\(hash)\n".write(to: pluginDir.appendingPathComponent("source.sha256"), atomically: true, encoding: .utf8)

    let binaryURL = binDir.appendingPathComponent(CollectorsTestConstants.pluginId)
    let script = buildMockNDJSONEmitterScript()
    try script.write(to: binaryURL, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: binaryURL.path)
    return RustPluginCompileOutput(
        manifest: manifest,
        sourceHash: hash,
        binaryURL: binaryURL,
        sourcePreview: CollectorsTestConstants.pluginSourceBody
    )
}

/// 构造依次输出伪造主题、未声明主题、非 JSON 对象、突发合法帧并保持运行的测试脚本。
private func buildMockNDJSONEmitterScript() -> String {
    let forged = #"{"topic":"plugin.other-plugin.metrics","data":{"v":1},"ts":1798516960000}"#
    let undeclared = #"{"topic":"plugin.gpu-thermal.hidden","data":{"v":1},"ts":1798516960000}"#
    let valid = #"{"topic":"plugin.gpu-thermal.metrics","data":{"tempC":52.4},"ts":1798516960000}"#
    return """
    #!/bin/sh
    printf '%s\\n' '\(forged)'
    printf '%s\\n' '\(undeclared)'
    printf '%s\\n' '[1,2,3]'
    i=0
    while [ "$i" -lt \(CollectorsTestConstants.pluginBurstLineCount) ]; do
      printf '%s\\n' '\(valid)'
      i=$((i + 1))
    done
    sleep 5
    """
}
