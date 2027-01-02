// 验证 BridgeRouter 五条 plugin.* RPC 路由、非法 pluginId 拦截及 remove 清理绑定组件与信号缓存。
import Foundation
import SmartDesktopApp
import SmartDesktopCore
import Testing

/// 在内存中收集异步 BridgeRouter 投递的全部插件事件与响应 JSON 字符串。
@MainActor
private final class AsyncPluginBridgeSink: BridgeMessageSink {
    private(set) var rawMessages: [String] = []

    /// 记录单条投递给画布的序列化 Bridge JSON 字符串。
    func sendBridgeJSON(_ json: String) {
        rawMessages.append(json)
    }

    /// 轮询等待异步消息条数达到预期值以避免并发测试竞态。
    func waitForCount(_ expected: Int) async {
        for _ in 0 ..< AppUITestConstants.asyncPollMaxIterations where rawMessages.count < expected {
            try? await Task.sleep(nanoseconds: AppUITestConstants.asyncPollStepNanoseconds)
        }
    }
}

/// 替代真实 RustPluginHost 在内存中演进状态机并记录全部调用参数的路由测试桩。
private actor MockBridgePluginHost: RustPluginHosting {
    nonisolated let pluginsDirectoryURL = URL(fileURLWithPath: "/tmp/bridge-plugins", isDirectory: true)
    private var plugins: [RustPluginSummary]
    private let toolchain: RustToolchainStatus
    private(set) var calledMethods: [String] = []

    /// 使用初始插件列表与预设工具链状态初始化路由测试桩。
    init(plugins: [RustPluginSummary], toolchain: RustToolchainStatus) {
        self.plugins = plugins
        self.toolchain = toolchain
    }

    /// 返回预设工具链探测状态。
    func currentToolchainStatus() async -> RustToolchainStatus {
        toolchain
    }

    /// 记录 list 调用并返回当前插件摘要列表。
    func listPlugins() async -> [RustPluginSummary] {
        calledMethods.append("list")
        return plugins
    }

    /// 记录 scanLocal 调用并返回插件列表与工具链状态。
    func scanLocalPlugins() async -> (plugins: [RustPluginSummary], toolchain: RustToolchainStatus) {
        calledMethods.append("scanLocal")
        return (plugins, toolchain)
    }

    /// 注册编译插件的占位实现。
    func registerCompiledPlugin(_ output: RustPluginCompileOutput, autoApprove: Bool) async throws -> RustPluginSummary {
        throw SmartDesktopError.internalError("Unused in routing test")
    }

    /// 批准指定插件并切换至 running 运行态。
    func approvePlugin(id: String) async throws -> RustPluginSummary {
        calledMethods.append("approve:\(id)")
        guard let index = plugins.firstIndex(where: { $0.id == id }) else {
            throw SmartDesktopError.pluginNotFound(id)
        }
        plugins[index].approvalState = .approved
        plugins[index].enabled = true
        plugins[index].status = .running
        return plugins[index]
    }

    /// 切换指定插件启停状态并返回更新后摘要。
    func setPluginEnabled(id: String, enabled: Bool) async throws -> RustPluginSummary {
        calledMethods.append("setEnabled:\(id):\(enabled)")
        guard let index = plugins.firstIndex(where: { $0.id == id }) else {
            throw SmartDesktopError.pluginNotFound(id)
        }
        plugins[index].enabled = enabled
        plugins[index].status = enabled ? .running : .stopped
        return plugins[index]
    }

    /// 从内存列表中移除指定插件。
    func removePlugin(id: String) async throws {
        calledMethods.append("remove:\(id)")
        guard plugins.contains(where: { $0.id == id }) else {
            throw SmartDesktopError.pluginNotFound(id)
        }
        plugins.removeAll { $0.id == id }
    }

    /// 模拟响应休眠暂停回调。
    func setPaused(_ paused: Bool) async {}

    /// 模拟退出清理回调。
    func stopAll() async {}
}

