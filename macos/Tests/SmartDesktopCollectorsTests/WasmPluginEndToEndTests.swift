// 实编实跑 wasm32-wasip1 sd_plugin_sdk 插件验证自动路由、生命周期、双向命令、热配置、KV、日志与回滚。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopCollectors

/// 覆盖本机 rustc wasm32-wasip1 实编与 RustPluginHost 透明托管 WasmPluginRunner 全链路测试套件。
@Suite
struct WasmPluginEndToEndTests {
    /// 实编并运行无高危权限 WASM 插件，端到端验证探测、路由、信号、命令、禁用子进程、热配置、KV、日志、回滚与停机。
    @Test
    func realWasm32PluginFullLifecycleSignalsCommandsConfigKVLogsRollbackAndStop() async throws {
        let toolchain = await RustToolchainDetector().detect()
        #expect(toolchain.available)
        #expect(toolchain.wasmTargetAvailable == true)

        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let compiler = RustPluginCompiler(pluginsDirectoryURL: rootDir)
        let v1Compiled = try await compiler.compile(
            RustPluginCompileRequest(
                manifest: makeWasmManifest(),
                rustSource: CollectorsTestConstants.wasmE2EPluginSource(
                    versionTag: CollectorsTestConstants.wasmE2EVersionV1
                )
            )
        )
        assertWasmArtifactLayout(compiled: v1Compiled, rootDir: rootDir)

        let signalBus = SignalBus()
        let collector = PluginSignalCollector()
        let busTask = startSignalCollection(on: signalBus, into: collector)
        defer { busTask.cancel() }

        let db = try SQLiteDatabase.inMemory()
        let repo = PluginRepository(database: db)
        let host = RustPluginHost(
            pluginsDirectoryURL: rootDir,
            compiler: compiler,
            signalBus: signalBus,
            homeDirectoryPath: CollectorsTestConstants.pluginFakeHomeDir,
            pluginRepository: repo
        )
        defer {
            Task { await host.stopAll() }
        }

        _ = try await host.registerCompiledPlugin(v1Compiled, autoApprove: false)
        let approved = try await host.approvePlugin(id: CollectorsTestConstants.wasmE2EPluginId)
        #expect(approved.executionEngine == .wasm)

        try await waitUntilWasmReadyAndTicks(host: host, collector: collector)
        try await assertCommandsAndSubprocessDenied(host: host)
        try await assertHotConfigKVAndRotatingLogs(host: host, repo: repo, rootDir: rootDir)
        try await assertSnapshotRollbackForWasm(host: host, compiler: compiler, rootDir: rootDir)
        try await assertGracefulStopAll(host: host)
    }

    /// 断言编译产物已自动路由至 wasm 引擎并落盘 bin/<id>.wasm 且无残留原生同名可执行文件。
    private func assertWasmArtifactLayout(compiled: RustPluginCompileOutput, rootDir: URL) {
        let id = CollectorsTestConstants.wasmE2EPluginId
        let binDir = rootDir
            .appendingPathComponent(id, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.pluginBinDirName, isDirectory: true)
        let expectedWasm = RustPluginCompiler.wasmArtifactURL(in: binDir, pluginId: id)
        let nativeBinary = binDir.appendingPathComponent(id, isDirectory: false)
        #expect(compiled.manifest.executionEngine == .wasm)
        #expect(compiled.binaryURL.standardizedFileURL == expectedWasm.standardizedFileURL)
        #expect(FileManager.default.fileExists(atPath: expectedWasm.path))
        #expect(!FileManager.default.fileExists(atPath: nativeBinary.path))
    }

