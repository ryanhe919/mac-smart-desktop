// 提供原生液态玻璃底座坐标换算、悬浮外扩几何、微染解析与材质样式应用能力。
import AppKit
import QuartzCore
import SmartDesktopCore

/// 为 NativeGlassBackdropView 暴露跨端坐标换算、圆角钳制与微染解析公开静态能力。
public extension NativeGlassBackdropView {
    /// 将画布左上角坐标系热区矩形精确转换为 AppKit 左下角坐标系矩形。
    static func appKitFrame(for region: HitRegion, containerHeight: CGFloat) -> NSRect {
        let appKitY = containerHeight - CGFloat(region.y) - CGFloat(region.height)
        return NSRect(
            x: CGFloat(region.x),
            y: appKitY,
            width: CGFloat(region.width),
            height: CGFloat(region.height)
        )
    }

    /// 计算考虑桌面悬浮同频外扩缩放后的最终 AppKit 视图矩形边界。
    static func effectiveFrame(
        for region: HitRegion,
        containerHeight: CGFloat,
        isDragging: Bool,
        isReducedMotion: Bool
    ) -> NSRect {
        let baseFrame = appKitFrame(for: region, containerHeight: containerHeight)
        return effectiveFrame(
            from: baseFrame,
            isHovered: region.isHovered == true,
            isDragging: isDragging,
            isReducedMotion: isReducedMotion
        )
    }

    /// 基于已换算好的 AppKit 基准矩形按悬浮、拖拽与减弱动效状态计算最终视觉矩形边界。
    static func effectiveFrame(
        from baseFrame: NSRect,
        isHovered: Bool,
        isDragging: Bool,
        isReducedMotion: Bool
    ) -> NSRect {
        guard isHovered, !isDragging, !isReducedMotion else {
            return baseFrame
        }
        return baseFrame.insetBy(
            dx: -baseFrame.width * AppConstants.hoverScaleHalfExpansion,
            dy: -baseFrame.height * AppConstants.hoverScaleHalfExpansion
        )
    }

    /// 计算经默认圆角回退与半短边上限钳制后的连续圆角半径。
    static func clampedCornerRadius(for region: HitRegion, frame: NSRect) -> CGFloat {
        let requested = CGFloat(region.cornerRadius ?? Double(AppConstants.defaultWidgetCornerRadius))
        let maxRadius = min(frame.width, frame.height) * AppConstants.centerAnchorRatio
        return min(max(0, requested), max(0, maxRadius))
    }

    /// 将六位十六进制微染色值按明暗外观透明度规范转换为 sRGB 颜色。
    static func tintedColor(from hex: String?, appearance: AppearanceMode) -> NSColor? {
        guard let hex,
              hex.count == CoreConstants.hexColorLength,
              hex.hasPrefix(AppConstants.hexColorPrefix) else {
            return nil
        }
        let digits = hex.dropFirst()
        guard digits.count == AppConstants.hexDigitsCount,
              digits.allSatisfy(\.isHexDigit),
              let rgb = UInt32(digits, radix: AppConstants.hexRadix) else {
            return nil
        }
        let divisor = CGFloat(AppConstants.rgbChannelMax)
        let red = CGFloat((rgb >> AppConstants.hexRedShift) & AppConstants.hexChannelMask) / divisor
        let green = CGFloat((rgb >> AppConstants.hexGreenShift) & AppConstants.hexChannelMask) / divisor
        let blue = CGFloat(rgb & AppConstants.hexChannelMask) / divisor
        let alpha = appearance == .light ? AppConstants.glassTintAlphaLight : AppConstants.glassTintAlphaDark
        return NSColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }
}

