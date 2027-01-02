// 渲染对齐 OhMyMac 液态玻璃视觉体系的浮空天冰折射双栏原生设置主框架。
import SmartDesktopCore
import SmartDesktopLLM
import SwiftUI

/// 渲染统一 panel 底板、浮空天冰折射侧边栏、实时状态底行与 MacToolbar 详情区的原生设置主视图。
struct SettingsRootView: View {
    let viewModel: SettingsViewModel

    @Namespace private var sidebarSelectionNamespace
    @FocusState private var isSidebarFocused: Bool
    @State private var isFooterHovered: Bool = false
    @State private var lastHandledScrollToUpdate: Int = 0
    @Environment(\.accessibilityReduceTransparency) private var systemReducedTransparency
    @Environment(\.accessibilityReduceMotion) private var systemReducedMotion

    /// 排布统一 panel 全窗底板、浮空 8pt 内缩侧边栏与无硬分割线右侧详情画布。
    var body: some View {
        let reducedTrans = systemReducedTransparency || viewModel.theme.reducedTransparency
        let reducedMot = systemReducedMotion || viewModel.theme.reducedMotion
        HStack(spacing: 0) {
            sidebarColumn(reducedMotion: reducedMot)
                .frame(width: SettingsMetrics.sidebar.width)
                .background { SettingsSidebarBackdrop() }
                .padding(.leading, SettingsMetrics.sidebarOuterInset)
                .padding(.vertical, SettingsMetrics.sidebarOuterInset)
                .focusable()
                .focused($isSidebarFocused)
                .focusEffectDisabled()
                .onKeyPress(.upArrow) {
                    guard isSidebarFocused else {
                        return .ignored
                    }
                    viewModel.selectAdjacentTab(offset: -1)
                    return .handled
                }
                .onKeyPress(.downArrow) {
                    guard isSidebarFocused else {
                        return .ignored
                    }
                    viewModel.selectAdjacentTab(offset: 1)
                    return .handled
                }
            detailColumn(reducedMotion: reducedMot)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .foregroundStyle(SettingsTheme.ink)
        .background { SettingsTheme.panel.ignoresSafeArea() }
        .ignoresSafeArea(.container, edges: .top)
        .frame(
            minWidth: SettingsMetrics.windowMinSize.width,
            idealWidth: AppConstants.settingsWindowWidth,
            minHeight: SettingsMetrics.windowMinSize.height,
            idealHeight: AppConstants.settingsWindowHeight
        )
        .environment(\.sdReducedTransparency, reducedTrans)
        .environment(\.sdReducedMotion, reducedMot)
    }

    /// 渲染带交通灯留白、品牌微头、七大分页胶囊导航与底部实时健康状态行的浮空侧边栏。
    private func sidebarColumn(reducedMotion: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer().frame(height: SettingsMetrics.sidebar.topInset)
            brandMicroHeader
            SettingsControlGroup(spacing: SettingsMetrics.sidebarRow.gap) {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(spacing: SettingsMetrics.sidebarRow.gap) {
                        ForEach(SettingsTab.primaryTabs) { tab in
                            sidebarItem(for: tab, reducedMotion: reducedMotion)
                        }
                    }
                    .padding(.horizontal, SettingsMetrics.sidebarRow.listPad)
                    sidebarSectionDivider
                    VStack(spacing: SettingsMetrics.sidebarRow.gap) {
                        ForEach(SettingsTab.advancedTabs) { tab in
                            sidebarItem(for: tab, reducedMotion: reducedMotion)
                        }
                    }
                    .padding(.horizontal, SettingsMetrics.sidebarRow.listPad)
                }
            }
            Spacer(minLength: 10)
            sidebarLiveStatusFooter(reducedMotion: reducedMotion)
        }
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .animation(tabSelectionAnimation(reducedMotion: reducedMotion), value: viewModel.selectedTab)
    }

    /// 渲染侧边栏顶部 24pt 品牌玻璃徽标、紧凑字距应用名与等宽版本号。
    private var brandMicroHeader: some View {
        HStack(spacing: 8) {
            brandMicroIcon
            VStack(alignment: .leading, spacing: 1) {
                Text(AppConstants.statusBarAccessibilityTitle)
                    .font(.system(size: SettingsMetrics.sidebarBrandTitleSize, weight: .semibold))
                    .tracking(SettingsMetrics.sidebarBrandTracking)
                    .foregroundStyle(SettingsTheme.ink)
                    .lineLimit(1)
                Text("v\(viewModel.appVersionString)")
                    .font(.system(size: SettingsMetrics.font.micro, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(SettingsTheme.detail)
            }
            Spacer(minLength: 2)
        }
        .padding(.horizontal, SettingsMetrics.sidebar.headerH)
        .padding(.bottom, SettingsMetrics.sidebar.headerBot)
    }

    /// 渲染侧边栏品牌微头左侧 24pt 连续圆角蓝靛品牌徽标。
    private var brandMicroIcon: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        return ZStack {
            shape.fill(
                LinearGradient(
                    colors: [
                        Color(rgbHex: SettingsColors.grads.brand.0),
                        Color(rgbHex: SettingsColors.grads.brand.1),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            Image(systemName: AppConstants.statusBarSymbolActive)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.white)
        }
        .frame(width: SettingsMetrics.sidebarBadge.brand, height: SettingsMetrics.sidebarBadge.brand)
        .overlay(shape.strokeBorder(Color.white.opacity(0.32), lineWidth: 0.5))
    }

    /// 渲染单条侧边栏导航项并按分页状态挂载权限计数或 AI/插件状态圆点。
    private func sidebarItem(for tab: SettingsTab, reducedMotion: Bool) -> some View {
        SettingsSidebarRow(
            tab: tab,
            isSelected: viewModel.selectedTab == tab,
            indicator: sidebarIndicator(for: tab),
            selectionNamespace: sidebarSelectionNamespace
        ) {
            selectTab(tab, reducedMotion: reducedMotion)
        }
    }

    /// 按目标分页当前实时状态解析侧边栏行尾徽章或状态圆点样式。
    private func sidebarIndicator(for tab: SettingsTab) -> SettingsSidebarRowIndicator {
        switch tab {
        case .permissions:
            let count = viewModel.permissions.pendingBadgeCount
            return count > 0
                ? .badge(count: count, isCritical: viewModel.permissions.hasCriticalMissing)
                : .none
        case .ai:
            return .statusDot(aiSidebarStatusDotColor)
        case .plugins:
            let ready = viewModel.rustToolchain.available
            return .statusDot(ready ? SettingsTheme.safeEmerald : SettingsTheme.brewAmber)
        default:
            return .none
        }
    }

    /// 结合最新通道真实健康探测结果解析 AI 侧边栏状态圆点语义色，避免未就绪通道误显绿点。
    private var aiSidebarStatusDotColor: Color {
        let targetId: String = switch viewModel.preferences.ai.selectedProvider {
        case .antigravity: LLMConstants.providerIdAntigravity
        case .codex: LLMConstants.providerIdCodex
        case .local: LLMConstants.providerIdLocal
        case .gemini: LLMConstants.providerIdGemini
        }
        if let health = viewModel.providerHealths.first(where: { $0.id == targetId }) {
            switch health.status {
            case .ready:
                return SettingsTheme.safeEmerald
            case .misconfigured:
                return SettingsTheme.brewAmber
            case .unavailable:
                return SettingsTheme.dangerCoral
            }
        }
        return isAIChannelConfigured ? SettingsTheme.safeEmerald : SettingsTheme.brewAmber
    }

    /// 判断当前固定选中的 AI 通道是否已具备本机或钥匙串基础配置。
    private var isAIChannelConfigured: Bool {
        switch viewModel.preferences.ai.selectedProvider {
        case .antigravity:
            return viewModel.resolvedAntigravityPath != nil
        case .codex:
            return viewModel.resolvedCodexPath != nil
        case .local:
            return !viewModel.preferences.ai.localBaseURL.isEmpty && !viewModel.preferences.ai.localModel.isEmpty
        case .gemini:
            return viewModel.hasGeminiAPIKey
        }
    }

    /// 渲染对齐 OhMyMac 的侧边栏底部实时状态直跳开发者诊断交互行。
    private func sidebarLiveStatusFooter(reducedMotion: Bool) -> some View {
        let status = viewModel.sensingHeroStatus
        let dotColor = footerStatusColor(for: status.tone)
        return Button {
            selectTab(.diagnostics, reducedMotion: reducedMotion)
        } label: {
            HStack(spacing: 10) {
                Circle()
                    .fill(dotColor)
                    .frame(width: SettingsMetrics.sidebarBadge.dot, height: SettingsMetrics.sidebarBadge.dot)
                    .background(
                        Circle()
                            .fill(dotColor.opacity(0.14))
                            .padding(SettingsMetrics.sidebarFooterDotHaloPad)
                    )
                Text(status.text)
                    .font(.system(size: SettingsMetrics.font.sub, weight: .medium))
                    .foregroundStyle(SettingsTheme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.86)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.system(size: SettingsMetrics.sidebarFooterChevronSize, weight: .semibold))
                    .foregroundStyle(SettingsTheme.detail)
            }
            .padding(.horizontal, SettingsMetrics.sidebar.headerH)
            .frame(maxWidth: .infinity, minHeight: SettingsMetrics.sidebarFooterHeight, alignment: .leading)
            .background(isFooterHovered ? SettingsTheme.line : Color.clear, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, SettingsMetrics.sidebarRow.listPad)
        .padding(.bottom, 10)
        .onHover { hovering in
            isFooterHovered = hovering
        }
        .help(SettingsText.sidebarLiveStatusHelp)
        .accessibilityLabel(String(format: SettingsText.sidebarLiveStatusA11yFormat, status.text))
    }

    /// 将实时感知状态档位映射为自适应语义圆点颜色。
    private func footerStatusColor(for tone: StatusPillTone) -> Color {
        switch tone {
        case .granted: SettingsTheme.safeEmerald
        case .warning: SettingsTheme.brewAmber
        case .danger: SettingsTheme.dangerCoral
        case .neutral, .muted: SettingsTheme.detail
        }
    }

    /// 按无障碍动效偏好切换当前设置分页并仅在必要时触发非 onAppear 驱动的数据刷新。
    private func selectTab(_ tab: SettingsTab, reducedMotion: Bool) {
        let isSameTab = viewModel.selectedTab == tab
        if tab == .plugins {
            viewModel.refreshManagedToolchainDiskUsage()
        } else if tab == .appearance {
            viewModel.refreshWallpaperRestoreState()
        } else if isSameTab, tab == .diagnostics {
            viewModel.refreshDiagnostics()
        } else if isSameTab, tab == .presets {
            viewModel.refreshLocalPresets()
        }
        guard !isSameTab else {
            return
        }
        if reducedMotion {
            viewModel.selectedTab = tab
        } else {
            withAnimation(tabSelectionAnimation(reducedMotion: false)) {
                viewModel.selectedTab = tab
            }
        }
    }

    /// 渲染主导航与高级诊断分组之间的 0.75pt 冷调细分割线。
    private var sidebarSectionDivider: some View {
        Rectangle()
            .fill(SettingsTheme.line)
            .frame(height: SettingsMetrics.divider.thickness)
            .padding(.horizontal, SettingsMetrics.sidebarRow.listPad + SettingsMetrics.sidebarRow.hPad)
            .padding(.vertical, 8)
            .accessibilityHidden(true)
    }

    /// 渲染右侧 MacToolbar 风格极简顶栏与支持跨入口精准滚至更新区的居中滚动详情区。
    private func detailColumn(reducedMotion: Bool) -> some View {
        VStack(spacing: 0) {
            detailHeaderBar
            ZStack {
                ScrollViewReader { proxy in
                    ScrollView {
                        activeTabContent
                            .frame(maxWidth: SettingsMetrics.detail.maxW, alignment: .leading)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.horizontal, SettingsMetrics.detail.hPad)
                            .padding(.top, SettingsMetrics.detail.topPad)
                            .padding(.bottom, SettingsMetrics.detail.botPad)
                    }
                    .settingsSoftScrollEdge()
                    .onAppear {
                        scrollToSoftwareUpdateIfNeeded(proxy: proxy, reducedMotion: reducedMotion)
                    }
                    .onChange(of: viewModel.scrollToUpdateTrigger) { _, _ in
                        scrollToSoftwareUpdateIfNeeded(proxy: proxy, reducedMotion: reducedMotion)
                    }
                }
                .id(viewModel.selectedTab)
                .transition(tabContentTransition(reducedMotion: reducedMotion))
            }
            .clipped()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(tabContentAnimation(reducedMotion: reducedMotion), value: viewModel.selectedTab)
        }
    }

    /// 当从菜单栏触发检查更新并落在通用设置页时自动滚动至软件更新分组卡片。
    private func scrollToSoftwareUpdateIfNeeded(proxy: ScrollViewProxy, reducedMotion: Bool) {
        guard viewModel.selectedTab == .general,
              viewModel.scrollToUpdateTrigger > lastHandledScrollToUpdate else {
            return
        }
        lastHandledScrollToUpdate = viewModel.scrollToUpdateTrigger
        let anchorId = SettingsMetrics.softwareUpdateSectionAnchorId
        Task { @MainActor in
            if reducedMotion {
                proxy.scrollTo(anchorId, anchor: .bottom)
            } else {
                withAnimation(.easeInOut(duration: 0.3)) {
                    proxy.scrollTo(anchorId, anchor: .bottom)
                }
            }
        }
    }

    /// 按当前选中的侧边栏分页切换渲染对应八大设置详情子视图。
    @ViewBuilder
    private var activeTabContent: some View {
        switch viewModel.selectedTab {
        case .general:
            GeneralSettingsView(viewModel: viewModel)
        case .sensing:
            SensingSettingsView(viewModel: viewModel)
        case .permissions:
            PermissionsSettingsView(viewModel: viewModel)
        case .ai:
            AISettingsView(viewModel: viewModel)
        case .plugins:
            RustPluginsSettingsView(viewModel: viewModel)
        case .appearance:
            AppearanceSettingsView(viewModel: viewModel)
        case .presets:
            PresetsSettingsView(viewModel: viewModel)
        case .diagnostics:
            DiagnosticsView(viewModel: viewModel)
        }
    }

    /// 返回侧边栏选中指示切换使用的弹簧滑移或减弱动效线性淡变动画。
    private func tabSelectionAnimation(reducedMotion: Bool) -> Animation {
        reducedMotion
            ? .linear(duration: SettingsMetrics.timing.fade)
            : .snappy(duration: SettingsMetrics.snappyDuration, extraBounce: SettingsMetrics.snappyExtraBounce)
    }

    /// 返回右侧详情页切换使用的柔和淡出或减弱动效线性淡变动画。
    private func tabContentAnimation(reducedMotion: Bool) -> Animation {
        reducedMotion
            ? .linear(duration: SettingsMetrics.timing.fade)
            : .easeOut(duration: SettingsMetrics.tabTransitionDuration)
    }

    /// 返回右侧详情页内容切换使用的极轻透明度纵移或减弱动效纯透明度过渡。
    private func tabContentTransition(reducedMotion: Bool) -> AnyTransition {
        if reducedMotion {
            return .opacity
        }
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(y: SettingsMetrics.tabTransitionOffsetY)),
            removal: .opacity
        )
    }
}
