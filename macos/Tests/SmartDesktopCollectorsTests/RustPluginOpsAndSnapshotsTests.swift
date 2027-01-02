// 验证托管 KV 64KB/64 键配额与防抖落盘、轮转日志、三份快照 FIFO、防篡改回滚与孤儿插件暂停。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopCollectors

/// 覆盖插件分层存储、轮转日志、版本快照回滚与孤儿自动暂停运维特性的测试套件。
@Suite
struct RustPluginOpsAndSnapshotsTests {
    /// 验证托管 KV 支持防抖落盘、删除持久化并严格强制 64 键与 64KB 总字节上限。
    @Test
    func hostManagedKVEnforcesKeyAndByteQuotasWithDebouncedPersistence() async throws {
        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let host = try await makeRegisteredOpsHost(in: rootDir)
        let pluginId = CollectorsTestConstants.stage1OpsPluginId
        let kvFile = rootDir
            .appendingPathComponent(pluginId, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.pluginDataDirName, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.pluginKVFileName)

        await host.handleKVSet(pluginId: pluginId, key: "theme", value: .string("dark"))
        try? await Task.sleep(nanoseconds: CollectorsTestConstants.stage1KVDebounceWaitNanos)
        #expect(FileManager.default.fileExists(atPath: kvFile.path))
        #expect(try readKVFile(at: kvFile)["theme"] == .string("dark"))

        let oversized = String(repeating: "a", count: CollectorsTestConstants.stage1KVOversizedValueLen)
        await host.handleKVSet(pluginId: pluginId, key: "too_big", value: .string(oversized))
        await host.flushPluginKVNow(pluginId: pluginId)
        #expect(try readKVFile(at: kvFile)["too_big"] == nil)

        for idx in 1 ..< CollectorsConstants.pluginKVMaxKeys {
            await host.handleKVSet(pluginId: pluginId, key: "k\(idx)", value: .int(Int64(idx)))
        }
        await host.handleKVSet(pluginId: pluginId, key: "k_overflow", value: .int(999))
        await host.handleKVDelete(pluginId: pluginId, key: "theme")
        await host.flushPluginKVNow(pluginId: pluginId)

        let finalKV = try readKVFile(at: kvFile)
        #expect(finalKV["k_overflow"] == nil)
        #expect(finalKV["theme"] == nil)
        #expect(finalKV.count == CollectorsConstants.pluginKVMaxKeys - 1)
    }

    /// 验证插件运行日志触发 256KB 单文件轮转、脱敏主目录、每秒 20 行限流并跨两代文件截断读取。
    @Test
    func pluginLogsRotateAtSizeLimitRedactHomeRateLimitAndReportTruncation() async throws {
        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let host = try await makeRegisteredOpsHost(in: rootDir)
        let pluginId = CollectorsTestConstants.stage1OpsPluginId
        let sameSecondTs = CollectorsTestConstants.pluginClockMs

        for idx in 0 ..< (CollectorsConstants.pluginLogMaxLinesPerSecond + 5) {
            await host.appendPluginLog(
                pluginId: pluginId,
                level: "info",
                message: "burst-\(idx) \(CollectorsTestConstants.pluginFakeHomeDir)/secret",
                ts: sameSecondTs
            )
        }
        let afterBurst = try await host.readPluginLogs(id: pluginId, limit: 100)
        #expect(afterBurst.lines.count == CollectorsConstants.pluginLogMaxLinesPerSecond)
        #expect(afterBurst.lines.allSatisfy { !$0.contains(CollectorsTestConstants.pluginFakeHomeDir) && $0.contains("~/secret") })

        let longChunk = String(repeating: "L", count: CollectorsTestConstants.stage1LogRotationLineLen)
        for idx in 0 ..< CollectorsTestConstants.stage1LogRotationCount {
            let ts = sameSecondTs + Int64(idx + 1) * Int64(CoreConstants.millisecondsPerSecond)
            await host.appendPluginLog(pluginId: pluginId, level: "info", message: "rot-\(idx)-\(longChunk)", ts: ts)
        }
        let logsDir = rootDir
            .appendingPathComponent(pluginId, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.pluginLogsDirName, isDirectory: true)
        #expect(FileManager.default.fileExists(atPath: logsDir.appendingPathComponent(CollectorsConstants.pluginLogRotatedFileName).path))
        #expect(FileManager.default.fileExists(atPath: logsDir.appendingPathComponent(CollectorsConstants.pluginLogFileName).path))

        let tail = try await host.readPluginLogs(id: pluginId, limit: CollectorsTestConstants.stage1LogTailLimit)
        #expect(tail.truncated)
        #expect(tail.lines.count == CollectorsTestConstants.stage1LogTailLimit)
        #expect(tail.lines.last?.contains("rot-\(CollectorsTestConstants.stage1LogRotationCount - 1)-") == true)
    }

