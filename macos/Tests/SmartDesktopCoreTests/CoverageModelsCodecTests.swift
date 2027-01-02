// 覆盖 BlockModels、Capability、Signal、WidgetAppearance、RPC 契约与基础模型的编解码及非法输入边界。
import Foundation
import SmartDesktopCore
import Testing

/// 定义模型编解码与边界测试使用的集中常量。
private enum CoverageModelsConstants {
    static let sampleTsMs: Int64 = 1_700_000_000_000 // 测试模型统一基准毫秒时间戳
    static let sampleWidgetId: String = "widget-codec-01" // 通用测试组件标识
    static let samplePluginId: String = "plugin-codec-01" // 通用测试插件标识
    static let sampleCommand: String = "refresh_data" // 合法插件双向指令名称
    static let invalidCommand: String = "Invalid Command!" // 触发解码失败的非法插件指令名
    static let validHex: String = "#336699" // 合法六位十六进制色值
    static let invalidHex: String = "#12345" // 非法长度十六进制色值
    static let validAssetRef: String = "backdrop-ref-01" // 合法背景图资产引用
    static let sampleURL: String = "https://example.com" // 合法 HTTPS 示例链接
    static let samplePath: String = "/tmp/demo" // 合法本地示例路径
    static let sampleDurationMs: Int = 42 // 指令执行耗时测试样本
}

/// 覆盖核心契约模型编解码、非法解码拒绝与边界属性的测试套件。
struct CoverageModelsCodecTests {
    /// 验证全部八种 BlockNode 的完整往返编解码以及未知类型和缺字段解码失败。
    @Test
    func blockNodesRoundTripAllVariantsAndRejectInvalidJSON() throws {
        let action = SafeAction.openInChrome(url: CoverageModelsConstants.sampleURL)
        let listItem = BlockListItem(id: "i1", title: "Item", subtitle: "Sub", badge: "New", badgeTone: .accent, action: action)
        let button = BlockButton(label: "Open", icon: "globe", variant: .primary, action: action)
        let root = BlockNode.stack(
            StackBlock(
                direction: .vertical,
                gap: .md,
                children: [
                    .header(HeaderBlock(title: "Title", subtitle: "Sub", icon: "star")),
                    .metric(MetricBlock(label: "CPU", value: "42", unit: "%", tone: .success)),
                    .list(ListBlock(emptyText: "Empty", maxItems: 5, items: [listItem])),
                    .badge(BadgeBlock(text: "Live", tone: .warning)),
                    .progress(ProgressBlock(label: "Sync", value: 0.7, max: 1.0, tone: .danger)),
                    .buttonRow(ButtonRowBlock(buttons: [button])),
                    .markdown(MarkdownBlock(content: "**Hello**")),
                ]
            )
        )
        let encoded = try JSONEncoder().encode(root)
        let decoded = try JSONDecoder().decode(BlockNode.self, from: encoded)
        #expect(decoded == root)

        let badTypeJSON = Data(#"{"type":"unknown_block","title":"x"}"#.utf8)
        #expect(throws: DecodingError.self) {
            _ = try JSONDecoder().decode(BlockNode.self, from: badTypeJSON)
        }
        let missingFieldJSON = Data(#"{"type":"metric","label":"CPU"}"#.utf8)
        #expect(throws: DecodingError.self) {
            _ = try JSONDecoder().decode(BlockNode.self, from: missingFieldJSON)
        }
    }

