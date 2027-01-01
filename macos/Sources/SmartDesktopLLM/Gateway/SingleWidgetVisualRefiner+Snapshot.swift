// 扩展 SingleWidgetVisualRefiner 提供无假重叠局部重排仿真快照构造、尺寸辅助与诊断记录能力。
import Foundation
import SmartDesktopCore

/// 为 SingleWidgetVisualRefiner 扩展候选桌面仿真快照构造与辅助方法。
extension SingleWidgetVisualRefiner {
    /// 构造局部重排无假重叠的候选桌面内存快照供离屏渲染审校使用。
    func buildCandidateSnapshot(
        base: StateSnapshot,
        widget: WidgetInstance,
        isNew: Bool,
        preferredGrid: GridRect?,
        allowMovingLocked: Bool
    ) -> (snapshot: StateSnapshot, placedRect: GridRect) {
        let validPreferred = isValidPreferredGrid(preferredGrid, grid: base.grid) ? preferredGrid : nil
        if !isNew {
            return buildEditedCandidateSnapshot(
                base: base,
                widget: widget,
                validPreferred: validPreferred,
                allowMovingLocked: allowMovingLocked
            )
        }
        return buildNewCandidateSnapshot(base: base, widget: widget, validPreferred: validPreferred)
    }

    /// 为新建候选组件优先执行锚点安全局部重排仿真，碰撞锁定锚点时回退至默认空位求解器。
    private func buildNewCandidateSnapshot(
        base: StateSnapshot,
        widget: WidgetInstance,
        validPreferred: GridRect?
    ) -> (snapshot: StateSnapshot, placedRect: GridRect) {
        if let validPreferred {
            var seeded = widget
            seeded.grid = validPreferred
            seeded.sizeHint = LayoutSolver.inferredSizeHint(for: validPreferred)
            if let reflow = try? layoutSolver.resolvePlacementWithLocalReflow(
                targetPlacements: [seeded.id: validPreferred],
                activeWidgets: base.widgets + [seeded],
                grid: base.grid,
                allowMovingLocked: false,
                updatedAtMs: base.generatedAt
            ) {
                var copy = base
                copy.widgets = reflow.updated
                let actualRect = reflow.updated.first { $0.id == seeded.id }?.grid ?? validPreferred
                return (copy, actualRect)
            }
        }
        let dims = LayoutSolver.resolvedDimensions(for: widget, preferredGrid: validPreferred, in: base.grid)
        var copy = base
        var placed = widget
        if let resolution = try? layoutSolver.findPlacement(
            w: dims.w,
            h: dims.h,
            grid: base.grid,
            existingActive: base.widgets,
            preferredRect: validPreferred
        ) {
            let evictedIds = Set(resolution.evictedWidgetIds)
            copy.widgets.removeAll { evictedIds.contains($0.id) }
            placed.grid = resolution.rect
            placed.sizeHint = LayoutSolver.inferredSizeHint(for: resolution.rect)
        }
        copy.widgets.append(placed)
        return (copy, placed.grid)
    }

    /// 为美化改造的既有组件优先执行锚点安全局部重排仿真以避免构造虚假重叠快照。
    private func buildEditedCandidateSnapshot(
        base: StateSnapshot,
        widget: WidgetInstance,
        validPreferred: GridRect?,
        allowMovingLocked: Bool
    ) -> (snapshot: StateSnapshot, placedRect: GridRect) {
        var copy = base
        guard let index = copy.widgets.firstIndex(where: { $0.id == widget.id }) else {
            return (copy, widget.grid)
        }
        copy.widgets[index] = widget
        guard let validPreferred, validPreferred != widget.grid else {
            return (copy, widget.grid)
        }
        if let reflow = try? layoutSolver.resolvePlacementWithLocalReflow(
            targetPlacements: [widget.id: validPreferred],
            activeWidgets: copy.widgets,
            grid: base.grid,
            allowMovingLocked: allowMovingLocked,
            updatedAtMs: base.generatedAt
        ) {
            copy.widgets = reflow.updated
            let actualRect = reflow.updated.first { $0.id == widget.id }?.grid ?? validPreferred
            return (copy, actualRect)
        }
        return (copy, widget.grid)
    }

    /// 校验候选网格矩形是否满足最小尺寸且完整位于当前桌面网格边界内。
    private func isValidPreferredGrid(_ rect: GridRect?, grid: GridConfig) -> Bool {
        guard let rect else {
            return false
        }
        return rect.w >= CoreConstants.layoutMinWidgetDimension
            && rect.h >= CoreConstants.layoutMinWidgetDimension
            && rect.x >= 0
            && rect.y >= 0
            && rect.x + rect.w <= grid.columns
            && rect.y + rect.h <= grid.rows
    }

