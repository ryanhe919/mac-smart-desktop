// 扩展 RustCodeLexer 提供 use 导入路径提取、别名解析展开与平衡括号及语句切片辅助函数。
import Foundation

/// 预编译 Rust use 语句提取与别名拆分所需的共享正则表达式。
private enum RustLexerAliasRegex {
    static let useStatement = try? NSRegularExpression(pattern: LLMConstants.rustAuditUseStatementPattern)
    static let useAlias = try? NSRegularExpression(pattern: LLMConstants.rustAuditUseAliasPattern)
}

/// 为 RustCodeLexer 扩展 use 别名映射展开与括号/语句块平衡切片能力。
public extension RustCodeLexer {
    /// 提取左括号之后直至配对右括号之间的参数子串及右括号后一索引。
    static func extractBalancedParentheses(
        afterOpenParen openParenEnd: String.Index,
        in text: String
    ) -> (content: String, endIndex: String.Index)? {
        var depth = 1
        var cursor = openParenEnd
        while cursor < text.endIndex {
            let ch = text[cursor]
            if ch == "(" {
                depth += 1
            } else if ch == ")" {
                depth -= 1
                if depth == 0 {
                    let next = text.index(after: cursor)
                    return (String(text[openParenEnd ..< cursor]), next)
                }
            }
            cursor = text.index(after: cursor)
        }
        return nil
    }

    /// 提取给定位置起至当前顶层语句分号或闭合花括号之前的连续调用链片段。
    static func extractStatementTail(from start: String.Index, in text: String) -> String {
        var parenDepth = 0
        var braceDepth = 0
        var cursor = start
        while cursor < text.endIndex {
            let ch = text[cursor]
            if ch == "(" {
                parenDepth += 1
            } else if ch == ")" {
                parenDepth = max(0, parenDepth - 1)
            } else if ch == "{" {
                braceDepth += 1
            } else if ch == "}" {
                if braceDepth == 0 {
                    break
                }
                braceDepth -= 1
            } else if ch == ";", parenDepth == 0, braceDepth == 0 {
                break
            }
            cursor = text.index(after: cursor)
        }
        return String(text[start ..< cursor])
    }

    /// 提取从首个左花括号起至对应配对右花括号之间的代码块正文。
    static func extractFirstBracedBlock(from start: String.Index, in text: String) -> String? {
        guard let openBrace = text[start...].firstIndex(of: "{") else {
            return nil
        }
        var depth = 1
        var cursor = text.index(after: openBrace)
        while cursor < text.endIndex {
            let ch = text[cursor]
            if ch == "{" {
                depth += 1
            } else if ch == "}" {
                depth -= 1
                if depth == 0 {
                    return String(text[text.index(after: openBrace) ..< cursor])
                }
            }
            cursor = text.index(after: cursor)
        }
        return nil
    }

    /// 按顶层逗号分割参数列表而不拆散嵌套括号、方括号或花括号内部逗号。
    static func splitTopLevelArguments(_ text: String) -> [String] {
        var parts: [String] = []
        var current = ""
        var depth = 0
        for ch in text {
            if ch == "(" || ch == "[" || ch == "{" {
                depth += 1
                current.append(ch)
            } else if ch == ")" || ch == "]" || ch == "}" {
                depth = max(0, depth - 1)
                current.append(ch)
            } else if ch == ",", depth == 0 {
                parts.append(current.trimmingCharacters(in: .whitespacesAndNewlines))
                current = ""
            } else {
                current.append(ch)
            }
        }
        let trailing = current.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trailing.isEmpty {
            parts.append(trailing)
        }
        return parts
    }

    /// 解析去注释代码视图中的全部 use ... as <Alias> 声明并展开嵌套花括号树。
    static func parseUseAliases(in codeView: String) -> [String: String] {
        parseUseStatements(in: codeView).aliases
    }

    /// 解析去注释代码视图中的全部 use 导入树，同时返回别名映射与完整规范化导入路径列表。
    static func parseUseStatements(in codeView: String) -> (aliases: [String: String], importedPaths: [String]) {
        guard let regex = RustLexerAliasRegex.useStatement else {
            return ([:], [])
        }
        let range = NSRange(codeView.startIndex ..< codeView.endIndex, in: codeView)
        var aliases: [String: String] = [:]
        var importedPaths: [String] = []
        for match in regex.matches(in: codeView, range: range) {
            guard match.numberOfRanges > 1,
                  let bodyRange = Range(match.range(at: 1), in: codeView) else {
                continue
            }
            parseUseTree(
                prefix: "",
                body: String(codeView[bodyRange]),
                into: &aliases,
                importedPaths: &importedPaths
            )
        }
        return (aliases, importedPaths)
    }

