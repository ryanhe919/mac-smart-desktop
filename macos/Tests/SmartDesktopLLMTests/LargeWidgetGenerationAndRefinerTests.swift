// 验证大型组件草稿解码、生成钳位、微调防驱逐与保锁、Rust 插件编辑缩放及视觉精修大尺寸保活。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopLLM

/// 覆盖大型组件跨草稿解码、新建钳位、微调保锁与防驱逐、Rust 插件编辑缩放及单组件精修保活与晋升的测试套件。
@Suite
@MainActor
struct LargeWidgetGenerationAndRefinerTests {
    /// 验证 GeneratedWidgetDraft、RustPluginGenerationDraft 与 RustPluginEditDraft 解码 XL 与 preferredSize 并向后兼容旧 JSON。
    @Test
    func draftsDecodeExtraLargeAndPreferredSizeWhileStayingBackwardCompatible() throws {
        let genXL = try GeneratedWidgetDraft.decodeAndValidate(
            from: makeLargeSandboxDraftJSON(
                title: LLMTestConstants.largeDraftTitle,
                sizeHint: LLMTestConstants.largePluginSizeHintXL,
                preferredSize: WidgetGridSize(
                    w: LLMTestConstants.largeDraftCustomW,
                    h: LLMTestConstants.largeDraftCustomH
                )
            )
        )
        #expect(genXL.sizeHint == .extraLarge)
        #expect(genXL.preferredSize == WidgetGridSize(w: LLMTestConstants.largeDraftCustomW, h: LLMTestConstants.largeDraftCustomH))

        let genLegacy = try GeneratedWidgetDraft.decodeAndValidate(
            from: makeLargeSandboxDraftJSON(
                title: LLMTestConstants.largeDraftTitle,
                sizeHint: LLMTestConstants.largePluginSizeHintXL,
                preferredSize: nil
            )
        )
        #expect(genLegacy.sizeHint == .extraLarge)
        #expect(genLegacy.preferredSize == nil)

        try assertRustPluginDraftsDecodePreferredSizeAndLegacy()
    }

    /// 验证 WidgetGenerationService 新建按 preferredSize 组装大尺寸并安全钳位 20×15 至 12×8，微调可缩放且保留原锁定态。
    @Test
    func widgetGenerationServiceHonorsPreferredSizeClampsOverflowAndPreservesLockOnTweakResize() async throws {
        let store = try makeUnlockedDesktopService()
        let customJSON = try makeLargeSandboxDraftJSON(
            title: LLMTestConstants.largeDraftTitle,
            sizeHint: LLMTestConstants.largePluginSizeHintXL,
            preferredSize: WidgetGridSize(w: LLMTestConstants.largeDraftCustomW, h: LLMTestConstants.largeDraftCustomH)
        )
        let clampedJSON = try makeLargeSandboxDraftJSON(
            title: LLMTestConstants.largeDraftTitle,
            sizeHint: LLMTestConstants.largePluginSizeHintXL,
            preferredSize: WidgetGridSize(w: LLMTestConstants.largeDraftOverflowW, h: LLMTestConstants.largeDraftOverflowH)
        )
        let service = makeOfflineSandboxGenerationService(
            store: store,
            sandboxDrafts: [customJSON, clampedJSON]
        )

        let customResult = try await service.handlePrompt(
            requestId: LLMTestConstants.largeCreateRequestId,
            params: WidgetSubmitPromptParams(prompt: LLMTestConstants.largeCreatePrompt),
            onStatus: { _ in }
        )
        let customWidget = try #require(store.widget(id: customResult.widgetId))
        #expect(customWidget.sizeHint == .extraLarge)
        #expect(customWidget.grid.w == LLMTestConstants.largeDraftCustomW)
        #expect(customWidget.grid.h == LLMTestConstants.largeDraftCustomH)

        let clampResult = try await service.handlePrompt(
            requestId: LLMTestConstants.largeClampRequestId,
            params: WidgetSubmitPromptParams(prompt: LLMTestConstants.largeClampPrompt),
            onStatus: { _ in }
        )
        let clampedWidget = try #require(store.widget(id: clampResult.widgetId))
        #expect(clampedWidget.grid.w == LLMTestConstants.largeDraftClampedW)
        #expect(clampedWidget.grid.h == LLMTestConstants.largeDraftClampedH)

        try await assertTweakResizePreservesLockedState()
    }

