// 渲染原生设置窗口的通用分页与本地感知分页详情视图。
import SmartDesktopCore
import SwiftUI

/// 渲染包含 Hero 品牌状态卡、工作区目录管理、默认编辑器与物理键帽热键的通用设置分页。
struct GeneralSettingsView: View {
    let viewModel: SettingsViewModel
    @State private var isHotKeyPopoverPresented: Bool = false

    /// 纵向排布通用分页全部 Apple System Settings 分组卡片。
    var body: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.section.gap) {
            heroBrandCard
            workspaceSection
            efficiencySection
            GeneralDisplayAndPrivacySection(viewModel: viewModel)
            GeneralSoftwareUpdateSection(viewModel: viewModel)
        }
    }

    /// 渲染带 44pt 品牌方标、实时状态胶囊、工作区计数与重新打开引导按钮的 Hero 状态卡。
    private var heroBrandCard: some View {
        let status = viewModel.sensingHeroStatus
        let summary = String(
            format: SettingsText.general.verFmt,
            viewModel.appVersionString,
            viewModel.preferences.workspaceRoots.count
        )
        let heroTint = [
            Color(rgbHex: SettingsColors.grads.brand.0, opacity: 0.07),
            Color(rgbHex: SettingsColors.grads.brand.1, opacity: 0.04),
        ]
        return SettingsGroupCard(heroTintColors: heroTint) {
            HStack(spacing: 14) {
                SettingsIconBadge(
                    symbol: AppConstants.statusBarSymbolActive,
                    gradient: SettingsBadgeGradient(SettingsColors.grads.brand),
                    size: .hero
                )
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(AppConstants.statusBarAccessibilityTitle)
                            .font(.system(size: SettingsMetrics.font.hero, weight: .semibold))
                        StatusPillBadge(text: status.text, tone: status.tone)
                    }
                    Text(summary)
                        .font(.system(size: SettingsMetrics.font.sub))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 12)
                reopenOnboardingButton
            }
            .padding(SettingsMetrics.cardPad.hero)
        }
    }

    /// 渲染 Hero 状态卡右侧的重新打开首次启动引导玻璃胶囊按钮。
    private var reopenOnboardingButton: some View {
        Button {
            viewModel.onReopenOnboarding?()
        } label: {
            Label(SettingsText.general.reopen, systemImage: "sparkles")
        }
        .buttonStyle(SettingsGlassPillButtonStyle(variant: .secondary))
    }

    /// 渲染授权工作区目录分组区块，空态展示精致引导，非空态展示蓝标路径与移除操作。
    private var workspaceSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSectionHeader(SettingsText.general.wsHeader) {
                Button {
                    viewModel.onPickWorkspaceDirectories?()
                } label: {
                    Label(SettingsText.general.addBtn, systemImage: "plus")
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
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
                            viewModel.removeWorkspacePath(path)
                        }
                    }
                }
            }
        }
    }

    /// 渲染尚未授权工作区目录时的居中蓝色文件夹图标与主强调色操作空态。
    private var emptyWorkspaceState: some View {
        VStack(spacing: 8) {
            Image(systemName: "folder.badge.plus")
                .font(.system(size: SettingsMetrics.icons.empty, weight: .light))
                .foregroundStyle(Color(rgbHex: SettingsColors.grads.folder.1))
            Text(SettingsText.general.emptyTitle)
                .font(.system(size: SettingsMetrics.font.body, weight: .medium))
            Text(SettingsText.general.emptySub)
                .font(.system(size: SettingsMetrics.font.sub))
                .foregroundStyle(.secondary)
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
                    .foregroundStyle(.secondary)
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
                            .foregroundStyle(Color.accentColor)
                            .opacity(isSelected ? 1 : 0)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        isSelected ? Color.accentColor.opacity(0.10) : Color.clear,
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

/// 渲染单条带 Apple 文件夹蓝标、波浪号缩短路径与悬停提亮移除按钮的工作区目录行。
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
                    .foregroundStyle(isHovered ? Color.red : Color.secondary)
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

/// 渲染包含感知总览条、四项核心感知开关与两项可选自动化联动的本地感知分页。
struct SensingSettingsView: View {
    let viewModel: SettingsViewModel

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.sdReducedTransparency) private var reducedTransparency

    /// 纵向排布感知总状态条、核心本地感知分组与可选自动化联动分组卡片。
    var body: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.section.gap) {
            summaryCard
            coreCollectorsSection
            optionalAutomationSection
        }
    }

    /// 渲染顶部本地信号感知运行总览与实时在线采集器计数胶囊卡片。
    private var summaryCard: some View {
        let enabled = viewModel.enabledCollectorCount
        let titleFormat = viewModel.isSensingPaused ? SettingsText.sensing.offFmt : SettingsText.sensing.onFmt
        let onlineText = String(format: SettingsText.sensing.onlineFmt, viewModel.onlineCollectorCount)
        let dotHex = viewModel.isSensingPaused ? SettingsColors.statusDot.gray : SettingsColors.statusDot.green
        return SettingsGroupCard {
            HStack(spacing: 12) {
                Circle()
                    .fill(Color(rgbHex: dotHex))
                    .frame(width: SettingsMetrics.icons.dot, height: SettingsMetrics.icons.dot)
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: titleFormat, enabled))
                        .font(.system(size: SettingsMetrics.font.body, weight: .semibold))
                        .monospacedDigit()
                    Text(SettingsText.sensing.privacySub)
                        .font(.system(size: SettingsMetrics.font.mono))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                StatusPillBadge(
                    text: onlineText,
                    tone: viewModel.isSensingPaused ? .neutral : .granted,
                    monospacedText: true
                )
            }
            .padding(.vertical, SettingsMetrics.cardPad.compactV)
            .padding(.horizontal, SettingsMetrics.cardPad.compactH)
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

    /// 渲染任一可选自动化开关开启但未获 AppleEvents 授权时的直达系统权限引导条。
    private var automationGuideBanner: some View {
        let accentBlue = Color(rgbHex: SettingsColors.grads.perm.0)
        let bg = reducedTransparency
            ? Color(rgbHex: colorScheme == .dark ? SettingsColors.pillWarning.rtDBg : SettingsColors.pillWarning.rtLBg)
            : accentBlue.opacity(colorScheme == .dark ? 0.12 : 0.07)
        return HStack(spacing: 10) {
            Image(systemName: "hand.raised.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(accentBlue)
            Text(SettingsText.sensing.guide)
                .font(.system(size: SettingsMetrics.font.mono))
                .foregroundStyle(.secondary)
                .lineLimit(2)
            Spacer(minLength: 8)
            Button(SettingsText.sensing.goPerm) {
                viewModel.selectedTab = .permissions
            }
            .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactAccentOutline))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(bg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .padding(.top, 10)
        .padding(.horizontal, 14)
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
