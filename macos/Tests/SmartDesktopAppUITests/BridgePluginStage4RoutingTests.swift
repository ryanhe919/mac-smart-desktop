// 验证 BridgeRouter 四条 Stage 4 插件 RPC 路由、白名单越权 CAPABILITY_DENIED 与入参边界校验。
import Foundation
import SmartDesktopApp
import SmartDesktopCore
import Testing

/// 在内存中收集异步 BridgeRouter 投递的全部 Stage 4 插件响应与事件 JSON 字符串。
@MainActor
private final class Stage4BridgeSink: BridgeMessageSink {
    private(set) var rawMessages: [String] = []

    /// 记录单条下发给画布的序列化 Bridge JSON 字符串。
    func sendBridgeJSON(_ json: String) {
        rawMessages.append(json)
    }

    /// 轮询等待异步消息到达预期数量以避免并发测试竞态。
    func waitForCount(_ expected: Int) async {
        for _ in 0 ..< AppUITestConstants.asyncPollMaxIterations where rawMessages.count < expected {
            try? await Task.sleep(nanoseconds: AppUITestConstants.asyncPollStepNanoseconds)
        }
    }
}

/// 模拟支持四条 Stage 4 双向运维 RPC 的内存插件宿主测试桩。
private actor Stage4MockPluginHost: RustPluginHosting {
    nonisolated let pluginsDirectoryURL = URL(fileURLWithPath: "/tmp/stage4-bridge-plugins", isDirectory: true)
    private var plugin: RustPluginSummary
    private let toolchain: RustToolchainStatus
    private(set) var recordedCalls: [String] = []

    /// 使用初始插件摘要与工具链状态初始化 Stage 4 路由宿主桩。
    init(plugin: RustPluginSummary, toolchain: RustToolchainStatus) {
        self.plugin = plugin
        self.toolchain = toolchain
    }

    /// 返回预设工具链状态。
    func currentToolchainStatus() async -> RustToolchainStatus {
        toolchain
    }

    /// 返回当前单条插件摘要列表。
    func listPlugins() async -> [RustPluginSummary] {
        [plugin]
    }

    /// 返回模拟扫描结果。
    func scanLocalPlugins() async -> (plugins: [RustPluginSummary], toolchain: RustToolchainStatus) {
        ([plugin], toolchain)
    }

    /// 未使用的注册方法占位实现。
    func registerCompiledPlugin(_ output: RustPluginCompileOutput, autoApprove: Bool) async throws -> RustPluginSummary {
        throw SmartDesktopError.internalError("Unused")
    }

    /// 未使用的批准方法占位实现。
    func approvePlugin(id: String) async throws -> RustPluginSummary {
        plugin
    }

    /// 未使用的启停方法占位实现。
    func setPluginEnabled(id: String, enabled: Bool) async throws -> RustPluginSummary {
        plugin
    }

    /// 未使用的移除方法占位实现。
    func removePlugin(id: String) async throws {}

    /// 模拟暂停回调。
    func setPaused(_ paused: Bool) async {}

    /// 模拟停止回调。
    func stopAll() async {}

    /// 记录双向指令调用并返回成功结果。
    func invokeCommand(
        pluginId: String,
        command: String,
        params: JSONObject,
        timeoutMs: Int?
    ) async throws -> PluginInvokeCommandResult {
        recordedCalls.append("invoke:\(pluginId):\(command)")
        return PluginInvokeCommandResult(
            pluginId: pluginId,
            command: command,
            data: ["echo": params["msg"] ?? .string("ok")],
            durationMs: AppUITestConstants.stage4InvokeDurationMs
        )
    }

    /// 记录配置更新并回写内存摘要字段。
    func updatePluginConfig(id: String, config: JSONObject, intervalMs: Int?) async throws -> RustPluginSummary {
        recordedCalls.append("updateConfig:\(id)")
        plugin.config = config
        if let intervalMs {
            plugin.intervalMs = intervalMs
        }
        return plugin
    }

    /// 记录日志查询并返回模拟脱敏日志行。
    func getPluginLogs(id: String, limit: Int) async throws -> PluginGetLogsResult {
        recordedCalls.append("getLogs:\(id):\(limit)")
        return PluginGetLogsResult(pluginId: id, lines: ["[INFO] v2 ready"], truncated: false)
    }

    /// 记录回滚调用并返回更新后的插件摘要。
    func rollbackPlugin(id: String, snapshotId: String?) async throws -> RustPluginSummary {
        recordedCalls.append("rollback:\(id):\(snapshotId ?? "latest")")
        plugin.lastError = nil
        plugin.updatedAt += AppUITestConstants.stage4RollbackTimestampDeltaMs
        return plugin
    }
}

