// 渲染对齐 OhMyMac macSheetSurface 的三步原生首次启动引导向导视图。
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

    /// 返回当前引导步骤对应的 Hero 图标符号名称。
    var sfSymbol: String {
        switch self {
        case .workspace:
            SettingsText.onboardingStepSymbols.workspace
        case .ai:
            SettingsText.onboardingStepSymbols.ai
        case .privacy:
            SettingsText.onboardingStepSymbols.privacy
        }
    }

    /// 返回当前引导步骤对应的语义强调微染色。
    var tintColor: Color {
        switch self {
        case .workspace:
            SettingsTheme.accentBlue
        case .ai:
            SettingsTheme.caskViolet
        case .privacy:
            SettingsTheme.safeEmerald
        }
    }
}

/// 渲染采用 macSheetSurface 26pt 容器、玻璃气泡 Hero 徽章与 MacGroup 卡片的三步引导界面。
struct OnboardingView: View {
    let viewModel: OnboardingViewModel

    @Environment(\.accessibilityReduceTransparency) private var systemReducedTransparency
    @Environment(\.accessibilityReduceMotion) private var systemReducedMotion

    /// 排布 26pt 大圆角引导壳、胶囊步骤指示条、步骤 Hero 头部、MacGroup 内容区与胶囊底栏。
    var body: some View {
        let shellShape = RoundedRectangle(cornerRadius: SettingsMetrics.onboardingCornerRadius, style: .continuous)
        VStack(alignment: .leading, spacing: SettingsMetrics.section.gap) {
            stepHeader
            ScrollView {
                stepContent
                    .padding(.vertical, 2)
            }
            .settingsSoftScrollEdge()
            footerSection
        }
        .padding(SettingsMetrics.onboardingOuterPadding)
        .font(.system(size: SettingsMetrics.font.body))
        .foregroundStyle(SettingsTheme.ink)
        .frame(
            width: AppConstants.onboardingWindowWidth,
            height: AppConstants.onboardingWindowHeight,
            alignment: .topLeading
        )
        .background(SettingsTheme.panel, in: shellShape)
        .environment(\.sdReducedTransparency, systemReducedTransparency)
        .environment(\.sdReducedMotion, systemReducedMotion)
        .onAppear {
            viewModel.refreshDetectedCLIPaths()
        }
    }

    /// 渲染顶部拉长胶囊步骤指示条、步数等宽胶囊与 44pt 微染玻璃气泡 Hero 头部。
    private var stepHeader: some View {
        VStack(alignment: .leading, spacing: 14) {
            stepIndicatorRow
            HStack(alignment: .center, spacing: 12) {
                SettingsHeroIconTile(
                    symbol: viewModel.currentStep.sfSymbol,
                    tint: viewModel.currentStep.tintColor
                )
                VStack(alignment: .leading, spacing: 3) {
                    Text(viewModel.currentStep.title)
                        .font(.system(size: SettingsMetrics.onboardingTitleSize, weight: .semibold))
                        .foregroundStyle(SettingsTheme.ink)
                    Text(viewModel.currentStep.subtitle)
                        .font(.system(size: SettingsMetrics.onboardingSubtitleSize))
                        .foregroundStyle(SettingsTheme.detail)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    /// 渲染左侧 3 枚动态步骤胶囊点与右侧等宽步数微胶囊。
    private var stepIndicatorRow: some View {
        HStack(spacing: AppConstants.settingsAISmallSpacing) {
            ForEach(OnboardingStep.allCases) { step in
                let isCurrent = step == viewModel.currentStep
                let isCompleted = step.rawValue < viewModel.currentStep.rawValue
                Capsule()
                    .fill(stepIndicatorColor(isCurrent: isCurrent, isCompleted: isCompleted))
                    .frame(
                        width: isCurrent
                            ? SettingsMetrics.onboardingActivePillWidth
                            : SettingsMetrics.onboardingStepDotSize,
                        height: SettingsMetrics.onboardingStepDotSize
                    )
                    .animation(
                        systemReducedMotion
                            ? .linear(duration: SettingsMetrics.timing.fade)
                            : .snappy(
                                duration: SettingsMetrics.snappyDuration,
                                extraBounce: SettingsMetrics.snappyExtraBounce
                            ),
                        value: viewModel.currentStep
                    )
            }
            Spacer()
            Text("\(viewModel.currentStep.rawValue + 1) / \(OnboardingStep.allCases.count)")
                .font(.system(size: SettingsMetrics.font.mono, weight: .medium, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(SettingsTheme.detail)
                .padding(.horizontal, SettingsMetrics.pill.hPad)
                .frame(height: SettingsMetrics.pill.h)
                .background(SettingsTheme.soft, in: Capsule())
                .overlay(Capsule().strokeBorder(SettingsTheme.edge, lineWidth: 0.5))
        }
    }

    /// 返回当前步骤指示胶囊在激活、已完成与未到达三态下的语义填充色。
    private func stepIndicatorColor(isCurrent: Bool, isCompleted: Bool) -> Color {
        if isCurrent {
            return SettingsTheme.accentBlue
        }
        if isCompleted {
            return SettingsTheme.safeEmerald
        }
        return SettingsTheme.line
    }

    /// 按当前激活步骤切换渲染对应的 MacGroup 双镜面卡片内容。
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

    /// 渲染第一步工作区目录授权与默认代码编辑器 MacGroup 配置卡片组。
    private var workspaceStepContent: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.section.gap) {
            SettingsGroupCard {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text(AppConstants.settingsSectionWorkspace)
                            .font(.system(size: SettingsMetrics.sectionTitleSize, weight: .semibold))
                            .foregroundStyle(SettingsTheme.ink)
                        Spacer()
                        Button(AppConstants.settingsWorkspaceAddButton) {
                            viewModel.onPickWorkspaceDirectories?()
                        }
                        .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactProminent))
                    }
                    .padding(.horizontal, SettingsMetrics.row.hPad)
                    .padding(.vertical, SettingsMetrics.cardPad.compactV)
                    SettingsInsetDivider(hasIcon: false)
                    workspaceListContent
                }
            }

            SettingsGroupCard {
                HStack(spacing: SettingsMetrics.row.iconGap) {
                    Text(AppConstants.settingsSectionEditor)
                        .font(.system(size: SettingsMetrics.font.body, weight: .medium))
                        .foregroundStyle(SettingsTheme.ink)
                    Spacer()
                    Picker(AppConstants.settingsSectionEditor, selection: editorBinding) {
                        ForEach(AppConstants.settingsEditorOptions, id: \.id) { option in
                            Text(option.label).tag(option.id)
                        }
                    }
                    .labelsHidden()
                    .frame(width: SettingsMetrics.ctrl.editorW)
                }
                .padding(.horizontal, SettingsMetrics.row.hPad)
                .padding(.vertical, SettingsMetrics.cardPad.compactV)
            }
        }
    }

