// 实现严格遵循 SemVer 2.0.0 规范的语义化版本号解析、格式化与比较模型。
import Foundation

/// 表示可解析、规范化展示并按 SemVer 2.0.0 规则比较的语义化版本号。
public struct SemanticVersion: Comparable, Codable, Sendable, Equatable, Hashable, CustomStringConvertible {
    public let major: Int
    public let minor: Int
    public let patch: Int
    public let prerelease: [String]

    /// 使用主版本号、次版本号、修订号与可选预发布标识序列初始化语义化版本。
    public init(major: Int, minor: Int, patch: Int, prerelease: [String] = []) {
        self.major = major
        self.minor = minor
        self.patch = patch
        self.prerelease = prerelease
    }

    /// 解析带可选 v/V 前缀、预发布标识及构建元数据的语义化版本字符串。
    public init?(string: String) {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return nil
        }
        let stripped = Self.stripVersionPrefix(trimmed)
        guard let withoutBuild = Self.stripBuildMetadata(stripped) else {
            return nil
        }
        let parts = withoutBuild.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        guard let core = Self.parseCoreNumbers(String(parts[0])) else {
            return nil
        }
        let parsedPrerelease: [String]
        if parts.count == 2 {
            guard let identifiers = Self.parsePrereleaseIdentifiers(String(parts[1])) else {
                return nil
            }
            parsedPrerelease = identifiers
        } else {
            parsedPrerelease = []
        }
        major = core.major
        minor = core.minor
        patch = core.patch
        prerelease = parsedPrerelease
    }

    /// 返回不含 v 前缀的规范化语义化版本文本表示。
    public var description: String {
        let base = "\(major).\(minor).\(patch)"
        return prerelease.isEmpty ? base : "\(base)-\(prerelease.joined(separator: "."))"
    }

    /// 按 SemVer 2.0.0 优先级规则比较两个语义化版本号的先后顺序。
    public static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        if lhs.major != rhs.major {
            return lhs.major < rhs.major
        }
        if lhs.minor != rhs.minor {
            return lhs.minor < rhs.minor
        }
        if lhs.patch != rhs.patch {
            return lhs.patch < rhs.patch
        }
        return comparePrerelease(lhs.prerelease, rhs.prerelease)
    }

    /// 剥离版本字符串开头单个小写或大写 v 前缀。
    private static func stripVersionPrefix(_ raw: String) -> String {
        if raw.hasPrefix(CoreConstants.updateVersionPrefixLower)
            || raw.hasPrefix(CoreConstants.updateVersionPrefixUpper) {
            return String(raw.dropFirst())
        }
        return raw
    }

    /// 剥离加号后的构建元数据，若存在加号但元数据为空则视为非法格式。
    private static func stripBuildMetadata(_ raw: String) -> String? {
        let segments = raw.split(separator: "+", maxSplits: 1, omittingEmptySubsequences: false)
        if segments.count == 2, segments[1].isEmpty {
            return nil
        }
        return String(segments[0])
    }

    /// 解析点分三段非负十进制主次修订核心版本号。
    private static func parseCoreNumbers(_ raw: String) -> (major: Int, minor: Int, patch: Int)? {
        let segments = raw.split(separator: ".", omittingEmptySubsequences: false)
        guard segments.count == CoreConstants.updateSemVerCorePartCount else {
            return nil
        }
        var numbers: [Int] = []
        numbers.reserveCapacity(CoreConstants.updateSemVerCorePartCount)
        for segment in segments {
            let text = String(segment)
            guard isASCIIDigits(text), let value = Int(text), value >= 0 else {
                return nil
            }
            numbers.append(value)
        }
        return (numbers[0], numbers[1], numbers[2])
    }

    /// 解析并校验以点分隔的预发布标识符列表，拒绝空段或非法字符。
    private static func parsePrereleaseIdentifiers(_ raw: String) -> [String]? {
        guard !raw.isEmpty else {
            return nil
        }
        let segments = raw.split(separator: ".", omittingEmptySubsequences: false)
        var identifiers: [String] = []
        identifiers.reserveCapacity(segments.count)
        for segment in segments {
            let token = String(segment)
            guard !token.isEmpty, isValidPrereleaseToken(token) else {
                return nil
            }
            identifiers.append(token)
        }
        return identifiers
    }

    /// 按 SemVer 2.0.0 规则比较两组预发布标识序列，正式版恒大于预发布版。
    private static func comparePrerelease(_ lhs: [String], _ rhs: [String]) -> Bool {
        if lhs.isEmpty, rhs.isEmpty {
            return false
        }
        if lhs.isEmpty {
            return false
        }
        if rhs.isEmpty {
            return true
        }
        let sharedCount = min(lhs.count, rhs.count)
        for index in 0 ..< sharedCount where lhs[index] != rhs[index] {
            return comparePrereleaseToken(lhs[index], rhs[index])
        }
        return lhs.count < rhs.count
    }

    /// 比较单个预发布标识符：纯数字按数值比较，数字小于字母，字母按 ASCII 字典序比较。
    private static func comparePrereleaseToken(_ lhs: String, _ rhs: String) -> Bool {
        let lhsIsNumeric = isASCIIDigits(lhs)
        let rhsIsNumeric = isASCIIDigits(rhs)
        if lhsIsNumeric, rhsIsNumeric {
            if let leftNum = UInt64(lhs), let rightNum = UInt64(rhs) {
                return leftNum < rightNum
            }
            return lhs < rhs
        }
        if lhsIsNumeric != rhsIsNumeric {
            return lhsIsNumeric
        }
        return lhs < rhs
    }

    /// 判断字符串是否由非空纯 ASCII 数字组成。
    private static func isASCIIDigits(_ value: String) -> Bool {
        !value.isEmpty && value.unicodeScalars.allSatisfy { $0 >= "0" && $0 <= "9" }
    }

    /// 判断单个预发布标识是否仅包含 ASCII 字母、数字或连字符。
    private static func isValidPrereleaseToken(_ value: String) -> Bool {
        value.unicodeScalars.allSatisfy { scalar in
            (scalar >= "0" && scalar <= "9")
                || (scalar >= "A" && scalar <= "Z")
                || (scalar >= "a" && scalar <= "z")
                || scalar == "-"
        }
    }
}
