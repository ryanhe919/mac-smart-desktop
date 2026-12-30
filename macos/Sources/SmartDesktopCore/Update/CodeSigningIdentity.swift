// 定义 macOS 应用包代码签名身份模型、codesign 输出纯解析及升级证书一致性校验规则。
import Foundation

/// 封装 macOS 应用包的代码签名身份信息，用于在原地自动更新中强制保护证书升级链一致性。
public struct BundleCodeSignature: Sendable, Equatable {
    public let isAdHoc: Bool
    public let teamIdentifier: String?
    public let leafCertificateSHA1: String?
    public let designatedRequirement: String?

    /// 使用签名类型、可选团队标识、可选叶证书 SHA-1 指纹与可选指定代码需求初始化签名模型。
    public init(
        isAdHoc: Bool,
        teamIdentifier: String? = nil,
        leafCertificateSHA1: String? = nil,
        designatedRequirement: String? = nil
    ) {
        self.isAdHoc = isAdHoc
        self.teamIdentifier = Self.normalizeTeamIdentifier(teamIdentifier)
        self.leafCertificateSHA1 = Self.normalizeOptionalText(leafCertificateSHA1)?.lowercased()
        self.designatedRequirement = Self.normalizeOptionalText(designatedRequirement)
    }

    /// 指示当前应用包是否绑定了可用于升级链防降级校验的固定代码签名证书。
    public var hasFixedCertificate: Bool {
        !isAdHoc && (teamIdentifier != nil || leafCertificateSHA1 != nil)
    }

    /// 判断候选新版本签名是否允许安全替换当前运行包，防止固定证书应用降级为 ad-hoc 或异源证书包。
    public func allowsReplacement(by candidate: BundleCodeSignature) -> Bool {
        guard hasFixedCertificate else {
            return true
        }
        guard !candidate.isAdHoc, candidate.hasFixedCertificate else {
            return false
        }
        if let currentTeam = teamIdentifier, let candidateTeam = candidate.teamIdentifier {
            return currentTeam == candidateTeam
        }
        if let currentSHA1 = leafCertificateSHA1, let candidateSHA1 = candidate.leafCertificateSHA1 {
            return currentSHA1 == candidateSHA1
        }
        return false
    }

    /// 解析 codesign -dv --verbose=2 的标准错误输出并归一化叶证书 40 位十六进制 SHA-1 指纹。
    public static func parse(
        codesignVerboseOutput: String,
        leafCertificateSHA1: String? = nil,
        designatedRequirement: String? = nil
    ) -> BundleCodeSignature {
        var explicitAdHoc = false
        var parsedTeamIdentifier: String?
        for rawLine in codesignVerboseOutput.components(separatedBy: .newlines) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if isAdHocSignatureLine(trimmed) {
                explicitAdHoc = true
            } else if let teamValue = extractTeamIdentifierLine(trimmed) {
                parsedTeamIdentifier = teamValue
            }
        }
        let normalizedSHA1 = normalizeLeafCertificateSHA1(leafCertificateSHA1)
        let resolvedIsAdHoc = explicitAdHoc || (parsedTeamIdentifier == nil && normalizedSHA1 == nil)
        return BundleCodeSignature(
            isAdHoc: resolvedIsAdHoc,
            teamIdentifier: parsedTeamIdentifier,
            leafCertificateSHA1: normalizedSHA1,
            designatedRequirement: designatedRequirement
        )
    }

    /// 判断单行 codesign 详尽输出是否声明了临时 ad-hoc 签名标记。
    private static func isAdHocSignatureLine(_ trimmedLine: String) -> Bool {
        guard trimmedLine.hasPrefix(CoreConstants.codeSignSignatureKeyPrefix) else {
            return false
        }
        let value = String(trimmedLine.dropFirst(CoreConstants.codeSignSignatureKeyPrefix.count))
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        return value == CoreConstants.codeSignAdHocValue
    }

    /// 从单行 codesign 详尽输出提取并归一化开发团队标识，非目标行返回 nil。
    private static func extractTeamIdentifierLine(_ trimmedLine: String) -> String? {
        guard trimmedLine.hasPrefix(CoreConstants.codeSignTeamIdentifierKeyPrefix) else {
            return nil
        }
        let value = String(trimmedLine.dropFirst(CoreConstants.codeSignTeamIdentifierKeyPrefix.count))
        return normalizeTeamIdentifier(value)
    }

    /// 从 codesign -d -r - 标准输出文本中提取有效的指定代码需求表达式。
    public static func parseDesignatedRequirement(from output: String) -> String? {
        for rawLine in output.components(separatedBy: .newlines) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix(CoreConstants.codeSignDesignatedRequirementPrefix) {
                let expression = String(trimmed.dropFirst(CoreConstants.codeSignDesignatedRequirementPrefix.count))
                return normalizeOptionalText(expression)
            }
        }
        return nil
    }

    /// 校验给定字符串是否为合法的 40 位十六进制 SHA-1 证书指纹。
    public static func isValidSHA1Hex(_ value: String) -> Bool {
        guard value.count == CoreConstants.updateSHA1HexLength else {
            return false
        }
        return value.unicodeScalars.allSatisfy { scalar in
            (scalar >= "0" && scalar <= "9")
                || (scalar >= "a" && scalar <= "f")
                || (scalar >= "A" && scalar <= "F")
        }
    }

    /// 归一化开发团队标识文本，空值与 not set 占位符统一映射为 nil。
    private static func normalizeTeamIdentifier(_ raw: String?) -> String? {
        guard let trimmed = normalizeOptionalText(raw),
              trimmed.lowercased() != CoreConstants.codeSignNotSetValue else {
            return nil
        }
        return trimmed
    }

    /// 严格校验并归一化外部输入的 40 位十六进制叶证书 SHA-1 指纹为小写形式。
    private static func normalizeLeafCertificateSHA1(_ raw: String?) -> String? {
        guard let trimmed = normalizeOptionalText(raw), isValidSHA1Hex(trimmed) else {
            return nil
        }
        return trimmed.lowercased()
    }

    /// 裁剪可选文本两端空白并将空字符串统一归一化为 nil。
    private static func normalizeOptionalText(_ raw: String?) -> String? {
        guard let raw else {
            return nil
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
