// 渲染原生 AI 模型设置页，支持四模式路由、订阅 CLI、本地模型、Keychain 密钥与连通性测试。
import SmartDesktopCore
import SmartDesktopLLM
import SwiftUI

/// 渲染 SmartDesktop AI 模型与四通道网关配置的原生 Liquid Glass 设置分页。
struct AISettingsView: View {
    let viewModel: SettingsViewModel
    @State private var apiKeyDraft: String = ""

    /// 纵向排布路由模式、订阅 CLI、本地模型、云端密钥与连通性检测五张设置卡片。
    var body: some View {
        VStack(alignment: .leading, spacing: AppConstants.settingsSectionSpacing) {
            routeModeCard
            cliProvidersCard
            localModelCard
            cloudGeminiCard
            healthStatusCard
        }
    }

    /// 渲染四模式智能路由选择器配置卡片。
    private var routeModeCard: some View {
        VStack(alignment: .leading, spacing: AppConstants.settingsRowSpacing) {
            Text(AppConstants.settingsAISectionRoute)
                .font(.headline)
            Picker(AppConstants.settingsAIRouteModeLabel, selection: routeModeBinding) {
                Text(AppConstants.settingsAIRouteHybrid).tag(LLMRouteMode.hybrid)
                Text(AppConstants.settingsAIRouteCLIOnly).tag(LLMRouteMode.cliOnly)
                Text(AppConstants.settingsAIRouteLocalOnly).tag(LLMRouteMode.localOnly)
                Text(AppConstants.settingsAIRouteCloudOnly).tag(LLMRouteMode.cloudOnly)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(SettingsGlassCardModifier())
    }

    /// 渲染首选订阅 CLI 选择、自动探测路径展示与自定义路径及模型覆盖卡片。
    private var cliProvidersCard: some View {
        VStack(alignment: .leading, spacing: AppConstants.settingsRowSpacing) {
            Text(AppConstants.settingsAISectionCLI)
                .font(.headline)
            Picker(AppConstants.settingsAIPrimaryCLILabel, selection: primaryCLIBinding) {
                Text(AppConstants.settingsAICLIAntigravity).tag(CLIProviderKind.antigravity)
                Text(AppConstants.settingsAICLICodex).tag(CLIProviderKind.codex)
            }
            CLIConfigBlockView(
                name: AppConstants.settingsAICLIAntigravity,
                detectedPath: viewModel.resolvedAntigravityPath,
                pathText: optionalAIBinding(\.antigravityPath),
                modelText: optionalAIBinding(\.antigravityModel)
            )
            Divider()
            CLIConfigBlockView(
                name: AppConstants.settingsAICLICodex,
                detectedPath: viewModel.resolvedCodexPath,
                pathText: optionalAIBinding(\.codexPath),
                modelText: optionalAIBinding(\.codexModel)
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(SettingsGlassCardModifier())
    }

    /// 渲染本地 Ollama 或 OpenAI 兼容端点配置与一键拉取已安装模型列表卡片。
    private var localModelCard: some View {
        VStack(alignment: .leading, spacing: AppConstants.settingsRowSpacing) {
            HStack {
                Text(AppConstants.settingsAISectionLocal)
                    .font(.headline)
                Spacer()
                Button(
                    viewModel.isLoadingLocalModels
                        ? AppConstants.settingsAIFetchingModelsButton
                        : AppConstants.settingsAIFetchModelsButton
                ) {
                    viewModel.fetchLocalModels()
                }
                .disabled(viewModel.isLoadingLocalModels)
                .controlSize(.small)
            }
            Picker(AppConstants.settingsAILocalProtocolLabel, selection: localProtocolBinding) {
                Text(AppConstants.settingsAILocalOllama).tag(LocalLLMProtocol.ollama)
                Text(AppConstants.settingsAILocalOpenAI).tag(LocalLLMProtocol.openAICompatible)
            }
            AILabeledTextField(
                label: AppConstants.settingsAILocalBaseURLLabel,
                placeholder: CoreConstants.aiDefaultOllamaBaseURL,
                text: requiredAIBinding(\.localBaseURL)
            )
            AILabeledTextField(
                label: AppConstants.settingsAILocalModelLabel,
                placeholder: CoreConstants.aiDefaultLocalModel,
                text: requiredAIBinding(\.localModel)
            )
            if !viewModel.availableLocalModels.isEmpty {
                localModelQuickPicker
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(SettingsGlassCardModifier())
    }

    /// 渲染基于 Keychain 隔离的 Google AI Studio API Key 录入与双档模型配置卡片。
    private var cloudGeminiCard: some View {
        VStack(alignment: .leading, spacing: AppConstants.settingsRowSpacing) {
            HStack {
                Text(AppConstants.settingsAISectionCloud)
                    .font(.headline)
                Spacer()
                AIKeychainStatusBadge(hasKey: viewModel.hasGeminiAPIKey)
            }
            HStack(spacing: AppConstants.settingsAISmallSpacing) {
                SecureField(AppConstants.settingsAIAPIKeyPlaceholder, text: $apiKeyDraft)
                    .textFieldStyle(.roundedBorder)
                Button(AppConstants.settingsAISaveKeyButton) {
                    if viewModel.saveGeminiAPIKey(apiKeyDraft) {
                        apiKeyDraft = ""
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if viewModel.hasGeminiAPIKey {
                    Button(AppConstants.settingsAIClearKeyButton, role: .destructive) {
                        viewModel.deleteGeminiAPIKey()
                        apiKeyDraft = ""
                    }
                    .controlSize(.small)
                }
            }
            AILabeledTextField(
                label: AppConstants.settingsAIGeminiFastLabel,
                placeholder: CoreConstants.aiDefaultGeminiFastModel,
                text: requiredAIBinding(\.geminiFastModel)
            )
            AILabeledTextField(
                label: AppConstants.settingsAIGeminiProLabel,
                placeholder: CoreConstants.aiDefaultGeminiProModel,
                text: requiredAIBinding(\.geminiProModel)
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(SettingsGlassCardModifier())
    }

    /// 渲染一键通道连通性测试按钮、实时各通道健康指示与操作反馈提示卡片。
    private var healthStatusCard: some View {
        VStack(alignment: .leading, spacing: AppConstants.settingsRowSpacing) {
            HStack {
                Text(AppConstants.settingsAISectionHealth)
                    .font(.headline)
                Spacer()
                Button(
                    viewModel.isCheckingHealth
                        ? AppConstants.settingsAITestingConnectionsButton
                        : AppConstants.settingsAITestConnectionsButton
                ) {
                    viewModel.runConnectionTests()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(viewModel.isCheckingHealth)
            }
            if let notice = viewModel.aiStatusNotice {
                Text(notice)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if viewModel.providerHealths.isEmpty {
                Text(AppConstants.settingsAIHealthHint)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(viewModel.providerHealths) { health in
                    AIProviderHealthRow(health: health)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(SettingsGlassCardModifier())
    }

    /// 渲染拉取到的本地已安装模型快速切换横向按钮栏。
    private var localModelQuickPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: AppConstants.settingsAISmallSpacing) {
                ForEach(viewModel.availableLocalModels, id: \.self) { model in
                    Button(model) {
                        viewModel.updateAIPreferences { $0.localModel = model }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
            }
        }
    }

    /// 创建绑定至 AI 路由模式偏好的双向绑定。
    private var routeModeBinding: Binding<LLMRouteMode> {
        Binding(
            get: { viewModel.preferences.ai.routeMode },
            set: { value in viewModel.updateAIPreferences { $0.routeMode = value } }
        )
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
