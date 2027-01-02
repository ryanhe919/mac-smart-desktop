// 验证 RustPluginHost.readPluginSourceBundle 磁盘与缓存回退语义及 registerCompiledPlugin 原地重编停旧启新闭环。
import Darwin
import Foundation
import SmartDesktopCollectors
import SmartDesktopCore
import Testing

/// 覆盖 RustPluginHost 源码包只读提取、异常边界拦截以及同插件原地重编停旧重启状态机的测试套件。
@Suite
struct RustPluginSourceBundleAndRecompileTests {
    /// 验证 readPluginSourceBundle 正常读取磁盘 manifest 与 main.rs，并在 manifest.json 损坏时回退内存缓存。
    @Test
    func readPluginSourceBundleReadsDiskAndFallsBackToMemoryManifestWhenCorrupted() async throws {
        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let host = try makeTestHost(rootDir: rootDir, signalBus: SignalBus())
        let output = try seedRunnableMockPlugin(in: rootDir)
        _ = try await host.registerCompiledPlugin(output, autoApprove: false)

        let diskBundle = try #require(await host.readPluginSourceBundle(id: CollectorsTestConstants.pluginId))
        #expect(diskBundle.manifest == output.manifest)
        #expect(diskBundle.rustSource == CollectorsTestConstants.pluginSourceBody)

        let manifestURL = rootDir
            .appendingPathComponent(CollectorsTestConstants.pluginId, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.pluginManifestFileName)
        try CollectorsTestConstants.pluginCorruptedManifestJSON.write(
            to: manifestURL,
            atomically: true,
            encoding: .utf8
        )

        let fallbackBundle = try #require(await host.readPluginSourceBundle(id: CollectorsTestConstants.pluginId))
        #expect(fallbackBundle.manifest == output.manifest)
        #expect(fallbackBundle.rustSource == CollectorsTestConstants.pluginSourceBody)
        await host.stopAll()
    }

    /// 验证 readPluginSourceBundle 对非法 pluginId、缺失或空白 src/main.rs 以及无清单插件均返回 nil。
    @Test
    func readPluginSourceBundleReturnsNilForInvalidIdMissingOrEmptySource() async throws {
        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let host = try makeTestHost(rootDir: rootDir, signalBus: SignalBus())
        #expect(await host.readPluginSourceBundle(id: CollectorsTestConstants.pluginInvalidTraversalId) == nil)
        #expect(await host.readPluginSourceBundle(id: CollectorsTestConstants.pluginInvalidUppercaseId) == nil)
        #expect(await host.readPluginSourceBundle(id: CollectorsTestConstants.pluginId) == nil)

        let output = try seedRunnableMockPlugin(in: rootDir)
        _ = try await host.registerCompiledPlugin(output, autoApprove: false)
        let mainURL = rootDir
            .appendingPathComponent(CollectorsTestConstants.pluginId, isDirectory: true)
            .appendingPathComponent("src/main.rs")

        try CollectorsTestConstants.pluginWhitespaceOnlySource.write(to: mainURL, atomically: true, encoding: .utf8)
        #expect(await host.readPluginSourceBundle(id: CollectorsTestConstants.pluginId) == nil)

        try FileManager.default.removeItem(at: mainURL)
        #expect(await host.readPluginSourceBundle(id: CollectorsTestConstants.pluginId) == nil)
        await host.stopAll()
    }

