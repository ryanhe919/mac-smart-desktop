// 提供原生液态玻璃底座坐标换算、悬浮缩放几何、微染解析与视图样式应用能力。
import AppKit
import QuartzCore
import SmartDesktopCore

/// 为 NativeGlassBackdropView 扩展几何计算、彩色微染解析与玻璃材质应用逻辑。
extension NativeGlassBackdropView {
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

    /// 计算考虑桌面悬浮同频外扩缩放后的最终 AppKit 视图矩形边界。
    public static func effectiveFrame(
        for region: HitRegion,
        containerHeight: CGFloat,
        isDragging: Bool,
        isReducedMotion: Bool
    ) -> NSRect {
        let baseFrame = appKitFrame(for: region, containerHeight: containerHeight)
        guard region.isHovered == true, !isDragging, !isReducedMotion else {
            return baseFrame
        }
        return baseFrame.insetBy(
            dx: -baseFrame.width * AppConstants.hoverScaleHalfExpansion,
            dy: -baseFrame.height * AppConstants.hoverScaleHalfExpansion
        )
    }

    /// 计算经默认圆角回退与半短边上限钳制后的连续圆角半径。
    public static func clampedCornerRadius(for region: HitRegion, frame: NSRect) -> CGFloat {
        let requested = CGFloat(region.cornerRadius ?? Double(AppConstants.defaultWidgetCornerRadius))
        let maxRadius = min(frame.width, frame.height) / 2.0
        return min(max(0, requested), max(0, maxRadius))
    }

    /// 将六位十六进制微染色值按明暗外观透明度规范转换为 sRGB 颜色。
    public static func tintedColor(from hex: String?, appearance: AppearanceMode) -> NSColor? {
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

    /// 返回与桌面卡片悬浮缩放同频的 Core Animation 贝塞尔缓动曲线。
    static func hoverTimingFunction(isEntering: Bool) -> CAMediaTimingFunction {
        if isEntering {
            return CAMediaTimingFunction(
                controlPoints: AppConstants.hoverEnterCurveC1X,
                AppConstants.hoverEnterCurveC1Y,
                AppConstants.hoverEnterCurveC2X,
                AppConstants.hoverEnterCurveC2Y
            )
        }
        return CAMediaTimingFunction(
            controlPoints: AppConstants.hoverExitCurveC1X,
            AppConstants.hoverExitCurveC1Y,
            AppConstants.hoverExitCurveC2X,
            AppConstants.hoverExitCurveC2Y
        )
    }

    /// 提取当前玻璃底座视觉起始矩形以便在连续悬停切换时平滑衔接动画。
    static func currentVisualFrame(for view: NSView) -> NSRect {
        if view.layer?.animation(forKey: AppConstants.hoverScaleAnimationKey) != nil,
           let presentationFrame = view.layer?.presentation()?.frame,
           presentationFrame.width > 0,
           presentationFrame.height > 0 {
            return presentationFrame
        }
        return view.frame
    }

    /// 计算将目标矩形图层在视觉上映射回起始矩形的起始三维缩放平移矩阵。
    static func hoverTransitionTransform(
        from oldFrame: NSRect,
        to targetFrame: NSRect,
        anchorPoint: CGPoint
    ) -> CATransform3D {
        let scaleX = oldFrame.width / targetFrame.width
        let scaleY = oldFrame.height / targetFrame.height
        let anchorX = anchorPoint.x * targetFrame.width
        let anchorY = anchorPoint.y * targetFrame.height
        let targetCenterX = targetFrame.width / 2.0 - anchorX
        let targetCenterY = targetFrame.height / 2.0 - anchorY
        let oldCenterX = oldFrame.midX - targetFrame.minX - anchorX
        let oldCenterY = oldFrame.midY - targetFrame.minY - anchorY
        var transform = CATransform3DIdentity
        transform = CATransform3DTranslate(transform, oldCenterX, oldCenterY, 0)
        transform = CATransform3DScale(transform, scaleX, scaleY, 1)
        transform = CATransform3DTranslate(transform, -targetCenterX, -targetCenterY, 0)
        return transform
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
        view.frame = spec.frame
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
        /// 更新 macOS 26 原生 NSGlassEffectView 的风格、圆角与可选低透明彩色微染。
        @available(macOS 26.0, *)
        private func applyNativeGlassStyle(_ view: NSGlassEffectView, spec: GlassSurfaceSpec) {
            view.style = spec.style == .clear ? .clear : .regular
            view.cornerRadius = spec.cornerRadius
            view.tintColor = spec.tintColor
        }
    #endif

    /// 更新 macOS 14 与 15 降级 NSVisualEffectView 的材质、连续圆角与轻量背景微染。
    private func applyFallbackGlassStyle(_ view: NSVisualEffectView, spec: GlassSurfaceSpec) {
        view.material = spec.style == .clear ? .hudWindow : .popover
        view.layer?.cornerRadius = spec.cornerRadius
        view.layer?.backgroundColor = spec.tintColor?.cgColor
    }
}

/// 封装单块原生玻璃底座视图同步所需的复用键、坐标系矩形、微染与悬浮参数。
struct GlassSurfaceSpec {
    let key: String
    let frame: NSRect
    let style: HitRegionGlassStyle
    let cornerRadius: CGFloat
    let tintColor: NSColor?
    let isHovered: Bool
}

/// 封装单块玻璃底座视图待执行的悬浮缩放起止矩形与方向信息。
struct HoverFrameAnimation {
    let view: NSView
    let fromFrame: NSRect
    let targetFrame: NSRect
    let isEntering: Bool
}