    /// 在非 use 导入语句的代码区间内将别名调用前缀展开为完整路径以阻断别名前缀逃逸。
    static func expandAliases(_ aliases: [String: String], in codeView: String) -> String {
        guard !aliases.isEmpty, let useRegex = RustLexerAliasRegex.useStatement else {
            return codeView
        }
        let fullRange = NSRange(codeView.startIndex ..< codeView.endIndex, in: codeView)
        let useRanges = useRegex.matches(in: codeView, range: fullRange).compactMap { Range($0.range, in: codeView) }
        var result = ""
        var cursor = codeView.startIndex
        for useRange in useRanges {
            if cursor < useRange.lowerBound {
                result.append(replaceAliasesInSegment(String(codeView[cursor ..< useRange.lowerBound]), aliases: aliases))
            }
            result.append(contentsOf: codeView[useRange])
            cursor = useRange.upperBound
        }
        if cursor < codeView.endIndex {
            result.append(replaceAliasesInSegment(String(codeView[cursor...]), aliases: aliases))
        }
        return result
    }

    /// 递归拆解 Rust use 导入树中的嵌套花括号分组并记录每条导入路径与 as 别名映射。
    private static func parseUseTree(
        prefix: String,
        body: String,
        into aliases: inout [String: String],
        importedPaths: inout [String]
    ) {
        for item in splitTopLevelArguments(body) {
            if let openBrace = item.firstIndex(of: "{"), let closeBrace = item.lastIndex(of: "}") {
                let rawSub = String(item[..<openBrace]).trimmingCharacters(in: .whitespacesAndNewlines)
                let cleanedSub = normalizeRustPath(rawSub.hasSuffix("::") ? String(rawSub.dropLast(2)) : rawSub)
                let combinedPrefix = combinePath(prefix, cleanedSub)
                let inner = String(item[item.index(after: openBrace) ..< closeBrace])
                parseUseTree(prefix: combinedPrefix, body: inner, into: &aliases, importedPaths: &importedPaths)
                continue
            }
            if let aliasPair = splitUseAlias(item) {
                recordAliasedImport(prefix: prefix, pair: aliasPair, into: &aliases, importedPaths: &importedPaths)
                continue
            }
            let fullTarget = combinePath(prefix, normalizeRustPath(item))
            if !fullTarget.isEmpty {
                importedPaths.append(fullTarget)
            }
        }
    }

    /// 记录单条带 as 别名的完整导入路径及其非丢弃别名映射。
    private static func recordAliasedImport(
        prefix: String,
        pair: (target: String, alias: String),
        into aliases: inout [String: String],
        importedPaths: inout [String]
    ) {
        let fullTarget = combinePath(prefix, normalizeRustPath(pair.target))
        guard !fullTarget.isEmpty else {
            return
        }
        importedPaths.append(fullTarget)
        if pair.alias != "_" {
            aliases[pair.alias] = fullTarget
        }
    }

    /// 拆分单条导入项中的目标路径与 as 后的别名标识符。
    private static func splitUseAlias(_ item: String) -> (target: String, alias: String)? {
        guard let regex = RustLexerAliasRegex.useAlias else {
            return nil
        }
        let range = NSRange(item.startIndex ..< item.endIndex, in: item)
        guard let match = regex.firstMatch(in: item, range: range),
              match.numberOfRanges > 2,
              let targetRange = Range(match.range(at: 1), in: item),
              let aliasRange = Range(match.range(at: 2), in: item) else {
            return nil
        }
        return (String(item[targetRange]), String(item[aliasRange]))
    }

    /// 对单个非 use 代码切片将独立出现的别名标识符按前缀调用或函数调用形式展开。
    private static func replaceAliasesInSegment(_ segment: String, aliases: [String: String]) -> String {
        var expanded = segment
        for alias in aliases.keys.sorted(by: { $0.count > $1.count }) {
            guard let target = aliases[alias] else {
                continue
            }
            let escapedAlias = NSRegularExpression.escapedPattern(for: alias)
            let pattern = "(?<![A-Za-z0-9_:])\(escapedAlias)(?=\\s*(?:::|\\())"
            guard let regex = try? NSRegularExpression(pattern: pattern) else {
                continue
            }
            let range = NSRange(expanded.startIndex ..< expanded.endIndex, in: expanded)
            let escapedTarget = NSRegularExpression.escapedTemplate(for: target)
            expanded = regex.stringByReplacingMatches(in: expanded, range: range, withTemplate: escapedTarget)
        }
        return expanded
    }

    /// 去除 Rust 路径段中多余空白与前导双冒号并拼接前缀。
    private static func normalizeRustPath(_ raw: String) -> String {
        let stripped = raw.replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
        return stripped.hasPrefix("::") ? String(stripped.dropFirst(2)) : stripped
    }

    /// 按双冒号安全拼接父路径与子路径，自动处理 self 与空段。
    private static func combinePath(_ prefix: String, _ suffix: String) -> String {
        if suffix == "self" || suffix.isEmpty {
            return prefix
        }
        return prefix.isEmpty ? suffix : "\(prefix)::\(suffix)"
    }
}