    /// 验证 WidgetCapabilities、SafeAction 与 SignalUpdatedPayload 全变体编解码及非法输入拒绝。
    @Test
    func capabilitiesSafeActionAndSignalPayloadsCoverAllCasesAndRejectBadInputs() throws {
        let caps = WidgetCapabilities(
            subscriptions: SignalTopic.allCases,
            pluginSubscriptions: ["", "plugin.a.b"],
            pluginCommands: [CoverageModelsConstants.sampleCommand, CoverageModelsConstants.sampleCommand, CoverageModelsConstants.invalidCommand],
            actions: ActionType.allCases,
            storage: true
        )
        #expect(caps.pluginSubscriptions == ["plugin.a.b"])
        #expect(caps.pluginCommands == [CoverageModelsConstants.sampleCommand])
        let decodedCaps = try roundTrip(caps)
        #expect(decodedCaps == caps)

        let emptySubsCaps = WidgetCapabilities(subscriptions: [], pluginSubscriptions: [""], actions: [], storage: false)
        #expect(emptySubsCaps.pluginSubscriptions == nil)
        #expect(try roundTrip(emptySubsCaps) == emptySubsCaps)

        let badCmdCapsJSON = Data(#"{"subscriptions":[],"pluginCommands":["Bad Cmd!"],"actions":[],"storage":false}"#.utf8)
        #expect(throws: DecodingError.self) {
            _ = try JSONDecoder().decode(WidgetCapabilities.self, from: badCmdCapsJSON)
        }

        let actions: [SafeAction] = [
            .openProjectEditor(projectPath: CoverageModelsConstants.samplePath, editorId: "cursor"),
            .openProjectEditor(projectPath: CoverageModelsConstants.samplePath, editorId: nil),
            .openInITerm2(directoryPath: CoverageModelsConstants.samplePath),
            .openInChrome(url: CoverageModelsConstants.sampleURL),
            .revealInFinder(filePath: CoverageModelsConstants.samplePath),
            .quickLookFile(filePath: CoverageModelsConstants.samplePath),
            .copyText(text: "copied"),
        ]
        for action in actions {
            #expect(try roundTrip(action) == action)
        }
        let emptyPathJSON = Data(#"{"type":"open_in_iterm2","directoryPath":""}"#.utf8)
        let emptyEditorJSON = Data(#"{"type":"open_project_editor","projectPath":"/tmp","editorId":""}"#.utf8)
        #expect(throws: DecodingError.self) { _ = try JSONDecoder().decode(SafeAction.self, from: emptyPathJSON) }
        #expect(throws: DecodingError.self) { _ = try JSONDecoder().decode(SafeAction.self, from: emptyEditorJSON) }

        try verifyAllSignalPayloads()
    }

    /// 验证 WidgetAppearance 全子模型解码校验边界错误分支与引用资产属性。
    @Test
    func widgetAppearanceDecodersRejectOutOfRangeAndMalformedInputs() throws {
        let validAppearance = WidgetAppearance(
            preset: .auroraMesh,
            backdrop: WidgetBackdropConfig(
                kind: .mesh,
                image: WidgetBackdropImageConfig(
                    source: .builtin,
                    assetRef: CoverageModelsConstants.validAssetRef,
                    focalPoint: WidgetBackdropFocalPoint(x: 50, y: 50),
                    blurRadiusPx: 12,
                    opacity: 0.8,
                    scrimStrength: .medium,
                    scrimOpacityFloor: 0.4,
                    vignette: 0.3,
                    dominantColor: CoverageModelsConstants.validHex,
                    avgLuminance: 0.5,
                    p90Luminance: 0.8,
                    prompt: "soft glow"
                ),
                mesh: WidgetBackdropMeshConfig(colors: [CoverageModelsConstants.validHex, "#112233"], angleDeg: 120, intensity: 0.6),
                solidColor: CoverageModelsConstants.validHex
            ),
            inkMode: .auto,
            accentOverride: CoverageModelsConstants.validHex,
            surfaceOpacity: 1.0,
            borderStyle: .specular,
            cornerStyle: .default,
            density: .comfortable,
            decorations: WidgetDecorationsConfig(showEyebrow: true, topAccentBar: false, grainOverlay: true, cursorSpecular: true)
        )
        #expect(try roundTrip(validAppearance) == validAppearance)
        #expect(validAppearance.referencedBackdropAssetRef == CoverageModelsConstants.validAssetRef)
        #expect(WidgetAppearance().referencedBackdropAssetRef == nil)

        let badFocal = Data(#"{"x":150,"y":10}"#.utf8)
        let badImage = Data(#"{"source":"builtin","assetRef":""}"#.utf8)
        let badMesh = Data(##"{"colors":["#112233"],"angleDeg":400,"intensity":2.0}"##.utf8)
        let badBackdrop = Data(#"{"kind":"solid","solidColor":"bad"}"#.utf8)
        let badAppearance = Data(#"{"surfaceOpacity":5.0,"accentOverride":"bad"}"#.utf8)
        #expect(throws: DecodingError.self) { _ = try JSONDecoder().decode(WidgetBackdropFocalPoint.self, from: badFocal) }
        #expect(throws: DecodingError.self) { _ = try JSONDecoder().decode(WidgetBackdropImageConfig.self, from: badImage) }
        #expect(throws: DecodingError.self) { _ = try JSONDecoder().decode(WidgetBackdropMeshConfig.self, from: badMesh) }
        #expect(throws: DecodingError.self) { _ = try JSONDecoder().decode(WidgetBackdropConfig.self, from: badBackdrop) }
        #expect(throws: DecodingError.self) { _ = try JSONDecoder().decode(WidgetAppearance.self, from: badAppearance) }
    }

    /// 验证全部 BridgeWidgetRPC、BridgePluginRPC 与 BridgeResponse 边界编解码。
    @Test
    @MainActor
    func bridgeWidgetAndPluginRPCModelsRoundTripAndValidateResponseEnvelopes() throws {
        let store = try DesktopStateService(database: SQLiteDatabase.inMemory())
        let snapshot = store.currentSnapshot()
        let widget = try #require(snapshot.widgets.first)
        let plugin = makePluginSummary()
        let toolchain = RustToolchainStatus.unavailable(checkedAt: CoverageModelsConstants.sampleTsMs, source: RustToolchainSource.none, diagnostic: "missing")

        #expect(try roundTrip(WidgetSetLockedParams(widgetId: widget.id, locked: true)).locked == true)
        #expect(try roundTrip(WidgetUpdatePlacementParams(widgetId: widget.id, grid: widget.grid, locked: false)).widgetId == widget.id)
        #expect(try roundTrip(WidgetMutationResult(widget: widget)).widget.id == widget.id)
        #expect(try roundTrip(WidgetUpdateStateParams(widgetId: widget.id, state: ["k": .int(1)])).widgetId == widget.id)
        #expect(try roundTrip(WidgetArchiveParams(widgetId: widget.id)).widgetId == widget.id)
        #expect(try roundTrip(WidgetArchiveResult(snapshot: snapshot)).snapshot.widgets.count == snapshot.widgets.count)
        #expect(try roundTrip(WidgetRestoreParams(widgetId: widget.id, locked: true)).locked == true)
        #expect(try roundTrip(WidgetRestoreResult(widgetId: widget.id, snapshot: snapshot)).widgetId == widget.id)
        #expect(try roundTrip(WidgetDeleteParams(widgetId: widget.id)).widgetId == widget.id)
        #expect(try roundTrip(WidgetDeleteResult(snapshot: snapshot)).snapshot.widgets.count == snapshot.widgets.count)
        #expect(try roundTrip(SignalRefreshParams(topics: [.systemTime])).topics == [.systemTime])
        #expect(try roundTrip(SignalRefreshResult(refreshedTopics: [.systemTime])).refreshedTopics == [.systemTime])
        #expect(try roundTrip(ActionInvokeParams(widgetId: widget.id, action: .copyText(text: "hi"))).widgetId == widget.id)
        #expect(try roundTrip(ActionInvokeResult()).executed == true)
        #expect(try roundTrip(WidgetSubmitPromptParams(prompt: "hi", targetWidgetId: widget.id)).targetWidgetId == widget.id)
        #expect(try roundTrip(WidgetSubmitPromptResult(widgetId: widget.id, snapshot: snapshot)).widgetId == widget.id)
        #expect(try roundTrip(WidgetUpdateAppearanceParams(widgetId: widget.id, appearance: nil, applyToAll: true, setAsDefault: true)).applyToAll == true)
        #expect(try roundTrip(WidgetUpdateAppearanceResult(widget: widget, snapshot: snapshot)).widget.id == widget.id)
        #expect(try roundTrip(WidgetPickBackdropAssetParams(widgetId: widget.id, mode: .aiGenerate, prompt: "dawn", blurRadiusPx: 8)).mode == .aiGenerate)
        #expect(try roundTrip(WidgetPickBackdropAssetResult(cancelled: true)).cancelled == true)
        #expect(try roundTrip(PresetExportWidgetsParams(widgetIds: [widget.id])).widgetIds == [widget.id])
        #expect(try roundTrip(PresetExportWidgetsResult(opened: false)).opened == false)

        try verifyPluginRPCModels(plugin: plugin, toolchain: toolchain, snapshot: snapshot)
        try verifyResponseAndMiscModels()
    }

    /// 校验全部六类 SignalUpdatedPayload 编解码、主题判别属性及空值键保留。
    private func verifyAllSignalPayloads() throws {
        let inbox = InboxSignalItem(id: "in1", name: "a.png", path: "/tmp/a.png", kind: .screenshot, sizeBytes: 12, fileExtension: "png", thumbnailUrl: nil, addedAt: CoverageModelsConstants.sampleTsMs)
        let tab = ChromeTabSignalItem(id: "t1", title: "Docs", url: CoverageModelsConstants.sampleURL, domain: "example.com", projectId: nil, lastVisitedAt: CoverageModelsConstants.sampleTsMs)
        let payloads: [SignalUpdatedPayload] = [
            .projectsRecent(ProjectsRecentData(items: [], updatedAt: CoverageModelsConstants.sampleTsMs)),
            .portsListening(PortsListeningData(items: [], updatedAt: CoverageModelsConstants.sampleTsMs)),
            .contextBrief(ContextBriefData(summary: "Working", workstreams: [], sourceMode: .rule, generatedAt: CoverageModelsConstants.sampleTsMs)),
            .inboxRecent(InboxRecentData(items: [inbox], updatedAt: CoverageModelsConstants.sampleTsMs)),
            .chromeRecent(ChromeRecentData(items: [tab], updatedAt: CoverageModelsConstants.sampleTsMs)),
            .systemTime(SystemTimeData(now: CoverageModelsConstants.sampleTsMs, timezone: "UTC", isoDate: "2026-01-01")),
        ]
        for payload in payloads {
            let decoded = try roundTrip(payload)
            #expect(decoded == payload)
            #expect(decoded.topic == payload.topic)
        }
        let badSignal = Data(#"{"signal":"unknown.topic","data":{}}"#.utf8)
        #expect(throws: DecodingError.self) {
            _ = try JSONDecoder().decode(SignalUpdatedPayload.self, from: badSignal)
        }
    }

    /// 校验全部九条插件 RPC 参数与结果模型的初始化及往返编解码。
    private func verifyPluginRPCModels(
        plugin: RustPluginSummary,
        toolchain: RustToolchainStatus,
        snapshot: StateSnapshot
    ) throws {
        #expect(try roundTrip(PluginListResult(plugins: [plugin], rustToolchain: toolchain)).plugins.count == 1)
        #expect(try roundTrip(PluginApproveParams(pluginId: plugin.id)).pluginId == plugin.id)
        #expect(try roundTrip(PluginApproveResult(plugin: plugin, snapshot: snapshot)).plugin.id == plugin.id)
        #expect(try roundTrip(PluginSetEnabledParams(pluginId: plugin.id, enabled: false)).enabled == false)
        #expect(try roundTrip(PluginSetEnabledResult(plugin: plugin, snapshot: snapshot)).plugin.id == plugin.id)
        #expect(try roundTrip(PluginRemoveParams(pluginId: plugin.id)).pluginId == plugin.id)
        #expect(try roundTrip(PluginRemoveResult(snapshot: snapshot)).snapshot.widgets.count == snapshot.widgets.count)
        #expect(try roundTrip(PluginScanLocalResult(plugins: [plugin], rustToolchain: toolchain, snapshot: snapshot)).plugins.count == 1)
        #expect(try roundTrip(PluginInvokeCommandParams(widgetId: CoverageModelsConstants.sampleWidgetId, command: CoverageModelsConstants.sampleCommand, params: ["a": .bool(true)], timeoutMs: 500)).timeoutMs == 500)
        #expect(try roundTrip(PluginInvokeCommandResult(pluginId: plugin.id, command: CoverageModelsConstants.sampleCommand, data: ["ok": .bool(true)], durationMs: CoverageModelsConstants.sampleDurationMs)).durationMs == CoverageModelsConstants.sampleDurationMs)
        #expect(try roundTrip(PluginUpdateConfigParams(pluginId: plugin.id, config: ["k": .string("v")], intervalMs: 2000)).intervalMs == 2000)
        #expect(try roundTrip(PluginUpdateConfigResult(plugin: plugin, snapshot: snapshot)).plugin.id == plugin.id)
        #expect(try roundTrip(PluginGetLogsParams(pluginId: plugin.id, limit: 50)).limit == 50)
        #expect(try roundTrip(PluginGetLogsResult(pluginId: plugin.id, lines: ["line1"], truncated: true)).truncated == true)
        #expect(try roundTrip(PluginRollbackParams(pluginId: plugin.id, snapshotId: "snap-1")).snapshotId == "snap-1")
        #expect(try roundTrip(PluginRollbackResult(plugin: plugin, snapshot: snapshot)).plugin.id == plugin.id)
    }

    /// 校验 BridgeResponse 错误封包、JSONValue、UserMemory、AppUpdate 与 Diagnostics 边界属性。
    private func verifyResponseAndMiscModels() throws {
        let okResp = try BridgeResponse.success(id: "r1", payload: ActionInvokeResult())
        #expect(try roundTrip(okResp) == okResp)
        let badKind = Data(#"{"kind":"event","id":"r1","ok":true,"result":{}}"#.utf8)
        let okWithErr = Data(#"{"kind":"response","id":"r1","ok":true,"result":{},"error":{"code":"INTERNAL_ERROR","message":"x"}}"#.utf8)
        let errWithRes = Data(#"{"kind":"response","id":"r1","ok":false,"result":{},"error":{"code":"INTERNAL_ERROR","message":"x"}}"#.utf8)
        #expect(throws: DecodingError.self) { _ = try JSONDecoder().decode(BridgeResponse.self, from: badKind) }
        #expect(throws: DecodingError.self) { _ = try JSONDecoder().decode(BridgeResponse.self, from: okWithErr) }
        #expect(throws: DecodingError.self) { _ = try JSONDecoder().decode(BridgeResponse.self, from: errWithRes) }

        #expect(JSONValue.int(1).objectValue == nil)
        #expect { try JSONValue.encodeToObject([1, 2, 3]) } throws: { ($0 as? SmartDesktopError)?.code == .internalError }

        let memory = UserMemoryItem(key: "theme", value: "dark", updatedAt: CoverageModelsConstants.sampleTsMs)
        #expect(memory.id == "theme")
        #expect(UpdateArchitecture.arm64.assetToken == CoreConstants.updateArm64ArchToken)
        #expect(UpdateArchitecture.x8664.assetToken == CoreConstants.updateX8664ArchToken)
        #expect(UpdateArchitecture.current == .arm64 || UpdateArchitecture.current == .x8664)
        let health = CollectorHealthSnapshot(collectorId: "ports", enabled: true, status: .running, lastRefreshMs: nil, itemCount: 0)
        #expect(health.id == "ports")
    }

    /// 构造用于插件 RPC 编解码验证的最小插件摘要样本。
    private func makePluginSummary() -> RustPluginSummary {
        RustPluginSummary(
            id: CoverageModelsConstants.samplePluginId,
            name: "Codec Plugin",
            description: "Codec test",
            version: "1.0.0",
            buildKind: .rustcSingle,
            source: .local,
            topics: ["plugin.plugin-codec-01.data"],
            permissions: PluginPermissions(),
            intervalMs: 1000,
            approvalState: .approved,
            enabled: true,
            status: .running,
            sourceHash: "hash123",
            createdAt: CoverageModelsConstants.sampleTsMs,
            updatedAt: CoverageModelsConstants.sampleTsMs
        )
    }

    /// 将任意 Codable 实例编码再解码返回以验证序列化无损往返。
    private func roundTrip<T: Codable>(_ value: T) throws -> T {
        let data = try JSONEncoder().encode(value)
        return try JSONDecoder().decode(T.self, from: data)
    }
}
