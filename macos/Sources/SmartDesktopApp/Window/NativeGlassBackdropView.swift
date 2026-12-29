// 承载原生硬件级液态玻璃底座视图并与画布热区坐标及动效实时同步。
import AppKit
import QuartzCore
import SmartDesktopCore

/// 分层承载底层原生液态玻璃背板与上层全透明画布视图的窗口根容器。
@MainActor
public final class DesktopLayeredContentView: NSView {
    /// 底层承载原生液态玻璃底座的背板视图。
    public let glassBackdropView: NativeGlassBackdropView
    /// 上层承载透明画布内容的前景视图。
    public let foregroundContentView: NSView

    /// 使用前景画布视图初始化底层玻璃背板与上层透明画布的双层容器。
    public init(frame: NSRect, foregroundContentView: NSView) {
        let contentBounds = NSRect(origin: .zero, size: frame.size)
        glassBackdropView = NativeGlassBackdropView(frame: contentBounds)
        self.foregroundContentView = foregroundContentView
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        glassBackdropView.autoresizingMask = [.width, .height]
        foregroundContentView.frame = contentBounds
        foregroundContentView.autoresizingMask = [.width, .height]
        addSubview(glassBackdropView)
        addSubview(foregroundContentView)
    }

    /// 禁止通过归档解码器直接实例化分层桌面容器。
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("DesktopLayeredContentView does not support NSCoder")
    }
}

/// 依据画布上报的热区集合与主题状态维护、微染并同频动画同步原生液态玻璃底座。
@MainActor
public final class NativeGlassBackdropView: NSView {
    /// 标识当前是否处于系统降低透明度无障碍降级态。
    public private(set) var isReducedTransparency: Bool = false
    /// 记录当前同步的系统明暗外观模式。
    public private(set) var appearanceMode: AppearanceMode = .dark
    /// 标识当前是否处于系统减弱动态效果无障碍降级态。
    public private(set) var isReducedMotion: Bool = false

    /// 按热区复用键索引的当前活跃原生玻璃底座视图表。
    private var surfaceViews: [String: NSView] = [:]
    /// 按热区复用键记录的未悬浮外扩基准 AppKit 矩形表。
    private var baseFramesByKey: [String: NSRect] = [:]
    /// 按热区复用键记录的上一帧桌面悬浮状态表。
    private var hoverStatesByKey: [String: Bool] = [:]
    /// 按热区复用键记录的上一帧原生玻璃材质风格表。
    private var stylesByKey: [String: HitRegionGlassStyle] = [:]
    /// 存放正在播放退场动画的孤立玻璃底座视图表。
    private var exitingViewsByKey: [String: NSView] = [:]
    /// 记录正在退场中的孤立玻璃底座原有材质风格以保持层叠秩序。
    private var exitingStylesByKey: [String: HitRegionGlassStyle] = [:]
    /// 按退场先后顺序记录当前处于退场动画中的底座复用键列表。
    private var exitingKeyOrder: [String] = []
    /// 按当前层叠顺序排列的活跃玻璃底座复用键列表。
    private var activeKeysInOrder: [String] = []
    /// 最近一次画布上报的交互热区原始列表。
    private var lastRegions: [HitRegion] = []
    /// 最近一次热区上报携带的拖拽或缩放状态标记。
    private var lastIsDragging: Bool = false
    /// 最近一次完成容器布局同步的视图尺寸。
    private var lastLayoutSize: NSSize = .zero
    /// 标识是否已完成首帧冷启动底座同步以启用后续入场动画。
    private var hasCompletedInitialSync: Bool = false

    /// 返回当前挂载的原生液态玻璃底座视图实例数量。
    public var activeGlassSurfaceCount: Int {
        surfaceViews.count
    }

    /// 返回按层叠顺序排列的当前活跃玻璃底座视图复用键列表。
    public var activeGlassSurfaceIds: [String] {
        activeKeysInOrder
    }

    /// 返回当前正处于退场动画中的孤立玻璃底座视图数量。
    public var exitingGlassSurfaceCount: Int {
        exitingViewsByKey.count
    }

    /// 创建全透明无底色的原生玻璃背板承载视图。
    override public init(frame frameRect: NSRect) {
        lastLayoutSize = frameRect.size
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    /// 禁止通过归档解码器直接实例化原生玻璃背板视图。
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("NativeGlassBackdropView does not support NSCoder")
    }