/// 覆盖 BridgeRouter 四条 Stage 4 插件 RPC 路由、白名单权限拦截与入参校验的测试套件。
@Suite
@MainActor
struct BridgePluginStage4RoutingTests {
    /// 验证四条 Stage 4 插件 RPC 正常路由回写结果并同步推送 plugin.stateChanged 事件。
    @Test
    func routesAllFourStage4PluginRPCsSuccessfully() async throws {
        let store = try makeStoreWithStage4Widgets()
        let host = Stage4MockPluginHost(plugin: makeRunningV2Plugin(), toolchain: makeToolchain())
        let sink = Stage4BridgeSink()
        let router = BridgeRouter(store: store, pluginHost: host)
        router.messageSink = sink

        router.handleIncomingJSON(
            #"{"kind":"request","id":"\#(AppUITestConstants.stage4ReqInvokeOK)","method":"plugin.invokeCommand","params":{"widgetId":"\#(AppUITestConstants.stage4BoundWidgetId)","command":"\#(AppUITestConstants.stage4AllowedCommand)","params":{"msg":"ping"},"timeoutMs":5000}}"#
        )
        await sink.waitForCount(1)
        let invokeResp = try decodeResponse(sink.rawMessages[0])
        if case let .success(id, result) = invokeResp {
            #expect(id == AppUITestConstants.stage4ReqInvokeOK)
            let parsed = try JSONValue.decodeObject(PluginInvokeCommandResult.self, from: result)
            #expect(parsed.pluginId == AppUITestConstants.stage4PluginId)
            #expect(parsed.command == AppUITestConstants.stage4AllowedCommand)
            #expect(parsed.data["echo"] == .string("ping"))
        } else {
            Issue.record("Expected plugin.invokeCommand success")
        }

        router.handleIncomingJSON(
            #"{"kind":"request","id":"\#(AppUITestConstants.stage4ReqUpdateConfig)","method":"plugin.updateConfig","params":{"pluginId":"\#(AppUITestConstants.stage4PluginId)","config":{"threshold":85},"intervalMs":\#(AppUITestConstants.stage4ConfigIntervalMs)}}"#
        )
        await sink.waitForCount(3)
        let cfgResp = try decodeResponse(sink.rawMessages[2])
        if case let .success(_, result) = cfgResp {
            let parsed = try JSONValue.decodeObject(PluginUpdateConfigResult.self, from: result)
            #expect(parsed.plugin.intervalMs == AppUITestConstants.stage4ConfigIntervalMs)
            #expect(parsed.plugin.config?["threshold"] == .int(85))
        } else {
            Issue.record("Expected plugin.updateConfig success")
        }

        router.handleIncomingJSON(
            #"{"kind":"request","id":"\#(AppUITestConstants.stage4ReqGetLogs)","method":"plugin.getLogs","params":{"pluginId":"\#(AppUITestConstants.stage4PluginId)","limit":\#(AppUITestConstants.stage4LogsLimit)}}"#
        )
        await sink.waitForCount(4)
        let logsResp = try decodeResponse(sink.rawMessages[3])
        if case let .success(_, result) = logsResp {
            let parsed = try JSONValue.decodeObject(PluginGetLogsResult.self, from: result)
            #expect(parsed.pluginId == AppUITestConstants.stage4PluginId)
            #expect(parsed.lines == ["[INFO] v2 ready"])
            #expect(!parsed.truncated)
        } else {
            Issue.record("Expected plugin.getLogs success")
        }

        router.handleIncomingJSON(
            #"{"kind":"request","id":"\#(AppUITestConstants.stage4ReqRollback)","method":"plugin.rollback","params":{"pluginId":"\#(AppUITestConstants.stage4PluginId)","snapshotId":"\#(AppUITestConstants.stage4SampleSnapshotId)"}}"#
        )
        await sink.waitForCount(6)
        let rbEvent = try JSONDecoder().decode(BridgeEvent.self, from: Data(sink.rawMessages[4].utf8))
        #expect(rbEvent.topic == BridgeEventTopic.pluginStateChanged.rawValue)
        let rbResp = try decodeResponse(sink.rawMessages[5])
        if case let .success(_, result) = rbResp {
            let parsed = try JSONValue.decodeObject(PluginRollbackResult.self, from: result)
            #expect(parsed.plugin.id == AppUITestConstants.stage4PluginId)
            #expect(parsed.plugin.updatedAt == AppUITestConstants.pluginRouteTsMs + AppUITestConstants.stage4RollbackTimestampDeltaMs)
        } else {
            Issue.record("Expected plugin.rollback success")
        }
    }

