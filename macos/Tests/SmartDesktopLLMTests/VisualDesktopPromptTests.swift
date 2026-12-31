// 验证多模态视觉审校与对话 Agent 提示词准确携带真实桌面壁纸明暗、色调与合成评估要求。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖 VisualCritiqueService 与 AgentPromptBuilder 真实桌面视觉提示词契约的回归测试套件。
@Suite
struct VisualDesktopPromptTests {
    /// 验证 VisualCritiqueService 聚焦单组件评审时采用专属五维提示词且不误用菜单栏与程序坞惩罚单组件。
    @Test
    @MainActor
    func visualCritiqueServiceIncludesWallpaperToneLuminanceAndContrastPromptRequirements() async throws {
        let snapshot = try makeVibrantThemeDesktopSnapshot()
        let (gateway, provider) = makeVisualPromptGateway()
        let verifier = makeSinglePNGVisualVerifier()

        _ = await VisualCritiqueService(gateway: gateway, visualVerifier: verifier)
            .critique(snapshot: snapshot, focusWidgetId: M1SeedConstants.projectPodsId)

        let reviewReq = try #require(provider.requests().first { $0.taskKind == .visualReview })
        #expect(reviewReq.userPrompt.contains(LLMTestConstants.visualPromptExpectedAppearanceFragment))
        #expect(reviewReq.userPrompt.contains(LLMTestConstants.visualPromptExpectedToneFragment))
        #expect(reviewReq.userPrompt.contains(LLMTestConstants.visualPromptExpectedLuminanceFragment))
        #expect(reviewReq.userPrompt.contains(LLMTestConstants.visualPromptFocusWallpaperFragment))
        #expect(reviewReq.systemPrompt == LLMConstants.visualCritiqueSingleWidgetSystemPrompt)
        #expect(reviewReq.systemPrompt.contains(LLMTestConstants.singleWidgetPromptPassFragment))
        #expect(reviewReq.systemPrompt.contains(LLMTestConstants.singleWidgetPromptWallpaperFragment))
        #expect(reviewReq.systemPrompt.contains(LLMTestConstants.singleWidgetPromptOverflowFragment))
        #expect(reviewReq.systemPrompt.contains(LLMTestConstants.singleWidgetPromptNoDesktopPenaltyFragment))
        #expect(reviewReq.systemPrompt.contains(LLMTestConstants.visualSystemContrastFragment))
        #expect(reviewReq.systemPrompt.contains(LLMTestConstants.visualSystemReadabilityFragment))
        #expect(!reviewReq.systemPrompt.contains(LLMTestConstants.visualSystemMenuBarFragment))
        #expect(!reviewReq.systemPrompt.contains(LLMTestConstants.visualSystemDockFragment))
    }

    /// 验证整桌可视化审校提示词覆盖真实壁纸、菜单栏、Dock 与对比度要求且 wallpaperTone 与 wallpaperLuminance 零重复。
    @Test
    @MainActor
    func visualCritiqueServiceFullDesktopPromptCoversRealDesktopWithoutDuplicateThemeKeys() async throws {
        let snapshot = try makeVibrantThemeDesktopSnapshot()
        let (gateway, provider) = makeVisualPromptGateway()
        let verifier = makeSinglePNGVisualVerifier()

        _ = await VisualCritiqueService(gateway: gateway, visualVerifier: verifier)
            .critique(snapshot: snapshot, focusWidgetId: nil)

        let reviewReq = try #require(provider.requests().first { $0.taskKind == .visualReview })
        #expect(reviewReq.systemPrompt.contains(LLMTestConstants.visualSystemWallpaperFragment))
        #expect(reviewReq.systemPrompt.contains(LLMTestConstants.visualSystemMenuBarFragment))
        #expect(reviewReq.systemPrompt.contains(LLMTestConstants.visualSystemDockFragment))
        #expect(reviewReq.systemPrompt.contains(LLMTestConstants.visualSystemContrastFragment))
        #expect(reviewReq.systemPrompt.contains(LLMTestConstants.visualSystemReadabilityFragment))
        #expect(reviewReq.systemPrompt.contains(LLMTestConstants.visualSystemHarmonyFragment))
        #expect(reviewReq.userPrompt.contains(LLMTestConstants.visualPromptDesktopHarmonyFragment))
        #expect(reviewReq.userPrompt.contains(LLMTestConstants.visualSystemMenuBarFragment))
        #expect(reviewReq.userPrompt.contains(LLMTestConstants.visualSystemDockFragment))
        #expect(reviewReq.userPrompt.contains(LLMTestConstants.visualPromptAccentKey + LLMTestConstants.visualPromptAccentHex))
        #expect(countOccurrences(of: LLMTestConstants.visualPromptToneKey, in: reviewReq.userPrompt) == 1)
        #expect(countOccurrences(of: LLMTestConstants.visualPromptLuminanceKey, in: reviewReq.userPrompt) == 1)
    }