    /// 验证 SingleWidgetVisualRefiner 在 preferredGrid 为空时保留 8×6 仿真尺寸，且连续两轮溢出后第 3 轮将 L 晋升至 XL。
    @Test
    func singleWidgetVisualRefinerPreservesCustomLargeSimulationAndPromotesLargeToExtraLargeOnRoundThree() async throws {
        try await assertRefinerPreservesCustomLargeDimensionsWhenPreferredGridNil()
        try await assertRefinerPromotesLargeToExtraLargeAfterConsecutiveOverflows()
    }

    /// 验证 RustPluginGenerationService.editExisting 接线 preferredSize 缩放与档位更新、锁定禁移保护及显式 targetGrid 优先覆盖。
    @Test
    func rustPluginEditExistingWiresPreferredSizeRespectsLockGuardAndExplicitTargetGridOverride() async throws {
        try await assertRustEditResizesUnlockedWidgetWithPreferredSize()
        try await assertRustEditPreservesLockedWidgetGridWhenMovingDisallowed()
        try await assertRustEditExplicitTargetGridOverridesPreferredSize()
    }

    /// 验证次轮精修省略 preferredSize 时保留 8×6 而不回缩至 6×4，且 formatFeedback 对非标准 8×6 附带 preferredSize 提醒。
    @Test
    func singleWidgetVisualRefinerRetainsCustom8x6WhenRoundTwoOmitsPreferredSizeAndFormatsReminder() async throws {
        let store = try makeUnlockedDesktopService()
        let captured = RecordedSnapshotBox()
        let verifier = makeTwoRoundRefinerVerifier(captured: captured)
        let provider = try makeTwoRoundCustom8x6Provider()
        let service = WidgetGenerationService(
            store: store,
            gateway: makeSingleCLIProviderGateway(provider),
            visualVerifier: verifier
        )
        let result = try await service.handlePrompt(
            requestId: LLMTestConstants.largeRefinePreserveRequestId,
            params: WidgetSubmitPromptParams(prompt: LLMTestConstants.largeCreatePrompt),
            onStatus: { _ in }
        )
        #expect(captured.all().count == LLMTestConstants.largeExpectedTwoRoundsCount)
        let round2Widget = try #require(captured.all().last?.widgets.first { $0.id == result.widgetId })
        #expect(round2Widget.grid.w == LLMTestConstants.largeDraftCustomW)
        #expect(round2Widget.grid.h == LLMTestConstants.largeDraftCustomH)

        let persisted = try #require(store.widget(id: result.widgetId))
        #expect(persisted.grid.w == LLMTestConstants.largeDraftCustomW)
        #expect(persisted.grid.h == LLMTestConstants.largeDraftCustomH)
        #expect(persisted.sizeHint == .extraLarge)

        let round2Prompt = try #require(
            provider.requests().filter { $0.taskKind == .widgetSandboxCodeGen }.last?.userPrompt
        )
        #expect(round2Prompt.contains(LLMTestConstants.largeFeedbackCustomSizeToken))
        #expect(round2Prompt.contains(LLMTestConstants.largeFeedbackPreferredSizeKey))