    /// 验证 plugin.invokeCommand 越权命令与未绑定组件调用被唯一边界拦截返回 CAPABILITY_DENIED，且绝不触达宿主。
    @Test
    func rejectsUnauthorizedCommandAndInvalidParamsAtBoundary() async throws {
        let store = try makeStoreWithStage4Widgets()
        let host = Stage4MockPluginHost(plugin: makeRunningV2Plugin(), toolchain: makeToolchain())
        let sink = Stage4BridgeSink()
        let router = BridgeRouter(store: store, pluginHost: host)
        router.messageSink = sink

        router.handleIncomingJSON(
            #"{"kind":"request","id":"\#(AppUITestConstants.stage4ReqInvokeDenied)","method":"plugin.invokeCommand","params":{"widgetId":"\#(AppUITestConstants.stage4BoundWidgetId)","command":"\#(AppUITestConstants.stage4DeniedCommand)"}}"#
        )
        router.handleIncomingJSON(
            #"{"kind":"request","id":"\#(AppUITestConstants.stage4ReqInvokeUnbound)","method":"plugin.invokeCommand","params":{"widgetId":"\#(AppUITestConstants.stage4UnboundWidgetId)","command":"\#(AppUITestConstants.stage4AllowedCommand)"}}"#
        )
        await sink.waitForCount(2)
        for idx in 0 ..< 2 {
            let resp = try decodeResponse(sink.rawMessages[idx])
            if case let .failure(_, error) = resp {
                #expect(error.code == .capabilityDenied)
            } else {
                Issue.record("Expected CAPABILITY_DENIED for unauthorized plugin.invokeCommand")
            }
        }

        let invalidRequests = [
            #"{"kind":"request","id":"req-s4-bad-1","method":"plugin.invokeCommand","params":{"widgetId":"\#(AppUITestConstants.stage4BoundWidgetId)","command":"\#(AppUITestConstants.stage4InvalidCommand)"}}"#,
            #"{"kind":"request","id":"req-s4-bad-2","method":"plugin.invokeCommand","params":{"widgetId":"\#(AppUITestConstants.stage4BoundWidgetId)","command":"\#(AppUITestConstants.stage4AllowedCommand)","timeoutMs":100}}"#,
            #"{"kind":"request","id":"req-s4-bad-3","method":"plugin.updateConfig","params":{"pluginId":"\#(AppUITestConstants.stage4PluginId)","config":{},"intervalMs":100}}"#,
            #"{"kind":"request","id":"req-s4-bad-4","method":"plugin.getLogs","params":{"pluginId":"\#(AppUITestConstants.stage4PluginId)","limit":500}}"#,
        ]
        for raw in invalidRequests {
            router.handleIncomingJSON(raw)
        }
        await sink.waitForCount(2 + invalidRequests.count)
        for idx in 2 ..< (2 + invalidRequests.count) {
            let resp = try decodeResponse(sink.rawMessages[idx])
            if case let .failure(_, error) = resp {
                #expect(error.code == .invalidParams)
            } else {
                Issue.record("Expected INVALID_PARAMS for malformed Stage 4 RPC")
            }
        }
        #expect(await host.recordedCalls.isEmpty)
    }