    /// 构造鲜艳壁纸高亮度浅色外观桌面快照供单组件与整桌提示词测试复用。
    @MainActor
    private func makeVibrantThemeDesktopSnapshot() throws -> StateSnapshot {
        let stateService = try makeAgentDesktopService(includeExistingClock: false)
        var snapshot = stateService.currentSnapshot()
        snapshot.theme = ThemeState(
            appearance: .light,
            accentColor: LLMTestConstants.visualPromptAccentHex,
            wallpaperTone: .vibrant,
            wallpaperLuminance: LLMTestConstants.visualPromptVibrantLuminance,
            reducedTransparency: false,
            reducedMotion: false
        )
        return snapshot
    }

    /// 构造用于校验视觉审校提示词的单通道脚本化网关与提供者桩。
    private func makeVisualPromptGateway() -> (gateway: LLMGateway, provider: TaskScriptedProvider) {
        let provider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [.visualReview: [.success(LLMTestConstants.visionHighJSON)]]
        )
        let unused = TaskScriptedProvider(id: LLMTestConstants.unusedProviderId, queues: [:])
        let gateway = LLMGateway(
            preferences: AIProviderPreferences(routeMode: .cliOnly, primaryCLI: .antigravity),
            antigravityProvider: provider,
            codexProvider: unused,
            localProvider: unused,
            geminiProvider: unused
        )
        return (gateway, provider)
    }

    /// 构造返回单张模拟 PNG 且无 DOM 缺陷的离屏验证器桩。
    private func makeSinglePNGVisualVerifier() -> ScriptedVisualVerifier {
        ScriptedVisualVerifier(
            results: [
                VisualCaptureResult(
                    pngData: Data(LLMTestConstants.samplePNGBytes),
                    domIssues: [],
                    captureLatencyMs: LLMTestConstants.agentCaptureLatencyMs
                ),
            ]
        )
    }

    /// 统计指定子串在目标文本中互不重叠出现的总次数。
    private func countOccurrences(of needle: String, in haystack: String) -> Int {
        haystack.components(separatedBy: needle).count - 1
    }

    /// 验证 AgentPromptBuilder 桌面概览携带外观与壁纸亮度，并在附带截图时提示评估真实桌面合成效果。
    @Test
    @MainActor
    func agentPromptBuilderIncludesThemeOverviewAndRealDesktopCompositeGuidanceWhenAttached() throws {
        let snapshot = try makeLightThemeDesktopSnapshot()
        let builder = AgentPromptBuilder()
        let params = AssistantSendMessageParams(
            sessionId: LLMTestConstants.agentSessionPrimary,
            message: LLMTestConstants.agentPromptCheckMessage
        )
        let guardState = LockedWidgetGuard(initialSnapshot: snapshot, previousPending: nil, params: params)
        let attachment = LLMImageAttachment(
            data: Data(LLMTestConstants.agentDesktopPNGBytes),
            filename: LLMConstants.agentDesktopSnapshotFilename
        )

        let withImage = builder.buildStepRequest(
            snapshot: snapshot,
            params: params,
            history: [],
            previousPending: nil,
            lockedGuard: guardState,
            stepObservations: [],
            stepIndex: 1,
            attachments: [attachment]
        )
        assertOverviewThemeMetadata(in: withImage.userPrompt)
        #expect(withImage.userPrompt.contains(LLMTestConstants.agentCompositeNoteFragment))
        #expect(withImage.userPrompt.contains(LLMTestConstants.visualSystemWallpaperFragment))
        #expect(withImage.userPrompt.contains(LLMTestConstants.visualSystemMenuBarFragment))
        #expect(withImage.userPrompt.contains(LLMTestConstants.visualSystemDockFragment))
        #expect(withImage.userPrompt.contains(LLMTestConstants.visualSystemContrastFragment))
        #expect(withImage.userPrompt.contains(LLMTestConstants.agentCompositeHarmonyFragment))
        #expect(withImage.systemPrompt.contains(LLMTestConstants.agentSystemCompositeFragment))

        let withoutImage = builder.buildStepRequest(
            snapshot: snapshot,
            params: params,
            history: [],
            previousPending: nil,
            lockedGuard: guardState,
            stepObservations: [],
            stepIndex: 0,
            attachments: []
        )
        assertOverviewThemeMetadata(in: withoutImage.userPrompt)
        #expect(!withoutImage.userPrompt.contains(LLMTestConstants.agentCompositeNoteFragment))
    }

    /// 构造浅色外观与高壁纸亮度的桌面状态快照用于代理提示词回归测试。
    @MainActor
    private func makeLightThemeDesktopSnapshot() throws -> StateSnapshot {
        let stateService = try makeAgentDesktopService(includeExistingClock: false)
        var snapshot = stateService.currentSnapshot()
        snapshot.theme = ThemeState(
            appearance: .light,
            accentColor: LLMTestConstants.visualPromptAccentHex,
            wallpaperTone: .light,
            wallpaperLuminance: LLMTestConstants.visualPromptLightLuminance,
            reducedTransparency: false,
            reducedMotion: false
        )
        return snapshot
    }

    /// 断言代理桌面概览提示词完整携带外观、壁纸色调与壁纸相对亮度字段。
    private func assertOverviewThemeMetadata(in prompt: String) {
        #expect(prompt.contains(LLMTestConstants.agentOverviewAppearanceFragment))
        #expect(prompt.contains(LLMTestConstants.agentOverviewToneFragment))
        #expect(prompt.contains(LLMTestConstants.agentOverviewLuminanceFragment))
    }
}
