// 验证 B2 60s 稳定窗口熔断、B3 代际防竞态退出保护与 B4-runner 每分钟三条丢帧限流告警日志。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopCollectors

/// 记录进程运行器退出回调参数以便校验代际号透传的线程安全收集器。
private final class RunnerExitRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [(generation: UInt64, exitCode: Int32, intentional: Bool)] = []

    /// 追加一条进程运行器退出回调记录。
    func record(generation: UInt64, exitCode: Int32, intentional: Bool) {
        lock.withLock { entries.append((generation, exitCode, intentional)) }
    }

    /// 返回当前收集到的全部进程退出回调记录。
    func allEntries() -> [(generation: UInt64, exitCode: Int32, intentional: Bool)] {
        lock.withLock { entries }
    }
}

/// 覆盖 Track 1A 熔断稳定窗口、代际竞态防护与丢帧限流日志回归的测试套件。
@Suite
struct RustPluginReliabilityTests {
    /// 验证 B2：插件吐出 1 帧后立即崩溃在 60s 稳定窗口内不清零重启计数，3 次退避后可靠进入 runtimeError。
    @Test
    func circuitBreakerRetainsRestartCountWithinStableWindowAndTripsRuntimeError() async throws {
        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let (signalBus, collector, readerTask) = makeSignalCollectorStream()
        defer {
            readerTask.cancel()
            signalBus.finishAll()
        }

        let script = """
        #!/bin/sh
        printf '%s\\n' '{"topic":"\(CollectorsTestConstants.stage1CircuitTopic)","data":{"ok":true},"ts":\(CollectorsTestConstants.pluginClockMs)}'
        echo "fatal crash after one frame" >&2
        exit 1
        """
        let output = try seedCustomScriptPlugin(
            in: rootDir,
            id: CollectorsTestConstants.stage1CircuitPluginId,
            topic: CollectorsTestConstants.stage1CircuitTopic,
            source: CollectorsTestConstants.pluginSourceBody,
            script: script
        )
        let host = try RustPluginHost(
            pluginsDirectoryURL: rootDir,
            signalBus: signalBus,
            clock: FixedPluginClock(seconds: CollectorsTestConstants.pluginClockSeconds),
            homeDirectoryPath: CollectorsTestConstants.pluginFakeHomeDir,
            pluginRepository: PluginRepository(database: SQLiteDatabase.inMemory())
        )
        _ = try await host.registerCompiledPlugin(output, autoApprove: true)
        let finalSummary = await pollUntilStatus(
            host: host,
            pluginId: CollectorsTestConstants.stage1CircuitPluginId,
            expected: .runtimeError,
            maxSteps: CollectorsTestConstants.stage1CircuitMaxWaitSteps
        )

        #expect(finalSummary?.status == .runtimeError)
        #expect(finalSummary?.lastError?.contains("fatal crash after one frame") == true)
        #expect(collector.allSignals().count >= CollectorsConstants.pluginMaxRestartAttempts + 1)
        await host.stopAll()
    }

    /// 验证 B3：旧代际子进程退出回调携带原 generation 且绝不误删已被替换为新代际的活跃 Runner。
    @Test
    func staleGenerationExitCallbackDoesNotEvictNewRunner() async throws {
        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let exitRecorder = RunnerExitRecorder()
        let quickScript = "#!/bin/sh\nexit 0\n"
        let quickOutput = try seedCustomScriptPlugin(
            in: rootDir,
            id: CollectorsTestConstants.stage1GenPluginId,
            topic: CollectorsTestConstants.stage1GenTopic,
            source: CollectorsTestConstants.pluginSourceBody,
            script: quickScript
        )
        let directRunner = RustPluginProcessRunner(
            pluginId: CollectorsTestConstants.stage1GenPluginId,
            generation: CollectorsTestConstants.stage1ExpectedRunnerGen,
            startedAtMs: CollectorsTestConstants.pluginClockMs,
            binaryURL: quickOutput.binaryURL,
            workingDirectory: rootDir.appendingPathComponent(CollectorsTestConstants.stage1GenPluginId, isDirectory: true),
            allowedTopics: [CollectorsTestConstants.stage1GenTopic],
            intervalMs: CollectorsTestConstants.pluginIntervalMs,
            onSignal: { _ in },
            onExit: { gen, code, _, intentional in
                exitRecorder.record(generation: gen, exitCode: code, intentional: intentional)
            }
        )
        try directRunner.start()
        for _ in 0 ..< CollectorsTestConstants.pluginPollMaxSteps where exitRecorder.allEntries().isEmpty {
            try? await Task.sleep(nanoseconds: CollectorsTestConstants.pluginPollStepNanos)
        }
        #expect(exitRecorder.allEntries().first?.generation == CollectorsTestConstants.stage1ExpectedRunnerGen)

        try await verifyHostPreservesNewGenerationRunner(in: rootDir)
    }

