// 提供 AI 设置页复用的 CLI 路径配置块、密钥徽标、连通性状态行与表单行子视图。
import SmartDesktopCore
import SmartDesktopLLM
import SwiftUI

/// 渲染单个订阅 CLI 的自动探测路径状态与可选自定义路径及模型输入框。
struct CLIConfigBlockView: View {
    let name: String
    let detectedPath: String?
    @Binding var pathText: String
    @Binding var modelText: String

    /// 排布探测结果标题行与两栏等宽配置输入框。
    var body: some View {
        VStack(alignment: .leading, spacing: AppConstants.settingsAISmallSpacing) {
            HStack {
                Text(name)
                    .font(.subheadline.weight(.medium))
                Spacer()
                Text(detectedPath.map { "\(AppConstants.settingsAIDetectedPrefix)\($0)" }
                    ?? AppConstants.settingsAIDetectedMissing)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(detectedPath == nil ? Color.secondary : Color.green)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            TextField(AppConstants.settingsAICustomPathPlaceholder, text: $pathText)
                .textFieldStyle(.roundedBorder)
                .font(.system(.footnote, design: .monospaced))
            TextField(AppConstants.settingsAIOptionalModelPlaceholder, text: $modelText)
                .textFieldStyle(.roundedBorder)
                .font(.system(.footnote, design: .monospaced))
        }
    }
}

/// 渲染左侧定宽标签与右侧等宽文本框的 AI 设置表单输入行。
struct AILabeledTextField: View {
    let label: String
    let placeholder: String
    @Binding var text: String

    /// 排布左侧标签与右侧圆角边框等宽文本输入控件。
    var body: some View {
        HStack(spacing: AppConstants.settingsRowSpacing) {
            Text(label)
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(width: AppConstants.settingsAIFieldLabelWidth, alignment: .leading)
            TextField(placeholder, text: $text)
                .textFieldStyle(.roundedBorder)
                .font(.system(.footnote, design: .monospaced))
        }
    }
}

/// 渲染标识当前 Keychain 是否托管有效云端 API Key 的胶囊状态徽标。
struct AIKeychainStatusBadge: View {
    let hasKey: Bool

    /// 按密钥存在状态渲染绿或灰胶囊指示标签。
    var body: some View {
        Text(hasKey ? AppConstants.settingsAIKeychainStatusSaved : AppConstants.settingsAIKeychainStatusEmpty)
            .font(.caption.weight(.medium))
            .padding(.horizontal, AppConstants.settingsAIBadgeHorizontalPadding)
            .padding(.vertical, AppConstants.settingsAIBadgeVerticalPadding)
            .background(
                (hasKey ? Color.green : Color.secondary).opacity(0.16),
                in: RoundedRectangle(cornerRadius: AppConstants.settingsAIBadgeCornerRadius, style: .continuous)
            )
            .foregroundStyle(hasKey ? Color.green : Color.secondary)
    }
}

/// 渲染单个模型通道的绿黄灰状态圆点、名称与实时检测详情行。
struct AIProviderHealthRow: View {
    let health: ProviderHealth

    /// 横向排布状态指示圆点、通道展示名与等宽诊断摘要。
    var body: some View {
        HStack(spacing: AppConstants.settingsRowSpacing) {
            Circle()
                .fill(statusColor)
                .frame(width: AppConstants.settingsAIHealthDotSize, height: AppConstants.settingsAIHealthDotSize)
            Text(health.displayName)
                .font(.callout)
            Spacer()
            Text(health.detail)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }

    /// 将通道健康状态枚举映射为绿色就绪、橙色待配或灰色不可用颜色。
    private var statusColor: Color {
        switch health.status {
        case .ready:
            .green
        case .misconfigured:
            .orange
        case .unavailable:
            .secondary
        }
    }
}
