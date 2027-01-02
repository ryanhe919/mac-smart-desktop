// 渲染通用设置分页中对齐 OhMyMac 风格的「软件更新」分组卡片、阶段错误、取消下载与无嵌套滚动发布说明。
import SmartDesktopCore
import SwiftUI

/// 渲染对标 OhMyMac AppUpdateSheet 与 MacSettings 风格的软件更新状态、自动检查与发布说明卡片。
struct GeneralSoftwareUpdateSection: View {
    let viewModel: SettingsViewModel

    @State private var isNotesExpanded: Bool = false
    @State private var isErrorExpanded: Bool = false
    @Environment(\.sdReducedTransparency) private var reducedTransparency

    @MainActor private static let checkedTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = UpdateSettingsText.checkedTimeFormat
        return formatter
    }()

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

    /// 返回用户当前处于静默跳过状态且尚未发现其他新版本时的跳过版本号。
    private var activeSkippedVersion: String? {
        guard case .idle = viewModel.updateStatus else {
            if case .upToDate = viewModel.updateStatus {
                return cleanedSkippedVersion
            }
            return nil
        }
        return cleanedSkippedVersion
    }

    /// 规范化偏好中保存的已跳过版本号文本。
    private var cleanedSkippedVersion: String? {
        guard let raw = viewModel.preferences.skippedUpdateVersion?
            .trimmingCharacters(in: .whitespacesAndNewlines),
            !raw.isEmpty else {
            return nil
        }
        return raw
    }

    /// 返回当前失败状态是否携带失败版本元数据以便直接重试下载。
    private var canRetryDownloadDirectly: Bool {
        guard case .failed = viewModel.updateStatus,
              let stage = viewModel.updateFailureStage,
              stage != .check,
              viewModel.updateFailedRelease != nil else {
            return false
        }
        return true
    }

    /// 渲染带更新方标、等宽当前版本胶囊、状态说明与快捷操作的主信息行。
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

    /// 根据更新状态机按需渲染下载进度条、发布说明、可展开失败诊断块与操作按钮组。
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
        case let .failed(message):
            failedErrorDetails(message)
        default:
            EmptyView()
        }
    }

    /// 渲染主状态行右侧的检查更新、恢复提醒、取消下载、重试或查看发布页操作按钮。
    @ViewBuilder
    private var primaryTrailingAction: some View {
        switch viewModel.updateStatus {
        case .idle, .upToDate:
            HStack(spacing: AppConstants.settingsAISmallSpacing) {
                if activeSkippedVersion != nil {
                    Button(UpdateSettingsText.restoreSkippedButton) {
                        viewModel.restoreSkippedUpdateVersion()
                    }
                    .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactAccentOutline))
                }
                Button(UpdateSettingsText.checkNowButton) {
                    viewModel.checkForUpdatesNow()
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
            }
        case .checking:
            Button(UpdateSettingsText.checkingButton) {}
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
                .disabled(true)
        case .downloading:
            Button(UpdateSettingsText.cancelDownloadButton) {
                viewModel.cancelUpdateDownload()
            }
            .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
        case .failed:
            HStack(spacing: AppConstants.settingsAISmallSpacing) {
                Button(UpdateSettingsText.openReleasePageButton) {
                    viewModel.openUpdateReleasePage()
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
                Button(UpdateSettingsText.retryButton) {
                    if canRetryDownloadDirectly {
                        viewModel.downloadUpdateNow()
                    } else {
                        viewModel.checkForUpdatesNow()
                    }
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactProminent))
            }
        default:
            EmptyView()
        }
    }

    /// 渲染解除两行硬截断、支持自由选择复制与展开收起的更新失败详细诊断块。
    private func failedErrorDetails(_ message: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: SettingsMetrics.commandBoxCornerRadius, style: .continuous)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: PresetSettingsText.symbolErrorOctagon)
                    .font(.system(size: SettingsMetrics.font.sub, weight: .semibold))
                    .foregroundStyle(SettingsTheme.dangerCoral)
                    .padding(.top, 1)
                Text(message)
                    .font(.system(size: SettingsMetrics.font.mono))
                    .foregroundStyle(SettingsTheme.ink)
                    .lineLimit(isErrorExpanded ? nil : 3)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            if message.count > UpdateSettingsText.errorExpandCharThreshold {
                Button(isErrorExpanded ? UpdateSettingsText.collapseErrorButton : UpdateSettingsText.expandErrorButton) {
                    isErrorExpanded.toggle()
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .link))
            }
        }
        .padding(UpdateSettingsText.releaseNotesPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            reducedTransparency ? SettingsTheme.field : SettingsTheme.dangerCoral.opacity(0.08),
            in: shape
        )
        .overlay(shape.strokeBorder(SettingsTheme.dangerCoral.opacity(0.35), lineWidth: SettingsMetrics.divider.thickness))
        .padding(.leading, SettingsMetrics.divider.iconLead)
        .padding(.trailing, SettingsMetrics.row.hPad)
        .padding(.bottom, SettingsMetrics.cardPad.compactV)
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

    /// 渲染无双层垂直嵌套滚动冲突的可折叠内联原生 Markdown 更新说明框。
    private func releaseNotesPreview(_ notes: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: SettingsMetrics.commandBoxCornerRadius, style: .continuous)
        let blocks = viewModel.releaseNotesBlocks(for: notes)
        let limit = UpdateSettingsText.collapsedNotesBlockLimit
        let isCollapsible = blocks.count > limit
        let visibleBlocks = (isCollapsible && !isNotesExpanded) ? Array(blocks.prefix(limit)) : blocks
        return VStack(alignment: .leading, spacing: AppConstants.settingsAISmallSpacing) {
            HStack {
                Label(UpdateSettingsText.releaseNotesHeader, systemImage: UpdateSettingsText.symbolReleaseNotes)
                    .font(.system(size: SettingsMetrics.font.mono, weight: .semibold))
                    .foregroundStyle(SettingsTheme.detail)
                Spacer(minLength: 8)
                if isCollapsible {
                    Button(
                        isNotesExpanded
                            ? UpdateSettingsText.collapseNotesButton
                            : UpdateSettingsText.expandNotesButton
                    ) {
                        isNotesExpanded.toggle()
                    }
                    .buttonStyle(SettingsGlassPillButtonStyle(variant: .link))
                }
            }
            if visibleBlocks.isEmpty {
                Text(UpdateSettingsText.releaseNotesEmpty)
                    .font(.system(size: SettingsMetrics.font.sub))
                    .foregroundStyle(SettingsTheme.detail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ReleaseNotesMarkdownView(blocks: visibleBlocks)
                    .frame(maxWidth: .infinity, alignment: .leading)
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
                .fixedSize(horizontal: false, vertical: true)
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

    /// 返回当前更新状态（含跳过版本与失败阶段区分）对应的胶囊展示文案与五档语义色档。
    private var statusPillModel: (text: String, tone: StatusPillTone) {
        if let skipped = activeSkippedVersion {
            return (String(format: UpdateSettingsText.pillSkippedFormat, skipped), .warning)
        }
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
            return (failedStagePillText, .danger)
        }
    }

    /// 按失败阶段枚举返回精准的中文失败胶囊标题。
    private var failedStagePillText: String {
        switch viewModel.updateFailureStage {
        case .download:
            UpdateSettingsText.pillDownloadFailed
        case .verify:
            UpdateSettingsText.pillVerifyFailed
        case .install:
            UpdateSettingsText.pillInstallFailed
        case .check, nil:
            UpdateSettingsText.pillFailed
        }
    }

    /// 返回当前更新状态对应的辅助说明副标题文案。
    private var statusSubtitleText: String {
        if let skipped = activeSkippedVersion {
            return String(format: UpdateSettingsText.subtitleSkippedFormat, skipped)
        }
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
        case .failed:
            return failedStagePillText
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
        return Self.checkedTimeFormatter.string(from: date)
    }

    /// 将安装包字节数格式化为易读的兆字节字符串。
    private func formatArchiveSize(_ sizeBytes: Int64) -> String {
        guard sizeBytes > 0 else {
            return UpdateSettingsText.unknownSizeLabel
        }
        let megabytes = Double(sizeBytes) / AppConstants.bytesPerMegabyte
        return String(format: AppConstants.byteSizeMBFormat, megabytes)
    }
}
