// 验证 SemanticVersion、GitHubReleaseParser 安全边界、校验和解析及 UserPreferences 更新字段兼容性。
import Foundation
import SmartDesktopCore
import Testing

/// 覆盖版本更新核心领域模型、解析安全单边界与偏好持久化的单元测试套件。
struct AppUpdateCoreTests {
    /// 验证 SemanticVersion 解析合法前缀、预发布与构建元数据并拒绝非法版本字符串。
    @Test
    func semanticVersionParsesValidAndRejectsInvalidInputs() throws {
        let vLower = try #require(SemanticVersion(string: CoreTestConstants.semVerLowerPrefix))
        #expect(vLower == SemanticVersion(major: 0, minor: 2, patch: 0))
        #expect(vLower.description == CoreTestConstants.semVerV020)

        let vUpper = try #require(SemanticVersion(string: CoreTestConstants.semVerUpperPrefix))
        #expect(vUpper == SemanticVersion(major: 1, minor: 2, patch: 3))

        let vBeta = try #require(SemanticVersion(string: CoreTestConstants.semVerPrerelease))
        #expect(vBeta == SemanticVersion(major: 1, minor: 2, patch: 3, prerelease: CoreTestConstants.updateBetaPrereleaseTokens))
        #expect(vBeta.description == CoreTestConstants.semVerPrerelease)

        let vBuild = try #require(SemanticVersion(string: CoreTestConstants.semVerWithBuild))
        #expect(vBuild == SemanticVersion(major: 1, minor: 2, patch: 3))

        for invalid in CoreTestConstants.semVerInvalidInputs {
            #expect(SemanticVersion(string: invalid) == nil)
        }
    }

    /// 验证 SemanticVersion 严格遵循 SemVer 2.0.0 正式版、预发布数字与构建元数据比较规则。
    @Test
    func semanticVersionFollowsStrictSemVerComparisonRules() throws {
        let release123 = try #require(SemanticVersion(string: CoreTestConstants.semVerRelease123))
        let rc1 = try #require(SemanticVersion(string: CoreTestConstants.semVerRC1))
        let beta2 = try #require(SemanticVersion(string: CoreTestConstants.semVerBeta2))
        let beta10 = try #require(SemanticVersion(string: CoreTestConstants.semVerBeta10))
        let numericPre = try #require(SemanticVersion(string: CoreTestConstants.semVerNumericPre))
        let alphaPre = try #require(SemanticVersion(string: CoreTestConstants.semVerAlphaPre))
        let build1 = try #require(SemanticVersion(string: CoreTestConstants.semVerBuild1))
        let v010 = try #require(SemanticVersion(string: CoreTestConstants.semVerV010))
        let v020 = try #require(SemanticVersion(string: CoreTestConstants.semVerV020))

        #expect(release123 > rc1)
        #expect(beta10 > beta2)
        #expect(numericPre < alphaPre)
        #expect(build1 == release123)
        #expect(!(build1 < release123))
        #expect(!(release123 < build1))
        #expect(v020 > v010)
    }

