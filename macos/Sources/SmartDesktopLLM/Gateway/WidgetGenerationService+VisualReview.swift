// 扩展 WidgetGenerationService 在注入离屏验证器时执行三轮看图自愈与严格准入门禁检查。
import Foundation
import OSLog
import SmartDesktopCore

/// 为 WidgetGenerationService 扩展布局意图路由、单组件三轮多模态自愈精修与尺寸微调落盘能力。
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
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw await reportPromptFailure(
                error,
                logPrefix: "AI layout design failed",
                requestId: requestId,
                targetWidgetId: CoreConstants.layoutPlanTargetWidgetId,
                onStatus: onStatus
            )
        }
    }

    /// 当注入离屏验证器时执行最多三轮带实渲染截图的单组件审校与精修并返回严格准入结论，任务取消时向外传播。
    func verifyAndRefineWidgetIfEnabled(
        requestId: String,
        initialWidget: WidgetInstance,
        context: WidgetPromptContext,
        snapshot: StateSnapshot,
        targetWidget: WidgetInstance?,
        preferredGrid: GridRect? = nil,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) async throws -> SingleWidgetRefinementOutcome {
        let promptText = context.userPrompt
        let forcedId = initialWidget.id
        return try await singleWidgetRefiner.refineCancellable(
            SingleWidgetRefinementInput(
                initialWidget: initialWidget,
                genContext: context,
                baseSnapshot: snapshot,
                existing: targetWidget,
                preferredGrid: preferredGrid,
                allowMovingLocked: targetWidget?.locked ?? false,
                deadlineMs: nil,
                firstRoundVerifyingMessage: LLMConstants.widgetStatusVisualVerifying,
                assembleWidget: { [clock] verifiedDraft in
                    AgentWidgetAssembler.assemble(
                        verified: verifiedDraft,
                        prompt: promptText,
                        existing: targetWidget,
                        grid: snapshot.grid,
                        timestampMs: clock.nowTimestampMs(),
                        forcedId: forcedId
                    )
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
        let clampedX = min(max(0, target.grid.x), max(0, snapshot.grid.columns - dims.w))
        let clampedY = min(max(0, target.grid.y), max(0, snapshot.grid.rows - dims.h))
        let anchored = GridRect(x: clampedX, y: clampedY, w: dims.w, h: dims.h)
        if canReflowTweakTarget(target, to: anchored, in: snapshot) {
            return anchored
        }
        let otherActive = snapshot.widgets.filter { $0.id != target.id }
        guard let resolution = try? layoutSolver.findPlacement(
                  w: dims.w,
                  h: dims.h,
                  grid: snapshot.grid,
                  existingActive: otherActive,
                  preferredRect: anchored
              ),
              resolution.evictedWidgetIds.isEmpty,
              canReflowTweakTarget(target, to: resolution.rect, in: snapshot) else {
            return nil
        }
        return resolution.rect
    }

    /// 校验将目标组件局部重排至候选矩形是否在不驱逐邻居且遵守锁契约的前提下可行。
    private func canReflowTweakTarget(
        _ target: WidgetInstance,
        to rect: GridRect,
        in snapshot: StateSnapshot
    ) -> Bool {
        (try? layoutSolver.resolvePlacementWithLocalReflow(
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
}
