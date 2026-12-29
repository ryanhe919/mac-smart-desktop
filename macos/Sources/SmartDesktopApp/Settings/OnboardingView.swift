// 渲染三步克制 macOS 原生首次启动引导向导视图并适配液态玻璃材质。
import SmartDesktopCore
import SmartDesktopLLM
import SwiftUI

/// 标识首次启动引导向导顺序展示的三个配置步骤。
public enum OnboardingStep: Int, CaseIterable, Identifiable, Sendable {
    case workspace = 0
    case ai = 1
    case privacy = 2

    /// 返回步骤对应的稳定唯一数值标识。
    public var id: Int {
        rawValue
    }

    /// 返回当前引导步骤的主标题文案。
    public var title: String {
        switch self {
        case .workspace:
            AppConstants.onboardingStepWorkspaceTitle
        case .ai:
            AppConstants.onboardingStepAITitle
        case .privacy:
            AppConstants.onboardingStepPrivacyTitle
        }
    }

    /// 返回当前引导步骤的说明副标题文案。
    public var subtitle: String {
        switch self {
        case .workspace:
            AppConstants.onboardingStepWorkspaceSubtitle
        case .ai:
            AppConstants.onboardingStepAISubtitle
        case .privacy:
            AppConstants.onboardingStepPrivacySubtitle
        }
    }
}

/// 渲染包含工作区目录、AI 通道探测与隐私开关的三步原生液态玻璃引导界面。
struct OnboardingView: View {
    let viewModel: OnboardingViewModel

    /// 纵向排布步骤指示头部、当前步骤配置卡片与底部导航操作栏。
    var body: some View {
        VStack(alignment: .leading, spacing: AppConstants.settingsSectionSpacing) {
            stepHeader
            ScrollView {
                stepContent
            }
            footerBar
        }
        .padding(AppConstants.settingsContentPadding)
        .frame(
            width: AppConstants.onboardingWindowWidth,
            height: AppConstants.onboardingWindowHeight,
            alignment: .topLeading
        )
        .background(.ultraThinMaterial)
        .onAppear {
            viewModel.refreshDetectedCLIPaths()
        }
    }