    /// 验证 B4-runner：非法与超长 NDJSON 丢帧每分钟最多记录 3 条告警至 logs/plugin.log。
    @Test
    func runnerRateLimitsMalformedAndOversizedDropWarningsToThreePerMinute() async throws {
        var limiter = PluginDropWarningRateLimiter()
        let t0 = CollectorsTestConstants.stage1DropWindowBaseSec
        let probeResults = [
            limiter.allow(at: t0),
            limiter.allow(at: t0 + 1),
            limiter.allow(at: t0 + 2),
            limiter.allow(at: t0 + 3),
            limiter.allow(at: t0 + 59),
            limiter.allow(at: CollectorsTestConstants.stage1DropWindowAfterSec),
        ]
        #expect(probeResults == [true, true, true, false, false, true])

        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let script = buildNoisyDropEmitterScript()
        let output = try seedCustomScriptPlugin(
            in: rootDir,
            id: CollectorsTestConstants.stage1DropPluginId,
            topic: CollectorsTestConstants.stage1DropTopic,
            source: CollectorsTestConstants.pluginSourceBody,
            script: script
        )
        let host = try RustPluginHost(
            pluginsDirectoryURL: rootDir,
            clock: FixedPluginClock(seconds: CollectorsTestConstants.pluginClockSeconds),
            homeDirectoryPath: CollectorsTestConstants.pluginFakeHomeDir,
            pluginRepository: PluginRepository(database: SQLiteDatabase.inMemory())
        )
        _ = try await host.registerCompiledPlugin(output, autoApprove: true)
        try? await Task.sleep(nanoseconds: CollectorsTestConstants.pluginScriptWaitNanos * 2)
        await host.stopAll()

        let logResult = try await host.readPluginLogs(id: CollectorsTestConstants.stage1DropPluginId, limit: 100)
        let dropLines = logResult.lines.filter { $0.contains("Dropped ") }
        #expect(dropLines.count == CollectorsConstants.pluginDropWarnMaxPerMinute)
        let logFile = rootDir
            .appendingPathComponent(CollectorsTestConstants.stage1DropPluginId, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.pluginLogsDirName, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.pluginLogFileName)
        #expect(FileManager.default.fileExists(atPath: logFile.path))
    }

    /// 在真实宿主机上快速替换正在退出的旧代际插件并验证新代际 Runner 与信号通道保持完好。
    private func verifyHostPreservesNewGenerationRunner(in rootDir: URL) async throws {
        let (signalBus, collector, readerTask) = makeSignalCollectorStream()
        defer {
            readerTask.cancel()
            signalBus.finishAll()
        }

        let liveScript = """
        #!/bin/sh
        printf '%s\\n' '{"topic":"\(CollectorsTestConstants.stage1GenTopic)","data":{"gen":"live"},"ts":\(CollectorsTestConstants.pluginClockMs)}'
        sleep 5
        """
        let output = try seedCustomScriptPlugin(
            in: rootDir,
            id: CollectorsTestConstants.stage1GenPluginId,
            topic: CollectorsTestConstants.stage1GenTopic,
            source: CollectorsTestConstants.pluginSourceBody,
            script: liveScript
        )
        let host = try RustPluginHost(
            pluginsDirectoryURL: rootDir,
            signalBus: signalBus,
            clock: FixedPluginClock(seconds: CollectorsTestConstants.pluginClockSeconds),
            homeDirectoryPath: CollectorsTestConstants.pluginFakeHomeDir,
            pluginRepository: PluginRepository(database: SQLiteDatabase.inMemory())
        )
        _ = try await host.registerCompiledPlugin(output, autoApprove: true)
        let gen1 = await host.runnersById[CollectorsTestConstants.stage1GenPluginId]?.generation
        try await host.startPluginProcess(id: CollectorsTestConstants.stage1GenPluginId)
        let gen2 = await host.runnersById[CollectorsTestConstants.stage1GenPluginId]?.generation
        try? await Task.sleep(nanoseconds: CollectorsTestConstants.pluginScriptWaitNanos)

        let activeAfterSettle = await host.runnersById[CollectorsTestConstants.stage1GenPluginId]?.generation
        let summary = await host.listPlugins().first { $0.id == CollectorsTestConstants.stage1GenPluginId }
        #expect(gen1 == 1 && gen2 == 2 && activeAfterSettle == 2)
        #expect(summary?.status == .running && !collector.allSignals().isEmpty)
        await host.stopAll()
    }

