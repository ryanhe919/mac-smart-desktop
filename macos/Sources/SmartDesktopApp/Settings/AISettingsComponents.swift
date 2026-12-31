// 提供 AI 设置页与首次启动向导复用的固定通道卡、CLI 状态行、模型胶囊栏与健康状态行。
import SmartDesktopCore
import SmartDesktopLLM
import SwiftUI

/// 渲染 2x2 固定 AI 通道单选网格中的单枚交互式通道选择卡片。
struct AIProviderChoiceCard: View {
    let choice: AIProviderChoice
    let title: String
    let description: String
    let symbol: String
    let gradient: SettingsBadgeGradient
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovered: Bool = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.sdReducedTransparency) private var reducedTransparency

    /// 排布 22pt 方标、通道名称、右上角选中对勾徽标与两行通道说明。
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: SettingsMetrics.section.cardRadius, style: .continuous)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                cardHeader
                Text(description)
                    .font(.system(size: SettingsMetrics.font.mono))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: SettingsMetrics.grid.routeH, alignment: .topLeading)
            .background(backgroundFill, in: shape)
            .overlay(
                shape.strokeBorder(
                    borderColor,
                    lineWidth: isSelected ? SettingsMetrics.grid.stroke : SettingsMetrics.divider.thickness
                )
            )
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
        }
        .accessibilityLabel("\(title)，\(isSelected ? "已选中" : "未选中")，\(description)")
    }

    /// 渲染通道卡片顶部 22pt 彩色方标、通道名称与选中对勾徽标行。
    private var cardHeader: some View {
        HStack(spacing: 8) {
            SettingsIconBadge(symbol: symbol, gradient: gradient, size: .sidebar)
            Text(title)
                .font(.system(size: SettingsMetrics.font.body, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
            Spacer(minLength: 4)
            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: SettingsMetrics.grid.check))
                    .foregroundStyle(Color.accentColor)
            }
        }
    }

    /// 计算选中态、降透态与常态下通道卡片的填充底色。
    private var backgroundFill: Color {
        if isSelected {
            let opacity = reducedTransparency ? 0.20 : (colorScheme == .dark ? 0.14 : 0.08)
            return Color.accentColor.opacity(opacity)
        }
        if reducedTransparency {
            return Color(rgbHex: colorScheme == .dark ? SettingsColors.surfaceD.card : SettingsColors.surfaceL.card)
        }
        return colorScheme == .dark ? Color.white.opacity(0.055) : Color.white.opacity(0.84)
    }

    /// 计算选中强调描边、悬停提亮描边与常态描边颜色。
    private var borderColor: Color {
        if isSelected {
            return .accentColor
        }
        if isHovered {
            return colorScheme == .dark
                ? Color.white.opacity(0.24)
                : Color(rgbHex: SettingsColors.slateInk, opacity: 0.20)
        }
        let alpha = reducedTransparency ? 0.16 : (colorScheme == .dark ? 0.10 : 0.08)
        return colorScheme == .dark
            ? Color.white.opacity(alpha)
            : Color(rgbHex: SettingsColors.slateInk, opacity: alpha)
    }
}

/// 渲染单个订阅 CLI 的自动探测状态胶囊与等宽探测路径摘要行。
struct CLIDetectionStatusRow: View {
    let name: String
    let detectedPath: String?

    /// 横向排布 CLI 名称、已探测或未找到状态胶囊与等宽中段省略路径。
    var body: some View {
        HStack(spacing: 8) {
            Text(name)
                .font(.system(size: 12, weight: .medium))
            StatusPillBadge(
                text: detectedPath == nil ? SettingsText.aiCopy.cliMiss : SettingsText.aiCopy.cliFound,
                tone: detectedPath == nil ? .neutral : .granted
            )
            Spacer(minLength: 6)
            if let detectedPath {
                Text(detectedPath)
                    .font(.system(size: SettingsMetrics.font.mono, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
    }
}

/// 渲染展开高级折叠区后显示的单个订阅 CLI 自定义路径与模型覆写输入块。
struct CLIAdvancedFieldsBlock: View {
    let name: String
    @Binding var pathText: String
    @Binding var modelText: String

    /// 排布 CLI 名称标题与自定义可执行路径、模型覆写两行等宽输入框。
    var body: some View {
        VStack(alignment: .leading, spacing: AppConstants.settingsAISmallSpacing) {
            Text(name)
                .font(.system(size: SettingsMetrics.font.mono, weight: .semibold))
                .foregroundStyle(.secondary)
            TextField(SettingsText.aiCopy.customPath, text: $pathText)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: SettingsMetrics.font.mono, design: .monospaced))
            TextField(SettingsText.aiCopy.customModel, text: $modelText)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: SettingsMetrics.font.mono, design: .monospaced))
        }
    }
}

/// 渲染左侧定宽标签与右侧等宽文本框的 AI 设置表单输入行。
struct AILabeledTextField: View {
    let label: String
    let placeholder: String
    @Binding var text: String

