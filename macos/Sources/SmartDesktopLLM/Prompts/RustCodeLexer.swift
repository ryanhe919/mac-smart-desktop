// 提供剥离 Rust 注释与抽取普通及原始字符串字面量池的轻量词法预处理器。
import Foundation

/// 封装去注释代码视图、字符串字面量池、导入路径清单、导入别名表与别名展开代码视图的词法分析结果。
public struct RustLexedSource: Sendable, Equatable {
    private static let singleStringTokenRegex = try? NSRegularExpression(
        pattern: LLMConstants.rustLexSingleStringTokenPattern
    )
    private static let anyStringTokenRegex = try? NSRegularExpression(
        pattern: LLMConstants.rustLexAnyStringTokenPattern
    )

    public let codeView: String
    public let stringLiterals: [String]
    public let importedPaths: [String]
    public let useAliases: [String: String]
    public let expandedCodeView: String

    /// 将去注释代码视图中的单一字符串占位符表达式还原为原始字符串字面量值。
    public func resolveSingleStringLiteral(_ expression: String) -> String? {
        let trimmed = expression.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let regex = Self.singleStringTokenRegex else {
            return nil
        }
        let range = NSRange(trimmed.startIndex ..< trimmed.endIndex, in: trimmed)
        guard let match = regex.firstMatch(in: trimmed, range: range),
              match.numberOfRanges > 1,
              let idxRange = Range(match.range(at: 1), in: trimmed),
              let idx = Int(trimmed[idxRange]),
              stringLiterals.indices.contains(idx) else {
            return nil
        }
        return stringLiterals[idx]
    }

    /// 按顺序解析任意去注释代码片段中出现的全部字符串占位符字面量内容。
    public func extractStringLiterals(in codeSlice: String) -> [String] {
        guard let regex = Self.anyStringTokenRegex else {
            return []
        }
        let range = NSRange(codeSlice.startIndex ..< codeSlice.endIndex, in: codeSlice)
        return regex.matches(in: codeSlice, range: range).compactMap { match in
            guard match.numberOfRanges > 1,
                  let idxRange = Range(match.range(at: 1), in: codeSlice),
                  let idx = Int(codeSlice[idxRange]),
                  stringLiterals.indices.contains(idx) else {
                return nil
            }
            return stringLiterals[idx]
        }
    }
}

/// 负责在零外部依赖下剥离 Rust 注释、抽取字符串池、展开 use 别名并切片平衡语法块的纯词法工具。
public enum RustCodeLexer {
    /// 对给定 Rust 源码执行注释剥离、字符串提取与 use 别名解析展开。
    public static func lex(_ source: String) -> RustLexedSource {
        let chars = Array(source)
        var codeOut = ""
        var literals: [String] = []
        var idx = 0
        while idx < chars.count {
            if let nextIdx = consumeComment(chars: chars, at: idx, into: &codeOut) {
                idx = nextIdx
                continue
            }
            if let nextIdx = consumeRawString(chars: chars, at: idx, into: &codeOut, literals: &literals) {
                idx = nextIdx
                continue
            }
            if let nextIdx = consumeNormalString(chars: chars, at: idx, into: &codeOut, literals: &literals) {
                idx = nextIdx
                continue
            }
            if let nextIdx = consumeCharLiteral(chars: chars, at: idx, into: &codeOut) {
                idx = nextIdx
                continue
            }
            codeOut.append(chars[idx])
            idx += 1
        }
        let useAnalysis = parseUseStatements(in: codeOut)
        let expanded = expandAliases(useAnalysis.aliases, in: codeOut)
        return RustLexedSource(
            codeView: codeOut,
            stringLiterals: literals,
            importedPaths: useAnalysis.importedPaths,
            useAliases: useAnalysis.aliases,
            expandedCodeView: expanded
        )
    }