    /// 渲染已授权工作区列表或空态提示行。
    @ViewBuilder
    private var workspaceListContent: some View {
        if viewModel.preferences.workspaceRoots.isEmpty {
            Text(AppConstants.settingsWorkspaceEmptyHint)
                .font(.system(size: SettingsMetrics.font.sub))
                .foregroundStyle(SettingsTheme.detail)
                .padding(.horizontal, SettingsMetrics.row.hPad)
                .padding(.vertical, SettingsMetrics.cardPad.compactV)
        } else {
            ForEach(Array(viewModel.preferences.workspaceRoots.enumerated()), id: \.element) { idx, path in
                if idx > 0 {
                    SettingsInsetDivider(hasIcon: false)
                }
                workspaceRow(path: path)
            }
        }
    }

    /// 渲染第二步本机订阅 CLI 路径探测结果与实时通道一键检测 MacGroup 卡片。
    private var aiStepContent: some View {
        SettingsGroupCard {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(AppConstants.settingsAISectionHealth)
                        .font(.system(size: SettingsMetrics.sectionTitleSize, weight: .semibold))
                        .foregroundStyle(SettingsTheme.ink)
                    Spacer()
                    Button(
                        viewModel.isCheckingHealth
                            ? AppConstants.onboardingCheckingAIButton
                            : AppConstants.onboardingCheckAIButton
                    ) {
                        viewModel.runConnectionTests()
                    }
                    .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
                    .disabled(viewModel.isCheckingHealth)
                }
                .padding(.horizontal, SettingsMetrics.row.hPad)
                .padding(.vertical, SettingsMetrics.cardPad.compactV)
                SettingsInsetDivider(hasIcon: false)
                VStack(alignment: .leading, spacing: 10) {
                    detectedCLIRow(name: AppConstants.settingsAICLIAntigravity, path: viewModel.resolvedAntigravityPath)
                    detectedCLIRow(name: AppConstants.settingsAICLICodex, path: viewModel.resolvedCodexPath)
                    if !viewModel.providerHealths.isEmpty {
                        SettingsInsetDivider(hasIcon: false)
                        ForEach(viewModel.providerHealths) { health in
                            AIProviderHealthRow(health: health)
                        }
                    }
                }
                .padding(.horizontal, SettingsMetrics.row.hPad)
                .padding(.vertical, SettingsMetrics.cardPad.compactV)
            }
        }
    }

    /// 渲染第三步权限与隐私边界说明及按需勾选的采集器开关 MacGroup 卡片。
    private var privacyStepContent: some View {
        SettingsGroupCard {
            VStack(alignment: .leading, spacing: 0) {
                Text(AppConstants.settingsSectionCollectors)
                    .font(.system(size: SettingsMetrics.sectionTitleSize, weight: .semibold))
                    .foregroundStyle(SettingsTheme.ink)
                    .padding(.horizontal, SettingsMetrics.row.hPad)
                    .padding(.vertical, SettingsMetrics.cardPad.compactV)
                SettingsInsetDivider(hasIcon: false)
                privacyToggleRow(AppConstants.settingsToggleDevPorts, keyPath: \.enableDevPorts)
                SettingsInsetDivider(hasIcon: false)
                privacyToggleRow(AppConstants.settingsToggleInbox, keyPath: \.enableInbox)
                SettingsInsetDivider(hasIcon: false)
                privacyToggleRow(AppConstants.settingsToggleITerm2, keyPath: \.enableITerm2)
                SettingsInsetDivider(hasIcon: false)
                privacyToggleRow(AppConstants.settingsToggleChrome, keyPath: \.enableChrome)
                SettingsInsetDivider(hasIcon: false)
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(SettingsTheme.safeEmerald)
                    Text(AppConstants.onboardingPrivacyNote)
                        .font(.system(size: SettingsMetrics.font.mono))
                        .foregroundStyle(SettingsTheme.detail)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, SettingsMetrics.row.hPad)
                .padding(.vertical, SettingsMetrics.row.vPad)
            }
        }
    }

    /// 渲染第三步引导中的单条采集器小型开关设置行。
    private func privacyToggleRow(_ title: String, keyPath: WritableKeyPath<UserPreferences, Bool>) -> some View {
        HStack(spacing: SettingsMetrics.row.iconGap) {
            Text(title)
                .font(.system(size: SettingsMetrics.font.body, weight: .medium))
                .foregroundStyle(SettingsTheme.ink)
            Spacer(minLength: 8)
            Toggle(title, isOn: collectorBinding(keyPath))
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        }
        .padding(.horizontal, SettingsMetrics.row.hPad)
        .padding(.vertical, 9)
    }

    /// 渲染带顶部细分割线、次级磨砂上一步胶囊与蓝宝石渐变主胶囊按钮的底部操作栏。
    private var footerSection: some View {
        VStack(spacing: 12) {
            Rectangle()
                .fill(SettingsTheme.line)
                .frame(height: SettingsMetrics.divider.thickness)
                .accessibilityHidden(true)
            HStack {
                if viewModel.currentStep != .workspace {
                    Button(AppConstants.onboardingBackButton) {
                        viewModel.goBack()
                    }
                    .buttonStyle(SettingsGlassPillButtonStyle(variant: .secondary))
                }
                Spacer()
                if viewModel.currentStep == .privacy {
                    Button(AppConstants.onboardingFinishButton) {
                        viewModel.completeOnboarding()
                    }
                    .buttonStyle(SettingsGlassPillButtonStyle(variant: .prominent))
                } else {
                    Button(AppConstants.onboardingNextButton) {
                        viewModel.goNext()
                    }
                    .buttonStyle(SettingsGlassPillButtonStyle(variant: .prominent))
                }
            }
        }
    }

    /// 渲染单条已添加工作区绝对路径与移除图标按钮。
    private func workspaceRow(path: String) -> some View {
        HStack(spacing: SettingsMetrics.row.iconGap) {
            Image(systemName: "folder.fill")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(SettingsTheme.accentBlue)
            Text(path)
                .font(.system(size: SettingsMetrics.font.mono, design: .monospaced))
                .foregroundStyle(SettingsTheme.ink)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
            Button {
                viewModel.removeWorkspacePath(path)
            } label: {
                Image(systemName: AppConstants.settingsWorkspaceRemoveSymbol)
                    .foregroundStyle(SettingsTheme.detail)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, SettingsMetrics.row.hPad)
        .padding(.vertical, 9)
    }

    /// 渲染单条本机 CLI 工具自动探测状态胶囊与等宽路径行。
    private func detectedCLIRow(name: String, path: String?) -> some View {
        HStack(spacing: 8) {
            Text(name)
                .font(.system(size: SettingsMetrics.font.body, weight: .medium))
                .foregroundStyle(SettingsTheme.ink)
            StatusPillBadge(
                text: path == nil ? SettingsText.aiCopy.cliMiss : SettingsText.aiCopy.cliFound,
                tone: path == nil ? .neutral : .granted
            )
            Spacer(minLength: 8)
            Text(path ?? AppConstants.settingsAIDetectedMissing)
                .font(.system(size: SettingsMetrics.font.mono, design: .monospaced))
                .foregroundStyle(path == nil ? SettingsTheme.detail : SettingsTheme.safeEmerald)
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