    /// 构造包含已绑定授权插件组件与未绑定沙箱组件的内存 DesktopStateService。
    private func makeStoreWithStage4Widgets() throws -> DesktopStateService {
        let db = try SQLiteDatabase.inMemory()
        guard let utc = TimeZone(identifier: AppUITestConstants.utcTimeZoneIdentifier) else {
            throw SmartDesktopError.internalError("Missing UTC timezone")
        }
        let service = try DesktopStateService(database: db, timeZoneProvider: { utc })
        let sandbox = SandboxMetadata(
            bundleVersion: CoreConstants.sandboxBundleVersionCurrent,
            html: "<div>gpu</div>",
            cspProfile: CoreConstants.sandboxStrictCSPProfile,
            auditedAt: AppUITestConstants.pluginRouteTsMs,
            contentHash: AppUITestConstants.pluginRouteHash
        )
        let boundWidget = WidgetInstance(
            id: AppUITestConstants.stage4BoundWidgetId,
            title: "GPU",
            source: .userPrompt,
            status: .active,
            locked: false,
            sizeHint: .medium,
            grid: GridRect(x: 4, y: 0, w: 4, h: 2),
            priorityScore: 0.8,
            userPrompt: "gpu",
            pluginId: AppUITestConstants.stage4PluginId,
            capabilities: WidgetCapabilities(
                subscriptions: [],
                pluginSubscriptions: [AppUITestConstants.stage4Topic],
                pluginCommands: [AppUITestConstants.stage4AllowedCommand],
                actions: [],
                storage: false
            ),
            state: [:],
            version: 1,
            createdAt: AppUITestConstants.pluginRouteTsMs,
            updatedAt: AppUITestConstants.pluginRouteTsMs,
            lastInteractedAt: AppUITestConstants.pluginRouteTsMs,
            payload: .sandbox(sandbox)
        )
        let unboundWidget = WidgetInstance(
            id: AppUITestConstants.stage4UnboundWidgetId,
            title: "Unbound",
            source: .userPrompt,
            status: .active,
            locked: false,
            sizeHint: .small,
            grid: GridRect(x: 0, y: 4, w: 2, h: 2),
            priorityScore: 0.6,
            userPrompt: "plain",
            pluginId: nil,
            capabilities: WidgetCapabilities(subscriptions: [], actions: [], storage: false),
            state: [:],
            version: 1,
            createdAt: AppUITestConstants.pluginRouteTsMs,
            updatedAt: AppUITestConstants.pluginRouteTsMs,
            lastInteractedAt: AppUITestConstants.pluginRouteTsMs,
            payload: .sandbox(sandbox)
        )
        _ = try service.upsertGeneratedWidget(boundWidget, isNew: true)
        _ = try service.upsertGeneratedWidget(unboundWidget, isNew: true)
        _ = service.updatePluginState(plugins: [makeRunningV2Plugin()], rustToolchain: makeToolchain())
        return service
    }

    /// 构造运行中的 v2 RustPluginSummary 测试样本。
    private func makeRunningV2Plugin() -> RustPluginSummary {
        RustPluginSummary(
            id: AppUITestConstants.stage4PluginId,
            name: AppUITestConstants.pluginRouteName,
            description: AppUITestConstants.pluginRouteDesc,
            version: CoreConstants.pluginDefaultVersion,
            buildKind: .rustcSingle,
            source: .aiGenerated,
            topics: [AppUITestConstants.stage4Topic],
            permissions: PluginPermissions(readSystemMetrics: true),
            intervalMs: CoreConstants.pluginDefaultIntervalMs,
            approvalState: .approved,
            enabled: true,
            status: .running,
            sourceHash: AppUITestConstants.pluginRouteHash,
            sourcePreview: "fn main() {}",
            lastError: nil,
            lastSignalAt: AppUITestConstants.pluginRouteTsMs,
            createdAt: AppUITestConstants.pluginRouteTsMs,
            updatedAt: AppUITestConstants.pluginRouteTsMs,
            protocolVersion: 2,
            commands: [PluginCommandSpec(name: AppUITestConstants.stage4AllowedCommand, label: "Refresh")],
            snapshotCount: 1
        )
    }

    /// 构造可用本机 Rust 工具链状态样本。
    private func makeToolchain() -> RustToolchainStatus {
        RustToolchainStatus(
            available: true,
            rustcPath: AppUITestConstants.pluginRouteRustcPath,
            rustcVersion: AppUITestConstants.pluginRouteRustcVersion,
            cargoPath: nil,
            cargoVersion: nil,
            installHint: CoreConstants.rustupInstallHint,
            checkedAt: AppUITestConstants.pluginRouteTsMs
        )
    }

    /// 解码单条序列化 Bridge 响应封包。
    private func decodeResponse(_ rawJSON: String) throws -> BridgeResponse {
        try JSONDecoder().decode(BridgeResponse.self, from: Data(rawJSON.utf8))
    }
}