    /// 跳过 Rust 单行注释与支持嵌套计数的块注释并输出空格避免相邻词法合并。
    private static func consumeComment(chars: [Character], at idx: Int, into out: inout String) -> Int? {
        guard idx + 1 < chars.count, chars[idx] == "/" else {
            return nil
        }
        if chars[idx + 1] == "/" {
            var cursor = idx + 2
            while cursor < chars.count, chars[cursor] != "\n" {
                cursor += 1
            }
            out.append(" ")
            return cursor
        }
        guard chars[idx + 1] == "*" else {
            return nil
        }
        var cursor = idx + 2
        var depth = 1
        while cursor < chars.count, depth > 0 {
            if cursor + 1 < chars.count, chars[cursor] == "/", chars[cursor + 1] == "*" {
                depth += 1
                cursor += 2
            } else if cursor + 1 < chars.count, chars[cursor] == "*", chars[cursor + 1] == "/" {
                depth -= 1
                cursor += 2
            } else {
                cursor += 1
            }
        }
        out.append(" ")
        return cursor
    }

    /// 识别并抽取 r"..."、r#"..."# 与 br#"..."# 原始字符串字面量并写入占位符。
    private static func consumeRawString(
        chars: [Character],
        at idx: Int,
        into out: inout String,
        literals: inout [String]
    ) -> Int? {
        guard let prefixEnd = matchRawStringPrefix(chars: chars, at: idx) else {
            return nil
        }
        let hashCount = prefixEnd.hashCount
        var cursor = prefixEnd.contentStart
        var content = ""
        while cursor < chars.count {
            if chars[cursor] == "\"", hasConsecutiveHashes(chars: chars, from: cursor + 1, count: hashCount) {
                appendStringToken(content, into: &out, literals: &literals)
                return cursor + 1 + hashCount
            }
            content.append(chars[cursor])
            cursor += 1
        }
        appendStringToken(content, into: &out, literals: &literals)
        return cursor
    }

    /// 检测当前位置是否为独立的原始字符串或原始字节字符串起始前缀。
    private static func matchRawStringPrefix(
        chars: [Character],
        at idx: Int
    ) -> (hashCount: Int, contentStart: Int)? {
        if idx > 0, isIdentifierChar(chars[idx - 1]) {
            return nil
        }
        var cursor = idx
        if chars[cursor] == "b" {
            guard cursor + 1 < chars.count, chars[cursor + 1] == "r" else {
                return nil
            }
            cursor += 2
        } else if chars[cursor] == "r" {
            cursor += 1
        } else {
            return nil
        }
        var hashes = 0
        while cursor < chars.count, chars[cursor] == "#" {
            hashes += 1
            cursor += 1
        }
        guard cursor < chars.count, chars[cursor] == "\"" else {
            return nil
        }
        return (hashes, cursor + 1)
    }

    /// 识别并抽取普通双引号或字节双引号字符串字面量并处理反斜杠转义。
    private static func consumeNormalString(
        chars: [Character],
        at idx: Int,
        into out: inout String,
        literals: inout [String]
    ) -> Int? {
        var cursor = idx
        if chars[cursor] == "b" {
            guard cursor + 1 < chars.count,
                  chars[cursor + 1] == "\"",
                  idx == 0 || !isIdentifierChar(chars[idx - 1]) else {
                return nil
            }
            cursor += 2
        } else if chars[cursor] == "\"" {
            cursor += 1
        } else {
            return nil
        }
        var content = ""
        while cursor < chars.count {
            let ch = chars[cursor]
            if ch == "\\", cursor + 1 < chars.count {
                cursor = decodeStringEscape(chars: chars, at: cursor, into: &content)
                continue
            }
            if ch == "\"" {
                appendStringToken(content, into: &out, literals: &literals)
                return cursor + 1
            }
            content.append(ch)
            cursor += 1
        }
        appendStringToken(content, into: &out, literals: &literals)
        return cursor
    }

    /// 解码普通字符串中的反斜杠转义、行续接以及 \xNN 和 \u{...} 十六进制与 Unicode 转义。
    private static func decodeStringEscape(chars: [Character], at idx: Int, into out: inout String) -> Int {
        let next = chars[idx + 1]
        if next == "\n" || next == "\r" {
            return skipLineContinuation(chars: chars, from: idx + 1)
        }
        if next == "x", let decoded = decodeHexByteEscape(chars: chars, afterX: idx + 2) {
            out.append(decoded.char)
            return decoded.nextIdx
        }
        if next == "u", let decoded = decodeUnicodeEscape(chars: chars, afterU: idx + 2) {
            out.append(decoded.char)
            return decoded.nextIdx
        }
        out.append(decodeSimpleEscapeChar(next))
        return idx + 2
    }

