// 验证 BundleCodeSignature 的 SHA-1 校验、codesign 输出解析、需求提取及升级链一致性安全矩阵。
import Foundation
import SmartDesktopCore
import Testing

/// 覆盖 macOS 代码签名身份解析、指定代码需求提取与固定证书升级链防降级策略的单元测试套件。
struct BundleCodeSignatureTests {
    /// 验证 isValidSHA1Hex 接受 40 位大小写十六进制指纹并拒绝长度非法或含非十六进制字符的输入。
    @Test
    func isValidSHA1HexAcceptsFortyHexCharsAndRejectsMalformedInputs() {
        #expect(BundleCodeSignature.isValidSHA1Hex(CoreTestConstants.codeSignValidSHA1Lower))
        #expect(BundleCodeSignature.isValidSHA1Hex(CoreTestConstants.codeSignValidSHA1Upper))
        #expect(BundleCodeSignature.isValidSHA1Hex(CoreTestConstants.codeSignValidSHA1Mixed))

        for invalid in CoreTestConstants.codeSignInvalidSHA1Inputs {
            #expect(BundleCodeSignature.isValidSHA1Hex(invalid) == false)
        }
    }

    /// 验证 parse 准确识别 ad-hoc、Developer ID 与固定自签名输出并归一化叶证书 SHA-1 指纹。
    @Test
    func parseRecognizesAdHocDeveloperIDAndSelfSignedOutputs() {
        let adHoc = BundleCodeSignature.parse(
            codesignVerboseOutput: CoreTestConstants.codeSignAdHocVerboseOutput
        )
        #expect(adHoc.isAdHoc == true)
        #expect(adHoc.teamIdentifier == nil)
        #expect(adHoc.leafCertificateSHA1 == nil)
        #expect(adHoc.hasFixedCertificate == false)

        let adHocWithSHA1 = BundleCodeSignature.parse(
            codesignVerboseOutput: CoreTestConstants.codeSignAdHocVerboseOutput,
            leafCertificateSHA1: CoreTestConstants.codeSignValidSHA1Upper
        )
        #expect(adHocWithSHA1.isAdHoc == true)
        #expect(adHocWithSHA1.hasFixedCertificate == false)

        let developerID = BundleCodeSignature.parse(
            codesignVerboseOutput: CoreTestConstants.codeSignDeveloperIDVerboseOutput,
            leafCertificateSHA1: CoreTestConstants.codeSignValidSHA1Upper,
            designatedRequirement: CoreTestConstants.codeSignExpectedDesignatedReq
        )
        #expect(developerID.isAdHoc == false)
        #expect(developerID.teamIdentifier == CoreTestConstants.codeSignTeamIdPrimary)
        #expect(developerID.leafCertificateSHA1 == CoreTestConstants.codeSignValidSHA1Lower)
        #expect(developerID.designatedRequirement == CoreTestConstants.codeSignExpectedDesignatedReq)
        #expect(developerID.hasFixedCertificate == true)

        let selfSigned = BundleCodeSignature.parse(
            codesignVerboseOutput: CoreTestConstants.codeSignSelfSignedVerboseOutput,
            leafCertificateSHA1: CoreTestConstants.codeSignValidSHA1Upper
        )
        #expect(selfSigned.isAdHoc == false)
        #expect(selfSigned.teamIdentifier == nil)
        #expect(selfSigned.leafCertificateSHA1 == CoreTestConstants.codeSignValidSHA1Lower)
        #expect(selfSigned.hasFixedCertificate == true)

        let fallbackAdHoc = BundleCodeSignature.parse(
            codesignVerboseOutput: CoreTestConstants.codeSignEmptyVerboseOutput,
            leafCertificateSHA1: CoreTestConstants.updateShortCorruptHex
        )
        #expect(fallbackAdHoc.isAdHoc == true)
        #expect(fallbackAdHoc.leafCertificateSHA1 == nil)
        #expect(fallbackAdHoc.hasFixedCertificate == false)
    }

