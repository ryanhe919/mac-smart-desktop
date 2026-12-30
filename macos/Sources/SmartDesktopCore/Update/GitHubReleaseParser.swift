// 作为单一信任边界解析 GitHub Releases API 响应与 SHA256SUMS 校验清单。
import Foundation

/// 负责校验并解析 GitHub 最新正式版本响应、架构压缩包选择与 SHA-256 校验和文本。
public enum GitHubReleaseParser {
    /// 解析 GitHub 最新 Release JSON 响应，执行域名、体积与架构校验并比对当前版本。
    public static func parseLatestRelease(
        data: Data,
        currentVersion: SemanticVersion,
        architecture: UpdateArchitecture
    ) throws -> UpdateCheckResult {
        let dto = try decodeReleaseDTO(from: data)
        if dto.draft == true || dto.prerelease == true {
            return .upToDate
        }
        guard let releaseVersion = SemanticVersion(string: dto.tagName) else {
            throw SmartDesktopError.invalidParams("Invalid release semantic version tag: \(dto.tagName)")
        }
        if releaseVersion <= currentVersion {
            return .upToDate
        }
        guard let htmlURL = parseTrustedURL(dto.htmlURL) else {
            throw SmartDesktopError.invalidParams("Untrusted release page URL")
        }
        guard let selectedAsset = selectBestZipAsset(from: dto.assets, architecture: architecture) else {
            throw SmartDesktopError.invalidParams("No compatible macOS zip archive asset found")
        }
        guard selectedAsset.size > 0, selectedAsset.size <= CoreConstants.updateMaxArchiveBytes else {
            throw SmartDesktopError.invalidParams("Release asset size out of allowed bounds")
        }
        guard let downloadURL = parseTrustedURL(selectedAsset.browserDownloadURL) else {
            throw SmartDesktopError.invalidParams("Untrusted release asset download URL")
        }
        let releaseInfo = buildReleaseInfo(
            dto: dto,
            version: releaseVersion,
            htmlURL: htmlURL,
            selectedAsset: selectedAsset,
            downloadURL: downloadURL
        )
        return .updateAvailable(releaseInfo)
    }

    /// 从标准 shasum 文本中匹配目标资产名称并返回合法的小写 64 位 SHA-256 十六进制摘要。
    public static func parseChecksum(from sumsText: String, assetName: String) -> String? {
        let targetName = assetName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !targetName.isEmpty else {
            return nil
        }
        for rawLine in sumsText.components(separatedBy: .newlines) {
            if let digest = parseChecksumLine(rawLine, targetAssetName: targetName) {
                return digest
            }
        }
        return nil
    }

    /// 校验给定 URL 是否为受信任的 HTTPS 更新域名地址。
    public static func isTrustedUpdateURL(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == CoreConstants.updateHTTPScheme,
              let host = url.host?.lowercased() else {
            return false
        }
        return CoreConstants.updateAllowedDownloadHosts.contains(host)
    }

    /// 校验给定字符串是否为合法的 64 位十六进制 SHA-256 摘要。
    public static func isValidSHA256Hex(_ value: String) -> Bool {
        guard value.count == CoreConstants.updateSHA256HexLength else {
            return false
        }
        return value.unicodeScalars.allSatisfy { scalar in
            (scalar >= "0" && scalar <= "9")
                || (scalar >= "a" && scalar <= "f")
                || (scalar >= "A" && scalar <= "F")
        }
    }

    /// 解码原始 GitHub Release JSON 载荷并在格式不合法时抛出领域错误。
    private static func decodeReleaseDTO(from data: Data) throws -> GitHubReleaseDTO {
        do {
            return try JSONDecoder().decode(GitHubReleaseDTO.self, from: data)
        } catch {
            throw SmartDesktopError.invalidParams("Malformed GitHub release JSON payload")
        }
    }

    /// 将校验通过的 Release DTO 与所选资产组装为强类型 AppReleaseInfo 模型。
    private static func buildReleaseInfo(
        dto: GitHubReleaseDTO,
        version: SemanticVersion,
        htmlURL: URL,
        selectedAsset: GitHubAssetDTO,
        downloadURL: URL
    ) -> AppReleaseInfo {
        let rawTitle = dto.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let resolvedTitle = rawTitle.isEmpty ? dto.tagName : rawTitle
        let notes = truncateReleaseNotes(dto.body ?? "")
        let expectedSHA256 = parseAssetDigest(selectedAsset.digest)
        let checksumURL = findTrustedChecksumURL(in: dto.assets)
        return AppReleaseInfo(
            tagName: dto.tagName,
            version: version,
            title: resolvedTitle,
            releaseNotes: notes,
            htmlURL: htmlURL,
            assetName: selectedAsset.name,
            downloadURL: downloadURL,
            assetSizeBytes: selectedAsset.size,
            checksumURL: checksumURL,
            expectedSHA256: expectedSHA256,
            publishedAt: dto.publishedAt
        )
    }

