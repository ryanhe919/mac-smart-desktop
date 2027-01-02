// 验证实编 sd_plugin_sdk v2 双向命令全链路、热配置持久化推送、日志钳制与回滚错误映射。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopCollectors

/// 覆盖 Stage 4 双向插件通信全链路、配置热更新、日志行数钳制与回滚领域错误映射的测试套件。
@Suite
struct RustPluginStage4BidirectionalTests {
    /// 实编实跑 sd_plugin_sdk v2 插件，验证命令成功、业务失败、panic 恢复、限流旁路、超时取消、并发熔断、热配置与崩溃唤醒。
    @Test
    func realV2SDKPluginEndToEndCommandsHotConfigTimeoutBusyAndCrashWakeup() async throws {
        let toolchain = await RustToolchainDetector().detect()
        guard toolchain.available else {
            return
        }
        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let db = try SQLiteDatabase.inMemory()
        let repo = PluginRepository(database: db)
        let host = try await compileRegisterAndBootV2Plugin(in: rootDir, repo: repo)
        defer {
            Task { await host.stopAll() }
        }

        try await assertSuccessBusinessErrorPanicAndThrottleBypass(host: host)
        try await assertHotConfigUpdatePersistsWithoutRestart(host: host, repo: repo)
        try await assertTimeoutCancelAndConcurrencyBusyLimit(host: host)
        try await assertAbnormalExitWakesPendingContinuation(host: host)
        await host.stopAll()
    }

    /// 验证 getPluginLogs 对低于 1 与高于 200 的条数参数严格钳制在 1...200 闭区间并正确设置 truncated。
    @Test
    func getPluginLogsClampsLimitToBoundsAndReportsTruncation() async throws {
        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let host = try await makeRegisteredStage4OpsHost(in: rootDir)
        let pluginId = CollectorsTestConstants.stage4OpsPluginId
        let baseTs = CollectorsTestConstants.pluginClockMs
        for idx in 0 ..< CollectorsTestConstants.stage4LogsOverflowCount {
            let ts = baseTs + Int64(idx) * Int64(CoreConstants.millisecondsPerSecond)
            await host.appendPluginLog(pluginId: pluginId, level: "info", message: "log-line-\(idx)", ts: ts)
        }

        let clampedLow = try await host.getPluginLogs(id: pluginId, limit: CollectorsTestConstants.stage4LogsZeroLimit)
        #expect(clampedLow.pluginId == pluginId)
        #expect(clampedLow.lines.count == CoreConstants.pluginLogsMinLimit)
        #expect(clampedLow.truncated)

        let clampedHigh = try await host.getPluginLogs(id: pluginId, limit: CollectorsTestConstants.stage4LogsOverLimit)
        #expect(clampedHigh.lines.count == CoreConstants.pluginLogsMaxLimit)
        #expect(clampedHigh.truncated)
        #expect(clampedHigh.lines.last?.contains("log-line-\(CollectorsTestConstants.stage4LogsOverflowCount - 1)") == true)
    }

    /// 验证 rollbackPlugin 在无快照与未知快照标识场景下统一映射为 pluginRollbackFailed 错误码。
    @Test
    func rollbackPluginMapsMissingSnapshotsToPluginRollbackFailed() async throws {
        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let host = try await makeRegisteredStage4OpsHost(in: rootDir)
        let pluginId = CollectorsTestConstants.stage4OpsPluginId

        do {
            _ = try await host.rollbackPlugin(id: pluginId, snapshotId: nil)
            Issue.record("Expected pluginRollbackFailed when no snapshots exist")
        } catch let error as SmartDesktopError {
            #expect(error.code == .pluginRollbackFailed)
        }

        do {
            _ = try await host.rollbackPlugin(id: pluginId, snapshotId: CollectorsTestConstants.stage4MissingSnapshotId)
            Issue.record("Expected pluginRollbackFailed for unknown snapshotId")
        } catch let error as SmartDesktopError {
            #expect(error.code == .pluginRollbackFailed)
        }
    }