    /// 排布左侧定宽标签与右侧圆角边框等宽文本输入控件。
    var body: some View {
        HStack(spacing: AppConstants.settingsRowSpacing) {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(width: SettingsMetrics.ctrl.fieldW, alignment: .leading)
            TextField(placeholder, text: $text)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: SettingsMetrics.font.mono, design: .monospaced))
        }
    }
}

/// 渲染支持多行自动换行的本地已安装模型可点选高亮胶囊标签栏。
struct LocalModelCapsulePicker: View {
    let models: [String]
    let selectedModel: String
    let onSelect: (String) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.sdReducedTransparency) private var reducedTransparency

    /// 流式排布模型胶囊并高亮当前选中模型与前置对勾微标。
    var body: some View {
        SettingsFlowLayout(spacing: AppConstants.settingsAISmallSpacing) {
            ForEach(models, id: \.self) { model in
                modelCapsule(model, isSelected: model == selectedModel)
            }
        }
        .padding(.top, 4)
    }

    /// 渲染单个高度 24pt 的等宽模型名称点选胶囊。
    private func modelCapsule(_ model: String, isSelected: Bool) -> some View {
        let bg = isSelected
            ? Color.accentColor.opacity(reducedTransparency ? 0.24 : (colorScheme == .dark ? 0.22 : 0.14))
            : (colorScheme == .dark ? Color.white.opacity(0.06) : Color(rgbHex: SettingsColors.slateInk, opacity: 0.05))
        let border = isSelected
            ? Color.accentColor.opacity(0.75)
            : (colorScheme == .dark ? Color.white.opacity(0.14) : Color(rgbHex: SettingsColors.slateInk, opacity: 0.12))
        return Button {
            onSelect(model)
        } label: {
            HStack(spacing: 4) {
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9.5, weight: .bold))
                }
                Text(model)
                    .font(
                        .system(
                            size: SettingsMetrics.font.sub,
                            weight: isSelected ? .semibold : .regular,
                            design: .monospaced
                        )
                    )
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
            .padding(.horizontal, 10)
            .frame(height: SettingsMetrics.btn.compactH)
            .background(bg, in: Capsule())
            .overlay(Capsule().strokeBorder(border, lineWidth: isSelected ? 1 : 0.5))
        }
        .buttonStyle(.plain)
    }
}

/// 渲染单个模型通道的状态指示、名称、完整诊断详情与可选快捷操作，供 AI 设置页与向导共用。
struct AIProviderHealthRow: View {
    let health: ProviderHealth
    var actionTitle: String?
    var isActionLoading: Bool = false
    var onAction: (() -> Void)?

    /// 按健康状态选择单行摘要或非截断双行详述与快捷操作布局。
    var body: some View {
        if health.status == .misconfigured {
            misconfiguredRow
        } else {
            compactRow
        }
    }

    /// 渲染就绪或不可用通道的紧凑单行状态指示、名称与诊断摘要。
    private var compactRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppConstants.settingsRowSpacing) {
            statusIndicatorDot
            Text(health.displayName)
                .font(.system(size: 12, weight: .medium))
            Spacer(minLength: 8)
            Text(health.detail)
                .font(.system(size: SettingsMetrics.font.mono, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// 渲染待配置通道的完整无截断诊断说明与可选一键快捷操作胶囊按钮。
    private var misconfiguredRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: AppConstants.settingsRowSpacing) {
                statusIndicatorDot
                Text(health.displayName)
                    .font(.system(size: 12, weight: .medium))
                Spacer(minLength: 8)
                if let actionTitle, let onAction {
                    actionButton(title: actionTitle, action: onAction)
                }
            }
            Text(health.detail)
                .font(.system(size: SettingsMetrics.font.mono, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .padding(.leading, AppConstants.settingsAIHealthDotSize + AppConstants.settingsRowSpacing)
        }
    }

    /// 渲染右侧用于快速拉取本地模型等修复动作的紧凑强调描边胶囊按钮。
    private func actionButton(title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if isActionLoading {
                    ProgressView().controlSize(.small)
                }
                Text(title)
            }
        }
        .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactAccentOutline))
        .disabled(isActionLoading)
    }

    /// 渲染标识当前通道健康档位的圆点指示器。
    private var statusIndicatorDot: some View {
        Circle()
            .fill(statusColor)
            .frame(width: AppConstants.settingsAIHealthDotSize, height: AppConstants.settingsAIHealthDotSize)
    }

    /// 将通道健康状态枚举映射为绿色就绪、橙色待配或灰色不可用颜色。
    private var statusColor: Color {
        switch health.status {
        case .ready:
            Color(rgbHex: SettingsColors.statusDot.green)
        case .misconfigured:
            Color(rgbHex: SettingsColors.statusDot.amber)
        case .unavailable:
            Color(rgbHex: SettingsColors.statusDot.gray)
        }
    }
}
