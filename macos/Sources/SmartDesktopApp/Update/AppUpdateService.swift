// 编排版本发布检查、后台定时调度、流式下载校验与原地替换重启的应用更新服务。
import AppKit
import Foundation
import OSLog
import SmartDesktopCore

/// 标识应用更新流程中触发失败的具体阶段以便精准展示文案与重试动作。
public enum AppUpdateFailureStage: String, Sendable, Equatable {
    case check
    case download
    case verify
    case install
}

/// 管理 SmartDesktop 自动更新状态机、静默周期检查、SHA-256 校验与安全重启替换流程。
@MainActor
public final class AppUpdateService {
    public let currentVersion: SemanticVersion
    public let architecture: UpdateArchitecture
    public let bundleURL: URL

    public private(set) var status: AppUpdateStatus = .idle
    public private(set) var lastCheckedAtMs: Int64?
    public private(set) var lastFailureStage: AppUpdateFailureStage?
    public private(set) var lastFailedRelease: AppReleaseInfo?

    public var onStatusChanged: ((AppUpdateStatus) -> Void)?
    public var onTerminateForRelaunch: (() -> Void)?
    public var onOpenExternalURL: ((URL) -> Void)?

    let transport: any UpdateHTTPTransport
    private let installer: any AppUpdateInstaller
    private let clock: any ClockProtocol
    private let latestReleaseURL: URL
    private let releasesPageURL: URL
    private var isCheckInProgress: Bool = false
    private var isDownloadInProgress: Bool = false
    private var downloadGeneration: UInt64 = 0
    private var automaticCheckTask: Task<Void, Never>?
    private var activeDownloadTask: Task<Void, Never>?
    private let logger = AppLogger.logger(for: .core)

    /// 使用当前版本、芯片架构、应用包路径及可注入网络、安装与时钟依赖初始化更新服务。
    public init(
        currentVersion: SemanticVersion = AppUpdateService.resolveCurrentBundleVersion(),
        architecture: UpdateArchitecture = .current,
        bundleURL: URL = Bundle.main.bundleURL,
        transport: any UpdateHTTPTransport = URLSessionUpdateTransport(),
        installer: any AppUpdateInstaller = MacOSBundleUpdateInstaller(),
        clock: any ClockProtocol = SystemClock(),
        latestReleaseURL: URL = AppUpdateService.defaultLatestReleaseURL
    ) {
        self.currentVersion = currentVersion
        self.architecture = architecture
        self.bundleURL = bundleURL
        self.transport = transport
        self.installer = installer
        self.clock = clock
        self.latestReleaseURL = latestReleaseURL
        releasesPageURL = Self.defaultReleasesPageURL
    }

    /// 返回当前运行的应用包是否满足原地自动替换安装条件。
    public var canSelfInstallUpdate: Bool {
        installer.canSelfReplaceBundle(at: bundleURL)
    }

    /// 返回面向默认依赖注入使用的 GitHub 最新版本 API 地址。
    public static var defaultLatestReleaseURL: URL {
        URL(string: CoreConstants.updateLatestReleaseURL) ?? URL(fileURLWithPath: "/")
    }

    /// 返回面向默认回退使用的 GitHub Releases 总发布页地址。
    public static var defaultReleasesPageURL: URL {
        URL(string: CoreConstants.updateReleasesPageURL) ?? URL(fileURLWithPath: "/")
    }

    /// 从主应用包 Info.plist 解析当前语义化版本号，缺失时回退至默认版本常量。
    public static func resolveCurrentBundleVersion(bundle: Bundle = .main) -> SemanticVersion {
        let rawVersion = bundle.object(forInfoDictionaryKey: AppConstants.infoPlistShortVersionKey) as? String
            ?? CoreConstants.updateDefaultAppVersion
        return SemanticVersion(string: rawVersion) ?? SemanticVersion(major: 0, minor: 1, patch: 0)
    }

