// 渲染原生 AI 模型设置页，包含 2x2 路由模式卡、实时健康卡、折叠 CLI、本地胶囊与钥匙串卡。
import SmartDesktopCore
import SmartDesktopLLM
import SwiftUI

/// 渲染 SmartDesktop AI 模型与四通道网关配置的原生 Apple System Settings 分页。
struct AISettingsView: View {
    let viewModel: SettingsViewModel
    @State private var apiKeyDraft: String = ""
    @State private var isCLIAdvancedExpanded: Bool = false

    private let routeColumns = [
        GridItem(.flexible(), spacing: SettingsMetrics.grid.gap),
        GridItem(.flexible(), spacing: SettingsMetrics.grid.gap),
    ]

    /// 纵向排布 2x2 智能路由、通道健康、订阅 CLI、本地模型、钥匙串云端 API 与本地偏好记忆六大分区。
    var body: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.section.gap) {
            routeModeSection
            channelHealthCard
            cliProvidersSection
            localModelSection
            cloudKeychainSection
            AIMemoryCardView(viewModel: viewModel)
        }
    }

    /// 渲染 2x2 交互式智能路由模式选择网格卡片组。
    private var routeModeSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSectionHeader(SettingsText.aiRoutes.section)
            LazyVGrid(columns: routeColumns, spacing: SettingsMetrics.grid.gap) {
                routeCard(
                    mode: .hybrid, title: SettingsText.aiRoutes.hybridT, desc: SettingsText.aiRoutes.hybridD,
                    symbol: "sparkles", gradient: SettingsColors.grads.ai
                )
                routeCard(
                    mode: .cliOnly, title: SettingsText.aiRoutes.cliT, desc: SettingsText.aiRoutes.cliD,
                    symbol: "terminal.fill", gradient: SettingsColors.grads.term
                )
                routeCard(
                    mode: .localOnly, title: SettingsText.aiRoutes.localT, desc: SettingsText.aiRoutes.localD,
                    symbol: "desktopcomputer", gradient: SettingsColors.grads.sensing
                )
                routeCard(
                    mode: .cloudOnly, title: SettingsText.aiRoutes.cloudT, desc: SettingsText.aiRoutes.cloudD,
                    symbol: "cloud.fill", gradient: SettingsColors.grads.appear
                )
            }
        }
    }

    /// 渲染包含实时活跃通道摘要、内嵌 ProgressView 检测按钮与四通道明细的健康状态卡。
    private var channelHealthCard: some View {
        let readyCount = viewModel.providerHealths.filter(\.isAvailable).count
        return SettingsGroupCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Circle()
                        .fill(healthDotColor(readyCount: readyCount))
                        .frame(width: SettingsMetrics.icons.dot, height: SettingsMetrics.icons.dot)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(activeRouteSummary)
                            .font(.system(size: SettingsMetrics.font.body, weight: .medium, design: .monospaced))
                            .lineLimit(1)
                        healthSubtitleText
                    }
                    Spacer(minLength: 8)
                    testConnectionButton
                }
                if !viewModel.providerHealths.isEmpty {
                    SettingsInsetDivider(hasIcon: false)
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(viewModel.providerHealths) { health in
                            providerHealthEntryView(for: health)
                        }
                    }
                }
            }
            .padding(.vertical, SettingsMetrics.cardPad.compactV)
            .padding(.horizontal, SettingsMetrics.cardPad.compactH)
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
                .foregroundStyle(.secondary)
        } else if let lastLatency = viewModel.diagnostics.llmRoutes.last?.durationMs {
            Text("最近调用耗时 \(lastLatency) ms")
                .font(.system(size: SettingsMetrics.font.mono, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        } else {
            Text(SettingsText.aiCopy.healthHint)
                .font(.system(size: SettingsMetrics.font.mono))
                .foregroundStyle(.secondary)
        }
    }

    /// 渲染含加载中 ProgressView 指示器的通道测试胶囊按钮。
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
        .buttonStyle(SettingsGlassPillButtonStyle(variant: .prominent))
        .disabled(viewModel.isCheckingHealth)
    }

    /// 渲染订阅 CLI 首选分段选择器、探测状态与默认收起的高级路径模型折叠卡片。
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
                    primaryCLIPickerRow
                    SettingsInsetDivider(hasIcon: false)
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

    /// 渲染首选订阅 CLI 分段选择器行。
    private var primaryCLIPickerRow: some View {
        HStack {
            Text(SettingsText.aiCopy.primaryCLI)
                .font(.system(size: SettingsMetrics.font.body, weight: .medium))
            Spacer()
            Picker("", selection: primaryCLIBinding) {
                Text(AppConstants.settingsAICLIAntigravity).tag(CLIProviderKind.antigravity)
                Text(AppConstants.settingsAICLICodex).tag(CLIProviderKind.codex)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 260)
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
        .font(.system(size: 12, weight: .medium))
    }

    /// 渲染本地离线模型协议切换、端点表单与流式高亮可选模型胶囊标签卡片。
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

    /// 渲染本地离线模型协议分段选择器行。
    private var localProtocolRow: some View {
        HStack {
            Text(SettingsText.aiCopy.proto)
                .font(.system(size: SettingsMetrics.font.body, weight: .medium))
            Spacer()
            Picker("", selection: localProtocolBinding) {
                Text(SettingsText.aiCopy.ollama).tag(LocalLLMProtocol.ollama)
                Text(SettingsText.aiCopy.openAI).tag(LocalLLMProtocol.openAICompatible)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 220)
        }
    }

    /// 渲染带暖琥珀钥匙方标、安全状态胶囊、掩码录入框与双档模型配置的钥匙串卡片。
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

    /// 渲染云端 API Key 掩码输入框及保存、清除操作按钮行。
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

    /// 构造单枚路由模式选择卡片并绑定即时提交偏好的点击事件。
    private func routeCard(
        mode: LLMRouteMode,
        title: String,
        desc: String,
        symbol: String,
        gradient: (UInt32, UInt32)
    ) -> some View {
        AIRouteModeCard(
            mode: mode,
            title: title,
            description: desc,
            symbol: symbol,
            gradient: SettingsBadgeGradient(gradient),
            isSelected: viewModel.preferences.ai.routeMode == mode
        ) {
            viewModel.updateAIPreferences { $0.routeMode = mode }
        }
    }

    /// 返回健康状态卡首行展示的当前生效路由与核心模型等宽摘要。
    private var activeRouteSummary: String {
        let ai = viewModel.preferences.ai
        switch ai.routeMode {
        case .hybrid:
            return "\(SettingsText.aiRoutes.hybridT) · \(ai.primaryCLI.rawValue) / \(ai.localModel)"
        case .cliOnly:
            return "\(SettingsText.aiRoutes.cliT) · \(ai.primaryCLI.rawValue)"
        case .localOnly:
            return "\(SettingsText.aiRoutes.localT) · \(ai.localModel)"
        case .cloudOnly:
            return "\(SettingsText.aiRoutes.cloudT) · \(ai.geminiFastModel)"
        }
    }

    /// 按探测结果数量返回健康状态卡左侧状态指示圆点颜色。
    private func healthDotColor(readyCount: Int) -> Color {
        if viewModel.providerHealths.isEmpty {
            return Color(rgbHex: SettingsColors.statusDot.gray)
        }
        return Color(rgbHex: readyCount > 0 ? SettingsColors.statusDot.green : SettingsColors.statusDot.amber)
    }

    /// 创建绑定至首选订阅 CLI 偏好的双向绑定。
    private var primaryCLIBinding: Binding<CLIProviderKind> {
        Binding(
            get: { viewModel.preferences.ai.primaryCLI },
            set: { value in viewModel.updateAIPreferences { $0.primaryCLI = value } }
        )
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
