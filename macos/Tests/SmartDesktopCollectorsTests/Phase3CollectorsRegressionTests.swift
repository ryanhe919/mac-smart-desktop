// 验证阶段三 RustPluginHost 重启后恢复持久化诊断字段及 readPluginLogs 统一 200 行上限约束。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopCollectors

/// 覆盖阶段三 RustPluginHost 状态持久化恢复与日志上限统一约束的回归测试套件。
@Suite
struct Phase3CollectorsRegressionTests {
    /// 验证重启后新 RustPluginHost 实例扫描本地插件时准确恢复 SQLite 中落盘的 lastError 与 lastSignalAt。
    @Test
    func rustPluginHostRestoresPersistedLastErrorAndLastSignalAtAcrossRestart() async throws {
        let rootDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let db = try SQLiteDatabase.inMemory()
        let repo = PluginRepository(database: db)
        let id = CollectorsTestConstants.phase3PluginId
        let output = try seedCustomScriptPlugin(
            in: rootDir,
            id: id,
            topic: CollectorsTestConstants.phase3PluginTopic,
            source: CollectorsTestConstants.pluginSourceBody,
            script: "#!/bin/sh\nsleep 5\n"
        )
        let firstHost = RustPluginHost(
            pluginsDirectoryURL: rootDir,
            clock: FixedPluginClock(seconds: CollectorsTestConstants.pluginClockSeconds),
            homeDirectoryPath: CollectorsTestConstants.pluginFakeHomeDir,
            pluginRepository: repo
        )
        await firstHost.setPaused(true)
        _ = try await firstHost.registerCompiledPlugin(output, autoApprove: true)

        var record = try #require(try repo.fetch(id: id))
        record.lastError = CollectorsTestConstants.phase3PersistedError
        record.lastSignalAt = CollectorsTestConstants.phase3PersistedLastSignalAt
        try repo.upsert(record)
        await firstHost.stopAll()

        let restartedHost = RustPluginHost(
            pluginsDirectoryURL: rootDir,
            clock: FixedPluginClock(seconds: CollectorsTestConstants.pluginClockSeconds),
            homeDirectoryPath: CollectorsTestConstants.pluginFakeHomeDir,
            pluginRepository: repo
        )
        await restartedHost.setPaused(true)
        let scan = await restartedHost.scanLocalPlugins()
        let restored = try #require(scan.plugins.first { $0.id == id })
        #expect(restored.approvalState == .approved)
        #expect(restored.lastError == CollectorsTestConstants.phase3PersistedError)
        #expect(restored.lastSignalAt == CollectorsTestConstants.phase3PersistedLastSignalAt)
        await restartedHost.stopAll()
    }

    /// 验证 readPluginLogs 与 getPluginLogs 统一将超限查询钳制至 CoreConstants.pluginLogsMaxLimit 并保留最新尾部。
    @Test
    func readPluginLogsAndGetPluginLogsEnforceUnifiedTwoHundredLineCeiling() async throws {
        let rootDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let db = try SQLiteDatabase.inMemory()
        let repo = PluginRepository(database: db)
        let id = CollectorsTestConstants.phase3PluginId
        let output = try seedCustomScriptPlugin(
            in: rootDir,
            id: id,
            topic: CollectorsTestConstants.phase3PluginTopic,
            source: CollectorsTestConstants.pluginSourceBody,
            script: "#!/bin/sh\nsleep 2\n"
        )
        let host = RustPluginHost(
            pluginsDirectoryURL: rootDir,
            clock: FixedPluginClock(seconds: CollectorsTestConstants.pluginClockSeconds),
            homeDirectoryPath: CollectorsTestConstants.pluginFakeHomeDir,
            pluginRepository: repo
        )
        _ = try await host.registerCompiledPlugin(output, autoApprove: false)

        let logsDir = rootDir
            .appendingPathComponent(id, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.pluginLogsDirName, isDirectory: true)
        try FileManager.default.createDirectory(at: logsDir, withIntermediateDirectories: true)
        let allLines = (1 ... CollectorsTestConstants.phase3TotalLogLines).map {
            "\(CollectorsTestConstants.phase3LogLinePrefix)\($0)"
        }
        try allLines.joined(separator: "\n").write(
            to: logsDir.appendingPathComponent(CollectorsConstants.pluginLogFileName),
            atomically: true,
            encoding: .utf8
        )

        let expectedFirstKept = "\(CollectorsTestConstants.phase3LogLinePrefix)\(CollectorsTestConstants.phase3TotalLogLines - CoreConstants.pluginLogsMaxLimit + 1)"
        let expectedLastKept = "\(CollectorsTestConstants.phase3LogLinePrefix)\(CollectorsTestConstants.phase3TotalLogLines)"

        let readResult = try await host.readPluginLogs(id: id, limit: CollectorsTestConstants.phase3OverCeilingLimit)
        #expect(readResult.lines.count == CoreConstants.pluginLogsMaxLimit)
        #expect(readResult.truncated == true)
        #expect(readResult.lines.first == expectedFirstKept)
        #expect(readResult.lines.last == expectedLastKept)

        let commandResult = try await host.getPluginLogs(id: id, limit: CollectorsTestConstants.phase3OverCeilingLimit)
        #expect(commandResult.lines.count == CoreConstants.pluginLogsMaxLimit)
        #expect(commandResult.truncated == true)
        #expect(commandResult.lines.last == expectedLastKept)
        await host.stopAll()
    }

    /// 创建单个回归测试独占的临时插件根目录。
    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
            CollectorsTestConstants.phase3TempDirPrefix + UUID().uuidString,
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
}
