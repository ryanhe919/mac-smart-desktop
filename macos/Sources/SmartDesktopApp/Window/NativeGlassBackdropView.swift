// 承载原生硬件级液态玻璃底座视图并与画布热区坐标实时同步。
import AppKit
import QuartzCore
import SmartDesktopCore

/// 分层承载底层原生液态玻璃背板与上层全透明画布视图的窗口根容器。
@MainActor
public final class DesktopLayeredContentView: NSView {
    public let glassBackdropView: NativeGlassBackdropView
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

/// 依据画布上报的热区集合与主题状态维护、微染并同步缩放原生液态玻璃底座。
@MainActor
public final class NativeGlassBackdropView: NSView {
    public private(set) var isReducedTransparency: Bool = false
    public private(set) var appearanceMode: AppearanceMode = .dark
    public private(set) var isReducedMotion: Bool = false

    private var surfaceViews: [String: NSView] = [:]
    private var hoverStatesByKey: [String: Bool] = [:]
    private var activeKeysInOrder: [String] = []
    private var lastRegions: [HitRegion] = []
    private var lastIsDragging: Bool = false

    /// 返回当前挂载的原生液态玻璃底座视图实例数量。
    public var activeGlassSurfaceCount: Int {
        surfaceViews.count
    }

    /// 返回按层叠顺序排列的当前活跃玻璃底座视图复用键列表。
    public var activeGlassSurfaceIds: [String] {
        activeKeysInOrder
    }

