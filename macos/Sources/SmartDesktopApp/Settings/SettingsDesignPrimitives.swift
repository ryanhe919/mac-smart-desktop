// 定义原生设置窗口复用的无障碍环境值、颜色构造器、图标徽章与双镜面卡片容器原语。
import SwiftUI

/// 向 SwiftUI 环境值注册合并系统与 ThemeState 后的无障碍降级状态。
extension EnvironmentValues {
    // 读取当前设置窗口生效的降低透明度状态。
    @Entry var sdReducedTransparency: Bool = false

    // 读取当前设置窗口生效的减弱动态效果状态。
    @Entry var sdReducedMotion: Bool = false
}

/// 提供基于 24 位整数与十六进制字符串构造 SwiftUI 颜色的便捷初始化器。
extension Color {
    /// 使用 24 位 RGB 十六进制整数与透明度构造标准化颜色。
    init(rgbHex: UInt32, opacity: Double = 1.0) {
        let red = Double((rgbHex >> AppConstants.hexRedShift) & AppConstants.hexChannelMask)
            / AppConstants.rgbChannelMax
        let green = Double((rgbHex >> AppConstants.hexGreenShift) & AppConstants.hexChannelMask)
            / AppConstants.rgbChannelMax
        let blue = Double(rgbHex & AppConstants.hexChannelMask) / AppConstants.rgbChannelMax
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: opacity)
    }

    /// 解析带井号的六位十六进制色值字符串，格式不合法时回退为系统强调色。
    init(hexString: String) {
        let cleaned = hexString.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: AppConstants.hexColorPrefix, with: "")
        guard cleaned.count == AppConstants.hexDigitsCount,
              let value = UInt32(cleaned, radix: AppConstants.hexRadix) else {
            self = .accentColor
            return
        }
        self.init(rgbHex: value)
    }
}

/// 标识 Apple 彩色圆角方标图标徽章的四档标准几何尺寸。
public enum SettingsBadgeSize: Sendable {
    case sidebar
    case row
    case header
    case hero

    /// 返回当前档位对应的方标边长点数。
    var sideLength: CGFloat {
        switch self {
        case .sidebar: SettingsMetrics.badgeSize.sidebar
        case .row: SettingsMetrics.badgeSize.row
        case .header: SettingsMetrics.badgeSize.header
        case .hero: SettingsMetrics.badgeSize.hero
        }
    }

    /// 返回当前档位对应的连续圆角半径。
    var cornerRadius: CGFloat {
        sideLength * SettingsMetrics.badgeRadiusRatio
    }

    /// 返回当前档位内嵌白色 SF Symbol 的标准字号。
    var symbolSize: CGFloat {
        switch self {
        case .sidebar: SettingsMetrics.badgeSym.sidebar
        case .row: SettingsMetrics.badgeSym.row
        case .header: SettingsMetrics.badgeSym.header
        case .hero: SettingsMetrics.badgeSym.hero
        }
    }
}

/// 封装 Apple 彩色圆角方标顶亮到底饱和的纵向渐变色对。
public struct SettingsBadgeGradient: Sendable, Equatable {
    public let topHex: UInt32
    public let bottomHex: UInt32

    /// 使用顶部与底部 24 位十六进制色值初始化方标渐变。
    public init(topHex: UInt32, bottomHex: UInt32) {
        self.topHex = topHex
        self.bottomHex = bottomHex
    }

    /// 使用二元组色对初始化方标渐变。
    public init(_ pair: (UInt32, UInt32)) {
        topHex = pair.0
        bottomHex = pair.1
    }
}

/// 渲染遵循 Apple 原生比例与光学层次的彩色圆角方标图标。
struct SettingsIconBadge: View {
    let symbol: String
    let gradient: SettingsBadgeGradient
    let size: SettingsBadgeSize
    var isSelectedOnAccent: Bool = false

    @Environment(\.sdReducedTransparency) private var reducedTransparency

