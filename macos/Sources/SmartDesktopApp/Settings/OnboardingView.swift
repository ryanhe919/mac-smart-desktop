// 渲染对齐 OhMyMac macSheetSurface 的三步原生首次启动引导向导主框架与步骤切换。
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

/// 渲染采用 macSheetSurface 26pt 容器、精确顶部安全区与三步向导交互的首次启动界面。
struct OnboardingView: View {
    let viewModel: OnboardingViewModel

    @Environment(\.accessibilityReduceTransparency) private var systemReducedTransparency
    @Environment(\.accessibilityReduceMotion) private var systemReducedMotion

    /// 排布 26pt 大圆角引导壳、胶囊步骤指示条、步骤 Hero 头部、步骤内容区与含跳过按钮的底栏。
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
        .padding(.horizontal, SettingsMetrics.onboardingOuterPadding)
        .padding(.top, SettingsMetrics.onboardingTopSafePadding)
        .padding(.bottom, SettingsMetrics.onboardingOuterPadding)
        .font(.system(size: SettingsMetrics.font.body))
        .foregroundStyle(SettingsTheme.ink)
        .frame(
            width: AppConstants.onboardingWindowWidth,
            height: AppConstants.onboardingWindowHeight,
            alignment: .topLeading
        )
        .background(SettingsTheme.panel, in: shellShape)
        .ignoresSafeArea(.container, edges: .top)
        .environment(\.sdReducedTransparency, systemReducedTransparency)
        .environment(\.sdReducedMotion, systemReducedMotion)
        .onAppear {
            viewModel.refreshDetectedCLIPaths()
            viewModel.refreshPermissions()
        }
    }

    /// 渲染顶部拉长胶囊步骤指示条、步数等宽胶囊与 44pt 微染玻璃气泡 Hero 头部。
    private var stepHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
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

    /// 渲染带顶部细分割线、跳过按钮、上一步胶囊与蓝宝石渐变主胶囊按钮的底部操作栏。
    private var footerSection: some View {
        VStack(spacing: 12) {
            Rectangle()
                .fill(SettingsTheme.line)
                .frame(height: SettingsMetrics.divider.thickness)
                .accessibilityHidden(true)
            HStack(spacing: 8) {
                Button(SettingsText.onboardingSkipButton) {
                    viewModel.skipOnboarding()
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .quiet))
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
}