/// 覆盖 BridgeRouter 五条 plugin.* RPC 路由、非法入参拦截与移除清理闭环的测试套件。
@Suite
@MainActor
struct BridgePluginRoutingTests {
    /// 验证全部五条 plugin.* RPC 路由成功回写响应、推送事件并在 plugin.remove 时清理绑定组件与信号缓存。
    @Test
    func routesAllFivePluginRPCsAndCleansBoundWidgetsAndSignalsOnRemove() async throws {
        let store = try makeStoreWithBoundPlugin()
        let host = MockBridgePluginHost(plugins: [makePendingPlugin()], toolchain: makeToolchain())
        let sink = AsyncPluginBridgeSink()
        let router = BridgeRouter(
            store: store,
            pluginHost: host,
            nowProvider: { Date(timeIntervalSince1970: AppUITestConstants.clockSeconds) }
        )
        router.messageSink = sink

        router.handleIncomingJSON(
            #"{"kind":"request","id":"\#(AppUITestConstants.pluginRouteReqList)","method":"plugin.list","params":{}}"#
        )
        await sink.waitForCount(1)
        let listResp = try decodeResponse(sink.rawMessages[0])
        if case let .success(id, result) = listResp {
            #expect(id == AppUITestConstants.pluginRouteReqList)
            let parsed = try JSONValue.decodeObject(PluginListResult.self, from: result)
            #expect(parsed.plugins.count == 1)
            #expect(parsed.rustToolchain.available)
        } else {
            Issue.record("Expected plugin.list success")
        }

        router.handleIncomingJSON(
            #"{"kind":"request","id":"\#(AppUITestConstants.pluginRouteReqApprove)","method":"plugin.approve","params":{"pluginId":"\#(AppUITestConstants.pluginRouteSampleId)"}}"#
        )
        await sink.waitForCount(3)
        let approveResp = try decodeResponse(sink.rawMessages[2])
        if case let .success(id, result) = approveResp {
            #expect(id == AppUITestConstants.pluginRouteReqApprove)
            let parsed = try JSONValue.decodeObject(PluginApproveResult.self, from: result)
            #expect(parsed.plugin.status == .running)
            #expect(parsed.plugin.approvalState == .approved)
        } else {
            Issue.record("Expected plugin.approve success")
        }

        router.handleIncomingJSON(
            #"{"kind":"request","id":"\#(AppUITestConstants.pluginRouteReqSetEnabled)","method":"plugin.setEnabled","params":{"pluginId":"\#(AppUITestConstants.pluginRouteSampleId)","enabled":false}}"#
        )
        await sink.waitForCount(5)
        let disableResp = try decodeResponse(sink.rawMessages[4])
        if case let .success(_, result) = disableResp {
            let parsed = try JSONValue.decodeObject(PluginSetEnabledResult.self, from: result)
            #expect(parsed.plugin.status == .stopped)
            #expect(!parsed.plugin.enabled)
        } else {
            Issue.record("Expected plugin.setEnabled success")
        }

        router.handleIncomingJSON(
            #"{"kind":"request","id":"\#(AppUITestConstants.pluginRouteReqScan)","method":"plugin.scanLocal","params":{}}"#
        )
        await sink.waitForCount(6)
        try #require(sink.rawMessages.count == 6)
        let scanResp = try decodeResponse(sink.rawMessages[5])
        if case let .success(_, result) = scanResp {
            let parsed = try JSONValue.decodeObject(PluginScanLocalResult.self, from: result)
            #expect(parsed.plugins.count == 1)
            #expect(parsed.rustToolchain.available)
        } else {
            Issue.record("Expected plugin.scanLocal success")
        }

        router.handleIncomingJSON(
            #"{"kind":"request","id":"\#(AppUITestConstants.pluginRouteReqRemove)","method":"plugin.remove","params":{"pluginId":"\#(AppUITestConstants.pluginRouteSampleId)"}}"#
        )
        await sink.waitForCount(8)
        try #require(sink.rawMessages.count == 8)
        let removeEvent = try JSONDecoder().decode(BridgeEvent.self, from: Data(sink.rawMessages[6].utf8))
        #expect(removeEvent.topic == BridgeEventTopic.pluginStateChanged.rawValue)
        let removeResp = try decodeResponse(sink.rawMessages[7])
        if case let .success(_, result) = removeResp {
            let parsed = try JSONValue.decodeObject(PluginRemoveResult.self, from: result)
            #expect(parsed.snapshot.plugins.isEmpty)
            #expect(parsed.snapshot.pluginSignals.isEmpty)
            #expect(!parsed.snapshot.widgets.contains { $0.id == AppUITestConstants.pluginRouteWidgetId })
        } else {
            Issue.record("Expected plugin.remove success")
        }
    }

