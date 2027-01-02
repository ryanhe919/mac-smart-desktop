// 定义应用更新网络传输与 macOS 应用包解压替换的外部 I/O 协议及真实系统实现。
import Foundation
import os
import SmartDesktopCore

/// 抽象更新元数据拉取与流式安装包下载的外部网络 I/O 依赖边界。
public protocol UpdateHTTPTransport: Sendable {
    /// 执行单次 HTTP 请求并返回响应数据体与 HTTP 状态码。
    func fetchData(from request: URLRequest) async throws -> (Data, Int)

    /// 流式下载更新压缩包至临时文件，实时汇报下载进度并强制执行最大字节数上限。
    func downloadFile(
        from request: URLRequest,
        maxBytes: Int64,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL
}

/// 抽象 macOS 应用包写权限探测、解压完整性验证及脱离进程原地替换重启的外部系统边界。
public protocol AppUpdateInstaller: Sendable {
    /// 检查目标路径是否为可写目录内可原地替换的合法 macOS .app 应用包。
    func canSelfReplaceBundle(at bundleURL: URL) -> Bool

    /// 将已下载压缩包解压至受控临时目录并验证 Bundle ID、版本号及主可执行文件。
    func extractAndValidateBundle(zipURL: URL, expectedVersion: SemanticVersion) async throws -> URL

    /// 通过独立 POSIX Shell 进程等待当前应用退出后原子替换应用包并重启新版本。
    func scheduleReplaceAndRelaunch(stagedAppURL: URL, targetBundleURL: URL, currentPID: Int32) throws
}

/// 逐跳校验更新请求与 HTTP 重定向目标地址，在发起下一跳前立即拒绝不受信任域或非加密降级。
public final class UpdateRedirectGuard: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    public let allowAPIGitHub: Bool
    private let rejectedLock = OSAllocatedUnfairLock(initialState: false)

    /// 返回本次网络请求过程中是否拦截到不受信任或非 HTTPS 的重定向跳点。
    public var didRejectUntrustedRedirect: Bool {
        rejectedLock.withLock { $0 }
    }

    /// 使用是否放行 GitHub 元数据接口主机的策略初始化逐跳重定向守卫。
    public init(allowAPIGitHub: Bool) {
        self.allowAPIGitHub = allowAPIGitHub
        super.init()
    }

    /// 校验单个更新地址是否使用 HTTPS 且主机严格属于受信任更新下载域或允许的 GitHub API 域。
    public static func isAllowedURL(_ url: URL?, allowAPIGitHub: Bool) -> Bool {
        guard let url else {
            return false
        }
        if GitHubReleaseParser.isTrustedUpdateURL(url) {
            return true
        }
        guard allowAPIGitHub,
              url.scheme?.lowercased() == CoreConstants.updateHTTPScheme,
              url.host?.lowercased() == AppConstants.updateGitHubAPIHost else {
            return false
        }
        return true
    }

    /// 拦截并校验每一跳 HTTP 重定向目标地址，拒绝所有非白名单主机及 HTTP 协议降级。
    public func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        guard Self.isAllowedURL(request.url, allowAPIGitHub: allowAPIGitHub) else {
            rejectedLock.withLock { $0 = true }
            completionHandler(nil)
            return
        }
        completionHandler(request)
    }
}

/// 基于独立临时 URLSession 与逐跳重定向守卫实现的更新元数据拉取与限额流式下载传输器。
public struct URLSessionUpdateTransport: UpdateHTTPTransport {
    private static let defaultSession = URLSession(configuration: .ephemeral)
    private let session: URLSession

    /// 使用可选自定义临时会话初始化更新网络传输实现。
    public init(session: URLSession? = nil) {
        self.session = session ?? Self.defaultSession
    }

    /// 通过独立临时会话与逐跳重定向守卫执行元数据或校验和请求并返回响应体与状态码。
    public func fetchData(from request: URLRequest) async throws -> (Data, Int) {
        guard UpdateRedirectGuard.isAllowedURL(request.url, allowAPIGitHub: true) else {
            throw SmartDesktopError.actionFailed(UpdateSettingsText.errorUntrustedRedirect)
        }
        let redirectGuard = UpdateRedirectGuard(allowAPIGitHub: true)
        let (data, response) = try await session.data(for: request, delegate: redirectGuard)
        guard !redirectGuard.didRejectUntrustedRedirect else {
            throw SmartDesktopError.actionFailed(UpdateSettingsText.errorUntrustedRedirect)
        }
        guard let httpResponse = response as? HTTPURLResponse else {
            throw SmartDesktopError.actionFailed(UpdateSettingsText.errorNetwork)
        }
        guard let finalURL = httpResponse.url,
              UpdateRedirectGuard.isAllowedURL(finalURL, allowAPIGitHub: true) else {
            throw SmartDesktopError.actionFailed(UpdateSettingsText.errorUntrustedRedirect)
        }
        return (data, httpResponse.statusCode)
    }

