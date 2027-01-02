// 渲染 Apple Liquid Glass 风格的桌面方案导出弹窗框架、表单状态管理与导出落盘操作。
import AppKit
import SmartDesktopCore
import SwiftUI

/// 提供桌面整套方案与单卡子集导出表单、实时迷你预览、隐私检测与分享定位反馈的原生弹窗视图。
struct PresetExportSheetView: View {
    let coordinator: PresetCoordinator
    let themeBox: PresetThemeBox
    let session: PresetSheetSessionState
    let hostWindowProvider: () -> NSWindow?
    let onDismiss: () -> Void

    @State var currentSnapshot: StateSnapshot
    @State var name: String
    @State var descriptionText: String = ""
    @State var authorText: String = ""
    @State var selectedWidgetIds: Set<String>
    @State var includeArchived: Bool = false
    @State var includeDefaultAppearance: Bool = true
    @State var includeWidgetState: Bool = false
    @State var includeWallpaper: Bool = false
    @State var privateStateWarnings: [String] = []
    @State var isWorking: Bool = false
    @State var errorMessage: String?
    @State var completedFileURL: URL?
    @State var completedNotice: String?

    @Environment(\.accessibilityReduceTransparency) private var systemReducedTransparency
    @Environment(\.accessibilityReduceMotion) private var systemReducedMotion

    /// 返回当前实时生效的桌面主题状态。
    var theme: ThemeState {
        themeBox.theme
    }

    /// 使用协调器、实时主题包装盒、会话状态与可选预选组件列表和默认名称初始化导出弹窗。
    init(
        coordinator: PresetCoordinator,
        themeBox: PresetThemeBox,
        session: PresetSheetSessionState,
        preselectedWidgetIds: [String]? = nil,
        defaultName: String? = nil,
        hostWindowProvider: @escaping () -> NSWindow? = { nil },
        onDismiss: @escaping () -> Void
    ) {
        self.coordinator = coordinator
        self.themeBox = themeBox
        self.session = session
        self.hostWindowProvider = hostWindowProvider
        self.onDismiss = onDismiss
        let snapshot = coordinator.stateService.currentSnapshot()
        _currentSnapshot = State(initialValue: snapshot)
        let activeIds = snapshot.widgets.map(\.id)
        let initialSelection: Set<String>
        if let preselected = preselectedWidgetIds, !preselected.isEmpty {
            let validSet = Set(activeIds)
            let filtered = Set(preselected).intersection(validSet)
            initialSelection = filtered.isEmpty ? Set(activeIds) : filtered
        } else {
            initialSelection = Set(activeIds)
        }
        _selectedWidgetIds = State(initialValue: initialSelection)
        _includeArchived = State(initialValue: activeIds.isEmpty && !snapshot.archivedWidgets.isEmpty)
        let resolvedName = Self.initialPresetName(
            defaultName: defaultName,
            selectedIds: initialSelection,
            activeWidgets: snapshot.widgets
        )
        _name = State(initialValue: String(resolvedName.prefix(CoreConstants.presetMaxNameLength)))
    }