    /// 验证 parseDesignatedRequirement 提取有效 designated 表达式并忽略注释行与空白表达式。
    @Test
    func parseDesignatedRequirementExtractsActiveLineAndIgnoresComments() {
        let parsed = BundleCodeSignature.parseDesignatedRequirement(
            from: CoreTestConstants.codeSignDesignatedReqOutput
        )
        #expect(parsed == CoreTestConstants.codeSignExpectedDesignatedReq)

        let commentOnly = BundleCodeSignature.parseDesignatedRequirement(
            from: CoreTestConstants.codeSignCommentOnlyReqOutput
        )
        #expect(commentOnly == nil)

        let blankExpr = BundleCodeSignature.parseDesignatedRequirement(
            from: CoreTestConstants.codeSignBlankDesignatedReqOutput
        )
        #expect(blankExpr == nil)
    }

    /// 验证当前包无固定证书（ad-hoc 或未签名）时允许平滑过渡升级至任意类型候选包。
    @Test
    func allowsReplacementPermitsTransitionFromAdHocOrUnsignedToAnySignature() {
        let currentAdHoc = BundleCodeSignature(isAdHoc: true)
        let currentUnsigned = BundleCodeSignature(isAdHoc: false, teamIdentifier: nil, leafCertificateSHA1: nil)
        let candidateDeveloperID = BundleCodeSignature(
            isAdHoc: false,
            teamIdentifier: CoreTestConstants.codeSignTeamIdPrimary,
            leafCertificateSHA1: CoreTestConstants.codeSignValidSHA1Lower
        )
        let candidateSelfSigned = BundleCodeSignature(
            isAdHoc: false,
            teamIdentifier: nil,
            leafCertificateSHA1: CoreTestConstants.codeSignValidSHA1Lower
        )
        let candidateAdHoc = BundleCodeSignature(isAdHoc: true)

        for current in [currentAdHoc, currentUnsigned] {
            #expect(current.hasFixedCertificate == false)
            #expect(current.allowsReplacement(by: candidateDeveloperID) == true)
            #expect(current.allowsReplacement(by: candidateSelfSigned) == true)
            #expect(current.allowsReplacement(by: candidateAdHoc) == true)
        }
    }

    /// 验证 Developer ID 包允许同 Team ID 证书续期替换并严格拒绝异源 Team ID、自签名及降级包。
    @Test
    func allowsReplacementEnforcesDeveloperIDTeamConsistencyAndBlocksDowngrade() {
        let currentDevID = BundleCodeSignature(
            isAdHoc: false,
            teamIdentifier: CoreTestConstants.codeSignTeamIdPrimary,
            leafCertificateSHA1: CoreTestConstants.codeSignValidSHA1Lower
        )
        let renewedSameTeam = BundleCodeSignature(
            isAdHoc: false,
            teamIdentifier: CoreTestConstants.codeSignTeamIdPrimary,
            leafCertificateSHA1: CoreTestConstants.codeSignAltSHA1Lower
        )
        let differentTeam = BundleCodeSignature(
            isAdHoc: false,
            teamIdentifier: CoreTestConstants.codeSignTeamIdSecondary,
            leafCertificateSHA1: CoreTestConstants.codeSignAltSHA1Lower
        )
        let adHocCandidate = BundleCodeSignature(isAdHoc: true)
        let unsignedCandidate = BundleCodeSignature(isAdHoc: false, teamIdentifier: nil, leafCertificateSHA1: nil)
        let foreignSelfSigned = BundleCodeSignature(
            isAdHoc: false,
            teamIdentifier: nil,
            leafCertificateSHA1: CoreTestConstants.codeSignAltSHA1Lower
        )

        #expect(currentDevID.allowsReplacement(by: renewedSameTeam) == true)
        #expect(currentDevID.allowsReplacement(by: differentTeam) == false)
        #expect(currentDevID.allowsReplacement(by: adHocCandidate) == false)
        #expect(currentDevID.allowsReplacement(by: unsignedCandidate) == false)
        #expect(currentDevID.allowsReplacement(by: foreignSelfSigned) == false)
    }

