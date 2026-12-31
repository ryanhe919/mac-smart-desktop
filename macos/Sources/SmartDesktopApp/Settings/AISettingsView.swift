// 渲染原生 AI 模型设置页，包含 2x2 通道单选卡、实时健康 Hero 卡、CLI、本地模型分段栏与钥匙串卡。
import SmartDesktopCore
import SmartDesktopLLM
import SwiftUI

/// 渲染 SmartDesktop 固定单选 AI 通道与四类提供者配置的 OhMyMac 风格设置分页。
struct AISettingsView: View {
    let viewModel: SettingsViewModel
    @State private var apiKeyDraft: String = ""
    @State private var isCLIAdvancedExpanded: Bool = false

    private let providerColumns = [
        GridItem(.flexible(), spacing: SettingsMetrics.grid.gap),
        GridItem(.flexible(), spacing: SettingsMetrics.grid.gap),
    ]

    /// 纵向排布 2x2 固定通道单选、通道健康 Hero、订阅 CLI、本地模型、钥匙串云端 API 与本地偏好记忆六大分区。
    var body: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.section.gap) {
            providerChoiceSection
            channelHealthCard
            cliProvidersSection
            localModelSection
            cloudKeychainSection
            AIMemoryCardView(viewModel: viewModel)
        }
    }

    /// 渲染 2x2 固定 AI 通道单选网格卡片组。
    private var providerChoiceSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSectionHeader(SettingsText.aiProviders.section)
            LazyVGrid(columns: providerColumns, spacing: SettingsMetrics.grid.gap) {
                providerCard(
                    choice: .antigravity, title: SettingsText.aiProviders.agyT, desc: SettingsText.aiProviders.agyD,
                    symbol: "sparkles", gradient: SettingsColors.grads.ai
                )
                providerCard(
                    choice: .codex, title: SettingsText.aiProviders.codexT, desc: SettingsText.aiProviders.codexD,
                    symbol: "terminal.fill", gradient: SettingsColors.grads.term
                )
                providerCard(
                    choice: .local, title: SettingsText.aiProviders.localT, desc: SettingsText.aiProviders.localD,
                    symbol: "desktopcomputer", gradient: SettingsColors.grads.sensing
                )
                providerCard(
                    choice: .gemini, title: SettingsText.aiProviders.geminiT, desc: SettingsText.aiProviders.geminiD,
                    symbol: "cloud.fill", gradient: SettingsColors.grads.appear
                )
            }
        }
    }

    /// 渲染包含 44pt 紫罗兰玻璃图标瓦片、选中通道摘要与四通道明细的 GlassSurfaceCard 健康卡。
    private var channelHealthCard: some View {
        let selectedHealth = selectedProviderHealth
        let cardTint = healthTintColor(selectedHealth: selectedHealth)
        return SettingsGlassSurfaceCard(
            padding: SettingsMetrics.cardPad.hero,
            cornerRadius: SettingsMetrics.glassSurfaceHeroRadius,
            tint: cardTint
        ) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    SettingsHeroIconTile(symbol: "sparkles", tint: cardTint)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 7) {
                            Circle()
                                .fill(healthDotColor(selectedHealth: selectedHealth))
                                .frame(width: SettingsMetrics.icons.dot, height: SettingsMetrics.icons.dot)
                            Text(activeProviderSummary)
                                .font(.system(size: SettingsMetrics.font.body, weight: .semibold, design: .monospaced))
                                .foregroundStyle(SettingsTheme.ink)
                                .lineLimit(1)
                        }
                        healthSubtitleText
                    }
                    Spacer(minLength: 8)
                    testConnectionButton
                }
                if !viewModel.providerHealths.isEmpty {
                    Rectangle()
                        .fill(SettingsTheme.line)
                        .frame(height: SettingsMetrics.divider.thickness)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(viewModel.providerHealths) { health in
                            providerHealthEntryView(for: health)
                        }
                    }
                }
            }
        }
    }

    /// 渲染单条通道健康行，本地模型待配置时附带一键拉取模型按钮与就地切换胶囊栏。
    @ViewBuilder
    private func providerHealthEntryView(for health: ProviderHealth) -> some View {
        if health.id == LLMConstants.providerIdLocal, health.status == .misconfigured {
            VStack(alignment: .leading, spacing: AppConstants.settingsAISmallSpacing) {
                AIProviderHealthRow(
                    health: health,
                    actionTitle: viewModel.isLoadingLocalModels
                        ? SettingsText.aiCopy.fetching
                        : SettingsText.aiCopy.fetch,
                    isActionLoading: viewModel.isLoadingLocalModels
                ) {
                    viewModel.fetchLocalModels()
                }
                if !viewModel.availableLocalModels.isEmpty {
                    LocalModelCapsulePicker(
                        models: viewModel.availableLocalModels,
                        selectedModel: viewModel.preferences.ai.localModel
                    ) { model in
                        viewModel.updateAIPreferences { $0.localModel = model }
                    }
                    .padding(.leading, AppConstants.settingsAIHealthDotSize + AppConstants.settingsRowSpacing)
                }
            }
        } else {
            AIProviderHealthRow(health: health)
        }
    }

    /// 渲染健康状态卡的操作反馈提示、最近调用延迟或默认引导副标题文本。
    @ViewBuilder
    private var healthSubtitleText: some View {
        if let notice = viewModel.aiStatusNotice {
            Text(notice)
                .font(.system(size: SettingsMetrics.font.mono))
                .foregroundStyle(SettingsTheme.detail)
        } else if let lastLatency = viewModel.diagnostics.llmRoutes.last?.durationMs {
            Text("最近调用耗时 \(lastLatency) ms")
                .font(.system(size: SettingsMetrics.font.mono, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(SettingsTheme.detail)
        } else {
            Text(SettingsText.aiCopy.healthHint)
                .font(.system(size: SettingsMetrics.font.mono))
                .foregroundStyle(SettingsTheme.detail)
        }
    }

    /// 渲染含加载中 ProgressView 指示器的通道测试次级胶囊按钮。
    private var testConnectionButton: some View {
        Button {
            viewModel.runConnectionTests()
        } label: {
            HStack(spacing: 6) {
                if viewModel.isCheckingHealth {
                    ProgressView().controlSize(.small)
                }
                Text(viewModel.isCheckingHealth ? SettingsText.aiCopy.testing : SettingsText.aiCopy.test)
            }
        }
        .buttonStyle(SettingsGlassPillButtonStyle(variant: .secondary))
        .disabled(viewModel.isCheckingHealth)
    }

    /// 渲染订阅 CLI 自动探测状态与默认收起的高级路径模型覆写折叠卡片。
    private var cliProvidersSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSectionHeader(SettingsText.aiCopy.cliSec) {
                Button(SettingsText.aiCopy.redetect) {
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

    /// 渲染默认折叠的高级 CLI 自定义路径与模型覆写区域。
    private var cliAdvancedDisclosure: some View {
        DisclosureGroup(SettingsText.aiCopy.advCLI, isExpanded: $isCLIAdvancedExpanded) {
            VStack(alignment: .leading, spacing: 10) {
                CLIAdvancedFieldsBlock(
                    name: AppConstants.settingsAICLIAntigravity,
                    pathText: optionalAIBinding(\.antigravityPath),
                    modelText: optionalAIBinding(\.antigravityModel)
                )
                CLIAdvancedFieldsBlock(
                    name: AppConstants.settingsAICLICodex,
                    pathText: optionalAIBinding(\.codexPath),
                    modelText: optionalAIBinding(\.codexModel)
                )
            }
            .padding(.top, 8)
        }
        .font(.system(size: SettingsMetrics.font.sub, weight: .medium))
        .foregroundStyle(SettingsTheme.ink)
    }

    /// 渲染本地离线模型玻璃分段协议切换、端点表单与流式高亮可选模型胶囊标签卡片。
    private var localModelSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSectionHeader(SettingsText.aiCopy.localSec) {
                fetchLocalModelsButton
            }
            SettingsGroupCard {
                VStack(alignment: .leading, spacing: 10) {
                    localProtocolRow
                    AILabeledTextField(
                        label: SettingsText.aiCopy.endpoint,
                        placeholder: CoreConstants.aiDefaultOllamaBaseURL,
                        text: requiredAIBinding(\.localBaseURL)
                    )
                    AILabeledTextField(
                        label: SettingsText.aiCopy.model,
                        placeholder: CoreConstants.aiDefaultLocalModel,
                        text: requiredAIBinding(\.localModel)
                    )
                    if !viewModel.availableLocalModels.isEmpty {
                        LocalModelCapsulePicker(
                            models: viewModel.availableLocalModels,
                            selectedModel: viewModel.preferences.ai.localModel
                        ) { model in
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

    /// 渲染使用 SettingsGlassSegmentedBar 的本地离线模型接口协议切换行。
    private var localProtocolRow: some View {
        HStack {
            Text(SettingsText.aiCopy.proto)
                .font(.system(size: SettingsMetrics.font.body, weight: .medium))
                .foregroundStyle(SettingsTheme.ink)
            Spacer()
            SettingsGlassSegmentedBar(
                selection: localProtocolBinding,
                options: LocalLLMProtocol.allCases,
                title: { protocolTitle(for: $0) },
                icon: { protocolSymbol(for: $0) }
            )
        }
    }

    /// 返回指定本地模型接口协议对应的展示标题。
    private func protocolTitle(for proto: LocalLLMProtocol) -> String {
        switch proto {
        case .ollama: SettingsText.aiCopy.ollama
        case .openAICompatible: SettingsText.aiCopy.openAI
        }
    }

    /// 返回指定本地模型接口协议对应的 SF Symbol 图标名。
    private func protocolSymbol(for proto: LocalLLMProtocol) -> String {
        switch proto {
        case .ollama: SettingsText.localProtocolSymbols.ollama
        case .openAICompatible: SettingsText.localProtocolSymbols.openAI
        }
    }

    /// 渲染带暖琥珀钥匙方标、安全状态胶囊、掩码录入框与多档模型配置的钥匙串卡片。
    private var cloudKeychainSection: some View {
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
                    AILabeledTextField(
                        label: SettingsText.aiCopy.fast,
                        placeholder: CoreConstants.aiDefaultGeminiFastModel,
                        text: requiredAIBinding(\.geminiFastModel)
                    )
                    AILabeledTextField(
                        label: SettingsText.aiCopy.pro,
                        placeholder: CoreConstants.aiDefaultGeminiProModel,
                        text: requiredAIBinding(\.geminiProModel)
                    )
                    AILabeledTextField(
                        label: WallpaperSettingsText.geminiImageModelLabel,
                        placeholder: CoreConstants.aiDefaultGeminiImageModel,
                        text: requiredAIBinding(\.geminiImageModel)
                    )
                }
                .padding(.vertical, SettingsMetrics.cardPad.compactV)
                .padding(.horizontal, SettingsMetrics.cardPad.compactH)
            }
        }
    }

    /// 渲染云端 API Key 掩码输入框及蓝宝石保存、珊瑚红清除胶囊按钮行。
    private var apiKeyInputRow: some View {
        HStack(spacing: AppConstants.settingsAISmallSpacing) {
            SecureField(SettingsText.aiCopy.keyHint, text: $apiKeyDraft)
                .textFieldStyle(.roundedBorder)
            Button(SettingsText.aiCopy.save) {
                if viewModel.saveGeminiAPIKey(apiKeyDraft) {
                    apiKeyDraft = ""
                }
            }
            .buttonStyle(SettingsGlassPillButtonStyle(variant: .prominent))
            .disabled(apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            if viewModel.hasGeminiAPIKey {
                Button(SettingsText.aiCopy.clear) {
                    viewModel.deleteGeminiAPIKey()
                    apiKeyDraft = ""
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactDestructive))
            }
        }
    }

    /// 构造单枚固定 AI 通道单选卡片并绑定即时提交偏好的点击事件。
    private func providerCard(
        choice: AIProviderChoice,
        title: String,
        desc: String,
        symbol: String,
        gradient: (UInt32, UInt32)
    ) -> some View {
        AIProviderChoiceCard(
            choice: choice,
            title: title,
            description: desc,
            symbol: symbol,
            gradient: SettingsBadgeGradient(gradient),
            isSelected: viewModel.preferences.ai.selectedProvider == choice
        ) {
            viewModel.updateAIPreferences { $0.selectedProvider = choice }
        }
    }

    /// 返回健康状态卡首行展示的当前固定选中通道与模型等宽摘要。
    private var activeProviderSummary: String {
        let ai = viewModel.preferences.ai
        switch ai.selectedProvider {
        case .antigravity:
            let model = ai.antigravityModel ?? LLMConstants.antigravityDefaultModelLabel
            return "\(SettingsText.aiProviders.agyT) · \(model)"
        case .codex:
            let model = ai.codexModel ?? LLMConstants.codexDefaultModelLabel
            return "\(SettingsText.aiProviders.codexT) · \(model)"
        case .local:
            return "\(SettingsText.aiProviders.localT) · \(ai.localModel)"
        case .gemini:
            return "\(SettingsText.aiProviders.geminiT) · \(ai.geminiFastModel)"
        }
    }

    /// 匹配当前固定单选通道对应的实时健康探测记录。
    private var selectedProviderHealth: ProviderHealth? {
        let targetId: String = switch viewModel.preferences.ai.selectedProvider {
        case .antigravity:
            LLMConstants.providerIdAntigravity
        case .codex:
            LLMConstants.providerIdCodex
        case .local:
            LLMConstants.providerIdLocal
        case .gemini:
            LLMConstants.providerIdGemini
        }
        return viewModel.providerHealths.first { $0.id == targetId }
    }

    /// 按当前通道健康状态返回 Hero 卡片微染语义色。
    private func healthTintColor(selectedHealth: ProviderHealth?) -> Color {
        guard let selectedHealth else {
            return SettingsTheme.caskViolet
        }
        return selectedHealth.isAvailable ? SettingsTheme.safeEmerald : SettingsTheme.brewAmber
    }

    /// 按当前固定选中通道的实时探测结果返回健康状态卡状态指示圆点颜色。
    private func healthDotColor(selectedHealth: ProviderHealth?) -> Color {
        guard let selectedHealth else {
            return SettingsTheme.detail
        }
        return selectedHealth.isAvailable ? SettingsTheme.safeEmerald : SettingsTheme.brewAmber
    }

    /// 创建绑定至本地模型接口协议偏好的双向绑定。
    private var localProtocolBinding: Binding<LocalLLMProtocol> {
        Binding(
            get: { viewModel.preferences.ai.localProtocol },
            set: { value in viewModel.updateAIPreferences { $0.localProtocol = value } }
        )
    }

    /// 为非空字符串型 AI 偏好字段创建即时提交的双向绑定。
    private func requiredAIBinding(_ keyPath: WritableKeyPath<AIProviderPreferences, String>) -> Binding<String> {
        Binding(
            get: { viewModel.preferences.ai[keyPath: keyPath] },
            set: { value in viewModel.updateAIPreferences { $0[keyPath: keyPath] = value } }
        )
    }

    /// 为可选字符串型 AI 偏好字段创建将空白自动规约为空值的双向绑定。
    private func optionalAIBinding(_ keyPath: WritableKeyPath<AIProviderPreferences, String?>) -> Binding<String> {
        Binding(
            get: { viewModel.preferences.ai[keyPath: keyPath] ?? "" },
            set: { raw in
                let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                viewModel.updateAIPreferences { $0[keyPath: keyPath] = trimmed.isEmpty ? nil : trimmed }
            }
        )
    }
}