    /// 验证 GitHubReleaseParser 正确识别新版、同版、旧版以及草稿与预发布忽略规则。
    @Test
    func gitHubReleaseParserEvaluatesVersionFreshnessAndDraftFlags() throws {
        let current = try #require(SemanticVersion(string: CoreTestConstants.semVerV010))
        let armAsset = makeAssetJSON(
            name: CoreTestConstants.updateArm64AssetName,
            digest: "\(CoreConstants.updateDigestSHA256Prefix)\(CoreTestConstants.updateValidSHA256Upper)"
        )
        let sumsAsset = makeAssetJSON(
            name: CoreConstants.updateChecksumFileName,
            size: CoreTestConstants.updateChecksumFileSize
        )
        let newerData = try makeReleaseJSON(tag: CoreTestConstants.updateSampleTag, assets: [armAsset, sumsAsset])

        let result = try GitHubReleaseParser.parseLatestRelease(
            data: newerData,
            currentVersion: current,
            architecture: .arm64
        )
        guard case let .updateAvailable(info) = result else {
            Issue.record("Expected updateAvailable for newer release")
            return
        }
        #expect(info.tagName == CoreTestConstants.updateSampleTag)
        #expect(info.version == SemanticVersion(major: 0, minor: 2, patch: 0))
        #expect(info.assetName == CoreTestConstants.updateArm64AssetName)
        #expect(info.expectedSHA256 == CoreTestConstants.updateValidSHA256Lower)
        #expect(info.checksumURL?.lastPathComponent == CoreConstants.updateChecksumFileName)

        let sameData = try makeReleaseJSON(tag: CoreTestConstants.updateSameTag, assets: [armAsset])
        let olderData = try makeReleaseJSON(tag: CoreTestConstants.updateOlderTag, assets: [armAsset])
        let draftData = try makeReleaseJSON(tag: CoreTestConstants.updateSampleTag, draft: true, assets: [armAsset])
        let preData = try makeReleaseJSON(tag: CoreTestConstants.updateSampleTag, prerelease: true, assets: [armAsset])

        #expect(try GitHubReleaseParser.parseLatestRelease(data: sameData, currentVersion: current, architecture: .arm64) == .upToDate)
        #expect(try GitHubReleaseParser.parseLatestRelease(data: olderData, currentVersion: current, architecture: .arm64) == .upToDate)
        #expect(try GitHubReleaseParser.parseLatestRelease(data: draftData, currentVersion: current, architecture: .arm64) == .upToDate)
        #expect(try GitHubReleaseParser.parseLatestRelease(data: preData, currentVersion: current, architecture: .arm64) == .upToDate)
    }

    /// 验证资产挑选按精确架构、通用架构到标准命名压缩包三档优先级回退。
    @Test
    func gitHubReleaseParserSelectsAssetsByArchitecturePriority() throws {
        let current = try #require(SemanticVersion(string: CoreTestConstants.semVerV010))
        let generic = makeAssetJSON(name: CoreTestConstants.updateGenericZipAssetName)
        let universal = makeAssetJSON(name: CoreTestConstants.updateUniversalAssetName)
        let arm64 = makeAssetJSON(name: CoreTestConstants.updateArm64AssetName)
        let x8664 = makeAssetJSON(name: CoreTestConstants.updateX8664AssetName)

        let allAssetsData = try makeReleaseJSON(
            tag: CoreTestConstants.updateSampleTag,
            assets: [generic, universal, x8664, arm64]
        )
        let armResult = try GitHubReleaseParser.parseLatestRelease(data: allAssetsData, currentVersion: current, architecture: .arm64)
        let x86Result = try GitHubReleaseParser.parseLatestRelease(data: allAssetsData, currentVersion: current, architecture: .x8664)
        #expect(extractedAssetName(from: armResult) == CoreTestConstants.updateArm64AssetName)
        #expect(extractedAssetName(from: x86Result) == CoreTestConstants.updateX8664AssetName)

        let universalFallbackData = try makeReleaseJSON(
            tag: CoreTestConstants.updateSampleTag,
            assets: [generic, universal, x8664]
        )
        let universalResult = try GitHubReleaseParser.parseLatestRelease(
            data: universalFallbackData,
            currentVersion: current,
            architecture: .arm64
        )
        #expect(extractedAssetName(from: universalResult) == CoreTestConstants.updateUniversalAssetName)

        let genericFallbackData = try makeReleaseJSON(
            tag: CoreTestConstants.updateSampleTag,
            assets: [x8664, generic]
        )
        let genericResult = try GitHubReleaseParser.parseLatestRelease(
            data: genericFallbackData,
            currentVersion: current,
            architecture: .arm64
        )
        #expect(extractedAssetName(from: genericResult) == CoreTestConstants.updateGenericZipAssetName)
    }

    /// 验证仅存在对端异构芯片架构压缩包时严格拒绝误选并抛出 invalidParams 错误。
    @Test
    func gitHubReleaseParserRejectsOppositeArchitectureOnlyRelease() throws {
        let current = try #require(SemanticVersion(string: CoreTestConstants.semVerV010))
        let x86OnlyData = try makeReleaseJSON(
            tag: CoreTestConstants.updateSampleTag,
            assets: [makeAssetJSON(name: CoreTestConstants.updateX8664AssetName)]
        )
        let armOnlyData = try makeReleaseJSON(
            tag: CoreTestConstants.updateSampleTag,
            assets: [makeAssetJSON(name: CoreTestConstants.updateArm64AssetName)]
        )

        assertThrowsInvalidParams {
            _ = try GitHubReleaseParser.parseLatestRelease(
                data: x86OnlyData,
                currentVersion: current,
                architecture: .arm64
            )
        }
        assertThrowsInvalidParams {
            _ = try GitHubReleaseParser.parseLatestRelease(
                data: armOnlyData,
                currentVersion: current,
                architecture: .x8664
            )
        }
    }