    /// 发起防重入版本检查，自动检查遇跳过版本或网络异常保持静默，手动检查反馈友好状态。
    public func checkForUpdates(manual: Bool, skippedVersion: String? = nil) async {
        guard !isCheckInProgress, !isDownloadInProgress, !isBusyPreparationStatus else {
            return
        }
        isCheckInProgress = true
        defer { isCheckInProgress = false }
        let previousStatus = status
        if manual {
            lastFailureStage = nil
            lastFailedRelease = nil
            updateStatus(.checking)
        }
        do {
            let request = makeGitHubAPIRequest(url: latestReleaseURL)
            let (data, statusCode) = try await transport.fetchData(from: request)
            try validateHTTPStatus(statusCode)
            let result = try GitHubReleaseParser.parseLatestRelease(
                data: data,
                currentVersion: currentVersion,
                architecture: architecture
            )
            applyCheckResult(result, manual: manual, skippedVersion: skippedVersion)
        } catch {
            handleCheckFailure(error, manual: manual, previousStatus: previousStatus)
        }
    }

    /// 异步启动可取消的新版本流式下载、校验与解压准备任务。
    public func startDownloadAndPrepare() {
        guard resolveDownloadCandidateRelease() != nil, !isDownloadInProgress else {
            return
        }
        activeDownloadTask?.cancel()
        downloadGeneration &+= 1
        let generation = downloadGeneration
        activeDownloadTask = Task { @MainActor [weak self] in
            await self?.runDownloadAndPrepare(generation: generation)
            if let self, self.downloadGeneration == generation {
                self.activeDownloadTask = nil
            }
        }
    }

    /// 取消当前进行中的安装包下载任务并将状态平滑恢复回新版本可用态。
    public func cancelDownload() {
        guard case let .downloading(release, _) = status else {
            return
        }
        downloadGeneration &+= 1
        activeDownloadTask?.cancel()
        activeDownloadTask = nil
        isDownloadInProgress = false
        lastFailureStage = nil
        lastFailedRelease = nil
        updateStatus(.available(release))
    }

    /// 从可用新版本或失败重试状态启动流式压缩包下载、SHA-256 完整性校验及解压就绪流程。
    public func downloadAndPrepareUpdate() async {
        guard resolveDownloadCandidateRelease() != nil, !isDownloadInProgress else {
            return
        }
        downloadGeneration &+= 1
        await runDownloadAndPrepare(generation: downloadGeneration)
    }

    /// 按单调下载代际执行压缩包下载、校验与解压准备，过期或已取消任务仅清理自身临时文件绝不回写状态。
    private func runDownloadAndPrepare(generation: UInt64) async {
        guard generation == downloadGeneration,
              let release = resolveDownloadCandidateRelease(),
              !isDownloadInProgress else {
            return
        }
        isDownloadInProgress = true
        lastFailureStage = nil
        lastFailedRelease = nil
        defer {
            if downloadGeneration == generation {
                isDownloadInProgress = false
            }
        }
        var downloadedZipURL: URL?
        var currentStage: AppUpdateFailureStage = .download
        do {
            updateStatus(.downloading(release: release, progress: 0))
            let zipURL = try await downloadArchive(for: release, generation: generation)
            downloadedZipURL = zipURL
            try ensureActiveDownloadGeneration(generation)
            currentStage = .verify
            updateStatus(.verifying(release: release))
            try await verifyChecksum(zipURL: zipURL, release: release)
            try ensureActiveDownloadGeneration(generation)
            try await stageValidatedBundle(zipURL: zipURL, release: release, generation: generation)
        } catch is CancellationError {
            removeTempFile(downloadedZipURL)
            if downloadGeneration == generation {
                updateStatus(.available(release))
            }
        } catch {
            removeTempFile(downloadedZipURL)
            handleDownloadError(error, stage: currentStage, release: release, generation: generation)
        }
    }