    /// 按当前芯片架构、通用架构与标准命名三档优先级挑选最适配的压缩包资产。
    private static func selectBestZipAsset(
        from assets: [GitHubAssetDTO],
        architecture: UpdateArchitecture
    ) -> GitHubAssetDTO? {
        let zipAssets = assets.filter {
            $0.name.lowercased().hasSuffix(CoreConstants.updateAssetZipExtension)
        }
        let archToken = architecture.assetToken.lowercased()
        let archMatches = zipAssets.filter { $0.name.lowercased().contains(archToken) }
        if let preferred = pickPreferredNamedAsset(from: archMatches) {
            return preferred
        }
        let universalMatches = zipAssets.filter {
            $0.name.lowercased().contains(CoreConstants.updateUniversalArchToken)
        }
        if let preferred = pickPreferredNamedAsset(from: universalMatches) {
            return preferred
        }
        return zipAssets.first {
            $0.name.hasPrefix(CoreConstants.updateAssetNamePrefix)
                && !containsSpecificArchitectureToken($0.name)
        }
    }

    /// 判断资产名称是否包含任一特定芯片架构标识词以避免跨架构误匹配。
    private static func containsSpecificArchitectureToken(_ assetName: String) -> Bool {
        let lowered = assetName.lowercased()
        return lowered.contains(CoreConstants.updateArm64ArchToken)
            || lowered.contains(CoreConstants.updateX8664ArchToken)
    }

    /// 在同优先级候选列表中优先返回以标准应用前缀开头的资产条目。
    private static func pickPreferredNamedAsset(from candidates: [GitHubAssetDTO]) -> GitHubAssetDTO? {
        if let prefixed = candidates.first(where: { $0.name.hasPrefix(CoreConstants.updateAssetNamePrefix) }) {
            return prefixed
        }
        return candidates.first
    }

    /// 解析单个 URL 字符串并强制校验其属于受信任的 HTTPS 域名白名单。
    private static func parseTrustedURL(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), isTrustedUpdateURL(url) else {
            return nil
        }
        return url
    }

    /// 解析 GitHub Release 资产自带的可选 sha256 摘要字段。
    private static func parseAssetDigest(_ rawDigest: String?) -> String? {
        guard let rawDigest else {
            return nil
        }
        let lowered = rawDigest.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard lowered.hasPrefix(CoreConstants.updateDigestSHA256Prefix) else {
            return nil
        }
        let hex = String(lowered.dropFirst(CoreConstants.updateDigestSHA256Prefix.count))
        return isValidSHA256Hex(hex) ? hex : nil
    }

    /// 从 Release 资产列表中查找受信任的 SHA256SUMS.txt 校验和文件下载地址。
    private static func findTrustedChecksumURL(in assets: [GitHubAssetDTO]) -> URL? {
        let checksumAsset = assets.first {
            $0.name.caseInsensitiveCompare(CoreConstants.updateChecksumFileName) == .orderedSame
        }
        guard let checksumAsset else {
            return nil
        }
        return parseTrustedURL(checksumAsset.browserDownloadURL)
    }

    /// 裁剪并限制发布说明长度至安全显示字符上限。
    private static func truncateReleaseNotes(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > CoreConstants.updateMaxReleaseNotesLength else {
            return trimmed
        }
        return String(trimmed.prefix(CoreConstants.updateMaxReleaseNotesLength))
    }

    /// 解析单行 shasum 输出并在文件名命中目标资产时返回规范化小写十六进制摘要。
    private static func parseChecksumLine(_ rawLine: String, targetAssetName: String) -> String? {
        let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let splitIndex = trimmed.firstIndex(where: \.isWhitespace) else {
            return nil
        }
        let hashPart = String(trimmed[..<splitIndex])
        guard isValidSHA256Hex(hashPart) else {
            return nil
        }
        let remainder = trimmed[splitIndex...].trimmingCharacters(in: .whitespaces)
        let normalizedName = normalizeChecksumFileName(remainder)
        let lastComponent = URL(fileURLWithPath: normalizedName).lastPathComponent
        guard normalizedName == targetAssetName || lastComponent == targetAssetName else {
            return nil
        }
        return hashPart.lowercased()
    }

    /// 剥离校验清单文件名可能携带的前导星号与相对目录前缀。
    private static func normalizeChecksumFileName(_ raw: String) -> String {
        var name = raw
        if name.hasPrefix(CoreConstants.updateChecksumBinaryPrefix) {
            name = String(name.dropFirst(CoreConstants.updateChecksumBinaryPrefix.count))
        }
        while name.hasPrefix(CoreConstants.updateChecksumRelativePrefix) {
            name = String(name.dropFirst(CoreConstants.updateChecksumRelativePrefix.count))
        }
        return name.trimmingCharacters(in: .whitespaces)
    }
}

/// 映射 GitHub Releases API 顶层 JSON 响应字段的内部解码传输模型。
private struct GitHubReleaseDTO: Decodable {
    let tagName: String
    let name: String?
    let body: String?
    let htmlURL: String
    let publishedAt: String?
    let draft: Bool?
    let prerelease: Bool?
    let assets: [GitHubAssetDTO]

    /// 映射 GitHub API 下划线命名键到 Swift 驼峰属性。
    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case body
        case htmlURL = "html_url"
        case publishedAt = "published_at"
        case draft
        case prerelease
        case assets
    }
}

/// 映射 GitHub Releases API 单条资产 JSON 字段的内部解码传输模型。
private struct GitHubAssetDTO: Decodable {
    let name: String
    let browserDownloadURL: String
    let size: Int64
    let digest: String?

    /// 映射 GitHub 资产下划线命名键到 Swift 驼峰属性。
    enum CodingKeys: String, CodingKey {
        case name
        case browserDownloadURL = "browser_download_url"
        case size
        case digest
    }
}