    /// 编译并启动携带完整 commands 与 configSchema 的真实 v2 SDK 插件并等待 ready 握手就绪。
    private func compileRegisterAndBootV2Plugin(in rootDir: URL, repo: PluginRepository) async throws -> RustPluginHost {
        let compiler = RustPluginCompiler(pluginsDirectoryURL: rootDir)
        let manifest = makeV2BidirManifest()
        let compiled = try await compiler.compile(
            RustPluginCompileRequest(manifest: manifest, rustSource: CollectorsTestConstants.stage4BidirPluginSource)
        )
        let host = RustPluginHost(
            pluginsDirectoryURL: rootDir,
            clock: FixedPluginClock(seconds: CollectorsTestConstants.pluginClockSeconds),
            homeDirectoryPath: CollectorsTestConstants.pluginFakeHomeDir,
            pluginRepository: repo
        )
        _ = try await host.registerCompiledPlugin(compiled, autoApprove: true)
        await waitUntilV2Ready(host: host, pluginId: manifest.id)
        return host
    }

    /// 轮询等待宿主收到插件 ready 握手并将协议版本置为 2。
    private func waitUntilV2Ready(host: RustPluginHost, pluginId: String) async {
        for _ in 0 ..< CollectorsTestConstants.stage4ReadyWaitMaxSteps {
            if let summary = await host.listPlugins().first(where: { $0.id == pluginId }),
               summary.protocolVersion == CollectorsConstants.pluginProtocolVersionV2 {
                return
            }
            try? await Task.sleep(nanoseconds: CollectorsTestConstants.stage4ReadyPollNanos)
        }
    }

    /// 验证双向命令成功、业务错误、panic 隔离恢复以及 response 帧旁路信号限流。
    private func assertSuccessBusinessErrorPanicAndThrottleBypass(host: RustPluginHost) async throws {
        let id = CollectorsTestConstants.stage4BidirPluginId
        let okRes = try await host.invokeCommand(
            pluginId: id,
            command: "echo",
            params: ["msg": .string("hello")],
            timeoutMs: CollectorsTestConstants.stage4NormalCommandTimeoutMs
        )
        #expect(okRes.pluginId == id)
        #expect(okRes.command == "echo")
        #expect(okRes.data["echo"] == .string("hello"))
        #expect(okRes.data["tag"] == .string("initial"))
        #expect(okRes.durationMs >= 0)

        do {
            _ = try await host.invokeCommand(pluginId: id, command: "fail_biz", params: [:], timeoutMs: nil)
            Issue.record("Expected pluginCommandFailed for business error")
        } catch let error as SmartDesktopError {
            #expect(error.code == .pluginCommandFailed)
            #expect(error.userMessage.contains("BIZ_REJECTED"))
        }

        do {
            _ = try await host.invokeCommand(pluginId: id, command: "panic_boom", params: [:], timeoutMs: nil)
            Issue.record("Expected pluginCommandFailed for plugin panic")
        } catch let error as SmartDesktopError {
            #expect(error.code == .pluginCommandFailed)
            #expect(error.userMessage.contains("PLUGIN_PANIC"))
        }

        let bypassRes = try await host.invokeCommand(pluginId: id, command: "burst_and_reply", params: [:], timeoutMs: nil)
        #expect(bypassRes.data["bypassed"] == .bool(true))
    }

    /// 验证 updatePluginConfig 持久化至 SQLite 并热推送 config.updated 免重启生效。
    private func assertHotConfigUpdatePersistsWithoutRestart(host: RustPluginHost, repo: PluginRepository) async throws {
        let id = CollectorsTestConstants.stage4BidirPluginId
        let updated = try await host.updatePluginConfig(
            id: id,
            config: ["tag": .string(CollectorsTestConstants.stage4HotConfigTag)],
            intervalMs: CollectorsTestConstants.stage4HotConfigIntervalMs
        )
        #expect(updated.config?["tag"] == .string(CollectorsTestConstants.stage4HotConfigTag))
        #expect(updated.intervalMs == CollectorsTestConstants.stage4HotConfigIntervalMs)
        let persisted = try #require(try repo.fetch(id: id))
        #expect(persisted.intervalOverride == CollectorsTestConstants.stage4HotConfigIntervalMs)
        #expect(persisted.configJSON.contains(CollectorsTestConstants.stage4HotConfigTag))

        let echoAfterHotUpdate = try await host.invokeCommand(
            pluginId: id,
            command: "echo",
            params: ["msg": .string("after-hot")],
            timeoutMs: CollectorsTestConstants.stage4NormalCommandTimeoutMs
        )
        #expect(echoAfterHotUpdate.data["tag"] == .string(CollectorsTestConstants.stage4HotConfigTag))
        #expect(echoAfterHotUpdate.data["changes"] == .int(1))
    }