    /// 始终返回空命中视图以确保底层玻璃背板不截获任何指针交互事件。
    override public func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    /// 在容器尺寸实际变化时清理退场与残留动画并按最新高度瞬时重算全部底座坐标。
    override public func layout() {
        super.layout()
        guard bounds.size != lastLayoutSize else {
            return
        }
        lastLayoutSize = bounds.size
        clearTransientAnimations()
        applyRegions(lastRegions, isDragging: lastIsDragging, wasDragging: false, allowAnimations: false)
    }

    /// 按复用键查询当前活跃挂载的原生玻璃底座视图实例。
    public func glassSurfaceView(forKey key: String) -> NSView? {
        surfaceViews[key]
    }

    /// 按复用键查询当前正在播放退场动画的孤立玻璃底座视图实例。
    public func exitingGlassSurfaceView(forKey key: String) -> NSView? {
        exitingViewsByKey[key]
    }

    /// 根据最新交互热区集合与拖拽态同频同步原生液态玻璃底座位置、微染与全场景动效。
    public func updateRegions(_ regions: [HitRegion], isDragging: Bool = false) {
        let wasDragging = lastIsDragging
        lastRegions = regions
        lastIsDragging = isDragging
        applyRegions(regions, isDragging: isDragging, wasDragging: wasDragging, allowAnimations: true)
    }

    /// 统一同步系统明暗外观、减弱动效与降低透明度状态至全部原生玻璃底座。
    public func updateThemeState(_ theme: ThemeState) {
        appearanceMode = theme.appearance
        isReducedMotion = theme.reducedMotion
        isReducedTransparency = theme.reducedTransparency
        isHidden = theme.reducedTransparency
        if theme.reducedMotion || theme.reducedTransparency {
            clearTransientAnimations()
        }
        if !theme.reducedTransparency {
            applyRegions(lastRegions, isDragging: lastIsDragging, wasDragging: false, allowAnimations: false)
        }
    }

    /// 切换降低透明度无障碍降级状态并在开启时隐藏底座与清理退场残留动画。
    public func setReducedTransparency(_ reduced: Bool) {
        isReducedTransparency = reduced
        isHidden = reduced
        if reduced {
            clearTransientAnimations()
            return
        }
        applyRegions(lastRegions, isDragging: lastIsDragging, wasDragging: false, allowAnimations: false)
    }

    /// 立即清理全部退场玻璃底座并移除所有活跃视图上残留的帧过渡与生命周期动画。
    public func clearTransientAnimations() {
        clearExitingViews()
        removeActiveAnimations()
    }

    /// 在退场动画结束后校验视图身份并从退场集合与父视图安全移除。
    func finishExitingView(_ view: NSView, forKey key: String) {
        guard exitingViewsByKey[key] === view else {
            return
        }
        exitingViewsByKey.removeValue(forKey: key)
        exitingStylesByKey.removeValue(forKey: key)
        exitingKeyOrder.removeAll { $0 == key }
        removeLayerAnimations(from: view)
        view.removeFromSuperview()
    }

    /// 同步全部活跃玻璃底座视图并在条件满足时派发同频帧过渡与进退场动画。
    private func applyRegions(
        _ regions: [HitRegion],
        isDragging: Bool,
        wasDragging: Bool,
        allowAnimations: Bool
    ) {
        guard !isReducedTransparency else {
            isHidden = true
            return
        }
        isHidden = false
        let specs = buildSurfaceSpecs(from: regions, containerHeight: bounds.height, isDragging: isDragging)
        let activeKeys = Set(specs.map(\.key))
        let orderedKeys = specs.map(\.key)
        let canAnimate = allowAnimations && !isDragging && !isReducedMotion

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let pendingExits = removeStaleViews(keeping: activeKeys, canAnimate: canAnimate)
        let upsertBatch = upsertSurfaceViews(specs, wasDragging: wasDragging, canAnimate: canAnimate)
        reorderSubviewsIfNeeded(orderedKeys: orderedKeys)
        CATransaction.commit()

        if !specs.isEmpty {
            hasCompletedInitialSync = true
        }
        animateFrameTransitions(upsertBatch.frameTransitions)
        animateSurfaceMounts(upsertBatch.mountedSurfaces)
        animateSurfaceExits(pendingExits)
    }

