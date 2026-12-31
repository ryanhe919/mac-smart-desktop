// 提供对齐 OhMyMac 风格的顶栏液态玻璃气泡按钮与带滑动白胶囊的胶囊分段选择栏原语。
import SwiftUI

/// 渲染高度 32pt、支持悬停提亮与旋转忙态的顶栏液态玻璃气泡操作按钮。
struct SettingsGlassBubbleButton: View {
    let title: String?
    let systemImage: String
    let tooltip: String
    var tint: Color?
    var isProminent: Bool = false
    var isSpinning: Bool = false
    var isDisabled: Bool = false
    let action: () -> Void

    @State private var isHovered: Bool = false
    @State private var spinAngle: Double = 0
    @Environment(\.sdReducedMotion) private var reducedMotion

    /// 排布系统图标与可选文本并应用胶囊液态玻璃气泡表面与无障碍旋转动画。
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 12.5, weight: .semibold))
                    .frame(width: 14, height: 14)
                    .rotationEffect(.degrees(reducedMotion ? 0 : spinAngle))
                if let title {
                    Text(title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(isProminent ? (tint ?? SettingsTheme.accentBlue) : SettingsTheme.ink)
            .padding(.horizontal, title == nil ? 0 : SettingsMetrics.bubbleBtnHPad)
            .frame(
                width: title == nil ? SettingsMetrics.secondaryBtnHeight : nil,
                height: SettingsMetrics.secondaryBtnHeight
            )
            .contentShape(Capsule())
            .settingsGlassBubble(
                tint: tint ?? (isProminent ? SettingsTheme.accentBlue : nil),
                isSelected: isProminent || isHovered,
                isInteractive: true,
                reducedFill: SettingsTheme.paper,
                in: Capsule()
            )
            .opacity(isDisabled && !isSpinning ? 0.55 : 1.0)
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .help(tooltip)
        .onHover { hovering in
            if reducedMotion {
                isHovered = hovering
            } else {
                withAnimation(.easeOut(duration: 0.15)) {
                    isHovered = hovering
                }
            }
        }
        .onChange(of: isSpinning, initial: true) { _, spinning in
            updateSpinAnimation(spinning: spinning)
        }
    }

    /// 根据加载态与减弱动效偏好启动或复位图标旋转动画。
    private func updateSpinAnimation(spinning: Bool) {
        guard !reducedMotion else {
            spinAngle = 0
            return
        }
        if spinning {
            withAnimation(.linear(duration: 0.9).repeatForever(autoreverses: false)) {
                spinAngle = 360
            }
        } else {
            withAnimation(.easeOut(duration: 0.25)) {
                spinAngle = 0
            }
        }
    }
}

/// 渲染对齐 OhMyMac GlassSegmentedBar 的胶囊玻璃外槽与滑动白胶囊滑块分段选择器。
struct SettingsGlassSegmentedBar<Option: Identifiable & Hashable>: View {
    @Binding var selection: Option
    let options: [Option]
    var fullWidth: Bool = false
    let title: (Option) -> String
    var icon: ((Option) -> String)?

    @Namespace private var pillNamespace
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.sdReducedTransparency) private var reducedTransparency
    @Environment(\.sdReducedMotion) private var reducedMotion

    /// 排布胶囊外槽、等距或铺满选项按钮与平滑滑移的选中白色内胶囊。
    var body: some View {
        HStack(spacing: SettingsMetrics.segmentSpacing) {
            ForEach(options) { option in
                segmentButton(for: option)
            }
        }
        .padding(SettingsMetrics.segmentOuterPadding)
        .frame(maxWidth: fullWidth ? .infinity : nil)
        .settingsGlassBubble(
            tint: nil,
            isSelected: false,
            isInteractive: false,
            reducedFill: SettingsTheme.field,
            in: Capsule()
        )
    }

    /// 渲染单个分段按钮、可选图标与带 matchedGeometryEffect 的选中内胶囊滑块。
    private func segmentButton(for option: Option) -> some View {
        let isSelected = selection == option
        return Button {
            selectOption(option)
        } label: {
            HStack(spacing: 5) {
                if let iconName = icon?(option) {
                    Image(systemName: iconName)
                        .font(.system(size: 11, weight: .semibold))
                }
                Text(title(option))
                    .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
                    .fixedSize(horizontal: !fullWidth, vertical: false)
            }
            .foregroundStyle(isSelected ? SettingsTheme.ink : SettingsTheme.detail)
            .padding(.horizontal, 11)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .frame(height: SettingsMetrics.segmentOptionHeight)
            .background { selectedPillBackground(isSelected: isSelected) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// 按无障碍动效偏好提交分段选项切换。
    private func selectOption(_ option: Option) {
        if reducedMotion {
            selection = option
        } else {
            withAnimation(.snappy(duration: SettingsMetrics.snappyDuration, extraBounce: SettingsMetrics.snappyExtraBounce)) {
                selection = option
            }
        }
    }

    /// 渲染当前选中选项的白色高光内胶囊滑块背景。
    @ViewBuilder
    private func selectedPillBackground(isSelected: Bool) -> some View {
        if isSelected {
            let pill = Capsule()
                .fill(selectedPillFill)
                .overlay {
                    Capsule().strokeBorder(selectedPillStroke, lineWidth: 0.65)
                }
                .shadow(
                    color: reducedTransparency ? .clear : Color.black.opacity(0.08),
                    radius: reducedTransparency ? 0 : 3,
                    y: reducedTransparency ? 0 : 1
                )
            if reducedMotion {
                pill
            } else {
                pill.matchedGeometryEffect(id: SettingsMetrics.segmentPillMatchId, in: pillNamespace)
            }
        }
    }

    /// 计算选中滑块胶囊在暗亮与降透明四态下的填充底色。
    private var selectedPillFill: Color {
        if reducedTransparency {
            return colorScheme == .dark
                ? Color(rgbHex: SettingsColors.ohMyMacSegmentPillDarkRT)
                : SettingsTheme.paper
        }
        return colorScheme == .dark
            ? Color.white.opacity(0.18)
            : Color.white.opacity(0.95)
    }

    /// 计算选中滑块胶囊在暗亮与降透明四态下的高光描边色。
    private var selectedPillStroke: Color {
        if reducedTransparency {
            return SettingsTheme.edge
        }
        return Color.white.opacity(colorScheme == .dark ? 0.24 : 0.80)
    }
}
