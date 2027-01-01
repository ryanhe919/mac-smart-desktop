// 扩展发布说明 Markdown 解析器以提供安全链接、可选标题解析与裸链接识别能力。
import Foundation

/// 扩展 ReleaseNotesMarkdownParser 实现 Markdown 链接、裸链接识别与单一信任边界 URL 校验。
extension ReleaseNotesMarkdownParser {
    /// 封装裸链接正向扫描后的终止位置及成对括号统计结果。
    private struct BareAutolinkScan {
        /// 遇到首个终止边界字符时的结束游标位置。
        let rawEnd: Int
        /// 扫描范围内左圆括号的出现次数。
        let openParens: Int
        /// 扫描范围内右圆括号的出现次数。
        let closeParens: Int
        /// 扫描范围内左方括号的出现次数。
        let openBrackets: Int
        /// 扫描范围内右方括号的出现次数。
        let closeBrackets: Int
    }

    /// 尝试消费合法或降级的 Markdown 链接并返回是否成功命中链接结构。
    static func consumeMarkdownLink(_ state: inout InlineScanState) -> Bool {
        guard let matched = matchMarkdownLink(&state) else { return false }
        if let url = matched.url {
            state.emit(.link(label: matched.label, url: url), nextIndex: matched.nextIndex)
        } else {
            state.plain.append(contentsOf: matched.label)
            state.index = matched.nextIndex
        }
        return true
    }

    /// 识别独立的 HTTP 或 HTTPS 裸链接并剥离尾随标点符号。
    static func matchBareAutolink(_ state: inout InlineScanState) -> (label: String, url: URL, nextIndex: Int)? {
        let chars = state.chars
        let start = state.index
        if start > 0, isASCIIWordCharacter(chars[start - 1]) { return nil }
        guard hasBareAutolinkSchemePrefix(in: chars, at: start) else { return nil }
        let scanned = scanBareAutolinkRange(in: chars, from: start)
        let end = trimAutolinkTrailingPunctuation(in: chars, start: start, scanned: scanned)
        let candidate = String(chars[start ..< end])
        guard let url = parseAllowedLinkURL(candidate) else {
            state.skipAutolinkBefore = scanned.rawEnd
            return nil
        }
        return (candidate, url, end)
    }

    /// 准备当前扫描文本中成对方括号与圆括号的闭合位置映射表。
    private static func ensureBracketCloseMaps(_ state: inout InlineScanState) {
        guard state.matchedBracketCloses == nil else { return }
        let chars = state.chars
        var brackets: [Int: Int] = [:]
        var parens: [Int: Int] = [:]
        var bracketStack: [Int] = []
        var parenStack: [Int] = []
        var cursor = 0
        while cursor < chars.count {
            let char = chars[cursor]
            if char == CoreConstants.markdownEscapeChar, cursor + 1 < chars.count {
                cursor += CoreConstants.markdownEscapeSequenceLength
                continue
            }
            switch char {
            case CoreConstants.markdownLinkOpenBracket:
                bracketStack.append(cursor)
            case CoreConstants.markdownLinkCloseBracket:
                if let open = bracketStack.popLast() { brackets[open] = cursor }
            case CoreConstants.markdownLinkOpenParen:
                parenStack.append(cursor)
            case CoreConstants.markdownLinkCloseParen:
                if let open = parenStack.popLast() { parens[open] = cursor }
            default:
                break
            }
            cursor += 1
        }
        state.matchedBracketCloses = brackets
        state.matchedParenCloses = parens
    }

    /// 匹配方括号与圆括号链接语法并在单一信任边界校验协议与目标安全性。
    private static func matchMarkdownLink(_ state: inout InlineScanState) -> (label: String, url: URL?, nextIndex: Int)? {
        ensureBracketCloseMaps(&state)
        let chars = state.chars
        let start = state.index
        guard let closeBracket = state.matchedBracketCloses?[start] else { return nil }
        let openParen = closeBracket + 1
        guard openParen < chars.count,
              chars[openParen] == CoreConstants.markdownLinkOpenParen,
              let closeParen = state.matchedParenCloses?[openParen] else { return nil }
        let label = unescapeMarkdownText(chars[(start + 1) ..< closeBracket])
        let rawInner = String(chars[(openParen + 1) ..< closeParen])
        let destination = extractMarkdownLinkDestination(rawInner)
        let url = label.isEmpty ? nil : destination.flatMap(parseAllowedLinkURL)
        return (label, url, closeParen + 1)
    }

