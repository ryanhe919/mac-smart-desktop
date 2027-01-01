// 验证 Inside-Out 严格签名校验、运行态签名健康评估、ad-hoc/cdhash 升级拦截及替换脚本契约。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopApp

/// 覆盖深层嵌套 Mach-O 严格核验、健康分级、防降级边界与原地替换脚本的实机签名测试套件。
@Suite(.serialized)
struct BundleSignatureHardeningTests {
    /// 验证合法包与嵌套非 Mach-O 及符号链接通过严格校验，而深层未签名或被篡改 Mach-O 均被拦截。
    @Test
    func verifyStrictSignatureAllowsNonMachOAndSymlinkButBlocksBadNestedMachO() throws {
        let sandbox = try EphemeralSigningSandbox()
        defer { sandbox.cleanup() }
        let certSHA1 = try sandbox.provisionSelfSignedCertificate(
            commonName: AppUITestConstants.sigVerifierCertPrimaryCN,
            filePrefix: AppUITestConstants.sigVerifierCertPrimaryPrefix
        )
        let verifier = BundleSignatureVerifier()

        let validApp = try sandbox.createAppBundle(
            inSubdirectory: AppUITestConstants.sigHardeningNestedValidDirName,
            version: AppUITestConstants.updateNewVersion,
            scriptBody: AppUITestConstants.sigVerifierV2ScriptBody
        )
        let helperDataFiles = try sandbox.populateNestedHelperNonMachOAndSymlink(in: validApp)
        for dataFile in helperDataFiles {
            try sandbox.signSingleBinary(at: dataFile, leafSHA1: certSHA1)
        }
        let signedMachO = try sandbox.installNestedMachOBinary(
            in: validApp,
            fileName: AppUITestConstants.sigHardeningSignedMachOName
        )
        try sandbox.signSingleBinary(at: signedMachO, leafSHA1: certSHA1)
        try sandbox.signOuterBundleWithoutDeep(appURL: validApp, leafSHA1: certSHA1)
        try verifier.verifyStrictSignature(at: validApp)

        try sandbox.tamperFile(at: signedMachO)
        assertThrowsSignatureMismatch { try verifier.verifyStrictSignature(at: validApp) }
        try verifyUnsignedNestedMachOIsBlocked(sandbox: sandbox, verifier: verifier, certSHA1: certSHA1)
    }

    /// 验证当前包处于临时 ad-hoc 签名态时，升级校验依然严格拦截被篡改破坏完整性的候选包。
    @Test
    func verifyUpgradeCompatibilityBlocksTamperedCandidateWhenCurrentIsAdHoc() throws {
        let sandbox = try EphemeralSigningSandbox()
        defer { sandbox.cleanup() }
        let currentAdHoc = try sandbox.createAppBundle(
            inSubdirectory: AppUITestConstants.sigVerifierCurrentV1DirName,
            version: AppUITestConstants.updateCurrentVersion,
            scriptBody: AppUITestConstants.sigVerifierV1ScriptBody
        )
        let tamperedCandidate = try sandbox.createAppBundle(
            inSubdirectory: AppUITestConstants.sigVerifierCandidateV2DirName,
            version: AppUITestConstants.updateNewVersion,
            scriptBody: AppUITestConstants.sigVerifierV2ScriptBody
        )
        try sandbox.signAdHoc(appURL: currentAdHoc)
        try sandbox.signAdHoc(appURL: tamperedCandidate)
        try sandbox.tamperSignedAppBundle(tamperedCandidate)

        let verifier = BundleSignatureVerifier()
        assertThrowsSignatureMismatch {
            try verifier.verifyUpgradeCompatibility(
                currentBundleURL: currentAdHoc,
                candidateBundleURL: tamperedCandidate
            )
        }
    }

