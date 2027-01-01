// 扩展 WidgetGenerationService 在注入离屏验证器时执行三轮看图自愈与严格准入门禁检查。
import Foundation
import OSLog
import SmartDesktopCore

/// 封装单组件可视化审校与多轮精修后的最终组件实例、审校报告、准入判定与执行轮数。
struct WidgetVisualCheckOutcome {
    let widget: WidgetInstance
    let report: VisualCritiqueReport?
    let accepted: Bool
    let executedRounds: Int
}

/// 为 WidgetGenerationService 扩展布局意图路由、单组件三轮多模态自愈精修与拒收错误构造能力。
extension WidgetGenerationService {
    /// 判定无指定目标组件时的自然语言指令是否命中桌面整体排版或布局美化意图。
    public static func isLayoutDesignIntent(_ prompt: String) -> Bool {
        let lowercased = prompt.lowercased()
        let asksNewWidget = LLMConstants.widgetCreationExcludeKeywords.contains { lowercased.contains($0) }
        if asksNewWidget {
            return false
        }
        if LLMConstants.layoutIntentStrongKeywords.contains(where: { lowercased.contains($0) }) {
            return true
        }
        return LLMConstants.layoutIntentBroadKeywords.contains { lowercased.contains($0) }
    }

    /// 将命中的桌面排版意图交由 AI 布局设计闭环执行并在异常时统一上报规划器错误态。
    func routeToLayoutDesign(
        requestId: String,
        prompt: String,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) async throws -> WidgetSubmitPromptResult {
        do {
            return try await layoutDesignService.designLayout(
                requestId: requestId,
                prompt: prompt,
                onStatus: onStatus
            )
        } catch {
            let domainError = (error as? SmartDesktopError) ?? .internalError(error.localizedDescription)
            logger.error("AI layout design failed: \(domainError.userMessage, privacy: .public)")
            await emitStatus(
                PlannerStatusPayload(
                    state: .error,
                    requestId: requestId,
                    targetWidgetId: CoreConstants.layoutPlanTargetWidgetId,
                    message: domainError.userMessage,
                    errorCode: domainError.code
                ),
                onStatus: onStatus
            )
            throw domainError
        }
    }

    /// 当注入离屏验证器时执行最多三轮带实渲染截图的单组件审校与精修并返回严格准入结论。
    func verifyAndRefineWidgetIfEnabled(
        requestId: String,
        initialWidget: WidgetInstance,
        context: WidgetPromptContext,
        snapshot: StateSnapshot,
        targetWidget: WidgetInstance?,
        preferredGrid: GridRect? = nil,
        pipelineStartMs: Int64,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) async -> WidgetVisualCheckOutcome {
        let promptText = context.userPrompt
        let forcedId = initialWidget.id
        let outcome = await makeSingleWidgetRefiner().refine(
            SingleWidgetRefinementInput(
                initialWidget: initialWidget,
                genContext: context,
                baseSnapshot: snapshot,
                existing: targetWidget,
                preferredGrid: preferredGrid,
                allowMovingLocked: targetWidget?.locked ?? false,
                startedAtMs: pipelineStartMs,
                deadlineMs: nil,
                firstRoundVerifyingMessage: LLMConstants.widgetStatusVisualVerifying,
                assembleWidget: { [weak self, clock] verifiedDraft in
                    self?.assembleWidgetInstance(
                        verified: verifiedDraft,
                        prompt: promptText,
                        existing: targetWidget,
                        grid: snapshot.grid,
                        timestampMs: clock.nowTimestampMs(),
                        forcedId: forcedId
                    ) ?? initialWidget
                },
                onProgress: { [weak self] message in
                    await self?.emitStatus(
                        PlannerStatusPayload(
                            state: .generating,
                            requestId: requestId,
                            targetWidgetId: forcedId,
                            message: message
                        ),
                        onStatus: onStatus
                    )
                }
            )
        )
        return WidgetVisualCheckOutcome(
            widget: outcome.widget,
            report: outcome.report,
            accepted: outcome.accepted,
            executedRounds: outcome.executedRounds
        )
    }