    /// 验证 registerCompiledPlugin 同 pluginId 原地重编在 autoApprove=false 时先停旧进程并回退待批准。
    @Test
    func registerCompiledPluginStopsOldProcessAndRevertsPendingWhenAutoApproveFalse() async throws {
        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let host = try makeTestHost(rootDir: rootDir, signalBus: SignalBus())
        let pid1File = rootDir.appendingPathComponent("\(CollectorsTestConstants.pluginPidFilePrefix)1")
        let v1Output = try writeRecompileMockPlugin(
            in: rootDir,
            rustSource: CollectorsTestConstants.pluginSourceBody,
            signalLine: CollectorsTestConstants.pluginRecompileSignalV1,
            pidFile: pid1File
        )
        let s1 = try await host.registerCompiledPlugin(v1Output, autoApprove: true)
        let pid1 = try await waitForRecordedPID(in: pid1File)
        #expect(s1.status == .running)
        #expect(isProcessAlive(pid1))

        let pid2File = rootDir.appendingPathComponent("\(CollectorsTestConstants.pluginPidFilePrefix)2")
        let v2Output = try writeRecompileMockPlugin(
            in: rootDir,
            rustSource: CollectorsTestConstants.pluginRecompileSourceV2,
            signalLine: CollectorsTestConstants.pluginRecompileSignalV2,
            pidFile: pid2File
        )
        let s2 = try await host.registerCompiledPlugin(v2Output, autoApprove: false)
        #expect(await waitUntilProcessStopped(pid1))
        #expect(!FileManager.default.fileExists(atPath: pid2File.path))
        #expect(s2.status == .pendingApproval)
        #expect(s2.approvalState == .pending)
        #expect(!s2.enabled)
        #expect(s2.sourceHash == v2Output.sourceHash)
        #expect(s2.sourceHash != v1Output.sourceHash)
        #expect(s2.createdAt == s1.createdAt)
        await host.stopAll()
    }

    /// 验证 registerCompiledPlugin 同 pluginId 原地重编在 autoApprove=true 时停旧进程、干净重启并更新哈希。
    @Test
    func registerCompiledPluginStopsOldProcessAndCleanlyRestartsWhenAutoApproveTrue() async throws {
        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let signalBus = SignalBus()
        let collector = PluginSignalCollector()
        let readerTask = startSignalCollectorTask(signalBus: signalBus, collector: collector)
        defer {
            readerTask.cancel()
            signalBus.finishAll()
        }

        let host = try makeTestHost(rootDir: rootDir, signalBus: signalBus)
        let pid1File = rootDir.appendingPathComponent("\(CollectorsTestConstants.pluginPidFilePrefix)1")
        let v1Output = try writeRecompileMockPlugin(
            in: rootDir,
            rustSource: CollectorsTestConstants.pluginRecompileSourceV2,
            signalLine: CollectorsTestConstants.pluginRecompileSignalV2,
            pidFile: pid1File
        )
        let s1 = try await host.registerCompiledPlugin(v1Output, autoApprove: true)
        let pid1 = try await waitForRecordedPID(in: pid1File)
        #expect(isProcessAlive(pid1))

        let pid2File = rootDir.appendingPathComponent("\(CollectorsTestConstants.pluginPidFilePrefix)2")
        let v2Output = try writeRecompileMockPlugin(
            in: rootDir,
            rustSource: CollectorsTestConstants.pluginRecompileSourceV3,
            signalLine: CollectorsTestConstants.pluginRecompileSignalV3,
            pidFile: pid2File
        )
        let s2 = try await host.registerCompiledPlugin(v2Output, autoApprove: true)
        #expect(await waitUntilProcessStopped(pid1))
        let pid2 = try await waitForRecordedPID(in: pid2File)
        #expect(pid2 != pid1)
        #expect(isProcessAlive(pid2))
        #expect(s2.status == .running)
        #expect(s2.approvalState == .approved)
        #expect(s2.enabled)
        #expect(s2.sourceHash == v2Output.sourceHash)
        #expect(s2.sourceHash != v1Output.sourceHash)
        #expect(s2.createdAt == s1.createdAt)
        #expect(await waitForSignalVersion(3, in: collector))

        await host.stopAll()
        #expect(await waitUntilProcessStopped(pid2))
    }

    /// 构造使用固定测试时钟的隔离 RustPluginHost 实例。
    private func makeTestHost(rootDir: URL, signalBus: SignalBus) throws -> RustPluginHost {
        try RustPluginHost(
            pluginsDirectoryURL: rootDir,
            signalBus: signalBus,
            clock: FixedPluginClock(seconds: CollectorsTestConstants.pluginClockSeconds),
            homeDirectoryPath: CollectorsTestConstants.pluginFakeHomeDir,
            pluginRepository: PluginRepository(database: SQLiteDatabase.inMemory())
        )
    }

    /// 启动后台任务订阅 SignalBus 并收集插件遥测信号帧。
    private func startSignalCollectorTask(
        signalBus: SignalBus,
        collector: PluginSignalCollector
    ) -> Task<Void, Never> {
        let stream = signalBus.subscribe()
        return Task {
            for await event in stream {
                if case let .pluginSignalUpdated(frame) = event {
                    collector.appendSignal(frame)
                }
            }
        }
    }

