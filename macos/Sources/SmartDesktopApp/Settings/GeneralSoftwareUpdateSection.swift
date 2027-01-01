// 渲染通用设置分页中对齐 OhMyMac 风格的「软件更新」分组卡片、版本胶囊、进度条与发布说明预览。
import SmartDesktopCore
import SwiftUI

/// 渲染对标 OhMyMac AppUpdateSheet 与 MacSettings 风格的软件更新状态、自动检查与发布说明卡片。
struct GeneralSoftwareUpdateSection: View {
    let viewModel: SettingsViewModel

    @Environment(\.sdReducedTransparency) private var reducedTransparency

    /// 排布软件更新分组标题、版本状态行、动态详情区与自动检查更新开关行。
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSectionHeader(UpdateSettingsText.sectionHeader) {
                StatusPillBadge(text: statusPillModel.text, tone: statusPillModel.tone)
            }
            SettingsGroupCard {
                statusSummaryRow
                dynamicStatusDetails
                SettingsInsetDivider(hasIcon: true)
                autoCheckToggleRow
            }
        }
    }

    /// 渲染带更新方标、等宽当前版本胶囊、状态说明与检查更新操作的主信息行。
    private var statusSummaryRow: some View {
        HStack(alignment: .center, spacing: SettingsMetrics.row.iconGap) {
            SettingsIconBadge(
                symbol: UpdateSettingsText.symbolSoftwareUpdate,
                gradient: SettingsBadgeGradient(SettingsColors.grads.appear),
                size: .row
            )
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: AppConstants.settingsRowSpacing) {
                    Text(UpdateSettingsText.sectionHeader)
                        .font(.system(size: SettingsMetrics.font.body, weight: .semibold))
                        .foregroundStyle(SettingsTheme.ink)
                        .lineLimit(1)
                    versionCapsuleBadge
                }
                Text(statusSubtitleText)
                    .font(.system(size: SettingsMetrics.font.mono))
                    .foregroundStyle(SettingsTheme.detail)
                    .lineLimit(2)
            }
            Spacer(minLength: SettingsMetrics.row.iconGap)
            primaryTrailingAction
        }
        .padding(.horizontal, SettingsMetrics.row.hPad)
        .padding(.vertical, SettingsMetrics.row.vPad)
        .frame(minHeight: SettingsMetrics.row.minH, alignment: .center)
    }

    /// 渲染类似 OhMyMac MacSettingsView 的当前版本号等宽微胶囊。
    private var versionCapsuleBadge: some View {
        Text("v\(viewModel.appVersionString)")
            .font(.system(size: SettingsMetrics.font.mono, weight: .medium, design: .monospaced))
            .monospacedDigit()
            .foregroundStyle(SettingsTheme.detail)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(reducedTransparency ? SettingsTheme.field : SettingsTheme.line, in: Capsule())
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
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactProminent))
            }
        default:
            EmptyView()
        }
    }

    /// 渲染发现新版本时的发布说明预览、只读目录降级提示以及蓝宝石主下载和次级操作按钮。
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
                    .buttonStyle(SettingsGlassPillButtonStyle(variant: .secondary))
                } else {
                    Button(UpdateSettingsText.openReleasePageButton) {
                        viewModel.openUpdateReleasePage()
                    }
                    .buttonStyle(SettingsGlassPillButtonStyle(variant: .prominent))
                }
                Spacer(minLength: 0)
                Button(UpdateSettingsText.skipVersionButton) {
                    viewModel.skipAvailableUpdateVersion()
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .quiet))
            }
        }
        .padding(.leading, SettingsMetrics.divider.iconLead)
        .padding(.trailing, SettingsMetrics.row.hPad)
        .padding(.bottom, SettingsMetrics.cardPad.compactV)
    }

    /// 渲染安装包校验解压就绪后的发布说明预览及立即重启更新蓝宝石主操作按钮栏。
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
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .secondary))
                Spacer(minLength: 0)
            }
        }
        .padding(.leading, SettingsMetrics.divider.iconLead)
        .padding(.trailing, SettingsMetrics.row.hPad)
        .padding(.bottom, SettingsMetrics.cardPad.compactV)
    }

    /// 渲染流式下载阶段的蓝宝石色调确定性进度条。
    private func downloadProgressBar(progress: Double) -> some View {
        ProgressView(value: min(1.0, max(0.0, progress)))
            .progressViewStyle(.linear)
            .tint(SettingsTheme.accentBlue)
            .padding(.leading, SettingsMetrics.divider.iconLead)
            .padding(.trailing, SettingsMetrics.row.hPad)
            .padding(.bottom, SettingsMetrics.cardPad.compactV)
    }

    /// 渲染完整性校验或重启替换阶段的原生不确定线性进度条。
    private var indeterminateProgressBar: some View {
        ProgressView()
            .progressViewStyle(.linear)
            .tint(SettingsTheme.accentBlue)
            .padding(.leading, SettingsMetrics.divider.iconLead)
            .padding(.trailing, SettingsMetrics.row.hPad)
            .padding(.bottom, SettingsMetrics.cardPad.compactV)
    }

    /// 渲染带 OhMyMac 柔和内嵌纸底与细描边的原生 Markdown 更新说明预览框。
    private func releaseNotesPreview(_ notes: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: SettingsMetrics.commandBoxCornerRadius, style: .continuous)
        let blocks = viewModel.releaseNotesBlocks(for: notes)
        return VStack(alignment: .leading, spacing: AppConstants.settingsAISmallSpacing) {
            Label(UpdateSettingsText.releaseNotesHeader, systemImage: UpdateSettingsText.symbolReleaseNotes)
                .font(.system(size: SettingsMetrics.font.mono, weight: .semibold))
                .foregroundStyle(SettingsTheme.detail)
            if blocks.isEmpty {
                Text(UpdateSettingsText.releaseNotesEmpty)
                    .font(.system(size: SettingsMetrics.font.sub))
                    .foregroundStyle(SettingsTheme.detail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ScrollView(.vertical) {
                    ReleaseNotesMarkdownView(blocks: blocks)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: UpdateSettingsText.releaseNotesMaxHeight)
            }
        }
        .padding(UpdateSettingsText.releaseNotesPadding)
        .background(reducedTransparency ? SettingsTheme.field : SettingsTheme.soft, in: shape)
        .overlay(shape.strokeBorder(SettingsTheme.edge, lineWidth: SettingsMetrics.divider.thickness))
    }

    /// 渲染非可写应用包运行环境无法原地替换时的内联告警引导提示。
    private var cannotSelfReplaceNotice: some View {
        HStack(spacing: AppConstants.settingsRowSpacing) {
            Image(systemName: ConvenienceSettingsText.symbolWarningNotice)
                .font(.system(size: SettingsMetrics.font.sub, weight: .semibold))
                .foregroundStyle(SettingsTheme.brewAmber)
            Text(UpdateSettingsText.cannotSelfReplaceHint)
                .font(.system(size: SettingsMetrics.font.mono))
                .foregroundStyle(SettingsTheme.detail)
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
