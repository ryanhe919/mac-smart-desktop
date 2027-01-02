// 渲染原生 AI 模型设置页主框架、2x2 通道单选卡与实时健康 Hero 卡。
import SmartDesktopCore
import SmartDesktopLLM
import SwiftUI

/// 渲染 SmartDesktop 固定单选 AI 通道与四类提供者配置的 OhMyMac 风格设置分页。
struct AISettingsView: View {
    let viewModel: SettingsViewModel
    @State var drafts: AISettingsDrafts
    @State var dirtyFields: Set<AISettingsField> = []
    @State var apiKeyDraft: String = ""
    @State var isCLIAdvancedExpanded: Bool = false
    @State var isConfirmingDeleteAPIKey: Bool = false
    @FocusState var focusedField: AISettingsField?

    private let providerColumns = [
        GridItem(.flexible(), spacing: SettingsMetrics.grid.gap),
        GridItem(.flexible(), spacing: SettingsMetrics.grid.gap),
    ]

    /// 使用设置视图模型初始化 AI 分页及其与当前偏好对齐的本地输入草稿。
    init(viewModel: SettingsViewModel) {
        self.viewModel = viewModel
        _drafts = State(initialValue: AISettingsDrafts(from: viewModel.preferences.ai))
    }

    /// 纵向排布 2x2 固定通道单选、通道健康 Hero、订阅 CLI、本地模型、钥匙串与偏好记忆六大分区。
    var body: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.section.gap) {
            providerChoiceSection
            channelHealthCard
            cliProvidersSection
            localModelSection
            cloudKeychainSection
            AIMemoryCardView(viewModel: viewModel)
        }
        .onChange(of: focusedField) { previous, _ in
            if previous != nil, previous != .apiKey {
                commitDrafts()
            }
        }
        .onChange(of: viewModel.preferences.ai) { _, updatedAI in
            drafts.syncCleanFields(from: updatedAI, dirtyFields: dirtyFields)
        }
        .onDisappear {
            commitDrafts()
        }
        .alert(SettingsText.aiDeleteKeyAlertTitle, isPresented: $isConfirmingDeleteAPIKey) {
            Button(SettingsText.cancelButton, role: .cancel) {}
            Button(SettingsText.aiCopy.clear, role: .destructive) {
                viewModel.deleteGeminiAPIKey()
                apiKeyDraft = ""
            }
        } message: {
            Text(SettingsText.aiDeleteKeyAlertMessage)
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

    /// 渲染包含 44pt 玻璃图标瓦片、选中通道摘要与四通道明细的 GlassSurfaceCard 健康卡。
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
                    commitDrafts()
                    viewModel.fetchLocalModels()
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
            commitDrafts()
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
        case .antigravity: LLMConstants.providerIdAntigravity
        case .codex: LLMConstants.providerIdCodex
        case .local: LLMConstants.providerIdLocal
        case .gemini: LLMConstants.providerIdGemini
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
}