        assertFormatFeedbackIncludesPreferredSizeReminderForCustomSize()
    }

    /// 验证满屏拥挤桌面微调扩容需驱逐邻居时 resolveTweakResizeGrid 返回 nil，且完整微调流程不驱逐任何邻居并保原尺寸。
    @Test
    func tweakResizeOnCrowdedDesktopReturnsNilAndPreservesNeighborsWithoutEviction() async throws {
        let store = try makeUnlockedDesktopService()
        let crowded = try seedCrowdedDesktopForTweak(in: store)
        let requestedSize = WidgetGridSize(
            w: LLMTestConstants.largeDraftCustomW,
            h: LLMTestConstants.largeDraftCustomH
        )
        let tweakJSON = try makeLargeSandboxDraftJSON(
            title: LLMTestConstants.largeTweakUpdatedTitle,
            sizeHint: LLMTestConstants.largePluginSizeHintXL,
            preferredSize: requestedSize
        )
        let service = makeOfflineSandboxGenerationService(store: store, sandboxDrafts: [tweakJSON])
        let storedTarget = try #require(store.widget(id: crowded.targetId))
        let resolvedGrid = service.resolveTweakResizeGrid(
            for: storedTarget,
            preferredSize: requestedSize,
            in: store.currentSnapshot()
        )
        #expect(resolvedGrid == nil)

        let result = try await service.handlePrompt(
            requestId: LLMTestConstants.largeCrowdedTweakRequestId,
            params: WidgetSubmitPromptParams(prompt: LLMTestConstants.largeTweakPrompt, targetWidgetId: crowded.targetId),
            onStatus: { _ in }
        )
        let updatedTarget = try #require(store.widget(id: result.widgetId))
        #expect(updatedTarget.title == LLMTestConstants.largeTweakUpdatedTitle)
        #expect(updatedTarget.grid == crowded.initialRect)
        #expect(result.snapshot.widgets.count == LLMTestConstants.largeCrowdedExpectedWidgetCount)
        #expect(result.snapshot.archivedWidgets.isEmpty)
        for (neighborId, expectedRect) in crowded.neighborRects {
            #expect(store.widget(id: neighborId)?.grid == expectedRect)
        }
    }

    /// 校验 RustPluginGenerationDraft 与 RustPluginEditDraft 对 XL、preferredSize 与省略旧 JSON 的解码兼容性。
    private func assertRustPluginDraftsDecodePreferredSizeAndLegacy() throws {
        let pluginWithSize = try RustPluginGenerationDraft.decodeAndValidate(
            from: makeLargeRustPluginDraftJSON(
                title: LLMTestConstants.largePluginDraftTitle,
                preferredSize: WidgetGridSize(w: LLMTestConstants.largeDraftCustomW, h: LLMTestConstants.largeDraftCustomH)
            )
        )
        #expect(pluginWithSize.sizeHint == .extraLarge)
        #expect(pluginWithSize.preferredSize == WidgetGridSize(w: LLMTestConstants.largeDraftCustomW, h: LLMTestConstants.largeDraftCustomH))

        let pluginLegacy = try RustPluginGenerationDraft.decodeAndValidate(
            from: makeLargeRustPluginDraftJSON(title: LLMTestConstants.largePluginDraftTitle, preferredSize: nil)
        )
        #expect(pluginLegacy.sizeHint == .extraLarge)
        #expect(pluginLegacy.preferredSize == nil)

        let editWithSize = try RustPluginEditDraft.decodeAndValidate(
            from: makeLargeRustPluginEditJSON(
                title: LLMTestConstants.largePluginEditTitle,
                preferredSize: WidgetGridSize(w: LLMTestConstants.largeTweakResizedW, h: LLMTestConstants.largeTweakResizedH)
            ),
            existingRustSource: LLMTestConstants.editPluginExistingRustSource,
            existingHTML: LLMTestConstants.editPluginExistingHTML
        )
        #expect(editWithSize.sizeHint == .extraLarge)
        #expect(editWithSize.preferredSize == WidgetGridSize(w: LLMTestConstants.largeTweakResizedW, h: LLMTestConstants.largeTweakResizedH))

        let editLegacy = try RustPluginEditDraft.decodeAndValidate(
            from: makeLargeRustPluginEditJSON(title: LLMTestConstants.largePluginEditTitle, preferredSize: nil),
            existingRustSource: LLMTestConstants.editPluginExistingRustSource,
            existingHTML: LLMTestConstants.editPluginExistingHTML
        )
        #expect(editLegacy.sizeHint == .extraLarge)
        #expect(editLegacy.preferredSize == nil)
    }

    /// 验证未锁定绑定 Rust 插件在增量编辑返回 preferredSize 8×6 时缩放网格并将 sizeHint 同步更新为 .extraLarge。
    private func assertRustEditResizesUnlockedWidgetWithPreferredSize() async throws {
        let store = try makeUnlockedDesktopService()
        let seeded = makeBoundPluginWidget(locked: false)
        _ = try store.upsertGeneratedWidget(seeded, isNew: true, preferredGrid: seeded.grid)
        let draftJSON = try makeBoundRustEditDraftWithPreferredSize(
            WidgetGridSize(w: LLMTestConstants.largeDraftCustomW, h: LLMTestConstants.largeDraftCustomH)
        )
        let service = makeRustEditLargeService(store: store, draftJSON: draftJSON)
        let result = try await service.editExisting(
            widgetId: seeded.id,
            prompt: LLMTestConstants.largeEditResizePrompt
        )
        #expect(result.widget.grid.w == LLMTestConstants.largeDraftCustomW)
        #expect(result.widget.grid.h == LLMTestConstants.largeDraftCustomH)
        #expect(result.widget.sizeHint == .extraLarge)
        #expect(store.widget(id: seeded.id)?.grid == result.widget.grid)
        #expect(store.widget(id: seeded.id)?.sizeHint == .extraLarge)
    }

    /// 验证已锁定绑定 Rust 插件在 allowMovingLocked 为 false 时忽略 preferredSize 8×6 并完整保留既有网格与档位。
    private func assertRustEditPreservesLockedWidgetGridWhenMovingDisallowed() async throws {
        let store = try makeUnlockedDesktopService()
        let seeded = makeBoundPluginWidget(locked: false)
        _ = try store.upsertGeneratedWidget(seeded, isNew: true, preferredGrid: seeded.grid)
        _ = try store.setLocked(widgetId: seeded.id, locked: true)
        let original = try #require(store.widget(id: seeded.id))
        let draftJSON = try makeBoundRustEditDraftWithPreferredSize(
            WidgetGridSize(w: LLMTestConstants.largeDraftCustomW, h: LLMTestConstants.largeDraftCustomH)
        )
        let service = makeRustEditLargeService(store: store, draftJSON: draftJSON)
        let result = try await service.editExisting(
            widgetId: original.id,
            prompt: LLMTestConstants.largeEditResizePrompt,
            targetGrid: nil,
            allowMovingLocked: false
        )
        #expect(result.widget.grid == original.grid)
        #expect(result.widget.sizeHint == original.sizeHint)
        #expect(result.widget.locked == true)
        #expect(store.widget(id: original.id)?.grid == original.grid)
    }

    /// 验证 editExisting 在同时传入显式 targetGrid 与草稿 preferredSize 8×6 时优先遵循显式 targetGrid 及对应档位。
    private func assertRustEditExplicitTargetGridOverridesPreferredSize() async throws {
        let store = try makeUnlockedDesktopService()
        let seeded = makeBoundPluginWidget(locked: false)
        _ = try store.upsertGeneratedWidget(seeded, isNew: true, preferredGrid: seeded.grid)
        let explicitGrid = GridRect(
            x: LLMTestConstants.largeEditExplicitTargetX,
            y: LLMTestConstants.largeEditExplicitTargetY,
            w: LLMTestConstants.largeEditExplicitTargetW,
            h: LLMTestConstants.largeEditExplicitTargetH
        )
        let draftJSON = try makeBoundRustEditDraftWithPreferredSize(
            WidgetGridSize(w: LLMTestConstants.largeDraftCustomW, h: LLMTestConstants.largeDraftCustomH)
        )
        let service = makeRustEditLargeService(store: store, draftJSON: draftJSON)
        let result = try await service.editExisting(
            widgetId: seeded.id,
            prompt: LLMTestConstants.largeEditResizePrompt,
            targetGrid: explicitGrid
        )
        #expect(result.widget.grid == explicitGrid)
        #expect(result.widget.sizeHint == .large)
        #expect(store.widget(id: seeded.id)?.grid == explicitGrid)
    }

    /// 直接验证 VisualCritiqueService.formatFeedback 对 8×6 附带 preferredSize 提醒而标准 6×4 不附加冗余提醒。
    private func assertFormatFeedbackIncludesPreferredSizeReminderForCustomSize() {
        let report = VisualCritiqueReport(
            overallScore: LLMTestConstants.largeRefineFeedbackScore,
            geometryScore: LLMTestConstants.largeRefineFeedbackGeometryScore,
            visionScore: LLMTestConstants.largeRefineFeedbackScore,
            passed: false,
            summary: LLMTestConstants.largeRefineFeedbackSummary,
            defects: [],
            rounds: LLMTestConstants.largeRefineFeedbackRound,
            providerUsed: LLMConstants.providerIdAntigravity
        )
        let customFeedback = VisualCritiqueService.formatFeedback(
            for: report,
            targetGrid: GridRect(x: 0, y: 0, w: LLMTestConstants.largeDraftCustomW, h: LLMTestConstants.largeDraftCustomH),
            promotedSizeHint: nil
        )
        #expect(customFeedback.contains(LLMTestConstants.largeFeedbackCustomSizeToken))
        #expect(customFeedback.contains(LLMTestConstants.largeFeedbackPreferredSizeKey))
        #expect(customFeedback.contains(LLMTestConstants.largeFeedbackPreferredSizePair))

        let standardFeedback = VisualCritiqueService.formatFeedback(
            for: report,
            targetGrid: GridRect(x: 0, y: 0, w: LLMTestConstants.largeXLExpectedW, h: LLMTestConstants.largeXLExpectedH),
            promotedSizeHint: nil
        )
        #expect(!standardFeedback.contains(LLMTestConstants.largeFeedbackPreferredSizeKey))
    }

    /// 验证对既有已锁定组件微调并声明新 preferredSize 时平滑缩放至新宽高且完整保留 locked 态。
    private func assertTweakResizePreservesLockedState() async throws {
        let store = try makeUnlockedDesktopService()
        let lockedWidget = makeLargeSandboxWidget(
            id: LLMTestConstants.largeTweakWidgetId,
            title: LLMTestConstants.largeTweakInitialTitle,
            rect: GridRect(x: 0, y: 0, w: LLMTestConstants.largeTweakInitialW, h: LLMTestConstants.largeTweakInitialH),
            locked: true
        )
        _ = try store.upsertGeneratedWidget(lockedWidget, isNew: true, preferredGrid: lockedWidget.grid)
        _ = try store.setLocked(widgetId: lockedWidget.id, locked: true)

        let tweakJSON = try makeLargeSandboxDraftJSON(
            title: LLMTestConstants.largeTweakUpdatedTitle,
            sizeHint: LLMTestConstants.largePluginSizeHintXL,
            preferredSize: WidgetGridSize(w: LLMTestConstants.largeTweakResizedW, h: LLMTestConstants.largeTweakResizedH)
        )
        let service = makeOfflineSandboxGenerationService(store: store, sandboxDrafts: [tweakJSON])
        let result = try await service.handlePrompt(
            requestId: LLMTestConstants.largeTweakRequestId,
            params: WidgetSubmitPromptParams(
                prompt: LLMTestConstants.largeTweakPrompt,
                targetWidgetId: lockedWidget.id
            ),
            onStatus: { _ in }
        )
        let updated = try #require(store.widget(id: result.widgetId))
        #expect(updated.title == LLMTestConstants.largeTweakUpdatedTitle)
        #expect(updated.grid.w == LLMTestConstants.largeTweakResizedW)
        #expect(updated.grid.h == LLMTestConstants.largeTweakResizedH)
        #expect(updated.locked == true)
    }

    /// 验证新建 8×6 沙箱组件在无 preferredGrid 时进入离屏验证器的仿真快照保留完整 8×6 网格尺寸。
    private func assertRefinerPreservesCustomLargeDimensionsWhenPreferredGridNil() async throws {
        let store = try makeUnlockedDesktopService()
        let captured = RecordedSnapshotBox()
        let verifier = ScriptedVisualVerifier { snapshot, _ in
            captured.append(snapshot)
            return VisualCaptureResult(
                pngData: Data(LLMTestConstants.round1CapturedPNGBytes),
                domIssues: [],
                captureLatencyMs: LLMTestConstants.scriptedLatencyMs
            )
        }
        let draftJSON = try makeLargeSandboxDraftJSON(
            title: LLMTestConstants.largeDraftTitle,
            sizeHint: LLMTestConstants.largePluginSizeHintXL,
            preferredSize: WidgetGridSize(w: LLMTestConstants.largeDraftCustomW, h: LLMTestConstants.largeDraftCustomH)
        )
        let provider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [
                .widgetSandboxCodeGen: [.success(draftJSON)],
                .visualReview: [.success(LLMTestConstants.visionScore86JSON)],
            ]
        )
        let service = WidgetGenerationService(
            store: store,
            gateway: makeSingleCLIProviderGateway(provider),
            visualVerifier: verifier
        )
        let result = try await service.handlePrompt(
            requestId: LLMTestConstants.largeRefineSimRequestId,
            params: WidgetSubmitPromptParams(prompt: LLMTestConstants.largeCreatePrompt),
            onStatus: { _ in }
        )
        let simulatedSnapshot = try #require(captured.all().first)
        let simulatedWidget = try #require(simulatedSnapshot.widgets.first { $0.id == result.widgetId })
        #expect(simulatedWidget.grid.w == LLMTestConstants.largeDraftCustomW)
        #expect(simulatedWidget.grid.h == LLMTestConstants.largeDraftCustomH)
    }

    /// 验证 L 档组件在前两轮连续触发 overflowClipping 后第 3 轮即使模型仍报 L 也会自动晋升至 XL（6×4）。
    private func assertRefinerPromotesLargeToExtraLargeAfterConsecutiveOverflows() async throws {
        let store = try makeUnlockedDesktopService()
        let captured = RecordedSnapshotBox()
        let verifier = makeOverflowThenCleanVerifier(captured: captured)
        let provider = try makeOverflowPromotionProvider()
        let service = WidgetGenerationService(
            store: store,
            gateway: makeSingleCLIProviderGateway(provider),
            visualVerifier: verifier
        )
        let result = try await service.handlePrompt(
            requestId: LLMTestConstants.largePromoteRequestId,
            params: WidgetSubmitPromptParams(prompt: LLMTestConstants.largePromotePrompt),
            onStatus: { _ in }
        )
        #expect(captured.all().count == LLMTestConstants.expectedThreeRoundsCount)
        let round3Widget = try #require(captured.all().last?.widgets.first { $0.id == result.widgetId })
        #expect(round3Widget.sizeHint == .extraLarge)
        #expect(round3Widget.grid.w == LLMTestConstants.largeXLExpectedW)
        #expect(round3Widget.grid.h == LLMTestConstants.largeXLExpectedH)

        let persisted = try #require(store.widget(id: result.widgetId))
        #expect(persisted.sizeHint == .extraLarge)
        #expect(persisted.grid.w == LLMTestConstants.largeXLExpectedW)
        #expect(persisted.grid.h == LLMTestConstants.largeXLExpectedH)
    }
}