    /// 创建用于订阅插件信号事件流并收集帧的信号总线与后台任务。
    private func makeSignalCollectorStream() -> (SignalBus, PluginSignalCollector, Task<Void, Never>) {
        let signalBus = SignalBus()
        let collector = PluginSignalCollector()
        let stream = signalBus.subscribe()
        let readerTask = Task {
            for await event in stream {
                if case let .pluginSignalUpdated(frame) = event {
                    collector.appendSignal(frame)
                }
            }
        }
        return (signalBus, collector, readerTask)
    }

    /// 构造突发输出多条非法 JSON 与超 64KB 行的测试脚本。
    private func buildNoisyDropEmitterScript() -> String {
        let bigPad = String(repeating: "z", count: CollectorsTestConstants.pluginOversizedBytes)
        return """
        #!/bin/sh
        i=0
        while [ "$i" -lt \(CollectorsTestConstants.stage1DropMalformedCount) ]; do
          printf 'not-valid-json-%s\\n' "$i"
          i=$((i + 1))
        done
        j=0
        while [ "$j" -lt \(CollectorsTestConstants.stage1DropOversizedCount) ]; do
          printf '{"pad":"\(bigPad)"}\\n'
          j=$((j + 1))
        done
        sleep 2
        """
    }

    /// 轮询宿主插件摘要直至命中目标运行状态或达到轮询上限。
    private func pollUntilStatus(
        host: RustPluginHost,
        pluginId: String,
        expected: PluginRuntimeStatus,
        maxSteps: Int
    ) async -> RustPluginSummary? {
        for _ in 0 ..< maxSteps {
            let summary = await host.listPlugins().first { $0.id == pluginId }
            if summary?.status == expected {
                return summary
            }
            try? await Task.sleep(nanoseconds: CollectorsTestConstants.stage1CircuitPollNanos)
        }
        return await host.listPlugins().first { $0.id == pluginId }
    }
}

/// 在临时插件目录写入指定自定义可执行脚本、清单与源码哈希并返回编译产物对象。
func seedCustomScriptPlugin(
    in rootDir: URL,
    id: String,
    topic: String,
    source: String,
    script: String,
    pluginSource: PluginSource = .aiGenerated
) throws -> RustPluginCompileOutput {
    let pluginDir = rootDir.appendingPathComponent(id, isDirectory: true)
    let srcDir = pluginDir.appendingPathComponent("src", isDirectory: true)
    let binDir = pluginDir.appendingPathComponent("bin", isDirectory: true)
    try FileManager.default.createDirectory(at: srcDir, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: binDir, withIntermediateDirectories: true)

    let mainFile = srcDir.appendingPathComponent("main.rs")
    try source.write(to: mainFile, atomically: true, encoding: .utf8)
    let manifest = RustPluginManifest(
        id: id,
        name: CollectorsTestConstants.pluginName,
        description: CollectorsTestConstants.pluginDesc,
        buildKind: .rustcSingle,
        source: pluginSource,
        topics: [topic],
        permissions: PluginPermissions(readSystemMetrics: true),
        intervalMs: CollectorsTestConstants.pluginIntervalMs
    )
    let hash = try RustPluginCompiler.computeSourceHash(pluginDir: pluginDir, buildKind: .rustcSingle)
    try JSONEncoder().encode(manifest).write(to: pluginDir.appendingPathComponent("manifest.json"))
    try "\(hash)\n".write(to: pluginDir.appendingPathComponent("source.sha256"), atomically: true, encoding: .utf8)

    let binaryURL = binDir.appendingPathComponent(id)
    try script.write(to: binaryURL, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: binaryURL.path)
    return RustPluginCompileOutput(manifest: manifest, sourceHash: hash, binaryURL: binaryURL, sourcePreview: source)
}
