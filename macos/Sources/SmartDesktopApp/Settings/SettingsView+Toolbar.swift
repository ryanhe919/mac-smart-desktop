// 扩展 SettingsRootView 提供各分页右侧 MacToolbar 顶部操作栏与气泡快捷按钮视图。
import SwiftUI

/// 为 SettingsRootView 扩展详情页顶栏标题与八大分页对应的单入口工具栏操作组。
extension SettingsRootView {
    /// 渲染对齐 MacToolbar 的 21pt 半粗体标题、紧凑副标题与右侧 32pt 胶囊玻璃操作按钮栏。
    var detailHeaderBar: some View {
        let tab = viewModel.selectedTab
        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(tab.displayName)
                    .font(.system(size: SettingsMetrics.font.header, weight: .semibold))
                    .foregroundStyle(SettingsTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .lineLimit(1)
                Text(tab.subtitle)
                    .font(.system(size: SettingsMetrics.font.sub))
                    .foregroundStyle(SettingsTheme.detail)
                    .lineLimit(1)
            }
            Spacer(minLength: 12)
            toolbarActionView(for: tab)
        }
        .padding(.horizontal, SettingsMetrics.detail.hPad)
        .padding(.top, 10)
        .frame(height: SettingsMetrics.detail.headerH)
    }

    /// 根据当前激活分页渲染顶栏右侧对应的 32pt 液态玻璃气泡快捷按钮并消除与页内重复入口。
    @ViewBuilder
    private func toolbarActionView(for tab: SettingsTab) -> some View {
        switch tab {
        case .general:
            EmptyView()
        case .sensing:
            refreshToolbarButton(
                title: SettingsText.toolbar.refreshSig,
                isSpinning: viewModel.isRefreshingSignals,
                isDisabled: viewModel.isRefreshingSignals
            ) {
                viewModel.refreshSignalsNow()
            }
        case .permissions:
            refreshToolbarButton(
                title: SettingsText.toolbar.recheckPerm,
                isSpinning: viewModel.isRefreshingPermissions,
                isDisabled: viewModel.isRefreshingPermissions || viewModel.requestingPermissionId != nil
            ) {
                viewModel.refreshPermissions()
            }
        case .ai:
            aiToolbarButton
        case .plugins:
            refreshToolbarButton(
                title: RustPluginSettingsText.toolbarScan,
                isSpinning: viewModel.isScanningPlugins,
                isDisabled: viewModel.isScanningPlugins
            ) {
                viewModel.scanLocalPlugins()
            }
        case .appearance:
            refreshToolbarButton(
                title: SettingsText.toolbar.refreshApp,
                isSpinning: viewModel.isRefreshingAppearance,
                isDisabled: viewModel.isRefreshingAppearance
            ) {
                viewModel.refreshAppearanceNow()
            }
        case .presets:
            SettingsGlassBubbleButton(
                title: PresetSettingsText.toolbarImport,
                systemImage: "square.and.arrow.down",
                tooltip: PresetSettingsText.toolbarImport,
                tint: SettingsTheme.accentBlue
            ) {
                viewModel.openImportPresetPanel()
            }
        case .diagnostics:
            diagnosticsCopyToolbarButton
        }
    }

    /// 渲染顶栏右侧带刷新图标的 32pt 液态玻璃气泡按钮。
    private func refreshToolbarButton(
        title: String,
        isSpinning: Bool = false,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        SettingsGlassBubbleButton(
            title: title,
            systemImage: "arrow.clockwise",
            tooltip: title,
            isSpinning: isSpinning,
            isDisabled: isDisabled,
            action: action
        )
    }

    /// 渲染 AI 模型分页顶栏右侧唯一入口的紫罗兰通道检测气泡按钮。
    private var aiToolbarButton: some View {
        SettingsGlassBubbleButton(
            title: viewModel.isCheckingHealth ? SettingsText.aiCopy.testing : SettingsText.toolbar.testAI,
            systemImage: viewModel.isCheckingHealth ? "arrow.clockwise" : "bolt.horizontal",
            tooltip: SettingsText.toolbar.testAI,
            tint: SettingsTheme.caskViolet,
            isProminent: true,
            isSpinning: viewModel.isCheckingHealth,
            isDisabled: viewModel.isCheckingHealth
        ) {
            viewModel.runConnectionTests()
        }
    }

    /// 渲染开发者诊断顶栏右侧常驻的刷新诊断、打开日志目录与一键复制脱敏摘要玻璃气泡按钮组。
    private var diagnosticsCopyToolbarButton: some View {
        let copied = viewModel.isDiagnosticsCopied
        return HStack(spacing: 8) {
            SettingsGlassBubbleButton(
                title: nil,
                systemImage: "arrow.clockwise",
                tooltip: SettingsText.diagRefreshButton
            ) {
                viewModel.refreshDiagnostics()
            }
            SettingsGlassBubbleButton(
                title: nil,
                systemImage: "folder",
                tooltip: SettingsText.diagOpenLogsDirButton
            ) {
                viewModel.openLogsDirectory()
            }
            SettingsGlassBubbleButton(
                title: copied ? SettingsText.toolbar.copied : AppConstants.diagnosticsCopySummaryButton,
                systemImage: copied ? "checkmark.circle.fill" : "doc.on.doc",
                tooltip: AppConstants.diagnosticsCopySummaryButton,
                tint: copied ? SettingsTheme.safeEmerald : nil,
                isProminent: copied
            ) {
                viewModel.copyRedactedDiagnosticsSummary()
            }
        }
    }
}