    /// 在校验通过后确认包可原地替换并解压验证暂存应用包，全程核对当前下载代际防竞态覆写。
    private func stageValidatedBundle(
        zipURL: URL,
        release: AppReleaseInfo,
        generation: UInt64
    ) async throws {
        guard installer.canSelfReplaceBundle(at: bundleURL) else {
            removeTempFile(zipURL)
            if downloadGeneration == generation {
                lastFailureStage = .verify
                lastFailedRelease = release
                updateStatus(.failed(message: UpdateSettingsText.cannotSelfReplaceHint))
            }
            return
        }
        let stagedAppURL = try await installer.extractAndValidateBundle(
            zipURL: zipURL,
            expectedVersion: release.version
        )
        removeTempFile(zipURL)
        try ensureActiveDownloadGeneration(generation)
        updateStatus(.readyToInstall(release: release, stagedAppPath: stagedAppURL.path))
    }

    /// 处理单代下载准备流程抛出的异常，若代际已过期则静默忽略绝不覆盖新任务状态。
    private func handleDownloadError(
        _ error: any Error,
        stage: AppUpdateFailureStage,
        release: AppReleaseInfo,
        generation: UInt64
    ) {
        guard downloadGeneration == generation else {
            return
        }
        if Task.isCancelled {
            updateStatus(.available(release))
            return
        }
        lastFailureStage = stage
        lastFailedRelease = release
        handlePreparationFailure(error)
    }

    /// 校验当前下载任务既未被取消也仍属于最新活动代际，否则抛出取消错误中止后续状态推进。
    private func ensureActiveDownloadGeneration(_ generation: UInt64) throws {
        try Task.checkCancellation()
        guard downloadGeneration == generation else {
            throw CancellationError()
        }
    }

    /// 返回给定下载代际标识是否仍与当前最新活动下载代际一致。
    func isCurrentDownloadGeneration(_ generation: UInt64) -> Bool {
        downloadGeneration == generation
    }

    /// 仅在校验就绪状态下调度原地替换脚本、切至重启态并触发宿主应用优雅退出。
    @discardableResult
    public func installPreparedUpdateAndRelaunch() -> Bool {
        guard case let .readyToInstall(release, stagedAppPath) = status else {
            return false
        }
        do {
            try installer.scheduleReplaceAndRelaunch(
                stagedAppURL: URL(fileURLWithPath: stagedAppPath),
                targetBundleURL: bundleURL,
                currentPID: ProcessInfo.processInfo.processIdentifier
            )
            lastFailureStage = nil
            lastFailedRelease = nil
            updateStatus(.installing(release: release))
            onTerminateForRelaunch?()
            return true
        } catch {
            logger.error("Failed scheduling app update replacement: \(error.localizedDescription, privacy: .public)")
            lastFailureStage = .install
            lastFailedRelease = release
            updateStatus(.failed(message: UpdateSettingsText.errorScheduleReplaceFailed))
            return false
        }
    }