    /// 验证 snapshots 目录按 FIFO 最多保留 3 份，rollbackPlugin 拒绝篡改快照并可正常恢复历史版本。
    @Test
    func snapshotsEnforceThreeEntryFIFOAndRollbackVerifiesHashBeforeRestoring() async throws {
        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let db = try SQLiteDatabase.inMemory()
        let repo = PluginRepository(database: db)
        let pluginId = CollectorsTestConstants.stage1SnapPluginId
        let pluginDir = rootDir.appendingPathComponent(pluginId, isDirectory: true)
        let v1Output = try seedCustomScriptPlugin(
            in: rootDir,
            id: pluginId,
            topic: CollectorsTestConstants.stage1SnapTopic,
            source: CollectorsTestConstants.stage1SnapV1Source,
            script: "#!/bin/sh\nsleep 5\n"
        )
        let listed = try createFourSnapshotsAndVerifyFIFO(pluginDir: pluginDir, pluginId: pluginId)

        let v2Output = try seedCustomScriptPlugin(
            in: rootDir,
            id: pluginId,
            topic: CollectorsTestConstants.stage1SnapTopic,
            source: CollectorsTestConstants.stage1SnapV2Source,
            script: "#!/bin/sh\nsleep 5\n"
        )
        let host = RustPluginHost(
            pluginsDirectoryURL: rootDir,
            clock: FixedPluginClock(seconds: CollectorsTestConstants.pluginClockSeconds),
            homeDirectoryPath: CollectorsTestConstants.pluginFakeHomeDir,
            pluginRepository: repo
        )
        _ = try await host.registerCompiledPlugin(v2Output, autoApprove: true)

        try await assertTamperedSnapshotRejected(host: host, pluginDir: pluginDir, pluginId: pluginId, snapshotId: #require(listed.last))

        let validSnapId = try #require(listed.first)
        let rolledBack = try await host.rollbackPlugin(id: pluginId, snapshotId: validSnapId)
        #expect(rolledBack.sourceHash == v1Output.sourceHash)
        #expect(rolledBack.status == .running)
        #expect(try String(contentsOf: pluginDir.appendingPathComponent("src/main.rs"), encoding: .utf8) == CollectorsTestConstants.stage1SnapV1Source)
        #expect(try repo.fetch(id: pluginId)?.activeSnapshotId == validSnapId)
        await host.stopAll()
    }

    /// 验证 pauseOrphanPluginsIfNeeded 仅暂停无引用的 aiGenerated 插件，保留已引用与 userLocal 插件运行。
    @Test
    func pauseOrphanPluginsPausesOnlyUnreferencedAIGeneratedPlugins() async throws {
        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let host = try RustPluginHost(
            pluginsDirectoryURL: rootDir,
            clock: FixedPluginClock(seconds: CollectorsTestConstants.pluginClockSeconds),
            homeDirectoryPath: CollectorsTestConstants.pluginFakeHomeDir,
            pluginRepository: PluginRepository(database: SQLiteDatabase.inMemory())
        )
        let seeds: [(id: String, topic: String, source: PluginSource)] = [
            (CollectorsTestConstants.stage1OrphanAIId, CollectorsTestConstants.stage1OrphanAITopic, .aiGenerated),
            (CollectorsTestConstants.stage1ActiveAIId, CollectorsTestConstants.stage1ActiveAITopic, .aiGenerated),
            (CollectorsTestConstants.stage1LocalUserId, CollectorsTestConstants.stage1LocalUserTopic, .local),
        ]
        for seed in seeds {
            let output = try seedCustomScriptPlugin(
                in: rootDir,
                id: seed.id,
                topic: seed.topic,
                source: CollectorsTestConstants.pluginSourceBody,
                script: "#!/bin/sh\nsleep 5\n",
                pluginSource: seed.source
            )
            _ = try await host.registerCompiledPlugin(output, autoApprove: true)
        }

        let pausedIds = await host.pauseOrphanPluginsIfNeeded(referencedPluginIds: [CollectorsTestConstants.stage1ActiveAIId])
        #expect(pausedIds == [CollectorsTestConstants.stage1OrphanAIId])

        let plugins = await host.listPlugins()
        let orphanState = try #require(plugins.first { $0.id == CollectorsTestConstants.stage1OrphanAIId })
        let activeState = try #require(plugins.first { $0.id == CollectorsTestConstants.stage1ActiveAIId })
        let localState = try #require(plugins.first { $0.id == CollectorsTestConstants.stage1LocalUserId })
        #expect(!orphanState.enabled && orphanState.status == .stopped)
        #expect(activeState.enabled && activeState.status == .running)
        #expect(localState.enabled && localState.status == .running)
        await host.stopAll()
    }

    /// 构造并注册用于 KV 与轮转日志测试的宿主实例。
    private func makeRegisteredOpsHost(in rootDir: URL) async throws -> RustPluginHost {
        let output = try seedCustomScriptPlugin(
            in: rootDir,
            id: CollectorsTestConstants.stage1OpsPluginId,
            topic: CollectorsTestConstants.stage1OpsTopic,
            source: CollectorsTestConstants.pluginSourceBody,
            script: "#!/bin/sh\nsleep 2\n"
        )
        let host = try RustPluginHost(
            pluginsDirectoryURL: rootDir,
            clock: FixedPluginClock(seconds: CollectorsTestConstants.pluginClockSeconds),
            homeDirectoryPath: CollectorsTestConstants.pluginFakeHomeDir,
            pluginRepository: PluginRepository(database: SQLiteDatabase.inMemory())
        )
        _ = try await host.registerCompiledPlugin(output, autoApprove: false)
        return host
    }

    /// 解码磁盘上的插件托管 KV JSON 文件内容。
    private func readKVFile(at url: URL) throws -> [String: JSONValue] {
        try JSONDecoder().decode([String: JSONValue].self, from: Data(contentsOf: url))
    }

    /// 顺序创建四份快照并断言 FIFO 仅保留最新三份。
    private func createFourSnapshotsAndVerifyFIFO(pluginDir: URL, pluginId: String) throws -> [String] {
        var created: [String] = []
        for idx in 0 ..< (CollectorsConstants.pluginMaxSnapshots + 1) {
            let ts = CollectorsTestConstants.stage1SnapBaseTsMs + Int64(idx) * CollectorsTestConstants.stage1SnapStepTsMs
            if let snapId = try RustPluginCompiler.createSnapshotIfExisting(pluginDir: pluginDir, pluginId: pluginId, timestampMs: ts) {
                created.append(snapId)
            }
        }
        let listed = RustPluginCompiler.listSnapshotIds(in: pluginDir)
        #expect(listed.count == CollectorsConstants.pluginMaxSnapshots)
        #expect(!listed.contains(created[0]))
        #expect(listed.first == created.last)
        return listed
    }

    /// 篡改指定快照源码并断言 rollbackPlugin 拒绝回滚且不破坏当前主目录源码。
    private func assertTamperedSnapshotRejected(
        host: RustPluginHost,
        pluginDir: URL,
        pluginId: String,
        snapshotId: String
    ) async throws {
        let tamperedMain = pluginDir
            .appendingPathComponent(CollectorsConstants.pluginSnapshotsDirName, isDirectory: true)
            .appendingPathComponent(snapshotId, isDirectory: true)
            .appendingPathComponent("src/main.rs")
        try CollectorsTestConstants.pluginTamperedSourceBody.write(to: tamperedMain, atomically: true, encoding: .utf8)
        do {
            _ = try await host.rollbackPlugin(id: pluginId, snapshotId: snapshotId)
            Issue.record("Expected pluginRollbackFailed for tampered snapshot")
        } catch let error as SmartDesktopError {
            #expect(error.code == .pluginRollbackFailed)
        }
        let stillV2 = try String(contentsOf: pluginDir.appendingPathComponent("src/main.rs"), encoding: .utf8)
        #expect(stillV2 == CollectorsTestConstants.stage1SnapV2Source)
    }
}