    /// 裁剪链接目标外层空白、拒绝多行及控制字符并剥离可选引号标题。
    private static func extractMarkdownLinkDestination(_ raw: String) -> String? {
        guard !containsDisallowedControlScalar(raw) else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !containsNewlineScalar(trimmed) else { return nil }
        guard let splitIndex = trimmed.firstIndex(where: isHorizontalWhitespace) else { return trimmed }
        let destination = String(trimmed[..<splitIndex])
        let trailing = trimmed[splitIndex...].drop(while: isHorizontalWhitespace)
        return isValidQuotedLinkTitle(trailing) ? destination : nil
    }

    /// 校验链接目标后附带的可选双引号或单引号标题是否成对闭合。
    private static func isValidQuotedLinkTitle(_ slice: Substring) -> Bool {
        guard slice.count >= CoreConstants.markdownDoubleDelimiterWidth,
              let quote = slice.first,
              quote == CoreConstants.markdownDoubleQuoteChar || quote == CoreConstants.markdownSingleQuoteChar,
              slice.last == quote else { return false }
        var cursor = slice.index(after: slice.startIndex)
        let closingIndex = slice.index(before: slice.endIndex)
        while cursor < closingIndex {
            let char = slice[cursor]
            if char == CoreConstants.markdownEscapeChar {
                let next = slice.index(after: cursor)
                guard next < closingIndex else { return false }
                cursor = slice.index(after: next)
                continue
            }
            if char == quote { return false }
            cursor = slice.index(after: cursor)
        }
        return true
    }

    /// 将链接标签内的反斜杠转义字符还原为可读字面文本。
    private static func unescapeMarkdownText(_ slice: ArraySlice<Character>) -> String {
        var output: [Character] = []
        var cursor = slice.startIndex
        while cursor < slice.endIndex {
            let next = cursor + 1
            if slice[cursor] == CoreConstants.markdownEscapeChar, next < slice.endIndex, CoreConstants.markdownEscapableChars.contains(slice[next]) {
                output.append(slice[next])
                cursor += CoreConstants.markdownEscapeSequenceLength
            } else {
                output.append(slice[cursor])
                cursor += 1
            }
        }
        return String(output)
    }

    /// 扫描裸链接至首个终止边界字符并同步统计成对括号计数。
    private static func scanBareAutolinkRange(in chars: [Character], from start: Int) -> BareAutolinkScan {
        var end = start
        var openParens = 0
        var closeParens = 0
        var openBrackets = 0
        var closeBrackets = 0
        while end < chars.count, !isAutolinkStopCharacter(chars[end]) {
            switch chars[end] {
            case CoreConstants.markdownLinkOpenParen: openParens += 1
            case CoreConstants.markdownLinkCloseParen: closeParens += 1
            case CoreConstants.markdownLinkOpenBracket: openBrackets += 1
            case CoreConstants.markdownLinkCloseBracket: closeBrackets += 1
            default: break
            }
            end += 1
        }
        return BareAutolinkScan(rawEnd: end, openParens: openParens, closeParens: closeParens, openBrackets: openBrackets, closeBrackets: closeBrackets)
    }

    /// 剥离裸链接尾部未成对的中英文标点符号并返回有效结束位置。
    private static func trimAutolinkTrailingPunctuation(in chars: [Character], start: Int, scanned: BareAutolinkScan) -> Int {
        var end = scanned.rawEnd
        var closeParens = scanned.closeParens
        var closeBrackets = scanned.closeBrackets
        while end > start {
            let tail = chars[end - 1]
            guard CoreConstants.markdownAutolinkTrailingPunctuation.contains(tail) else { break }
            if tail == CoreConstants.markdownLinkCloseParen {
                guard scanned.openParens < closeParens else { break }
                closeParens -= 1
            } else if tail == CoreConstants.markdownLinkCloseBracket {
                guard scanned.openBrackets < closeBrackets else { break }
                closeBrackets -= 1
            }
            end -= 1
        }
        return end
    }