    /// 通过独立临时会话、分块流式代理与逐跳重定向守卫下载压缩包至受控临时文件并支持协程取消。
    public func downloadFile(
        from request: URLRequest,
        maxBytes: Int64,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        guard UpdateRedirectGuard.isAllowedURL(request.url, allowAPIGitHub: false) else {
            throw SmartDesktopError.actionFailed(UpdateSettingsText.errorUntrustedRedirect)
        }
        try Task.checkCancellation()
        let streamDelegate = UpdateDownloadStreamDelegate(maxBytes: maxBytes, onProgress: onProgress)
        let dataTask = session.dataTask(with: request)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                streamDelegate.start(task: dataTask, continuation: continuation)
            }
        } onCancel: {
            streamDelegate.cancelFromTask()
        }
    }
}

/// 基于系统 ditto 解压、代码签名核验与 POSIX Shell 原子替换脚本的 macOS 原地更新安装器实现。
public struct MacOSBundleUpdateInstaller: AppUpdateInstaller {
    private let currentBundleURL: URL?
    private let enforceCodeSignature: Bool
    private let signatureVerifier: BundleSignatureVerifier

    /// 使用当前运行应用包路径与代码签名一致性核验开关初始化 macOS 应用包更新安装器。
    public init(
        currentBundleURL: URL? = Bundle.main.bundleURL,
        enforceCodeSignature: Bool = true
    ) {
        self.currentBundleURL = currentBundleURL
        self.enforceCodeSignature = enforceCodeSignature
        signatureVerifier = BundleSignatureVerifier()
    }

    /// 校验目标路径是否为存在且所在目录与自身均具备写权限的 .app 应用包。
    public func canSelfReplaceBundle(at bundleURL: URL) -> Bool {
        guard bundleURL.pathExtension.lowercased() == AppConstants.appBundleExtension else {
            return false
        }
        let fileManager = FileManager.default
        let parentPath = bundleURL.deletingLastPathComponent().path
        return fileManager.fileExists(atPath: bundleURL.path)
            && fileManager.isWritableFile(atPath: parentPath)
            && fileManager.isWritableFile(atPath: bundleURL.path)
    }

    /// 调用 /usr/bin/ditto 解压压缩包至受控临时目录并校验应用包元数据、可执行文件与代码签名一致性。
    public func extractAndValidateBundle(zipURL: URL, expectedVersion: SemanticVersion) async throws -> URL {
        let currentBundleURL = self.currentBundleURL
        let enforceCodeSignature = self.enforceCodeSignature
        let signatureVerifier = self.signatureVerifier
        return try await Task.detached(priority: .utility) {
            try Self.performExtractAndValidate(
                zipURL: zipURL,
                expectedVersion: expectedVersion,
                currentBundleURL: currentBundleURL,
                enforceCodeSignature: enforceCodeSignature,
                signatureVerifier: signatureVerifier
            )
        }.value
    }

