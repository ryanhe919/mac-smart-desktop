// 定义原生设置窗口的 MacSectionTitle 区块头、标准设置行、MacRule 分割线与浮空天冰折射侧边栏背板。
import SwiftUI

/// 渲染位于分组卡片上方的 14pt 半粗体区块标题及可选右侧快捷动作。
struct SettingsSectionHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder let trailing: () -> Trailing

    /// 使用标题文本与空白右侧槽位初始化区块头。
    init(_ title: String) where Trailing == EmptyView {
        self.title = title
        trailing = { EmptyView() }
    }

    /// 使用标题文本与自定义右侧辅助视图初始化区块头。
    init(_ title: String, @ViewBuilder trailing: @escaping () -> Trailing) {
        self.title = title
        self.trailing = trailing
    }

    /// 横向排布带无障碍标题语义的小节标题与可选右侧计数或快捷按钮。
    var body: some View {
        HStack(alignment: .center) {
            Text(title)
                .font(.system(size: SettingsMetrics.sectionTitleSize, weight: .semibold))
                .foregroundStyle(SettingsTheme.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            trailing()
        }
        .padding(.leading, SettingsMetrics.section.headerLead)
        .padding(.bottom, SettingsMetrics.section.headerGap)
    }
}

/// 渲染具备可选 26pt 方标、主副标题、微标签与右对齐控件的标准设置行。
struct SettingsRow<Accessory: View>: View {
    let iconSymbol: String?
    let iconGradient: SettingsBadgeGradient?
    let title: String
    var microTag: String?
    var microTagTone: StatusPillTone = .neutral
    var subtitle: String?
    var subtitleMonospaced: Bool = false
    @ViewBuilder let accessory: () -> Accessory

    /// 按三段式结构排布方标、主副标题区与垂直居中右对齐控件。
    var body: some View {
        HStack(alignment: .center, spacing: SettingsMetrics.row.iconGap) {
            if let iconSymbol, let iconGradient {
                SettingsIconBadge(symbol: iconSymbol, gradient: iconGradient, size: .row)
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.system(size: SettingsMetrics.font.body, weight: .medium))
                        .foregroundStyle(SettingsTheme.ink)
                        .lineLimit(1)
                    if let microTag {
                        SettingsMicroTag(text: microTag, tone: microTagTone)
                    }
                }
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(subtitleFont)
                        .foregroundStyle(SettingsTheme.detail)
                        .lineLimit(2)
                        .truncationMode(subtitleMonospaced ? .middle : .tail)
                }
            }
            Spacer(minLength: SettingsMetrics.row.iconGap)
            accessory()
        }
        .padding(.horizontal, SettingsMetrics.row.hPad)
        .padding(.vertical, SettingsMetrics.row.vPad)
        .frame(
            minHeight: subtitle == nil ? SettingsMetrics.row.singleH : SettingsMetrics.row.minH,
            alignment: .center
        )
    }

    /// 按是否等宽返回标准 11.5pt 副标题字体。
    private var subtitleFont: Font {
        subtitleMonospaced
            ? .system(size: SettingsMetrics.font.mono, weight: .regular, design: .monospaced)
            : .system(size: SettingsMetrics.font.mono, weight: .regular)
    }
}

/// 渲染带翡翠绿成功或珊瑚红错误语义图标的统一内联操作反馈提示行。
struct SettingsNoticeRow: View {
    let text: String
    let isError: Bool
    var fontSize: CGFloat = SettingsMetrics.font.mono
    var normalTextColor: Color = SettingsTheme.detail
    var fillsWidth: Bool = false

    /// 排布顶部对齐的语义图标与可自动折行的反馈说明文本。
    var body: some View {
        HStack(alignment: .top, spacing: AppConstants.settingsAISmallSpacing) {
            Image(systemName: isError ? PresetSettingsText.symbolWarningTriangle : PresetSettingsText.symbolCheckCircle)
                .font(.system(size: SettingsMetrics.font.mono, weight: .semibold))
                .foregroundStyle(isError ? SettingsTheme.dangerCoral : SettingsTheme.safeEmerald)
                .padding(.top, 1)
            Text(text)
                .font(.system(size: fontSize))
                .foregroundStyle(isError ? SettingsTheme.dangerCoral : normalTextColor)
                .fixedSize(horizontal: false, vertical: true)
            if fillsWidth {
                Spacer(minLength: 0)
            }
        }
    }
}

