// 定义对齐 OhMyMacTheme 的全仓自适应语义色板、玻璃协调容器与液态玻璃气泡表面修饰器。
import AppKit
import SmartDesktopCore
import SwiftUI

/// 定义与 OhMyMacTheme 1:1 对齐的全仓浅深色自适应语义色板。
public enum SettingsTheme {
    /// 构造随系统浅深色外观实时响应的自适应语义颜色。
    private static func adaptive(_ pair: (light: UInt32, dark: UInt32)) -> Color {
        Color(
            nsColor: NSColor(name: nil) { appearance in
                let rgb = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? pair.dark : pair.light
                let red = CGFloat((rgb >> AppConstants.hexRedShift) & AppConstants.hexChannelMask)
                    / AppConstants.rgbChannelMax
                let green = CGFloat((rgb >> AppConstants.hexGreenShift) & AppConstants.hexChannelMask)
                    / AppConstants.rgbChannelMax
                let blue = CGFloat(rgb & AppConstants.hexChannelMask) / AppConstants.rgbChannelMax
                return NSColor(srgbRed: red, green: green, blue: blue, alpha: 1.0)
            }
        )
    }

    public static let ink = adaptive(SettingsColors.ohMyMacInk) // 主正文前景色
    public static let detail = adaptive(SettingsColors.ohMyMacDetail) // 次要说明文字色
    public static let panel = adaptive(SettingsColors.ohMyMacPanel) // 主窗口底层面板背景色
    public static let paper = adaptive(SettingsColors.ohMyMacPaper) // 卡片与表层实心纸底色
    public static let soft = adaptive(SettingsColors.ohMyMacSoft) // 柔和次级区域底面色
    public static let field = adaptive(SettingsColors.ohMyMacField) // 输入框与分段轨道底色
    public static let selection = adaptive(SettingsColors.ohMyMacSelection) // 内容选中柔蓝高亮底色
    public static let sidebar = adaptive(SettingsColors.ohMyMacSidebar) // 浮空天冰侧边栏基底色
    public static let sidebarSelection = adaptive(SettingsColors.ohMyMacSidebarSelection) // 侧边栏选中回退胶囊底色
    public static let sidebarLabel = adaptive(SettingsColors.ohMyMacSidebarLabel) // 侧边栏激活项文字色
    public static let accentBlue = adaptive(SettingsColors.ohMyMacAccentBlue) // 品牌强调蓝色
    public static let primaryButton = adaptive(SettingsColors.ohMyMacPrimaryButton) // 蓝宝石主操作按钮填充色
    public static let primaryButtonReduced = adaptive(SettingsColors.ohMyMacPrimaryButtonRT) // 降透明蓝宝石高对比按钮色
    public static let destructiveButton = adaptive(SettingsColors.ohMyMacDestructiveButton) // 危险操作按钮填充色
    public static let safeEmerald = adaptive(SettingsColors.ohMyMacSafeEmerald) // 安全与在线翡翠绿色
    public static let brewAmber = adaptive(SettingsColors.ohMyMacBrewAmber) // 警示与待授权琥珀金色
    public static let dangerCoral = adaptive(SettingsColors.ohMyMacDangerCoral) // 异常与拒绝珊瑚红色
    public static let storeIndigo = adaptive(SettingsColors.ohMyMacStoreIndigo) // 工程与外观靛蓝色
    public static let caskViolet = adaptive(SettingsColors.ohMyMacCaskViolet) // AI 与扩展紫罗兰色
    public static let line = adaptive(SettingsColors.ohMyMacLine).opacity(SettingsColors.ohMyMacLineOpacity) // 细分割线颜色
    public static let edge = adaptive(SettingsColors.ohMyMacEdge).opacity(SettingsColors.ohMyMacEdgeOpacity) // 外框描边颜色
    public static let veil = adaptive(SettingsColors.ohMyMacVeil) // 模态暗幕基色

    /// 根据实时壁纸色调构造外观设置页与方案预览共用的暗、亮或鲜艳背景渐变。
    static func wallpaperGradient(for tone: WallpaperTone) -> LinearGradient {
        let bg = SettingsColors.wallpaperBg
        let colors: [Color] = switch tone {
        case .vibrant:
            [Color(rgbHex: bg.vibA), Color(rgbHex: bg.vibB), Color(rgbHex: bg.vibC)]
        case .light:
            [Color(rgbHex: bg.lightA), Color(rgbHex: bg.lightB)]
        case .dark:
            [Color(rgbHex: bg.darkA), Color(rgbHex: bg.darkB)]
        }
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// 将相邻玻璃控件纳入 macOS 26 以上统一光学反射协调容器。
struct SettingsControlGroup<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: () -> Content

    /// 初始化控件分组容器的间距与子视图内容。
    init(spacing: CGFloat = 6, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    /// 在支持平台使用 GlassEffectContainer 并在旧版系统透传内容。
    var body: some View {
        #if compiler(>=6.2)
            if #available(macOS 26.0, *) {
                GlassEffectContainer(spacing: spacing) {
                    content()
                }
            } else {
                content()
            }
        #else
            content()
        #endif
    }
}

/// 为视图附加 OhMyMac 风格浅深色自适应液态玻璃气泡表面与降透明实面回退。
struct SettingsGlassBubbleModifier<S: InsettableShape>: ViewModifier {
    let tint: Color?
    let isSelected: Bool
    let isInteractive: Bool
    let reducedFill: Color
    let shape: S

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var systemReducedTransparency
    @Environment(\.sdReducedTransparency) private var themeReducedTransparency
    @Environment(\.sdReducedMotion) private var reducedMotion

