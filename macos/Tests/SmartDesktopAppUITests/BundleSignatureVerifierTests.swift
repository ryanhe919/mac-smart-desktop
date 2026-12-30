// 基于隔离临时目录与独立临时钥匙串验证 BundleSignatureVerifier 实机代码签名提取与防降级拦截。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopApp

/// 覆盖 macOS 应用包 ad-hoc 过渡、固定自签名证书一致性校验与异源降级拦截的实机签名测试套件。
@Suite(.serialized)
struct BundleSignatureVerifierTests {
    /// 验证 ad-hoc 临时应用包识别为非固定证书、无效路径返回 nil，且允许 ad-hoc 之间的过渡升级。
    @Test
    func inspectSignatureAndUpgradeCompatibilityAllowAdHocTransition() throws {
        let sandbox = try EphemeralSigningSandbox()
        defer { sandbox.cleanup() }

        let verifier = BundleSignatureVerifier()
        let currentApp = try sandbox.createAppBundle(
            inSubdirectory: AppUITestConstants.sigVerifierCurrentV1DirName,
            version: AppUITestConstants.updateCurrentVersion,
            scriptBody: AppUITestConstants.sigVerifierV1ScriptBody
        )
        let candidateApp = try sandbox.createAppBundle(
            inSubdirectory: AppUITestConstants.sigVerifierCandidateV2DirName,
            version: AppUITestConstants.updateNewVersion,
            scriptBody: AppUITestConstants.sigVerifierV2ScriptBody
        )
        try sandbox.signAdHoc(appURL: currentApp)
        try sandbox.signAdHoc(appURL: candidateApp)

        let inspected = try #require(verifier.inspectSignature(at: currentApp))
        #expect(inspected.isAdHoc == true)
        #expect(inspected.teamIdentifier == nil)
        #expect(inspected.hasFixedCertificate == false)

        let nonAppDir = sandbox.rootURL.appendingPathComponent(AppUITestConstants.updateNonAppDirName, isDirectory: true)
        try FileManager.default.createDirectory(at: nonAppDir, withIntermediateDirectories: true)
        let missingApp = sandbox.rootURL.appendingPathComponent(AppUITestConstants.updateNonExistentAppName, isDirectory: true)
        #expect(verifier.inspectSignature(at: nonAppDir) == nil)
        #expect(verifier.inspectSignature(at: missingApp) == nil)

        try verifier.verifyUpgradeCompatibility(currentBundleURL: currentApp, candidateBundleURL: candidateApp)
    }

    /// 验证同一固定自签名证书签署的两个差异版本包具备一致叶证书指纹与无 cdhash 需求并允许升级。
    @Test
    func fixedSelfSignedUpgradePreservesLeafSHA1AndDesignatedRequirementWithoutCDHash() throws {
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
        let candidateV2 = try sandbox.createSignedFixedAppBundle(
            inSubdirectory: AppUITestConstants.sigVerifierCandidateV2DirName,
            version: AppUITestConstants.updateNewVersion,
            scriptBody: AppUITestConstants.sigVerifierV2ScriptBody,
            commonName: AppUITestConstants.sigVerifierCertPrimaryCN,
            leafSHA1: certSHA1
        )

        let verifier = BundleSignatureVerifier()
        let v1Signature = try #require(verifier.inspectSignature(at: currentV1))
        let v2Signature = try #require(verifier.inspectSignature(at: candidateV2))

        #expect(v1Signature.isAdHoc == false)
        #expect(v2Signature.isAdHoc == false)
        #expect(v1Signature.teamIdentifier == nil)
        #expect(v2Signature.teamIdentifier == nil)
        #expect(v1Signature.hasFixedCertificate == true)
        #expect(v2Signature.hasFixedCertificate == true)
        #expect(v1Signature.leafCertificateSHA1 == certSHA1)
        #expect(v1Signature.leafCertificateSHA1 == v2Signature.leafCertificateSHA1)

        let v1Req = try #require(v1Signature.designatedRequirement)
        let v2Req = try #require(v2Signature.designatedRequirement)
        #expect(v1Req == v2Req)
        #expect(v1Req.contains(AppUITestConstants.sigVerifierCertLeafToken))
        #expect(v1Req.lowercased().contains(AppUITestConstants.sigVerifierCDHashKeyword) == false)

        try verifier.verifyUpgradeCompatibility(currentBundleURL: currentV1, candidateBundleURL: candidateV2)
    }

