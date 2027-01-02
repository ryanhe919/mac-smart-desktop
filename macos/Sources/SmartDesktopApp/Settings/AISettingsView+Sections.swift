// 扩展 AISettingsView 渲染订阅 CLI、本地离线模型与云端钥匙串三组配置卡片及失焦草稿提交逻辑。
import SmartDesktopCore
import SmartDesktopLLM
import SwiftUI

/// 标识 AI 模型设置页中所有支持聚焦跟踪与失焦或回车提交的文本输入字段。
enum AISettingsField: Hashable {
    case antigravityPath
    case antigravityModel
    case codexPath
    case codexModel
    case localBaseURL
    case localModel
    case geminiFastModel
    case geminiProModel
    case geminiImageModel
    case apiKey
}

/// 暂存 AI 设置页全部文本输入框的本地草稿以杜绝逐字落库与重复触发网关热重载。
struct AISettingsDrafts: Equatable {
    var antigravityPath: String = ""
    var antigravityModel: String = ""
    var codexPath: String = ""
    var codexModel: String = ""
    var localBaseURL: String = ""
    var localModel: String = ""
    var geminiFastModel: String = ""
    var geminiProModel: String = ""
    var geminiImageModel: String = ""

    /// 从持久化 AIProviderPreferences 构造初始草稿快照。
    init(from ai: AIProviderPreferences) {
        antigravityPath = ai.antigravityPath ?? ""
        antigravityModel = ai.antigravityModel ?? ""
        codexPath = ai.codexPath ?? ""
        codexModel = ai.codexModel ?? ""
        localBaseURL = ai.localBaseURL
        localModel = ai.localModel
        geminiFastModel = ai.geminiFastModel
        geminiProModel = ai.geminiProModel
        geminiImageModel = ai.geminiImageModel
    }

    /// 仅将尚未被用户编辑的干净字段从最新持久化配置同步到草稿，避免覆盖输入中内容。
    mutating func syncCleanFields(from ai: AIProviderPreferences, dirtyFields: Set<AISettingsField>) {
        if !dirtyFields.contains(.antigravityPath) { antigravityPath = ai.antigravityPath ?? "" }
        if !dirtyFields.contains(.antigravityModel) { antigravityModel = ai.antigravityModel ?? "" }
        if !dirtyFields.contains(.codexPath) { codexPath = ai.codexPath ?? "" }
        if !dirtyFields.contains(.codexModel) { codexModel = ai.codexModel ?? "" }
        if !dirtyFields.contains(.localBaseURL) { localBaseURL = ai.localBaseURL }
        if !dirtyFields.contains(.localModel) { localModel = ai.localModel }
        if !dirtyFields.contains(.geminiFastModel) { geminiFastModel = ai.geminiFastModel }
        if !dirtyFields.contains(.geminiProModel) { geminiProModel = ai.geminiProModel }
        if !dirtyFields.contains(.geminiImageModel) { geminiImageModel = ai.geminiImageModel }
    }
}

