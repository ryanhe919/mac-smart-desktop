// 渲染 Apple Liquid Glass 风格的桌面方案导出弹窗框架、表单状态管理与导出落盘操作。
import SmartDesktopCore
import SwiftUI

/// 提供桌面整套方案与单卡子集导出表单、实时迷你预览、隐私检测与分享定位反馈的原生弹窗视图。
struct PresetExportSheetView: View {
    let coordinator: PresetCoordinator
    let theme: ThemeState
    let onDismiss: () -> Void

    @State var name: String
    @State var descriptionText: String = ""
    @State var authorText: String = ""
    @State var selectedWidgetIds: Set<String>
    @State var includeArchived: Bool = false
    @State var includeDefaultAppearance: Bool = true
    @State var includeWidgetState: Bool = false
    @State var includeWallpaper: Bool = false
    @State var isWorking: Bool = false
    @State var errorMessage: String?
    @State var completedFileURL: URL?
    @State var completedNotice: String?

    @Environment(\.accessibilityReduceTransparency) private var systemReducedTransparency
    @Environment(\.accessibilityReduceMotion) private var systemReducedMotion

    /// 使用协调器、实时主题与可选预选组件列表和默认名称初始化导出弹窗状态。
    init(
        coordinator: PresetCoordinator,
        theme: ThemeState,
        preselectedWidgetIds: [String]? = nil,
        defaultName: String? = nil,
        onDismiss: @escaping () -> Void
    ) {
        self.coordinator = coordinator
        self.theme = theme
        self.onDismiss = onDismiss
        let snapshot = coordinator.stateService.currentSnapshot()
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
        let resolvedName = Self.initialPresetName(
            defaultName: defaultName,
            selectedIds: initialSelection,
            activeWidgets: snapshot.widgets
        )
        _name = State(initialValue: resolvedName)
    }

    /// 排布顶部标题栏、实时迷你预览、元信息表单、组件清单、隐私开关与底部双主按钮栏。
    var body: some View {
        let reducedTrans = systemReducedTransparency || theme.reducedTransparency
        let reducedMot = systemReducedMotion || theme.reducedMotion
        VStack(spacing: 0) {
            sheetHeader
            Divider().overlay(SettingsTheme.line)
            ScrollView {
                VStack(alignment: .leading, spacing: SettingsMetrics.section.gap) {
                    if let completedFileURL {
                        exportSuccessBanner(fileURL: completedFileURL)
                    }
                    previewCard
                    metadataSection
                    widgetSelectionSection
                    optionsSection
                    privacyPromiseBanner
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

    /// 渲染弹窗顶部标题、副标题与方案方标图标。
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
        .padding(.vertical, 14)
    }

    /// 渲染随勾选组件实时联动的迷你液态玻璃桌面网格预览卡片。
    private var previewCard: some View {
        let snapshot = coordinator.stateService.currentSnapshot()
        let selectedCards = snapshot.widgets
            .filter { selectedWidgetIds.contains($0.id) }
            .map(PresetPreviewCardItem.init(widget:))
        return PresetMiniGridPreview(grid: snapshot.grid, cards: selectedCards, theme: theme)
    }

    /// 渲染弹窗底部取消、保存到本地方案库与导出为文件双主操作栏。
    private var footerActionBar: some View {
        let canExport = !isWorking
            && !selectedWidgetIds.isEmpty
            && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return HStack(spacing: 10) {
            Button(completedFileURL == nil ? PresetSettingsText.exportCancelBtn : PresetSettingsText.exportDoneBtn) {
                onDismiss()
            }
            .buttonStyle(SettingsGlassPillButtonStyle(variant: .secondary))
            Spacer()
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
        }
        .padding(.horizontal, AppConstants.settingsContentPadding)
        .padding(.vertical, 12)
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

    /// 异步打包当前选择方案并保存到本地方案库。
    private func performSaveToLibrary() {
        isWorking = true
        errorMessage = nil
        let request = buildExportRequest()
        Task { @MainActor in
            do {
                let summary = try await coordinator.exportToLocalLibrary(request: request)
                completedFileURL = summary.fileURL
                completedNotice = String(format: PresetSettingsText.librarySavedSuccessFormat, summary.name)
            } catch let domainError as SmartDesktopError {
                errorMessage = domainError.userMessage
            } catch {
                errorMessage = error.localizedDescription
            }
            isWorking = false
        }
    }

    /// 拉起原生 NSSavePanel 并异步导出 .sdpreset 文件到用户指定目录。
    private func performExportToFile() {
        let request = buildExportRequest()
        let suggested = PresetCoordinator.makeSafeFileName(from: request.name)
        guard let destinationURL = coordinator.presentSavePanel(suggestedFileName: suggested) else {
            return
        }
        isWorking = true
        errorMessage = nil
        Task { @MainActor in
            do {
                let savedURL = try await coordinator.exportToFile(request: request, destinationURL: destinationURL)
                completedFileURL = savedURL
                completedNotice = String(
                    format: PresetSettingsText.libraryExportSuccessFormat,
                    savedURL.lastPathComponent
                )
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