    /// 当微调草稿显式请求与现有组件不同的合法宽高时，优先按锚点安全局部重排或无驱逐空位查找计算目标矩形。
    func resolveTweakResizeGrid(
        for target: WidgetInstance?,
        preferredSize: WidgetGridSize?,
        in snapshot: StateSnapshot
    ) -> GridRect? {
        guard let target,
              let dims = preferredSize?.clampedDimensions(in: snapshot.grid),
              dims.w != target.grid.w || dims.h != target.grid.h else {
            return nil
        }
        let solver = LayoutSolver()
        let clampedX = min(max(0, target.grid.x), max(0, snapshot.grid.columns - dims.w))
        let clampedY = min(max(0, target.grid.y), max(0, snapshot.grid.rows - dims.h))
        let anchored = GridRect(x: clampedX, y: clampedY, w: dims.w, h: dims.h)
        if canReflowTweakTarget(target, to: anchored, in: snapshot, using: solver) {
            return anchored
        }
        let otherActive = snapshot.widgets.filter { $0.id != target.id }
        guard let resolution = try? solver.findPlacement(
                  w: dims.w,
                  h: dims.h,
                  grid: snapshot.grid,
                  existingActive: otherActive,
                  preferredRect: anchored
              ),
              resolution.evictedWidgetIds.isEmpty,
              canReflowTweakTarget(target, to: resolution.rect, in: snapshot, using: solver) else {
            return nil
        }
        return resolution.rect
    }

    /// 校验将目标组件局部重排至候选矩形是否在不驱逐邻居且遵守锁契约的前提下可行。
    private func canReflowTweakTarget(
        _ target: WidgetInstance,
        to rect: GridRect,
        in snapshot: StateSnapshot,
        using solver: LayoutSolver
    ) -> Bool {
        (try? solver.resolvePlacementWithLocalReflow(
            targetPlacements: [target.id: rect],
            activeWidgets: snapshot.widgets,
            grid: snapshot.grid,
            allowMovingLocked: target.locked,
            updatedAtMs: snapshot.generatedAt
        )) != nil
    }

    /// 在主线程提交新组件绕锁落位或既有组件原地微调，并在微调请求变更尺寸时按锚点安全局部重排平滑缩放。
    @MainActor
    func persistGeneratedWidget(
        _ widget: WidgetInstance,
        isNew: Bool,
        tweakResizeGrid: GridRect?,
        allowMovingLocked: Bool
    ) throws -> StateSnapshot {
        var latest = try store.upsertGeneratedWidget(widget, isNew: isNew)
        guard !isNew, let targetRect = tweakResizeGrid, targetRect != widget.grid else {
            return latest
        }
        do {
            latest = try store.applyPlacementWithLocalReflow(
                placements: [widget.id: targetRect],
                allowMovingLocked: allowMovingLocked,
                updatedAtMs: clock.nowTimestampMs()
            )
        } catch {
            logger.warning("Widget tweak resize skipped: \(error.localizedDescription, privacy: .public)")
        }
        return latest
    }

    /// 构造复用单组件三轮看图自愈引擎所需的共享执行器实例。
    private func makeSingleWidgetRefiner() -> SingleWidgetVisualRefiner {
        SingleWidgetVisualRefiner(
            gateway: gateway,
            visualVerifier: visualVerifier,
            critiqueService: critiqueService,
            promptBuilder: promptBuilder,
            auditor: auditor,
            layoutSolver: LayoutSolver(),
            diagnosticsRecorder: diagnosticsRecorder,
            clock: clock,
            logger: logger
        )
    }

    /// 构造单组件经多轮视觉与运行期审校仍未达到严格准入底线时的规范领域错误。
    func makeVisualQualityRejectedError(for outcome: WidgetVisualCheckOutcome) -> SmartDesktopError {
        let score = outcome.report?.overallScore ?? 0
        let rounds = max(1, outcome.executedRounds)
        let summary = outcome.report?.summary ?? LLMConstants.visualCritiqueFallbackSummary
        let message = String(
            format: LLMConstants.widgetGenerationRejectedFormat,
            rounds,
            score,
            CoreConstants.widgetQualityMinAcceptScore,
            summary
        )
        return .llmInvalidOutput(message)
    }
}