/// 为 AISettingsView 扩展订阅 CLI、本地模型与云端 API 钥匙串分区视图与草稿提交流程。
extension AISettingsView {
    /// 渲染订阅 CLI 自动探测状态与默认收起的高级路径模型覆写折叠卡片。
    var cliProvidersSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSectionHeader(SettingsText.aiCopy.cliSec) {
                Button(SettingsText.aiCopy.redetect) {
                    commitDrafts()
                    viewModel.refreshDetectedCLIPaths()
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
            }
            SettingsGroupCard {
                VStack(alignment: .leading, spacing: 10) {
                    CLIDetectionStatusRow(
                        name: AppConstants.settingsAICLIAntigravity,
                        detectedPath: viewModel.resolvedAntigravityPath
                    )
                    CLIDetectionStatusRow(
                        name: AppConstants.settingsAICLICodex,
                        detectedPath: viewModel.resolvedCodexPath
                    )
                    SettingsInsetDivider(hasIcon: false)
                    cliAdvancedDisclosure
                }
                .padding(.vertical, SettingsMetrics.cardPad.compactV)
                .padding(.horizontal, SettingsMetrics.cardPad.compactH)
            }
        }
    }

    /// 渲染默认折叠的高级 CLI 自定义路径与模型覆写区域，支持含空格路径并仅在提交时裁剪空白。
    private var cliAdvancedDisclosure: some View {
        DisclosureGroup(SettingsText.aiCopy.advCLI, isExpanded: $isCLIAdvancedExpanded) {
            VStack(alignment: .leading, spacing: 10) {
                CLIAdvancedFieldsBlock(
                    name: AppConstants.settingsAICLIAntigravity,
                    pathText: draftBinding(\.antigravityPath, field: .antigravityPath),
                    modelText: draftBinding(\.antigravityModel, field: .antigravityModel),
                    focusedField: $focusedField,
                    pathFocus: .antigravityPath,
                    modelFocus: .antigravityModel,
                    onCommit: commitDrafts
                )
                CLIAdvancedFieldsBlock(
                    name: AppConstants.settingsAICLICodex,
                    pathText: draftBinding(\.codexPath, field: .codexPath),
                    modelText: draftBinding(\.codexModel, field: .codexModel),
                    focusedField: $focusedField,
                    pathFocus: .codexPath,
                    modelFocus: .codexModel,
                    onCommit: commitDrafts
                )
            }
            .padding(.top, 8)
        }
        .font(.system(size: SettingsMetrics.font.sub, weight: .medium))
        .foregroundStyle(SettingsTheme.ink)
    }

    /// 渲染本地离线模型协议切换、失焦提交表单、就近反馈与流式可选模型胶囊标签卡片。
    var localModelSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSectionHeader(SettingsText.aiCopy.localSec) {
                fetchLocalModelsButton
            }
            SettingsGroupCard {
                VStack(alignment: .leading, spacing: 10) {
                    localProtocolRow
                    AILabeledTextField(
                        label: SettingsText.aiCopy.endpoint,
                        placeholder: viewModel.preferences.ai.localProtocol.endpointPlaceholder,
                        text: draftBinding(\.localBaseURL, field: .localBaseURL),
                        focusedField: $focusedField,
                        focusValue: .localBaseURL,
                        onCommit: commitDrafts
                    )
                    AILabeledTextField(
                        label: SettingsText.aiCopy.model,
                        placeholder: CoreConstants.aiDefaultLocalModel,
                        text: draftBinding(\.localModel, field: .localModel),
                        focusedField: $focusedField,
                        focusValue: .localModel,
                        onCommit: commitDrafts
                    )
                    if let notice = viewModel.localModelNotice, !notice.isEmpty {
                        AIInlineNoticeRow(text: notice, isError: viewModel.localModelNoticeIsError)
                    }
                    if !viewModel.availableLocalModels.isEmpty {
                        LocalModelCapsulePicker(
                            models: viewModel.availableLocalModels,
                            selectedModel: viewModel.preferences.ai.localModel
                        ) { model in
                            dirtyFields.remove(.localModel)
                            drafts.localModel = model
                            viewModel.updateAIPreferences { $0.localModel = model }
                        }
                    }
                }
                .padding(.vertical, SettingsMetrics.cardPad.compactV)
                .padding(.horizontal, SettingsMetrics.cardPad.compactH)
            }
        }
    }

    /// 渲染拉取本地模型列表微按钮与加载中旋转指示器。
    private var fetchLocalModelsButton: some View {
        Button {
            commitDrafts()
            viewModel.fetchLocalModels()
        } label: {
            HStack(spacing: 5) {
                if viewModel.isLoadingLocalModels {
                    ProgressView().controlSize(.small)
                }
                Text(viewModel.isLoadingLocalModels ? SettingsText.aiCopy.fetching : SettingsText.aiCopy.fetch)
            }
        }
        .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
        .disabled(viewModel.isLoadingLocalModels)
    }

    /// 渲染使用 SettingsGlassSegmentedBar 的四协议本地模型接口切换区。
    private var localProtocolRow: some View {
        VStack(alignment: .leading, spacing: AppConstants.settingsAISmallSpacing) {
            Text(SettingsText.aiCopy.proto)
                .font(.system(size: SettingsMetrics.font.body, weight: .medium))
                .foregroundStyle(SettingsTheme.ink)
            SettingsGlassSegmentedBar(
                selection: localProtocolBinding,
                options: LocalLLMProtocol.allCases,
                fullWidth: true,
                title: { $0.settingsTitle },
                icon: { $0.settingsSymbol }
            )
        }
    }

    /// 渲染带暖琥珀钥匙方标、安全状态胶囊、掩码录入框、就近反馈与多档模型配置的钥匙串卡片。
    var cloudKeychainSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSectionHeader(SettingsText.aiCopy.cloudSec)
            SettingsGroupCard {
                SettingsRow(
                    iconSymbol: "key.fill",
                    iconGradient: SettingsBadgeGradient(SettingsColors.grads.diag),
                    title: SettingsText.aiCopy.keyT,
                    subtitle: SettingsText.aiCopy.keyS
                ) {
                    StatusPillBadge(
                        text: viewModel.hasGeminiAPIKey ? SettingsText.aiCopy.keySaved : SettingsText.aiCopy.keyEmpty,
                        tone: viewModel.hasGeminiAPIKey ? .granted : .neutral
                    )
                }
                SettingsInsetDivider(hasIcon: true)
                VStack(alignment: .leading, spacing: 10) {
                    apiKeyInputRow
                    if let notice = viewModel.cloudKeyNotice, !notice.isEmpty {
                        AIInlineNoticeRow(text: notice, isError: viewModel.cloudKeyNoticeIsError)
                    }
                    AILabeledTextField(
                        label: SettingsText.aiCopy.fast,
                        placeholder: CoreConstants.aiDefaultGeminiFastModel,
                        text: draftBinding(\.geminiFastModel, field: .geminiFastModel),
                        focusedField: $focusedField,
                        focusValue: .geminiFastModel,
                        onCommit: commitDrafts
                    )
                    AILabeledTextField(
                        label: SettingsText.aiCopy.pro,
                        placeholder: CoreConstants.aiDefaultGeminiProModel,
                        text: draftBinding(\.geminiProModel, field: .geminiProModel),
                        focusedField: $focusedField,
                        focusValue: .geminiProModel,
                        onCommit: commitDrafts
                    )
                    AILabeledTextField(
                        label: WallpaperSettingsText.geminiImageModelLabel,
                        placeholder: CoreConstants.aiDefaultGeminiImageModel,
                        text: draftBinding(\.geminiImageModel, field: .geminiImageModel),
                        focusedField: $focusedField,
                        focusValue: .geminiImageModel,
                        onCommit: commitDrafts
                    )
                }
                .padding(.vertical, SettingsMetrics.cardPad.compactV)
                .padding(.horizontal, SettingsMetrics.cardPad.compactH)
            }
        }
    }

    /// 渲染支持回车直接保存的云端 API Key 掩码输入框及带二次确认的清除胶囊按钮行。
    private var apiKeyInputRow: some View {
        HStack(spacing: AppConstants.settingsAISmallSpacing) {
            SecureField(SettingsText.aiCopy.keyHint, text: $apiKeyDraft)
                .textFieldStyle(.roundedBorder)
                .focused($focusedField, equals: .apiKey)
                .onSubmit(submitAPIKey)
            Button(SettingsText.aiCopy.save) {
                submitAPIKey()
            }
            .buttonStyle(SettingsGlassPillButtonStyle(variant: .prominent))
            .disabled(apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            if viewModel.hasGeminiAPIKey {
                Button(SettingsText.aiCopy.clear) {
                    isConfirmingDeleteAPIKey = true
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactDestructive))
            }
        }
    }

    /// 提交当前掩码框内的 API Key 至钥匙串并在保存成功后立即清空输入草稿。
    private func submitAPIKey() {
        if viewModel.saveGeminiAPIKey(apiKeyDraft) {
            apiKeyDraft = ""
        }
    }

    /// 构造在用户输入实际变更时登记脏字段标记的本地草稿双向绑定。
    private func draftBinding(
        _ keyPath: WritableKeyPath<AISettingsDrafts, String>,
        field: AISettingsField
    ) -> Binding<String> {
        Binding(
            get: { drafts[keyPath: keyPath] },
            set: { nextValue in
                guard drafts[keyPath: keyPath] != nextValue else {
                    return
                }
                drafts[keyPath: keyPath] = nextValue
                dirtyFields.insert(field)
            }
        )
    }

    /// 仅将用户实际修改过的脏字段一次性规范化提交至偏好持久化与网关热重载。
    func commitDrafts() {
        let pending = dirtyFields
        guard !pending.isEmpty else {
            return
        }
        dirtyFields.removeAll()
        let snapshot = drafts
        viewModel.updateAIPreferences { ai in
            applyDirtyDrafts(pending: pending, snapshot: snapshot, into: &ai)
        }
    }

    /// 按脏字段集合将对应草稿值裁剪首尾空白后合入 AIProviderPreferences。
    private func applyDirtyDrafts(
        pending: Set<AISettingsField>,
        snapshot: AISettingsDrafts,
        into ai: inout AIProviderPreferences
    ) {
        if pending.contains(.antigravityPath) { ai.antigravityPath = trimmedOptional(snapshot.antigravityPath) }
        if pending.contains(.antigravityModel) { ai.antigravityModel = trimmedOptional(snapshot.antigravityModel) }
        if pending.contains(.codexPath) { ai.codexPath = trimmedOptional(snapshot.codexPath) }
        if pending.contains(.codexModel) { ai.codexModel = trimmedOptional(snapshot.codexModel) }
        if pending.contains(.localBaseURL) {
            let trimmed = snapshot.localBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { ai.localBaseURL = trimmed }
        }
        if pending.contains(.localModel) {
            let trimmed = snapshot.localModel.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { ai.localModel = trimmed }
        }
        if pending.contains(.geminiFastModel) {
            let trimmed = snapshot.geminiFastModel.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { ai.geminiFastModel = trimmed }
        }
        if pending.contains(.geminiProModel) {
            let trimmed = snapshot.geminiProModel.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { ai.geminiProModel = trimmed }
        }
        if pending.contains(.geminiImageModel) {
            let trimmed = snapshot.geminiImageModel.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { ai.geminiImageModel = trimmed }
        }
    }

    /// 将可选草稿字符串裁剪首尾空白，若为空串则规约为 nil。
    private func trimmedOptional(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// 创建绑定至本地模型接口协议切换的双向绑定并自动清空旧模型列表。
    private var localProtocolBinding: Binding<LocalLLMProtocol> {
        Binding(
            get: { viewModel.preferences.ai.localProtocol },
            set: { value in
                commitDrafts()
                viewModel.setLocalProtocol(value)
                dirtyFields.remove(.localBaseURL)
                drafts.localBaseURL = viewModel.preferences.ai.localBaseURL
            }
        )
    }
}
