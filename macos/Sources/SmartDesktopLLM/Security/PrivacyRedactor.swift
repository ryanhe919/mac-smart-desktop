// 实现外发 LLM 上下文脱敏器，屏蔽主目录路径、密钥令牌与隐私黑名单域名。
import Foundation

/// 对发往任意大模型通道的文本、文件路径与链接执行确定性隐私脱敏。
public struct PrivacyRedactor: Sendable {
    private let normalizedHomePath: String
    private let blockedDomains: [String]

    /// 使用用户主目录路径与隐私黑名单域名列表初始化上下文脱敏器。
    public init(
        homeDirectoryPath: String = FileManager.default.homeDirectoryForCurrentUser.path,
        blockedDomains: [String] = LLMConstants.privacyBlockedDomains
    ) {
        normalizedHomePath = Self.trimTrailingSlash(homeDirectoryPath)
        self.blockedDomains = blockedDomains.map { $0.lowercased() }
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

    /// 判断给定完整链接或裸域名是否命中隐私黑名单域名规则。
    public func isDomainBlocked(_ domainOrURL: String) -> Bool {
        let host = extractLowercasedHost(from: domainOrURL)
        guard !host.isEmpty else {
            return false
        }
        return blockedDomains.contains { blocked in
            host == blocked || host.hasSuffix(".\(blocked)")
        }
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

    /// 将文本中命中隐私黑名单域名的完整 HTTP 链接替换为脱敏占位符。
    private func redactBlockedURLs(in text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: LLMConstants.urlExtractionPattern) else {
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

    /// 将文本中以裸域名形式出现的隐私黑名单域名替换为脱敏占位符。
    private func redactBlockedDomainMentions(in text: String) -> String {
        var output = text
        for domain in blockedDomains {
            let escaped = NSRegularExpression.escapedPattern(for: domain)
            let pattern = "(?i)(?<![A-Za-z0-9-])(?:[A-Za-z0-9-]+\\.)*\(escaped)(?![A-Za-z0-9-])"
            output = replaceRegex(pattern: pattern, in: output, with: LLMConstants.redactedDomainToken)
        }
        return output
    }

    /// 依次应用凭据、令牌与密码赋值脱敏正则表达式规则。
    private func applySecretPatterns(to text: String) -> String {
        var output = text
        for rule in LLMConstants.redactionPatterns {
            output = replaceRegex(pattern: rule.pattern, in: output, with: rule.replacement)
        }
        return output
    }

    /// 在文本上执行单条正则表达式模板替换。
    private func replaceRegex(pattern: String, in text: String, with template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return text
        }
        let range = NSRange(text.startIndex ..< text.endIndex, in: text)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: template)
    }

    /// 从完整链接或裸域名字符串提取规范化小写主机名。
    private func extractLowercasedHost(from input: String) -> String {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: trimmed), let host = url.host, !host.isEmpty {
            return host.lowercased()
        }
        return trimmed.lowercased()
    }

    /// 裁剪非根目录路径末尾多余斜杠以保证前缀匹配稳定。
    private static func trimTrailingSlash(_ path: String) -> String {
        (path.count > 1 && path.hasSuffix("/")) ? String(path.dropLast()) : path
    }
}