/// 渲染精确对齐行内文字起点的 0.75pt MacRule 分组卡片细分割线。
struct SettingsInsetDivider: View {
    var hasIcon: Bool = true

    @Environment(\.sdReducedTransparency) private var reducedTransparency

    /// 绘制 0.75pt 高度并随降透状态切换冷调细线或增强对比度描边的水平分割线。
    var body: some View {
        Rectangle()
            .fill(reducedTransparency ? SettingsTheme.edge : SettingsTheme.line)
            .frame(height: SettingsMetrics.divider.thickness)
            .padding(.leading, hasIcon ? SettingsMetrics.divider.iconLead : SettingsMetrics.divider.plainLead)
            .padding(.trailing, SettingsMetrics.divider.trail)
            .accessibilityHidden(true)
    }
}

/// 渲染对齐 OhMyMac 浮空天冰折射同心圆角风格的原生设置侧边栏背板。
struct SettingsSidebarBackdrop: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.sdReducedTransparency) private var reducedTransparency

    /// 在 macOS 26 以上使用同心圆角矩形并叠加天冰环境折射光晕，旧版系统平滑回退连续圆角。
    var body: some View {
        let shadowColor = Color.black.opacity(colorScheme == .dark ? 0.15 : 0.045)
        #if compiler(>=6.2)
            if #available(macOS 26.0, *) {
                let shape = ConcentricRectangle(
                    corners: .concentric(minimum: .fixed(SettingsMetrics.sidebarCornerRadius)),
                    isUniform: true
                )
                shape.fill(SettingsTheme.sidebar)
                    .overlay {
                        if !reducedTransparency {
                            refractionOverlay.clipShape(shape)
                        }
                    }
                    .overlay(shape.stroke(SettingsTheme.edge, lineWidth: 1).clipShape(shape))
                    .shadow(color: shadowColor, radius: 9, y: 4)
            } else {
                fallbackBackdrop(shadowColor: shadowColor)
            }
        #else
            fallbackBackdrop(shadowColor: shadowColor)
        #endif
    }

    /// 在 macOS 26 以下版本渲染 12pt 连续圆角天冰侧边栏底板。
    private func fallbackBackdrop(shadowColor: Color) -> some View {
        let shape = RoundedRectangle(cornerRadius: SettingsMetrics.sidebarCornerRadius, style: .continuous)
        return shape.fill(SettingsTheme.sidebar)
            .overlay {
                if !reducedTransparency {
                    refractionOverlay.clipShape(shape)
                }
            }
            .overlay(shape.strokeBorder(SettingsTheme.edge, lineWidth: 0.75))
            .shadow(color: shadowColor, radius: 9, y: 4)
    }

    /// 绘制非降透态下的天冰径向靛蓝、天蓝与青色柔和镜面环境折射层。
    private var refractionOverlay: some View {
        GeometryReader { proxy in
            let isDark = colorScheme == .dark
            let size = proxy.size
            ZStack {
                RadialGradient(
                    colors: [Color.indigo.opacity(isDark ? 0.20 : 0.12), .clear],
                    center: UnitPoint(x: 1, y: 0.69),
                    startRadius: 0,
                    endRadius: 250
                )
                RadialGradient(
                    colors: [Color.blue.opacity(isDark ? 0.33 : 0.24), .clear],
                    center: .bottomLeading,
                    startRadius: 0,
                    endRadius: 310
                )
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color.white.opacity(isDark ? 0.04 : 0.36), .clear],
                            startPoint: .top,
                            endPoint: .center
                        )
                    )
                    .frame(width: 460, height: 460)
                    .position(x: size.width + 18, y: size.height * 0.67 + 230)
                Circle()
                    .stroke(Color.white.opacity(isDark ? 0.035 : 0.20), lineWidth: 1)
                    .background(Circle().fill(Color.cyan.opacity(0.035)))
                    .frame(width: 456, height: 456)
                    .position(x: size.width - 230, y: size.height * 0.57 + 228)
            }
            .frame(width: size.width, height: size.height)
        }
        .allowsHitTesting(false)
    }
}
