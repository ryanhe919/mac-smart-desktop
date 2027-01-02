// 实现外发 LLM 上下文与错误日志脱敏器，屏蔽主目录路径、密钥令牌、隐私主机标签与黑名单域名。
import Foundation
import SmartDesktopCore

/// 对发往任意大模型通道或输出至日志的文本、文件路径与链接执行确定性隐私脱敏。
public struct PrivacyRedactor: Sendable {
    private static let urlExtractionRegex = try? NSRegularExpression(pattern: LLMConstants.urlExtractionPattern)
    private static let blockedHostLabelFQDNRegex = try? NSRegularExpression(
        pattern: LLMConstants.privacyBlockedHostLabelFQDNPattern
    )
    private static let secretRedactionRules: [(regex: NSRegularExpression, replacement: String)] =
        LLMConstants.redactionPatterns.compactMap { rule in
            guard let regex = try? NSRegularExpression(pattern: rule.pattern) else {
                return nil
            }
            return (regex, rule.replacement)
        }

    private static let defaultBlockedDomains: [String] = CoreConstants.privacyBlockedDomains.map { $0.lowercased() }
    private static let defaultBlockedDomainRegexes: [NSRegularExpression] = compileDomainRegexes(defaultBlockedDomains)

    private let normalizedHomePath: String
    private let blockedDomains: [String]
    private let blockedDomainRegexes: [NSRegularExpression]

    /// 使用用户主目录路径与隐私黑名单域名列表初始化上下文脱敏器。
    public init(
        homeDirectoryPath: String = FileManager.default.homeDirectoryForCurrentUser.path,
        blockedDomains: [String] = CoreConstants.privacyBlockedDomains
    ) {
        normalizedHomePath = Self.trimTrailingSlash(homeDirectoryPath)
        let normalizedDomains = blockedDomains.map { $0.lowercased() }
        self.blockedDomains = normalizedDomains
        blockedDomainRegexes = normalizedDomains == Self.defaultBlockedDomains
            ? Self.defaultBlockedDomainRegexes
            : Self.compileDomainRegexes(normalizedDomains)
    }

    /// 对任意上下文字符串依次脱敏主目录路径、黑名单链接域名及敏感密钥令牌。
    public func redactText(_ input: String) -> String {
        guard !input.isEmpty else {
            return input
        }
        var output = replaceHomePath(in: input)
        output = redactBlockedURLs(in: output)
        output = redactBlockedDomainMentions(in: output)
        return applySecretPatterns(to: output)
    }

    /// 对本地绝对文件路径脱敏用户主目录前缀并屏蔽潜在内嵌密钥文本。
    public func redactPath(_ path: String) -> String {
        redactText(path)
    }

    /// 判断给定完整链接或裸域名是否命中隐私黑名单域名或敏感主机标签规则。
    public func isDomainBlocked(_ domainOrURL: String) -> Bool {
        let host = extractLowercasedHost(from: domainOrURL)
        guard !host.isEmpty else {
            return false
        }
        if blockedDomains.contains(where: { host == $0 || host.hasSuffix(".\($0)") }) {
            return true
        }
        return hasBlockedHostLabel(in: host)
    }

    /// 脱敏单条外部链接，命中黑名单域名返回空值，其余链接剥离查询串与内嵌凭据。
    public func redactURL(_ rawURL: String) -> String? {
        guard !isDomainBlocked(rawURL),
              var components = URLComponents(string: rawURL) else {
            return nil
        }
        components.user = nil
        components.password = nil
        components.query = nil
        components.fragment = nil
        return components.string
    }

    /// 将文本中出现的用户主目录绝对路径前缀统一替换为波浪号。
    private func replaceHomePath(in text: String) -> String {
        guard !normalizedHomePath.isEmpty, normalizedHomePath != "/" else {
            return text
        }
        return text.replacingOccurrences(of: normalizedHomePath, with: LLMConstants.homeTildePrefix)
    }

    /// 将文本中命中隐私黑名单域名或敏感主机标签的完整 HTTP 链接替换为脱敏占位符。
    private func redactBlockedURLs(in text: String) -> String {
        guard let regex = Self.urlExtractionRegex else {
            return text
        }
        let fullRange = NSRange(text.startIndex ..< text.endIndex, in: text)
        let matches = regex.matches(in: text, range: fullRange)
        guard !matches.isEmpty else {
            return text
        }
        var mutable = text
        for match in matches.reversed() {
            guard let swiftRange = Range(match.range, in: mutable) else {
                continue
            }
            let matchedURL = String(mutable[swiftRange])
            if isDomainBlocked(matchedURL) {
                mutable.replaceSubrange(swiftRange, with: LLMConstants.redactedPrivateURLToken)
            }
        }
        return mutable
    }

    /// 将文本中以裸域名形式出现的隐私黑名单域名或敏感标签完整域名替换为脱敏占位符。
    private func redactBlockedDomainMentions(in text: String) -> String {
        var output = text
        for regex in blockedDomainRegexes {
            output = RegexMatchSupport.replace(regex, in: output, with: LLMConstants.redactedDomainToken)
        }
        return RegexMatchSupport.replace(
            Self.blockedHostLabelFQDNRegex,
            in: output,
            with: LLMConstants.redactedDomainToken
        )
    }

    /// 依次应用预编译的凭据、云密钥、私钥头与密码赋值脱敏正则表达式规则。
    private func applySecretPatterns(to text: String) -> String {
        var output = text
        for rule in Self.secretRedactionRules {
            output = RegexMatchSupport.replace(rule.regex, in: output, with: rule.replacement)
        }
        return output
    }

    /// 判断包含多段标签的规范化主机名是否含有隐私认证、银行或支付类主机标签。
    private func hasBlockedHostLabel(in host: String) -> Bool {
        let labels = host.split(separator: ".").map(String.init)
        guard labels.count >= 2 else {
            return false
        }
        return labels.contains { CoreConstants.privacyHostLabels.contains($0) }
    }

    /// 从完整链接或裸域名字符串提取规范化小写主机名。
    private func extractLowercasedHost(from input: String) -> String {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: trimmed), let host = url.host, !host.isEmpty {
            return host.lowercased()
        }
        return trimmed.lowercased()
    }

    /// 为给定黑名单域名列表预编译忽略大小写的裸域名边界匹配正则表达式集合。
    private static func compileDomainRegexes(_ domains: [String]) -> [NSRegularExpression] {
        domains.compactMap { domain in
            let escaped = NSRegularExpression.escapedPattern(for: domain)
            let pattern = "(?i)(?<![A-Za-z0-9-])(?:[A-Za-z0-9-]+\\.)*\(escaped)(?![A-Za-z0-9-])"
            return try? NSRegularExpression(pattern: pattern)
        }
    }

    /// 裁剪非根目录路径末尾多余斜杠以保证前缀匹配稳定。
    private static func trimTrailingSlash(_ path: String) -> String {
        (path.count > 1 && path.hasSuffix("/")) ? String(path.dropLast()) : path
    }
}