    /// 验证固定自签名包仅允许相同叶证书 SHA-1 替换并严格拒绝不同指纹、ad-hoc 或未签名降级。
    @Test
    func allowsReplacementEnforcesSelfSignedLeafSHA1AndBlocksDowngrade() {
        let currentSelfSigned = BundleCodeSignature(
            isAdHoc: false,
            teamIdentifier: nil,
            leafCertificateSHA1: CoreTestConstants.codeSignValidSHA1Lower
        )
        let sameLeafUpper = BundleCodeSignature(
            isAdHoc: false,
            teamIdentifier: CoreConstants.codeSignNotSetValue,
            leafCertificateSHA1: CoreTestConstants.codeSignValidSHA1Upper
        )
        let differentLeaf = BundleCodeSignature(
            isAdHoc: false,
            teamIdentifier: nil,
            leafCertificateSHA1: CoreTestConstants.codeSignAltSHA1Lower
        )
        let adHocCandidate = BundleCodeSignature(isAdHoc: true)
        let unsignedCandidate = BundleCodeSignature(isAdHoc: false, teamIdentifier: nil, leafCertificateSHA1: nil)

        #expect(currentSelfSigned.allowsReplacement(by: sameLeafUpper) == true)
        #expect(currentSelfSigned.allowsReplacement(by: differentLeaf) == false)
        #expect(currentSelfSigned.allowsReplacement(by: adHocCandidate) == false)
        #expect(currentSelfSigned.allowsReplacement(by: unsignedCandidate) == false)
    }

    /// 验证 hasCDHashDesignatedRequirement 大小写不敏感识别 cdhash 并在固定证书需求或空值时返回假。
    @Test
    func hasCDHashDesignatedRequirementDetectsCaseInsensitiveCDHashOnly() {
        let lowerCDHash = BundleCodeSignature(
            isAdHoc: false,
            teamIdentifier: CoreTestConstants.codeSignTeamIdPrimary,
            leafCertificateSHA1: CoreTestConstants.codeSignValidSHA1Lower,
            designatedRequirement: CoreTestConstants.codeSignCDHashLowerReq
        )
        let mixedCDHash = BundleCodeSignature(
            isAdHoc: false,
            teamIdentifier: nil,
            leafCertificateSHA1: CoreTestConstants.codeSignValidSHA1Lower,
            designatedRequirement: CoreTestConstants.codeSignCDHashMixedReq
        )
        let fixedCertReq = BundleCodeSignature(
            isAdHoc: false,
            teamIdentifier: nil,
            leafCertificateSHA1: CoreTestConstants.codeSignValidSHA1Lower,
            designatedRequirement: CoreTestConstants.codeSignExpectedDesignatedReq
        )
        let nilReq = BundleCodeSignature(
            isAdHoc: false,
            teamIdentifier: CoreTestConstants.codeSignTeamIdPrimary,
            leafCertificateSHA1: CoreTestConstants.codeSignValidSHA1Lower,
            designatedRequirement: nil
        )
        let blankReq = BundleCodeSignature(
            isAdHoc: false,
            teamIdentifier: nil,
            leafCertificateSHA1: CoreTestConstants.codeSignValidSHA1Lower,
            designatedRequirement: CoreTestConstants.codeSignBlankReq
        )

        #expect(lowerCDHash.hasCDHashDesignatedRequirement == true)
        #expect(mixedCDHash.hasCDHashDesignatedRequirement == true)
        #expect(fixedCertReq.hasCDHashDesignatedRequirement == false)
        #expect(nilReq.hasCDHashDesignatedRequirement == false)
        #expect(blankReq.hasCDHashDesignatedRequirement == false)
    }