    /// 验证固定证书当前包严格拦截同证书但需求退化含 cdhash 以及篡改后的候选包。
    @Test
    func verifyUpgradeCompatibilityBlocksCDHashDegradedAndTamperedBundle() throws {
        let sandbox = try EphemeralSigningSandbox()
        defer { sandbox.cleanup() }
        let certSHA1 = try sandbox.provisionSelfSignedCertificate(
            commonName: AppUITestConstants.sigVerifierCertPrimaryCN,
            filePrefix: AppUITestConstants.sigVerifierCertPrimaryPrefix
        )
        let currentV1 = try sandbox.createSignedFixedAppBundle(
            inSubdirectory: AppUITestConstants.sigVerifierCurrentV1DirName,
            version: AppUITestConstants.updateCurrentVersion,
            scriptBody: AppUITestConstants.sigVerifierV1ScriptBody,
            commonName: AppUITestConstants.sigVerifierCertPrimaryCN,
            leafSHA1: certSHA1
        )
        let cdHashCandidate = try sandbox.createAppBundle(
            inSubdirectory: AppUITestConstants.sigHardeningNoReqCandidateDirName,
            version: AppUITestConstants.updateNewVersion,
            scriptBody: AppUITestConstants.sigVerifierV2ScriptBody
        )
        try sandbox.signWithFixedCertCDHashRequirement(appURL: cdHashCandidate, leafSHA1: certSHA1)

        let verifier = BundleSignatureVerifier()
        let degradedSig = try #require(verifier.inspectSignature(at: cdHashCandidate))
        #expect(degradedSig.leafCertificateSHA1 == certSHA1)
        #expect(degradedSig.hasCDHashDesignatedRequirement == true)
        #expect(degradedSig.isTCCPersistent == false)
        assertThrowsSignatureMismatch {
            try verifier.verifyUpgradeCompatibility(currentBundleURL: currentV1, candidateBundleURL: cdHashCandidate)
        }
        try verifyTamperedFixedCandidateIsBlocked(
            sandbox: sandbox,
            verifier: verifier,
            currentV1: currentV1,
            certSHA1: certSHA1
        )
    }

    /// 验证 evaluateSigningHealth 准确区分非 .app 路径、ad-hoc/cdhash 不稳定包与固定证书持久包。
    @Test
    func evaluateSigningHealthClassifiesNonAppAdHocCDHashAndFixedBundles() throws {
        let sandbox = try EphemeralSigningSandbox()
        defer { sandbox.cleanup() }
        let certSHA1 = try sandbox.provisionSelfSignedCertificate(
            commonName: AppUITestConstants.sigVerifierCertPrimaryCN,
            filePrefix: AppUITestConstants.sigVerifierCertPrimaryPrefix
        )
        let verifier = BundleSignatureVerifier()

        let nonAppDir = sandbox.rootURL.appendingPathComponent(AppUITestConstants.updateNonAppDirName, isDirectory: true)
        try FileManager.default.createDirectory(at: nonAppDir, withIntermediateDirectories: true)
        let nonAppResult = verifier.evaluateSigningHealth(at: nonAppDir)
        #expect(nonAppResult.health == .notAppBundle)
        #expect(nonAppResult.signature == nil)

        try verifyAdHocAndCDHashHealth(sandbox: sandbox, verifier: verifier, certSHA1: certSHA1)
        let fixedApp = try sandbox.createSignedFixedAppBundle(
            inSubdirectory: AppUITestConstants.sigHardeningHealthFixedDirName,
            version: AppUITestConstants.updateCurrentVersion,
            scriptBody: AppUITestConstants.sigVerifierV1ScriptBody,
            commonName: AppUITestConstants.sigVerifierCertPrimaryCN,
            leafSHA1: certSHA1
        )
        let fixedResult = verifier.evaluateSigningHealth(at: fixedApp)
        #expect(fixedResult.health == .fixedCertificate)
        #expect(fixedResult.signature?.isTCCPersistent == true)
        #expect(fixedResult.signature?.persistenceIdentityKey == "\(CoreConstants.codeSignLeafIdentityKeyPrefix)\(certSHA1)")
    }

    /// 验证原地更新替换脚本包含隔离属性清除、跨卷 ditto 回退、LaunchServices 刷新及无 -n 重启指令。
    @Test
    func updateReplaceScriptIncludesQuarantineDittoLsregisterAndCleanOpen() {
        let script = AppConstants.updateReplaceScript
        #expect(script.contains(AppUITestConstants.sigHardeningScriptQuarantineToken))
        #expect(script.contains(AppUITestConstants.sigHardeningScriptDittoFallbackToken))
        #expect(script.contains(AppUITestConstants.sigHardeningScriptLsregisterToken))
        #expect(script.contains(AppUITestConstants.sigHardeningScriptCleanOpenToken))
        #expect(script.contains(AppUITestConstants.sigHardeningScriptForbiddenOpenNFlag) == false)
    }

