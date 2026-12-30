// 渲染对标 Apple System Settings 与 Liquid Glass 的双栏原生设置主框架与侧边栏导航。
import SmartDesktopCore
import SwiftUI

/// 渲染包含 212pt 液态玻璃侧边栏、固定分页顶栏与六大滚动详情页的原生设置主视图。
struct SettingsRootView: View {
    let viewModel: SettingsViewModel

    @Namespace private var sidebarSelectionNamespace
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var systemReducedTransparency
    @Environment(\.accessibilityReduceMotion) private var systemReducedMotion

    /// 排布全高双栏窗口布局并向子树透传合并系统与 ThemeState 后的无障碍状态。
    var body: some View {
        let reducedTrans = systemReducedTransparency || viewModel.theme.reducedTransparency
        let reducedMot = systemReducedMotion || viewModel.theme.reducedMotion
        HStack(spacing: 0) {
            sidebarColumn(reducedMotion: reducedMot)
                .frame(width: SettingsMetrics.sidebar.width)
                .background(SettingsSidebarBackdrop())
            verticalDivider(reducedTransparency: reducedTrans)
            detailColumn(reducedTransparency: reducedTrans, reducedMotion: reducedMot)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(detailCanvasColor(reducedTransparency: reducedTrans))
        }
        .ignoresSafeArea(.container, edges: .top)
        .frame(
            minWidth: SettingsMetrics.windowMinSize.width,
            idealWidth: AppConstants.settingsWindowWidth,
            minHeight: SettingsMetrics.windowMinSize.height,
            idealHeight: AppConstants.settingsWindowHeight
        )
        .environment(\.sdReducedTransparency, reducedTrans)
        .environment(\.sdReducedMotion, reducedMot)
        .onKeyPress(.upArrow) {
            viewModel.selectAdjacentTab(offset: -1)
            return .handled
        }
        .onKeyPress(.downArrow) {
            viewModel.selectAdjacentTab(offset: 1)
            return .handled
        }
    }

