// 编排版本发布检查、后台定时调度、流式下载校验与原地替换重启的应用更新服务。
import AppKit
import CryptoKit
import Foundation
import OSLog
import SmartDesktopCore

/// 管理 SmartDesktop 自动更新状态机、静默周期检查、SHA-256 校验与安全重启替换流程。
@MainActor
public final class AppUpdateService {
    public let currentVersion: SemanticVersion
    public let architecture: UpdateArchitecture
    public let bundleURL: URL

    public private(set) var status: AppUpdateStatus = .idle
    public private(set) var lastCheckedAtMs: Int64?

    public var onStatusChanged: ((AppUpdateStatus) -> Void)?
    public var onTerminateForRelaunch: (() -> Void)?
    public var onOpenExternalURL: ((URL) -> Void)?

    private let transport: any UpdateHTTPTransport
    private let installer: any AppUpdateInstaller
    private let clock: any ClockProtocol
    private let latestReleaseURL: URL
    private let releasesPageURL: URL
    private var isCheckInProgress: Bool = false
    private var isDownloadInProgress: Bool = false
    private var automaticCheckTask: Task<Void, Never>?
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

    /// 从可用新版本状态启动流式压缩包下载、SHA-256 完整性校验及解压就绪流程。
    public func downloadAndPrepareUpdate() async {
        guard case let .available(release) = status, !isDownloadInProgress else {
            return
        }
        isDownloadInProgress = true
        defer { isDownloadInProgress = false }
        var downloadedZipURL: URL?
        do {
            updateStatus(.downloading(release: release, progress: 0))
            let zipURL = try await downloadArchive(for: release)
            downloadedZipURL = zipURL
            updateStatus(.verifying(release: release))
            try await verifyChecksum(zipURL: zipURL, release: release)
            guard installer.canSelfReplaceBundle(at: bundleURL) else {
                removeTempFile(zipURL)
                updateStatus(.failed(message: UpdateSettingsText.cannotSelfReplaceHint))
                return
            }
            let stagedAppURL = try await installer.extractAndValidateBundle(
                zipURL: zipURL,
                expectedVersion: release.version
            )
            removeTempFile(zipURL)
            updateStatus(.readyToInstall(release: release, stagedAppPath: stagedAppURL.path))
        } catch {
            removeTempFile(downloadedZipURL)
            handlePreparationFailure(error)
        }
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
            updateStatus(.installing(release: release))
            onTerminateForRelaunch?()
            return true
        } catch {
            logger.error("Failed scheduling app update replacement: \(error.localizedDescription, privacy: .public)")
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

    /// 立即取消并释放正在运行的后台自动更新定时检查任务。
    public func stopAutomaticChecks() {
        automaticCheckTask?.cancel()
        automaticCheckTask = nil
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

    /// 提取当前状态关联的新版本发布元数据以便跳转详情页。
    private var activeRelease: AppReleaseInfo? {
        switch status {
        case let .available(release),
             let .downloading(release, _),
             let .verifying(release),
             let .readyToInstall(release, _),
             let .installing(release):
            release
        default:
            nil
        }
    }

    /// 同步内部状态属性并通知订阅的菜单栏与设置窗口回调。
    private func updateStatus(_ nextStatus: AppUpdateStatus) {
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

    /// 构造携带标准 GitHub API 协商头与客户端 User-Agent 的只读请求。
    private func makeGitHubAPIRequest(url: URL) -> URLRequest {
        var request = URLRequest(url: url, timeoutInterval: CoreConstants.updateRequestTimeoutSeconds)
        request.httpMethod = CoreConstants.updateHTTPMethodGET
        request.setValue(CoreConstants.updateGitHubAcceptHeader, forHTTPHeaderField: CoreConstants.updateAcceptHeaderName)
        request.setValue(
            CoreConstants.updateGitHubAPIVersionValue,
            forHTTPHeaderField: CoreConstants.updateGitHubAPIVersionHeaderName
        )
        request.setValue(userAgentHeaderValue, forHTTPHeaderField: CoreConstants.updateUserAgentHeaderName)
        return request
    }

    /// 构造用于下载压缩包或拉取校验和文本的只读请求。
    private func makeDownloadRequest(url: URL, timeout: TimeInterval) -> URLRequest {
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = CoreConstants.updateHTTPMethodGET
        request.setValue(userAgentHeaderValue, forHTTPHeaderField: CoreConstants.updateUserAgentHeaderName)
        return request
    }

    /// 返回包含当前语义化版本号的客户端 User-Agent 头文本。
    private var userAgentHeaderValue: String {
        "\(CoreConstants.updateUserAgentPrefix)\(currentVersion.description)"
    }

    /// 校验 GitHub API HTTP 响应状态码并在 404、限流或服务端错误时抛出友好领域错误。
    private func validateHTTPStatus(_ statusCode: Int) throws {
        if (CoreConstants.updateHTTPStatusOKMin ... CoreConstants.updateHTTPStatusOKMax).contains(statusCode) {
            return
        }
        if statusCode == CoreConstants.updateHTTPStatusNotFound {
            throw SmartDesktopError.actionFailed(UpdateSettingsText.errorNotFound)
        }
        if statusCode == CoreConstants.updateHTTPStatusForbidden
            || statusCode == CoreConstants.updateHTTPStatusTooManyRequests {
            throw SmartDesktopError.actionFailed(UpdateSettingsText.errorRateLimited)
        }
        throw SmartDesktopError.actionFailed(String(format: UpdateSettingsText.errorServerFormat, statusCode))
    }

    /// 将底层领域错误或网络异常映射为面向设置面板展示的中文提示文案。
    private func friendlyCheckErrorMessage(for error: Error) -> String {
        guard let domainError = error as? SmartDesktopError else {
            return UpdateSettingsText.errorNetwork
        }
        if case .invalidParams = domainError {
            return UpdateSettingsText.errorInvalidRelease
        }
        return domainError.userMessage
    }

    /// 流式下载目标发布压缩包并将异步下载进度安全同步回主线程状态机。
    private func downloadArchive(for release: AppReleaseInfo) async throws -> URL {
        let request = makeDownloadRequest(url: release.downloadURL, timeout: CoreConstants.updateDownloadTimeoutSeconds)
        return try await transport.downloadFile(
            from: request,
            maxBytes: CoreConstants.updateMaxArchiveBytes
        ) { [weak self] progress in
            let clamped = min(1.0, max(0.0, progress))
            Task { @MainActor [weak self] in
                guard let self, case .downloading = self.status else {
                    return
                }
                self.updateStatus(.downloading(release: release, progress: clamped))
            }
        }
    }

    /// 强制解析期望 SHA-256 摘要并使用 CryptoKit 校验已下载压缩包完整性，缺失校验和时拒绝继续。
    private func verifyChecksum(zipURL: URL, release: AppReleaseInfo) async throws {
        let expectedHash = try await resolveExpectedSHA256(for: release)
        let actualHash = try await Self.computeSHA256Hex(for: zipURL)
        guard actualHash == expectedHash.lowercased() else {
            throw SmartDesktopError.actionFailed(UpdateSettingsText.errorChecksumMismatch)
        }
    }

    /// 优先返回资产摘要字段中的 SHA-256，否则拉取并解析 SHA256SUMS.txt，任一环节缺失或失败均抛出错误。
    private func resolveExpectedSHA256(for release: AppReleaseInfo) async throws -> String {
        if let inlineHash = release.expectedSHA256 {
            return inlineHash
        }
        guard let checksumURL = release.checksumURL else {
            throw SmartDesktopError.actionFailed(UpdateSettingsText.errorChecksumMissing)
        }
        let request = makeDownloadRequest(url: checksumURL, timeout: CoreConstants.updateRequestTimeoutSeconds)
        let (data, statusCode) = try await transport.fetchData(from: request)
        guard (CoreConstants.updateHTTPStatusOKMin ... CoreConstants.updateHTTPStatusOKMax).contains(statusCode),
              let sumsText = String(data: data, encoding: .utf8),
              let parsedHash = GitHubReleaseParser.parseChecksum(from: sumsText, assetName: release.assetName) else {
            throw SmartDesktopError.actionFailed(UpdateSettingsText.errorChecksumMissing)
        }
        return parsedHash
    }

    /// 在后台线程分块流式计算指定文件的 CryptoKit SHA-256 小写十六进制摘要。
    private static func computeSHA256Hex(for fileURL: URL) async throws -> String {
        try await Task.detached(priority: .utility) {
            let handle = try FileHandle(forReadingFrom: fileURL)
            defer { try? handle.close() }
            var hasher = SHA256()
            while let chunk = try handle.read(upToCount: AppConstants.updateCryptoChunkSize), !chunk.isEmpty {
                hasher.update(data: chunk)
            }
            let digest = hasher.finalize()
            return digest.map { String(format: AppConstants.updateSHA256ByteHexFormat, $0) }.joined()
        }.value
    }

    /// 安全删除临时下载的更新压缩包文件并忽略清理异常。
    private func removeTempFile(_ fileURL: URL?) {
        guard let fileURL else {
            return
        }
        try? FileManager.default.removeItem(at: fileURL)
    }
}
