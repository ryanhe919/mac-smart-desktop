// 扩展 AppUpdateService 实现更新请求构造、流式下载、SHA-256 摘要校验与临时文件清理。
import CryptoKit
import Foundation
import SmartDesktopCore

/// 为 AppUpdateService 扩展网络请求组装、响应校验、流式下载与完整性校验能力。
extension AppUpdateService {
    /// 构造携带标准 GitHub API 协商头与客户端 User-Agent 的只读请求。
    func makeGitHubAPIRequest(url: URL) -> URLRequest {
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
    func makeDownloadRequest(url: URL, timeout: TimeInterval) -> URLRequest {
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = CoreConstants.updateHTTPMethodGET
        request.setValue(userAgentHeaderValue, forHTTPHeaderField: CoreConstants.updateUserAgentHeaderName)
        return request
    }

    /// 返回包含当前语义化版本号的客户端 User-Agent 头文本。
    var userAgentHeaderValue: String {
        "\(CoreConstants.updateUserAgentPrefix)\(currentVersion.description)"
    }

    /// 校验 GitHub API HTTP 响应状态码并在 404、限流或服务端错误时抛出友好领域错误。
    func validateHTTPStatus(_ statusCode: Int) throws {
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
    func friendlyCheckErrorMessage(for error: Error) -> String {
        guard let domainError = error as? SmartDesktopError else {
            return UpdateSettingsText.errorNetwork
        }
        if case .invalidParams = domainError {
            return UpdateSettingsText.errorInvalidRelease
        }
        return domainError.userMessage
    }

    /// 流式下载目标发布压缩包并将所属活动代际的异步下载进度安全同步回主线程状态机。
    func downloadArchive(for release: AppReleaseInfo, generation: UInt64) async throws -> URL {
        let request = makeDownloadRequest(url: release.downloadURL, timeout: CoreConstants.updateDownloadTimeoutSeconds)
        return try await transport.downloadFile(
            from: request,
            maxBytes: CoreConstants.updateMaxArchiveBytes
        ) { [weak self] progress in
            let clamped = min(1.0, max(0.0, progress))
            Task { @MainActor [weak self] in
                guard let self,
                      self.isCurrentDownloadGeneration(generation),
                      case .downloading = self.status else {
                    return
                }
                self.updateStatus(.downloading(release: release, progress: clamped))
            }
        }
    }

    /// 强制解析期望 SHA-256 摘要并使用 CryptoKit 校验已下载压缩包完整性，缺失校验和时拒绝继续。
    func verifyChecksum(zipURL: URL, release: AppReleaseInfo) async throws {
        let expectedHash = try await resolveExpectedSHA256(for: release)
        let actualHash = try await Self.computeSHA256Hex(for: zipURL)
        guard actualHash == expectedHash.lowercased() else {
            throw SmartDesktopError.actionFailed(UpdateSettingsText.errorChecksumMismatch)
        }
    }

    /// 优先返回资产摘要字段中的 SHA-256，否则拉取并解析 SHA256SUMS.txt，任一环节缺失或失败均抛出错误。
    func resolveExpectedSHA256(for release: AppReleaseInfo) async throws -> String {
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
    static func computeSHA256Hex(for fileURL: URL) async throws -> String {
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
    func removeTempFile(_ fileURL: URL?) {
        guard let fileURL else {
            return
        }
        try? FileManager.default.removeItem(at: fileURL)
    }
}
