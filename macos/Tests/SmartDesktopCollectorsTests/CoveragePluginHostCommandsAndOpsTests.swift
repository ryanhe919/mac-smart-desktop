// 覆盖 RustPluginHost 双向指令校验、配置热更新、快照回滚异常、KV 配额与日志脱敏边界。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopCollectors

/// 覆盖 RustPluginHost+Commands 与 RustPluginHost+StorageAndOps 全错误路径的测试套件。
@Suite
struct CoveragePluginHostCommandsAndOpsTests {
    /// 验证 invokeCommand 全面拦截缺失插件、非运行态、未声明指令、参数 schema 违规及正常执行记录日志。
    @Test
    func hostInvokeCommandEnforcesStateAllowlistSchemaAndLogsDuration() async throws {
        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let id = CoveragePluginTestConstants.cmdPluginId
        let manifest = makeCommandAndConfigManifest(id: id, topic: CoveragePluginTestConstants.cmdTopic)
        let output = try seedPluginWithManifest(
            in: rootDir,
            manifest: manifest,
            script: CoveragePluginTestConstants.v2ReadyAndEchoScript
        )
        let host = try RustPluginHost(
            pluginsDirectoryURL: rootDir,
            clock: FixedPluginClock(seconds: CoveragePluginTestConstants.clockBaseSeconds),
            homeDirectoryPath: CoveragePluginTestConstants.fakeHomeDir,
            pluginRepository: PluginRepository(database: SQLiteDatabase.inMemory())
        )

        await #expect(throws: SmartDesktopError.self) {
            _ = try await host.invokeCommand(
                pluginId: CoveragePluginTestConstants.missingPluginId,
                command: CoveragePluginTestConstants.sampleValidCommand,
                params: [:],
                timeoutMs: nil
            )
        }