    /// 依据可选晋升尺寸计算回传给精修提示词的目标网格尺寸矩形。
    func resolveFeedbackRect(placedRect: GridRect, promotedSize: SizeHint?) -> GridRect {
        guard let promotedSize else {
            return placedRect
        }
        let dims = LayoutSolver.dimensions(for: promotedSize)
        return GridRect(x: placedRect.x, y: placedRect.y, w: dims.w, h: dims.h)
    }

    /// 将四档语义尺寸映射为单调递增序数以便比较尺寸晋升结果。
    func sizeRank(_ size: SizeHint) -> Int {
        switch size {
        case .small:
            0
        case .medium:
            1
        case .large:
            2
        case .extraLarge:
            3
        }
    }

    /// 格式化单组件带实图自动精修阶段的进度文案。
    func formatRefiningProgressMessage(executedRounds: Int, score: Int, nextRound: Int) -> String {
        String(
            format: LLMConstants.widgetVisualRoundRefiningFormat,
            executedRounds,
            score,
            nextRound,
            LLMConstants.widgetVisualMaxRounds
        )
    }

    /// 格式化单组件指定轮次视觉与运行期审校阶段的进度文案。
    func formatVerifyingProgressMessage(round: Int) -> String {
        String(
            format: LLMConstants.widgetVisualRoundVerifyingFormat,
            round,
            LLMConstants.widgetVisualMaxRounds
        )
    }

    /// 依次对精修组装结果应用自定义大尺寸保活与溢出尺寸晋升以防止次轮静默回缩。
    func finalizeRefinedWidgetSize(
        _ widget: WidgetInstance,
        draft: VerifiedWidgetDraft,
        bestPlacedRect: GridRect,
        input: SingleWidgetRefinementInput,
        promotedSize: SizeHint?
    ) -> WidgetInstance {
        let preserved = preserveCustomNewSizeIfNeeded(
            widget,
            draft: draft,
            bestPlacedRect: bestPlacedRect,
            input: input,
            promotedSize: promotedSize
        )
        return applyPromotedSizeIfNeeded(preserved, promotedSize: promotedSize)
    }

    /// 在新建自定义尺寸组件进入次轮精修且模型省略 preferredSize 时保留原自定义宽高与反推档位。
    private func preserveCustomNewSizeIfNeeded(
        _ widget: WidgetInstance,
        draft: VerifiedWidgetDraft,
        bestPlacedRect: GridRect,
        input: SingleWidgetRefinementInput,
        promotedSize: SizeHint?
    ) -> WidgetInstance {
        guard input.existing == nil,
              input.preferredGrid == nil,
              promotedSize == nil,
              draft.draft.preferredSize == nil,
              isCustomGridSize(bestPlacedRect) else {
            return widget
        }
        let preservedRect = GridRect(
            x: widget.grid.x,
            y: widget.grid.y,
            w: bestPlacedRect.w,
            h: bestPlacedRect.h
        )
        var copy = widget
        copy.grid = preservedRect
        copy.sizeHint = LayoutSolver.inferredSizeHint(for: preservedRect)
        return copy
    }

    /// 若本轮启用尺寸晋升且模型仍保留旧尺寸，则将组装后的组件升级至晋升档位及对应网格尺寸。
    private func applyPromotedSizeIfNeeded(_ widget: WidgetInstance, promotedSize: SizeHint?) -> WidgetInstance {
        guard let promotedSize, sizeRank(widget.sizeHint) < sizeRank(promotedSize) else {
            return widget
        }
        let dims = LayoutSolver.dimensions(for: promotedSize)
        var upgraded = widget
        upgraded.sizeHint = promotedSize
        upgraded.grid = GridRect(x: widget.grid.x, y: widget.grid.y, w: dims.w, h: dims.h)
        return upgraded
    }

    /// 判断给定网格尺寸是否偏离其反推语义档位的默认标准宽高。
    private func isCustomGridSize(_ rect: GridRect) -> Bool {
        let defaultDims = LayoutSolver.dimensions(for: LayoutSolver.inferredSizeHint(for: rect))
        return rect.w != defaultDims.w || rect.h != defaultDims.h
    }

    /// 将最终单组件可视化审校摘要写入诊断环形缓冲。
    func recordVisualReview(widgetId: String, report: VisualCritiqueReport, rounds: Int) {
        diagnosticsRecorder?.recordVisualReview(
            target: widgetId,
            rounds: rounds,
            overallScore: report.overallScore,
            geometryScore: report.geometryScore,
            visionScore: report.visionScore,
            passed: report.passed,
            providerUsed: report.providerUsed,
            summary: report.summary,
            timestampMs: clock.nowTimestampMs()
        )
    }
}