    /// 启动延迟 5 秒后首次静默检查并按 24 小时周期循环执行的后台自动检查任务。
    public func startAutomaticChecks(
        isEnabled: @escaping @MainActor () -> Bool,
        skippedVersion: @escaping @MainActor () -> String?
    ) {
        stopAutomaticChecks()
        let startupDelay = CoreConstants.updateStartupDelayNanos
        let intervalNanos = UInt64(CoreConstants.updateCheckIntervalMs) * AppConstants.nanosecondsPerMillisecond
        automaticCheckTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: startupDelay)
            while !Task.isCancelled {
                guard let self else {
                    break
                }
                if isEnabled() {
                    await self.checkForUpdates(manual: false, skippedVersion: skippedVersion())
                }
                try? await Task.sleep(nanoseconds: intervalNanos)
            }
        }
    }

    /// 立即取消并释放正在运行的后台自动更新定时检查与下载任务。
    public func stopAutomaticChecks() {
        automaticCheckTask?.cancel()
        automaticCheckTask = nil
        downloadGeneration &+= 1
        activeDownloadTask?.cancel()
        activeDownloadTask = nil
        isDownloadInProgress = false
    }

    /// 将当前可用新版本标记为已跳过并回退展示至最新状态。
    public func markVersionSkipped(_ version: String) {
        guard case let .available(release) = status,
              matchesSkippedVersion(release: release, skippedVersion: version) else {
            return
        }
        let checkedMs = lastCheckedAtMs ?? clock.nowTimestampMs()
        updateStatus(.upToDate(checkedAtMs: checkedMs))
    }

    /// 打开当前发现新版本的 GitHub Release 详情页，若无新版本则打开 Releases 总页。
    public func openReleasePage() {
        let targetURL = activeRelease?.htmlURL ?? releasesPageURL
        if let onOpenExternalURL {
            onOpenExternalURL(targetURL)
        } else {
            NSWorkspace.shared.open(targetURL)
        }
    }

    /// 返回当前是否正处于下载、校验、等待重启或重启替换等不可被打断的准备阶段。
    private var isBusyPreparationStatus: Bool {
        switch status {
        case .downloading, .verifying, .readyToInstall, .installing:
            true
        default:
            false
        }
    }

    /// 提取当前状态或最近失败准备阶段关联的新版本发布元数据以便直达对应发布页。
    private var activeRelease: AppReleaseInfo? {
        switch status {
        case let .available(release),
             let .downloading(release, _),
             let .verifying(release),
             let .readyToInstall(release, _),
             let .installing(release):
            release
        case .failed:
            lastFailedRelease
        default:
            nil
        }
    }

    /// 返回当前允许发起或重试下载准备流程的目标版本发布信息。
    private func resolveDownloadCandidateRelease() -> AppReleaseInfo? {
        switch status {
        case let .available(release):
            return release
        case .failed:
            return lastFailedRelease
        default:
            return nil
        }
    }

    /// 同步内部状态属性并通知订阅的菜单栏与设置窗口回调。
    func updateStatus(_ nextStatus: AppUpdateStatus) {
        status = nextStatus
        onStatusChanged?(nextStatus)
    }

    /// 应用单次 GitHub Release 解析结果并按手动或静默模式过滤用户已跳过版本。
    private func applyCheckResult(_ result: UpdateCheckResult, manual: Bool, skippedVersion: String?) {
        let nowMs = clock.nowTimestampMs()
        lastCheckedAtMs = nowMs
        switch result {
        case .upToDate:
            updateStatus(.upToDate(checkedAtMs: nowMs))
        case let .updateAvailable(release):
            if !manual, matchesSkippedVersion(release: release, skippedVersion: skippedVersion) {
                updateStatus(.upToDate(checkedAtMs: nowMs))
            } else {
                updateStatus(.available(release))
            }
        }
    }

    /// 比较指定发布版本是否命中用户配置中保存的跳过版本号。
    private func matchesSkippedVersion(release: AppReleaseInfo, skippedVersion: String?) -> Bool {
        guard let skippedVersion else {
            return false
        }
        let trimmed = skippedVersion.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return false
        }
        if let parsed = SemanticVersion(string: trimmed) {
            return parsed == release.version
        }
        return trimmed == release.version.description || trimmed == release.tagName
    }

    /// 根据检查模式处理网络或解析异常：自动检查静默记录日志，手动检查呈现友好提示。
    private func handleCheckFailure(_ error: Error, manual: Bool, previousStatus: AppUpdateStatus) {
        logger.warning("Update check failed: \(error.localizedDescription, privacy: .public)")
        if manual {
            lastFailureStage = .check
            lastFailedRelease = nil
            updateStatus(.failed(message: friendlyCheckErrorMessage(for: error)))
        } else if previousStatus == .idle {
            updateStatus(.idle)
        }
    }

    /// 处理下载、校验或解压准备阶段的异常并向用户展示可读的中文错误提示。
    private func handlePreparationFailure(_ error: Error) {
        logger.error("Update preparation failed: \(error.localizedDescription, privacy: .public)")
        if let domainError = error as? SmartDesktopError {
            updateStatus(.failed(message: domainError.userMessage))
        } else {
            updateStatus(.failed(message: UpdateSettingsText.errorNetwork))
        }
    }
}