    /// 排布顶部标题栏、固定状态横幅、可滚动表单内容区与底部加载及双主操作栏。
    var body: some View {
        let reducedTrans = systemReducedTransparency || theme.reducedTransparency
        let reducedMot = systemReducedMotion || theme.reducedMotion
        VStack(spacing: 0) {
            sheetHeader
            Divider().overlay(SettingsTheme.line)
            pinnedStatusBanners
            ScrollView {
                VStack(alignment: .leading, spacing: SettingsMetrics.section.gap) {
                    previewCard
                    metadataSection
                    widgetSelectionSection
                    optionsSection
                    privacyPromiseBanner
                }
                .padding(AppConstants.settingsContentPadding)
            }
            .disabled(isWorking)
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
        .onAppear {
            refreshActiveSnapshot()
        }
        .onChange(of: name) { _, nextValue in
            if nextValue.count > CoreConstants.presetMaxNameLength {
                name = String(nextValue.prefix(CoreConstants.presetMaxNameLength))
            }
            markDraftDirty()
        }
        .onChange(of: descriptionText) { _, _ in markDraftDirty() }
        .onChange(of: authorText) { _, _ in markDraftDirty() }
        .onChange(of: isWorking) { _, working in
            session.isBusy = working
        }
    }

    /// 返回当前是否已满足至少包含一个活跃组件或已勾选且存在历史抽屉组件的导出前提。
    var hasSelectedExportTarget: Bool {
        !selectedWidgetIds.isEmpty || (includeArchived && !currentSnapshot.archivedWidgets.isEmpty)
    }

    /// 返回当前导出按钮被禁用时用于底栏就近提示的单行原因文案，允许导出时返回空值。
    var exportDisabledReason: String? {
        if isWorking {
            return nil
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return PresetSettingsText.exportDisabledNeedName
        }
        if trimmed.count > CoreConstants.presetMaxNameLength {
            return PresetSettingsText.exportNameLengthError
        }
        if !hasSelectedExportTarget {
            return PresetSettingsText.exportDisabledNeedWidget
        }
        return nil
    }

    /// 在 ScrollView 外顶部固定展示成功反馈或诊断错误横幅，避免长表单滚动时被移出视野。
    @ViewBuilder
    private var pinnedStatusBanners: some View {
        if completedFileURL != nil || errorMessage != nil {
            VStack(spacing: 8) {
                if let completedFileURL {
                    exportSuccessBanner(fileURL: completedFileURL)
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

    /// 渲染弹窗顶部标题、副标题与避让透明标题栏交通灯的方案方标图标。
    private var sheetHeader: some View {
        HStack(spacing: 12) {
            SettingsIconBadge(
                symbol: PresetSettingsText.tabSymbol,
                gradient: SettingsBadgeGradient(PresetSettingsText.tabGradient),
                size: .header
            )
            VStack(alignment: .leading, spacing: 2) {
                Text(PresetSettingsText.exportTitle)
                    .font(.system(size: SettingsMetrics.font.hero, weight: .semibold))
                    .foregroundStyle(SettingsTheme.ink)
                Text(PresetSettingsText.exportSubtitle)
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

    /// 渲染随勾选组件实时联动的迷你液态玻璃桌面网格预览卡片。
    private var previewCard: some View {
        let selectedCards = currentSnapshot.widgets
            .filter { selectedWidgetIds.contains($0.id) }
            .map(PresetPreviewCardItem.init(widget:))
        return PresetMiniGridPreview(grid: currentSnapshot.grid, cards: selectedCards, theme: theme)
    }

    /// 渲染底部取消按钮、禁用原因内联提示、导出加载态与双主操作按钮栏。
    private var footerActionBar: some View {
        let canExport = !isWorking && exportDisabledReason == nil
        return VStack(alignment: .leading, spacing: 6) {
            if let reason = exportDisabledReason {
                Text(reason)
                    .font(.system(size: SettingsMetrics.font.mono))
                    .foregroundStyle(SettingsTheme.brewAmber)
            }
            HStack(spacing: 10) {
                Button(completedFileURL == nil ? PresetSettingsText.exportCancelBtn : PresetSettingsText.exportDoneBtn) {
                    onDismiss()
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .secondary))
                .disabled(isWorking)
                .keyboardShortcut(.cancelAction)
                Spacer()
                if isWorking {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text(PresetSettingsText.exportWorkingBtn)
                            .font(.system(size: SettingsMetrics.font.sub, weight: .medium))
                            .foregroundStyle(SettingsTheme.detail)
                    }
                }
                Button(PresetSettingsText.exportSaveLibraryBtn) {
                    performSaveToLibrary()
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .secondary))
                .disabled(!canExport)
                Button(PresetSettingsText.exportSaveFileBtn) {
                    performExportToFile()
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .prominent))
                .disabled(!canExport)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(.horizontal, AppConstants.settingsContentPadding)
        .padding(.vertical, 12)
    }

    /// 同步最新活跃与归档桌面快照、自动剔除已删除组件标识并按需刷新私有数据隐私告警。
    private func refreshActiveSnapshot() {
        let latest = coordinator.stateService.currentSnapshot()
        currentSnapshot = latest
        let validIds = Set(latest.widgets.map(\.id))
        selectedWidgetIds = selectedWidgetIds.intersection(validIds)
        refreshPrivateStateWarnings()
    }

    /// 仅在私有数据选项或勾选组件范围变化时重算导出隐私敏感内容告警列表。
    func refreshPrivateStateWarnings() {
        privateStateWarnings = includeWidgetState
            ? coordinator.scanPrivateStateWarnings(
                for: Array(selectedWidgetIds),
                includeArchived: includeArchived
            )
            : []
    }

    /// 标记当前导出弹窗存在尚未落盘的表单编辑以便窗口切换前提醒用户。
    private func markDraftDirty() {
        if completedFileURL == nil {
            session.hasUncommittedChanges = true
        }
    }

    /// 根据当前表单状态构造强类型 PresetExportRequest。
    private func buildExportRequest() -> PresetExportRequest {
        PresetExportRequest(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            description: descriptionText.isEmpty ? nil : descriptionText,
            author: authorText.isEmpty ? nil : authorText,
            selectedWidgetIds: Array(selectedWidgetIds),
            includeArchivedWidgets: includeArchived,
            includeWidgetState: includeWidgetState,
            includeDefaultAppearance: includeDefaultAppearance,
            includeWallpaper: includeWallpaper
        )
    }

    /// 异步打包当前选择方案并保存到本地方案库，重试前先清空过往结果与报错横幅。
    private func performSaveToLibrary() {
        refreshActiveSnapshot()
        isWorking = true
        errorMessage = nil
        completedFileURL = nil
        completedNotice = nil
        let request = buildExportRequest()
        Task { @MainActor in
            do {
                let summary = try await coordinator.exportToLocalLibrary(request: request)
                completedFileURL = summary.fileURL
                completedNotice = String(format: PresetSettingsText.librarySavedSuccessFormat, summary.name)
                session.hasUncommittedChanges = false
            } catch let domainError as SmartDesktopError {
                errorMessage = domainError.userMessage
            } catch {
                errorMessage = error.localizedDescription
            }
            isWorking = false
        }
    }

    /// 优先以非阻塞 Sheet 形态拉起 NSSavePanel 并异步导出 .sdpreset 文件到指定路径。
    private func performExportToFile() {
        refreshActiveSnapshot()
        let request = buildExportRequest()
        let suggested = PresetCoordinator.makeSafeFileName(from: request.name)
        isWorking = true
        errorMessage = nil
        completedFileURL = nil
        completedNotice = nil
        Task { @MainActor in
            guard let destinationURL = await coordinator.presentSavePanelAsync(
                suggestedFileName: suggested,
                hostWindow: hostWindowProvider()
            ) else {
                isWorking = false
                return
            }
            do {
                let savedURL = try await coordinator.exportToFile(request: request, destinationURL: destinationURL)
                completedFileURL = savedURL
                completedNotice = String(
                    format: PresetSettingsText.libraryExportSuccessFormat,
                    savedURL.lastPathComponent
                )
                session.hasUncommittedChanges = false
            } catch let domainError as SmartDesktopError {
                errorMessage = domainError.userMessage
            } catch {
                errorMessage = error.localizedDescription
            }
            isWorking = false
        }
    }

    /// 根据传入默认名与选中卡片数量推算导出弹窗初始预填方案名称。
    private static func initialPresetName(
        defaultName: String?,
        selectedIds: Set<String>,
        activeWidgets: [WidgetInstance]
    ) -> String {
        if let defaultName, !defaultName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return defaultName
        }
        if selectedIds.count == 1, let onlyId = selectedIds.first,
           let match = activeWidgets.first(where: { $0.id == onlyId }) {
            return match.title
        }
        return selectedIds.count < activeWidgets.count
            ? PresetSettingsText.libraryDefaultSubsetName
            : PresetSettingsText.libraryDefaultDesktopName
    }
}
