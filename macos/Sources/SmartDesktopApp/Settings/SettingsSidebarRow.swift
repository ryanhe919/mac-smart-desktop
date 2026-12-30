// 渲染原生设置窗口左侧边栏单条带悬停、几何匹配滑移选中态与数字微徽章的导航行。
import SwiftUI

/// 渲染侧边栏单条支持悬停、窗口焦点切换与红琥珀数字微徽章的导航行。
struct SettingsSidebarRow: View {
    let tab: SettingsTab
    let isSelected: Bool
    let badgeCount: Int
    let badgeIsCritical: Bool
    let selectionNamespace: Namespace.ID
    let action: () -> Void

    @State private var isHovered: Bool = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.controlActiveState) private var controlActiveState
    @Environment(\.sdReducedMotion) private var reducedMotion

    /// 排布 22pt 彩色方标、分页标题及右侧可选未授权数字微徽章。
    var body: some View {
        let isActiveSelected = isSelected && controlActiveState == .key
        Button(action: action) {
            HStack(spacing: SettingsMetrics.sidebarRowIconSpacing) {
                SettingsIconBadge(
                    symbol: tab.sfSymbol,
                    gradient: tab.badgeGradient,
                    size: .sidebar,
                    isSelectedOnAccent: isActiveSelected
                )
                Text(tab.displayName)
                    .font(.system(size: SettingsMetrics.font.body, weight: .medium))
                    .foregroundStyle(isActiveSelected ? Color.white : Color.primary)
                    .lineLimit(1)
                Spacer(minLength: SettingsMetrics.sidebarRowTrailingMinGap)
                if badgeCount > 0 {
                    numericBadge(isOnAccent: isActiveSelected)
                }
            }
            .padding(.horizontal, SettingsMetrics.sidebarRow.hPad)
            .frame(height: SettingsMetrics.sidebarRow.height)
            .background(rowBackgroundLayer(isActiveSelected: isActiveSelected))
            .contentShape(RoundedRectangle(cornerRadius: SettingsMetrics.sidebarRow.radius, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
        }
        .accessibilityLabel(accessibilityTitle)
    }

    /// 构造导航行无障碍朗读标题，存在待授权项时附带精确计数提示。
    private var accessibilityTitle: String {
        badgeCount > 0
            ? String(format: SettingsMetrics.sidebarBadgeAccessibilityFormat, tab.displayName, badgeCount)
            : tab.displayName
    }

    /// 分离悬停背景与带几何匹配滑移的选中圆角背景层，避免减弱动效下产生位移。
    @ViewBuilder
    private func rowBackgroundLayer(isActiveSelected: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: SettingsMetrics.sidebarRow.radius, style: .continuous)
        ZStack {
            if isHovered, !isSelected {
                shape.fill(hoverBackgroundColor)
            }
            if isSelected {
                selectedBackgroundLayer(shape: shape, isActiveSelected: isActiveSelected)
            }
        }
    }

    /// 渲染常规态几何滑移或减弱动效态纯透明度淡入淡出的选中圆角背景层。
    @ViewBuilder
    private func selectedBackgroundLayer(shape: RoundedRectangle, isActiveSelected: Bool) -> some View {
        let fillColor = selectedBackgroundColor(isActiveSelected: isActiveSelected)
        if reducedMotion {
            shape.fill(fillColor).transition(.opacity)
        } else {
            shape.fill(fillColor)
                .matchedGeometryEffect(id: SettingsMetrics.sidebarSelectionMatchId, in: selectionNamespace)
        }
    }

    /// 计算选中行在窗口激活与失焦两种焦点态下的背景填充色。
    private func selectedBackgroundColor(isActiveSelected: Bool) -> Color {
        if isActiveSelected {
            return .accentColor
        }
        return colorScheme == .dark
            ? Color.white.opacity(SettingsMetrics.sidebarInactiveSelectedDarkOpacity)
            : Color(rgbHex: SettingsColors.slateInk, opacity: SettingsMetrics.sidebarInactiveSelectedLightOpacity)
    }

    /// 计算非选中行在指针悬停时的轻量背板填充色。
    private var hoverBackgroundColor: Color {
        colorScheme == .dark
            ? Color.white.opacity(SettingsMetrics.sidebarHoverDarkOpacity)
            : Color(rgbHex: SettingsColors.slateInk, opacity: SettingsMetrics.sidebarHoverLightOpacity)
    }

    /// 渲染系统权限导航行右侧的红/琥珀或选中反白等宽数字微徽章。
    private func numericBadge(isOnAccent: Bool) -> some View {
        let bg = badgeBackground(isOnAccent: isOnAccent)
        let fg = badgeForeground(isOnAccent: isOnAccent)
        return Text("\(badgeCount)")
            .font(.system(size: SettingsMetrics.font.micro, weight: .semibold, design: .monospaced))
            .monospacedDigit()
            .foregroundStyle(fg)
            .padding(.horizontal, SettingsMetrics.sidebarBadge.hPad)
            .frame(minWidth: SettingsMetrics.sidebarBadge.minW, minHeight: SettingsMetrics.sidebarBadge.height)
            .background(bg, in: Capsule())
    }

    /// 计算未授权数字徽章在激活强调底、缺失必需项与仅可选待授权时的背景色。
    private func badgeBackground(isOnAccent: Bool) -> Color {
        if isOnAccent {
            return Color.white.opacity(SettingsMetrics.sidebarBadgeOnAccentOpacity)
        }
        let alert = SettingsColors.badgeAlert
        if badgeIsCritical {
            return Color(rgbHex: colorScheme == .dark ? alert.redD : alert.redL)
        }
        return Color(rgbHex: colorScheme == .dark ? alert.ambD : alert.ambL)
    }

    /// 计算未授权数字徽章在暗亮色下满足 WCAG 4.5:1 的高对比前景色。
    private func badgeForeground(isOnAccent: Bool) -> Color {
        if isOnAccent || badgeIsCritical {
            return .white
        }
        return colorScheme == .dark ? Color(rgbHex: SettingsColors.badgeAlert.ambTxt) : .white
    }
}
