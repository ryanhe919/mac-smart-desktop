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
        let dims = validPreferred.map { (w: $0.w, h: $0.h) } ?? LayoutSolver.dimensions(for: widget.sizeHint)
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

    /// 将三档语义尺寸映射为单调递增序数以便比较尺寸晋升结果。
    func sizeRank(_ size: SizeHint) -> Int {
        switch size {
        case .small:
            0
        case .medium:
            1
        case .large:
            2
        }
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
