// 渲染通用设置分页中的「软件更新」分组卡片、状态胶囊、下载进度条与发布说明预览。
import SmartDesktopCore
import SwiftUI

/// 渲染对标 Apple System Settings 的软件更新状态、自动检查开关、发布说明与操作按钮卡片。
struct GeneralSoftwareUpdateSection: View {
    let viewModel: SettingsViewModel

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.sdReducedTransparency) private var reducedTransparency

    /// 排布软件更新分组标题、版本状态行、动态详情区与自动检查更新开关行。
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSectionHeader(UpdateSettingsText.sectionHeader)
            SettingsGroupCard {
                statusSummaryRow
                dynamicStatusDetails
                SettingsInsetDivider(hasIcon: true)
                autoCheckToggleRow
            }
        }
    }

    /// 渲染带更新方标、当前版本号、动态语义胶囊与主要状态操作的主信息行。
    private var statusSummaryRow: some View {
        let badge = statusPillModel
        return HStack(alignment: .center, spacing: SettingsMetrics.row.iconGap) {
            SettingsIconBadge(
                symbol: UpdateSettingsText.symbolSoftwareUpdate,
                gradient: SettingsBadgeGradient(SettingsColors.grads.appear),
                size: .row
            )
            VStack(alignment: .leading, spacing: SettingsMetrics.section.headerLead) {
                HStack(spacing: AppConstants.settingsRowSpacing) {
                    Text(String(format: UpdateSettingsText.currentVersionTitleFormat, viewModel.appVersionString))
                        .font(.system(size: SettingsMetrics.font.body, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    StatusPillBadge(text: badge.text, tone: badge.tone)
                }
                Text(statusSubtitleText)
                    .font(.system(size: SettingsMetrics.font.mono))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: SettingsMetrics.row.iconGap)
            primaryTrailingAction
        }
        .padding(.horizontal, SettingsMetrics.row.hPad)
        .padding(.vertical, SettingsMetrics.row.vPad)
        .frame(minHeight: SettingsMetrics.row.minH, alignment: .center)
    }

    /// 根据更新状态机按需渲染下载进度条、发布说明预览与快捷操作按钮组。
    @ViewBuilder
    private var dynamicStatusDetails: some View {
        switch viewModel.updateStatus {
        case let .available(release):
            availableReleaseDetails(release)
        case let .downloading(_, progress):
            downloadProgressBar(progress: progress)
        case .verifying, .installing:
            indeterminateProgressBar
        case let .readyToInstall(release, _):
            readyToInstallDetails(release)
        default:
            EmptyView()
        }
    }

    /// 渲染主状态行右侧的检查更新、重试或查看发布页操作按钮。
    @ViewBuilder
    private var primaryTrailingAction: some View {
        switch viewModel.updateStatus {
        case .idle, .upToDate:
            Button(UpdateSettingsText.checkNowButton) {
                viewModel.checkForUpdatesNow()
            }
            .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
        case .checking:
            Button(UpdateSettingsText.checkingButton) {}
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
                .disabled(true)
        case .failed:
            HStack(spacing: AppConstants.settingsAISmallSpacing) {
                Button(UpdateSettingsText.openReleasePageButton) {
                    viewModel.openUpdateReleasePage()
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
                Button(UpdateSettingsText.retryButton) {
                    viewModel.checkForUpdatesNow()
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactAccentOutline))
            }
        default:
            EmptyView()
        }
    }

    /// 渲染发现新版本时的发布说明预览、只读目录降级提示以及下载、跳过和查看发布页按钮。
    private func availableReleaseDetails(_ release: AppReleaseInfo) -> some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.row.vPad) {
            releaseNotesPreview(release.releaseNotes)
            if !viewModel.canSelfInstallUpdate {
                cannotSelfReplaceNotice
            }
            HStack(spacing: AppConstants.settingsRowSpacing) {
                if viewModel.canSelfInstallUpdate {
                    Button(UpdateSettingsText.downloadButton) {
                        viewModel.downloadUpdateNow()
                    }
                    .buttonStyle(SettingsGlassPillButtonStyle(variant: .prominent))
                    Button(UpdateSettingsText.openReleasePageButton) {
                        viewModel.openUpdateReleasePage()
                    }
                    .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
                } else {
                    Button(UpdateSettingsText.openReleasePageButton) {
                        viewModel.openUpdateReleasePage()
                    }
                    .buttonStyle(SettingsGlassPillButtonStyle(variant: .prominent))
                }
                Button(UpdateSettingsText.skipVersionButton) {
                    viewModel.skipAvailableUpdateVersion()
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
                Spacer(minLength: 0)
            }
        }
        .padding(.leading, SettingsMetrics.divider.iconLead)
        .padding(.trailing, SettingsMetrics.row.hPad)
        .padding(.bottom, SettingsMetrics.cardPad.compactV)
    }

    /// 渲染安装包校验解压就绪后的发布说明预览及立即重启更新主操作按钮栏。
    private func readyToInstallDetails(_ release: AppReleaseInfo) -> some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.row.vPad) {
            releaseNotesPreview(release.releaseNotes)
            HStack(spacing: AppConstants.settingsRowSpacing) {
                Button(UpdateSettingsText.installAndRelaunchButton) {
                    viewModel.installPreparedUpdateNow()
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .prominent))
                Button(UpdateSettingsText.openReleasePageButton) {
                    viewModel.openUpdateReleasePage()
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
                Spacer(minLength: 0)
            }
        }
        .padding(.leading, SettingsMetrics.divider.iconLead)
        .padding(.trailing, SettingsMetrics.row.hPad)
        .padding(.bottom, SettingsMetrics.cardPad.compactV)
    }

    /// 渲染流式下载阶段的原生确定性进度条。
    private func downloadProgressBar(progress: Double) -> some View {
        ProgressView(value: min(1.0, max(0.0, progress)))
            .progressViewStyle(.linear)
            .padding(.leading, SettingsMetrics.divider.iconLead)
            .padding(.trailing, SettingsMetrics.row.hPad)
            .padding(.bottom, SettingsMetrics.cardPad.compactV)
    }

    /// 渲染完整性校验或重启替换阶段的原生不确定线性进度条。
    private var indeterminateProgressBar: some View {
        ProgressView()
            .progressViewStyle(.linear)
            .padding(.leading, SettingsMetrics.divider.iconLead)
            .padding(.trailing, SettingsMetrics.row.hPad)
            .padding(.bottom, SettingsMetrics.cardPad.compactV)
    }

    /// 渲染带克制分组底衬、可滚动查看的新版本更新说明预览框。
    private func releaseNotesPreview(_ notes: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: UpdateSettingsText.releaseNotesCornerRadius, style: .continuous)
        let displayNotes = notes.isEmpty ? UpdateSettingsText.releaseNotesEmpty : notes
        return VStack(alignment: .leading, spacing: AppConstants.settingsAISmallSpacing) {
            Label(UpdateSettingsText.releaseNotesHeader, systemImage: UpdateSettingsText.symbolReleaseNotes)
                .font(.system(size: SettingsMetrics.font.mono, weight: .semibold))
                .foregroundStyle(.secondary)
            ScrollView {
                Text(displayNotes)
                    .font(.system(size: SettingsMetrics.font.sub))
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .frame(maxHeight: UpdateSettingsText.releaseNotesMaxHeight)
        }
        .padding(UpdateSettingsText.releaseNotesPadding)
        .background(notesBoxBackground, in: shape)
        .overlay(shape.strokeBorder(notesBoxBorder, lineWidth: SettingsMetrics.divider.thickness))
    }

    /// 渲染非可写应用包运行环境无法原地替换时的内联告警引导提示。
    private var cannotSelfReplaceNotice: some View {
        HStack(spacing: AppConstants.settingsRowSpacing) {
            Image(systemName: ConvenienceSettingsText.symbolWarningNotice)
                .font(.system(size: SettingsMetrics.font.sub, weight: .semibold))
                .foregroundStyle(Color(rgbHex: SettingsColors.statusDot.amber))
            Text(UpdateSettingsText.cannotSelfReplaceHint)
                .font(.system(size: SettingsMetrics.font.mono))
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
    }

    /// 渲染后台自动静默检查更新开关行。
    private var autoCheckToggleRow: some View {
        SettingsRow(
            iconSymbol: UpdateSettingsText.symbolAutoCheck,
            iconGradient: SettingsBadgeGradient(SettingsColors.grads.sensing),
            title: UpdateSettingsText.autoCheckTitle,
            subtitle: UpdateSettingsText.autoCheckSub
        ) {
            Toggle(UpdateSettingsText.autoCheckTitle, isOn: autoCheckBinding)
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        }
    }

    /// 返回当前更新状态对应的胶囊展示文案与五档语义色档。
    private var statusPillModel: (text: String, tone: StatusPillTone) {
        switch viewModel.updateStatus {
        case .idle:
            return (UpdateSettingsText.pillIdle, .neutral)
        case .checking:
            return (UpdateSettingsText.pillChecking, .neutral)
        case .upToDate:
            return (UpdateSettingsText.pillUpToDate, .granted)
        case let .available(release):
            return (String(format: UpdateSettingsText.pillAvailableFormat, release.version.description), .warning)
        case let .downloading(_, progress):
            let pct = Int((min(1.0, max(0.0, progress)) * UpdateSettingsText.percentMultiplier).rounded())
            return (String(format: UpdateSettingsText.pillDownloadingFormat, pct), .warning)
        case .verifying:
            return (UpdateSettingsText.pillVerifying, .warning)
        case .readyToInstall:
            return (UpdateSettingsText.pillReady, .granted)
        case .installing:
            return (UpdateSettingsText.pillInstalling, .granted)
        case .failed:
            return (UpdateSettingsText.pillFailed, .danger)
        }
    }

    /// 返回当前更新状态对应的辅助说明副标题文案。
    private var statusSubtitleText: String {
        switch viewModel.updateStatus {
        case .idle:
            return UpdateSettingsText.subtitleIdle
        case .checking:
            return UpdateSettingsText.subtitleChecking
        case let .upToDate(checkedAtMs):
            return String(format: UpdateSettingsText.subtitleUpToDateFormat, formatCheckedTime(checkedAtMs))
        case let .available(release):
            return String(
                format: UpdateSettingsText.subtitleAvailableFormat,
                release.version.description,
                formatArchiveSize(release.assetSizeBytes)
            )
        case let .downloading(release, progress):
            let pct = Int((min(1.0, max(0.0, progress)) * UpdateSettingsText.percentMultiplier).rounded())
            return String(format: UpdateSettingsText.subtitleDownloadingFormat, release.version.description, pct)
        case let .verifying(release):
            return String(format: UpdateSettingsText.subtitleVerifyingFormat, release.version.description)
        case let .readyToInstall(release, _):
            return String(format: UpdateSettingsText.subtitleReadyFormat, release.version.description)
        case let .installing(release):
            return String(format: UpdateSettingsText.subtitleInstallingFormat, release.version.description)
        case let .failed(message):
            return message
        }
    }

    /// 解析当前明暗与降透模式下的更新说明预览框底色。
    private var notesBoxBackground: Color {
        if reducedTransparency {
            return Color(rgbHex: colorScheme == .dark ? SettingsColors.surfaceD.btn : SettingsColors.surfaceL.canSol)
        }
        return colorScheme == .dark
            ? Color.white.opacity(UpdateSettingsText.notesBoxDarkOpacity)
            : Color(rgbHex: SettingsColors.slateInk, opacity: UpdateSettingsText.notesBoxLightOpacity)
    }

    /// 解析当前明暗模式下的更新说明预览框细描边颜色。
    private var notesBoxBorder: Color {
        colorScheme == .dark
            ? Color.white.opacity(UpdateSettingsText.notesBorderOpacity)
            : Color(rgbHex: SettingsColors.slateInk, opacity: UpdateSettingsText.notesBorderOpacity)
    }

    /// 创建绑定至用户自动检查更新偏好的双向开关绑定。
    private var autoCheckBinding: Binding<Bool> {
        Binding(
            get: { viewModel.preferences.autoCheckUpdates },
            set: { viewModel.setAutoCheckUpdates($0) }
        )
    }

    /// 将毫秒时间戳格式化为本地时分检查时间文本。
    private func formatCheckedTime(_ timestampMs: Int64) -> String {
        let date = Date(timeIntervalSince1970: Double(timestampMs) / CoreConstants.millisecondsPerSecond)
        let formatter = DateFormatter()
        formatter.dateFormat = UpdateSettingsText.checkedTimeFormat
        return formatter.string(from: date)
    }

    /// 将安装包字节数格式化为易读的兆字节字符串。
    private func formatArchiveSize(_ sizeBytes: Int64) -> String {
        guard sizeBytes > 0 else {
            return UpdateSettingsText.unknownSizeLabel
        }
        let megabytes = Double(sizeBytes) / UpdateSettingsText.bytesPerMegabyte
        return String(format: UpdateSettingsText.sizeMBFormat, megabytes)
    }
}