    /// 验证慢命令超时触发 cancel 抛出 pluginCommandTimeout 以及超过 8 并发抛出 PLUGIN_BUSY。
    private func assertTimeoutCancelAndConcurrencyBusyLimit(host: RustPluginHost) async throws {
        let id = CollectorsTestConstants.stage4BidirPluginId
        do {
            _ = try await host.invokeCommand(
                pluginId: id,
                command: "slow_cancel",
                params: ["delayMs": .int(CollectorsTestConstants.stage4SlowCancelDelayMs)],
                timeoutMs: CollectorsTestConstants.stage4MinCommandTimeoutMs
            )
            Issue.record("Expected pluginCommandTimeout for slow command")
        } catch let error as SmartDesktopError {
            #expect(error.code == .pluginCommandTimeout)
        }

        let afterTimeout = try await host.invokeCommand(
            pluginId: id,
            command: "echo",
            params: ["msg": .string("alive")],
            timeoutMs: CollectorsTestConstants.stage4NormalCommandTimeoutMs
        )
        #expect(afterTimeout.data["echo"] == .string("alive"))

        let busySeen = await withTaskGroup(of: String?.self) { group -> Bool in
            for _ in 0 ..< CollectorsTestConstants.stage4BusyTotalRequests {
                group.addTask {
                    do {
                        _ = try await host.invokeCommand(
                            pluginId: id,
                            command: "hold",
                            params: ["delayMs": .int(CollectorsTestConstants.stage4HoldDelayMs)],
                            timeoutMs: CollectorsTestConstants.stage4NormalCommandTimeoutMs
                        )
                        return nil
                    } catch let error as SmartDesktopError {
                        return "\(error.code.rawValue):\(error.userMessage)"
                    } catch {
                        return error.localizedDescription
                    }
                }
            }
            var foundBusy = false
            for await item in group where item?.contains(CollectorsConstants.pluginCommandBusyErrorCode) == true {
                foundBusy = true
            }
            return foundBusy
        }
        #expect(busySeen)
    }

    /// 验证子进程在命令执行期间异常退出时立刻唤醒全部挂起续体并抛出 pluginNotRunning。
    private func assertAbnormalExitWakesPendingContinuation(host: RustPluginHost) async throws {
        let id = CollectorsTestConstants.stage4BidirPluginId
        do {
            _ = try await host.invokeCommand(
                pluginId: id,
                command: "crash_now",
                params: [:],
                timeoutMs: CollectorsTestConstants.stage4NormalCommandTimeoutMs
            )
            Issue.record("Expected pluginNotRunning when plugin exits mid-command")
        } catch let error as SmartDesktopError {
            #expect(error.code == .pluginNotRunning)
        }
    }

    /// 构造声明全部测试命令与配置表单规格的 v2 插件清单。
    private func makeV2BidirManifest() -> RustPluginManifest {
        let commands: [PluginCommandSpec] = [
            PluginCommandSpec(
                name: "echo",
                label: "Echo",
                paramsSchema: [PluginFieldSpec(key: "msg", label: "Message", type: .string, required: true)]
            ),
            PluginCommandSpec(name: "fail_biz", label: "Fail"),
            PluginCommandSpec(name: "panic_boom", label: "Panic"),
            PluginCommandSpec(name: "slow_cancel", label: "Slow"),
            PluginCommandSpec(name: "burst_and_reply", label: "Burst"),
            PluginCommandSpec(name: "hold", label: "Hold"),
            PluginCommandSpec(name: "crash_now", label: "Crash"),
        ]
        let configSchema = [
            PluginFieldSpec(key: "tag", label: "Tag", type: .string, required: true),
        ]
        return RustPluginManifest(
            id: CollectorsTestConstants.stage4BidirPluginId,
            name: "Stage4 Bidir SDK",
            description: "End-to-end v2 SDK test plugin",
            buildKind: .rustcSingle,
            source: .aiGenerated,
            topics: [CollectorsTestConstants.stage4BidirTopic],
            permissions: PluginPermissions(readSystemMetrics: true),
            intervalMs: CollectorsTestConstants.pluginIntervalMs,
            commands: commands,
            configSchema: configSchema
        )
    }

    /// 注册用于日志钳制与回滚失败测试的轻量脚本插件宿主。
    private func makeRegisteredStage4OpsHost(in rootDir: URL) async throws -> RustPluginHost {
        let output = try seedCustomScriptPlugin(
            in: rootDir,
            id: CollectorsTestConstants.stage4OpsPluginId,
            topic: CollectorsTestConstants.stage4OpsTopic,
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
}
