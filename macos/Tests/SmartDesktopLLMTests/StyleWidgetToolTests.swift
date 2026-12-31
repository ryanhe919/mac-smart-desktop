// 验证第 16 号原子工具 style_widget 画幅映射、离线降级 tinted_frost、整轮撤销恢复与微调保留外观。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 在内存中记录组件背景图落盘调用并返回确定性光学元数据的隔离资产库测试桩。
private actor MockStyleAssetStore: WidgetAssetStoring {
    private let assetRefToReturn: String
    private(set) var storedCount = 0

    /// 使用预设返回的受控资产文件名初始化背景图资产测试桩。
    init(assetRefToReturn: String = LLMTestConstants.styleToolAssetRefGenerated) {
        self.assetRefToReturn = assetRefToReturn
    }

    /// 记录背景图落盘调用并返回确定性光学元数据结果。
    func storeBackdropImage(data: Data, blurRadiusPx: Double) async throws -> StoredWidgetBackdropAsset {
        storedCount += 1
        return StoredWidgetBackdropAsset(
            assetRef: assetRefToReturn,
            dominantColor: LLMTestConstants.styleToolDominantHex,
            avgLuminance: LLMTestConstants.styleToolAvgLuminance,
            p90Luminance: LLMTestConstants.styleToolP90Luminance
        )
    }

    /// 返回重模糊占位结果。
    func reblurBackdropAsset(assetRef: String, blurRadiusPx: Double) async throws -> StoredWidgetBackdropAsset {
        StoredWidgetBackdropAsset(
            assetRef: assetRef,
            dominantColor: LLMTestConstants.styleToolDominantHex,
            avgLuminance: LLMTestConstants.styleToolAvgLuminance,
            p90Luminance: LLMTestConstants.styleToolP90Luminance
        )
    }

    /// 本地选图在 Agent 工具测试中默认返回空值。
    func pickLocalBackdropImage(blurRadiusPx: Double) async throws -> StoredWidgetBackdropAsset? {
        nil
    }

    /// 孤儿清理在内存桩中返回零删除数。
    func pruneOrphanAssets(referencedAssetRefs: Set<String>) async -> Int {
        0
    }
}