    /// 启动脱离当前进程的 /bin/sh 脚本，按位置参数安全执行退出等待、原子替换、回滚与重开。
    public func scheduleReplaceAndRelaunch(stagedAppURL: URL, targetBundleURL: URL, currentPID: Int32) throws {
        guard FileManager.default.fileExists(atPath: stagedAppURL.path),
              canSelfReplaceBundle(at: targetBundleURL) else {
            throw SmartDesktopError.actionFailed(UpdateSettingsText.errorScheduleReplaceFailed)
        }
        let backupName = ".\(targetBundleURL.lastPathComponent)\(AppConstants.updateBackupSuffix).\(UUID().uuidString)"
        let backupURL = targetBundleURL.deletingLastPathComponent().appendingPathComponent(backupName)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: AppConstants.updateShellExecutablePath)
        process.arguments = [
            AppConstants.updateShellCommandFlag,
            AppConstants.updateReplaceScript,
            AppConstants.updateShellPlaceholderArg,
            String(currentPID),
            stagedAppURL.path,
            targetBundleURL.path,
            backupURL.path,
        ]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
    }

    /// 在后台线程同步执行 ditto 解压、应用包查找、Info.plist 与代码签名一致性校验。
    private static func performExtractAndValidate(
        zipURL: URL,
        expectedVersion: SemanticVersion,
        currentBundleURL: URL?,
        enforceCodeSignature: Bool,
        signatureVerifier: BundleSignatureVerifier
    ) throws -> URL {
        let fileManager = FileManager.default
        let stagingRoot = fileManager.temporaryDirectory
            .appendingPathComponent("\(AppConstants.updateStagingDirectoryPrefix)\(UUID().uuidString)", isDirectory: true)
        let extractDir = stagingRoot.appendingPathComponent(AppConstants.updateExtractedSubdirectory, isDirectory: true)
        do {
            try fileManager.createDirectory(at: extractDir, withIntermediateDirectories: true)
            try runDittoExtract(zipURL: zipURL, destinationDirectory: extractDir)
            guard let appURL = findAppBundle(in: extractDir) else {
                throw SmartDesktopError.actionFailed(UpdateSettingsText.errorInstallPrepareFailed)
            }
            try validateExtractedBundle(at: appURL, inside: extractDir, expectedVersion: expectedVersion)
            if enforceCodeSignature, let currentBundleURL {
                try signatureVerifier.verifyUpgradeCompatibility(
                    currentBundleURL: currentBundleURL,
                    candidateBundleURL: appURL
                )
            }
            return appURL
        } catch {
            try? fileManager.removeItem(at: stagingRoot)
            throw error
        }
    }

    /// 调用系统 /usr/bin/ditto -xk 解压 zip 压缩包并校验退出码为零。
    private static func runDittoExtract(zipURL: URL, destinationDirectory: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: AppConstants.updateDittoExecutablePath)
        process.arguments = [AppConstants.updateDittoExtractFlag, zipURL.path, destinationDirectory.path]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw SmartDesktopError.actionFailed(UpdateSettingsText.errorInstallPrepareFailed)
        }
    }

    /// 在解压目录顶层与浅层子目录中查找目标 SmartDesktop.app 应用包。
    private static func findAppBundle(in directory: URL) -> URL? {
        let expectedAppName = "\(CoreConstants.updateExecutableName).\(AppConstants.appBundleExtension)"
        let directCandidate = directory.appendingPathComponent(expectedAppName, isDirectory: true)
        if FileManager.default.fileExists(atPath: directCandidate.path) {
            return directCandidate
        }
        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else {
            return nil
        }
        for case let itemURL as URL in enumerator where itemURL.lastPathComponent == expectedAppName {
            return itemURL
        }
        return nil
    }

    /// 校验解压应用包严格位于临时目录内、非越界符号链接且元数据与主可执行文件完整合法。
    private static func validateExtractedBundle(
        at appURL: URL,
        inside extractDirectory: URL,
        expectedVersion: SemanticVersion
    ) throws {
        guard !isSymbolicLink(at: appURL), PathContainmentGuard.isContained(appURL, inside: extractDirectory) else {
            throw SmartDesktopError.actionFailed(UpdateSettingsText.errorInstallPrepareFailed)
        }
        let infoPlistURL = appURL.appendingPathComponent(AppConstants.infoPlistRelativePath)
        guard !isSymbolicLink(at: infoPlistURL), PathContainmentGuard.isContained(infoPlistURL, inside: appURL) else {
            throw SmartDesktopError.actionFailed(UpdateSettingsText.errorInstallPrepareFailed)
        }
        let data = try Data(contentsOf: infoPlistURL)
        let rawPlist = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
        guard let info = rawPlist as? [String: Any],
              let bundleId = info[AppConstants.infoPlistBundleIdentifierKey] as? String,
              bundleId == CoreConstants.updateBundleIdentifier,
              let versionString = info[AppConstants.infoPlistShortVersionKey] as? String,
              let parsedVersion = SemanticVersion(string: versionString),
              parsedVersion == expectedVersion else {
            throw SmartDesktopError.actionFailed(UpdateSettingsText.errorInstallPrepareFailed)
        }
        let executableURL = appURL
            .appendingPathComponent(AppConstants.bundleMacOSRelativePath, isDirectory: true)
            .appendingPathComponent(CoreConstants.updateExecutableName)
        guard !isSymbolicLink(at: executableURL),
              PathContainmentGuard.isContained(executableURL, inside: appURL),
              FileManager.default.isExecutableFile(atPath: executableURL.path) else {
            throw SmartDesktopError.actionFailed(UpdateSettingsText.errorInstallPrepareFailed)
        }
    }

    /// 判断目标路径本身是否为符号链接，读取属性失败时按防御原则视为符号链接。
    private static func isSymbolicLink(at url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.isSymbolicLinkKey]) else {
            return true
        }
        return values.isSymbolicLink == true
    }
}
