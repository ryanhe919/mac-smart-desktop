// 定义原生设置窗口复用的液态玻璃容器、Apple 彩色方标与 Grouped Inset 分组卡片原语。
import SwiftUI

/// 定义向设置视图树透传的降低透明度无障碍环境键。
private struct SDReducedTransparencyKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

/// 定义向设置视图树透传的减弱动态效果无障碍环境键。
private struct SDReducedMotionKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

/// 向 SwiftUI 环境值注册合并系统与 ThemeState 后的无障碍降级状态。
extension EnvironmentValues {
    /// 读取当前设置窗口生效的降低透明度状态。
    var sdReducedTransparency: Bool {
        get { self[SDReducedTransparencyKey.self] }
        set { self[SDReducedTransparencyKey.self] = newValue }
    }

    /// 读取当前设置窗口生效的减弱动态效果状态。
    var sdReducedMotion: Bool {
        get { self[SDReducedMotionKey.self] }
        set { self[SDReducedMotionKey.self] = newValue }
    }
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

/// 为向导等兼容卡片在 macOS 26 以上应用液态玻璃并在旧版或降透模式优雅回退。
struct SettingsGlassCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var systemReducedTransparency
    @Environment(\.sdReducedTransparency) private var themeReducedTransparency

    /// 根据系统版本与降透状态为卡片容器应用对应层级表面材质。
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: AppConstants.settingsCardCornerRadius, style: .continuous)
        let isReduced = systemReducedTransparency || themeReducedTransparency
        if isReduced {
            let fillHex = colorScheme == .dark ? SettingsColors.surfaceD.card : SettingsColors.surfaceL.card
            let stroke = colorScheme == .dark
                ? Color.white.opacity(0.16)
                : Color(rgbHex: SettingsColors.slateInk, opacity: 0.16)
            content
                .padding(AppConstants.settingsCardPadding)
                .background(Color(rgbHex: fillHex), in: shape)
                .overlay(shape.strokeBorder(stroke, lineWidth: SettingsMetrics.divider.thickness))
        } else if #available(macOS 26.0, *) {
            content
                .padding(AppConstants.settingsCardPadding)
                .glassEffect(.regular, in: shape)
        } else {
            content
                .padding(AppConstants.settingsCardPadding)
                .background(.ultraThinMaterial, in: shape)
                .overlay(
                    shape.strokeBorder(
                        Color.white.opacity(AppConstants.settingsCardFallbackStrokeOpacity),
                        lineWidth: AppConstants.settingsCardFallbackStrokeWidth
                    )
                )
        }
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

/// 渲染遵循 macOS System Settings 几何比例与光学层次的彩色圆角方标图标。
struct SettingsIconBadge: View {
    let symbol: String
    let gradient: SettingsBadgeGradient
    let size: SettingsBadgeSize
    var isSelectedOnAccent: Bool = false

    @Environment(\.sdReducedTransparency) private var reducedTransparency

    /// 叠加纵向渐变、白 SF Symbol、0.5pt 内高光边与柔和彩色微投影。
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
            color: reducedTransparency ? .clear : Color(rgbHex: gradient.bottomHex, opacity: 0.24),
            radius: reducedTransparency ? 0 : 3,
            y: reducedTransparency ? 0 : 1.5
        )
    }
}

/// 渲染遵循单层模糊红线的 Grouped Inset 分组卡片容器，零背景模糊。
struct SettingsGroupCard<Content: View>: View {
    var heroTintColors: [Color]?
    @ViewBuilder let content: () -> Content

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.sdReducedTransparency) private var reducedTransparency

    /// 绘制 12pt 圆角克制明暗底衬、0.5pt 描边、顶部微高光与可选 Hero 顶光。
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: SettingsMetrics.section.cardRadius, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardFill, in: shape)
        .overlay {
            if let heroTintColors, !reducedTransparency {
                shape.fill(
                    LinearGradient(
                        colors: heroTintColors,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .allowsHitTesting(false)
            }
        }
        .overlay(shape.strokeBorder(borderGradient, lineWidth: SettingsMetrics.divider.thickness))
        .shadow(color: shadowColor, radius: colorScheme == .dark ? 3 : 2, y: 1)
    }

    /// 计算当前明暗与降透模式下的分组卡片填充底色。
    private var cardFill: Color {
        if reducedTransparency {
            return Color(rgbHex: colorScheme == .dark ? SettingsColors.surfaceD.card : SettingsColors.surfaceL.card)
        }
        if colorScheme == .dark {
            return Color.white.opacity(0.055)
        }
        if #available(macOS 26.0, *) {
            return Color.white.opacity(0.82)
        }
        return Color.white.opacity(0.88)
    }

    /// 构造含顶部镜面微高光的 0.5pt 描边渐变。
    private var borderGradient: LinearGradient {
        if reducedTransparency {
            let color = colorScheme == .dark
                ? Color.white.opacity(0.16)
                : Color(rgbHex: SettingsColors.slateInk, opacity: 0.16)
            return LinearGradient(colors: [color, color], startPoint: .top, endPoint: .bottom)
        }
        let top = colorScheme == .dark ? Color.white.opacity(0.12) : Color.white.opacity(0.92)
        let edge = colorScheme == .dark
            ? Color.white.opacity(0.10)
            : Color(rgbHex: SettingsColors.slateInk, opacity: 0.08)
        return LinearGradient(colors: [top, edge, edge], startPoint: .top, endPoint: .bottom)
    }

    /// 计算非降透模式下的极克制卡片微投影色。
    private var shadowColor: Color {
        guard !reducedTransparency else {
            return .clear
        }
        return colorScheme == .dark
            ? Color.black.opacity(0.22)
            : Color(rgbHex: SettingsColors.slateInk, opacity: 0.04)
    }
}