/// 覆盖第 16 号工具 style_widget 全部核心能力、离线优雅降级、撤销回滚与微调保外观的测试套件。
@Suite
@MainActor
struct StyleWidgetToolTests {
    /// 验证网格宽高比精确映射为 16:9、4:3 与 1:1 三档氛围图生图画幅比例。
    @Test
    func mapsWidgetGridAspectRatiosToExpectedImageRatios() {
        #expect(
            AgentToolExecutor.aspectRatio(for: GridRect(x: 0, y: 0, w: 6, h: 3))
                == LLMTestConstants.styleToolWideAspectExpected
        )
        #expect(
            AgentToolExecutor.aspectRatio(for: GridRect(x: 0, y: 0, w: 4, h: 2))
                == LLMTestConstants.styleToolWideAspectExpected
        )
        #expect(
            AgentToolExecutor.aspectRatio(for: GridRect(x: 0, y: 0, w: 4, h: 3))
                == LLMTestConstants.styleToolStandardAspectExpected
        )
        #expect(
            AgentToolExecutor.aspectRatio(for: GridRect(x: 0, y: 0, w: 2, h: 2))
                == LLMTestConstants.styleToolSquareAspectExpected
        )
        #expect(
            AgentToolExecutor.aspectRatio(for: GridRect(x: 0, y: 0, w: 2, h: 4))
                == LLMTestConstants.styleToolSquareAspectExpected
        )
    }

    /// 验证 style_widget 生成 AI 氛围背景图并按组件网格比例下发请求，随后落盘 frosted_photo 外观。
    @Test
    func styleWidgetGeneratesBackdropWithMappedAspectRatioAndCommitsAppearance() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: true)
        let targetId = LLMTestConstants.agentClockWidgetId
        let assetStore = MockStyleAssetStore()
        let styleCall = makeAgentToolCallDict(
            callId: "c-style-1",
            tool: .styleWidget,
            arguments: [
                "widgetId": targetId,
                "aiBackdropPrompt": LLMTestConstants.styleToolAIPrompt,
                "blurRadiusPx": LLMTestConstants.styleToolBlurRadiusPx,
            ]
        )
        let step1 = try encodeAgentStepJSON(toolCalls: [styleCall], finishAfterTools: false)
        let step2 = try encodeAgentStepJSON(finalReply: LLMTestConstants.styleToolFinalReplyStyled)
        let imageResp = try makeSampleImageResponse(providerId: LLMConstants.providerIdAntigravity)
        let provider = ScriptedImageAndLLMProvider(
            id: LLMConstants.providerIdAntigravity,
            textQueues: [.agentStep: [.success(step1), .success(step2)]],
            imageQueue: [.success(imageResp)]
        )
        let gateway = makeWallpaperGateway(agy: provider, codex: provider, gemini: provider)
        let agent = DesktopAgentService(store: store, gateway: gateway, assetStore: assetStore)

        let (result, _) = try await sendAgentTurn(
            service: agent,
            sessionId: LLMTestConstants.styleToolSessionId,
            message: "给模拟时钟加一张深夜雨后散景背景图"
        )
        #expect(result.toolCalls.count == 1)
        #expect(result.toolCalls[0].tool == .styleWidget)
        #expect(result.toolCalls[0].status == .completed)
        #expect(provider.imageRequests().first?.aspectRatio == LLMTestConstants.styleToolSquareAspectExpected)
        #expect(await assetStore.storedCount == 1)

        let styled = store.widget(id: targetId)?.appearance
        #expect(styled?.preset == .frostedPhoto)
        #expect(styled?.backdrop?.kind == .image)
        #expect(styled?.backdrop?.image?.source == .aiGenerated)
        #expect(styled?.backdrop?.image?.assetRef == LLMTestConstants.styleToolAssetRefGenerated)
    }

    /// 验证离线或通道抛出 llmUnavailable 时 style_widget 优雅降级为 tinted_frost 而不中断对话轮次。
    @Test
    func styleWidgetDegradesGracefullyToTintedFrostWhenImageProviderUnavailable() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: true)
        let targetId = LLMTestConstants.agentClockWidgetId
        let assetStore = MockStyleAssetStore()
        let styleCall = makeAgentToolCallDict(
            callId: "c-style-offline",
            tool: .styleWidget,
            arguments: [
                "widgetId": targetId,
                "preset": WidgetStylePreset.frostedPhoto.rawValue,
                "aiBackdropPrompt": LLMTestConstants.styleToolAIPrompt,
                "accentOverride": LLMTestConstants.styleToolAccentOverrideHex,
            ]
        )
        let step1 = try encodeAgentStepJSON(toolCalls: [styleCall], finishAfterTools: false)
        let step2 = try encodeAgentStepJSON(finalReply: LLMTestConstants.styleToolFinalReplyDegraded)
        let provider = ScriptedImageAndLLMProvider(
            id: LLMConstants.providerIdAntigravity,
            textQueues: [.agentStep: [.success(step1), .success(step2)]],
            imageQueue: [.failure(.llmUnavailable(LLMTestConstants.styleToolOfflineErrorMessage))]
        )
        let gateway = makeWallpaperGateway(agy: provider, codex: provider, gemini: provider)
        let agent = DesktopAgentService(store: store, gateway: gateway, assetStore: assetStore)

        let (result, _) = try await sendAgentTurn(
            service: agent,
            sessionId: LLMTestConstants.styleToolSessionId,
            message: "换一张氛围背景图"
        )
        #expect(result.reply == LLMTestConstants.styleToolFinalReplyDegraded)
        #expect(result.toolCalls.count == 1)
        #expect(result.toolCalls[0].status == .completed)
        #expect(result.toolCalls[0].summary.contains("tinted_frost"))

        let degraded = store.widget(id: targetId)?.appearance
        #expect(degraded?.preset == .tintedFrost)
        #expect(degraded?.accentOverride == LLMTestConstants.styleToolAccentOverrideHex)
        #expect(await assetStore.storedCount == 0)
    }

    /// 验证 assistant.undoTurn 原子恢复 style_widget 变更前的旧外观，且会话检查点保护撤销栈资产引用。
    @Test
    func undoTurnAtomicallyRestoresPreviousAppearanceAndProtectsUndoAssetRefs() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: true)
        let targetId = LLMTestConstants.agentClockWidgetId
        let initialAppearance = WidgetAppearance(
            preset: .frostedPhoto,
            backdrop: WidgetBackdropConfig(
                kind: .image,
                image: WidgetBackdropImageConfig(
                    source: .userFile,
                    assetRef: LLMTestConstants.styleToolAssetRefInitial,
                    blurRadiusPx: LLMTestConstants.styleToolBlurRadiusPx
                )
            )
        )
        _ = try store.updateWidgetAppearance(
            id: targetId,
            appearance: initialAppearance,
            applyToAll: false,
            setAsDefault: false
        )

        let styleCall = makeAgentToolCallDict(
            callId: "c-style-undo",
            tool: .styleWidget,
            arguments: [
                "widgetId": targetId,
                "preset": WidgetStylePreset.neonTelemetry.rawValue,
                "clearBackdrop": true,
            ]
        )
        let step1 = try encodeAgentStepJSON(toolCalls: [styleCall], finishAfterTools: false)
        let step2 = try encodeAgentStepJSON(finalReply: "已切换为极客仪表风格。")
        let (gateway, _) = makeAgentGateway(stepOutputs: [.success(step1), .success(step2)])
        let sessionStore = AgentSessionStore()
        let agent = DesktopAgentService(store: store, gateway: gateway, sessionStore: sessionStore)

        let (turnResult, _) = try await sendAgentTurn(
            service: agent,
            sessionId: LLMTestConstants.styleToolSessionId,
            message: "切到极客仪表并去掉背景图"
        )
        #expect(turnResult.canUndo)
        #expect(store.widget(id: targetId)?.appearance?.preset == .neonTelemetry)
        let undoRefs = await sessionStore.referencedWidgetAssetRefs()
        #expect(undoRefs.contains(LLMTestConstants.styleToolAssetRefInitial))

        let undoResult = try await agent.undoTurn(
            params: AssistantUndoTurnParams(sessionId: LLMTestConstants.styleToolSessionId)
        )
        #expect(undoResult.undoneTurnId == turnResult.turnId)
        #expect(store.widget(id: targetId)?.appearance == initialAppearance)
    }

    /// 验证对已换肤组件执行 beautify_or_edit_widget 微调时完整保留既有 appearance 配置。
    @Test
    func beautifyOrEditWidgetPreservesExistingAppearance() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: true)
        let targetId = LLMTestConstants.agentClockWidgetId
        let customAppearance = WidgetAppearance(
            preset: .warmPaper,
            accentOverride: LLMTestConstants.styleToolAccentOverrideHex,
            cornerStyle: .compact,
            density: .spacious,
            decorations: WidgetDecorationsConfig(showEyebrow: false, topAccentBar: true)
        )
        _ = try store.updateWidgetAppearance(
            id: targetId,
            appearance: customAppearance,
            applyToAll: false,
            setAsDefault: false
        )

        let beautifyCall = makeAgentToolCallDict(
            callId: "c-beautify-keep-style",
            tool: .beautifyOrEditWidget,
            arguments: [
                "widgetId": targetId,
                "prompt": LLMTestConstants.agentBeautifyPrompt,
            ]
        )
        let step1 = try encodeAgentStepJSON(toolCalls: [beautifyCall], finishAfterTools: false)
        let step2 = try encodeAgentStepJSON(finalReply: LLMTestConstants.styleToolFinalReplyBeautified)
        let (gateway, _) = makeAgentGateway(
            stepOutputs: [.success(step1), .success(step2)],
            generationOutputs: [.success(LLMTestConstants.agentBeautifiedClockDraftJSON)]
        )
        let agent = DesktopAgentService(
            store: store,
            gateway: gateway,
            visualVerifier: RecordingAgentVisualVerifier()
        )

        let (result, _) = try await sendAgentTurn(
            service: agent,
            sessionId: LLMTestConstants.styleToolSessionId,
            message: "帮我优化模拟时钟表盘布局"
        )
        #expect(result.toolCalls.count == 1)
        #expect(result.toolCalls[0].tool == .beautifyOrEditWidget)
        #expect(result.toolCalls[0].status == .completed)
        #expect(store.widget(id: targetId)?.appearance == customAppearance)
    }
}