    /// 移除已失效的活跃玻璃底座并将允许动效的底座按既定层叠次序转入同频退场队列。
    private func removeStaleViews(keeping activeKeys: Set<String>, canAnimate: Bool) -> [SurfaceExitAnimation] {
        let orderedStaleKeys = activeKeysInOrder.filter { !activeKeys.contains($0) }
        let remainingStaleKeys = surfaceViews.keys
            .filter { !activeKeys.contains($0) && !orderedStaleKeys.contains($0) }
            .sorted()
        let staleKeys = orderedStaleKeys + remainingStaleKeys
        var pendingExits: [SurfaceExitAnimation] = []
        for key in staleKeys {
            guard let view = surfaceViews.removeValue(forKey: key) else {
                continue
            }
            let previousStyle = stylesByKey.removeValue(forKey: key)
            baseFramesByKey.removeValue(forKey: key)
            hoverStatesByKey.removeValue(forKey: key)
            guard canAnimate, let previousStyle else {
                removeLayerAnimations(from: view)
                view.removeFromSuperview()
                continue
            }
            pendingExits.append(prepareExitingView(view, forKey: key, style: previousStyle))
        }
        return pendingExits
    }

    /// 将待退场的玻璃底座定格在当前视觉位置并按退场次序登记到退场映射表。
    private func prepareExitingView(
        _ view: NSView,
        forKey key: String,
        style: HitRegionGlassStyle
    ) -> SurfaceExitAnimation {
        let startFrame = Self.currentVisualFrame(for: view)
        let startOpacity = Self.currentVisualOpacity(for: view)
        removeLayerAnimations(from: view)
        if view.frame != startFrame {
            view.frame = startFrame
        }
        cancelExitingView(forKey: key)
        exitingViewsByKey[key] = view
        exitingStylesByKey[key] = style
        exitingKeyOrder.append(key)
        return SurfaceExitAnimation(key: key, view: view, style: style, fromOpacity: startOpacity)
    }

    /// 复用已有玻璃视图或挂载新视图并收集需要执行的帧过渡与入场动画批次。
    private func upsertSurfaceViews(
        _ specs: [GlassSurfaceSpec],
        wasDragging: Bool,
        canAnimate: Bool
    ) -> UpsertTransitionBatch {
        var frameTransitions: [FrameTransitionAnimation] = []
        var mountedSurfaces: [SurfaceMountAnimation] = []
        for spec in specs {
            guard let existing = surfaceViews[spec.key] else {
                if let mounted = mountNewSurfaceView(spec, canAnimate: canAnimate) {
                    mountedSurfaces.append(mounted)
                }
                continue
            }
            if let transition = updateExistingSurfaceView(
                existing,
                spec: spec,
                wasDragging: wasDragging,
                canAnimate: canAnimate
            ) {
                frameTransitions.append(transition)
            }
        }
        return UpsertTransitionBatch(frameTransitions: frameTransitions, mountedSurfaces: mountedSurfaces)
    }

    /// 创建并挂载新玻璃底座视图，若满足入场条件则返回对应的入场动画任务。
    private func mountNewSurfaceView(_ spec: GlassSurfaceSpec, canAnimate: Bool) -> SurfaceMountAnimation? {
        cancelExitingView(forKey: spec.key)
        let created = makeGlassView(spec: spec)
        surfaceViews[spec.key] = created
        baseFramesByKey[spec.key] = spec.baseFrame
        hoverStatesByKey[spec.key] = spec.isHovered
        stylesByKey[spec.key] = spec.style
        addSubview(created)
        guard canAnimate, hasCompletedInitialSync else {
            return nil
        }
        return SurfaceMountAnimation(key: spec.key, view: created, style: spec.style)
    }