    /// 渲染顶部步骤进度圆点、当前步骤主标题与副标题说明。
    private var stepHeader: some View {
        VStack(alignment: .leading, spacing: AppConstants.settingsRowSpacing / 2) {
            HStack(spacing: AppConstants.settingsAISmallSpacing) {
                ForEach(OnboardingStep.allCases) { step in
                    Circle()
                        .fill(
                            step == viewModel.currentStep
                                ? Color.accentColor
                                : Color.secondary.opacity(AppConstants.onboardingInactiveStepOpacity)
                        )
                        .frame(width: AppConstants.onboardingStepDotSize, height: AppConstants.onboardingStepDotSize)
                }
                Spacer()
                Text("\(viewModel.currentStep.rawValue + 1) / \(OnboardingStep.allCases.count)")
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            Text(viewModel.currentStep.title)
                .font(.title2.weight(.semibold))
            Text(viewModel.currentStep.subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    /// 按当前激活步骤切换渲染对应的玻璃卡片内容。
    @ViewBuilder
    private var stepContent: some View {
        switch viewModel.currentStep {
        case .workspace:
            workspaceStepContent
        case .ai:
            aiStepContent
        case .privacy:
            privacyStepContent
        }
    }

    /// 渲染第一步工作区目录授权与默认代码编辑器配置卡片组。
    private var workspaceStepContent: some View {
        VStack(alignment: .leading, spacing: AppConstants.settingsSectionSpacing) {
            VStack(alignment: .leading, spacing: AppConstants.settingsRowSpacing) {
                HStack {
                    Text(AppConstants.settingsSectionWorkspace)
                        .font(.headline)
                    Spacer()
                    Button(AppConstants.settingsWorkspaceAddButton) {
                        viewModel.onPickWorkspaceDirectories?()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                if viewModel.preferences.workspaceRoots.isEmpty {
                    Text(AppConstants.settingsWorkspaceEmptyHint)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(viewModel.preferences.workspaceRoots, id: \.self) { path in
                        workspaceRow(path: path)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(SettingsGlassCardModifier())

            VStack(alignment: .leading, spacing: AppConstants.settingsRowSpacing) {
                Picker(AppConstants.settingsSectionEditor, selection: editorBinding) {
                    ForEach(AppConstants.settingsEditorOptions, id: \.id) { option in
                        Text(option.label).tag(option.id)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(SettingsGlassCardModifier())
        }
    }

    /// 渲染第二步本机订阅 CLI 路径探测结果与实时通道一键检测卡片。
    private var aiStepContent: some View {
        VStack(alignment: .leading, spacing: AppConstants.settingsSectionSpacing) {
            VStack(alignment: .leading, spacing: AppConstants.settingsRowSpacing) {
                HStack {
                    Text(AppConstants.settingsAISectionHealth)
                        .font(.headline)
                    Spacer()
                    Button(
                        viewModel.isCheckingHealth
                            ? AppConstants.onboardingCheckingAIButton
                            : AppConstants.onboardingCheckAIButton
                    ) {
                        viewModel.runConnectionTests()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(viewModel.isCheckingHealth)
                }
                detectedCLIRow(name: AppConstants.settingsAICLIAntigravity, path: viewModel.resolvedAntigravityPath)
                detectedCLIRow(name: AppConstants.settingsAICLICodex, path: viewModel.resolvedCodexPath)
                if !viewModel.providerHealths.isEmpty {
                    Divider()
                    ForEach(viewModel.providerHealths) { health in
                        AIProviderHealthRow(health: health)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(SettingsGlassCardModifier())
        }
    }

    /// 渲染第三步权限与隐私边界说明及按需勾选的采集器开关卡片。
    private var privacyStepContent: some View {
        VStack(alignment: .leading, spacing: AppConstants.settingsSectionSpacing) {
            VStack(alignment: .leading, spacing: AppConstants.settingsRowSpacing) {
                Text(AppConstants.settingsSectionCollectors)
                    .font(.headline)
                Toggle(AppConstants.settingsToggleDevPorts, isOn: collectorBinding(\.enableDevPorts))
                Toggle(AppConstants.settingsToggleInbox, isOn: collectorBinding(\.enableInbox))
                Toggle(AppConstants.settingsToggleITerm2, isOn: collectorBinding(\.enableITerm2))
                Toggle(AppConstants.settingsToggleChrome, isOn: collectorBinding(\.enableChrome))
                Divider()
                Text(AppConstants.onboardingPrivacyNote)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(SettingsGlassCardModifier())
        }
    }

    /// 渲染底部上一步、下一步与最终完成主行动按钮栏。
    private var footerBar: some View {
        HStack {
            if viewModel.currentStep != .workspace {
                Button(AppConstants.onboardingBackButton) {
                    viewModel.goBack()
                }
            }
            Spacer()
            if viewModel.currentStep == .privacy {
                Button(AppConstants.onboardingFinishButton) {
                    viewModel.completeOnboarding()
                }
                .buttonStyle(.borderedProminent)
            } else {
                Button(AppConstants.onboardingNextButton) {
                    viewModel.goNext()
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    /// 渲染单条已添加工作区绝对路径与移除图标按钮。
    private func workspaceRow(path: String) -> some View {
        HStack(spacing: AppConstants.settingsRowSpacing) {
            Text(path)
                .font(.system(.footnote, design: .monospaced))
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
            Button {
                viewModel.removeWorkspacePath(path)
            } label: {
                Image(systemName: AppConstants.settingsWorkspaceRemoveSymbol)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
    }

    /// 渲染单条本机 CLI 工具自动探测就绪路径状态行。
    private func detectedCLIRow(name: String, path: String?) -> some View {
        HStack {
            Text(name)
                .font(.callout)
            Spacer()
            Text(path.map { "\(AppConstants.settingsAIDetectedPrefix)\($0)" } ?? AppConstants.settingsAIDetectedMissing)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(path == nil ? Color.secondary : Color.green)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    /// 创建绑定至默认编辑器选择器的双向绑定。
    private var editorBinding: Binding<String> {
        Binding(
            get: { viewModel.preferences.preferredEditorId ?? AppConstants.settingsEditorAutoTag },
            set: { viewModel.setPreferredEditorTag($0) }
        )
    }

    /// 为指定采集器开关属性键路径创建向导内局部双向绑定。
    private func collectorBinding(_ keyPath: WritableKeyPath<UserPreferences, Bool>) -> Binding<Bool> {
        Binding(
            get: { viewModel.preferences[keyPath: keyPath] },
            set: { viewModel.setCollectorFlag(keyPath, enabled: $0) }
        )
    }
}