    /// 验证 isTCCPersistent 与 persistenceIdentityKey 优先使用 team 键、回退 leaf 键并在 ad-hoc 或 cdhash 态返回空。
    @Test
    func tccPersistenceAndIdentityKeyFollowPriorityAndDowngradeRules() {
        let teamAndLeaf = BundleCodeSignature(
            isAdHoc: false,
            teamIdentifier: CoreTestConstants.codeSignTeamIdPrimary,
            leafCertificateSHA1: CoreTestConstants.codeSignValidSHA1Upper,
            designatedRequirement: CoreTestConstants.codeSignExpectedDesignatedReq
        )
        let selfSignedLeafOnly = BundleCodeSignature(
            isAdHoc: false,
            teamIdentifier: nil,
            leafCertificateSHA1: CoreTestConstants.codeSignValidSHA1Upper,
            designatedRequirement: CoreTestConstants.codeSignExpectedDesignatedReq
        )
        let adHocSig = BundleCodeSignature(
            isAdHoc: true,
            teamIdentifier: CoreTestConstants.codeSignTeamIdPrimary,
            leafCertificateSHA1: CoreTestConstants.codeSignValidSHA1Lower
        )
        let cdHashDegraded = BundleCodeSignature(
            isAdHoc: false,
            teamIdentifier: CoreTestConstants.codeSignTeamIdPrimary,
            leafCertificateSHA1: CoreTestConstants.codeSignValidSHA1Lower,
            designatedRequirement: CoreTestConstants.codeSignCDHashMixedReq
        )
        let unsignedSig = BundleCodeSignature(isAdHoc: false, teamIdentifier: nil, leafCertificateSHA1: nil)

        #expect(teamAndLeaf.isTCCPersistent == true)
        #expect(teamAndLeaf.persistenceIdentityKey == CoreTestConstants.codeSignExpectedTeamIdentityKey)
        #expect(selfSignedLeafOnly.isTCCPersistent == true)
        #expect(selfSignedLeafOnly.persistenceIdentityKey == CoreTestConstants.codeSignExpectedLeafIdentityKey)
        #expect(adHocSig.isTCCPersistent == false)
        #expect(adHocSig.persistenceIdentityKey == nil)
        #expect(cdHashDegraded.hasFixedCertificate == true)
        #expect(cdHashDegraded.isTCCPersistent == false)
        #expect(cdHashDegraded.persistenceIdentityKey == nil)
        #expect(unsignedSig.isTCCPersistent == false)
        #expect(unsignedSig.persistenceIdentityKey == nil)
    }

    /// 验证固定证书且具备指定代码需求的当前包严格拦截无需求与含 cdhash 退化的同证书候选包。
    @Test
    func allowsReplacementBlocksNilOrCDHashDesignatedRequirementDowngrade() {
        let currentSelfSigned = BundleCodeSignature(
            isAdHoc: false,
            teamIdentifier: nil,
            leafCertificateSHA1: CoreTestConstants.codeSignValidSHA1Lower,
            designatedRequirement: CoreTestConstants.codeSignExpectedDesignatedReq
        )
        let candidateNilReq = BundleCodeSignature(
            isAdHoc: false,
            teamIdentifier: nil,
            leafCertificateSHA1: CoreTestConstants.codeSignValidSHA1Lower,
            designatedRequirement: nil
        )
        let candidateLowerCDHash = BundleCodeSignature(
            isAdHoc: false,
            teamIdentifier: nil,
            leafCertificateSHA1: CoreTestConstants.codeSignValidSHA1Lower,
            designatedRequirement: CoreTestConstants.codeSignCDHashLowerReq
        )
        let candidateMixedCDHash = BundleCodeSignature(
            isAdHoc: false,
            teamIdentifier: nil,
            leafCertificateSHA1: CoreTestConstants.codeSignValidSHA1Lower,
            designatedRequirement: CoreTestConstants.codeSignCDHashMixedReq
        )
        let candidateValidReq = BundleCodeSignature(
            isAdHoc: false,
            teamIdentifier: nil,
            leafCertificateSHA1: CoreTestConstants.codeSignValidSHA1Upper,
            designatedRequirement: CoreTestConstants.codeSignExpectedDesignatedReq
        )

        #expect(currentSelfSigned.allowsReplacement(by: candidateNilReq) == false)
        #expect(currentSelfSigned.allowsReplacement(by: candidateLowerCDHash) == false)
        #expect(currentSelfSigned.allowsReplacement(by: candidateMixedCDHash) == false)
        #expect(currentSelfSigned.allowsReplacement(by: candidateValidReq) == true)

        verifyDeveloperIDDesignatedRequirementDowngradeGuard()
    }