    /// 更新已复用的玻璃底座视图并在满足动效条件时返回对应的帧过渡动画任务。
    private func updateExistingSurfaceView(
        _ view: NSView,
        spec: GlassSurfaceSpec,
        wasDragging: Bool,
        canAnimate: Bool
    ) -> FrameTransitionAnimation? {
        let previousBaseFrame = baseFramesByKey[spec.key] ?? view.frame
        let previousHovered = hoverStatesByKey[spec.key] ?? false
        let previousStyle = stylesByKey[spec.key]
        recordSurfaceState(for: spec)
        guard canAnimate else {
            removeLayerAnimations(from: view)
            updateGlassView(view, spec: spec)
            return nil
        }
        let kind = Self.resolveFrameTransitionKind(
            style: spec.style,
            previousStyle: previousStyle,
            previousBaseFrame: previousBaseFrame,
            newBaseFrame: spec.baseFrame,
            previousHovered: previousHovered,
            newHovered: spec.isHovered,
            wasDragging: wasDragging
        )
        guard let kind else {
            applyImmediateFrameUpdate(to: view, spec: spec)
            return nil
        }
        return prepareFrameTransition(for: view, spec: spec, kind: kind)
    }

    /// 记录当前活跃玻璃底座的最新基准矩形、悬浮态与材质风格缓存。
    private func recordSurfaceState(for spec: GlassSurfaceSpec) {
        baseFramesByKey[spec.key] = spec.baseFrame
        hoverStatesByKey[spec.key] = spec.isHovered
        stylesByKey[spec.key] = spec.style
    }

    /// 对无需帧过渡的复用底座应用瞬时几何更新，并在显著形变时中断残留动画。
    private func applyImmediateFrameUpdate(to view: NSView, spec: GlassSurfaceSpec) {
        if Self.hasFrameChange(from: view.frame, to: spec.frame) {
            view.layer?.removeAnimation(forKey: AppConstants.frameTransitionAnimationKey)
            if spec.style == .regular {
                view.layer?.removeAnimation(forKey: AppConstants.widgetLifecycleAnimationKey)
            }
        }
        updateGlassView(view, spec: spec)
    }

    /// 提取当前视觉矩形、更新目标几何并在存在显著位差时构造帧过渡动画任务。
    private func prepareFrameTransition(
        for view: NSView,
        spec: GlassSurfaceSpec,
        kind: FrameTransitionKind
    ) -> FrameTransitionAnimation? {
        let startFrame = Self.currentVisualFrame(for: view)
        removeLayerAnimations(from: view)
        updateGlassView(view, spec: spec)
        guard Self.hasFrameChange(from: startFrame, to: spec.frame) else {
            return nil
        }
        return FrameTransitionAnimation(view: view, fromFrame: startFrame, targetFrame: spec.frame, kind: kind)
    }

    /// 在实际子视图层叠序列偏离确定性目标顺序时通过原地排序对齐而不拆挂视图。
    private func reorderSubviewsIfNeeded(orderedKeys: [String]) {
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

    /// 构造按退场清玻璃、活跃底座与退场浮层玻璃分层的确定性子视图顺序列表。
    private func buildDesiredSubviewOrder(orderedKeys: [String]) -> [NSView] {
        let exitingClearViews = exitingKeyOrder.compactMap { key in
            exitingStylesByKey[key] == .clear ? exitingViewsByKey[key] : nil
        }
        let activeSubviews = orderedKeys.compactMap { surfaceViews[$0] }
        let exitingRegularViews = exitingKeyOrder.compactMap { key in
            exitingStylesByKey[key] == .regular ? exitingViewsByKey[key] : nil
        }
        return exitingClearViews + activeSubviews + exitingRegularViews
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

    /// 立即取消并移除指定复用键正在播放的退场玻璃底座视图。
    private func cancelExitingView(forKey key: String) {
        exitingStylesByKey.removeValue(forKey: key)
        exitingKeyOrder.removeAll { $0 == key }
        guard let exitingView = exitingViewsByKey.removeValue(forKey: key) else {
            return
        }
        removeLayerAnimations(from: exitingView)
        exitingView.removeFromSuperview()
    }

    /// 立即清空所有处于退场动画中的孤立玻璃底座视图。
    private func clearExitingViews() {
        let views = Array(exitingViewsByKey.values)
        exitingViewsByKey.removeAll()
        exitingStylesByKey.removeAll()
        exitingKeyOrder.removeAll()
        for view in views {
            removeLayerAnimations(from: view)
            view.removeFromSuperview()
        }
    }

    /// 清除全部当前活跃玻璃底座视图图层上残留的显式过渡动画。
    private func removeActiveAnimations() {
        for view in surfaceViews.values {
            removeLayerAnimations(from: view)
        }
    }
}