    /// 叠加纵向渐变、白 SF Symbol、内高光边与柔和彩色微投影。
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size.cornerRadius, style: .continuous)
        ZStack {
            shape.fill(
                LinearGradient(
                    colors: [Color(rgbHex: gradient.topHex), Color(rgbHex: gradient.bottomHex)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            Image(systemName: symbol)
                .font(.system(size: size.symbolSize, weight: .semibold))
                .foregroundStyle(Color.white)
                .shadow(color: Color.black.opacity(0.18), radius: 0.8, y: 0.5)
        }
        .frame(width: size.sideLength, height: size.sideLength)
        .overlay(
            shape.strokeBorder(
                LinearGradient(
                    colors: [
                        Color.white.opacity(isSelectedOnAccent ? 0.45 : 0.42),
                        Color.white.opacity(isSelectedOnAccent ? 0.35 : 0.08),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: SettingsMetrics.divider.thickness
            )
        )
        .shadow(
            color: reducedTransparency ? .clear : Color(rgbHex: gradient.bottomHex, opacity: 0.22),
            radius: reducedTransparency ? 0 : 3,
            y: reducedTransparency ? 0 : 1.5
        )
    }
}

/// 渲染 44x44pt 12pt 圆角的微染液态玻璃气泡 Hero 图标瓦片。
struct SettingsHeroIconTile: View {
    let symbol: String
    let tint: Color

    @Environment(\.sdReducedTransparency) private var reducedTransparency

    /// 绘制半透明语义微染气泡图标瓦片并在降透态切换高对比柔底。
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: SettingsMetrics.heroTileCornerRadius, style: .continuous)
        Image(systemName: symbol)
            .font(.system(size: SettingsMetrics.heroTileSymbolSize, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: SettingsMetrics.heroTileSize, height: SettingsMetrics.heroTileSize)
            .settingsGlassBubble(
                tint: tint,
                isSelected: !reducedTransparency,
                isInteractive: false,
                reducedFill: SettingsTheme.soft,
                in: shape
            )
            .accessibilityHidden(true)
    }
}

/// 渲染对齐 OhMyMac MacGroup 美学的 18pt 连续圆角双镜面材质分组卡片容器。
struct SettingsGroupCard<Content: View>: View {
    var heroTintColors: [Color]?
    @ViewBuilder let content: () -> Content

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.sdReducedTransparency) private var reducedTransparency

    /// 绘制 ultraThinMaterial 白纱底衬、内外双层 0.75pt 镜面描边或降透实面 paper。
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: SettingsMetrics.section.cardRadius, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { groupBackground(shape: shape) }
        .overlay { optionalHeroTint(shape: shape) }
        .overlay { groupBorder(shape: shape) }
    }

    /// 渲染常规透明态双层白纱毛玻璃或降透明态不透明纸底。
    @ViewBuilder
    private func groupBackground(shape: RoundedRectangle) -> some View {
        if reducedTransparency {
            shape.fill(SettingsTheme.paper)
        } else {
            ZStack {
                shape.fill(.ultraThinMaterial)
                shape.fill(
                    Color.white.opacity(
                        colorScheme == .dark
                            ? SettingsMetrics.groupVeilDarkOpacity
                            : SettingsMetrics.groupVeilLightOpacity
                    )
                )
            }
        }
    }

    /// 在非降透态按需叠加可选顶部极轻 Hero 微染渐变。
    @ViewBuilder
    private func optionalHeroTint(shape: RoundedRectangle) -> some View {
        if let heroTintColors, !reducedTransparency {
            shape.fill(LinearGradient(colors: heroTintColors, startPoint: .topLeading, endPoint: .bottomTrailing))
                .allowsHitTesting(false)
        }
    }

    /// 绘制内外双层 0.75pt 镜面描边或在降透明态绘制 0.8pt 高对比实描边。
    @ViewBuilder
    private func groupBorder(shape: RoundedRectangle) -> some View {
        if reducedTransparency {
            shape.strokeBorder(SettingsTheme.edge, lineWidth: SettingsMetrics.groupReducedStrokeWidth)
                .allowsHitTesting(false)
        } else {
            ZStack {
                shape.strokeBorder(outerRimGradient, lineWidth: SettingsMetrics.groupRimWidth)
                shape.inset(by: SettingsMetrics.groupRimWidth)
                    .strokeBorder(innerRimGradient, lineWidth: SettingsMetrics.groupRimWidth)
            }
            .allowsHitTesting(false)
        }
    }

    /// 构造外层 0.75pt 垂直渐变镜面轮廓色。
    private var outerRimGradient: LinearGradient {
        let colors: [Color] = colorScheme == .dark
            ? [Color.white.opacity(0.22), Color.white.opacity(0.07)]
            : [Color.black.opacity(0.06), Color.black.opacity(0.11)]
        return LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
    }

    /// 构造内缩 0.75pt 顶部提亮光学高光轮廓色。
    private var innerRimGradient: LinearGradient {
        let colors: [Color] = colorScheme == .dark
            ? [Color.white.opacity(0.10), Color.clear]
            : [Color.white.opacity(0.90), Color.white.opacity(0.18)]
        return LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
    }
}

/// 渲染对齐 OhMyMac GlassSurfaceCard 的 Hero 概览与 Bento KPI 玻璃表面卡片。
struct SettingsGlassSurfaceCard<Content: View>: View {
    var padding: CGFloat = SettingsMetrics.cardPad.hero
    var cornerRadius: CGFloat = SettingsMetrics.glassSurfaceHeroRadius
    var tint: Color?
    var isHighlighted: Bool = false
    @ViewBuilder let content: () -> Content

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.sdReducedTransparency) private var reducedTransparency

    /// 排布半透明白纱、可选语义微染洗色、方向描边与克制悬浮投影。
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { surfaceFill(shape: shape) }
            .overlay { surfaceBorder(shape: shape) }
            .shadow(color: shadowColor, radius: isHighlighted ? 10 : 6, y: 2)
    }

    /// 渲染常规半透明语义微染底或降透明不透明 paper 底色。
    @ViewBuilder
    private func surfaceFill(shape: RoundedRectangle) -> some View {
        if reducedTransparency {
            shape.fill(SettingsTheme.paper)
        } else {
            ZStack {
                shape.fill(
                    colorScheme == .dark
                        ? Color.white.opacity(isHighlighted ? 0.095 : 0.058)
                        : Color.white.opacity(isHighlighted ? 0.86 : 0.68)
                )
                if let tint {
                    shape.fill(tint.opacity(isHighlighted ? 0.14 : 0.065))
                }
            }
        }
    }

    /// 绘制高亮语义描边、常规微光描边或降透高对比实描边。
    private func surfaceBorder(shape: RoundedRectangle) -> some View {
        let strokeColor: Color = if reducedTransparency {
            isHighlighted ? (tint ?? SettingsTheme.accentBlue) : SettingsTheme.edge
        } else if isHighlighted {
            (tint ?? SettingsTheme.accentBlue).opacity(colorScheme == .dark ? 0.48 : 0.40)
        } else {
            SettingsTheme.edge
        }
        let lineWidth: CGFloat = isHighlighted ? 1.0 : SettingsMetrics.groupRimWidth
        return shape.strokeBorder(strokeColor, lineWidth: lineWidth)
            .allowsHitTesting(false)
    }

    /// 计算非降透态下的克制卡片投影颜色。
    private var shadowColor: Color {
        guard !reducedTransparency else {
            return .clear
        }
        return Color.black.opacity(colorScheme == .dark ? 0.18 : 0.05)
    }
}