    /// 将标准单字符反斜杠转义映射为对应的真实控制或标点字符。
    private static func decodeSimpleEscapeChar(_ escaped: Character) -> Character {
        switch escaped {
        case "n":
            "\n"
        case "r":
            "\r"
        case "t":
            "\t"
        case "0":
            "\0"
        default:
            escaped
        }
    }

    /// 跳过 Rust 字符串行尾反斜杠续接后的换行及所有前导空白字符。
    private static func skipLineContinuation(chars: [Character], from start: Int) -> Int {
        var cursor = start
        while cursor < chars.count, chars[cursor].isWhitespace {
            cursor += 1
        }
        return cursor
    }

    /// 解析 Rust 字符串中的两位十六进制字节转义序列 \xNN。
    private static func decodeHexByteEscape(
        chars: [Character],
        afterX start: Int
    ) -> (char: Character, nextIdx: Int)? {
        let end = start + LLMConstants.rustLexHexByteEscapeDigits
        guard end <= chars.count else {
            return nil
        }
        let hex = String(chars[start ..< end])
        guard hex.allSatisfy(\.isHexDigit),
              let code = UInt32(hex, radix: 16),
              let scalar = UnicodeScalar(code) else {
            return nil
        }
        return (Character(scalar), end)
    }

    /// 解析 Rust 字符串中的 Unicode 码点转义序列 \u{...} 并忽略花括号内允许的下划线。
    private static func decodeUnicodeEscape(
        chars: [Character],
        afterU start: Int
    ) -> (char: Character, nextIdx: Int)? {
        guard start < chars.count, chars[start] == "{" else {
            return nil
        }
        let limit = min(chars.count, start + 1 + LLMConstants.rustLexMaxUnicodeEscapeScanLength)
        var cursor = start + 1
        var hexDigits = ""
        while cursor < limit {
            let ch = chars[cursor]
            if ch == "}" {
                guard !hexDigits.isEmpty,
                      hexDigits.count <= LLMConstants.rustLexMaxUnicodeEscapeHexDigits,
                      let code = UInt32(hexDigits, radix: 16),
                      let scalar = UnicodeScalar(code) else {
                    return nil
                }
                return (Character(scalar), cursor + 1)
            }
            if ch.isHexDigit {
                hexDigits.append(ch)
            } else if ch != "_" {
                return nil
            }
            cursor += 1
        }
        return nil
    }

    /// 消费单字符字面量以避免引号误触字符串解析同时保留 Rust 生命周期标记。
    private static func consumeCharLiteral(chars: [Character], at idx: Int, into out: inout String) -> Int? {
        guard chars[idx] == "'", idx + 2 < chars.count else {
            return nil
        }
        if chars[idx + 1] == "\\" {
            var cursor = idx + 2
            while cursor < chars.count, cursor - idx <= LLMConstants.rustLexMaxCharLiteralLength {
                if chars[cursor] == "'" {
                    out.append("' '")
                    return cursor + 1
                }
                cursor += 1
            }
            return nil
        }
        guard chars[idx + 1] != "'", chars[idx + 2] == "'" else {
            return nil
        }
        out.append("' '")
        return idx + 3
    }

    /// 将抽取到的字符串写入字面量池并在代码视图输出索引化占位令牌。
    private static func appendStringToken(_ content: String, into out: inout String, literals: inout [String]) {
        let tokenIdx = literals.count
        literals.append(content)
        out.append("\"\(LLMConstants.rustLexStringTokenPrefix)\(tokenIdx)\(LLMConstants.rustLexStringTokenSuffix)\"")
    }

    /// 检查给定索引后是否连续存在指定数量的井号字符。
    private static func hasConsecutiveHashes(chars: [Character], from start: Int, count: Int) -> Bool {
        guard start + count <= chars.count else {
            return false
        }
        for offset in 0 ..< count where chars[start + offset] != "#" {
            return false
        }
        return true
    }

    /// 判断字符是否属于 Rust 标识符组成字符。
    private static func isIdentifierChar(_ ch: Character) -> Bool {
        ch.isLetter || ch.isNumber || ch == "_"
    }
}
