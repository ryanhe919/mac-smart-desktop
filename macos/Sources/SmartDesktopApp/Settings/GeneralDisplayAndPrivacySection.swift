// 渲染通用设置分页中的开机自启、一键隐身、镜像自动隐身与多显示器策略分组卡片。
import SmartDesktopCore
import SwiftUI

/// 渲染通用设置页的启动隐私控制与多显示器布局两个 Apple 风格分组卡片。
struct GeneralDisplayAndPrivacySection: View {
    let viewModel: SettingsViewModel
    @State private var isStealthHotKeyPopoverPresented: Bool = false

    /// 纵向排布启动隐私控制卡片与多显示器布局卡片。
    var body: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.section.gap) {
            startupAndPrivacySection
            displayLayoutSection
        }
    }

    /// 渲染登录时自动启动、一键隐身快捷键与镜像自动隐身分组卡片。
    private var startupAndPrivacySection: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSectionHeader(ConvenienceSettingsText.startupPrivacyHeader)
            SettingsGroupCard {
                launchAtLoginRow
                if let notice = viewModel.launchAtLoginNotice, !notice.isEmpty {
                    launchAtLoginNoticeRow(notice)
                }
                SettingsInsetDivider(hasIcon: true)
                stealthHotKeyRow
                SettingsInsetDivider(hasIcon: true)
                autoHideMirroringRow
            }
        }
    }

    /// 渲染桌面画布显示器选择与 HUD 跟随鼠标所在屏幕分组卡片。
    private var displayLayoutSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSectionHeader(ConvenienceSettingsText.displayHeader)
            SettingsGroupCard {
                preferredDisplayRow
                SettingsInsetDivider(hasIcon: true)
                hudFollowsMouseRow
            }
        }
    }

    /// 渲染登录时自动启动设置行及右侧小型拨动开关。
    private var launchAtLoginRow: some View {
        SettingsRow(
            iconSymbol: ConvenienceSettingsText.symbolLaunchAtLogin,
            iconGradient: SettingsBadgeGradient(SettingsColors.grads.sensing),
            title: ConvenienceSettingsText.launchAtLoginTitle,
            subtitle: ConvenienceSettingsText.launchAtLoginSub
        ) {
            Toggle(ConvenienceSettingsText.launchAtLoginTitle, isOn: launchAtLoginBinding)
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        }
    }

    /// 在非应用包环境、待系统批准或系统拒绝登录项变更时展示轻量内联提示条与设置跳转按钮。
    private func launchAtLoginNoticeRow(_ notice: String) -> some View {
        HStack(spacing: SettingsMetrics.row.vPad) {
            Image(systemName: ConvenienceSettingsText.symbolWarningNotice)
                .font(.system(size: SettingsMetrics.font.sub, weight: .semibold))
                .foregroundStyle(Color(rgbHex: SettingsColors.statusDot.amber))
            Text(notice)
                .font(.system(size: SettingsMetrics.font.mono))
                .foregroundStyle(.secondary)
                .lineLimit(2)
            Spacer(minLength: 0)
            if viewModel.isLaunchAtLoginApprovalRequired {
                Button(ConvenienceSettingsText.openLoginItemsButton) {
                    viewModel.openLoginItemsSettings()
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactAccentOutline))
            }
        }
        .padding(.leading, SettingsMetrics.divider.iconLead)
        .padding(.trailing, SettingsMetrics.row.hPad)
        .padding(.bottom, SettingsMetrics.row.vPad)
    }

    /// 渲染一键隐身快捷键设置行与物理微凸键帽 Popover 触发器。
    private var stealthHotKeyRow: some View {
        SettingsRow(
            iconSymbol: ConvenienceSettingsText.symbolStealthHotKey,
            iconGradient: SettingsBadgeGradient(SettingsColors.grads.term),
            title: ConvenienceSettingsText.stealthHotKeyTitle,
            subtitle: ConvenienceSettingsText.stealthHotKeySub
        ) {
            stealthHotKeyPresetMenu
        }
    }

    /// 渲染外接镜像或投屏时自动隐身设置行及开关。
    private var autoHideMirroringRow: some View {
        SettingsRow(
            iconSymbol: ConvenienceSettingsText.symbolAutoHideMirroring,
            iconGradient: SettingsBadgeGradient(SettingsColors.grads.fda),
            title: ConvenienceSettingsText.autoHideMirroringTitle,
            subtitle: ConvenienceSettingsText.autoHideMirroringSub
        ) {
            Toggle(ConvenienceSettingsText.autoHideMirroringTitle, isOn: autoHideOnMirroringBinding)
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        }
    }

    /// 渲染桌面画布目标显示器下拉选择器设置行。
    private var preferredDisplayRow: some View {
        SettingsRow(
            iconSymbol: ConvenienceSettingsText.symbolPreferredDisplay,
            iconGradient: SettingsBadgeGradient(SettingsColors.grads.appear),
            title: ConvenienceSettingsText.preferredDisplayTitle,
            subtitle: ConvenienceSettingsText.preferredDisplaySub
        ) {
            Picker("", selection: preferredDisplayBinding) {
                Text(ConvenienceSettingsText.displayPrimaryOption)
                    .tag(nil as UInt32?)
                ForEach(viewModel.availableDisplays, id: \.id) { display in
                    Text(display.name).tag(Optional(display.id))
                }
                if let missingId = disconnectedPreferredDisplayId {
                    Text(String(format: ConvenienceSettingsText.displayDisconnectedFormat, missingId))
                        .tag(Optional(missingId))
                }
            }
            .labelsHidden()
            .frame(width: ConvenienceSettingsText.displayPickerWidth)
        }
    }

    /// 渲染 HUD 浮现跟随当前鼠标所在显示器策略开关设置行。
    private var hudFollowsMouseRow: some View {
        SettingsRow(
            iconSymbol: ConvenienceSettingsText.symbolHUDFollowsMouse,
            iconGradient: SettingsBadgeGradient(SettingsColors.grads.perm),
            title: ConvenienceSettingsText.hudFollowsMouseTitle,
            subtitle: ConvenienceSettingsText.hudFollowsMouseSub
        ) {
            Toggle(ConvenienceSettingsText.hudFollowsMouseTitle, isOn: hudFollowsMouseBinding)
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        }
    }

    /// 渲染以物理微凸键帽或静音胶囊为触发器的一键隐身热键弹出选择器。
    private var stealthHotKeyPresetMenu: some View {
        let currentPreset = viewModel.preferences.stealthHotKeyPreset
        return Button {
            isStealthHotKeyPopoverPresented.toggle()
        } label: {
            HStack(spacing: AppConstants.settingsAISmallSpacing) {
                stealthPresetPreview(for: currentPreset)
                Image(systemName: ConvenienceSettingsText.symbolChevronUpDown)
                    .font(.system(size: SettingsMetrics.font.micro, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(ConvenienceSettingsText.stealthHotKeyTitle)，\(currentPreset.displayName)")
        .popover(isPresented: $isStealthHotKeyPopoverPresented, arrowEdge: .bottom) {
            stealthHotKeyPopoverList
        }
    }

    /// 渲染列出全部一键隐身快捷键预设及选中对勾的弹出面板。
    private var stealthHotKeyPopoverList: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.section.headerLead) {
            ForEach(StealthHotKeyPreset.allCases) { preset in
                let isSelected = preset == viewModel.preferences.stealthHotKeyPreset
                Button {
                    viewModel.setStealthHotKeyPreset(preset)
                    isStealthHotKeyPopoverPresented = false
                } label: {
                    HStack(spacing: SettingsMetrics.row.iconGap) {
                        stealthPresetPreview(for: preset)
                        Spacer(minLength: AppConstants.settingsRowSpacing)
                        Image(systemName: ConvenienceSettingsText.symbolCheckmark)
                            .font(.system(size: SettingsMetrics.font.mono, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                            .opacity(isSelected ? 1 : 0)
                    }
                    .padding(.horizontal, SettingsMetrics.row.vPad)
                    .padding(.vertical, AppConstants.settingsAISmallSpacing)
                    .background(
                        isSelected
                            ? Color.accentColor.opacity(ConvenienceSettingsText.popoverSelectedBackgroundOpacity)
                            : Color.clear,
                        in: RoundedRectangle(cornerRadius: SettingsMetrics.keycap.r, style: .continuous)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    "\(preset.displayName)\(isSelected ? ConvenienceSettingsText.stealthSelectedSuffix : "")"
                )
            }
        }
        .padding(AppConstants.settingsRowSpacing)
        .frame(minWidth: ConvenienceSettingsText.stealthPopoverMinWidth)
    }

    /// 根据隐身热键是否关闭渲染物理键帽或淡灰状态胶囊预览。
    @ViewBuilder
    private func stealthPresetPreview(for preset: StealthHotKeyPreset) -> some View {
        if preset == .disabled {
            StatusPillBadge(text: preset.displayName, tone: .muted, showDot: false)
        } else {
            HotKeyKeycapView(stealthPreset: preset)
        }
    }

    /// 若用户偏好的外接显示器当前已断开则返回其标识以便选择器稳定保留选中项。
    private var disconnectedPreferredDisplayId: UInt32? {
        guard let preferredId = viewModel.preferences.preferredDisplayId else {
            return nil
        }
        let isConnected = viewModel.availableDisplays.contains { $0.id == preferredId }
        return isConnected ? nil : preferredId
    }

    /// 创建绑定至系统登录项开机自启开关的双向绑定。
    private var launchAtLoginBinding: Binding<Bool> {
        Binding(
            get: { viewModel.isLaunchAtLoginEnabled },
            set: { viewModel.setLaunchAtLogin($0) }
        )
    }

    /// 创建绑定至镜像投屏自动隐身偏好的双向绑定。
    private var autoHideOnMirroringBinding: Binding<Bool> {
        Binding(
            get: { viewModel.preferences.autoHideOnMirroring },
            set: { viewModel.setAutoHideOnMirroring($0) }
        )
    }

    /// 创建绑定至桌面画布目标显示器可选标识的双向绑定。
    private var preferredDisplayBinding: Binding<UInt32?> {
        Binding(
            get: { viewModel.preferences.preferredDisplayId },
            set: { viewModel.setPreferredDisplayId($0) }
        )
    }

    /// 创建绑定至 HUD 跟随鼠标所在显示器偏好的双向绑定。
    private var hudFollowsMouseBinding: Binding<Bool> {
        Binding(
            get: { viewModel.preferences.hudFollowsMouseScreen },
            set: { viewModel.setHUDFollowsMouseScreen($0) }
        )
    }
}