    /// 在插件目录落盘指定版本的源码、清单、哈希及记录自身 PID 的可执行模拟脚本。
    private func writeRecompileMockPlugin(
        in rootDir: URL,
        rustSource: String,
        signalLine: String,
        pidFile: URL
    ) throws -> RustPluginCompileOutput {
        let pluginDir = rootDir.appendingPathComponent(CollectorsTestConstants.pluginId, isDirectory: true)
        let srcDir = pluginDir.appendingPathComponent("src", isDirectory: true)
        let binDir = pluginDir.appendingPathComponent("bin", isDirectory: true)
        try FileManager.default.createDirectory(at: srcDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: binDir, withIntermediateDirectories: true)

        try rustSource.write(to: srcDir.appendingPathComponent("main.rs"), atomically: true, encoding: .utf8)
        let manifest = makeTestPluginManifest(
            id: CollectorsTestConstants.pluginId,
            buildKind: .rustcSingle,
            topic: CollectorsTestConstants.pluginTopic
        )
        let hash = try RustPluginCompiler.computeSourceHash(pluginDir: pluginDir, buildKind: .rustcSingle)
        try JSONEncoder().encode(manifest).write(to: pluginDir.appendingPathComponent("manifest.json"))
        try "\(hash)\n".write(to: pluginDir.appendingPathComponent("source.sha256"), atomically: true, encoding: .utf8)

        let binaryURL = binDir.appendingPathComponent(CollectorsTestConstants.pluginId)
        let script = """
        #!/bin/sh
        echo $$ > '\(pidFile.path)'
        printf '%s\\n' '\(signalLine)'
        exec /bin/sleep \(CollectorsTestConstants.pluginRecompileSleepSeconds)
        """
        try script.write(to: binaryURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes(
            [.posixPermissions: CollectorsTestConstants.pluginExecutableMode],
            ofItemAtPath: binaryURL.path
        )
        return RustPluginCompileOutput(
            manifest: manifest,
            sourceHash: hash,
            binaryURL: binaryURL,
            sourcePreview: rustSource
        )
    }

    /// 轮询等待模拟插件将自身 PID 写入目标文件并返回解析后的 pid_t。
    private func waitForRecordedPID(in pidFile: URL) async throws -> pid_t {
        for _ in 0 ..< CollectorsTestConstants.pluginPollMaxSteps {
            if let text = try? String(contentsOf: pidFile, encoding: .utf8)
                .trimmingCharacters(in: .whitespacesAndNewlines),
               let pidValue = Int32(text) {
                return pid_t(pidValue)
            }
            try? await Task.sleep(nanoseconds: CollectorsTestConstants.pluginPollStepNanos)
        }
        throw SmartDesktopError.internalError("Timed out waiting for mock plugin PID file")
    }

    /// 轮询等待指定子进程彻底退出返回 true，超时则返回 false。
    private func waitUntilProcessStopped(_ pid: pid_t) async -> Bool {
        for _ in 0 ..< CollectorsTestConstants.pluginPollMaxSteps {
            if !isProcessAlive(pid) {
                return true
            }
            try? await Task.sleep(nanoseconds: CollectorsTestConstants.pluginPollStepNanos)
        }
        return !isProcessAlive(pid)
    }

    /// 轮询等待信号收集器收到指定版本号字段的插件遥测帧。
    private func waitForSignalVersion(_ version: Int64, in collector: PluginSignalCollector) async -> Bool {
        for _ in 0 ..< CollectorsTestConstants.pluginPollMaxSteps {
            let matched = collector.allSignals().contains { frame in
                if case let .object(obj) = frame.data, case let .int(val) = obj["ver"] {
                    return val == version
                }
                return false
            }
            if matched {
                return true
            }
            try? await Task.sleep(nanoseconds: CollectorsTestConstants.pluginPollStepNanos)
        }
        return false
    }

    /// 检查给定进程号当前是否仍然存活。
    private func isProcessAlive(_ pid: pid_t) -> Bool {
        kill(pid, 0) == 0
    }
}
