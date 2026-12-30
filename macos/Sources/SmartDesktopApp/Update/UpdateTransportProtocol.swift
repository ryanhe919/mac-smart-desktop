// 定义应用更新网络传输与 macOS 应用包解压替换的外部 I/O 协议及真实系统实现。
import Foundation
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

/// 基于 URLSession.shared 实现的更新元数据拉取与限额流式下载传输器。
public struct URLSessionUpdateTransport: UpdateHTTPTransport {
    /// 初始化默认 URLSession 更新网络传输实现。
    public init() {}

    /// 通过 URLSession.shared 执行元数据或校验和请求并返回响应体与状态码。
    public func fetchData(from request: URLRequest) async throws -> (Data, Int) {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw SmartDesktopError.actionFailed(UpdateSettingsText.errorNetwork)
        }
        return (data, httpResponse.statusCode)
    }

    /// 通过 URLSession.shared.bytes 流式下载压缩包至受控临时文件并实时汇报进度。
    public func downloadFile(
        from request: URLRequest,
        maxBytes: Int64,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw SmartDesktopError.actionFailed(UpdateSettingsText.errorNetwork)
        }
        guard let finalURL = httpResponse.url, GitHubReleaseParser.isTrustedUpdateURL(finalURL) else {
            throw SmartDesktopError.actionFailed(UpdateSettingsText.errorUntrustedRedirect)
        }
        guard (CoreConstants.updateHTTPStatusOKMin ... CoreConstants.updateHTTPStatusOKMax)
            .contains(httpResponse.statusCode) else {
            throw SmartDesktopError.actionFailed(
                String(format: UpdateSettingsText.errorServerFormat, httpResponse.statusCode)
            )
        }
        let expectedLength = httpResponse.expectedContentLength
        if expectedLength > maxBytes {
            throw SmartDesktopError.actionFailed(UpdateSettingsText.errorArchiveTooLarge)
        }
        return try await writeStreamToTempFile(
            bytes: bytes,
            expectedLength: expectedLength,
            maxBytes: maxBytes,
            onProgress: onProgress
        )
    }

    /// 创建临时下载目标文件并流式写入响应字节，异常时自动清理半成品文件。
    private func writeStreamToTempFile(
        bytes: URLSession.AsyncBytes,
        expectedLength: Int64,
        maxBytes: Int64,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "\(AppConstants.updateStagingDirectoryPrefix)\(UUID().uuidString)\(AppConstants.updateDownloadFileSuffix)"
            )
        FileManager.default.createFile(atPath: tempURL.path, contents: nil)
        do {
            let handle = try FileHandle(forWritingTo: tempURL)
            defer { try? handle.close() }
            try await copyBytes(
                bytes,
                to: handle,
                expectedLength: expectedLength,
                maxBytes: maxBytes,
                onProgress: onProgress
            )
            return tempURL
        } catch {
            try? FileManager.default.removeItem(at: tempURL)
            throw error
        }
    }

    /// 分块缓冲写入异步字节流并按节流步长汇报归一化下载进度。
    private func copyBytes(
        _ bytes: URLSession.AsyncBytes,
        to handle: FileHandle,
        expectedLength: Int64,
        maxBytes: Int64,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        var buffer = Data()
        buffer.reserveCapacity(AppConstants.updateDownloadBufferSize)
        var receivedBytes: Int64 = 0
        var lastReported: Double = 0
        for try await byte in bytes {
            buffer.append(byte)
            receivedBytes += 1
            if receivedBytes > maxBytes {
                throw SmartDesktopError.actionFailed(UpdateSettingsText.errorArchiveTooLarge)
            }
            if buffer.count >= AppConstants.updateDownloadBufferSize {
                try handle.write(contentsOf: buffer)
                buffer.removeAll(keepingCapacity: true)
                lastReported = emitProgressIfNeeded(
                    receivedBytes: receivedBytes,
                    expectedLength: expectedLength,
                    lastReported: lastReported,
                    onProgress: onProgress
                )
            }
        }
        if !buffer.isEmpty {
            try handle.write(contentsOf: buffer)
        }
        onProgress(1.0)
    }

    /// 在已知总长度且进度增幅达到阈值时向上层汇报下载百分比。
    private func emitProgressIfNeeded(
        receivedBytes: Int64,
        expectedLength: Int64,
        lastReported: Double,
        onProgress: @escaping @Sendable (Double) -> Void
    ) -> Double {
        guard expectedLength > 0 else {
            return lastReported
        }
        let ratio = min(1.0, max(0.0, Double(receivedBytes) / Double(expectedLength)))
        if ratio - lastReported >= AppConstants.updateProgressEmitStep {
            onProgress(ratio)
            return ratio
        }
        return lastReported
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
        guard !isSymbolicLink(at: appURL), isContained(appURL, inside: extractDirectory) else {
            throw SmartDesktopError.actionFailed(UpdateSettingsText.errorInstallPrepareFailed)
        }
        let infoPlistURL = appURL.appendingPathComponent(AppConstants.infoPlistRelativePath)
        guard !isSymbolicLink(at: infoPlistURL), isContained(infoPlistURL, inside: appURL) else {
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
              isContained(executableURL, inside: appURL),
              FileManager.default.isExecutableFile(atPath: executableURL.path) else {
            throw SmartDesktopError.actionFailed(UpdateSettingsText.errorInstallPrepareFailed)
        }
    }

    /// 校验目标路径解析符号链接后严格归属于指定根目录内部。
    private static func isContained(_ candidateURL: URL, inside rootURL: URL) -> Bool {
        let resolvedRoot = rootURL.resolvingSymlinksInPath().standardizedFileURL.path
        let resolvedCandidate = candidateURL.resolvingSymlinksInPath().standardizedFileURL.path
        let rootPrefix = resolvedRoot.hasSuffix("/") ? resolvedRoot : "\(resolvedRoot)/"
        return resolvedCandidate.hasPrefix(rootPrefix)
    }

    /// 判断目标路径本身是否为符号链接，读取属性失败时按防御原则视为符号链接。
    private static func isSymbolicLink(at url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.isSymbolicLinkKey]) else {
            return true
        }
        return values.isSymbolicLink == true
    }
}