    /// 验证 DiagnosticsRecorder 脱敏摘要在传入签名状态时输出 Signing Health 行且缺省时维持原有格式。
    @Test
    func diagnosticsExportRedactedSummaryIncludesOptionalSigningHealthLine() {
        let recorder = DiagnosticsRecorder()
        let withSigning = recorder.exportRedactedSummary(
            signingStatusSummary: CoreTestConstants.diagnosticsSigningSummarySample
        )
        let withSigningLines = withSigning.components(separatedBy: .newlines)
        #expect(withSigningLines.first == CoreTestConstants.diagnosticsExpectedHeaderLine)
        #expect(withSigningLines.count > 1)
        #expect(withSigningLines[1] == CoreTestConstants.diagnosticsExpectedSigningLine)
        #expect(withSigning.contains(CoreTestConstants.diagnosticsEmptyCollectorsHeader))

        let withoutSigning = recorder.exportRedactedSummary()
        let emptySigning = recorder.exportRedactedSummary(
            signingStatusSummary: CoreTestConstants.diagnosticsEmptyString
        )
        #expect(withoutSigning.contains(CoreConstants.diagnosticsSigningHealthPrefix) == false)
        #expect(emptySigning == withoutSigning)
        #expect(withoutSigning.hasPrefix("\(CoreTestConstants.diagnosticsExpectedHeaderLine)\n\n"))
    }

    /// 验证 Developer ID 且具备指定代码需求的当前包同样拦截缺需求及含 cdhash 退化的同团队候选包。
    private func verifyDeveloperIDDesignatedRequirementDowngradeGuard() {
        let currentDevID = BundleCodeSignature(
            isAdHoc: false,
            teamIdentifier: CoreTestConstants.codeSignTeamIdPrimary,
            leafCertificateSHA1: CoreTestConstants.codeSignValidSHA1Lower,
            designatedRequirement: CoreTestConstants.codeSignExpectedDesignatedReq
        )
        let devIDMissingReq = BundleCodeSignature(
            isAdHoc: false,
            teamIdentifier: CoreTestConstants.codeSignTeamIdPrimary,
            leafCertificateSHA1: CoreTestConstants.codeSignAltSHA1Lower,
            designatedRequirement: nil
        )
        let devIDCDHashReq = BundleCodeSignature(
            isAdHoc: false,
            teamIdentifier: CoreTestConstants.codeSignTeamIdPrimary,
            leafCertificateSHA1: CoreTestConstants.codeSignAltSHA1Lower,
            designatedRequirement: CoreTestConstants.codeSignCDHashLowerReq
        )
        let devIDValidReq = BundleCodeSignature(
            isAdHoc: false,
            teamIdentifier: CoreTestConstants.codeSignTeamIdPrimary,
            leafCertificateSHA1: CoreTestConstants.codeSignAltSHA1Lower,
            designatedRequirement: CoreTestConstants.codeSignExpectedDesignatedReq
        )

        #expect(currentDevID.allowsReplacement(by: devIDMissingReq) == false)
        #expect(currentDevID.allowsReplacement(by: devIDCDHashReq) == false)
        #expect(currentDevID.allowsReplacement(by: devIDValidReq) == true)
    }
}
