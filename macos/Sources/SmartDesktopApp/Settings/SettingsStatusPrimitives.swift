// 定义设置窗口五档状态胶囊、微标签、物理快捷键键帽与流式标签布局原语。
import SmartDesktopCore
import SwiftUI

/// 标识统一语义状态胶囊支持的五档高对比度配色档位。
public enum StatusPillTone: Sendable, Equatable {
    case granted
    case warning
    case danger
    case neutral
    case muted

    /// 返回当前语义档位对应的四态十六进制色板常量。
    var palette: PillPalette {
        switch self {
        case .granted: SettingsColors.pillGranted
        case .warning: SettingsColors.pillWarning
        case .danger: SettingsColors.pillDanger
        case .neutral: SettingsColors.pillNeutral
        case .muted: SettingsColors.pillMuted
        }
    }

    /// 返回当前档位在亮色和暗色常规态下的底色与描边透明度。
    var opacities: (lBg: Double, lBr: Double, dBg: Double, dBr: Double) {
        switch self {
        case .granted: (0.12, 0.26, 0.15, 0.34)
        case .warning: (0.12, 0.26, 0.16, 0.36)
        case .danger: (0.11, 0.26, 0.16, 0.36)
        case .neutral: (0.11, 0.20, 0.15, 0.26)
        case .muted: (0.07, 0.15, 0.08, 0.16)
        }
    }

    /// 返回当前档位是否展示前置 6pt 状态圆点。
    var showsDot: Bool {
        self != .muted
    }
}

/// 渲染遵循 WCAG AA 对比度标准且零背景模糊的五档语义状态胶囊。
struct StatusPillBadge: View {
    let text: String
    let tone: StatusPillTone
    var showDot: Bool = true
    var monospacedText: Bool = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.sdReducedTransparency) private var reducedTransparency

    /// 绘制 20pt 高全圆角状态胶囊、前置语义圆点与防抖等宽数字文本。
    var body: some View {
        let colors = resolvedColors
        HStack(spacing: SettingsMetrics.pill.dotGap) {
            if showDot, tone.showsDot {
                Circle()
                    .fill(colors.dot)
                    .frame(width: SettingsMetrics.pill.dot, height: SettingsMetrics.pill.dot)
            }
            Text(text)
                .font(
                    monospacedText
                        ? .system(size: SettingsMetrics.font.mono, weight: .medium, design: .monospaced)
                        : .system(size: SettingsMetrics.font.mono, weight: .medium)
                )
                .monospacedDigit()
                .foregroundStyle(colors.text)
                .lineLimit(1)
        }
        .padding(.horizontal, SettingsMetrics.pill.hPad)
        .frame(height: SettingsMetrics.pill.h)
        .background(colors.bg, in: Capsule())
        .overlay(Capsule().strokeBorder(colors.border, lineWidth: 0.5))
    }

    /// 根据当前明暗外观与降透模式解析胶囊底色、描边、圆点与文字色。
    private var resolvedColors: (bg: Color, border: Color, dot: Color, text: Color) {
        let pal = tone.palette
        let alpha = tone.opacities
        let isDark = colorScheme == .dark
        if reducedTransparency {
            let bg = Color(rgbHex: isDark ? pal.rtDBg : pal.rtLBg)
            let txt = Color(rgbHex: isDark ? pal.rtDTxt : pal.rtLTxt)
            let dot = Color(rgbHex: isDark ? pal.dDot : pal.lDot)
            let brd = txt.opacity(0.30)
            return (bg, brd, dot, txt)
        }
        let bg = Color(rgbHex: isDark ? pal.dBg : pal.lBg, opacity: isDark ? alpha.dBg : alpha.lBg)
        let brd = Color(rgbHex: isDark ? pal.dBr : pal.lBr, opacity: isDark ? alpha.dBr : alpha.lBr)
        let dot = Color(rgbHex: isDark ? pal.dDot : pal.lDot)
        let txt = Color(rgbHex: isDark ? pal.dTxt : pal.lTxt)
        return (bg, brd, dot, txt)
    }
}

/// 渲染紧随设置行标题后的零模糊轻量语义微标签胶囊。
struct SettingsMicroTag: View {
    let text: String
    let tone: StatusPillTone

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.sdReducedTransparency) private var reducedTransparency

    /// 绘制高对比紧凑微标签以标识必需、可选或推荐权限属性。
    var body: some View {
        let pal = tone.palette
        let alpha = tone.opacities
        let isDark = colorScheme == .dark
        let bg = reducedTransparency
            ? Color(rgbHex: isDark ? pal.rtDBg : pal.rtLBg)
            : Color(rgbHex: isDark ? pal.dBg : pal.lBg, opacity: isDark ? alpha.dBg : alpha.lBg)
        let txt = reducedTransparency
            ? Color(rgbHex: isDark ? pal.rtDTxt : pal.rtLTxt)
            : Color(rgbHex: isDark ? pal.dTxt : pal.lTxt)
        Text(text)
            .font(.system(size: SettingsMetrics.font.micro, weight: .medium))
            .foregroundStyle(txt)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .frame(height: SettingsMetrics.btn.microH)
            .background(bg, in: Capsule())
    }
}

