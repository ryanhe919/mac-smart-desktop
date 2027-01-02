// 验证 SEC-H3 对 Cargo.toml Unicode 转义键、反斜杠与非白名单包及编译配置键的严格拦截。
import Foundation
import SmartDesktopCore
import Testing

/// 覆盖 PresetBundleValidator.auditCargoManifest 阶段一安全加固正负例的回归测试套件。
@Suite
struct Phase1CargoAuditSecurityTests {
    /// 验证合法的 [package]、内置离线 sd_plugin_sdk 与白名单 [profile.release] 键零违规通过审计。
    @Test
    func auditCargoManifestAcceptsValidPackageSDKAndProfileKeys() {
        let violations = PresetBundleValidator.auditCargoManifest(CoreTestConstants.secCargoValidManifest)
        #expect(violations.isEmpty)
    }

    /// 验证 Unicode 转义 build 键与节头及值中任意反斜杠均被反斜杠硬禁令立即拒绝。
    @Test
    func auditCargoManifestRejectsUnicodeBuildKeyAndBackslashesInKeysHeadersAndValues() {
        let unicodeViolations = PresetBundleValidator.auditCargoManifest(CoreTestConstants.secCargoUnicodeBuildKey)
        #expect(!unicodeViolations.isEmpty)
        #expect(unicodeViolations.contains { $0.lowercased().contains("backslash") })

        let headerViolations = PresetBundleValidator.auditCargoManifest(CoreTestConstants.secCargoBackslashInHeader)
        #expect(!headerViolations.isEmpty)
        #expect(headerViolations.contains { $0.lowercased().contains("backslash") })

        let valueViolations = PresetBundleValidator.auditCargoManifest(CoreTestConstants.secCargoBackslashInValue)
        #expect(!valueViolations.isEmpty)
        #expect(valueViolations.contains { $0.lowercased().contains("backslash") })
    }

    /// 验证 [package] 与 [profile.release] 中的非白名单键及内联表均被严格拒绝。
    @Test
    func auditCargoManifestRejectsDisallowedPackageAndProfileReleaseKeys() {
        let pkgKeyViolations = PresetBundleValidator.auditCargoManifest(CoreTestConstants.secCargoDisallowedPackageKey)
        #expect(!pkgKeyViolations.isEmpty)
        #expect(pkgKeyViolations.contains { $0.contains("default-run") })

        let pkgTableViolations = PresetBundleValidator.auditCargoManifest(
            CoreTestConstants.secCargoDisallowedPackageInlineTable
        )
        #expect(!pkgTableViolations.isEmpty)

        let profViolations = PresetBundleValidator.auditCargoManifest(CoreTestConstants.secCargoDisallowedProfileKey)
        #expect(!profViolations.isEmpty)
        #expect(profViolations.contains { $0.contains("rpath") })
    }
}
