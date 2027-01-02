// 扩展 PresetExportSheetView 提供元信息表单、逐卡勾选清单、隐私告警与成功反馈子视图。
import SmartDesktopCore
import SwiftUI

/// 为 PresetExportSheetView 扩展表单、组件勾选、隐私扫描与反馈横幅子分区视图。
extension PresetExportSheetView {
    /// 渲染方案名称（含 80 字实时计数）、简介与可选署名输入表单卡片。
    var metadataSection: some View {
        SettingsGroupCard {
            VStack(alignment: .leading, spacing: 10) {
                nameFieldRow
                SettingsInsetDivider(hasIcon: false)
                formFieldRow(
                    label: PresetSettingsText.exportDescLabel,
                    placeholder: PresetSettingsText.exportDescPlaceholder,
                    text: $descriptionText
                )
                SettingsInsetDivider(hasIcon: false)
                formFieldRow(
                    label: PresetSettingsText.exportAuthorLabel,
                    placeholder: PresetSettingsText.exportAuthorPlaceholder,
                    text: $authorText
                )
            }
            .padding(.vertical, 10)
        }
    }

    /// 渲染带 80 字上限等宽计数提示的方案名称输入行。
    private var nameFieldRow: some View {
        HStack(spacing: 12) {
            Text(PresetSettingsText.exportNameLabel)
                .font(.system(size: SettingsMetrics.font.body, weight: .medium))
                .foregroundStyle(SettingsTheme.ink)
                .frame(width: PresetSettingsText.sheetFormLabelWidth, alignment: .leading)
            TextField(PresetSettingsText.exportNamePlaceholder, text: $name)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: SettingsMetrics.font.body))
            Text(
                String(
                    format: PresetSettingsText.exportNameCounterFormat,
                    name.count,
                    CoreConstants.presetMaxNameLength
                )
            )
            .font(.system(size: SettingsMetrics.font.micro, design: .monospaced))
            .monospacedDigit()
            .foregroundStyle(name.count >= CoreConstants.presetMaxNameLength ? SettingsTheme.brewAmber : SettingsTheme.detail)
        }
        .padding(.horizontal, SettingsMetrics.row.hPad)
    }

    /// 渲染可逐卡勾选的当前桌面活跃小组件清单，活跃数为零时展示友好空态指引。
    var widgetSelectionSection: some View {
        let activeWidgets = currentSnapshot.widgets
        let archivedCount = currentSnapshot.archivedWidgets.count
        return VStack(alignment: .leading, spacing: 0) {
            SettingsSectionHeader(PresetSettingsText.exportWidgetsSection) {
                if !activeWidgets.isEmpty {
                    HStack(spacing: 6) {
                        Button(PresetSettingsText.exportSelectAll) {
                            selectedWidgetIds = Set(activeWidgets.map(\.id))
                        }
                        .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
                        Button(PresetSettingsText.exportSelectNone) {
                            selectedWidgetIds.removeAll()
                        }
                        .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
                    }
                }
            }
            SettingsGroupCard {
                if activeWidgets.isEmpty {
                    emptyActiveWidgetsHint(archivedCount: archivedCount)
                } else {
                    ForEach(Array(activeWidgets.enumerated()), id: \.element.id) { index, widget in
                        widgetSelectionRow(widget)
                        if index < activeWidgets.count - 1 {
                            SettingsInsetDivider(hasIcon: false)
                        }
                    }
                }
            }
        }
    }

    /// 渲染桌面当前零活跃组件时的居中友好空态与归档导出提示。
    private func emptyActiveWidgetsHint(archivedCount: Int) -> some View {
        VStack(spacing: 6) {
            Text(PresetSettingsText.exportEmptyActiveTitle)
                .font(.system(size: SettingsMetrics.font.body, weight: .semibold))
                .foregroundStyle(SettingsTheme.ink)
            Text(
                archivedCount > 0
                    ? PresetSettingsText.exportEmptyActiveWithArchiveSub
                    : PresetSettingsText.exportEmptyActiveNoArchiveSub
            )
            .font(.system(size: SettingsMetrics.font.sub))
            .foregroundStyle(SettingsTheme.detail)
            .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
        .padding(.horizontal, SettingsMetrics.row.hPad)
    }

    /// 渲染历史抽屉、默认外观、私有数据（含实时隐私告警）与壁纸打包开关卡片。
    var optionsSection: some View {
        let archivedCount = currentSnapshot.archivedWidgets.count
        let stateWarnings = includeWidgetState
            ? coordinator.scanPrivateStateWarnings(for: Array(selectedWidgetIds), includeArchived: includeArchived)
            : []
        return VStack(alignment: .leading, spacing: 8) {
            SettingsSectionHeader(PresetSettingsText.exportOptionsSection)
            SettingsGroupCard {
                if archivedCount > 0 {
                    toggleOptionRow(
                        title: "\(PresetSettingsText.exportIncludeArchivedTitle)（\(archivedCount)）",
                        subtitle: PresetSettingsText.exportIncludeArchivedSub,
                        isOn: $includeArchived
                    )
                    SettingsInsetDivider(hasIcon: false)
                }
                toggleOptionRow(
                    title: PresetSettingsText.exportIncludeDefaultAppTitle,
                    subtitle: PresetSettingsText.exportIncludeDefaultAppSub,
                    isOn: $includeDefaultAppearance
                )
                SettingsInsetDivider(hasIcon: false)
                toggleOptionRow(
                    title: PresetSettingsText.exportIncludeStateTitle,
                    subtitle: PresetSettingsText.exportIncludeStateSub,
                    isOn: $includeWidgetState
                )
                SettingsInsetDivider(hasIcon: false)
                toggleOptionRow(
                    title: PresetSettingsText.exportIncludeWallpaperTitle,
                    subtitle: PresetSettingsText.exportIncludeWallpaperSub,
                    isOn: $includeWallpaper
                )
            }
            if !stateWarnings.isEmpty {
                privacyWarningCard(warnings: stateWarnings)
            }
        }
    }

    /// 渲染底部隐私保护边界承诺说明条。
    var privacyPromiseBanner: some View {
        SettingsGlassSurfaceCard(
            padding: 12,
            cornerRadius: SettingsMetrics.glassSurfaceCardRadius,
            tint: SettingsTheme.safeEmerald
        ) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: PresetSettingsText.symbolCheckShield)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(SettingsTheme.safeEmerald)
                Text(PresetSettingsText.exportPrivacyPromise)
                    .font(.system(size: SettingsMetrics.font.mono))
                    .foregroundStyle(SettingsTheme.detail)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// 渲染导出或入库完成后的成功反馈卡片，支持在访达定位或调起隔空投送分享。
    func exportSuccessBanner(fileURL: URL) -> some View {
        SettingsGlassSurfaceCard(
            padding: 14,
            cornerRadius: SettingsMetrics.glassSurfaceCardRadius,
            tint: SettingsTheme.safeEmerald,
            isHighlighted: true
        ) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: PresetSettingsText.symbolCheckCircle)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(SettingsTheme.safeEmerald)
                    Text(completedNotice ?? PresetSettingsText.exportSuccessTitle)
                        .font(.system(size: SettingsMetrics.font.body, weight: .semibold))
                        .foregroundStyle(SettingsTheme.ink)
                }
                HStack(spacing: 8) {
                    Button(PresetSettingsText.exportSuccessRevealBtn) {
                        coordinator.revealInFinder(fileURL: fileURL)
                    }
                    .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
                    Button(PresetSettingsText.exportSuccessShareBtn) {
                        coordinator.sharePresetFile(at: fileURL)
                    }
                    .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactAccentOutline))
                }
            }
        }
    }

    /// 渲染导出失败时的珊瑚红诊断错误提示卡。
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

    /// 渲染单行表单标签与胶囊底衬文本输入框。
    private func formFieldRow(label: String, placeholder: String, text: Binding<String>) -> some View {
        HStack(spacing: 12) {
            Text(label)
                .font(.system(size: SettingsMetrics.font.body, weight: .medium))
                .foregroundStyle(SettingsTheme.ink)
                .frame(width: PresetSettingsText.sheetFormLabelWidth, alignment: .leading)
            TextField(placeholder, text: text)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: SettingsMetrics.font.body))
        }
        .padding(.horizontal, SettingsMetrics.row.hPad)
    }

    /// 渲染单个可勾选小组件行，展示模式、网格尺寸、背景图与绑定插件微标签。
    private func widgetSelectionRow(_ widget: WidgetInstance) -> some View {
        let isSelected = selectedWidgetIds.contains(widget.id)
        return Button {
            if isSelected {
                selectedWidgetIds.remove(widget.id)
            } else {
                selectedWidgetIds.insert(widget.id)
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: isSelected ? PresetSettingsText.symbolCheckCircle : PresetSettingsText.symbolCircle)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(isSelected ? SettingsTheme.accentBlue : SettingsTheme.detail)
                Text(widget.title)
                    .font(.system(size: SettingsMetrics.font.body, weight: .medium))
                    .foregroundStyle(SettingsTheme.ink)
                    .lineLimit(1)
                SettingsMicroTag(
                    text: widget.renderMode == .sandbox
                        ? PresetSettingsText.importSandboxBadge
                        : PresetSettingsText.importSchemaBadge,
                    tone: widget.renderMode == .sandbox ? .warning : .neutral
                )
                if widget.pluginId != nil {
                    SettingsMicroTag(text: PresetSettingsText.importPluginBadge, tone: .granted)
                }
                if widget.appearance?.referencedBackdropAssetRef != nil {
                    SettingsMicroTag(text: PresetSettingsText.exportBackdropBadge, tone: .neutral)
                }
                Spacer()
                Text("\(widget.grid.w)×\(widget.grid.h)")
                    .font(.system(size: SettingsMetrics.font.mono, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(SettingsTheme.detail)
            }
            .padding(.horizontal, SettingsMetrics.row.hPad)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// 渲染单行开关选项设置行。
    private func toggleOptionRow(title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        SettingsRow(iconSymbol: nil, iconGradient: nil, title: title, subtitle: subtitle) {
            Toggle(title, isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
    }

    /// 渲染检测到待导出私有数据含敏感路径或密钥时的琥珀高亮告警卡片。
    private func privacyWarningCard(warnings: [String]) -> some View {
        SettingsGlassSurfaceCard(
            padding: 12,
            cornerRadius: SettingsMetrics.glassSurfaceCardRadius,
            tint: SettingsTheme.brewAmber,
            isHighlighted: true
        ) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: PresetSettingsText.symbolWarningTriangle)
                        .foregroundStyle(SettingsTheme.brewAmber)
                    Text(PresetSettingsText.exportPrivacyWarningTitle)
                        .font(.system(size: SettingsMetrics.font.sub, weight: .semibold))
                        .foregroundStyle(SettingsTheme.ink)
                }
                ForEach(warnings, id: \.self) { warning in
                    Text("• \(warning)")
                        .font(.system(size: SettingsMetrics.font.mono))
                        .foregroundStyle(SettingsTheme.detail)
                }
            }
        }
    }
}