    /// 验证固定自签名当前包严格拒绝 ad-hoc 降级与异源证书替换并抛出统一签名不一致错误。
    @Test
    func fixedSelfSignedUpgradeRejectsAdHocDowngradeAndForeignCertificate() throws {
        let sandbox = try EphemeralSigningSandbox()
        defer { sandbox.cleanup() }

        let primarySHA1 = try sandbox.provisionSelfSignedCertificate(
            commonName: AppUITestConstants.sigVerifierCertPrimaryCN,
            filePrefix: AppUITestConstants.sigVerifierCertPrimaryPrefix
        )
        let foreignSHA1 = try sandbox.provisionSelfSignedCertificate(
            commonName: AppUITestConstants.sigVerifierCertSecondaryCN,
            filePrefix: AppUITestConstants.sigVerifierCertSecondaryPrefix
        )
        #expect(primarySHA1 != foreignSHA1)

        let currentV1 = try sandbox.createSignedFixedAppBundle(
            inSubdirectory: AppUITestConstants.sigVerifierCurrentV1DirName,
            version: AppUITestConstants.updateCurrentVersion,
            scriptBody: AppUITestConstants.sigVerifierV1ScriptBody,
            commonName: AppUITestConstants.sigVerifierCertPrimaryCN,
            leafSHA1: primarySHA1
        )
        let adHocV2 = try sandbox.createAppBundle(
            inSubdirectory: AppUITestConstants.sigVerifierCandidateAdHocDirName,
            version: AppUITestConstants.updateNewVersion,
            scriptBody: AppUITestConstants.sigVerifierV2ScriptBody
        )
        try sandbox.signAdHoc(appURL: adHocV2)
        let foreignV2 = try sandbox.createSignedFixedAppBundle(
            inSubdirectory: AppUITestConstants.sigVerifierCandidateForeignDirName,
            version: AppUITestConstants.updateNewVersion,
            scriptBody: AppUITestConstants.sigVerifierV2ScriptBody,
            commonName: AppUITestConstants.sigVerifierCertSecondaryCN,
            leafSHA1: foreignSHA1
        )

        let verifier = BundleSignatureVerifier()
        assertThrowsSignatureMismatch {
            try verifier.verifyUpgradeCompatibility(currentBundleURL: currentV1, candidateBundleURL: adHocV2)
        }
        assertThrowsSignatureMismatch {
            try verifier.verifyUpgradeCompatibility(currentBundleURL: currentV1, candidateBundleURL: foreignV2)
        }
    }

    /// 验证同证书签名后遭篡改的候选包在深度严格校验阶段被拦截并抛出统一签名不一致错误。
    @Test
    func fixedSelfSignedUpgradeRejectsTamperedCandidateBundle() throws {
        let sandbox = try EphemeralSigningSandbox()
        defer { sandbox.cleanup() }

        let primarySHA1 = try sandbox.provisionSelfSignedCertificate(
            commonName: AppUITestConstants.sigVerifierCertPrimaryCN,
            filePrefix: AppUITestConstants.sigVerifierCertPrimaryPrefix
        )
        let currentV1 = try sandbox.createSignedFixedAppBundle(
            inSubdirectory: AppUITestConstants.sigVerifierCurrentV1DirName,
            version: AppUITestConstants.updateCurrentVersion,
            scriptBody: AppUITestConstants.sigVerifierV1ScriptBody,
            commonName: AppUITestConstants.sigVerifierCertPrimaryCN,
            leafSHA1: primarySHA1
        )
        let tamperedV2 = try sandbox.createSignedFixedAppBundle(
            inSubdirectory: AppUITestConstants.sigVerifierCandidateV2DirName,
            version: AppUITestConstants.updateNewVersion,
            scriptBody: AppUITestConstants.sigVerifierV2ScriptBody,
            commonName: AppUITestConstants.sigVerifierCertPrimaryCN,
            leafSHA1: primarySHA1
        )
        try sandbox.tamperSignedAppBundle(tamperedV2)

        let verifier = BundleSignatureVerifier()
        assertThrowsSignatureMismatch {
            try verifier.verifyUpgradeCompatibility(currentBundleURL: currentV1, candidateBundleURL: tamperedV2)
        }
    }