/// 渲染拆分为独立物理微凸键帽的全局快捷键展示控件，支持 HUD 与隐身预设。
struct HotKeyKeycapView: View {
    let tokens: [String]
    let accessibilityText: String

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.sdReducedTransparency) private var reducedTransparency

    /// 使用 HUD 快捷键预设初始化物理微凸键帽视图。
    init(preset: HUDHotKeyPreset) {
        let labels = SettingsText.keycaps
        switch preset {
        case .optionSpace:
            tokens = [labels.opt, labels.space]
        case .controlSpace:
            tokens = [labels.ctrl, labels.space]
        case .optionShiftSpace:
            tokens = [labels.opt, labels.shift, labels.space]
        case .commandShiftSpace:
            tokens = [labels.cmd, labels.shift, labels.space]
        }
        accessibilityText = preset.displayName
    }

    /// 使用一键隐身快捷键预设初始化物理微凸键帽视图。
    init(stealthPreset: StealthHotKeyPreset) {
        let labels = SettingsText.keycaps
        switch stealthPreset {
        case .optionShiftH:
            tokens = [labels.opt, labels.shift, AppConstants.keycapLetterH]
        case .controlOptionH:
            tokens = [labels.ctrl, labels.opt, AppConstants.keycapLetterH]
        case .commandShiftH:
            tokens = [labels.cmd, labels.shift, AppConstants.keycapLetterH]
        case .disabled:
            tokens = [stealthPreset.displayName]
        }
        accessibilityText = stealthPreset.displayName
    }

    /// 横向排布各修饰符与主键物理微凸键帽，不使用加号连接符。
    var body: some View {
        HStack(spacing: SettingsMetrics.keycap.gap) {
            ForEach(tokens, id: \.self) { token in
                keycapItem(token)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    /// 渲染单枚带物理底影与顶内高光的圆角键帽。
    private func keycapItem(_ label: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: SettingsMetrics.keycap.r, style: .continuous)
        let isWideLabel = label == SettingsText.keycaps.space || label == CoreConstants.hotKeyDisplayDisabled
        let minWidth = isWideLabel ? SettingsMetrics.keycap.spaceW : SettingsMetrics.keycap.minW
        return Text(label)
            .font(.system(size: 12, weight: .medium, design: isWideLabel ? .default : .monospaced))
            .foregroundStyle(SettingsTheme.ink)
            .padding(.horizontal, SettingsMetrics.keycap.hPad)
            .frame(minWidth: minWidth, minHeight: SettingsMetrics.keycap.h, maxHeight: SettingsMetrics.keycap.h)
            .background(keycapFill, in: shape)
            .overlay(shape.strokeBorder(keycapBorderColor, lineWidth: reducedTransparency ? 1 : 0.75))
            .shadow(color: keycapShadowColor, radius: 0.5, y: reducedTransparency ? 0 : 1)
    }

    /// 解析当前外观与降透模式下的物理键帽表面填充渐变或实色。
    private var keycapFill: AnyShapeStyle {
        if reducedTransparency {
            return AnyShapeStyle(SettingsTheme.field)
        }
        if colorScheme == .dark {
            return AnyShapeStyle(
                LinearGradient(
                    colors: [Color.white.opacity(0.13), Color.white.opacity(0.06)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
        return AnyShapeStyle(
            LinearGradient(
                colors: [Color(rgbHex: SettingsColors.keycapL.top), Color(rgbHex: SettingsColors.keycapL.bot)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    /// 解析当前外观与降透模式下的物理键帽外描边颜色。
    private var keycapBorderColor: Color {
        if reducedTransparency {
            return Color(rgbHex: colorScheme == .dark ? SettingsColors.keycapDarkBorder : SettingsColors.keycapL.brd)
        }
        return colorScheme == .dark ? Color.white.opacity(0.18) : SettingsTheme.edge
    }

    /// 解析非降透态下键帽底部的 1pt 物理立体阴影色。
    private var keycapShadowColor: Color {
        guard !reducedTransparency else {
            return .clear
        }
        return colorScheme == .dark
            ? Color.black.opacity(0.55)
            : SettingsTheme.veil.opacity(0.12)
    }
}

/// 实现支持多行自动换行的流式模型胶囊标签布局容器。
struct SettingsFlowLayout: Layout {
    var spacing: CGFloat = AppConstants.settingsAISmallSpacing

    /// 计算全部子标签按可用宽度折行排布后的总包围盒尺寸。
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let metrics = computeFrames(maxWidth: maxWidth, subviews: subviews)
        return metrics.size
    }

    /// 将每个子标签放置至计算好的折行坐标位置。
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let metrics = computeFrames(maxWidth: bounds.width, subviews: subviews)
        for (index, subview) in subviews.enumerated() where index < metrics.origins.count {
            let origin = metrics.origins[index]
            subview.place(
                at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y),
                proposal: .unspecified
            )
        }
    }

    /// 按顺序计算所有子视图的折行起点坐标与整体占用宽高。
    private func computeFrames(maxWidth: CGFloat, subviews: Subviews) -> (origins: [CGPoint], size: CGSize) {
        var origins: [CGPoint] = []
        var cursorX: CGFloat = 0
        var cursorY: CGFloat = 0
        var rowHeight: CGFloat = 0
        var totalWidth: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if cursorX > 0, cursorX + size.width > maxWidth {
                cursorX = 0
                cursorY += rowHeight + spacing
                rowHeight = 0
            }
            origins.append(CGPoint(x: cursorX, y: cursorY))
            cursorX += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            totalWidth = max(totalWidth, cursorX - spacing)
        }
        return (origins, CGSize(width: totalWidth, height: cursorY + rowHeight))
    }
}

/// 渲染以物理键帽为触发器并弹出预设选择列表的通用全局快捷键 Popover 选择器。
struct SettingsHotKeyPopoverPicker<Option: Identifiable & Equatable, Preview: View>: View {
    let title: String
    let options: [Option]
    let selection: Option
    let displayName: (Option) -> String
    let onSelect: (Option) -> Void
    @ViewBuilder let preview: (Option) -> Preview

    @State private var isPresented: Bool = false

    /// 排布当前预设预览与上下箭头触发按钮，点击后弹出完整预设选择面板。
    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            HStack(spacing: AppConstants.settingsAISmallSpacing) {
                preview(selection)
                Image(systemName: ConvenienceSettingsText.symbolChevronUpDown)
                    .font(.system(size: SettingsMetrics.font.micro, weight: .semibold))
                    .foregroundStyle(SettingsTheme.detail)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title)，\(displayName(selection))")
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            popoverList
        }
    }

    /// 渲染列出全部快捷键预设及蓝色选中对勾的弹出选择列表。
    private var popoverList: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.section.headerLead) {
            ForEach(options) { option in
                let isSelected = option == selection
                Button {
                    onSelect(option)
                    isPresented = false
                } label: {
                    HStack(spacing: SettingsMetrics.row.iconGap) {
                        preview(option)
                        Spacer(minLength: AppConstants.settingsRowSpacing)
                        Image(systemName: ConvenienceSettingsText.symbolCheckmark)
                            .font(.system(size: SettingsMetrics.font.mono, weight: .semibold))
                            .foregroundStyle(SettingsTheme.accentBlue)
                            .opacity(isSelected ? 1 : 0)
                    }
                    .padding(.horizontal, SettingsMetrics.row.vPad)
                    .padding(.vertical, AppConstants.settingsAISmallSpacing)
                    .background(
                        isSelected ? SettingsTheme.selection : Color.clear,
                        in: RoundedRectangle(cornerRadius: SettingsMetrics.keycap.r, style: .continuous)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    "\(displayName(option))\(isSelected ? ConvenienceSettingsText.stealthSelectedSuffix : "")"
                )
            }
        }
        .padding(AppConstants.settingsRowSpacing)
        .frame(minWidth: ConvenienceSettingsText.stealthPopoverMinWidth)
    }
}

/// 为 PluginPermissions 扩展面向原生设置与方案导入界面的中文权限微标签列表。
extension PluginPermissions {
    /// 返回当前插件声明权限对应的中文展示微标签数组。
    var displayLabels: [String] {
        var labels: [String] = []
        if readSystemMetrics {
            labels.append(RustPluginSettingsText.permMetrics)
        }
        if !readFilesystemPaths.isEmpty {
            labels.append("\(RustPluginSettingsText.permFilesystem) (\(readFilesystemPaths.count))")
        }
        if networkLocalhost {
            labels.append(RustPluginSettingsText.permLocalhost)
        }
        if spawnSubprocess {
            labels.append(RustPluginSettingsText.permSubprocess)
        }
        if labels.isEmpty {
            labels.append(RustPluginSettingsText.permNone)
        }
        return labels
    }
}