    /// 启动后台订阅任务持续收集 SignalBus 推送的插件实时信号帧。
    private func startSignalCollection(
        on signalBus: SignalBus,
        into collector: PluginSignalCollector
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

    /// 轮询等待 WASM 插件完成 ready 握手并产出首帧与至少一次周期 tick 遥测信号。
    private func waitUntilWasmReadyAndTicks(
        host: RustPluginHost,
        collector: PluginSignalCollector
    ) async throws {
        let id = CollectorsTestConstants.wasmE2EPluginId
        for _ in 0 ..< CollectorsTestConstants.stage4ReadyWaitMaxSteps {
            if let summary = await host.listPlugins().first(where: { $0.id == id }),
               summary.protocolVersion == CollectorsConstants.pluginProtocolVersionV2,
               summary.executionEngine == .wasm {
                break
            }
            try? await Task.sleep(nanoseconds: CollectorsTestConstants.stage4ReadyPollNanos)
        }
        let readySummary = try #require(await host.listPlugins().first(where: { $0.id == id }))
        #expect(readySummary.protocolVersion == CollectorsConstants.pluginProtocolVersionV2)
        #expect(readySummary.executionEngine == .wasm)
        #expect(readySummary.status == .running)

        for _ in 0 ..< CollectorsTestConstants.wasmE2ESignalWaitMaxSteps {
            let matching = collector.allSignals().filter { $0.topic == CollectorsTestConstants.wasmE2ETopic }
            if matching.count >= CollectorsTestConstants.wasmE2EExpectedMinTicks {
                break
            }
            try? await Task.sleep(nanoseconds: CollectorsTestConstants.wasmE2ESignalPollNanos)
        }
        let signals = collector.allSignals().filter { $0.topic == CollectorsTestConstants.wasmE2ETopic }
        #expect(signals.count >= CollectorsTestConstants.wasmE2EExpectedMinTicks)
        if case let .object(firstData)? = signals.first?.data,
           case let .object(lastData)? = signals.last?.data,
           case let .int(firstTick)? = firstData["tick"],
           case let .int(lastTick)? = lastData["tick"] {
            #expect(firstTick >= 1)
            #expect(lastTick > firstTick)
        } else {
            Issue.record("Expected numeric tick fields on initial and periodic WASM signals")
        }
    }

    /// 验证 WASM 双向命令成功响应以及调用 run_cmd_readonly 在 WASM 沙箱下明确报错拒绝。
    private func assertCommandsAndSubprocessDenied(host: RustPluginHost) async throws {
        let id = CollectorsTestConstants.wasmE2EPluginId
        let echoRes = try await host.invokeCommand(
            pluginId: id,
            command: CollectorsTestConstants.wasmE2ECmdEcho,
            params: ["msg": .string("hello-wasm")],
            timeoutMs: CollectorsTestConstants.stage4NormalCommandTimeoutMs
        )
        #expect(echoRes.pluginId == id)
        #expect(echoRes.data["echo"] == .string("hello-wasm"))
        #expect(echoRes.data["tag"] == .string("initial"))
        #expect(echoRes.data["version"] == .string(CollectorsTestConstants.wasmE2EVersionV1))

        do {
            _ = try await host.invokeCommand(
                pluginId: id,
                command: CollectorsTestConstants.wasmE2ECmdTrySubprocess,
                params: [:],
                timeoutMs: CollectorsTestConstants.stage4NormalCommandTimeoutMs
            )
            Issue.record("Expected pluginCommandFailed when calling run_cmd_readonly in WASM")
        } catch let error as SmartDesktopError {
            #expect(error.code == .pluginCommandFailed)
            #expect(error.userMessage.contains(CollectorsTestConstants.wasmE2ESubprocessDeniedFragment))
        }
    }

    /// 验证热更新 config.updated 立即生效、宿主代管 KV 落盘持久化与轮转日志读取。
    private func assertHotConfigKVAndRotatingLogs(
        host: RustPluginHost,
        repo: PluginRepository,
        rootDir: URL
    ) async throws {
        let id = CollectorsTestConstants.wasmE2EPluginId
        let updated = try await host.updatePluginConfig(
            id: id,
            config: ["tag": .string(CollectorsTestConstants.wasmE2EHotTag)],
            intervalMs: CollectorsTestConstants.wasmE2EUpdatedIntervalMs
        )
        #expect(updated.intervalMs == CollectorsTestConstants.wasmE2EUpdatedIntervalMs)
        let persisted = try #require(try repo.fetch(id: id))
        #expect(persisted.configJSON.contains(CollectorsTestConstants.wasmE2EHotTag))

        let afterConfig = try await host.invokeCommand(
            pluginId: id,
            command: CollectorsTestConstants.wasmE2ECmdEcho,
            params: ["msg": .string("after-hot")],
            timeoutMs: CollectorsTestConstants.stage4NormalCommandTimeoutMs
        )
        #expect(afterConfig.data["tag"] == .string(CollectorsTestConstants.wasmE2EHotTag))
        #expect(afterConfig.data["changes"] == .int(1))

        _ = try await host.invokeCommand(
            pluginId: id,
            command: CollectorsTestConstants.wasmE2ECmdWriteKV,
            params: [
                "key": .string(CollectorsTestConstants.wasmE2EKVKey),
                "value": .int(CollectorsTestConstants.wasmE2EKVValue),
            ],
            timeoutMs: CollectorsTestConstants.stage4NormalCommandTimeoutMs
        )
        let kvRead = try await host.invokeCommand(
            pluginId: id,
            command: CollectorsTestConstants.wasmE2ECmdReadKV,
            params: ["key": .string(CollectorsTestConstants.wasmE2EKVKey)],
            timeoutMs: CollectorsTestConstants.stage4NormalCommandTimeoutMs
        )
        #expect(kvRead.data["value"] == .int(CollectorsTestConstants.wasmE2EKVValue))

        try? await Task.sleep(nanoseconds: CollectorsTestConstants.wasmE2EKVFlushWaitNanos)
        let kvFile = rootDir
            .appendingPathComponent(id, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.pluginDataDirName, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.pluginKVFileName, isDirectory: false)
        let kvData = try Data(contentsOf: kvFile)
        let decodedKV = try JSONDecoder().decode([String: JSONValue].self, from: kvData)
        #expect(decodedKV[CollectorsTestConstants.wasmE2EKVKey] == .int(CollectorsTestConstants.wasmE2EKVValue))

        let logs = try await host.getPluginLogs(id: id, limit: CoreConstants.pluginLogsDefaultLimit)
        #expect(logs.lines.contains { $0.contains(CollectorsTestConstants.wasmE2ELogMarker) })
    }

    /// 验证重新编译 v2 产物并回滚至 v1 .wasm 快照后原子恢复 v1 行为且保持 wasm 引擎与无原生残留。
    private func assertSnapshotRollbackForWasm(
        host: RustPluginHost,
        compiler: RustPluginCompiler,
        rootDir: URL
    ) async throws {
        let id = CollectorsTestConstants.wasmE2EPluginId
        let v1Snapshots = await host.listPluginSnapshots(id: id)
        let v1SnapshotId = try #require(v1Snapshots.first)

        let v2Compiled = try await compiler.compile(
            RustPluginCompileRequest(
                manifest: makeWasmManifest(),
                rustSource: CollectorsTestConstants.wasmE2EPluginSource(
                    versionTag: CollectorsTestConstants.wasmE2EVersionV2
                )
            )
        )
        assertWasmArtifactLayout(compiled: v2Compiled, rootDir: rootDir)
        _ = try await host.registerCompiledPlugin(v2Compiled, autoApprove: true)
        await waitUntilPluginV2Ready(host: host, pluginId: id)

        let v2Ver = try await host.invokeCommand(
            pluginId: id,
            command: CollectorsTestConstants.wasmE2ECmdVersion,
            params: [:],
            timeoutMs: CollectorsTestConstants.stage4NormalCommandTimeoutMs
        )
        #expect(v2Ver.data["version"] == .string(CollectorsTestConstants.wasmE2EVersionV2))

        let rolledBack = try await host.rollbackPlugin(id: id, snapshotId: v1SnapshotId)
        #expect(rolledBack.executionEngine == .wasm)
        await waitUntilPluginV2Ready(host: host, pluginId: id)

        let v1Ver = try await host.invokeCommand(
            pluginId: id,
            command: CollectorsTestConstants.wasmE2ECmdVersion,
            params: [:],
            timeoutMs: CollectorsTestConstants.stage4NormalCommandTimeoutMs
        )
        #expect(v1Ver.data["version"] == .string(CollectorsTestConstants.wasmE2EVersionV1))

        let binDir = rootDir
            .appendingPathComponent(id, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.pluginBinDirName, isDirectory: true)
        #expect(FileManager.default.fileExists(atPath: RustPluginCompiler.wasmArtifactURL(in: binDir, pluginId: id).path))
        #expect(!FileManager.default.fileExists(atPath: binDir.appendingPathComponent(id, isDirectory: false).path))
    }

    /// 验证 stopAll 优雅释放 WASM 运行器并使后续命令调用确定性返回 pluginNotRunning。
    private func assertGracefulStopAll(host: RustPluginHost) async throws {
        await host.stopAll()
        do {
            _ = try await host.invokeCommand(
                pluginId: CollectorsTestConstants.wasmE2EPluginId,
                command: CollectorsTestConstants.wasmE2ECmdVersion,
                params: [:],
                timeoutMs: CollectorsTestConstants.stage4NormalCommandTimeoutMs
            )
            Issue.record("Expected pluginNotRunning after stopAll")
        } catch let error as SmartDesktopError {
            #expect(error.code == .pluginNotRunning)
        }
    }

    /// 轮询等待目标插件的新代际运行器完成 v2 ready 握手并对外就绪。
    private func waitUntilPluginV2Ready(host: RustPluginHost, pluginId: String) async {
        for _ in 0 ..< CollectorsTestConstants.stage4ReadyWaitMaxSteps {
            let runnerReady = await host.runnersById[pluginId]?.isV2Ready == true
            if runnerReady,
               let summary = await host.listPlugins().first(where: { $0.id == pluginId }),
               summary.protocolVersion == CollectorsConstants.pluginProtocolVersionV2,
               summary.status == .running {
                return
            }
            try? await Task.sleep(nanoseconds: CollectorsTestConstants.stage4ReadyPollNanos)
        }
    }

    /// 构造不申请任何高危权限的声明式 v2 WASM 端到端测试插件清单。
    private func makeWasmManifest() -> RustPluginManifest {
        let commands: [PluginCommandSpec] = [
            PluginCommandSpec(name: CollectorsTestConstants.wasmE2ECmdVersion, label: "Version"),
            PluginCommandSpec(
                name: CollectorsTestConstants.wasmE2ECmdEcho,
                label: "Echo",
                paramsSchema: [PluginFieldSpec(key: "msg", label: "Message", type: .string, required: true)]
            ),
            PluginCommandSpec(name: CollectorsTestConstants.wasmE2ECmdTrySubprocess, label: "Try Subprocess"),
            PluginCommandSpec(name: CollectorsTestConstants.wasmE2ECmdWriteKV, label: "Write KV"),
            PluginCommandSpec(name: CollectorsTestConstants.wasmE2ECmdReadKV, label: "Read KV"),
        ]
        let configSchema = [
            PluginFieldSpec(key: "tag", label: "Tag", type: .string, required: true),
        ]
        return RustPluginManifest(
            id: CollectorsTestConstants.wasmE2EPluginId,
            name: "WASM E2E Demo",
            description: "Minimal permission wasm32-wasip1 end-to-end test plugin",
            buildKind: .rustcSingle,
            source: .aiGenerated,
            topics: [CollectorsTestConstants.wasmE2ETopic],
            permissions: PluginPermissions(),
            intervalMs: CollectorsTestConstants.wasmE2EInitialIntervalMs,
            commands: commands,
            configSchema: configSchema
        )
    }
}