    /// 验证单一信任边界严格拦截非 HTTPS、非白名单域名、越界体积、无 zip 资产及损坏载荷。
    @Test
    func gitHubReleaseParserRejectsUntrustedURLsInvalidSizesAndMissingArchives() throws {
        let current = try #require(SemanticVersion(string: CoreTestConstants.semVerV010))
        let validAsset = makeAssetJSON(name: CoreTestConstants.updateArm64AssetName)
        let payloads: [Data] = try [
            makeReleaseJSON(
                tag: CoreTestConstants.updateSampleTag,
                assets: [makeAssetJSON(name: CoreTestConstants.updateArm64AssetName, url: CoreTestConstants.updateInsecureDownloadURL)]
            ),
            makeReleaseJSON(
                tag: CoreTestConstants.updateSampleTag,
                assets: [makeAssetJSON(name: CoreTestConstants.updateArm64AssetName, url: CoreTestConstants.updateEvilDownloadURL)]
            ),
            makeReleaseJSON(tag: CoreTestConstants.updateSampleTag, htmlURL: CoreTestConstants.updateInsecureHTMLURL, assets: [validAsset]),
            makeReleaseJSON(tag: CoreTestConstants.updateSampleTag, htmlURL: CoreTestConstants.updateEvilHTMLURL, assets: [validAsset]),
            makeReleaseJSON(
                tag: CoreTestConstants.updateSampleTag,
                assets: [makeAssetJSON(name: CoreTestConstants.updateArm64AssetName, size: CoreTestConstants.updateZeroAssetSize)]
            ),
            makeReleaseJSON(
                tag: CoreTestConstants.updateSampleTag,
                assets: [makeAssetJSON(name: CoreTestConstants.updateArm64AssetName, size: CoreTestConstants.updateOversizedAssetSize)]
            ),
            makeReleaseJSON(
                tag: CoreTestConstants.updateSampleTag,
                assets: [makeAssetJSON(name: CoreTestConstants.updateUnrelatedDmgName)]
            ),
            makeReleaseJSON(tag: CoreTestConstants.updateInvalidTag, assets: [validAsset]),
            Data(CoreTestConstants.updateMalformedJSON.utf8),
        ]

        for payload in payloads {
            assertThrowsInvalidParams {
                _ = try GitHubReleaseParser.parseLatestRelease(
                    data: payload,
                    currentVersion: current,
                    architecture: .arm64
                )
            }
        }
    }

