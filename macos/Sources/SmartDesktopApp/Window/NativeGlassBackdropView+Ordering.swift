// 提供原生液态玻璃底座按语义 Z 轴分层排序与原地子视图秩序对齐能力。
import AppKit
import SmartDesktopCore

/// 封装参与语义 Z 轴排序的单枚原生玻璃底座视图及其排序键。
private struct OrderedGlassSubview {
    let view: NSView
    let zLayer: Int
    let isActiveRank: Int
    let sequenceIndex: Int
}

/// 为 NativeGlassBackdropView 暴露稳定语义分层权重查询能力供端到端与回归校验。
public extension NativeGlassBackdropView {
    /// 返回指定热区复用键、材质风格与退场态对应的语义 Z 轴分层权重。
    static func semanticZLayer(
        forKey key: String,
        style: HitRegionGlassStyle,
        isExiting: Bool
    ) -> Int {
        if style == .clear {
            return isExiting ? AppConstants.glassZLayerExitingClear : AppConstants.glassZLayerActiveClear
        }
        if key == AppConstants.contextMenuHitRegionId {
            return AppConstants.glassZLayerContextMenu
        }
        if AppConstants.sidePopoverHitRegionIds.contains(key) {
            return AppConstants.glassZLayerSidePopover
        }
        if key == AppConstants.historyDrawerHitRegionId {
            return AppConstants.glassZLayerHistoryDrawer
        }
        if isDockOrPillOverlayKey(key) {
            return AppConstants.glassZLayerDockAndPill
        }
        return AppConstants.glassZLayerDraggingWidget
    }

    /// 判断给定热区标识是否归属于底部 Dock、状态或编辑胶囊语义层级。
    private static func isDockOrPillOverlayKey(_ key: String) -> Bool {
        if AppConstants.dockAndPillHitRegionIds.contains(key) {
            return true
        }
        return key.hasPrefix(AppConstants.editHitRegionPrefix)
            || key.hasPrefix(AppConstants.promptHitRegionPrefix)
            || key.hasPrefix(AppConstants.suggestionHitRegionPrefix)
            || key.hasPrefix(AppConstants.emptyDesktopHitRegionPrefix)
            || key.hasPrefix(AppConstants.desktopOverlayPillPrefix)
    }
}

/// 为 NativeGlassBackdropView 扩展基于语义层级的原地子视图排序实现。
extension NativeGlassBackdropView {
    /// 在实际子视图层叠序列偏离确定性语义目标顺序时通过原地排序对齐而不拆挂视图。
    func reorderSubviewsIfNeeded(orderedKeys: [String]) {
        activeKeysInOrder = orderedKeys
        let desiredViews = buildDesiredSubviewOrder(orderedKeys: orderedKeys)
        let currentIds = subviews.map(ObjectIdentifier.init)
        let desiredIds = desiredViews.map(ObjectIdentifier.init)
        guard currentIds != desiredIds else {
            return
        }
        var rankById: [ObjectIdentifier: Int] = [:]
        rankById.reserveCapacity(desiredIds.count)
        for (index, identifier) in desiredIds.enumerated() {
            rankById[identifier] = index
        }
        withUnsafeMutablePointer(to: &rankById) { pointer in
            sortSubviews(Self.compareSubviewsByRank, context: UnsafeMutableRawPointer(pointer))
        }
    }

    /// 按语义 Z 层权重将活跃与退场中的全部玻璃底座统一排序，确保退场浮层停留在各自原语义层。
    func buildDesiredSubviewOrder(orderedKeys: [String]) -> [NSView] {
        var entries: [OrderedGlassSubview] = []
        entries.reserveCapacity(exitingKeyOrder.count + orderedKeys.count)
        for (index, key) in exitingKeyOrder.enumerated() {
            guard let view = exitingViewsByKey[key], let style = exitingStylesByKey[key] else {
                continue
            }
            entries.append(
                OrderedGlassSubview(
                    view: view,
                    zLayer: Self.semanticZLayer(forKey: key, style: style, isExiting: true),
                    isActiveRank: 0,
                    sequenceIndex: index
                )
            )
        }
        for (index, key) in orderedKeys.enumerated() {
            guard let view = surfaceViews[key], let style = stylesByKey[key] else {
                continue
            }
            entries.append(
                OrderedGlassSubview(
                    view: view,
                    zLayer: Self.semanticZLayer(forKey: key, style: style, isExiting: false),
                    isActiveRank: 1,
                    sequenceIndex: index
                )
            )
        }
        entries.sort { lhs, rhs in
            if lhs.zLayer != rhs.zLayer {
                return lhs.zLayer < rhs.zLayer
            }
            if lhs.isActiveRank != rhs.isActiveRank {
                return lhs.isActiveRank < rhs.isActiveRank
            }
            return lhs.sequenceIndex < rhs.sequenceIndex
        }
        return entries.map(\.view)
    }

    /// 按目标层叠排名表比较两枚子视图的先后顺序供原地排序使用。
    private nonisolated static let compareSubviewsByRank: @convention(c) (
        NSView, NSView, UnsafeMutableRawPointer?
    ) -> ComparisonResult = { lhs, rhs, context in
        guard let context else {
            return .orderedSame
        }
        let ranks = context.assumingMemoryBound(to: [ObjectIdentifier: Int].self).pointee
        let leftRank = ranks[ObjectIdentifier(lhs)] ?? Int.max
        let rightRank = ranks[ObjectIdentifier(rhs)] ?? Int.max
        if leftRank < rightRank {
            return .orderedAscending
        }
        if leftRank > rightRank {
            return .orderedDescending
        }
        return .orderedSame
    }
}
