// 深度验证 style_widget 与 arrange_desktop_layout 全部边界、涉锁、降级与错误路径。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 支持自定义成功、重烘焙、异常元数据与故障注入的背景图资产库测试桩。
private actor ConfigurableStyleAssetStore: WidgetAssetStoring {
    private let shouldFailStore: Bool
    private let returnedAssetRef: String
    private let reblurredRef: String
    private(set) var reblurCount = 0

    /// 使用落盘失败开关、返回资产名与重烘焙返回资产名初始化测试桩。
    init(
        shouldFailStore: Bool = false,
        returnedAssetRef: String = LLMTestConstants.styleToolAssetRefGenerated,
        reblurredRef: String = LLMTestConstants.covReblurredAssetRef
    ) {
        self.shouldFailStore = shouldFailStore
        self.returnedAssetRef = returnedAssetRef
        self.reblurredRef = reblurredRef
    }

    /// 按配置返回确定性资产或抛出磁盘故障错误。
    func storeBackdropImage(data: Data, blurRadiusPx: Double) async throws -> StoredWidgetBackdropAsset {
        if shouldFailStore {
            throw SmartDesktopError.internalError(LLMTestConstants.covAssetStoreErrorText)
        }
        return StoredWidgetBackdropAsset(
            assetRef: returnedAssetRef,
            dominantColor: LLMTestConstants.styleToolDominantHex,
            avgLuminance: LLMTestConstants.styleToolAvgLuminance,
            p90Luminance: LLMTestConstants.styleToolP90Luminance
        )
    }

    /// 记录重烘焙调用次数并返回新模糊资产元数据。
    func reblurBackdropAsset(assetRef: String, blurRadiusPx: Double) async throws -> StoredWidgetBackdropAsset {
        reblurCount += 1
        return StoredWidgetBackdropAsset(
            assetRef: reblurredRef,
            dominantColor: LLMTestConstants.styleToolDominantHex,
            avgLuminance: LLMTestConstants.styleToolAvgLuminance,
            p90Luminance: LLMTestConstants.styleToolP90Luminance
        )
    }

    /// 模拟本地选图返回空值。
    func pickLocalBackdropImage(blurRadiusPx: Double) async throws -> StoredWidgetBackdropAsset? {
        nil
    }

    /// 模拟孤儿资产清理返回零。
    func pruneOrphanAssets(referencedAssetRefs: Set<String>) async -> Int {
        0
    }
}