    /// 根据降透明开关与系统版本绘制玻璃气泡填充、原生折射与高光边框。
    func body(content: Content) -> some View {
        let isReduced = systemReducedTransparency || themeReducedTransparency
        let activeTint = tint ?? SettingsTheme.accentBlue
        if isReduced {
            content
                .background(reducedFill, in: shape)
                .overlay(shape.strokeBorder(SettingsTheme.edge, lineWidth: SettingsMetrics.groupReducedStrokeWidth))
        } else {
            content
                .background { bubbleBackdrop(activeTint: activeTint) }
                .overlay { bubbleBorder(activeTint: activeTint) }
                .shadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.20 : 0.06),
                    radius: isSelected ? 8 : 4,
                    y: 2
                )
        }
    }

    /// 绘制半透明白纱、可选语义微染及 macOS 26 以上交互式原生液态玻璃底衬。
    private func bubbleBackdrop(activeTint: Color) -> some View {
        ZStack {
            shape.fill(
                colorScheme == .dark
                    ? Color.white.opacity(isSelected ? 0.13 : 0.075)
                    : Color.white.opacity(isSelected ? 0.86 : 0.66)
            )
            if isSelected || tint != nil {
                shape.fill(
                    activeTint.opacity(
                        isSelected
                            ? (colorScheme == .dark ? 0.24 : 0.16)
                            : (colorScheme == .dark ? 0.10 : 0.07)
                    )
                )
            }
            nativeGlassOverlay(activeTint: activeTint)
        }
    }

    /// 在 macOS 26 以上附加原生液态玻璃效果层。
    @ViewBuilder
    private func nativeGlassOverlay(activeTint: Color) -> some View {
        #if compiler(>=6.2)
            if #available(macOS 26.0, *) {
                let glass = buildNativeGlass(activeTint: activeTint)
                Color.clear
                    .glassEffect(glass, in: shape)
                    .allowsHitTesting(false)
            }
        #else
            EmptyView()
        #endif
    }

    #if compiler(>=6.2)
        /// 构造带可选微染与无障碍交互标记的 macOS 26 原生 Glass 样式值。
        @available(macOS 26.0, *)
        private func buildNativeGlass(activeTint: Color) -> Glass {
            var glass = Glass.regular
            if isSelected || tint != nil {
                glass = glass.tint(activeTint.opacity(isSelected ? 0.20 : 0.10))
            }
            return glass.interactive(isInteractive && !reducedMotion)
        }
    #endif

    /// 绘制气泡顶亮底柔的方向性镜面边框。
    private func bubbleBorder(activeTint: Color) -> some View {
        let colors: [Color] = isSelected
            ? [
                activeTint.opacity(colorScheme == .dark ? 0.58 : 0.45),
                activeTint.opacity(colorScheme == .dark ? 0.24 : 0.20),
            ]
            : [
                Color.white.opacity(colorScheme == .dark ? 0.20 : 0.82),
                Color.white.opacity(colorScheme == .dark ? 0.05 : 0.24),
            ]
        return shape.strokeBorder(
            LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom),
            lineWidth: isSelected ? 0.9 : 0.7
        )
        .allowsHitTesting(false)
    }
}

/// 扩展 View 提供统一的液态玻璃气泡修饰器与柔和滚边能力。
extension View {
    /// 为目标视图附加 OhMyMac 风格液态玻璃气泡表面。
    func settingsGlassBubble(
        tint: Color? = nil,
        isSelected: Bool = false,
        isInteractive: Bool = true,
        reducedFill: Color = SettingsTheme.paper,
        in shape: some InsettableShape = Capsule()
    ) -> some View {
        modifier(
            SettingsGlassBubbleModifier(
                tint: tint,
                isSelected: isSelected,
                isInteractive: isInteractive,
                reducedFill: reducedFill,
                shape: shape
            )
        )
    }

    /// 在 macOS 26 以上为滚动区域启用全边缘柔和过渡效果。
    @ViewBuilder
    func settingsSoftScrollEdge() -> some View {
        #if compiler(>=6.2)
            if #available(macOS 26.0, *) {
                scrollEdgeEffectStyle(.soft, for: .all)
            } else {
                self
            }
        #else
            self
        #endif
    }
}