    /// 渲染带交通灯安全留白、品牌微头、五项主导航与高级诊断分组的左侧边栏。
    private func sidebarColumn(reducedMotion: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer().frame(height: SettingsMetrics.sidebar.topInset)
            brandMicroHeader
            VStack(spacing: SettingsMetrics.sidebarRow.gap) {
                ForEach(SettingsTab.primaryTabs) { tab in
                    sidebarItem(for: tab)
                }
            }
            .padding(.horizontal, SettingsMetrics.sidebarRow.listPad)
            sidebarSectionDivider
            VStack(spacing: SettingsMetrics.sidebarRow.gap) {
                ForEach(SettingsTab.advancedTabs) { tab in
                    sidebarItem(for: tab)
                }
            }
            .padding(.horizontal, SettingsMetrics.sidebarRow.listPad)
            Spacer(minLength: 0)
        }
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .animation(tabSelectionAnimation(reducedMotion: reducedMotion), value: viewModel.selectedTab)
    }

    /// 渲染侧边栏顶部 24pt 品牌方标、应用名、等宽版本号与 7pt 实时运行状态点。
    private var brandMicroHeader: some View {
        let status = viewModel.sensingHeroStatus
        return HStack(spacing: 8) {
            brandMicroIcon
            VStack(alignment: .leading, spacing: 1) {
                Text(AppConstants.statusBarAccessibilityTitle)
                    .font(.system(size: SettingsMetrics.font.body, weight: .semibold))
                    .lineLimit(1)
                Text("v\(viewModel.appVersionString)")
                    .font(.system(size: SettingsMetrics.font.micro, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Circle()
                .fill(Color(rgbHex: status.dotHex))
                .frame(width: SettingsMetrics.sidebarBadge.dot, height: SettingsMetrics.sidebarBadge.dot)
                .help(status.text)
                .accessibilityLabel(status.text)
        }
        .padding(.horizontal, SettingsMetrics.sidebar.headerH)
        .padding(.bottom, SettingsMetrics.sidebar.headerBot)
    }

    /// 渲染侧边栏品牌微头左侧 24pt 蓝紫渐变微型方标。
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
    }

    /// 渲染单条侧边栏导航项并为系统权限项挂载实时未授权数字微徽章。
    private func sidebarItem(for tab: SettingsTab) -> some View {
        let badgeCount = tab == .permissions ? viewModel.permissions.pendingBadgeCount : 0
        return SettingsSidebarRow(
            tab: tab,
            isSelected: viewModel.selectedTab == tab,
            badgeCount: badgeCount,
            badgeIsCritical: viewModel.permissions.hasCriticalMissing,
            selectionNamespace: sidebarSelectionNamespace
        ) {
            viewModel.selectedTab = tab
        }
    }

    /// 返回侧边栏选中指示切换使用的弹簧滑移或减弱动效线性淡变动画。
    private func tabSelectionAnimation(reducedMotion: Bool) -> Animation {
        reducedMotion
            ? .linear(duration: SettingsMetrics.timing.fade)
            : .spring(
                response: SettingsMetrics.sidebarSpringResponse,
                dampingFraction: SettingsMetrics.sidebarSpringDamping
            )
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

    /// 渲染主导航与高级诊断分组之间的 0.5pt 横向细分割线。
    private var sidebarSectionDivider: some View {
        Rectangle()
            .fill(
                colorScheme == .dark
                    ? Color.white.opacity(0.09)
                    : Color(rgbHex: SettingsColors.slateInk, opacity: 0.09)
            )
            .frame(height: SettingsMetrics.divider.thickness)
            .padding(.horizontal, SettingsMetrics.sidebarRow.listPad + SettingsMetrics.sidebarRow.hPad)
            .padding(.vertical, 8)
    }

    /// 渲染右侧固定 52pt 分页标题栏与居中收束的独立滚动详情视图区。
    private func detailColumn(reducedTransparency: Bool, reducedMotion: Bool) -> some View {
        VStack(spacing: 0) {
            detailHeaderBar(reducedTransparency: reducedTransparency)
            ZStack {
                ScrollView {
                    activeTabContent
                        .frame(maxWidth: SettingsMetrics.detail.maxW, alignment: .leading)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.horizontal, SettingsMetrics.detail.hPad)
                        .padding(.top, SettingsMetrics.detail.topPad)
                        .padding(.bottom, SettingsMetrics.detail.botPad)
                }
                .id(viewModel.selectedTab)
                .transition(tabContentTransition(reducedMotion: reducedMotion))
            }
            .clipped()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(tabContentAnimation(reducedMotion: reducedMotion), value: viewModel.selectedTab)
        }
    }

    /// 渲染高度 52pt 的当前分页方标、双行标题与右侧专属操作胶囊按钮栏。
    private func detailHeaderBar(reducedTransparency: Bool) -> some View {
        let tab = viewModel.selectedTab
        let lineOpacity = reducedTransparency ? 0.16 : 0.08
        let lineColor = colorScheme == .dark
            ? Color.white.opacity(lineOpacity)
            : Color(rgbHex: SettingsColors.slateInk, opacity: lineOpacity)
        return VStack(spacing: 0) {
            HStack(spacing: 10) {
                SettingsIconBadge(symbol: tab.sfSymbol, gradient: tab.badgeGradient, size: .header)
                VStack(alignment: .leading, spacing: 1) {
                    Text(tab.displayName)
                        .font(.system(size: SettingsMetrics.font.header, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text(tab.subtitle)
                        .font(.system(size: SettingsMetrics.font.sub))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 12)
                toolbarActionView(for: tab)
            }
            .padding(.horizontal, SettingsMetrics.detail.hPad)
            .frame(height: SettingsMetrics.detail.headerH)
            Rectangle().fill(lineColor).frame(height: SettingsMetrics.divider.thickness)
        }
    }

    /// 根据当前激活分页渲染顶部右侧对应的专属快捷悬浮胶囊按钮。
    @ViewBuilder
    private func toolbarActionView(for tab: SettingsTab) -> some View {
        switch tab {
        case .general:
            EmptyView()
        case .sensing:
            toolbarActionButton(SettingsText.toolbar.refreshSig, symbol: "arrow.clockwise") {
                viewModel.refreshSignalsNow()
            }
        case .permissions:
            toolbarActionButton(SettingsText.toolbar.recheckPerm, symbol: "arrow.clockwise") {
                viewModel.refreshPermissions()
            }
        case .ai:
            toolbarActionButton(SettingsText.toolbar.testAI, symbol: "bolt.horizontal") {
                viewModel.runConnectionTests()
            }
            .disabled(viewModel.isCheckingHealth)
        case .plugins:
            toolbarActionButton(RustPluginSettingsText.toolbarScan, symbol: "arrow.clockwise") {
                viewModel.scanLocalPlugins()
            }
            .disabled(viewModel.isScanningPlugins)
        case .appearance:
            toolbarActionButton(SettingsText.toolbar.refreshApp, symbol: "arrow.clockwise") {
                viewModel.refreshAppearanceNow()
            }
        case .diagnostics:
            diagnosticsCopyToolbarButton
        }
    }

    /// 渲染统一风格的顶栏右侧次级玻璃胶囊快捷按钮。
    private func toolbarActionButton(
        _ title: String,
        symbol: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
        }
        .buttonStyle(SettingsGlassPillButtonStyle(variant: .secondary))
    }

    /// 渲染开发者诊断顶栏右侧常驻的一键复制脱敏摘要及翡翠绿已复制反馈胶囊按钮。
    private var diagnosticsCopyToolbarButton: some View {
        let copied = viewModel.isDiagnosticsCopied
        return Button {
            viewModel.copyRedactedDiagnosticsSummary()
        } label: {
            if copied {
                Label(SettingsText.toolbar.copied, systemImage: "checkmark.circle.fill")
                    .foregroundStyle(Color(rgbHex: SettingsColors.statusDot.green))
            } else {
                Label(AppConstants.diagnosticsCopySummaryButton, systemImage: "doc.on.doc")
            }
        }
        .buttonStyle(SettingsGlassPillButtonStyle(variant: .secondary))
    }

    /// 按当前选中的侧边栏分页切换渲染对应六大设置详情子视图。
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
        case .diagnostics:
            DiagnosticsView(viewModel: viewModel)
        }
    }

    /// 渲染侧边栏与详情画布之间的 0.5pt 全高纵向分割线。
    private func verticalDivider(reducedTransparency: Bool) -> some View {
        let opacity: Double = reducedTransparency ? (colorScheme == .dark ? 0.18 : 0.16) : 0.09
        let color = colorScheme == .dark
            ? Color.white.opacity(opacity)
            : Color(rgbHex: SettingsColors.slateInk, opacity: opacity)
        return Rectangle().fill(color).frame(width: SettingsMetrics.divider.thickness).ignoresSafeArea()
    }

    /// 根据当前明暗与降透模式返回右侧详情画布背景色。
    private func detailCanvasColor(reducedTransparency: Bool) -> Color {
        if reducedTransparency {
            return Color(rgbHex: colorScheme == .dark ? SettingsColors.surfaceD.canSol : SettingsColors.surfaceL.canSol)
        }
        return Color(rgbHex: colorScheme == .dark ? SettingsColors.surfaceD.can : SettingsColors.surfaceL.can)
    }
}