    /// 验证 MacOSBundleUpdateInstaller 解压真实分发 zip 时放行同证书包并拦截异源证书包。
    @Test
    func installerEnforcesFixedSelfSignedCertificateConsistencyOnExtractedZip() async throws {
        let sandbox = try EphemeralSigningSandbox()
        defer { sandbox.cleanup() }

        let primarySHA1 = try sandbox.provisionSelfSignedCertificate(
            commonName: AppUITestConstants.sigVerifierCertPrimaryCN,
            filePrefix: AppUITestConstants.sigVerifierCertPrimaryPrefix
        )
        let foreignSHA1 = try sandbox.provisionSelfSignedCertificate(
            commonName: AppUITestConstants.sigVerifierCertSecondaryCN,
            filePrefix: AppUITestConstants.sigVerifierCertSecondaryPrefix
        )
        let currentV1 = try sandbox.createSignedFixedAppBundle(
            inSubdirectory: AppUITestConstants.sigVerifierCurrentV1DirName,
            version: AppUITestConstants.updateCurrentVersion,
            scriptBody: AppUITestConstants.sigVerifierV1ScriptBody,
            commonName: AppUITestConstants.sigVerifierCertPrimaryCN,
            leafSHA1: primarySHA1
        )
        let matchingV2 = try sandbox.createSignedFixedAppBundle(
            inSubdirectory: AppUITestConstants.sigVerifierCandidateV2DirName,
            version: AppUITestConstants.updateNewVersion,
            scriptBody: AppUITestConstants.sigVerifierV2ScriptBody,
            commonName: AppUITestConstants.sigVerifierCertPrimaryCN,
            leafSHA1: primarySHA1
        )
        let foreignV2 = try sandbox.createSignedFixedAppBundle(
            inSubdirectory: AppUITestConstants.sigVerifierCandidateForeignDirName,
            version: AppUITestConstants.updateNewVersion,
            scriptBody: AppUITestConstants.sigVerifierV2ScriptBody,
            commonName: AppUITestConstants.sigVerifierCertSecondaryCN,
            leafSHA1: foreignSHA1
        )

        let expectedVersion = try #require(SemanticVersion(string: AppUITestConstants.updateNewVersion))
        let installer = MacOSBundleUpdateInstaller(currentBundleURL: currentV1, enforceCodeSignature: true)
        let matchingZip = try sandbox.zipAppBundle(matchingV2)
        let stagedApp = try await installer.extractAndValidateBundle(zipURL: matchingZip, expectedVersion: expectedVersion)
        defer { try? FileManager.default.removeItem(at: stagedApp.deletingLastPathComponent().deletingLastPathComponent()) }
        #expect(stagedApp.lastPathComponent == AppUITestConstants.updateValidAppName)

        let foreignZip = try sandbox.zipAppBundle(foreignV2)
        await assertAsyncThrowsSignatureMismatch {
            _ = try await installer.extractAndValidateBundle(zipURL: foreignZip, expectedVersion: expectedVersion)
        }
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

    /// 断言异步闭包抛出固定证书签名不一致的 SmartDesktopError.actionFailed 错误。
    private func assertAsyncThrowsSignatureMismatch(_ operation: () async throws -> Void) async {
        let expectedError = SmartDesktopError.actionFailed(UpdateSettingsText.errorSignatureMismatch)
        do {
            try await operation()
            Issue.record("Expected signature mismatch error to be thrown asynchronously")
        } catch let error as SmartDesktopError {
            #expect(error == expectedError)
        } catch {
            Issue.record("Expected SmartDesktopError.actionFailed but got \(error)")
        }
    }
}
