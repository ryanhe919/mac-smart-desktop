// 提供跨安全审计器、跨端契约校验器与脱敏器复用的正则表达式匹配与捕获提取辅助函数。
import Foundation

/// 统一封装预编译正则表达式的命中判断、区间定位、全匹配提取、第一捕获组提取与替换操作。
enum RegexMatchSupport {
    /// 判断输入文本是否命中给定预编译正则表达式。
    static func matches(_ regex: NSRegularExpression?, in text: String) -> Bool {
        guard let regex else {
            return false
        }
        let range = NSRange(text.startIndex ..< text.endIndex, in: text)
        return regex.firstMatch(in: text, range: range) != nil
    }

    /// 判断输入文本是否命中指定动态正则表达式模式。
    static func matches(pattern: String, in text: String) -> Bool {
        matches(try? NSRegularExpression(pattern: pattern), in: text)
    }

    /// 返回给定预编译正则表达式在输入文本中的全部匹配区间列表。
    static func matchRanges(_ regex: NSRegularExpression?, in text: String) -> [Range<String.Index>] {
        guard let regex else {
            return []
        }
        let range = NSRange(text.startIndex ..< text.endIndex, in: text)
        return regex.matches(in: text, range: range).compactMap { Range($0.range, in: text) }
    }

    /// 提取给定预编译正则表达式在输入文本中的全部完整匹配子串列表。
    static func extractFullMatches(_ regex: NSRegularExpression?, in text: String) -> [String] {
        guard let regex else {
            return []
        }
        let range = NSRange(text.startIndex ..< text.endIndex, in: text)
        return regex.matches(in: text, range: range).compactMap { match in
            Range(match.range, in: text).map { String(text[$0]) }
        }
    }

    /// 提取给定预编译正则表达式在输入文本中全部匹配项的第一捕获组字符串列表。
    static func extractCaptureGroup(_ regex: NSRegularExpression?, in text: String) -> [String] {
        guard let regex else {
            return []
        }
        let range = NSRange(text.startIndex ..< text.endIndex, in: text)
        return regex.matches(in: text, range: range).compactMap { match in
            guard match.numberOfRanges > 1,
                  let swiftRange = Range(match.range(at: 1), in: text) else {
                return nil
            }
            return String(text[swiftRange])
        }
    }

    /// 使用给定预编译正则表达式在输入文本中执行全量模板替换。
    static func replace(_ regex: NSRegularExpression?, in text: String, with template: String) -> String {
        guard let regex else {
            return text
        }
        let range = NSRange(text.startIndex ..< text.endIndex, in: text)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: template)
    }
}
