// 渲染对齐 OhMyMac 风格的胶囊液态玻璃侧边栏导航行、状态圆点与等宽数字微徽章。
import SwiftUI

/// 描述侧边栏导航行右侧展示的语义数字徽章或状态圆点样式。
enum SettingsSidebarRowIndicator {
    case none
    case badge(count: Int, isCritical: Bool)
    case statusDot(Color)
}

/// 渲染支持 Capsule 液态玻璃选中变形、悬停柔光与语义徽章的侧边栏单行导航项。
struct SettingsSidebarRow: View {
    let tab: SettingsTab
    let isSelected: Bool
    let indicator: SettingsSidebarRowIndicator
    let selectionNamespace: Namespace.ID
    let action: () -> Void

    @State private var isHovered: Bool = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.sdReducedTransparency) private var reducedTransparency
    @Environment(\.sdReducedMotion) private var reducedMotion

    /// 排布 15pt 系统图标、13pt 标题、可选右侧语义指示器与 Capsule 液态玻璃选中背板。
    var body: some View {
        Button(action: action) {
            rowSurface
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
        }
        .accessibilityLabel(accessibilityTitle)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// 根据选中与降透明状态组合原生玻璃胶囊、回退胶囊或悬停胶囊表面。
    @ViewBuilder
    private var rowSurface: some View {
        if isSelected {
            selectedRowSurface
        } else {
            rowContent
                .background(isHovered ? SettingsTheme.line : Color.clear, in: Capsule())
        }
    }

    /// 渲染激活项在 macOS 26 下的交互式玻璃胶囊或在旧版/降透态下的天冰选中胶囊。
    @ViewBuilder
    private var selectedRowSurface: some View {
        #if compiler(>=6.2)
            if #available(macOS 26.0, *), !reducedTransparency {
                if reducedMotion {
                    rowContent
                        .glassEffect(.regular.interactive(false), in: Capsule())
                } else {
                    rowContent
                        .glassEffect(.regular.interactive(true), in: Capsule())
                        .glassEffectID(SettingsMetrics.sidebarSelectionMatchId, in: selectionNamespace)
                }
            } else {
                fallbackSelectedRowSurface
            }
        #else
            fallbackSelectedRowSurface
        #endif
    }

    /// 渲染 macOS 26 以下或降低透明度模式下的高对比天冰选中胶囊背板。
    @ViewBuilder
    private var fallbackSelectedRowSurface: some View {
        let fill = SettingsTheme.sidebarSelection.opacity(
            colorScheme == .dark
                ? SettingsMetrics.sidebarSelectionDarkOpacity
                : SettingsMetrics.sidebarSelectionLightOpacity
        )
        if reducedMotion {
            rowContent
                .background(fill, in: Capsule())
                .transition(.opacity)
        } else {
            rowContent
                .background(
                    Capsule()
                        .fill(fill)
                        .matchedGeometryEffect(id: SettingsMetrics.sidebarSelectionMatchId, in: selectionNamespace)
                )
        }
    }

    /// 排布导航行内部图标、标题及可选右侧微徽章或状态圆点。
    private var rowContent: some View {
        HStack(spacing: SettingsMetrics.sidebarRowIconSpacing) {
            Image(systemName: tab.sfSymbol)
                .font(.system(size: SettingsMetrics.sidebarRowIconSize, weight: .medium))
                .foregroundStyle(isSelected ? SettingsTheme.accentBlue : SettingsTheme.detail)
                .frame(width: SettingsMetrics.sidebarRowIconWidth)
                .accessibilityHidden(true)
            Text(tab.displayName)
                .font(.system(size: SettingsMetrics.font.body, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? SettingsTheme.sidebarLabel : SettingsTheme.ink)
                .lineLimit(1)
                .allowsTightening(true)
                .minimumScaleFactor(0.85)
                .truncationMode(.tail)
                .layoutPriority(1)
            indicatorView
        }
        .padding(.horizontal, SettingsMetrics.sidebarRow.hPad)
        .frame(maxWidth: .infinity, minHeight: SettingsMetrics.sidebarRow.height, alignment: .leading)
        .contentShape(Capsule())
    }

    /// 渲染行尾可选等宽数字微徽章或 6pt 语义状态圆点。
    @ViewBuilder
    private var indicatorView: some View {
        switch indicator {
        case .none:
            EmptyView()
        case let .badge(count, isCritical) where count > 0:
            Spacer(minLength: SettingsMetrics.sidebarRowTrailingMinGap)
            numericBadge(count: count, isCritical: isCritical)
        case .badge:
            EmptyView()
        case let .statusDot(color):
            Spacer(minLength: SettingsMetrics.sidebarRowTrailingMinGap)
            Circle()
                .fill(color)
                .frame(width: SettingsMetrics.sidebarStatusDotSize, height: SettingsMetrics.sidebarStatusDotSize)
                .padding(.trailing, 3)
                .accessibilityHidden(true)
        }
    }

    /// 渲染系统权限导航行右侧的红/琥珀高对比等宽数字微徽章。
    private func numericBadge(count: Int, isCritical: Bool) -> some View {
        let bg = badgeBackground(isCritical: isCritical)
        let fg = badgeForeground(isCritical: isCritical)
        return Text("\(count)")
            .font(.system(size: SettingsMetrics.font.micro, weight: .semibold, design: .monospaced))
            .monospacedDigit()
            .foregroundStyle(fg)
            .padding(.horizontal, SettingsMetrics.sidebarBadge.hPad)
            .frame(minWidth: SettingsMetrics.sidebarBadge.minW, minHeight: SettingsMetrics.sidebarBadge.height)
            .background(bg, in: Capsule())
    }

    /// 计算未授权数字徽章在缺失必需项与仅可选待授权时的背景色。
    private func badgeBackground(isCritical: Bool) -> Color {
        if isCritical {
            return SettingsTheme.destructiveButton
        }
        return SettingsTheme.brewAmber
    }

    /// 计算未授权数字徽章满足 WCAG AA 的高对比前景色。
    private func badgeForeground(isCritical: Bool) -> Color {
        if isCritical {
            return Color.white
        }
        return colorScheme == .dark ? Color(rgbHex: SettingsColors.badgeAlertAmberText) : Color.white
    }

    /// 构造导航行无障碍朗读标题，存在待授权项时附带精确计数提示。
    private var accessibilityTitle: String {
        if case let .badge(count, _) = indicator, count > 0 {
            return String(format: SettingsMetrics.sidebarBadgeAccessibilityFormat, tab.displayName, count)
        }
        return tab.displayName
    }
}
