// 负责在严格单一下载与验签信任边界内静默安装、原子切换并回收托管 Rust 工具链。
import CryptoKit
import Darwin
import Foundation
import SmartDesktopCore

/// 封装托管 Rust 工具链单次下载安装所需的版本、架构、可信下载地址与预期 SHA-256 摘要。
public struct ManagedToolchainReleaseSpec: Sendable, Equatable {
    public let version: String
    public let architecture: String
    public let downloadURL: URL
    public let expectedSHA256: String

    /// 使用版本号、目标架构、HTTPS 归档地址与 64 位十六进制 SHA-256 摘要初始化发布规格。
    public init(version: String, architecture: String, downloadURL: URL, expectedSHA256: String) {
        self.version = version
        self.architecture = architecture
        self.downloadURL = downloadURL
        self.expectedSHA256 = expectedSHA256
    }
}

/// 封装托管工具链完成验签、解压与原子切换后的落盘目录与校验摘要结果。
public struct ManagedToolchainInstallResult: Sendable, Equatable {
    public let version: String
    public let architecture: String
    public let installedDirectoryURL: URL
    public let currentSymlinkURL: URL
    public let sha256: String

    /// 使用已安装版本、架构、实际版本目录、current 符号链接地址与核验摘要初始化安装结果。
    public init(
        version: String,
        architecture: String,
        installedDirectoryURL: URL,
        currentSymlinkURL: URL,
        sha256: String
    ) {
        self.version = version
        self.architecture = architecture
        self.installedDirectoryURL = installedDirectoryURL
        self.currentSymlinkURL = currentSymlinkURL
        self.sha256 = sha256
    }
}

/// 定义托管工具链归档下载闭包签名以便单测完全离网注入模拟归档。
public typealias ManagedToolchainDownloadHandler = @Sendable (URL, URL) async throws -> Void

