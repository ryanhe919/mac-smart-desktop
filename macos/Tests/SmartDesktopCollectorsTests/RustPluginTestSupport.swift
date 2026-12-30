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

/// 拦截外部进程调用并按自定义回调返回模拟结果或落盘模拟产物的进程执行器桩。
final class ScriptedPluginProcessRunner: ProcessRunnerProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var invocations: [(path: String, args: [String])] = []
    private let handler: @Sendable (String, [String], URL?) throws -> ProcessOutput

    /// 使用执行拦截回调初始化脚本化进程执行器桩。
    init(handler: @escaping @Sendable (String, [String], URL?) throws -> ProcessOutput) {
        self.handler = handler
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

    /// 记录调用参数并执行测试回调返回确定性子进程输出。
    func run(
        executablePath: String,
        arguments: [String],
        workingDirectory: URL?,
        stdinData: Data?,
        environment: [String: String]?,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput {
        lock.withLock { invocations.append((executablePath, arguments)) }
        return try handler(executablePath, arguments, workingDirectory)
    }

    /// 返回迄今记录的全部子进程调用路径与参数序列。
    func recordedInvocations() -> [(path: String, args: [String])] {
        lock.withLock { invocations }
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

/// 构造带确定性可执行路径判定回调的 RustToolchainDetector 实例。
func makeMockToolchainDetector(
    runner: ScriptedPluginProcessRunner,
    rustcPath: String?,
    cargoPath: String?
) -> RustToolchainDetector {
    RustToolchainDetector(
        processRunner: runner,
        clock: FixedPluginClock(seconds: CollectorsTestConstants.pluginClockSeconds),
        homeDirectoryPath: CollectorsTestConstants.pluginFakeHomeDir,
        environment: ["PATH": ""],
        isExecutable: { path in path == rustcPath || path == cargoPath }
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
