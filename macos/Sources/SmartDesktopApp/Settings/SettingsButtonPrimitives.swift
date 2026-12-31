// 定义对齐 OhMyMac MacButtonStyle 的原生胶囊按钮变体与交互外观样式。
import SwiftUI

/// 标识对齐 OhMyMac MacButtonStyle 的胶囊按钮视觉层级与高度规格。
enum SettingsPillButtonVariant {
    case prominent
    case destructive
    case secondary
    case link
    case quiet
    case compactProminent
    case compactSecondary
    case compactAccentOutline
    case compactDestructive
}

/// 提供对齐 OhMyMac MacButtonStyle 的蓝宝石渐变主胶囊、磨砂次级胶囊与紧凑变体按钮样式。
struct SettingsGlassPillButtonStyle: ButtonStyle {
    let variant: SettingsPillButtonVariant

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.controlActiveState) private var activeState
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.sdReducedTransparency) private var reducedTransparency

    /// 根据按钮变体与按压态构建高对比胶囊按钮外观。
    func makeBody(configuration: Configuration) -> some View {
        let base = configuration.label
            .font(.system(size: fontSize, weight: fontWeight))
            .foregroundStyle(foregroundColor)
            .lineLimit(1)
            .padding(.horizontal, horizontalPadding)
            .frame(height: buttonHeight)
            .contentShape(Capsule())
        return applySurface(to: base, isPressed: configuration.isPressed)
            .opacity(resolvedOpacity)
    }

    /// 按变体返回按钮文字字号。
    private var fontSize: CGFloat {
        switch variant {
        case .prominent, .destructive: 13
        case .secondary, .link, .quiet: 12.5
        case .compactProminent, .compactSecondary, .compactAccentOutline, .compactDestructive: 11.5
        }
    }

    /// 按变体返回按钮文字字重。
    private var fontWeight: Font.Weight {
        switch variant {
        case .prominent, .destructive, .compactProminent: .semibold
        default: .medium
        }
    }

    /// 按变体返回按钮高度点数。
    private var buttonHeight: CGFloat {
        switch variant {
        case .prominent, .destructive: SettingsMetrics.btn.stdH
        case .secondary: SettingsMetrics.secondaryBtnHeight
        case .link, .quiet: SettingsMetrics.linkBtnHeight
        case .compactProminent, .compactSecondary, .compactAccentOutline, .compactDestructive:
            SettingsMetrics.btn.compactH
        }
    }

    /// 按变体返回按钮水平内边距点数。
    private var horizontalPadding: CGFloat {
        switch variant {
        case .prominent, .destructive: SettingsMetrics.btn.hPad
        case .secondary: SettingsMetrics.secondaryBtnHPad
        case .link, .quiet: 8
        case .compactProminent, .compactSecondary, .compactAccentOutline, .compactDestructive: 11
        }
    }

    /// 计算启用与失活态下的整体不透明度。
    private var resolvedOpacity: Double {
        guard isEnabled else {
            return 0.45
        }
        let isProminent = variant == .prominent || variant == .destructive || variant == .compactProminent
        return isProminent && activeState == .inactive ? 0.88 : 1.0
    }

    /// 为按钮应用对应语义胶囊材质与光学描边。
    @ViewBuilder
    private func applySurface(to view: some View, isPressed: Bool) -> some View {
        switch variant {
        case .prominent:
            prominentPillSurface(for: view, accent: primaryAccentColor, isCompact: false, isPressed: isPressed)
        case .destructive:
            prominentPillSurface(
                for: view,
                accent: SettingsTheme.destructiveButton,
                isCompact: false,
                isPressed: isPressed
            )
        case .compactProminent:
            prominentPillSurface(for: view, accent: primaryAccentColor, isCompact: true, isPressed: isPressed)
        case .secondary:
            secondaryPillSurface(for: view, isPressed: isPressed)
        case .compactSecondary:
            compactSecondarySurface(for: view, isPressed: isPressed)
        case .compactAccentOutline:
            accentOutlineSurface(for: view, isPressed: isPressed)
        case .compactDestructive:
            destructiveSurface(for: view, isPressed: isPressed)
        case .link, .quiet:
            view.opacity(isPressed ? 0.65 : 1.0)
        }
    }

    /// 渲染蓝宝石或危险红渐变主操作胶囊与 0.75pt 白色内描边及柔和彩色辉光。
    @ViewBuilder
    private func prominentPillSurface(for view: some View, accent: Color, isCompact: Bool, isPressed: Bool) -> some View {
        if reducedTransparency {
            view.background(accent.opacity(isPressed ? 0.86 : 1.0), in: Capsule())
        } else {
            let glowOpacity = activeState == .inactive ? 0.14 : (isCompact ? 0.22 : 0.30)
            let radius: CGFloat = isCompact ? 4 : 7
            let yOffset: CGFloat = isCompact ? 1.5 : 3
            view.background {
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [accent.opacity(isPressed ? 0.84 : 0.92), accent],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay {
                        Capsule().strokeBorder(Color.white.opacity(0.28), lineWidth: SettingsMetrics.groupRimWidth)
                    }
                    .shadow(color: accent.opacity(glowOpacity), radius: radius, y: yOffset)
            }
        }
    }

    /// 渲染高度 32pt 的次级磨砂胶囊按钮表面。
    private func secondaryPillSurface(for view: some View, isPressed: Bool) -> some View {
        view
            .background {
                if reducedTransparency {
                    Capsule().fill(SettingsTheme.paper)
                } else {
                    ZStack {
                        Capsule().fill(.ultraThinMaterial)
                        Capsule().fill(SettingsTheme.paper.opacity(isPressed ? 0.58 : 0.72))
                    }
                }
            }
            .overlay {
                Capsule().strokeBorder(SettingsTheme.edge, lineWidth: SettingsMetrics.secondaryBtnStrokeWidth)
            }
            .shadow(
                color: reducedTransparency ? .clear : Color.black.opacity(0.05),
                radius: reducedTransparency ? 0 : 4,
                y: reducedTransparency ? 0 : 1.5
            )
    }

    /// 渲染分组卡片内部零模糊行内次级胶囊按钮表面。
    private func compactSecondarySurface(for view: some View, isPressed: Bool) -> some View {
        let fill: Color = if reducedTransparency {
            SettingsTheme.paper
        } else if colorScheme == .dark {
            Color.white.opacity(isPressed ? 0.15 : 0.09)
        } else {
            SettingsTheme.paper.opacity(isPressed ? 0.55 : 0.78)
        }
        return view
            .background(fill, in: Capsule())
            .overlay(Capsule().strokeBorder(SettingsTheme.edge, lineWidth: SettingsMetrics.groupReducedStrokeWidth))
    }

    /// 渲染行内柔和强调蓝描边胶囊表面。
    private func accentOutlineSurface(for view: some View, isPressed: Bool) -> some View {
        let darkOpacity = isPressed ? 0.26 : 0.18
        let lightOpacity = isPressed ? 0.18 : 0.11
        let fill = reducedTransparency
            ? SettingsTheme.selection
            : SettingsTheme.accentBlue.opacity(colorScheme == .dark ? darkOpacity : lightOpacity)
        return view
            .background(fill, in: Capsule())
            .overlay(Capsule().strokeBorder(SettingsTheme.accentBlue.opacity(0.55), lineWidth: 0.75))
    }

    /// 渲染破坏性操作的柔和珊瑚红高对比胶囊表面。
    private func destructiveSurface(for view: some View, isPressed: Bool) -> some View {
        let isDark = colorScheme == .dark
        let pal = SettingsColors.pillDanger
        let fill: Color = reducedTransparency
            ? Color(rgbHex: isDark ? pal.rtDBg : pal.rtLBg)
            : SettingsTheme.dangerCoral.opacity(isDark ? (isPressed ? 0.24 : 0.16) : (isPressed ? 0.16 : 0.10))
        let stroke: Color = reducedTransparency
            ? Color(rgbHex: isDark ? pal.rtDTxt : pal.rtLTxt, opacity: 0.36)
            : SettingsTheme.dangerCoral.opacity(isDark ? 0.38 : 0.30)
        return view
            .background(fill, in: Capsule())
            .overlay(Capsule().strokeBorder(stroke, lineWidth: SettingsMetrics.groupRimWidth))
    }

    /// 返回常规或降透明高对比蓝宝石主按钮强调色。
    private var primaryAccentColor: Color {
        reducedTransparency ? SettingsTheme.primaryButtonReduced : SettingsTheme.primaryButton
    }

    /// 计算各按钮变体满足 WCAG AA 的文字及图标前景色。
    private var foregroundColor: Color {
        switch variant {
        case .prominent, .destructive, .compactProminent:
            return Color.white
        case .link, .compactAccentOutline:
            return SettingsTheme.accentBlue
        case .quiet:
            return SettingsTheme.detail
        case .secondary, .compactSecondary:
            return SettingsTheme.ink
        case .compactDestructive:
            return SettingsTheme.dangerCoral
        }
    }
}