/// 管理轻装版静默托管 Rust 工具链的可信下载、SHA-256 验签、原子切换与磁盘回收。
public actor ManagedToolchainInstaller {
    public nonisolated let toolchainBaseDirectoryURL: URL
    private let processRunner: any ProcessRunnerProtocol
    private let fileSystem: any FileSystemProtocol
    private let downloadHandler: ManagedToolchainDownloadHandler
    private let isExecutableOverride: (@Sendable (String) -> Bool)?

    /// 使用托管根目录、进程执行器、文件系统、可选下载闭包与可执行判定回调初始化安装器。
    public init(
        toolchainBaseDirectoryURL: URL = RustToolchainDetector.defaultToolchainBaseDirectoryURL(),
        processRunner: any ProcessRunnerProtocol = LocalProcessRunner(),
        fileSystem: any FileSystemProtocol = LocalFileSystem(),
        downloadHandler: ManagedToolchainDownloadHandler? = nil,
        isExecutable: (@Sendable (String) -> Bool)? = nil
    ) {
        self.toolchainBaseDirectoryURL = toolchainBaseDirectoryURL
        self.processRunner = processRunner
        self.fileSystem = fileSystem
        self.downloadHandler = downloadHandler ?? Self.defaultDownloadHandler
        isExecutableOverride = isExecutable
    }

    /// 校验下载地址是否严格采用 HTTPS 协议且主机位于官方受信任域名白名单内。
    public static func isTrustedDownloadURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(),
              scheme == CollectorsConstants.managedToolchainHTTPScheme,
              let host = url.host?.lowercased(),
              !host.isEmpty else {
            return false
        }
        return CollectorsConstants.managedToolchainTrustedHosts.contains(host)
    }

    /// 分块流式读取本地文件并计算 64 位小写十六进制 SHA-256 摘要。
    public static func computeFileSHA256(at fileURL: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = try handle.read(upToCount: CollectorsConstants.managedToolchainCryptoChunkSize)
            guard let chunk, !chunk.isEmpty else {
                break
            }
            hasher.update(data: chunk)
        }
        return CoreHashing.sha256Hex(of: hasher.finalize())
    }

    /// 在单一信任边界内下载、验签、解压、校验五件套并原子切换托管工具链当前版本。
    public func install(spec: ManagedToolchainReleaseSpec) async throws -> ManagedToolchainInstallResult {
        let expectedHash = try validateReleaseSpec(spec)
        try fileSystem.createDirectory(at: toolchainBaseDirectoryURL)
        let stagingDir = toolchainBaseDirectoryURL.appendingPathComponent(
            "\(CollectorsConstants.managedToolchainStagingDirPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try fileSystem.createDirectory(at: stagingDir)
        do {
            let archiveURL = try await downloadAndVerifyArchive(spec: spec, expectedHash: expectedHash, in: stagingDir)
            let extractedRoot = try await extractAndValidateBundle(archiveURL: archiveURL, stagingDir: stagingDir)
            let versionDirName = "\(CollectorsConstants.managedToolchainVersionDirPrefix)\(spec.version)-\(spec.architecture)"
            let installedDir = toolchainBaseDirectoryURL.appendingPathComponent(versionDirName, isDirectory: true)
            let currentLink = try installAndSwitchCurrent(from: extractedRoot, to: installedDir)
            try? FileManager.default.removeItem(at: stagingDir)
            _ = try? pruneOldToolchains(keepLatestCount: CollectorsConstants.managedToolchainKeepVersionsCount)
            return ManagedToolchainInstallResult(
                version: spec.version,
                architecture: spec.architecture,
                installedDirectoryURL: installedDir,
                currentSymlinkURL: currentLink,
                sha256: expectedHash
            )
        } catch {
            try? FileManager.default.removeItem(at: stagingDir)
            throw error
        }
    }

    /// 按修改时间保留激活版本及指定数量最新历史版本并清理过期版本与残余暂存目录。
    @discardableResult
    public func pruneOldToolchains(
        keepLatestCount: Int = CollectorsConstants.managedToolchainKeepVersionsCount
    ) throws -> Int {
        guard fileSystem.directoryExists(atPath: toolchainBaseDirectoryURL.path) else {
            return 0
        }
        let entries = try fileSystem.contentsOfDirectory(at: toolchainBaseDirectoryURL, includingHidden: true)
        let activeName = activeCurrentTargetName()
        var versionEntries: [(url: URL, modifiedAt: Date)] = []
        var removedCount = 0
        for entry in entries {
            let name = entry.lastPathComponent
            if name.hasPrefix(CollectorsConstants.managedToolchainStagingDirPrefix)
                || name.hasPrefix(CollectorsConstants.managedToolchainBackupDirPrefix) {
                try? FileManager.default.removeItem(at: entry)
                removedCount += 1
                continue
            }
            if name.hasPrefix(CollectorsConstants.managedToolchainVersionDirPrefix),
               fileSystem.directoryExists(atPath: entry.path) {
                let attrs = try? fileSystem.attributes(at: entry)
                versionEntries.append((entry, attrs?.modifiedAt ?? .distantPast))
            }
        }
        let keepBudget = max(1, keepLatestCount)
        let sorted = versionEntries.sorted { lhs, rhs in
            if lhs.modifiedAt != rhs.modifiedAt {
                return lhs.modifiedAt > rhs.modifiedAt
            }
            return lhs.url.lastPathComponent > rhs.url.lastPathComponent
        }
        var keptNames: Set<String> = []
        if let activeName {
            keptNames.insert(activeName)
        }
        for item in sorted where keptNames.count < keepBudget {
            keptNames.insert(item.url.lastPathComponent)
        }
        for item in sorted where !keptNames.contains(item.url.lastPathComponent) {
            try FileManager.default.removeItem(at: item.url)
            removedCount += 1
        }
        return removedCount
    }

    /// 一键彻底移除托管工具链全部版本目录、current 软链、暂存区与共享 Cargo 缓存。
    public func cleanManagedToolchain() throws {
        guard fileSystem.directoryExists(atPath: toolchainBaseDirectoryURL.path) else {
            return
        }
        let entries = try fileSystem.contentsOfDirectory(at: toolchainBaseDirectoryURL, includingHidden: true)
        for entry in entries {
            try FileManager.default.removeItem(at: entry)
        }
    }

    /// 精确统计托管工具链根目录及其子目录下全部常规文件占用的字节总数且不重复统计软链。
    public func managedDiskUsageBytes() -> Int64 {
        guard fileSystem.directoryExists(atPath: toolchainBaseDirectoryURL.path) else {
            return 0
        }
        let keys: [URLResourceKey] = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]
        guard let enumerator = FileManager.default.enumerator(
            at: toolchainBaseDirectoryURL,
            includingPropertiesForKeys: keys,
            options: []
        ) else {
            return 0
        }
        var totalBytes: Int64 = 0
        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: Set(keys)),
                  values.isSymbolicLink != true,
                  values.isRegularFile == true,
                  let size = values.fileSize else {
                continue
            }
            totalBytes += Int64(size)
        }
        return totalBytes
    }

    /// 在信任边界一次性校验下载 URL 白名单、版本号、架构标识与 SHA-256 格式合法性。
    private func validateReleaseSpec(_ spec: ManagedToolchainReleaseSpec) throws -> String {
        guard Self.isTrustedDownloadURL(spec.downloadURL) else {
            throw SmartDesktopError.actionForbidden("托管工具链下载地址不在受信任 HTTPS 白名单内")
        }
        guard isSafePathToken(spec.version), isSafePathToken(spec.architecture) else {
            throw SmartDesktopError.invalidParams("托管工具链版本或架构标识包含非法字符")
        }
        let normalizedHash = spec.expectedSHA256.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard PluginSignalTopicValidator.isValidSHA256Hex(normalizedHash) else {
            throw SmartDesktopError.invalidParams("托管工具链预期 SHA-256 校验和格式非法")
        }
        return normalizedHash
    }

    /// 下载工具链归档至暂存目录使用固定安全文件名落盘并执行流式 SHA-256 强验签。
    private func downloadAndVerifyArchive(
        spec: ManagedToolchainReleaseSpec,
        expectedHash: String,
        in stagingDir: URL
    ) async throws -> URL {
        let archiveName = Self.safeArchiveFileName(for: spec.downloadURL)
        let archiveURL = stagingDir.appendingPathComponent(archiveName, isDirectory: false)
        try await downloadHandler(spec.downloadURL, archiveURL)
        let actualHash = try Self.computeFileSHA256(at: archiveURL)
        guard actualHash == expectedHash else {
            throw SmartDesktopError.pluginAuditFailed("托管工具链归档 SHA-256 验签失败，已自动清除暂存文件")
        }
        return archiveURL
    }

    /// 按允许的压缩后缀白名单推导固定安全归档文件名，永不信任下载链接的原始文件名片段。
    private static func safeArchiveFileName(for url: URL) -> String {
        let lowerPath = url.path.lowercased()
        for ext in CollectorsConstants.managedToolchainAllowedArchiveExtensions where lowerPath.hasSuffix(ext) {
            return "\(CollectorsConstants.managedToolchainSafeArchiveStem)\(ext)"
        }
        return CollectorsConstants.managedToolchainDefaultArchiveName
    }

    /// 按归档后缀调用系统 tar 解压并核验解压产物包含完整的便携五件套组件。
    private func extractAndValidateBundle(archiveURL: URL, stagingDir: URL) async throws -> URL {
        let extractedDir = stagingDir.appendingPathComponent(
            CollectorsConstants.managedToolchainExtractedDirName,
            isDirectory: true
        )
        try fileSystem.createDirectory(at: extractedDir)
        var args: [String] = []
        let lowerName = archiveURL.lastPathComponent.lowercased()
        if CollectorsConstants.managedToolchainZstdExtensions.contains(where: { lowerName.hasSuffix($0) }) {
            args.append(CollectorsConstants.managedToolchainTarZstdFlag)
        }
        args.append(contentsOf: [
            CollectorsConstants.managedToolchainTarExtractFlag,
            archiveURL.path,
            CollectorsConstants.managedToolchainTarChangeDirFlag,
            extractedDir.path,
        ])
        let output = try await processRunner.run(
            executablePath: CollectorsConstants.managedToolchainTarExecutablePath,
            arguments: args,
            workingDirectory: stagingDir,
            stdinData: nil,
            environment: nil,
            timeoutSeconds: CollectorsConstants.managedToolchainExtractTimeoutSeconds
        )
        guard !output.timedOut, output.exitCode == 0 else {
            let detail = output.stderr.prefix(CoreConstants.pluginMaxLastErrorLength)
            throw SmartDesktopError.actionFailed("解压托管工具链归档失败：\(detail)")
        }
        guard let verifiedRoot = locateVerifiedBundleRoot(in: extractedDir) else {
            throw SmartDesktopError.actionFailed("托管工具链归档缺少必要便携组件，已中止安装")
        }
        return verifiedRoot
    }

    /// 在解压根目录或唯一顶层子目录中定位并通过便携五件套完整性核验。
    private func locateVerifiedBundleRoot(in extractedDir: URL) -> URL? {
        if RustToolchainDetector.validatePortableBundle(
            at: extractedDir,
            fileSystem: fileSystem,
            isExecutable: isExecutableOverride
        ) != nil {
            return extractedDir
        }
        let entries = (try? fileSystem.contentsOfDirectory(at: extractedDir, includingHidden: false)) ?? []
        for entry in entries where fileSystem.directoryExists(atPath: entry.path) {
            if RustToolchainDetector.validatePortableBundle(
                at: entry,
                fileSystem: fileSystem,
                isExecutable: isExecutableOverride
            ) != nil {
                return entry
            }
        }
        return nil
    }

    /// 将校验完毕的工具链目录安全落盘并经 POSIX rename 原子切换 current 符号链接。
    private func installAndSwitchCurrent(from sourceRoot: URL, to targetDir: URL) throws -> URL {
        let fm = FileManager.default
        let backupURL = toolchainBaseDirectoryURL.appendingPathComponent(
            "\(CollectorsConstants.managedToolchainBackupDirPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        var movedBackup = false
        if fm.fileExists(atPath: targetDir.path) {
            try fm.moveItem(at: targetDir, to: backupURL)
            movedBackup = true
        }
        do {
            try fm.moveItem(at: sourceRoot, to: targetDir)
            let currentLink = try atomicallySwitchCurrentSymlink(targetName: targetDir.lastPathComponent)
            if movedBackup {
                try? fm.removeItem(at: backupURL)
            }
            return currentLink
        } catch {
            if movedBackup, !fm.fileExists(atPath: targetDir.path) {
                try? fm.moveItem(at: backupURL, to: targetDir)
            }
            throw error
        }
    }

    /// 创建临时符号链接并调用原子 rename 替换 Toolchain/current 指向目标版本目录。
    private func atomicallySwitchCurrentSymlink(targetName: String) throws -> URL {
        let fm = FileManager.default
        let tempLink = toolchainBaseDirectoryURL.appendingPathComponent(
            "\(CollectorsConstants.managedToolchainTempLinkPrefix)\(UUID().uuidString)",
            isDirectory: false
        )
        let currentLink = toolchainBaseDirectoryURL.appendingPathComponent(
            CollectorsConstants.managedToolchainCurrentSymlinkName,
            isDirectory: false
        )
        try? fm.removeItem(at: tempLink)
        try fm.createSymbolicLink(atPath: tempLink.path, withDestinationPath: targetName)
        let result = rename(tempLink.path, currentLink.path)
        guard result == 0 else {
            try? fm.removeItem(at: tempLink)
            throw SmartDesktopError.actionFailed("原子切换托管工具链 current 符号链接失败（errno=\(errno)）")
        }
        return currentLink
    }

    /// 读取当前 current 符号链接指向的版本目录名用于磁盘回收保护。
    private func activeCurrentTargetName() -> String? {
        let currentLink = toolchainBaseDirectoryURL.appendingPathComponent(
            CollectorsConstants.managedToolchainCurrentSymlinkName,
            isDirectory: false
        )
        guard let dest = try? FileManager.default.destinationOfSymbolicLink(atPath: currentLink.path) else {
            return nil
        }
        return URL(fileURLWithPath: dest).lastPathComponent
    }

    /// 校验版本或架构标识是否仅包含安全文件名字符以防路径穿越。
    private func isSafePathToken(_ token: String) -> Bool {
        token.range(of: CollectorsConstants.managedToolchainSafeTokenRegex, options: .regularExpression) != nil
    }

    /// 默认基于 URLSession 与白名单重定向守卫的受控 HTTPS 归档下载实现。
    private static let defaultDownloadHandler: ManagedToolchainDownloadHandler = { sourceURL, destinationURL in
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = CollectorsConstants.managedToolchainDownloadTimeoutSeconds
        config.timeoutIntervalForResource = CollectorsConstants.managedToolchainDownloadTimeoutSeconds
        let guardDelegate = ToolchainRedirectGuard()
        let session = URLSession(configuration: config, delegate: guardDelegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let (tempURL, response) = try await session.download(from: sourceURL)
        guard let http = response as? HTTPURLResponse,
              http.statusCode >= CollectorsConstants.managedToolchainHTTPStatusOKMin,
              http.statusCode <= CollectorsConstants.managedToolchainHTTPStatusOKMax else {
            try? FileManager.default.removeItem(at: tempURL)
            throw SmartDesktopError.actionFailed("托管工具链下载失败，服务端返回非成功状态")
        }
        if let finalURL = http.url, !isTrustedDownloadURL(finalURL) {
            try? FileManager.default.removeItem(at: tempURL)
            throw SmartDesktopError.actionForbidden("托管工具链下载重定向至非白名单域名，已安全中止")
        }
        let fm = FileManager.default
        if fm.fileExists(atPath: destinationURL.path) {
            try fm.removeItem(at: destinationURL)
        }
        try fm.moveItem(at: tempURL, to: destinationURL)
    }
}

/// 拦截非白名单域名或降级 HTTP 重定向的 URLSession 任务守卫。
private final class ToolchainRedirectGuard: NSObject, URLSessionTaskDelegate, Sendable {
    /// 校验每次 HTTP 重定向目标地址是否仍处于受信任 HTTPS 域名白名单内。
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        if let targetURL = request.url, ManagedToolchainInstaller.isTrustedDownloadURL(targetURL) {
            completionHandler(request)
            return
        }
        completionHandler(nil)
    }
}
