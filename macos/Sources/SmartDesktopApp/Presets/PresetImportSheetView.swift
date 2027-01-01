// 渲染零信任方案导入预览弹窗主框架、决策状态管理与原子导入执行控制。
import SmartDesktopCore
import SwiftUI

/// 提供零信任安检报告审阅、组件逐项勾选、替换/合并模式选择与原子导入触发的原生弹窗视图。
struct PresetImportSheetView: View {
    let coordinator: PresetCoordinator
    let inspection: PresetImportInspection
    let isFromLocalLibrary: Bool
    let theme: ThemeState
    let onDismiss: () -> Void

    @State var selectedWidgetKeys: Set<String>
    @State var importMode: PresetImportMode
    @State var applyDefaultAppearance: Bool
    @State var applyWallpaper: Bool
    @State var saveToLocalLibrary: Bool
    @State var pluginConflictPolicies: [String: PresetPluginConflictPolicy]
    @State var isApplying: Bool = false
    @State var errorMessage: String?
    @State var applyResult: PresetImportApplyResult?

    @Environment(\.accessibilityReduceTransparency) private var systemReducedTransparency
    @Environment(\.accessibilityReduceMotion) private var systemReducedMotion

    /// 使用协调器、Step 1–3 审查报告、是否源自本地库与实时主题初始化导入预览弹窗。
    init(
        coordinator: PresetCoordinator,
        inspection: PresetImportInspection,
        isFromLocalLibrary: Bool,
        theme: ThemeState,
        onDismiss: @escaping () -> Void
    ) {
        self.coordinator = coordinator
        self.inspection = inspection
        self.isFromLocalLibrary = isFromLocalLibrary
        self.theme = theme
        self.onDismiss = onDismiss
        let selectableKeys = Set(inspection.widgets.filter(\.isSelectable).map(\.entry.presetWidgetKey))
        _selectedWidgetKeys = State(initialValue: selectableKeys)
        _importMode = State(initialValue: inspection.recommendedImportMode)
        _applyDefaultAppearance = State(initialValue: inspection.bundle.layout.defaultWidgetAppearance != nil)
        _applyWallpaper = State(initialValue: inspection.wallpaperImageData != nil)
        _saveToLocalLibrary = State(initialValue: !isFromLocalLibrary)
        var initialPolicies: [String: PresetPluginConflictPolicy] = [:]
        for plugin in inspection.plugins {
            if case .conflictDifferentSource = plugin.localState {
                initialPolicies[plugin.entry.id] = .keepLocal
            }
        }
        _pluginConflictPolicies = State(initialValue: initialPolicies)
    }

    /// 排布顶部标题、迷你预览与元信息、导入模式、组件审计清单、插件矩阵、附加选项与操作栏。
    var body: some View {
        let reducedTrans = systemReducedTransparency || theme.reducedTransparency
        let reducedMot = systemReducedMotion || theme.reducedMotion
        VStack(spacing: 0) {
            sheetHeader
            Divider().overlay(SettingsTheme.line)
            ScrollView {
                VStack(alignment: .leading, spacing: SettingsMetrics.section.gap) {
                    if let applyResult {
                        importSuccessBanner(result: applyResult)
                    }
                    overviewHeroCard
                    importModeSection
                    widgetAuditSection
                    if !inspection.plugins.isEmpty {
                        PresetImportPluginMatrixView(
                            plugins: inspection.plugins,
                            toolchainAvailable: inspection.toolchainAvailable,
                            conflictPolicies: $pluginConflictPolicies
                        )
                    }
                    extraOptionsSection
                    if let errorMessage {
                        errorBanner(message: errorMessage)
                    }
                }
                .padding(AppConstants.settingsContentPadding)
            }
            .settingsSoftScrollEdge()
            Divider().overlay(SettingsTheme.line)
            footerActionBar
        }
        .foregroundStyle(SettingsTheme.ink)
        .background { SettingsTheme.panel.ignoresSafeArea() }
        .frame(
            minWidth: AppConstants.presetSheetWindowMinWidth,
            idealWidth: AppConstants.presetSheetWindowWidth,
            minHeight: AppConstants.presetSheetWindowMinHeight,
            idealHeight: AppConstants.presetSheetWindowHeight
        )
        .environment(\.sdReducedTransparency, reducedTrans)
        .environment(\.sdReducedMotion, reducedMot)
    }

    /// 渲染弹窗顶部图标、标题与零信任安检摘要副标题。
    private var sheetHeader: some View {
        HStack(spacing: 12) {
            SettingsIconBadge(
                symbol: PresetSettingsText.symbolCheckShield,
                gradient: SettingsBadgeGradient(SettingsColors.grads.sensing),
                size: .header
            )
            VStack(alignment: .leading, spacing: 2) {
                Text(PresetSettingsText.importTitle)
                    .font(.system(size: SettingsMetrics.font.hero, weight: .semibold))
                    .foregroundStyle(SettingsTheme.ink)
                Text(PresetSettingsText.importSubtitle)
                    .font(.system(size: SettingsMetrics.font.sub))
                    .foregroundStyle(SettingsTheme.detail)
                    .lineLimit(1)
            }
            Spacer()
        }
        .padding(.horizontal, AppConstants.settingsContentPadding)
        .padding(.vertical, 14)
    }

    /// 渲染底部取消或完成按钮与立即导入方案主按钮栏。
    private var footerActionBar: some View {
        HStack(spacing: 10) {
            Button(applyResult == nil ? PresetSettingsText.exportCancelBtn : PresetSettingsText.exportDoneBtn) {
                onDismiss()
            }
            .buttonStyle(SettingsGlassPillButtonStyle(variant: .secondary))
            Spacer()
            if applyResult == nil {
                Button(isApplying ? PresetSettingsText.importImportingBtn : PresetSettingsText.importApplyBtn) {
                    performImport()
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .prominent))
                .disabled(isApplying || selectedWidgetKeys.isEmpty)
            }
        }
        .padding(.horizontal, AppConstants.settingsContentPadding)
        .padding(.vertical, 12)
    }

    /// 异步执行 Step 5 原子方案导入并回显导入统计结果。
    func performImport() {
        isApplying = true
        errorMessage = nil
        let request = PresetImportRequest(
            selectedWidgetKeys: selectedWidgetKeys,
            importMode: importMode,
            applyDefaultAppearance: applyDefaultAppearance,
            applyWallpaper: applyWallpaper,
            saveToLocalLibrary: saveToLocalLibrary,
            pluginConflictPolicies: pluginConflictPolicies
        )
        Task { @MainActor in
            do {
                applyResult = try await coordinator.applyImport(inspection: inspection, request: request)
            } catch let domainError as SmartDesktopError {
                errorMessage = domainError.userMessage
            } catch {
                errorMessage = error.localizedDescription
            }
            isApplying = false
        }
    }

    /// 触发一键撤销刚刚完成的方案导入并关闭预览窗。
    func performUndo() {
        Task { @MainActor in
            _ = try? await coordinator.undoLastImport()
            onDismiss()
        }
    }
}
