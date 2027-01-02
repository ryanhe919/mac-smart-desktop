// 渲染零信任方案导入预览弹窗主框架、决策状态管理与原子导入执行控制。
import SmartDesktopCore
import SwiftUI

/// 提供零信任安检报告审阅、组件逐项勾选、替换/合并模式选择与原子导入触发的原生弹窗视图。
struct PresetImportSheetView: View {
    let coordinator: PresetCoordinator
    let inspection: PresetImportInspection
    let isFromLocalLibrary: Bool
    let themeBox: PresetThemeBox
    let session: PresetSheetSessionState
    let onDismiss: () -> Void

    @State var selectedWidgetKeys: Set<String>
    @State var importMode: PresetImportMode
    @State var applyDefaultAppearance: Bool
    @State var applyWallpaper: Bool
    @State var saveToLocalLibrary: Bool
    @State var pluginConflictPolicies: [String: PresetPluginConflictPolicy]
    @State var isApplying: Bool = false
    @State var isUndoing: Bool = false
    @State var errorMessage: String?
    @State var applyResult: PresetImportApplyResult?
    @State var importWarnings: [String] = []

    @Environment(\.accessibilityReduceTransparency) private var systemReducedTransparency
    @Environment(\.accessibilityReduceMotion) private var systemReducedMotion

    /// 返回当前实时生效的桌面主题状态。
    var theme: ThemeState {
        themeBox.theme
    }

    /// 返回导入已完成或正在执行导入与撤销时应锁定全部选项控件的状态标记。
    var isFormLocked: Bool {
        applyResult != nil || isApplying || isUndoing
    }

    /// 使用协调器、Step 1–3 审查报告、是否源自本地库、实时主题包装盒与会话状态初始化导入弹窗。
    init(
        coordinator: PresetCoordinator,
        inspection: PresetImportInspection,
        isFromLocalLibrary: Bool,
        themeBox: PresetThemeBox,
        session: PresetSheetSessionState,
        onDismiss: @escaping () -> Void
    ) {
        self.coordinator = coordinator
        self.inspection = inspection
        self.isFromLocalLibrary = isFromLocalLibrary
        self.themeBox = themeBox
        self.session = session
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

    /// 排布顶部标题、固定状态横幅、可滚动安检与配置区及底部操作栏。
    var body: some View {
        let reducedTrans = systemReducedTransparency || theme.reducedTransparency
        let reducedMot = systemReducedMotion || theme.reducedMotion
        VStack(spacing: 0) {
            sheetHeader
            Divider().overlay(SettingsTheme.line)
            pinnedStatusBanners
            ScrollView {
                VStack(alignment: .leading, spacing: SettingsMetrics.section.gap) {
                    overviewHeroCard
                    importModeSection
                    widgetAuditSection
                    if !inspection.plugins.isEmpty {
                        PresetImportPluginMatrixView(
                            plugins: inspection.plugins,
                            toolchainAvailable: inspection.toolchainAvailable,
                            isLocked: isFormLocked,
                            conflictPolicies: $pluginConflictPolicies
                        )
                    }
                    extraOptionsSection
                }
                .padding(AppConstants.settingsContentPadding)
            }
            .settingsSoftScrollEdge()
            Divider().overlay(SettingsTheme.line)
            footerActionBar
        }
        .foregroundStyle(SettingsTheme.ink)
        .background { SettingsTheme.panel.ignoresSafeArea() }
        .ignoresSafeArea(.container, edges: .top)
        .frame(
            minWidth: AppConstants.presetSheetWindowMinWidth,
            idealWidth: AppConstants.presetSheetWindowWidth,
            minHeight: AppConstants.presetSheetWindowMinHeight,
            idealHeight: AppConstants.presetSheetWindowHeight
        )
        .environment(\.sdReducedTransparency, reducedTrans)
        .environment(\.sdReducedMotion, reducedMot)
        .onChange(of: isApplying) { _, _ in syncBusySessionState() }
        .onChange(of: isUndoing) { _, _ in syncBusySessionState() }
        .onChange(of: importMode) { _, _ in markSelectionDirty() }
        .onChange(of: selectedWidgetKeys) { _, _ in markSelectionDirty() }
    }

    /// 在 ScrollView 外顶部固定渲染导入成功统计、非致命提醒、撤销按钮与错误横幅。
    @ViewBuilder
    private var pinnedStatusBanners: some View {
        if applyResult != nil || errorMessage != nil {
            VStack(spacing: 8) {
                if let applyResult {
                    importSuccessBanner(result: applyResult)
                }
                if let errorMessage {
                    PresetErrorBanner(message: errorMessage)
                }
            }
            .padding(.horizontal, AppConstants.settingsContentPadding)
            .padding(.vertical, 10)
            Divider().overlay(SettingsTheme.line)
        }
    }

    /// 渲染弹窗顶部图标、标题与避让透明标题栏交通灯的零信任安检摘要副标题。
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
        .padding(.top, PresetSettingsText.sheetHeaderTopPadding)
        .padding(.bottom, 12)
    }