    /// 创建全透明无底色的原生玻璃背板承载视图。
    override public init(frame frameRect: NSRect) {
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

    /// 在容器尺寸变化后按最新高度瞬时重算全部活跃玻璃底座视图坐标。
    override public func layout() {
        super.layout()
        applyRegions(lastRegions, isDragging: lastIsDragging, allowHoverAnimation: false)
    }

    /// 按复用键查询当前挂载的原生玻璃底座视图实例。
    public func glassSurfaceView(forKey key: String) -> NSView? {
        surfaceViews[key]
    }

    /// 根据最新交互热区集合与拖拽态同步原生液态玻璃底座位置、微染与悬浮缩放。
    public func updateRegions(_ regions: [HitRegion], isDragging: Bool = false) {
        lastRegions = regions
        lastIsDragging = isDragging
        applyRegions(regions, isDragging: isDragging, allowHoverAnimation: true)
    }

    /// 统一同步系统明暗外观、减弱动效与降低透明度状态至全部原生玻璃底座。
    public func updateThemeState(_ theme: ThemeState) {
        appearanceMode = theme.appearance
        isReducedMotion = theme.reducedMotion
        isReducedTransparency = theme.reducedTransparency
        isHidden = theme.reducedTransparency
        if !theme.reducedTransparency {
            applyRegions(lastRegions, isDragging: lastIsDragging, allowHoverAnimation: false)
        }
    }

    /// 切换降低透明度无障碍降级状态并在开启时隐藏原生透明玻璃底座。
    public func setReducedTransparency(_ reduced: Bool) {
        isReducedTransparency = reduced
        isHidden = reduced
        if !reduced {
            applyRegions(lastRegions, isDragging: lastIsDragging, allowHoverAnimation: false)
        }
    }

    /// 同步全部活跃玻璃底座视图并在悬浮状态变化时触发同频缩放动画。
    private func applyRegions(_ regions: [HitRegion], isDragging: Bool, allowHoverAnimation: Bool) {
        guard !isReducedTransparency else {
            isHidden = true
            return
        }
        isHidden = false
        let specs = buildSurfaceSpecs(from: regions, containerHeight: bounds.height, isDragging: isDragging)
        let activeKeys = Set(specs.map(\.key))
        let orderedKeys = specs.map(\.key)
        let canAnimateHover = allowHoverAnimation && !isDragging && !isReducedMotion

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        removeStaleViews(keeping: activeKeys)
        let pendingAnimations = upsertSurfaceViews(specs, canAnimateHover: canAnimateHover)
        reorderSubviewsIfNeeded(orderedKeys: orderedKeys)
        CATransaction.commit()

        animateHoverFrames(pendingAnimations)
    }

    /// 筛选需要原生玻璃背板的热区并计算复用键、缩放坐标、圆角与彩色微染规格。
    private func buildSurfaceSpecs(
        from regions: [HitRegion],
        containerHeight: CGFloat,
        isDragging: Bool
    ) -> [GlassSurfaceSpec] {
        var seenKeys: Set<String> = []
        var specs: [GlassSurfaceSpec] = []
        specs.reserveCapacity(regions.count)
        for (index, region) in regions.enumerated() {
            guard let style = Self.resolvedGlassStyle(for: region) else {
                continue
            }
            let baseKey = region.id ?? "\(AppConstants.hitRegionFallbackKeyPrefix)\(index)"
            let uniqueKey = seenKeys.contains(baseKey) ? "\(baseKey)-\(index)" : baseKey
            seenKeys.insert(uniqueKey)
            let frame = Self.effectiveFrame(
                for: region,
                containerHeight: containerHeight,
                isDragging: isDragging,
                isReducedMotion: isReducedMotion
            )
            let radius = Self.clampedCornerRadius(for: region, frame: frame)
            let tint = Self.tintedColor(from: region.tintColor, appearance: appearanceMode)
            let isHovered = region.isHovered == true && !isDragging && !isReducedMotion
            specs.append(
                GlassSurfaceSpec(
                    key: uniqueKey,
                    frame: frame,
                    style: style,
                    cornerRadius: radius,
                    tintColor: tint,
                    isHovered: isHovered
                )
            )
        }
        return specs
    }

    /// 移除已不在当前活跃热区集合中的旧玻璃底座视图与悬浮状态缓存。
    private func removeStaleViews(keeping activeKeys: Set<String>) {
        let staleKeys = surfaceViews.keys.filter { !activeKeys.contains($0) }
        for key in staleKeys {
            surfaceViews.removeValue(forKey: key)?.removeFromSuperview()
            hoverStatesByKey.removeValue(forKey: key)
        }
    }

    /// 复用已有玻璃视图或创建新视图并收集需要平滑过渡的悬浮缩放任务。
    private func upsertSurfaceViews(
        _ specs: [GlassSurfaceSpec],
        canAnimateHover: Bool
    ) -> [HoverFrameAnimation] {
        var pendingAnimations: [HoverFrameAnimation] = []
        for spec in specs {
            guard let existing = surfaceViews[spec.key] else {
                let created = makeGlassView(spec: spec)
                surfaceViews[spec.key] = created
                hoverStatesByKey[spec.key] = spec.isHovered
                addSubview(created)
                continue
            }
            if let animation = updateExistingSurfaceView(existing, spec: spec, canAnimateHover: canAnimateHover) {
                pendingAnimations.append(animation)
            }
        }
        return pendingAnimations
    }

    /// 更新已复用的玻璃底座视图并在悬浮状态切换引起尺寸变化时返回缩放动画任务。
    private func updateExistingSurfaceView(
        _ view: NSView,
        spec: GlassSurfaceSpec,
        canAnimateHover: Bool
    ) -> HoverFrameAnimation? {
        let previousHovered = hoverStatesByKey[spec.key] ?? false
        let shouldAnimate = canAnimateHover && previousHovered != spec.isHovered && view.frame != spec.frame
        let startFrame = shouldAnimate ? Self.currentVisualFrame(for: view) : view.frame
        hoverStatesByKey[spec.key] = spec.isHovered
        view.layer?.removeAnimation(forKey: AppConstants.hoverScaleAnimationKey)
        updateGlassView(view, spec: spec)
        guard shouldAnimate else {
            return nil
        }
        return HoverFrameAnimation(
            view: view,
            fromFrame: startFrame,
            targetFrame: spec.frame,
            isEntering: spec.isHovered
        )
    }

    /// 在活跃热区叠放次序变更时同步调整子视图前后层叠顺序。
    private func reorderSubviewsIfNeeded(orderedKeys: [String]) {
        guard activeKeysInOrder != orderedKeys else {
            return
        }
        activeKeysInOrder = orderedKeys
        subviews = orderedKeys.compactMap { surfaceViews[$0] }
    }

    /// 按悬浮进出缓动曲线对目标玻璃底座图层执行同频缩放变换动画。
    private func animateHoverFrames(_ animations: [HoverFrameAnimation]) {
        for animation in animations {
            guard let layer = animation.view.layer,
                  animation.fromFrame.width > 0,
                  animation.fromFrame.height > 0,
                  animation.targetFrame.width > 0,
                  animation.targetFrame.height > 0 else {
                continue
            }
            let fromTransform = Self.hoverTransitionTransform(
                from: animation.fromFrame,
                to: animation.targetFrame,
                anchorPoint: layer.anchorPoint
            )
            let scaleAnimation = CABasicAnimation(keyPath: AppConstants.transformAnimationKeyPath)
            scaleAnimation.fromValue = NSValue(caTransform3D: fromTransform)
            scaleAnimation.toValue = NSValue(caTransform3D: CATransform3DIdentity)
            scaleAnimation.duration = AppConstants.hoverAnimationDuration
            scaleAnimation.timingFunction = Self.hoverTimingFunction(isEntering: animation.isEntering)
            layer.add(scaleAnimation, forKey: AppConstants.hoverScaleAnimationKey)
        }
    }
}