    /// 验证 SHA256SUMS.txt 文本解析兼容多种文件名前缀、大小写归一化并拦截缺失或损坏摘要。
    @Test
    func gitHubReleaseParserParsesChecksumsAndRejectsCorruptEntries() {
        let sumsText = [
            "\(CoreTestConstants.updateAltSHA256Lower)  \(CoreTestConstants.updateX8664AssetName)",
            "\(CoreTestConstants.updateValidSHA256Upper) *\(CoreTestConstants.updateArm64AssetName)",
            "\(CoreTestConstants.updateValidSHA256Upper)  ./\(CoreTestConstants.updateUniversalAssetName)",
            "\(CoreTestConstants.updateShortCorruptHex)  \(CoreTestConstants.updateGenericZipAssetName)",
            "\(CoreTestConstants.updateNonHexDigest)  \(CoreTestConstants.updateCorruptChecksumAssetName)",
        ].joined(separator: "\n")

        #expect(
            GitHubReleaseParser.parseChecksum(from: sumsText, assetName: CoreTestConstants.updateX8664AssetName)
                == CoreTestConstants.updateAltSHA256Lower
        )
        #expect(
            GitHubReleaseParser.parseChecksum(from: sumsText, assetName: CoreTestConstants.updateArm64AssetName)
                == CoreTestConstants.updateValidSHA256Lower
        )
        #expect(
            GitHubReleaseParser.parseChecksum(from: sumsText, assetName: CoreTestConstants.updateUniversalAssetName)
                == CoreTestConstants.updateValidSHA256Lower
        )
        #expect(GitHubReleaseParser.parseChecksum(from: sumsText, assetName: CoreTestConstants.updateGenericZipAssetName) == nil)
        #expect(GitHubReleaseParser.parseChecksum(from: sumsText, assetName: CoreTestConstants.updateCorruptChecksumAssetName) == nil)
        #expect(GitHubReleaseParser.parseChecksum(from: sumsText, assetName: CoreTestConstants.updateMissingChecksumAssetName) == nil)
        #expect(GitHubReleaseParser.parseChecksum(from: sumsText, assetName: CoreTestConstants.updateBlankAssetName) == nil)
    }

    /// 验证旧版 UserPreferences JSON 缺省自动更新字段时安全回退且新字段经仓储持久化无损往返。
    @Test
    func userPreferencesUpdateFieldsAreBackwardCompatibleAndPersistRoundTrip() throws {
        let legacyData = Data(CoreTestConstants.updateLegacyPrefsWithoutUpdateFieldsJSON.utf8)
        let decodedLegacy = try JSONDecoder().decode(UserPreferences.self, from: legacyData)
        #expect(decodedLegacy.autoCheckUpdates == true)
        #expect(decodedLegacy.skippedUpdateVersion == nil)

        var updated = decodedLegacy
        updated.autoCheckUpdates = false
        updated.skippedUpdateVersion = CoreTestConstants.updateSkippedVersionSample

        let database = try SQLiteDatabase.inMemory()
        let repository = PreferencesRepository(database: database)
        try repository.save(updated, updatedAt: CoreTestConstants.initialClockMs)
        let reloaded = try repository.load()
        #expect(reloaded == updated)
        #expect(reloaded.autoCheckUpdates == false)
        #expect(reloaded.skippedUpdateVersion == CoreTestConstants.updateSkippedVersionSample)
    }

    /// 构造单条 GitHub Release 资产 JSON 字典夹具。
    private func makeAssetJSON(
        name: String,
        url: String? = nil,
        size: Int64 = CoreTestConstants.updateValidAssetSize,
        digest: String? = nil
    ) -> [String: Any] {
        var asset: [String: Any] = [
            "name": name,
            "browser_download_url": url ?? "\(CoreTestConstants.updateTrustedDownloadBase)\(name)",
            "size": size,
        ]
        if let digest {
            asset["digest"] = digest
        }
        return asset
    }

    /// 将 Release 字段与资产数组序列化为标准 GitHub Releases API JSON 数据。
    private func makeReleaseJSON(
        tag: String,
        htmlURL: String = CoreTestConstants.updateTrustedHTMLURL,
        draft: Bool = false,
        prerelease: Bool = false,
        assets: [[String: Any]]
    ) throws -> Data {
        let payload: [String: Any] = [
            "tag_name": tag,
            "name": CoreTestConstants.updateSampleTitle,
            "body": CoreTestConstants.updateSampleNotes,
            "html_url": htmlURL,
            "published_at": CoreTestConstants.updateSamplePublishedAt,
            "draft": draft,
            "prerelease": prerelease,
            "assets": assets,
        ]
        return try JSONSerialization.data(withJSONObject: payload, options: [])
    }

    /// 从 UpdateCheckResult 中提取选中资产名称以便验证架构优先级。
    private func extractedAssetName(from result: UpdateCheckResult) -> String? {
        guard case let .updateAvailable(info) = result else {
            return nil
        }
        return info.assetName
    }

    /// 断言给定解析闭包抛出 SmartDesktopError.invalidParams 领域错误。
    private func assertThrowsInvalidParams(_ body: () throws -> Void) {
        do {
            try body()
            Issue.record("Expected SmartDesktopError.invalidParams to be thrown")
        } catch let error as SmartDesktopError {
            guard case .invalidParams = error else {
                Issue.record("Expected invalidParams but got \(error)")
                return
            }
        } catch {
            Issue.record("Expected SmartDesktopError.invalidParams but got \(error)")
        }
    }
}