/// 为 NativeGlassBackdropView 扩展热区规格构建与原生玻璃视图材质应用逻辑。
extension NativeGlassBackdropView {
    /// 解析单个热区应挂载的原生玻璃材质，忽略零面积、未声明或 none 风格热区。
    static func resolvedGlassStyle(for region: HitRegion) -> HitRegionGlassStyle? {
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

    /// 筛选需要原生玻璃背板的热区并生成包含复用键、基准与缩放坐标、圆角与微染的规格列表。
    func buildSurfaceSpecs(
        from regions: [HitRegion],
        containerHeight: CGFloat,
        isDragging: Bool
    ) -> [GlassSurfaceSpec] {
        var seenKeys: Set<String> = []
        var specs: [GlassSurfaceSpec] = []
        specs.reserveCapacity(regions.count)
        for (index, region) in regions.enumerated() {
            guard let spec = makeSurfaceSpec(
                for: region,
                index: index,
                seenKeys: &seenKeys,
                containerHeight: containerHeight,
                isDragging: isDragging
            ) else {
                continue
            }
            specs.append(spec)
        }
        return specs
    }

    /// 将单条交互热区解析为包含唯一复用键、基准矩形与微染参数的原生玻璃规格。
    private func makeSurfaceSpec(
        for region: HitRegion,
        index: Int,
        seenKeys: inout Set<String>,
        containerHeight: CGFloat,
        isDragging: Bool
    ) -> GlassSurfaceSpec? {
        guard let style = Self.resolvedGlassStyle(for: region) else {
            return nil
        }
        let baseKey = region.id ?? "\(AppConstants.hitRegionFallbackKeyPrefix)\(index)"
        let uniqueKey = seenKeys.contains(baseKey) ? "\(baseKey)-\(index)" : baseKey
        seenKeys.insert(uniqueKey)
        let baseFrame = Self.appKitFrame(for: region, containerHeight: containerHeight)
        let isHovered = region.isHovered == true && !isDragging && !isReducedMotion
        let frame = Self.effectiveFrame(
            from: baseFrame,
            isHovered: region.isHovered == true,
            isDragging: isDragging,
            isReducedMotion: isReducedMotion
        )
        let radius = Self.clampedCornerRadius(for: region, frame: frame)
        let tint = Self.tintedColor(from: region.tintColor, appearance: appearanceMode)
        return GlassSurfaceSpec(
            key: uniqueKey,
            baseFrame: baseFrame,
            frame: frame,
            style: style,
            cornerRadius: radius,
            tintColor: tint,
            isHovered: isHovered
        )
    }

    /// 按当前系统版本构造原生 NSGlassEffectView 或旧版 NSVisualEffectView 玻璃底座。
    func makeGlassView(spec: GlassSurfaceSpec) -> NSView {
        #if compiler(>=6.2)
            if #available(macOS 26.0, *) {
                let glassView = NSGlassEffectView(frame: spec.frame)
                glassView.wantsLayer = true
                applyNativeGlassStyle(glassView, spec: spec)
                return glassView
            }
        #endif
        let effectView = NSVisualEffectView(frame: spec.frame)
        effectView.blendingMode = .behindWindow
        effectView.state = .active
        effectView.wantsLayer = true
        effectView.layer?.cornerCurve = .continuous
        effectView.layer?.masksToBounds = true
        applyFallbackGlassStyle(effectView, spec: spec)
        return effectView
    }

    /// 将最新几何坐标与材质微染规格瞬时应用至已复用的玻璃视图。
    func updateGlassView(_ view: NSView, spec: GlassSurfaceSpec) {
        if view.frame != spec.frame {
            view.frame = spec.frame
        }
        #if compiler(>=6.2)
            if #available(macOS 26.0, *), let glassView = view as? NSGlassEffectView {
                applyNativeGlassStyle(glassView, spec: spec)
                return
            }
        #endif
        if let effectView = view as? NSVisualEffectView {
            applyFallbackGlassStyle(effectView, spec: spec)
        }
    }

    #if compiler(>=6.2)
        /// 按需更新 macOS 26 原生 NSGlassEffectView 的风格、圆角与可选低透明彩色微染，未变更时跳过写入。
        @available(macOS 26.0, *)
        private func applyNativeGlassStyle(_ view: NSGlassEffectView, spec: GlassSurfaceSpec) {
            let targetStyle: NSGlassEffectView.Style = spec.style == .clear ? .clear : .regular
            if view.style != targetStyle {
                view.style = targetStyle
            }
            if view.cornerRadius != spec.cornerRadius {
                view.cornerRadius = spec.cornerRadius
            }
            if view.tintColor != spec.tintColor {
                view.tintColor = spec.tintColor
            }
        }
    #endif

    /// 按需更新 macOS 14 与 15 降级 NSVisualEffectView 的材质、连续圆角与轻量背景微染，未变更时跳过写入。
    private func applyFallbackGlassStyle(_ view: NSVisualEffectView, spec: GlassSurfaceSpec) {
        let targetMaterial: NSVisualEffectView.Material = spec.style == .clear ? .hudWindow : .popover
        if view.material != targetMaterial {
            view.material = targetMaterial
        }
        guard let layer = view.layer else {
            return
        }
        if layer.cornerRadius != spec.cornerRadius {
            layer.cornerRadius = spec.cornerRadius
        }
        let targetCGColor = spec.tintColor?.cgColor
        if layer.backgroundColor != targetCGColor {
            layer.backgroundColor = targetCGColor
        }
    }
}

/// 封装单块原生玻璃底座视图同步所需的复用键、基准与缩放矩形、微染与悬浮参数。
struct GlassSurfaceSpec {
    /// 用于复用底座视图的唯一热区标识键。
    let key: String
    /// 未施加悬浮外扩前的 AppKit 基准布局矩形。
    let baseFrame: NSRect
    /// 施加悬浮外扩后的最终 AppKit 视觉矩形。
    let frame: NSRect
    /// 热区声明的原生玻璃材质风格。
    let style: HitRegionGlassStyle
    /// 经上限钳制后的连续圆角半径。
    let cornerRadius: CGFloat
    /// 适配明暗外观后的可选低透明微染颜色。
    let tintColor: NSColor?
    /// 标识当前底座是否处于桌面悬浮放大态。
    let isHovered: Bool
}