    /// 判断指定位置是否以不区分大小写的 HTTP 或 HTTPS 协议前缀开头。
    private static func hasBareAutolinkSchemePrefix(in chars: [Character], at start: Int) -> Bool {
        let first = chars[start]
        guard first == CoreConstants.markdownSchemeFirstLower || first == CoreConstants.markdownSchemeFirstUpper else { return false }
        return matchesASCIIPrefix(in: chars, at: start, prefix: CoreConstants.markdownHTTPSPrefixChars)
            || matchesASCIIPrefix(in: chars, at: start, prefix: CoreConstants.markdownHTTPPrefixChars)
    }

    /// 判断字符数组从指定位置开始是否大小写不敏感地匹配目标 ASCII 前缀。
    private static func matchesASCIIPrefix(in chars: [Character], at start: Int, prefix: [Character]) -> Bool {
        guard start + prefix.count <= chars.count else { return false }
        for offset in prefix.indices {
            guard let actual = chars[start + offset].asciiValue,
                  let expected = prefix[offset].asciiValue,
                  asciiLowercased(actual) == expected else { return false }
        }
        return true
    }

    /// 判断给定字符是否应终止裸链接扫描范围。
    private static func isAutolinkStopCharacter(_ char: Character) -> Bool {
        char.isWhitespace
            || char.isNewline
            || CoreConstants.markdownAutolinkStopChars.contains(char)
            || char.unicodeScalars.contains(where: isControlScalar)
    }

    /// 在单一信任边界严格校验链接地址并仅放行无凭证且含合法主机的 HTTP 与 HTTPS 协议。
    private static func parseAllowedLinkURL(_ raw: String) -> URL? {
        guard !raw.isEmpty, !containsForbiddenURLScalar(raw),
              let url = URL(string: raw, encodingInvalidCharacters: false),
              let scheme = url.scheme?.lowercased(), CoreConstants.markdownAllowedURLSchemes.contains(scheme),
              let host = url.host, !host.isEmpty,
              url.user == nil, url.password == nil else { return nil }
        return url
    }

    /// 判断链接地址是否包含空白、换行、控制字符或反斜杠等非法标量。
    private static func containsForbiddenURLScalar(_ raw: String) -> Bool {
        raw.unicodeScalars.contains { scalar in
            scalar == CoreConstants.markdownBackslashScalar
                || isControlScalar(scalar)
                || CoreConstants.markdownWhitespaceAndNewlineSet.contains(scalar)
        }
    }

    /// 判断文本是否包含除制表与回车换行外的不可见控制字符标量。
    private static func containsDisallowedControlScalar(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            isControlScalar(scalar)
                && scalar != CoreConstants.markdownTabScalar
                && scalar != CoreConstants.markdownLFScalar
                && scalar != CoreConstants.markdownCRScalar
        }
    }

    /// 判断文本内部是否包含任意换行标量以拒绝多行链接目标。
    private static func containsNewlineScalar(_ text: String) -> Bool {
        text.unicodeScalars.contains { CoreConstants.markdownNewlineCharacterSet.contains($0) }
    }

    /// 判断单个 Unicode 标量是否属于控制字符或不可见格式字符集合。
    private static func isControlScalar(_ scalar: UnicodeScalar) -> Bool {
        if scalar.value >= CoreConstants.markdownASCIIPrintableMin, scalar.value <= CoreConstants.markdownASCIIPrintableMax {
            return false
        }
        return CoreConstants.markdownControlCharacterSet.contains(scalar)
    }

    /// 判断字符是否为链接目标与可选标题间允许使用的水平空白字符。
    private static func isHorizontalWhitespace(_ char: Character) -> Bool {
        char == CoreConstants.markdownSpace || char == CoreConstants.markdownTab
    }

    /// 将单个 ASCII 大写字母字节规范为对应小写字母字节。
    private static func asciiLowercased(_ byte: UInt8) -> UInt8 {
        if byte >= CoreConstants.markdownASCIIUpperA, byte <= CoreConstants.markdownASCIIUpperZ {
            return byte + CoreConstants.markdownASCIICaseOffset
        }
        return byte
    }
}
