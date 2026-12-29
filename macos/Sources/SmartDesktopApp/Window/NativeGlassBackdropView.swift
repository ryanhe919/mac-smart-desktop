// 承载原生硬件级液态玻璃底座视图并与画布热区坐标实时无滞后同步。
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

/// 依据画布上报的热区集合维护并复用原生液态玻璃视图底座。
@MainActor
public final class NativeGlassBackdropView: NSView {
    public private(set) var isReducedTransparency: Bool = false

    private var surfaceViews: [String: NSView] = [:]
    private var activeKeysInOrder: [String] = []
    private var lastRegions: [HitRegion] = []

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

    /// 在容器尺寸变化后按最新高度重算全部活跃玻璃底座视图的坐标。
    override public func layout() {
        super.layout()
        applyRegions(lastRegions)
    }

    /// 按复用键查询当前挂载的原生玻璃底座视图实例。
    public func glassSurfaceView(forKey key: String) -> NSView? {
        surfaceViews[key]
    }

    /// 根据最新交互热区集合创建、复用、更新或清理原生液态玻璃底座。
    public func updateRegions(_ regions: [HitRegion]) {
        lastRegions = regions
        applyRegions(regions)
    }

    /// 切换降低透明度无障碍降级状态并在开启时隐藏原生透明玻璃底座。
    public func setReducedTransparency(_ reduced: Bool) {
        isReducedTransparency = reduced
        isHidden = reduced
        if !reduced {
            applyRegions(lastRegions)
        }
    }

    /// 将画布左上角坐标系热区矩形精确转换为 AppKit 左下角坐标系矩形。
    public static func appKitFrame(for region: HitRegion, containerHeight: CGFloat) -> NSRect {
        let appKitY = containerHeight - CGFloat(region.y) - CGFloat(region.height)
        return NSRect(
            x: CGFloat(region.x),
            y: appKitY,
            width: CGFloat(region.width),
            height: CGFloat(region.height)
        )
    }

    /// 计算经默认圆角回退与半短边上限钳制后的连续圆角半径。
    public static func clampedCornerRadius(for region: HitRegion, frame: NSRect) -> CGFloat {
        let requested = CGFloat(region.cornerRadius ?? Double(AppConstants.defaultWidgetCornerRadius))
        let maxRadius = min(frame.width, frame.height) / 2.0
        return min(max(0, requested), max(0, maxRadius))
    }

    /// 在禁用隐式动画事务中完成全部活跃玻璃底座视图的同步与清理。
    private func applyRegions(_ regions: [HitRegion]) {
        guard !isReducedTransparency else {
            isHidden = true
            return
        }
        isHidden = false
        let specs = buildSurfaceSpecs(from: regions, containerHeight: bounds.height)
        let activeKeys = Set(specs.map(\.key))
        let orderedKeys = specs.map(\.key)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        removeStaleViews(keeping: activeKeys)
        upsertSurfaceViews(specs)
        reorderSubviewsIfNeeded(orderedKeys: orderedKeys)
        CATransaction.commit()
    }

    /// 筛选需要原生玻璃背板的热区并计算去重复用键与 AppKit 坐标规格。
    private func buildSurfaceSpecs(from regions: [HitRegion], containerHeight: CGFloat) -> [GlassSurfaceSpec] {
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
            let frame = Self.appKitFrame(for: region, containerHeight: containerHeight)
            let radius = Self.clampedCornerRadius(for: region, frame: frame)
            specs.append(GlassSurfaceSpec(key: uniqueKey, frame: frame, style: style, cornerRadius: radius))
        }
        return specs
    }

    /// 移除已不在当前活跃热区集合中的旧玻璃底座视图。
    private func removeStaleViews(keeping activeKeys: Set<String>) {
        let staleKeys = surfaceViews.keys.filter { !activeKeys.contains($0) }
        for key in staleKeys {
            surfaceViews.removeValue(forKey: key)?.removeFromSuperview()
        }
    }

    /// 复用已有玻璃视图或创建新视图并同步最新几何坐标、材质风格与圆角。
    private func upsertSurfaceViews(_ specs: [GlassSurfaceSpec]) {
        for spec in specs {
            if let existing = surfaceViews[spec.key] {
                updateGlassView(existing, spec: spec)
            } else {
                let created = makeGlassView(spec: spec)
                surfaceViews[spec.key] = created
                addSubview(created)
            }
        }
    }

    /// 在活跃热区叠放次序变更时同步调整子视图前后层叠顺序。
    private func reorderSubviewsIfNeeded(orderedKeys: [String]) {
        guard activeKeysInOrder != orderedKeys else {
            return
        }
        activeKeysInOrder = orderedKeys
        subviews = orderedKeys.compactMap { surfaceViews[$0] }
    }

    /// 按当前系统版本构造原生 NSGlassEffectView 或旧版 NSVisualEffectView 玻璃底座。
    private func makeGlassView(spec: GlassSurfaceSpec) -> NSView {
        if #available(macOS 26.0, *) {
            let glassView = NSGlassEffectView(frame: spec.frame)
            applyNativeGlass(glassView, spec: spec)
            return glassView
        }
        let effectView = NSVisualEffectView(frame: spec.frame)
        effectView.blendingMode = .behindWindow
        effectView.state = .active
        effectView.wantsLayer = true
        effectView.layer?.cornerCurve = .continuous
        effectView.layer?.masksToBounds = true
        applyFallbackGlass(effectView, spec: spec)
        return effectView
    }

    /// 将最新几何与材质规格应用至已复用的原生或降级玻璃视图。
    private func updateGlassView(_ view: NSView, spec: GlassSurfaceSpec) {
        if #available(macOS 26.0, *), let glassView = view as? NSGlassEffectView {
            applyNativeGlass(glassView, spec: spec)
        } else if let effectView = view as? NSVisualEffectView {
            applyFallbackGlass(effectView, spec: spec)
        }
    }

    /// 更新 macOS 26 原生 NSGlassEffectView 的位置、风格、圆角并清除附加着色。
    @available(macOS 26.0, *)
    private func applyNativeGlass(_ view: NSGlassEffectView, spec: GlassSurfaceSpec) {
        view.frame = spec.frame
        view.style = spec.style == .clear ? .clear : .regular
        view.cornerRadius = spec.cornerRadius
        view.tintColor = nil
    }

    /// 更新 macOS 14 与 15 降级 NSVisualEffectView 的位置、材质与连续圆角。
    private func applyFallbackGlass(_ view: NSVisualEffectView, spec: GlassSurfaceSpec) {
        view.frame = spec.frame
        view.material = spec.style == .clear ? .hudWindow : .popover
        view.layer?.cornerRadius = spec.cornerRadius
    }

    /// 解析单个热区应挂载的原生玻璃材质，忽略零面积、未声明或 none 风格热区。
    private static func resolvedGlassStyle(for region: HitRegion) -> HitRegionGlassStyle? {
        guard region.width > 0, region.height > 0, let style = region.glassStyle else {
            return nil
        }
        switch style {
        case .clear:
            return .clear
        case .regular:
            return .regular
        case .none:
            return nil
        }
    }
}

/// 封装单块原生玻璃底座视图同步所需的复用键、坐标系矩形与材质参数。
private struct GlassSurfaceSpec {
    let key: String
    let frame: NSRect
    let style: HitRegionGlassStyle
    let cornerRadius: CGFloat
}