    /// 验证 BridgeRouter 单一信任边界在调用宿主前拦截非法 pluginId 与多余参数并返回 INVALID_PARAMS。
    @Test
    func rejectsInvalidPluginIdAtBridgeTrustBoundary() async throws {
        let store = try makeStoreWithBoundPlugin()
        let host = MockBridgePluginHost(plugins: [makePendingPlugin()], toolchain: makeToolchain())
        let sink = AsyncPluginBridgeSink()
        let router = BridgeRouter(store: store, pluginHost: host)
        router.messageSink = sink

        let badRequests = [
            #"{"kind":"request","id":"\#(AppUITestConstants.pluginRouteReqInvalid)","method":"plugin.approve","params":{"pluginId":"\#(AppUITestConstants.pluginRouteInvalidId)"}}"#,
            #"{"kind":"request","id":"req-bad-2","method":"plugin.setEnabled","params":{"pluginId":"\#(AppUITestConstants.pluginRouteInvalidId)","enabled":true}}"#,
            #"{"kind":"request","id":"req-bad-3","method":"plugin.remove","params":{"pluginId":"../etc"}}"#,
            #"{"kind":"request","id":"req-bad-4","method":"plugin.list","params":{"extra":1}}"#,
        ]
        for raw in badRequests {
            router.handleIncomingJSON(raw)
        }
        #expect(sink.rawMessages.count == badRequests.count)
        for message in sink.rawMessages {
            let response = try decodeResponse(message)
            if case let .failure(_, error) = response {
                #expect(error.code == .invalidParams)
            } else {
                Issue.record("Expected INVALID_PARAMS failure response")
            }
        }
        #expect(await host.calledMethods.isEmpty)
    }

    /// 构造预置了绑定插件小组件、插件摘要与实时信号缓存的内存桌面状态服务。
    private func makeStoreWithBoundPlugin() throws -> DesktopStateService {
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
        let widget = WidgetInstance(
            id: AppUITestConstants.pluginRouteWidgetId,
            title: AppUITestConstants.pluginRouteWidgetTitle,
            source: .userPrompt,
            status: .active,
            locked: false,
            sizeHint: .medium,
            grid: GridRect(x: 4, y: 0, w: 4, h: 2),
            priorityScore: 0.8,
            userPrompt: "gpu",
            pluginId: AppUITestConstants.pluginRouteSampleId,
            capabilities: WidgetCapabilities(
                subscriptions: [],
                pluginSubscriptions: [AppUITestConstants.pluginRouteTopic],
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
        _ = try service.upsertGeneratedWidget(widget, isNew: true)
        _ = service.updatePluginState(plugins: [makePendingPlugin()], rustToolchain: makeToolchain())
        _ = service.updatePluginSignal(
            PluginSignalData(
                topic: AppUITestConstants.pluginRouteTopic,
                data: .object(["tempC": .double(53.0)]),
                ts: AppUITestConstants.pluginRouteTsMs
            )
        )
        return service
    }

    /// 构造待批准状态的示例 RustPluginSummary。
    private func makePendingPlugin() -> RustPluginSummary {
        RustPluginSummary(
            id: AppUITestConstants.pluginRouteSampleId,
            name: AppUITestConstants.pluginRouteName,
            description: AppUITestConstants.pluginRouteDesc,
            version: CoreConstants.pluginDefaultVersion,
            buildKind: .rustcSingle,
            source: .aiGenerated,
            topics: [AppUITestConstants.pluginRouteTopic],
            permissions: PluginPermissions(readSystemMetrics: true),
            intervalMs: CoreConstants.pluginDefaultIntervalMs,
            approvalState: .pending,
            enabled: false,
            status: .pendingApproval,
            sourceHash: AppUITestConstants.pluginRouteHash,
            sourcePreview: "fn main() {}",
            lastError: nil,
            lastSignalAt: nil,
            createdAt: AppUITestConstants.pluginRouteTsMs,
            updatedAt: AppUITestConstants.pluginRouteTsMs
        )
    }

    /// 构造可用本机 Rust 工具链示例状态。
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
