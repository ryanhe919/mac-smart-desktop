// 渲染外观设置页中的 AI 智能壁纸搭配自动替换开关与恢复上一张壁纸分组卡片。
import SmartDesktopCore
import SwiftUI

/// 渲染遵循 Apple Liquid Glass 规范的智能壁纸自动替换开关与条件恢复卡片。
struct AppearanceWallpaperCard: View {
    let viewModel: SettingsViewModel

    /// 排布分组标题、自动生图换壁纸开关行、条件恢复操作行与语义化恢复状态反馈行。
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSectionHeader(WallpaperSettingsText.sectionHeader)
            SettingsGroupCard {
                autoReplaceToggleRow
                if viewModel.canRestorePreviousWallpaper {
                    SettingsInsetDivider(hasIcon: true)
                    restorePreviousWallpaperRow
                }
                if let notice = viewModel.wallpaperNotice, !notice.isEmpty {
                    SettingsInsetDivider(hasIcon: false)
                    wallpaperNoticeRow(notice, isError: viewModel.wallpaperNoticeIsError)
                }
            }
        }
    }

    /// 渲染控制美化终检不搭配时自动生图替换壁纸的开关行。
    private var autoReplaceToggleRow: some View {
        SettingsRow(
            iconSymbol: "wand.and.stars",
            iconGradient: SettingsBadgeGradient(SettingsColors.grads.ai),
            title: WallpaperSettingsText.autoReplaceTitle,
            subtitle: WallpaperSettingsText.autoReplaceSubtitle
        ) {
            Toggle(WallpaperSettingsText.autoReplaceTitle, isOn: autoReplaceBinding)
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        }
    }

    /// 渲染当存在上一张桌面壁纸记录时显示的一键恢复胶囊按钮操作行。
    private var restorePreviousWallpaperRow: some View {
        SettingsRow(
            iconSymbol: "arrow.uturn.backward.circle.fill",
            iconGradient: SettingsBadgeGradient(SettingsColors.grads.appear),
            title: WallpaperSettingsText.restoreTitle,
            subtitle: WallpaperSettingsText.restoreSubtitle
        ) {
            Button {
                viewModel.restorePreviousWallpaper()
            } label: {
                HStack(spacing: SettingsMetrics.keycap.gap) {
                    if viewModel.isRestoringWallpaper {
                        ProgressView().controlSize(.small)
                    }
                    Text(
                        viewModel.isRestoringWallpaper
                            ? WallpaperSettingsText.restoringButton
                            : WallpaperSettingsText.restoreButton
                    )
                }
            }
            .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
            .disabled(viewModel.isRestoringWallpaper)
        }
    }

    /// 渲染恢复壁纸成功或失败后的语义化内联状态反馈行。
    private func wallpaperNoticeRow(_ text: String, isError: Bool) -> some View {
        let iconColor = isError ? SettingsTheme.dangerCoral : SettingsTheme.safeEmerald
        let symbol = isError ? PresetSettingsText.symbolWarningTriangle : PresetSettingsText.symbolCheckCircle
        return HStack(alignment: .top, spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: SettingsMetrics.font.mono, weight: .semibold))
                .foregroundStyle(iconColor)
                .padding(.top, 1)
            Text(text)
                .font(.system(size: SettingsMetrics.font.mono))
                .foregroundStyle(isError ? SettingsTheme.dangerCoral : SettingsTheme.detail)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, SettingsMetrics.row.hPad)
        .padding(.vertical, SettingsMetrics.row.vPad)
    }

    /// 创建绑定至用户偏好 autoReplaceWallpaperOnBeautify 字段的即时提交双向绑定。
    private var autoReplaceBinding: Binding<Bool> {
        Binding(
            get: { viewModel.preferences.autoReplaceWallpaperOnBeautify },
            set: { enabled in viewModel.setAutoReplaceWallpaperOnBeautify(enabled) }
        )
    }
}