    /// 构造深层嵌套 Mach-O 被剥离签名的应用包并断言 Inside-Out 严格核验将其拦截。
    private func verifyUnsignedNestedMachOIsBlocked(
        sandbox: EphemeralSigningSandbox,
        verifier: BundleSignatureVerifier,
        certSHA1: String
    ) throws {
        let unsignedNestedApp = try sandbox.createAppBundle(
            inSubdirectory: AppUITestConstants.sigHardeningNestedUnsignedDirName,
            version: AppUITestConstants.updateNewVersion,
            scriptBody: AppUITestConstants.sigVerifierV2ScriptBody
        )
        let unsignedMachO = try sandbox.installNestedMachOBinary(
            in: unsignedNestedApp,
            fileName: AppUITestConstants.sigHardeningUnsignedMachOName
        )
        try sandbox.signSingleBinary(at: unsignedMachO, leafSHA1: certSHA1)
        try sandbox.signOuterBundleWithoutDeep(appURL: unsignedNestedApp, leafSHA1: certSHA1)
        try sandbox.removeSignature(at: unsignedMachO)
        assertThrowsSignatureMismatch {
            try verifier.verifyStrictSignature(at: unsignedNestedApp)
        }
    }

    /// 构造同证书签名后遭篡改的候选包并断言固定证书升级校验将其拦截。
    private func verifyTamperedFixedCandidateIsBlocked(
        sandbox: EphemeralSigningSandbox,
        verifier: BundleSignatureVerifier,
        currentV1: URL,
        certSHA1: String
    ) throws {
        let tamperedV2 = try sandbox.createSignedFixedAppBundle(
            inSubdirectory: AppUITestConstants.sigVerifierCandidateV2DirName,
            version: AppUITestConstants.updateNewVersion,
            scriptBody: AppUITestConstants.sigVerifierV2ScriptBody,
            commonName: AppUITestConstants.sigVerifierCertPrimaryCN,
            leafSHA1: certSHA1
        )
        try sandbox.tamperSignedAppBundle(tamperedV2)
        assertThrowsSignatureMismatch {
            try verifier.verifyUpgradeCompatibility(currentBundleURL: currentV1, candidateBundleURL: tamperedV2)
        }
    }

    /// 断言 ad-hoc 包与含 cdhash 退化指定代码需求的应用包均被评估为不稳定签名健康态。
    private func verifyAdHocAndCDHashHealth(
        sandbox: EphemeralSigningSandbox,
        verifier: BundleSignatureVerifier,
        certSHA1: String
    ) throws {
        let adHocApp = try sandbox.createAppBundle(
            inSubdirectory: AppUITestConstants.sigHardeningHealthAdHocDirName,
            version: AppUITestConstants.updateCurrentVersion,
            scriptBody: AppUITestConstants.sigVerifierV1ScriptBody
        )
        try sandbox.signAdHoc(appURL: adHocApp)
        let adHocResult = verifier.evaluateSigningHealth(at: adHocApp)
        #expect(adHocResult.health == .adHocOrUnstable)
        #expect(adHocResult.signature?.isAdHoc == true)
        #expect(adHocResult.signature?.persistenceIdentityKey == nil)

        let cdHashApp = try sandbox.createAppBundle(
            inSubdirectory: AppUITestConstants.sigHardeningHealthCDHashDirName,
            version: AppUITestConstants.updateCurrentVersion,
            scriptBody: AppUITestConstants.sigVerifierV1ScriptBody
        )
        try sandbox.signWithFixedCertCDHashRequirement(appURL: cdHashApp, leafSHA1: certSHA1)
        let cdHashResult = verifier.evaluateSigningHealth(at: cdHashApp)
        #expect(cdHashResult.health == .adHocOrUnstable)
        #expect(cdHashResult.signature?.hasCDHashDesignatedRequirement == true)
    }

    /// 断言同步闭包抛出固定证书签名不一致的 SmartDesktopError.actionFailed 错误。
    private func assertThrowsSignatureMismatch(_ operation: () throws -> Void) {
        let expectedError = SmartDesktopError.actionFailed(UpdateSettingsText.errorSignatureMismatch)
        do {
            try operation()
            Issue.record("Expected signature mismatch error to be thrown")
        } catch let error as SmartDesktopError {
            #expect(error == expectedError)
        } catch {
            Issue.record("Expected SmartDesktopError.actionFailed but got \(error)")
        }
    }
}