    /// 渲染底部禁用原因提示、取消或完成按钮与带加载态的立即导入方案主按钮栏。
    private var footerActionBar: some View {
        let isActionDisabled = isApplying || isUndoing || selectedWidgetKeys.isEmpty
        return VStack(alignment: .leading, spacing: 6) {
            if applyResult == nil, !isApplying, selectedWidgetKeys.isEmpty {
                Text(PresetSettingsText.importDisabledNeedWidget)
                    .font(.system(size: SettingsMetrics.font.mono))
                    .foregroundStyle(SettingsTheme.brewAmber)
            }
            HStack(spacing: 10) {
                Button(applyResult == nil ? PresetSettingsText.exportCancelBtn : PresetSettingsText.exportDoneBtn) {
                    onDismiss()
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .secondary))
                .disabled(isApplying || isUndoing)
                .keyboardShortcut(.cancelAction)
                Spacer()
                if applyResult == nil {
                    Button {
                        performImport()
                    } label: {
                        HStack(spacing: 6) {
                            if isApplying {
                                ProgressView().controlSize(.small)
                            }
                            Text(isApplying ? PresetSettingsText.importImportingBtn : PresetSettingsText.importApplyBtn)
                        }
                    }
                    .buttonStyle(SettingsGlassPillButtonStyle(variant: .prominent))
                    .disabled(isActionDisabled)
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(.horizontal, AppConstants.settingsContentPadding)
        .padding(.vertical, 12)
    }

    /// 异步执行 Step 5 原子方案导入并回显导入统计结果与非致命后置提醒。
    func performImport() {
        guard !isApplying, applyResult == nil else {
            return
        }
        isApplying = true
        errorMessage = nil
        importWarnings = []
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
                let result = try await coordinator.applyImport(inspection: inspection, request: request)
                applyResult = result
                importWarnings = coordinator.lastImportWarnings
                session.hasUncommittedChanges = false
            } catch let domainError as SmartDesktopError {
                errorMessage = domainError.userMessage
            } catch {
                errorMessage = error.localizedDescription
            }
            isApplying = false
        }
    }

    /// 带防重入与加载态执行一键撤销，失败时如实展示诊断错误，仅撤销成功后关闭预览窗。
    func performUndo() {
        guard !isUndoing, !isApplying else {
            return
        }
        isUndoing = true
        errorMessage = nil
        Task { @MainActor in
            do {
                _ = try await coordinator.undoLastImport()
                isUndoing = false
                onDismiss()
            } catch let domainError as SmartDesktopError {
                errorMessage = domainError.userMessage
                isUndoing = false
            } catch {
                errorMessage = error.localizedDescription
                isUndoing = false
            }
        }
    }

    /// 通过跨窗口设置分页导航通知前置打开设置窗口「Rust 插件」分页审核新导入插件。
    func openRustPluginsSettings() {
        NotificationCenter.default.post(
            name: Notification.Name(SettingsMetrics.openSettingsTabNotificationName),
            object: nil,
            userInfo: [SettingsMetrics.openSettingsTabUserInfoKey: SettingsTab.plugins.rawValue]
        )
    }

    /// 同步导入或撤销的进行中状态到窗口会话保护标记。
    private func syncBusySessionState() {
        session.isBusy = isApplying || isUndoing
    }

    /// 在尚未导入前记录用户调整了导入模式或组件勾选以防切换入口误丢草稿。
    private func markSelectionDirty() {
        if applyResult == nil {
            session.hasUncommittedChanges = true
        }
    }
}
