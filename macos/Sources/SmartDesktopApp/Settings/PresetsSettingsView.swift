// 渲染原生设置第 8 分页「方案管理」，展示 Hero 概览、一键撤销横幅与响应式本地方案库卡片。
import SmartDesktopCore
import SwiftUI

/// 渲染遵循 Apple Liquid Glass 视觉规范的本地方案管理、一键应用、分享与撤销分页视图。
struct PresetsSettingsView: View {
    let viewModel: SettingsViewModel

    @State private var renamingPreset: LocalPresetSummary?
    @State private var renameDraft: String = ""
    @State private var renameInlineError: String?
    @State private var deletingPreset: LocalPresetSummary?
    @FocusState private var isRenameFieldFocused: Bool

    /// 纵向排布 Hero 概览卡、可选一键撤销横幅、语义化操作提示与本地方案库列表分区。
    var body: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.section.gap) {
            heroOverviewCard
            if viewModel.canUndoLastPresetImport {
                undoLastImportBanner
            }
            if let notice = viewModel.presetNotice, !notice.isEmpty {
                noticeBanner(text: notice, isError: viewModel.presetNoticeIsError)
            }
            localLibrarySection
        }
        .onAppear {
            guard !viewModel.consumeTabAppearRefreshGuard(for: .presets) else {
                return
            }
            viewModel.refreshLocalPresets()
        }
        .sheet(item: $renamingPreset) { target in
            renamePresetSheet(for: target)
        }
        .alert(
            PresetSettingsText.libraryDeleteConfirmTitle,
            isPresented: Binding(
                get: { deletingPreset != nil },
                set: { if !$0 { deletingPreset = nil } }
            ),
            presenting: deletingPreset
        ) { target in
            Button(PresetSettingsText.exportCancelBtn, role: .cancel) {
                deletingPreset = nil
            }
            Button(PresetSettingsText.libraryActionDelete, role: .destructive) {
                viewModel.deleteLocalPreset(id: target.presetId)
                deletingPreset = nil
            }
        } message: { _ in
            Text(PresetSettingsText.libraryDeleteConfirmMsg)
        }
    }

    /// 渲染顶部方案库 Hero 概览卡与合并去重后的主保存导出操作按钮。
    private var heroOverviewCard: some View {
        SettingsGlassSurfaceCard(
            padding: SettingsMetrics.cardPad.hero,
            cornerRadius: SettingsMetrics.glassSurfaceHeroRadius,
            tint: SettingsTheme.accentBlue
        ) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 12) {
                    SettingsHeroIconTile(
                        symbol: PresetSettingsText.tabSymbol,
                        tint: SettingsTheme.accentBlue
                    )
                    VStack(alignment: .leading, spacing: 4) {
                        Text(PresetSettingsText.heroTitle)
                            .font(.system(size: SettingsMetrics.font.hero, weight: .semibold))
                            .foregroundStyle(SettingsTheme.ink)
                        Text(PresetSettingsText.heroSubtitle)
                            .font(.system(size: SettingsMetrics.font.sub))
                            .foregroundStyle(SettingsTheme.detail)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Button(PresetSettingsText.heroSaveOrExportBtn) {
                    viewModel.openExportPresetSheet(defaultName: nil)
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .prominent))
            }
        }
    }

    /// 当内存中存在最近导入撤销快照时展示醒目的带加载态「撤销最近导入」保护横幅卡片。
    private var undoLastImportBanner: some View {
        let presetTitle = viewModel.lastImportedPresetName ?? PresetSettingsText.libraryDefaultDesktopName
        return SettingsGlassSurfaceCard(
            padding: 14,
            cornerRadius: SettingsMetrics.glassSurfaceCardRadius,
            tint: SettingsTheme.brewAmber,
            isHighlighted: true
        ) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: PresetSettingsText.symbolUndoCircle)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(SettingsTheme.brewAmber)
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: PresetSettingsText.undoBannerTitleFormat, presetTitle))
                        .font(.system(size: SettingsMetrics.font.body, weight: .semibold))
                        .foregroundStyle(SettingsTheme.ink)
                    Text(PresetSettingsText.undoBannerSubtitle)
                        .font(.system(size: SettingsMetrics.font.mono))
                        .foregroundStyle(SettingsTheme.detail)
                }
                Spacer(minLength: 8)
                Button {
                    viewModel.undoLastPresetImport()
                } label: {
                    HStack(spacing: 5) {
                        if viewModel.isUndoingPresetImport {
                            ProgressView().controlSize(.small)
                        }
                        Text(
                            viewModel.isUndoingPresetImport
                                ? PresetSettingsText.importUndoingBtn
                                : PresetSettingsText.undoBannerAction
                        )
                    }
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactAccentOutline))
                .disabled(viewModel.isUndoingPresetImport)
            }
        }
    }

    /// 渲染按成功翡翠绿或错误珊瑚红清晰区分的方案操作状态提示横幅。
    private func noticeBanner(text: String, isError: Bool) -> some View {
        let tint = isError ? SettingsTheme.dangerCoral : SettingsTheme.safeEmerald
        let symbol = isError ? PresetSettingsText.symbolErrorOctagon : PresetSettingsText.symbolCheckCircle
        return SettingsGlassSurfaceCard(
            padding: 10,
            cornerRadius: SettingsMetrics.glassSurfaceCardRadius,
            tint: tint,
            isHighlighted: isError
        ) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .foregroundStyle(tint)
                Text(text)
                    .font(.system(size: SettingsMetrics.font.sub))
                    .foregroundStyle(SettingsTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
            }
        }
    }

    /// 渲染本地方案库列表分区，空态展示引导卡片，非空展示带迷你液态玻璃预览的方案卡片。
    private var localLibrarySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SettingsSectionHeader(PresetSettingsText.librarySectionTitle) {
                Text(String(format: PresetSettingsText.libraryCountFormat, viewModel.localPresets.count))
                    .font(.system(size: SettingsMetrics.font.mono, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(SettingsTheme.detail)
            }
            if viewModel.localPresets.isEmpty {
                emptyLibraryCard
            } else {
                VStack(spacing: 10) {
                    ForEach(viewModel.localPresets) { summary in
                        presetLibraryCard(summary)
                    }
                }
            }
        }
    }

    /// 渲染本地方案库暂无已保存文件时的引导空态玻璃卡片。
    private var emptyLibraryCard: some View {
        SettingsGroupCard {
            VStack(spacing: 8) {
                Image(systemName: PresetSettingsText.symbolEmptyStack)
                    .font(.system(size: SettingsMetrics.icons.empty, weight: .light))
                    .foregroundStyle(SettingsTheme.detail)
                Text(PresetSettingsText.libraryEmptyTitle)
                    .font(.system(size: SettingsMetrics.font.body, weight: .semibold))
                    .foregroundStyle(SettingsTheme.ink)
                Text(PresetSettingsText.libraryEmptySubtitle)
                    .font(.system(size: SettingsMetrics.font.sub))
                    .foregroundStyle(SettingsTheme.detail)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, SettingsMetrics.cardPad.emptyV)
            .padding(.horizontal, SettingsMetrics.cardPad.compactH)
        }
    }

    /// 渲染单套本地方案卡片：左侧等比例迷你网格缩略图，右侧元信息、自动换行徽章与操作组。
    private func presetLibraryCard(_ summary: LocalPresetSummary) -> some View {
        SettingsGlassSurfaceCard(
            padding: 12,
            cornerRadius: SettingsMetrics.glassSurfaceCardRadius
        ) {
            HStack(alignment: .top, spacing: 14) {
                PresetMiniGridPreview(
                    grid: summary.previewGrid,
                    cards: summary.previewCards,
                    theme: viewModel.theme,
                    height: PresetSettingsText.miniPreviewCompactHeight,
                    isCompact: true
                )
                .frame(width: PresetSettingsText.libraryCardPreviewWidth)
                VStack(alignment: .leading, spacing: 6) {
                    presetCardHeaderRow(summary)
                    if let desc = summary.description, !desc.isEmpty {
                        Text(desc)
                            .font(.system(size: SettingsMetrics.font.mono))
                            .foregroundStyle(SettingsTheme.detail)
                            .lineLimit(2)
                    }
                    presetCardBadgesRow(summary)
                    presetCardActionsRow(summary)
                }
            }
        }
    }

    /// 渲染方案卡片标题行与右侧等宽体积及更新时间文本。
    private func presetCardHeaderRow(_ summary: LocalPresetSummary) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(summary.name)
                .font(.system(size: SettingsMetrics.font.body, weight: .semibold))
                .foregroundStyle(SettingsTheme.ink)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(viewModel.formattedPresetSizeAndDate(summary))
                .font(.system(size: SettingsMetrics.font.micro, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(SettingsTheme.detail)
                .lineLimit(1)
        }
    }

    /// 渲染窄窗自动换行的组件数、插件数、壁纸与便签数据微标签集合。
    private func presetCardBadgesRow(_ summary: LocalPresetSummary) -> some View {
        SettingsFlowLayout(spacing: 6) {
            SettingsMicroTag(
                text: String(format: PresetSettingsText.badgeWidgetsFormat, summary.widgetCount),
                tone: .neutral
            )
            if summary.pluginCount > 0 {
                SettingsMicroTag(
                    text: String(format: PresetSettingsText.badgePluginsFormat, summary.pluginCount),
                    tone: .warning
                )
            }
            if summary.hasWallpaper {
                SettingsMicroTag(text: PresetSettingsText.badgeWallpaper, tone: .granted)
            }
            if summary.includesWidgetState {
                SettingsMicroTag(text: PresetSettingsText.badgeState, tone: .warning)
            }
        }
    }

    /// 渲染在 700pt 窄窗下自动优雅换行的方案应用、重命名、导出、分享与删除操作组。
    private func presetCardActionsRow(_ summary: LocalPresetSummary) -> some View {
        SettingsFlowLayout(spacing: 6) {
            Button(PresetSettingsText.libraryActionApply) {
                viewModel.applyLocalPreset(summary)
            }
            .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactProminent))
            Button(PresetSettingsText.libraryActionRename) {
                renameDraft = summary.name
                renameInlineError = nil
                renamingPreset = summary
            }
            .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
            Button(PresetSettingsText.libraryActionExport) {
                viewModel.exportLocalPreset(summary)
            }
            .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
            Button(PresetSettingsText.libraryActionShare) {
                viewModel.shareLocalPreset(summary)
            }
            .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactAccentOutline))
            Button(PresetSettingsText.libraryActionDelete) {
                deletingPreset = summary
            }
            .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactDestructive))
        }
        .padding(.top, 2)
    }

    /// 渲染支持自动聚焦、回车提交、快捷键与 80 字越界内联报错的本地方案重命名弹窗。
    private func renamePresetSheet(for summary: LocalPresetSummary) -> some View {
        let trimmed = renameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(alignment: .leading, spacing: 12) {
            Text(PresetSettingsText.libraryRenameTitle)
                .font(.system(size: SettingsMetrics.font.hero, weight: .semibold))
                .foregroundStyle(SettingsTheme.ink)
            TextField(PresetSettingsText.libraryRenamePlaceholder, text: $renameDraft)
                .textFieldStyle(.roundedBorder)
                .focused($isRenameFieldFocused)
                .onSubmit {
                    submitRename(for: summary)
                }
            renamePresetCounterRow(trimmedCount: trimmed.count)
            renamePresetButtonsRow(for: summary, isSubmitDisabled: trimmed.isEmpty)
        }
        .padding(PresetSettingsText.renameSheetPadding)
        .frame(width: PresetSettingsText.renameSheetWidth)
        .background(SettingsTheme.panel)
        .onAppear {
            isRenameFieldFocused = true
        }
    }

    /// 渲染重命名弹窗中的可选内联错误提示与等宽 80 字实时计数行。
    private func renamePresetCounterRow(trimmedCount: Int) -> some View {
        HStack {
            if let renameInlineError {
                Text(renameInlineError)
                    .font(.system(size: SettingsMetrics.font.micro))
                    .foregroundStyle(SettingsTheme.dangerCoral)
            }
            Spacer()
            Text(
                String(
                    format: PresetSettingsText.exportNameCounterFormat,
                    trimmedCount,
                    CoreConstants.presetMaxNameLength
                )
            )
            .font(.system(size: SettingsMetrics.font.micro, design: .monospaced))
            .monospacedDigit()
            .foregroundStyle(
                trimmedCount > CoreConstants.presetMaxNameLength
                    ? SettingsTheme.dangerCoral
                    : SettingsTheme.detail
            )
        }
    }

    /// 渲染重命名弹窗底部的取消与保存名称操作按钮行。
    private func renamePresetButtonsRow(for summary: LocalPresetSummary, isSubmitDisabled: Bool) -> some View {
        HStack {
            Spacer()
            Button(PresetSettingsText.exportCancelBtn) {
                renamingPreset = nil
            }
            .buttonStyle(SettingsGlassPillButtonStyle(variant: .secondary))
            .keyboardShortcut(.cancelAction)
            Button(PresetSettingsText.libraryRenameConfirm) {
                submitRename(for: summary)
            }
            .buttonStyle(SettingsGlassPillButtonStyle(variant: .prominent))
            .disabled(isSubmitDisabled)
            .keyboardShortcut(.defaultAction)
        }
    }

    /// 校验重命名输入长度并提交重命名，校验或持久化失败时保留弹窗并内联展示错误。
    private func submitRename(for summary: LocalPresetSummary) {
        let trimmed = renameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= CoreConstants.presetMaxNameLength else {
            renameInlineError = PresetSettingsText.exportNameLengthError
            return
        }
        if viewModel.renameLocalPreset(id: summary.presetId, newName: trimmed) {
            renameInlineError = nil
            renamingPreset = nil
        } else {
            renameInlineError = viewModel.presetNotice ?? PresetSettingsText.exportNameLengthError
        }
    }
}