/// 覆盖 style_widget 与 arrange_desktop_layout 异常分支、资产降级、重烘焙与锁定拦截的测试套件。
@Suite
@MainActor
struct CoverageAgentStyleAndArrangeTests {
    /// 验证 style_widget 目标不存在、缺少资产库降级与非离线生图失败三种异常分支。
    @Test
    func styleWidgetHandlesNotFoundMissingAssetStoreAndNonOfflineImageFailure() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: true)
        let missingCall = makeAgentToolCallDict(
            callId: "c-miss",
            tool: .styleWidget,
            arguments: ["widgetId": LLMTestConstants.covMissingWidgetId, "preset": "tinted_frost"]
        )
        let noAssetCall = makeAgentToolCallDict(
            callId: "c-no-store",
            tool: .styleWidget,
            arguments: [
                "widgetId": LLMTestConstants.agentClockWidgetId,
                "aiBackdropPrompt": LLMTestConstants.styleToolAIPrompt,
            ]
        )
        let step1 = try encodeAgentStepJSON(toolCalls: [missingCall, noAssetCall], finishAfterTools: false)
        let step2 = try encodeAgentStepJSON(finalReply: LLMTestConstants.covStyleFinalReply)
        let (gateway, _) = makeAgentGateway(stepOutputs: [.success(step1), .success(step2)])
        let agentWithoutAssets = DesktopAgentService(store: store, gateway: gateway, assetStore: nil)

        let (result, _) = try await sendAgentTurn(
            service: agentWithoutAssets,
            sessionId: LLMTestConstants.covStyleSessionId,
            message: "调整外观"
        )
        #expect(result.toolCalls.count == 2)
        #expect(result.toolCalls[0].status == .failed)
        #expect(result.toolCalls[1].status == .completed)
        #expect(store.widget(id: LLMTestConstants.agentClockWidgetId)?.appearance?.preset == .tintedFrost)

        let timeoutProvider = try ScriptedImageAndLLMProvider(
            id: LLMConstants.providerIdAntigravity,
            textQueues: [.agentStep: [
                .success(encodeAgentStepJSON(toolCalls: [noAssetCall], finishAfterTools: false)),
                .success(step2),
            ]],
            imageQueue: [.failure(.llmInvalidOutput(LLMTestConstants.covImageTimeoutErrorText))]
        )
        let failGateway = makeWallpaperGateway(agy: timeoutProvider, codex: timeoutProvider, gemini: timeoutProvider)
        let agentWithFailingStore = DesktopAgentService(
            store: store,
            gateway: failGateway,
            assetStore: ConfigurableStyleAssetStore(shouldFailStore: true)
        )
        let (failResult, _) = try await sendAgentTurn(
            service: agentWithFailingStore,
            sessionId: "\(LLMTestConstants.covStyleSessionId)-fail",
            message: "生图失败测试"
        )
        #expect(failResult.toolCalls[0].status == AssistantToolCallStatus.failed)
    }

    /// 验证 style_widget 合并标量属性、应用内置背景图、重烘焙既有背景图与清空背景图全流程。
    @Test
    func styleWidgetAppliesScalarsBuiltinBackdropReblursExistingImageAndClearsBackdrop() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: true)
        let targetId = LLMTestConstants.agentClockWidgetId
        let assetStore = ConfigurableStyleAssetStore()
        let initialBackdrop = WidgetBackdropImageConfig(
            source: .aiGenerated,
            assetRef: LLMTestConstants.styleToolAssetRefInitial,
            blurRadiusPx: LLMTestConstants.styleToolBlurRadiusPx
        )
        _ = try store.updateWidgetAppearance(
            id: targetId,
            appearance: WidgetAppearance(
                preset: .frostedPhoto,
                backdrop: WidgetBackdropConfig(kind: .image, image: initialBackdrop)
            ),
            applyToAll: false,
            setAsDefault: false
        )
        let reblurCall = makeAgentToolCallDict(
            callId: "c-reblur",
            tool: .styleWidget,
            arguments: [
                "widgetId": targetId,
                "inkMode": "force_light",
                "borderStyle": "hairline",
                "cornerStyle": "sharp",
                "density": "compact",
                "backdropKind": "image",
                "blurRadiusPx": LLMTestConstants.covUpdatedBlurPx,
                "opacity": LLMTestConstants.covUpdatedOpacity,
                "scrimStrength": "strong",
                "scrimOpacityFloor": LLMTestConstants.covUpdatedScrimFloor,
                "decorations": [
                    "showEyebrow": true,
                    "topAccentBar": true,
                    "grainOverlay": false,
                    "cursorSpecular": true,
                ],
            ]
        )
        let builtinCall = makeAgentToolCallDict(
            callId: "c-builtin",
            tool: .styleWidget,
            arguments: ["widgetId": targetId, "builtinAssetId": LLMTestConstants.covBuiltinBackdropId]
        )
        let clearCall = makeAgentToolCallDict(
            callId: "c-clear",
            tool: .styleWidget,
            arguments: ["widgetId": targetId, "clearBackdrop": true]
        )
        let step1 = try encodeAgentStepJSON(toolCalls: [reblurCall, builtinCall], finishAfterTools: false)
        let step2 = try encodeAgentStepJSON(toolCalls: [clearCall], finishAfterTools: false)
        let step3 = try encodeAgentStepJSON(finalReply: LLMTestConstants.covStyleFinalReply)
        let (gateway, _) = makeAgentGateway(stepOutputs: [.success(step1), .success(step2), .success(step3)])
        let agent = DesktopAgentService(store: store, gateway: gateway, assetStore: assetStore)

        let (result, _) = try await sendAgentTurn(
            service: agent,
            sessionId: "\(LLMTestConstants.covStyleSessionId)-chain",
            message: "连续调整外观并清空背景"
        )
        #expect(result.toolCalls.count == 3)
        #expect(result.toolCalls.allSatisfy { $0.status == .completed })
        #expect(await assetStore.reblurCount == 1)
        let finalAppearance = store.widget(id: targetId)?.appearance
        #expect(finalAppearance?.inkMode == .forceLight)
        #expect(finalAppearance?.borderStyle == .hairline)
        #expect(finalAppearance?.cornerStyle == .sharp)
        #expect(finalAppearance?.density == .compact)
        #expect(finalAppearance?.decorations?.showEyebrow == true)
        #expect(finalAppearance?.backdrop?.kind == WidgetBackdropKind.none)
    }

    /// 验证 style_widget 资产元数据触发外观校验失败时返回 failed，且离线降级清理悬空 image 背景。
    @Test
    func styleWidgetHandlesValidatorFailureAndDegradeCleansDanglingImageBackdrop() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: true)
        let targetId = LLMTestConstants.agentClockWidgetId
        let aiCall = makeAgentToolCallDict(
            callId: "c-bad-asset",
            tool: .styleWidget,
            arguments: ["widgetId": targetId, "aiBackdropPrompt": LLMTestConstants.styleToolAIPrompt]
        )
        let step1 = try encodeAgentStepJSON(toolCalls: [aiCall], finishAfterTools: false)
        let step2 = try encodeAgentStepJSON(finalReply: LLMTestConstants.covStyleFinalReply)
        let imageResp = try makeSampleImageResponse(providerId: LLMConstants.providerIdAntigravity)
        let provider = ScriptedImageAndLLMProvider(
            id: LLMConstants.providerIdAntigravity,
            textQueues: [.agentStep: [.success(step1), .success(step2)]],
            imageQueue: [.success(imageResp)]
        )
        let gateway = makeWallpaperGateway(agy: provider, codex: provider, gemini: provider)
        let badStore = ConfigurableStyleAssetStore(returnedAssetRef: "")
        let agent = DesktopAgentService(store: store, gateway: gateway, assetStore: badStore)

        let (result, _) = try await sendAgentTurn(
            service: agent,
            sessionId: "\(LLMTestConstants.covStyleSessionId)-invalid",
            message: "无效资产引用"
        )
        #expect(result.toolCalls[0].status == AssistantToolCallStatus.failed)
        #expect(store.widget(id: targetId)?.appearance == nil)

        _ = try store.updateWidgetAppearance(
            id: targetId,
            appearance: WidgetAppearance(backdrop: WidgetBackdropConfig(kind: .image, image: nil)),
            applyToAll: false,
            setAsDefault: false
        )
        let (degradeGateway, _) = makeAgentGateway(stepOutputs: [.success(step1), .success(step2)])
        let degradeAgent = DesktopAgentService(store: store, gateway: degradeGateway, assetStore: nil)
        let (degradeResult, _) = try await sendAgentTurn(
            service: degradeAgent,
            sessionId: "\(LLMTestConstants.covStyleSessionId)-dangling",
            message: "清理悬空图像背景"
        )
        #expect(degradeResult.toolCalls[0].status == .completed)
        #expect(store.widget(id: targetId)?.appearance?.backdrop?.kind == WidgetBackdropKind.none)
    }

    /// 验证 arrange_desktop_layout 在空桌面、全锁定拦截与混锁 includeLocked 场景下的守卫与评分行为。
    @Test
    func arrangeDesktopLayoutHandlesEmptyDesktopAllLockedAndMixedLockedGuards() async throws {
        let emptyStore = try makeAgentDesktopService(includeExistingClock: false)
        for widget in emptyStore.currentSnapshot().widgets {
            _ = try emptyStore.setLocked(widgetId: widget.id, locked: false)
            _ = try emptyStore.deleteWidget(widgetId: widget.id)
        }
        let arrangeCall = makeAgentToolCallDict(
            callId: "c-arr-empty",
            tool: .arrangeDesktopLayout,
            arguments: ["instruction": LLMTestConstants.covArrangeAllPrompt, "includeLocked": false]
        )
        let finishStep = try encodeAgentStepJSON(finalReply: LLMTestConstants.covArrangeFinalReply)
        let (emptyGateway, _) = try makeAgentGateway(stepOutputs: [
            .success(encodeAgentStepJSON(toolCalls: [arrangeCall], finishAfterTools: false)),
            .success(finishStep),
        ])
        let emptyAgent = DesktopAgentService(store: emptyStore, gateway: emptyGateway)
        let (emptyResult, _) = try await sendAgentTurn(
            service: emptyAgent,
            sessionId: "\(LLMTestConstants.covArrangeSessionId)-empty",
            message: LLMTestConstants.covArrangeAllPrompt
        )
        #expect(emptyResult.toolCalls[0].status == .completed)

        let allLockedStore = try makeAgentDesktopService(includeExistingClock: false)
        for widget in allLockedStore.currentSnapshot().widgets {
            _ = try allLockedStore.setLocked(widgetId: widget.id, locked: true)
        }
        let (lockedGateway, _) = try makeAgentGateway(stepOutputs: [
            .success(encodeAgentStepJSON(toolCalls: [arrangeCall], finishAfterTools: false)),
            .success(finishStep),
        ])
        let lockedAgent = DesktopAgentService(store: allLockedStore, gateway: lockedGateway)
        let (lockedResult, _) = try await sendAgentTurn(
            service: lockedAgent,
            sessionId: "\(LLMTestConstants.covArrangeSessionId)-all-locked",
            message: LLMTestConstants.covArrangeAllPrompt
        )
        #expect(lockedResult.toolCalls[0].status == .skippedLocked)
        #expect(lockedResult.pendingConfirmation != nil)

        let mixedStore = try makeAgentDesktopService(includeExistingClock: true)
        let includeLockedCall = makeAgentToolCallDict(
            callId: "c-arr-mixed",
            tool: .arrangeDesktopLayout,
            arguments: ["instruction": LLMTestConstants.covArrangeIncludeLockedPrompt, "includeLocked": true]
        )
        let (mixedGateway, _) = try makeAgentGateway(stepOutputs: [
            .success(encodeAgentStepJSON(toolCalls: [includeLockedCall], finishAfterTools: false)),
            .success(finishStep),
        ])
        let mixedAgent = DesktopAgentService(store: mixedStore, gateway: mixedGateway)
        let (mixedResult, _) = try await sendAgentTurn(
            service: mixedAgent,
            sessionId: "\(LLMTestConstants.covArrangeSessionId)-mixed",
            message: LLMTestConstants.covArrangeIncludeLockedPrompt
        )
        #expect(mixedResult.toolCalls[0].status == .skippedLocked)
        #expect(mixedResult.pendingConfirmation != nil)
    }
}
