// 定义设置窗口五档状态胶囊、微标签、物理快捷键键帽、悬浮胶囊按钮与流式标签布局原语。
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
        case .granted: (0.14, 0.26, 0.16, 0.34)
        case .warning: (0.15, 0.28, 0.18, 0.36)
        case .danger: (0.13, 0.26, 0.18, 0.38)
        case .neutral: (0.12, 0.22, 0.16, 0.30)
        case .muted: (0.08, 0.18, 0.09, 0.18)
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
        .overlay(Capsule().strokeBorder(colors.border, lineWidth: SettingsMetrics.divider.thickness))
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
            let brd = txt.opacity(0.32)
            return (bg, brd, dot, txt)
        }
        let bg = Color(rgbHex: isDark ? pal.dBg : pal.lBg, opacity: isDark ? alpha.dBg : alpha.lBg)
        let brd = Color(rgbHex: isDark ? pal.dBr : pal.lBr, opacity: isDark ? alpha.dBr : alpha.lBr)
        let dot = Color(rgbHex: isDark ? pal.dDot : pal.lDot)
        let txt = Color(rgbHex: isDark ? pal.dTxt : pal.lTxt)
        return (bg, brd, dot, txt)
    }
}

/// 渲染紧随设置行标题后的 17pt 零模糊轻量语义微标签胶囊。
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
            .foregroundStyle(keycapTextColor)
            .padding(.horizontal, SettingsMetrics.keycap.hPad)
            .frame(minWidth: minWidth, minHeight: SettingsMetrics.keycap.h, maxHeight: SettingsMetrics.keycap.h)
            .background(keycapFill, in: shape)
            .overlay(shape.strokeBorder(keycapBorderColor, lineWidth: reducedTransparency ? 1 : 0.5))
            .shadow(color: keycapShadowColor, radius: 0.5, y: reducedTransparency ? 0 : 1)
    }

    /// 解析当前外观下物理键帽的字符颜色。
    private var keycapTextColor: Color {
        colorScheme == .dark ? Color.white.opacity(0.94) : Color(rgbHex: SettingsColors.keycapL.txt)
    }

    /// 解析当前外观与降透模式下的物理键帽表面填充渐变或实色。
    private var keycapFill: AnyShapeStyle {
        if reducedTransparency {
            let hex = colorScheme == .dark ? SettingsColors.keycapD.sol : SettingsColors.keycapL.sol
            return AnyShapeStyle(Color(rgbHex: hex))
        }
        if colorScheme == .dark {
            return AnyShapeStyle(
                LinearGradient(
                    colors: [Color.white.opacity(0.14), Color.white.opacity(0.07)],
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
            return Color(rgbHex: colorScheme == .dark ? SettingsColors.keycapD.brd : SettingsColors.keycapL.brd)
        }
        return colorScheme == .dark
            ? Color.white.opacity(0.20)
            : Color(rgbHex: SettingsColors.slateInk, opacity: 0.16)
    }

    /// 解析非降透态下键帽底部的 1pt 物理立体阴影色。
    private var keycapShadowColor: Color {
        guard !reducedTransparency else {
            return .clear
        }
        return colorScheme == .dark
            ? Color.black.opacity(0.62)
            : Color(rgbHex: SettingsColors.slateInk, opacity: 0.15)
    }
}

/// 标识胶囊按钮的视觉层级、语义色彩与高度规格。
enum SettingsPillButtonVariant {
    case prominent
    case secondary
    case compactSecondary
    case compactAccentOutline
    case compactDestructive
}

/// 提供严格满足 WCAG 对比度且零嵌套重模糊的设置窗口胶囊按钮样式。
struct SettingsGlassPillButtonStyle: ButtonStyle {
    let variant: SettingsPillButtonVariant

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.sdReducedTransparency) private var reducedTransparency

    /// 根据按钮变体与按压态构建高对比胶囊按钮外观。
    func makeBody(configuration: Configuration) -> some View {
        let isCompact = variant == .compactSecondary
            || variant == .compactAccentOutline
            || variant == .compactDestructive
        let height = isCompact ? SettingsMetrics.btn.compactH : SettingsMetrics.btn.stdH
        let hPad: CGFloat = isCompact ? 10 : SettingsMetrics.btn.hPad
        let base = configuration.label
            .font(.system(size: isCompact ? 11.5 : 12, weight: variant == .prominent ? .semibold : .medium))
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, hPad)
            .frame(height: height)
            .contentShape(Capsule())
        return applySurface(to: base, isPressed: configuration.isPressed)
            .opacity(isEnabled ? 1.0 : 0.48)
    }

    /// 为按钮应用主色实底、顶栏柔和悬浮、卡片行零模糊或危险态胶囊表面。
    @ViewBuilder
    private func applySurface(to view: some View, isPressed: Bool) -> some View {
        switch variant {
        case .prominent:
            view.background(Color.accentColor.opacity(isPressed ? 0.85 : 1.0), in: Capsule())
        case .compactAccentOutline:
            let tintOpacity = colorScheme == .dark ? (isPressed ? 0.26 : 0.18) : (isPressed ? 0.16 : 0.10)
            view
                .background(Color.accentColor.opacity(reducedTransparency ? 0.22 : tintOpacity), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.accentColor.opacity(0.55), lineWidth: 0.75))
        case .secondary:
            secondaryPillSurface(for: view, isPressed: isPressed)
        case .compactSecondary:
            compactSecondarySurface(for: view, isPressed: isPressed)
        case .compactDestructive:
            destructiveSurface(for: view, isPressed: isPressed)
        }
    }

    /// 渲染顶栏与 Hero 次级胶囊按钮在暗亮及降透四态下的清晰表面。
    @ViewBuilder
    private func secondaryPillSurface(for view: some View, isPressed: Bool) -> some View {
        let isDark = colorScheme == .dark
        if reducedTransparency {
            let fill = Color(rgbHex: isDark ? SettingsColors.surfaceD.btn : SettingsColors.surfaceL.btn)
            let stroke = isDark ? Color.white.opacity(0.24) : Color(rgbHex: SettingsColors.slateInk, opacity: 0.22)
            view
                .background(fill, in: Capsule())
                .overlay(Capsule().strokeBorder(stroke, lineWidth: SettingsMetrics.divider.thickness))
        } else {
            let fill = isDark
                ? Color.white.opacity(isPressed ? 0.17 : 0.11)
                : Color.white.opacity(isPressed ? 0.72 : 0.88)
            let stroke = isDark
                ? Color.white.opacity(0.20)
                : Color(rgbHex: SettingsColors.slateInk, opacity: 0.16)
            let shadow = isDark ? Color.clear : Color(rgbHex: SettingsColors.slateInk, opacity: 0.06)
            view
                .background(fill, in: Capsule())
                .overlay(Capsule().strokeBorder(stroke, lineWidth: SettingsMetrics.divider.thickness))
                .shadow(color: shadow, radius: 1.5, y: 0.5)
        }
    }

    /// 渲染分组卡片内部零模糊行内次级胶囊按钮表面。
    @ViewBuilder
    private func compactSecondarySurface(for view: some View, isPressed: Bool) -> some View {
        let isDark = colorScheme == .dark
        let fill: Color = reducedTransparency
            ? Color(rgbHex: isDark ? SettingsColors.surfaceD.btn : SettingsColors.surfaceL.btn)
            : (isDark
                ? Color.white.opacity(isPressed ? 0.15 : 0.09)
                : Color(rgbHex: SettingsColors.slateInk, opacity: isPressed ? 0.11 : 0.06))
        let stroke: Color = reducedTransparency
            ? (isDark ? Color.white.opacity(0.24) : Color(rgbHex: SettingsColors.slateInk, opacity: 0.22))
            : (isDark ? Color.white.opacity(0.18) : Color(rgbHex: SettingsColors.slateInk, opacity: 0.14))
        view
            .background(fill, in: Capsule())
            .overlay(Capsule().strokeBorder(stroke, lineWidth: SettingsMetrics.divider.thickness))
    }

    /// 渲染清除密钥等破坏性操作的柔和危险态高对比胶囊表面。
    @ViewBuilder
    private func destructiveSurface(for view: some View, isPressed: Bool) -> some View {
        let isDark = colorScheme == .dark
        let pal = SettingsColors.pillDanger
        let fill: Color = reducedTransparency
            ? Color(rgbHex: isDark ? pal.rtDBg : pal.rtLBg)
            : Color.red.opacity(isDark ? (isPressed ? 0.24 : 0.16) : (isPressed ? 0.16 : 0.10))
        let stroke: Color = reducedTransparency
            ? Color(rgbHex: isDark ? pal.rtDTxt : pal.rtLTxt, opacity: 0.36)
            : Color.red.opacity(isDark ? 0.36 : 0.28)
        view
            .background(fill, in: Capsule())
            .overlay(Capsule().strokeBorder(stroke, lineWidth: SettingsMetrics.divider.thickness))
    }

    /// 显式计算各按钮变体在暗亮与降透四态下满足 WCAG 的文字及图标前景色。
    private var foregroundColor: Color {
        let isDark = colorScheme == .dark
        switch variant {
        case .prominent:
            return .white
        case .compactAccentOutline:
            return .accentColor
        case .secondary:
            return isDark
                ? Color.white.opacity(0.94)
                : Color(rgbHex: SettingsColors.slateInk, opacity: 0.92)
        case .compactSecondary:
            return isDark
                ? Color.white.opacity(0.92)
                : Color(rgbHex: SettingsColors.slateInk, opacity: 0.88)
        case .compactDestructive:
            if reducedTransparency {
                let pal = SettingsColors.pillDanger
                return Color(rgbHex: isDark ? pal.rtDTxt : pal.rtLTxt)
            }
            return Color(
                rgbHex: isDark ? SettingsColors.destructiveBtn.darkTxt : SettingsColors.destructiveBtn.lightTxt
            )
        }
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