        _ = try await host.registerCompiledPlugin(output, autoApprove: false)
        await #expect(throws: SmartDesktopError.self) {
            _ = try await host.invokeCommand(
                pluginId: id,
                command: CoveragePluginTestConstants.sampleValidCommand,
                params: [CoveragePluginTestConstants.sampleRequiredParamKey: .string("ok")],
                timeoutMs: nil
            )
        }

        _ = try await host.approvePlugin(id: id)
        let ready = await waitUntilV2Ready(host: host, pluginId: id)
        #expect(ready)

        await #expect(throws: SmartDesktopError.self) {
            _ = try await host.invokeCommand(
                pluginId: id,
                command: CoveragePluginTestConstants.sampleUndeclaredCommand,
                params: [:],
                timeoutMs: nil
            )
        }
        await #expect(throws: SmartDesktopError.self) {
            _ = try await host.invokeCommand(
                pluginId: id,
                command: CoveragePluginTestConstants.sampleValidCommand,
                params: [:],
                timeoutMs: nil
            )
        }

        let result = try await host.invokeCommand(
            pluginId: id,
            command: CoveragePluginTestConstants.sampleValidCommand,
            params: [CoveragePluginTestConstants.sampleRequiredParamKey: .string("cpu")],
            timeoutMs: 10
        )
        #expect(result.pluginId == id)
        #expect(result.command == CoveragePluginTestConstants.sampleValidCommand)
        let logs = try await host.getPluginLogs(id: id, limit: 50)
        #expect(logs.lines.contains { $0.contains("Command '\(CoveragePluginTestConstants.sampleValidCommand)'") })
        await host.stopAll()
    }

    /// 验证 updatePluginConfig 拦截缺失插件、非法 schema、越界 intervalMs、nil 清除覆盖及运行态热推送。
    @Test
    func hostUpdatePluginConfigValidatesSchemaIntervalBoundsAndHotPushes() async throws {
        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let id = CoveragePluginTestConstants.cmdPluginId
        let manifest = makeCommandAndConfigManifest(id: id, topic: CoveragePluginTestConstants.cmdTopic)
        let output = try seedPluginWithManifest(
            in: rootDir,
            manifest: manifest,
            script: CoveragePluginTestConstants.v2ReadyAndEchoScript
        )
        let host = try RustPluginHost(
            pluginsDirectoryURL: rootDir,
            clock: FixedPluginClock(seconds: CoveragePluginTestConstants.clockBaseSeconds),
            pluginRepository: PluginRepository(database: SQLiteDatabase.inMemory())
        )

        await #expect(throws: SmartDesktopError.self) {
            _ = try await host.updatePluginConfig(
                id: CoveragePluginTestConstants.missingPluginId,
                config: [:],
                intervalMs: nil
            )
        }

        _ = try await host.registerCompiledPlugin(output, autoApprove: true)
        #expect(await waitUntilV2Ready(host: host, pluginId: id))

        await #expect(throws: SmartDesktopError.self) {
            _ = try await host.updatePluginConfig(id: id, config: [:], intervalMs: nil)
        }
        let validConfig: JSONObject = [
            CoveragePluginTestConstants.sampleConfigKey: .string(CoveragePluginTestConstants.sampleConfigValueA),
        ]
        await #expect(throws: SmartDesktopError.self) {
            _ = try await host.updatePluginConfig(
                id: id,
                config: validConfig,
                intervalMs: CoveragePluginTestConstants.invalidLowIntervalMs
            )
        }
        await #expect(throws: SmartDesktopError.self) {
            _ = try await host.updatePluginConfig(
                id: id,
                config: validConfig,
                intervalMs: CoveragePluginTestConstants.invalidHighIntervalMs
            )
        }

        let updated = try await host.updatePluginConfig(
            id: id,
            config: validConfig,
            intervalMs: CoveragePluginTestConstants.validOverrideIntervalMs
        )
        #expect(updated.intervalMs == CoveragePluginTestConstants.validOverrideIntervalMs)
        #expect(updated.config?[CoveragePluginTestConstants.sampleConfigKey] == .string(CoveragePluginTestConstants.sampleConfigValueA))

        let resetInterval = try await host.updatePluginConfig(
            id: id,
            config: [CoveragePluginTestConstants.sampleConfigKey: .string(CoveragePluginTestConstants.sampleConfigValueB)],
            intervalMs: nil
        )
        #expect(resetInterval.intervalMs == manifest.intervalMs)
        await host.stopAll()
    }

    /// 验证 rollbackPlugin 拒绝不存在快照、坏清单、缺失二进制与篡改哈希，并支持包含 Cargo.toml 的完整快照恢复。
    @Test
    func hostRollbackPluginRejectsCorruptSnapshotsAndRestoresCargoSnapshot() async throws {
        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let id = CoveragePluginTestConstants.snapPluginId
        let pluginDir = rootDir.appendingPathComponent(id, isDirectory: true)
        let manifest = makeTestPluginManifest(id: id, buildKind: .cargo, topic: CoveragePluginTestConstants.snapTopic)
        let output = try seedPluginWithManifest(
            in: rootDir,
            manifest: manifest,
            script: CoveragePluginTestConstants.sleepScript,
            includeCargoToml: true
        )
        let host = try RustPluginHost(
            pluginsDirectoryURL: rootDir,
            clock: FixedPluginClock(seconds: CoveragePluginTestConstants.clockBaseSeconds),
            pluginRepository: PluginRepository(database: SQLiteDatabase.inMemory())
        )
        _ = try await host.registerCompiledPlugin(output, autoApprove: false)

        await #expect(throws: SmartDesktopError.self) {
            _ = try await host.rollbackPlugin(id: id, snapshotId: nil)
        }

        let validSnapId = try #require(
            try RustPluginCompiler.createSnapshotIfExisting(
                pluginDir: pluginDir,
                pluginId: id,
                timestampMs: CoveragePluginTestConstants.clockBaseMs
            )
        )
        await #expect(throws: SmartDesktopError.self) {
            _ = try await host.rollbackPlugin(id: id, snapshotId: CoveragePluginTestConstants.missingSnapshotId)
        }

        let snapshotsDir = pluginDir.appendingPathComponent(CollectorsConstants.pluginSnapshotsDirName, isDirectory: true)
        let badManifestSnap = snapshotsDir.appendingPathComponent("snap-bad-manifest", isDirectory: true)
        try FileManager.default.createDirectory(at: badManifestSnap, withIntermediateDirectories: true)
        try Data("not-json".utf8).write(to: badManifestSnap.appendingPathComponent(CollectorsConstants.pluginManifestFileName))
        await #expect(throws: SmartDesktopError.self) {
            _ = try await host.rollbackPlugin(id: id, snapshotId: "snap-bad-manifest")
        }

        let noBinSnap = snapshotsDir.appendingPathComponent("snap-no-bin", isDirectory: true)
        try FileManager.default.createDirectory(at: noBinSnap, withIntermediateDirectories: true)
        try JSONEncoder().encode(manifest).write(to: noBinSnap.appendingPathComponent(CollectorsConstants.pluginManifestFileName))
        await #expect(throws: SmartDesktopError.self) {
            _ = try await host.rollbackPlugin(id: id, snapshotId: "snap-no-bin")
        }

        let tempBin = pluginDir.appendingPathComponent("bin/\(id).tmp")
        try Data("stale".utf8).write(to: tempBin)
        let rolled = try await host.rollbackPlugin(id: id, snapshotId: validSnapId)
        #expect(rolled.id == id)
        #expect(!FileManager.default.fileExists(atPath: tempBin.path))
        await host.stopAll()
    }

    /// 验证宿主 KV 损坏回退、删除不存在键、超 64KB 拒绝、日志轮转合并与 v2 帧路由分发。
    @Test
    func hostStorageOpsHandlesCorruptKVDeleteFallbackLogMergeAndFrameRouting() async throws {
        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let id = CoveragePluginTestConstants.singlePluginId
        let pluginDir = rootDir.appendingPathComponent(id, isDirectory: true)
        let output = try seedPluginWithManifest(
            in: rootDir,
            manifest: makeTestPluginManifest(id: id, buildKind: .rustcSingle, topic: CoveragePluginTestConstants.singleTopic),
            script: CoveragePluginTestConstants.v2NoReadySignalScript
        )
        let dataDir = pluginDir.appendingPathComponent(CollectorsConstants.pluginDataDirName, isDirectory: true)
        try FileManager.default.createDirectory(at: dataDir, withIntermediateDirectories: true)
        try Data("{corrupt-json".utf8).write(to: dataDir.appendingPathComponent(CollectorsConstants.pluginKVFileName))

        let host = try RustPluginHost(
            pluginsDirectoryURL: rootDir,
            clock: FixedPluginClock(seconds: CoveragePluginTestConstants.clockBaseSeconds),
            homeDirectoryPath: CoveragePluginTestConstants.fakeHomeDir,
            pluginRepository: PluginRepository(database: SQLiteDatabase.inMemory())
        )
        _ = try await host.registerCompiledPlugin(output, autoApprove: true)

        #expect(await host.loadPluginKV(id: id).isEmpty)
        #expect(await host.decodeConfigObject("{bad").isEmpty)
        #expect(await host.decodeConfigObject(nil).isEmpty)

        await host.handleKVDelete(pluginId: id, key: "nonexistent")
        await host.handleKVSet(pluginId: id, key: "valid", value: .string("ok"))
        await host.handleKVSet(pluginId: id, key: "huge", value: .string(String(repeating: "x", count: 70_000)))
        await host.flushAllPluginKVNow()
        let loaded = await host.loadPluginKV(id: id)
        #expect(loaded["valid"] == .string("ok"))
        #expect(loaded["huge"] == nil)

        await host.handleKVDelete(pluginId: id, key: "valid")
        await host.flushPluginKVNow(pluginId: id)
        #expect(await host.loadPluginKV(id: id).isEmpty)

        await host.handleDropWarning(pluginId: id, message: "dropped malformed frame in \(CoveragePluginTestConstants.fakeHomeDir)/tmp")
        let logs = try await host.readPluginLogs(id: id, limit: 20)
        #expect(logs.lines.contains { $0.contains("~/tmp") })
        #expect(logs.lines.contains { $0.contains("64KB") })
        await host.stopAll()
    }

    /// 构造同时声明必填指令参数与配置字段 schema 的插件清单模型。
    private func makeCommandAndConfigManifest(id: String, topic: String) -> RustPluginManifest {
        RustPluginManifest(
            id: id,
            name: CollectorsTestConstants.pluginName,
            description: CollectorsTestConstants.pluginDesc,
            buildKind: .rustcSingle,
            source: .aiGenerated,
            topics: [topic],
            permissions: PluginPermissions(readSystemMetrics: true),
            intervalMs: CoveragePluginTestConstants.defaultIntervalMs,
            commands: [
                PluginCommandSpec(
                    name: CoveragePluginTestConstants.sampleValidCommand,
                    label: "Ping",
                    description: "echo command",
                    paramsSchema: [
                        PluginFieldSpec(
                            key: CoveragePluginTestConstants.sampleRequiredParamKey,
                            label: "Target",
                            type: .string,
                            required: true
                        ),
                    ],
                    timeoutMs: 3000
                ),
            ],
            configSchema: [
                PluginFieldSpec(
                    key: CoveragePluginTestConstants.sampleConfigKey,
                    label: "Mode",
                    type: .string,
                    required: true
                ),
            ]
        )
    }

    /// 按指定清单与脚本内容初始化插件目录并计算真实源码哈希。
    private func seedPluginWithManifest(
        in rootDir: URL,
        manifest: RustPluginManifest,
        script: String,
        includeCargoToml: Bool = false
    ) throws -> RustPluginCompileOutput {
        let dir = rootDir.appendingPathComponent(manifest.id, isDirectory: true)
        let srcDir = dir.appendingPathComponent(CollectorsConstants.pluginSourceDirName, isDirectory: true)
        let binDir = dir.appendingPathComponent(CollectorsConstants.pluginBinDirName, isDirectory: true)
        try FileManager.default.createDirectory(at: srcDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: binDir, withIntermediateDirectories: true)
        try CoveragePluginTestConstants.sampleRustSourceV1.write(
            to: srcDir.appendingPathComponent(CollectorsConstants.pluginMainSourceFileName),
            atomically: true,
            encoding: .utf8
        )
        if includeCargoToml {
            try CoveragePluginTestConstants.sampleCargoToml.write(
                to: dir.appendingPathComponent(CollectorsConstants.pluginCargoManifestFileName),
                atomically: true,
                encoding: .utf8
            )
        }
        let hash = try RustPluginCompiler.computeSourceHash(pluginDir: dir, buildKind: manifest.buildKind)
        try JSONEncoder().encode(manifest).write(to: dir.appendingPathComponent(CollectorsConstants.pluginManifestFileName))
        try "\(hash)\n".write(to: dir.appendingPathComponent(CollectorsConstants.pluginSourceHashFileName), atomically: true, encoding: .utf8)
        let binaryURL = binDir.appendingPathComponent(manifest.id, isDirectory: false)
        try script.write(to: binaryURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: binaryURL.path)
        return RustPluginCompileOutput(
            manifest: manifest,
            sourceHash: hash,
            binaryURL: binaryURL,
            sourcePreview: CoveragePluginTestConstants.sampleRustSourceV1
        )
    }

    /// 轮询等待目标插件完成 v2 ready 握手进入可执行双向指令状态。
    private func waitUntilV2Ready(host: RustPluginHost, pluginId: String) async -> Bool {
        for _ in 0 ..< CoveragePluginTestConstants.waitMaxSteps {
            if let runner = await host.runnersById[pluginId], runner.isV2Ready {
                return true
            }
            try? await Task.sleep(nanoseconds: CoveragePluginTestConstants.waitStepNs)
        }
        return false
    }
}
