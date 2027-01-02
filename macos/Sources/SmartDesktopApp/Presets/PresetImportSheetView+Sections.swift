// 扩展 PresetImportSheetView 提供方案概览卡、导入模式卡片、组件审计列表与结果横幅子视图。
import SmartDesktopCore
import SwiftUI

/// 为 PresetImportSheetView 扩展概览、导入模式、组件安全审查与附加选项子视图。
extension PresetImportSheetView {
    /// 渲染包含等比例迷你液态玻璃预览图、方案名称简介与隐私/依赖徽章的顶部概览卡。
    var overviewHeroCard: some View {
        let meta = inspection.bundle.metadata
        let cards = inspection.widgets
            .filter { selectedWidgetKeys.contains($0.entry.presetWidgetKey) && $0.entry.status == .active }
            .map { PresetPreviewCardItem(entry: $0.entry) }
        return SettingsGlassSurfaceCard(padding: 14, cornerRadius: SettingsMetrics.glassSurfaceHeroRadius) {
            VStack(alignment: .leading, spacing: 10) {
                PresetMiniGridPreview(
                    grid: inspection.bundle.layout.grid,
                    cards: cards,
                    theme: theme,
                    wallpaperImageData: inspection.wallpaperImageData
                )
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(meta.name)
                        .font(.system(size: SettingsMetrics.font.hero, weight: .semibold))
                        .foregroundStyle(SettingsTheme.ink)
                    if let author = meta.author, !author.isEmpty {
                        Text("by \(author)")
                            .font(.system(size: SettingsMetrics.font.mono))
                            .foregroundStyle(SettingsTheme.detail)
                    }
                    Spacer()
                    Text("v\(meta.sourceAppVersion)")
                        .font(.system(size: SettingsMetrics.font.mono, design: .monospaced))
                        .foregroundStyle(SettingsTheme.detail)
                }
                if let desc = meta.description, !desc.isEmpty {
                    Text(desc)
                        .font(.system(size: SettingsMetrics.font.sub))
                        .foregroundStyle(SettingsTheme.detail)
                        .fixedSize(horizontal: false, vertical: true)
                }
                overviewMetaBadges(meta: meta)
            }
        }
    }

    /// 渲染替换当前桌面（旧卡安全收纳至抽屉）与追加保留现有（严守锁定锚点）模式选择卡片。
    var importModeSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsSectionHeader(PresetSettingsText.importModeSection)
            HStack(spacing: 10) {
                modeOptionCard(
                    mode: .replaceArchiveExisting,
                    title: PresetSettingsText.importModeReplaceTitle,
                    subtitle: PresetSettingsText.importModeReplaceSub,
                    symbol: PresetSettingsText.symbolModeReplace
                )
                modeOptionCard(
                    mode: .mergeKeepExisting,
                    title: PresetSettingsText.importModeMergeTitle,
                    subtitle: PresetSettingsText.importModeMergeSub,
                    symbol: PresetSettingsText.symbolModeMerge
                )
            }
            if importMode == .mergeKeepExisting, inspection.currentLockedWidgetCount > 0 {
                Text(
                    String(
                        format: PresetSettingsText.importLockedAnchorHintFormat,
                        inspection.currentLockedWidgetCount
                    )
                )
                .font(.system(size: SettingsMetrics.font.mono))
                .foregroundStyle(SettingsTheme.detail)
                .padding(.leading, 4)
            }
        }
    }

    /// 渲染全部待导入组件清单，支持全选/清空、活跃与归档区分、拦截标红禁用与按卡勾选。
    var widgetAuditSection: some View {
        let selectableKeys = Set(inspection.widgets.filter(\.isSelectable).map(\.entry.presetWidgetKey))
        return VStack(alignment: .leading, spacing: 0) {
            SettingsSectionHeader(PresetSettingsText.importWidgetsSection) {
                HStack(spacing: 6) {
                    Text("\(selectedWidgetKeys.count) / \(inspection.selectableWidgetCount)")
                        .font(.system(size: SettingsMetrics.font.mono, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(SettingsTheme.detail)
                    Button(PresetSettingsText.exportSelectAll) {
                        selectedWidgetKeys = selectableKeys
                    }
                    .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
                    .disabled(isFormLocked || selectableKeys.isEmpty)
                    Button(PresetSettingsText.exportSelectNone) {
                        selectedWidgetKeys.removeAll()
                    }
                    .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
                    .disabled(isFormLocked || selectedWidgetKeys.isEmpty)
                }
            }
            SettingsGroupCard {
                ForEach(Array(inspection.widgets.enumerated()), id: \.element.id) { index, widget in
                    widgetAuditRow(widget)
                    if index < inspection.widgets.count - 1 {
                        SettingsInsetDivider(hasIcon: false)
                    }
                }
            }
        }
    }

    /// 渲染应用默认外观、应用壁纸与同步保存到本地方案库三个附加开关卡片。
    @ViewBuilder
    var extraOptionsSection: some View {
        let hasAppearance = inspection.bundle.layout.defaultWidgetAppearance != nil
        let hasWallpaper = inspection.wallpaperImageData != nil
        let showSaveLibrary = !isFromLocalLibrary
        if hasAppearance || hasWallpaper || showSaveLibrary {
            VStack(alignment: .leading, spacing: 0) {
                SettingsSectionHeader(PresetSettingsText.importExtrasSection)
                SettingsGroupCard {
                    if hasAppearance {
                        SettingsRow(
                            iconSymbol: nil,
                            iconGradient: nil,
                            title: PresetSettingsText.importApplyAppearanceTitle
                        ) {
                            Toggle(PresetSettingsText.importApplyAppearanceTitle, isOn: $applyDefaultAppearance)
                                .labelsHidden()
                                .toggleStyle(.switch)
                                .controlSize(.small)
                                .disabled(isFormLocked)
                        }
                        if hasWallpaper || showSaveLibrary {
                            SettingsInsetDivider(hasIcon: false)
                        }
                    }
                    if hasWallpaper {
                        SettingsRow(
                            iconSymbol: nil,
                            iconGradient: nil,
                            title: PresetSettingsText.importApplyWallpaperTitle,
                            subtitle: PresetSettingsText.importApplyWallpaperSub
                        ) {
                            Toggle(PresetSettingsText.importApplyWallpaperTitle, isOn: $applyWallpaper)
                                .labelsHidden()
                                .toggleStyle(.switch)
                                .controlSize(.small)
                                .disabled(isFormLocked)
                        }
                        if showSaveLibrary {
                            SettingsInsetDivider(hasIcon: false)
                        }
                    }
                    if showSaveLibrary {
                        SettingsRow(
                            iconSymbol: nil,
                            iconGradient: nil,
                            title: PresetSettingsText.importSaveLibraryTitle,
                            subtitle: PresetSettingsText.importSaveLibrarySub
                        ) {
                            Toggle(PresetSettingsText.importSaveLibraryTitle, isOn: $saveToLocalLibrary)
                                .labelsHidden()
                                .toggleStyle(.switch)
                                .controlSize(.small)
                                .disabled(isFormLocked)
                        }
                    }
                }
            }
        }
    }

    /// 渲染导入成功后的完整统计明细、待授权插件直达入口、非致命提醒与带加载态的一键撤销横幅。
    func importSuccessBanner(result: PresetImportApplyResult) -> some View {
        let pendingPluginCount = result.installedPluginIds.count + result.pendingToolchainPluginIds.count
        return SettingsGlassSurfaceCard(
            padding: 14,
            cornerRadius: SettingsMetrics.glassSurfaceCardRadius,
            tint: SettingsTheme.safeEmerald,
            isHighlighted: true
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Image(systemName: PresetSettingsText.symbolCheckCircle)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(SettingsTheme.safeEmerald)
                    Text(String(format: PresetSettingsText.importSuccessFormat, result.importedWidgetCount))
                        .font(.system(size: SettingsMetrics.font.body, weight: .semibold))
                        .foregroundStyle(SettingsTheme.ink)
                    Spacer()
                    if coordinator.canUndoLastImport {
                        Button {
                            performUndo()
                        } label: {
                            HStack(spacing: 5) {
                                if isUndoing {
                                    ProgressView().controlSize(.small)
                                }
                                Text(isUndoing ? PresetSettingsText.importUndoingBtn : PresetSettingsText.undoBannerAction)
                            }
                        }
                        .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
                        .disabled(isUndoing)
                    }
                }
                importResultDetailsView(result: result, pendingPluginCount: pendingPluginCount)
                if !importWarnings.isEmpty {
                    importWarningsSubStrip
                }
            }
        }
    }

    /// 渲染溢出归档数与已安装待授权 Rust 插件计数及直达设置页按钮明细行。
    @ViewBuilder
    private func importResultDetailsView(result: PresetImportApplyResult, pendingPluginCount: Int) -> some View {
        if result.overflowArchivedCount > 0 {
            Text(String(format: PresetSettingsText.importOverflowDetailFormat, result.overflowArchivedCount))
                .font(.system(size: SettingsMetrics.font.mono))
                .foregroundStyle(SettingsTheme.detail)
        }
        if pendingPluginCount > 0 {
            HStack(spacing: 8) {
                Text(String(format: PresetSettingsText.importPendingPluginsDetailFormat, pendingPluginCount))
                    .font(.system(size: SettingsMetrics.font.mono))
                    .foregroundStyle(SettingsTheme.detail)
                Spacer(minLength: 4)
                Button(PresetSettingsText.importGoToPluginsBtn) {
                    openRustPluginsSettings()
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactAccentOutline))
                .disabled(isUndoing)
            }
        }
    }

    /// 渲染导入后置壁纸或入库步骤失败时的琥珀色非致命提醒列表。
    private var importWarningsSubStrip: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: PresetSettingsText.symbolWarningTriangle)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(SettingsTheme.brewAmber)
                Text(PresetSettingsText.importNonFatalWarningsHeader)
                    .font(.system(size: SettingsMetrics.font.mono, weight: .semibold))
                    .foregroundStyle(SettingsTheme.brewAmber)
            }
            ForEach(importWarnings, id: \.self) { warning in
                Text("• \(warning)")
                    .font(.system(size: SettingsMetrics.font.micro))
                    .foregroundStyle(SettingsTheme.detail)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.top, 2)
    }

    /// 渲染导入失败时的珊瑚红诊断提示卡。
    func errorBanner(message: String) -> some View {
        SettingsGlassSurfaceCard(
            padding: 12,
            cornerRadius: SettingsMetrics.glassSurfaceCardRadius,
            tint: SettingsTheme.dangerCoral,
            isHighlighted: true
        ) {
            HStack(spacing: 8) {
                Image(systemName: PresetSettingsText.symbolErrorOctagon)
                    .foregroundStyle(SettingsTheme.dangerCoral)
                Text(message)
                    .font(.system(size: SettingsMetrics.font.sub))
                    .foregroundStyle(SettingsTheme.ink)
            }
        }
    }

    /// 渲染方案概览卡底部的组件数、插件数、壁纸与私有数据披露微标签行。
    private func overviewMetaBadges(meta: PresetMetadata) -> some View {
        HStack(spacing: 6) {
            SettingsMicroTag(
                text: String(format: PresetSettingsText.badgeWidgetsFormat, inspection.widgets.count),
                tone: .neutral
            )
            if !inspection.plugins.isEmpty {
                SettingsMicroTag(
                    text: String(format: PresetSettingsText.badgePluginsFormat, inspection.plugins.count),
                    tone: .warning
                )
            }
            if meta.includesWallpaper {
                SettingsMicroTag(text: PresetSettingsText.badgeWallpaper, tone: .granted)
            }
            if meta.includesWidgetState {
                SettingsMicroTag(text: PresetSettingsText.badgeState, tone: .warning)
            }
        }
    }

    /// 渲染单张可点击的导入模式选择液态玻璃卡片。
    private func modeOptionCard(
        mode: PresetImportMode,
        title: String,
        subtitle: String,
        symbol: String
    ) -> some View {
        let isSelected = importMode == mode
        return Button {
            importMode = mode
        } label: {
            SettingsGlassSurfaceCard(
                padding: 12,
                cornerRadius: SettingsMetrics.glassSurfaceCardRadius,
                tint: isSelected ? SettingsTheme.accentBlue : nil,
                isHighlighted: isSelected
            ) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Image(systemName: symbol)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(isSelected ? SettingsTheme.accentBlue : SettingsTheme.detail)
                        Text(title)
                            .font(.system(size: SettingsMetrics.font.body, weight: .semibold))
                            .foregroundStyle(SettingsTheme.ink)
                        Spacer()
                        if isSelected {
                            Image(systemName: PresetSettingsText.symbolCheckCircle)
                                .foregroundStyle(SettingsTheme.accentBlue)
                        }
                    }
                    Text(subtitle)
                        .font(.system(size: SettingsMetrics.font.mono))
                        .foregroundStyle(SettingsTheme.detail)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(isFormLocked)
        .opacity(isFormLocked && !isSelected ? 0.6 : 1.0)
    }

    /// 渲染单个经过零信任审计的小组件勾选行、桌面/归档状态徽章与违规拦截原因明细。
    private func widgetAuditRow(_ widget: PresetInspectedWidget) -> some View {
        let key = widget.entry.presetWidgetKey
        let isSelected = selectedWidgetKeys.contains(key)
        return VStack(alignment: .leading, spacing: 6) {
            Button {
                guard widget.isSelectable, !isFormLocked else {
                    return
                }
                if isSelected {
                    selectedWidgetKeys.remove(key)
                } else {
                    selectedWidgetKeys.insert(key)
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: widgetRowCheckSymbol(isSelectable: widget.isSelectable, isSelected: isSelected))
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(widgetRowCheckColor(isSelectable: widget.isSelectable, isSelected: isSelected))
                    Text(widget.entry.title)
                        .font(.system(size: SettingsMetrics.font.body, weight: .medium))
                        .foregroundStyle(widget.isSelectable ? SettingsTheme.ink : SettingsTheme.detail)
                        .lineLimit(1)
                    SettingsMicroTag(
                        text: widget.entry.status == .archived
                            ? PresetSettingsText.importArchivedBadge
                            : PresetSettingsText.importActiveBadge,
                        tone: widget.entry.status == .archived ? .muted : .neutral
                    )
                    SettingsMicroTag(
                        text: widget.entry.renderMode == .sandbox
                            ? PresetSettingsText.importSandboxBadge
                            : PresetSettingsText.importSchemaBadge,
                        tone: widget.entry.renderMode == .sandbox ? .warning : .neutral
                    )
                    if widget.hasPrivateState {
                        SettingsMicroTag(text: PresetSettingsText.importPrivateStateBadge, tone: .warning)
                    }
                    Spacer()
                    StatusPillBadge(
                        text: widget.isSelectable
                            ? PresetSettingsText.importAuditPassedBadge
                            : PresetSettingsText.importAuditBlockedBadge,
                        tone: widget.isSelectable ? .granted : .danger
                    )
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!widget.isSelectable || isFormLocked)
            widgetBlockedReasonsView(for: widget)
        }
        .padding(.horizontal, SettingsMetrics.row.hPad)
        .padding(.vertical, 9)
    }

    /// 当小组件自身沙箱审计失败或所绑定 Rust 插件未通过审计时展示红色原因说明。
    @ViewBuilder
    private func widgetBlockedReasonsView(for widget: PresetInspectedWidget) -> some View {
        if case let .blocked(reasons) = widget.auditStatus {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(reasons, id: \.self) { reason in
                    Text("• \(reason)")
                        .font(.system(size: SettingsMetrics.font.micro))
                        .foregroundStyle(SettingsTheme.dangerCoral)
                }
            }
            .padding(.leading, PresetSettingsText.sheetBlockedReasonLeadingPad)
        } else if widget.boundPluginBlocked {
            Text(PresetSettingsText.importBoundPluginBlockedReason)
                .font(.system(size: SettingsMetrics.font.micro))
                .foregroundStyle(SettingsTheme.dangerCoral)
                .padding(.leading, PresetSettingsText.sheetBlockedReasonLeadingPad)
        }
    }

    /// 返回组件审计行的勾选或禁用系统图标名称。
    private func widgetRowCheckSymbol(isSelectable: Bool, isSelected: Bool) -> String {
        guard isSelectable else {
            return PresetSettingsText.symbolNoSign
        }
        return isSelected ? PresetSettingsText.symbolCheckCircle : PresetSettingsText.symbolCircle
    }

    /// 返回组件审计行的勾选或禁用图标颜色。
    private func widgetRowCheckColor(isSelectable: Bool, isSelected: Bool) -> Color {
        guard isSelectable else {
            return SettingsTheme.dangerCoral
        }
        return isSelected ? SettingsTheme.accentBlue : SettingsTheme.detail
    }
}
