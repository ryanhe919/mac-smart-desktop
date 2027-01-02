// 渲染原生设置窗口的通用分页与本地感知分页详情视图。
import SmartDesktopCore
import SwiftUI

/// 渲染包含 GlassSurfaceCard 品牌状态卡、工作区目录、默认编辑器与物理键帽热键的通用设置分页。
struct GeneralSettingsView: View {
    let viewModel: SettingsViewModel
    @State private var isHotKeyPopoverPresented: Bool = false
    @State private var pendingRemoveWorkspacePath: String?

    /// 纵向排布通用分页全部 OhMyMac 风格分组卡片并挂载工作区移除二次确认与更新滚动锚点。
    var body: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.section.gap) {
            heroBrandCard
            workspaceSection
            efficiencySection
            GeneralDisplayAndPrivacySection(viewModel: viewModel)
            GeneralSoftwareUpdateSection(viewModel: viewModel)
                .id(SettingsMetrics.softwareUpdateSectionAnchorId)
        }
        .alert(
            SettingsText.workspaceRemoveAlertTitle,
            isPresented: Binding(
                get: { pendingRemoveWorkspacePath != nil },
                set: { if !$0 { pendingRemoveWorkspacePath = nil } }
            ),
            presenting: pendingRemoveWorkspacePath
        ) { targetPath in
            Button(SettingsText.cancelButton, role: .cancel) {
                pendingRemoveWorkspacePath = nil
            }
            Button(SettingsText.workspaceRemoveConfirmButton, role: .destructive) {
                viewModel.removeWorkspacePath(targetPath)
                pendingRemoveWorkspacePath = nil
            }
        } message: { targetPath in
            Text(
                String(
                    format: SettingsText.workspaceRemoveAlertMessageFormat,
                    URL(fileURLWithPath: targetPath).lastPathComponent
                )
            )
        }
    }

    /// 渲染带 44pt 玻璃气泡品牌图标、实时状态胶囊、工作区计数与引导入口的 Hero 概览卡。
    private var heroBrandCard: some View {
        let status = viewModel.sensingHeroStatus
        let summary = String(
            format: SettingsText.general.verFmt,
            viewModel.appVersionString,
            viewModel.preferences.workspaceRoots.count
        )
        return SettingsGlassSurfaceCard(
            padding: SettingsMetrics.cardPad.hero,
            cornerRadius: SettingsMetrics.glassSurfaceHeroRadius,
            tint: SettingsTheme.accentBlue
        ) {
            HStack(spacing: 14) {
                SettingsHeroIconTile(
                    symbol: AppConstants.statusBarSymbolActive,
                    tint: SettingsTheme.accentBlue
                )
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(AppConstants.statusBarAccessibilityTitle)
                            .font(.system(size: SettingsMetrics.font.hero, weight: .semibold))
                            .foregroundStyle(SettingsTheme.ink)
                        StatusPillBadge(text: status.text, tone: status.tone)
                    }
                    Text(summary)
                        .font(.system(size: SettingsMetrics.font.sub, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(SettingsTheme.detail)
                }
                Spacer(minLength: 12)
                reopenOnboardingButton
            }
        }
    }

    /// 渲染 Hero 状态卡右侧的重新打开首次启动引导次级磨砂胶囊按钮。
    private var reopenOnboardingButton: some View {
        Button {
            viewModel.onReopenOnboarding?()
        } label: {
            Label(SettingsText.general.reopen, systemImage: "sparkles")
        }
        .buttonStyle(SettingsGlassPillButtonStyle(variant: .secondary))
    }

    /// 渲染授权工作区目录分组区块，空态展示精致引导，非空态展示路径列表与移除操作。
    private var workspaceSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSectionHeader(SettingsText.general.wsHeader) {
                Button {
                    viewModel.onPickWorkspaceDirectories?()
                } label: {
                    Label(SettingsText.general.addBtn, systemImage: "plus")
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactProminent))
            }
            SettingsGroupCard {
                if viewModel.preferences.workspaceRoots.isEmpty {
                    emptyWorkspaceState
                } else {
                    ForEach(Array(viewModel.preferences.workspaceRoots.enumerated()), id: \.element) { idx, path in
                        if idx > 0 {
                            SettingsInsetDivider(hasIcon: true)
                        }
                        WorkspaceDirectoryRow(
                            folderName: URL(fileURLWithPath: path).lastPathComponent,
                            shortPath: viewModel.abbreviatedHomePath(path)
                        ) {
                            pendingRemoveWorkspacePath = path
                        }
                    }
                }
            }
        }
    }

    /// 渲染尚未授权工作区目录时的居中蓝色文件夹图标与蓝宝石主操作空态。
    private var emptyWorkspaceState: some View {
        VStack(spacing: 8) {
            SettingsHeroIconTile(symbol: "folder.badge.plus", tint: SettingsTheme.accentBlue)
            Text(SettingsText.general.emptyTitle)
                .font(.system(size: SettingsMetrics.font.body, weight: .semibold))
                .foregroundStyle(SettingsTheme.ink)
            Text(SettingsText.general.emptySub)
                .font(.system(size: SettingsMetrics.font.sub))
                .foregroundStyle(SettingsTheme.detail)
                .multilineTextAlignment(.center)
            Button(SettingsText.general.emptyCTA) {
                viewModel.onPickWorkspaceDirectories?()
            }
            .buttonStyle(SettingsGlassPillButtonStyle(variant: .prominent))
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, SettingsMetrics.cardPad.emptyV)
        .padding(.horizontal, SettingsMetrics.cardPad.hero)
    }

    /// 渲染默认代码编辑器下拉选择与物理微凸键帽 HUD 快捷键配置分组卡片。
    private var efficiencySection: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSectionHeader(SettingsText.general.effHeader)
            SettingsGroupCard {
                SettingsRow(
                    iconSymbol: "chevron.left.forwardslash.chevron.right",
                    iconGradient: SettingsBadgeGradient(SettingsColors.grads.ai),
                    title: SettingsText.general.editorTitle,
                    subtitle: SettingsText.general.editorSub
                ) {
                    Picker("", selection: editorBinding) {
                        ForEach(AppConstants.settingsEditorOptions, id: \.id) { option in
                            Text(option.label).tag(option.id)
                        }
                    }
                    .labelsHidden()
                    .frame(width: SettingsMetrics.ctrl.editorW)
                }
                SettingsInsetDivider(hasIcon: true)
                SettingsRow(
                    iconSymbol: "command",
                    iconGradient: SettingsBadgeGradient(SettingsColors.grads.general),
                    title: SettingsText.general.hotKeyTitle,
                    subtitle: SettingsText.general.hotKeySub
                ) {
                    hotKeyPresetMenu
                }
            }
        }
    }

    /// 渲染以物理微凸键帽为触发器并弹出原生键帽列表 Popover 的快捷键切换控件。
    private var hotKeyPresetMenu: some View {
        let currentName = viewModel.preferences.hudHotKeyPreset.displayName
        return Button {
            isHotKeyPopoverPresented.toggle()
        } label: {
            HStack(spacing: 6) {
                HotKeyKeycapView(preset: viewModel.preferences.hudHotKeyPreset)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(SettingsTheme.detail)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(SettingsText.general.hotKeyTitle)，\(currentName)")
        .popover(isPresented: $isHotKeyPopoverPresented, arrowEdge: .bottom) {
            hotKeyPopoverList
        }
    }

    /// 渲染列出四组完整物理微凸键帽预设及选中蓝色对勾的原生弹出选择面板。
    private var hotKeyPopoverList: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(HUDHotKeyPreset.allCases) { preset in
                let isSelected = preset == viewModel.preferences.hudHotKeyPreset
                Button {
                    viewModel.setHotKeyPreset(preset)
                    isHotKeyPopoverPresented = false
                } label: {
                    HStack(spacing: 12) {
                        HotKeyKeycapView(preset: preset)
                        Spacer(minLength: 8)
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(SettingsTheme.accentBlue)
                            .opacity(isSelected ? 1 : 0)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        isSelected ? SettingsTheme.selection : Color.clear,
                        in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(preset.displayName)\(isSelected ? "，已选中" : "")")
            }
        }
        .padding(8)
        .frame(minWidth: 196)
    }

    /// 创建绑定至用户默认代码编辑器标识的双向绑定。
    private var editorBinding: Binding<String> {
        Binding(
            get: { viewModel.preferences.preferredEditorId ?? AppConstants.settingsEditorAutoTag },
            set: { viewModel.setPreferredEditorTag($0) }
        )
    }
}

/// 渲染单条带文件夹方标、波浪号缩短路径与悬停珊瑚红移除按钮的工作区目录行。
private struct WorkspaceDirectoryRow: View {
    let folderName: String
    let shortPath: String
    let onRemove: () -> Void

    @State private var isHovered: Bool = false

    /// 排布工作区文件夹方标、目录名与等宽缩短路径及右侧移除图标按钮。
    var body: some View {
        SettingsRow(
            iconSymbol: "folder.fill",
            iconGradient: SettingsBadgeGradient(SettingsColors.grads.folder),
            title: folderName,
            subtitle: shortPath,
            subtitleMonospaced: true
        ) {
            Button(action: onRemove) {
                Image(systemName: AppConstants.settingsWorkspaceRemoveSymbol)
                    .font(.system(size: 15))
                    .foregroundStyle(isHovered ? SettingsTheme.dangerCoral : SettingsTheme.detail)
                    .opacity(isHovered ? 1.0 : 0.45)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("移除工作区 \(folderName)")
        }
        .onHover { hovering in
            isHovered = hovering
        }
    }
}

/// 渲染包含翡翠玻璃 Hero 概览卡、四项核心感知开关与两项可选自动化联动的本地感知分页。
struct SensingSettingsView: View {
    let viewModel: SettingsViewModel

    @Environment(\.sdReducedTransparency) private var reducedTransparency

    /// 纵向排布感知总状态 Hero 卡、可选刷新反馈、核心本地感知与可选自动化联动分组卡片。
    var body: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.section.gap) {
            summaryCard
            if let notice = viewModel.sensingRefreshNotice, !notice.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(SettingsTheme.safeEmerald)
                    Text(notice)
                        .font(.system(size: SettingsMetrics.font.mono))
                        .foregroundStyle(SettingsTheme.detail)
                }
                .padding(.horizontal, SettingsMetrics.section.headerLead)
            }
            coreCollectorsSection
            optionalAutomationSection
        }
    }

    /// 渲染顶部翡翠绿玻璃气泡图标与实时在线采集器计数胶囊 Hero 概览卡。
    private var summaryCard: some View {
        let enabled = viewModel.enabledCollectorCount
        let titleFormat = viewModel.isSensingPaused ? SettingsText.sensing.offFmt : SettingsText.sensing.onFmt
        let onlineText = String(format: SettingsText.sensing.onlineFmt, viewModel.onlineCollectorCount)
        let heroTint = viewModel.isSensingPaused ? SettingsTheme.detail : SettingsTheme.safeEmerald
        return SettingsGlassSurfaceCard(
            padding: SettingsMetrics.cardPad.hero,
            cornerRadius: SettingsMetrics.glassSurfaceHeroRadius,
            tint: heroTint
        ) {
            HStack(spacing: 14) {
                SettingsHeroIconTile(
                    symbol: SettingsText.tabSymbols.sensing,
                    tint: heroTint
                )
                VStack(alignment: .leading, spacing: 3) {
                    Text(String(format: titleFormat, enabled))
                        .font(.system(size: SettingsMetrics.font.hero, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(SettingsTheme.ink)
                    Text(SettingsText.sensing.privacySub)
                        .font(.system(size: SettingsMetrics.font.sub))
                        .foregroundStyle(SettingsTheme.detail)
                }
                Spacer(minLength: 8)
                StatusPillBadge(
                    text: onlineText,
                    tone: viewModel.isSensingPaused ? .neutral : .granted,
                    monospacedText: true
                )
            }
        }
    }

    /// 渲染项目 Git、本地端口、下载截图与活跃应用四项核心只读感知开关卡片。
    private var coreCollectorsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSectionHeader(SettingsText.sensing.coreHeader)
            SettingsGroupCard {
                collectorToggleRow(
                    symbol: "folder.badge.gearshape", gradient: SettingsColors.grads.git,
                    title: SettingsText.collectors.gitT, subtitle: SettingsText.collectors.gitS,
                    keyPath: \.enableProjectGit
                )
                SettingsInsetDivider(hasIcon: true)
                collectorToggleRow(
                    symbol: "network", gradient: SettingsColors.grads.sensing,
                    title: SettingsText.collectors.portT, subtitle: SettingsText.collectors.portS,
                    keyPath: \.enableDevPorts
                )
                SettingsInsetDivider(hasIcon: true)
                collectorToggleRow(
                    symbol: "tray.and.arrow.down.fill", gradient: SettingsColors.grads.inbox,
                    title: SettingsText.collectors.inboxT, subtitle: SettingsText.collectors.inboxS,
                    keyPath: \.enableInbox
                )
                SettingsInsetDivider(hasIcon: true)
                collectorToggleRow(
                    symbol: "macwindow.on.rectangle", gradient: SettingsColors.grads.ai,
                    title: SettingsText.collectors.appT, subtitle: SettingsText.collectors.appS,
                    keyPath: \.enableActiveApp
                )
            }
        }
    }

    /// 渲染 iTerm2 与 Chrome 两项可选自动化联动开关及未授权时底部权限引导条。
    private var optionalAutomationSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSectionHeader(SettingsText.sensing.autoHeader)
            SettingsGroupCard {
                collectorToggleRow(
                    symbol: "terminal.fill", gradient: SettingsColors.grads.term,
                    title: SettingsText.collectors.itermT, subtitle: SettingsText.collectors.itermS,
                    microTag: SettingsText.sensing.autoBadge, keyPath: \.enableITerm2
                )
                SettingsInsetDivider(hasIcon: true)
                collectorToggleRow(
                    symbol: "globe", gradient: SettingsColors.grads.appear,
                    title: SettingsText.collectors.chromeT, subtitle: SettingsText.collectors.chromeS,
                    microTag: SettingsText.sensing.autoBadge, keyPath: \.enableChrome
                )
                if viewModel.permissions.hasUngrantedAutomation(for: viewModel.preferences) {
                    automationGuideBanner
                }
            }
        }
    }

    /// 渲染任一可选自动化开关开启但未获 AppleEvents 授权时的柔蓝内衬权限引导条。
    private var automationGuideBanner: some View {
        let shape = RoundedRectangle(cornerRadius: SettingsMetrics.commandBoxCornerRadius, style: .continuous)
        return HStack(spacing: 10) {
            Image(systemName: "hand.raised.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(SettingsTheme.accentBlue)
            Text(SettingsText.sensing.guide)
                .font(.system(size: SettingsMetrics.font.mono))
                .foregroundStyle(SettingsTheme.detail)
                .lineLimit(2)
            Spacer(minLength: 8)
            Button(SettingsText.sensing.goPerm) {
                viewModel.selectedTab = .permissions
            }
            .buttonStyle(SettingsGlassPillButtonStyle(variant: .link))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(reducedTransparency ? SettingsTheme.field : SettingsTheme.selection.opacity(0.65), in: shape)
        .overlay(shape.strokeBorder(SettingsTheme.edge, lineWidth: 0.5))
        .padding(.top, 8)
        .padding(.horizontal, SettingsMetrics.row.hPad)
        .padding(.bottom, 12)
    }

    /// 渲染单项带 Apple 方标、说明、可选微标签与右侧小型拨动开关的采集器行。
    private func collectorToggleRow(
        symbol: String,
        gradient: (UInt32, UInt32),
        title: String,
        subtitle: String,
        microTag: String? = nil,
        keyPath: WritableKeyPath<UserPreferences, Bool>
    ) -> some View {
        SettingsRow(
            iconSymbol: symbol,
            iconGradient: SettingsBadgeGradient(gradient),
            title: title,
            microTag: microTag,
            microTagTone: .warning,
            subtitle: subtitle
        ) {
            Toggle(title, isOn: collectorBinding(keyPath))
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        }
    }

    /// 为指定采集器开关属性键路径创建即时落盘提交的双向绑定。
    private func collectorBinding(_ keyPath: WritableKeyPath<UserPreferences, Bool>) -> Binding<Bool> {
        Binding(
            get: { viewModel.preferences[keyPath: keyPath] },
            set: { viewModel.setCollectorFlag(keyPath, enabled: $0) }
        )
    }
}
