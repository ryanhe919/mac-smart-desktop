// 定义原生设置窗口的区块头、三段式标准设置行、内缩分割线与侧边栏玻璃背板原语。
import AppKit
import SwiftUI

/// 渲染位于分组卡片上方的 12pt 半粗体区块标题及可选右侧快捷动作。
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

    /// 横向排布左内缩区块标题与可选右侧计数或小胶囊按钮。
    var body: some View {
        HStack(alignment: .center) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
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
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if let microTag {
                        SettingsMicroTag(text: microTag, tone: microTagTone)
                    }
                }
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(subtitleFont)
                        .foregroundStyle(.secondary)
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

    /// 按是否等宽返回标准 11pt 副标题字体。
    private var subtitleFont: Font {
        subtitleMonospaced
            ? .system(size: SettingsMetrics.font.mono, weight: .regular, design: .monospaced)
            : .system(size: SettingsMetrics.font.mono, weight: .regular)
    }
}

/// 渲染精确对齐行内文字起点的 0.5pt 分组卡片内缩分割线。
struct SettingsInsetDivider: View {
    var hasIcon: Bool = true

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.sdReducedTransparency) private var reducedTransparency

    /// 绘制 0.5pt 高度并随明暗与降透状态调节不透明度的细线。
    var body: some View {
        let opacity = reducedTransparency ? 0.16 : 0.08
        let color = colorScheme == .dark
            ? Color.white.opacity(opacity)
            : Color(rgbHex: SettingsColors.slateInk, opacity: opacity)
        Rectangle()
            .fill(color)
            .frame(height: SettingsMetrics.divider.thickness)
            .padding(.leading, hasIcon ? SettingsMetrics.divider.iconLead : SettingsMetrics.divider.plainLead)
            .padding(.trailing, SettingsMetrics.divider.trail)
    }
}

/// 渲染原生设置左侧边栏液态玻璃背板，并在旧版系统或降透模式按规范切换材质。
struct SettingsSidebarBackdrop: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.sdReducedTransparency) private var reducedTransparency

    /// 按系统版本与降透偏好选择原生液态玻璃、侧边栏毛玻璃或 100% 不透明实面。
    var body: some View {
        if reducedTransparency {
            Color(rgbHex: colorScheme == .dark ? SettingsColors.surfaceD.side : SettingsColors.surfaceL.side)
        } else {
            #if compiler(>=6.2)
                if #available(macOS 26.0, *) {
                    Rectangle()
                        .fill(.clear)
                        .glassEffect(.regular, in: Rectangle())
                } else {
                    SidebarVisualEffectView()
                }
            #else
                SidebarVisualEffectView()
            #endif
        }
    }
}

/// 封装旧版 macOS 使用的 NSVisualEffectView 侧边栏窗口后方毛玻璃视图。
private struct SidebarVisualEffectView: NSViewRepresentable {
    /// 创建配置为 sidebar 材质与 behindWindow 混合模式的原生毛玻璃视图。
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .sidebar
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }

    /// 保持原生毛玻璃视图参数同步，无需额外增量更新。
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
