// 定义发布说明 Markdown 强类型 AST 模型并提供纯 Foundation 块级解析入口。
import Foundation

/// 表示发布说明 Markdown 行内富文本语法节点。
public enum ReleaseNotesMarkdownInline: Sendable, Equatable {
    case text(String)
    case bold([ReleaseNotesMarkdownInline])
    case italic([ReleaseNotesMarkdownInline])
    case strikethrough([ReleaseNotesMarkdownInline])
    case code(String)
    case link(label: String, url: URL)
}

/// 表示无序或有序列表中的单条缩进列表项及其行内节点序列。
public struct ReleaseNotesMarkdownListItem: Sendable, Equatable {
    /// 表示当前列表项相对顶层的嵌套缩进层级。
    public let indentLevel: Int
    /// 表示当前列表项正文解析后的行内语法节点数组。
    public let inlines: [ReleaseNotesMarkdownInline]

    /// 使用缩进层级与行内节点数组初始化列表项模型。
    public init(indentLevel: Int, inlines: [ReleaseNotesMarkdownInline]) {
        self.indentLevel = indentLevel
        self.inlines = inlines
    }
}

/// 表示发布说明 Markdown 文档的块级语义结构节点。
public enum ReleaseNotesMarkdownBlock: Sendable, Equatable {
    case heading(level: Int, inlines: [ReleaseNotesMarkdownInline])
    case paragraph([ReleaseNotesMarkdownInline])
    case unorderedList([ReleaseNotesMarkdownListItem])
    case orderedList(start: Int, items: [ReleaseNotesMarkdownListItem])
    case codeBlock(language: String?, code: String)
    case blockquote([ReleaseNotesMarkdownInline])
    case divider
}

/// 提供无副作用的 GitHub Releases Markdown 块级与行内纯领域解析能力。
public enum ReleaseNotesMarkdownParser {
    /// 将原始发布说明 Markdown 字符串解析为有序的块级 AST 节点数组。
    public static func parse(_ markdown: String) -> [ReleaseNotesMarkdownBlock] {
        guard !markdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return []
        }
        let normalized = normalizeLineEndings(markdown)
        let lines = normalized.split(separator: CoreConstants.markdownLFChar, omittingEmptySubsequences: false).map(String.init)
        var blocks: [ReleaseNotesMarkdownBlock] = []
        var index = 0
        while index < lines.count {
            let trimmed = lines[index].trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                index += 1
                continue
            }
            let consumed = consumeBlock(lines: lines, startIndex: index, trimmed: trimmed)
            blocks.append(consumed.block)
            index = consumed.nextIndex
        }
        return blocks
    }

    /// 按缩进层级为有序列表各项计算独立的嵌套序号并在退回外层时重置深层计数。
    public static func resolveOrderedListNumbers(
        start: Int,
        items: [ReleaseNotesMarkdownListItem]
    ) -> [Int] {
        var countersByLevel: [Int: Int] = [:]
        var previousLevel = 0
        var numbers: [Int] = []
        numbers.reserveCapacity(items.count)
        for item in items {
            if item.indentLevel < previousLevel {
                countersByLevel = countersByLevel.filter { $0.key <= item.indentLevel }
            }
            let number: Int
            if let current = countersByLevel[item.indentLevel] {
                number = current
            } else if numbers.isEmpty {
                number = start
            } else {
                number = CoreConstants.markdownDefaultOrderedListStart
            }
            countersByLevel[item.indentLevel] = number < Int.max ? number + 1 : Int.max
            previousLevel = item.indentLevel
            numbers.append(number)
        }
        return numbers
    }

    /// 将回车与 CRLF 换行序列统一归一化为标准 LF 换行符。
    private static func normalizeLineEndings(_ markdown: String) -> String {
        markdown
            .replacingOccurrences(of: CoreConstants.markdownCRLF, with: CoreConstants.markdownLF)
            .replacingOccurrences(of: CoreConstants.markdownCR, with: CoreConstants.markdownLF)
    }

    /// 按块级语法优先级消费从指定行起始的单个完整块节点。
    private static func consumeBlock(lines: [String], startIndex: Int, trimmed: String) -> (block: ReleaseNotesMarkdownBlock, nextIndex: Int) {
        let line = lines[startIndex]
        if let fence = matchFenceOpen(trimmed) {
            return consumeFencedCodeBlock(lines: lines, startIndex: startIndex, fence: fence)
        }
        if isDividerLine(trimmed) {
            return (.divider, startIndex + 1)
        }
        if let heading = matchHeading(trimmed) {
            return (.heading(level: heading.level, inlines: parseInlines(heading.content)), startIndex + 1)
        }
        if matchBlockquoteLine(trimmed) != nil {
            return consumeBlockquote(lines: lines, startIndex: startIndex)
        }
        if matchUnorderedListLine(line) != nil {
            return consumeUnorderedList(lines: lines, startIndex: startIndex)
        }
        if matchOrderedListLine(line) != nil {
            return consumeOrderedList(lines: lines, startIndex: startIndex)
        }
        return consumeParagraph(lines: lines, startIndex: startIndex)
    }

    /// 识别围栏代码块起始行并提取围栏字符、长度与可选语言标识。
    private static func matchFenceOpen(_ trimmed: String) -> (marker: Character, count: Int, language: String?)? {
        guard let marker = trimmed.first,
              marker == CoreConstants.markdownBacktickChar || marker == CoreConstants.markdownTildeChar else {
            return nil
        }
        let count = trimmed.prefix { $0 == marker }.count
        guard count >= CoreConstants.markdownFenceMinCount else { return nil }
        let info = String(trimmed.dropFirst(count))
        if marker == CoreConstants.markdownBacktickChar, info.contains(CoreConstants.markdownBacktickChar) {
            return nil
        }
        let language = info.trimmingCharacters(in: .whitespaces).split(whereSeparator: { $0.isWhitespace }).first.map(String.init)
        return (marker, count, language)
    }

    /// 消费围栏代码块内容并在遭遇截断未闭合时优雅读取至文档末尾。
    private static func consumeFencedCodeBlock(
        lines: [String],
        startIndex: Int,
        fence: (marker: Character, count: Int, language: String?)
    ) -> (block: ReleaseNotesMarkdownBlock, nextIndex: Int) {
        var codeLines: [String] = []
        var index = startIndex + 1
        while index < lines.count {
            let trimmed = lines[index].trimmingCharacters(in: .whitespaces)
            if trimmed.count >= fence.count, trimmed.allSatisfy({ $0 == fence.marker }) {
                index += 1
                break
            }
            codeLines.append(lines[index])
            index += 1
        }
        return (.codeBlock(language: fence.language, code: codeLines.joined(separator: CoreConstants.markdownLF)), index)
    }

    /// 判断去空白后的单行是否构成水平分隔线。
    private static func isDividerLine(_ trimmed: String) -> Bool {
        guard let marker = trimmed.first, CoreConstants.markdownDividerMarkers.contains(marker) else {
            return false
        }
        var count = 0
        for char in trimmed {
            if char == marker {
                count += 1
            } else if char != CoreConstants.markdownSpace, char != CoreConstants.markdownTab {
                return false
            }
        }
        return count >= CoreConstants.markdownDividerMinCount
    }

    /// 识别 ATX 标题行并剥离可选的尾部井号装饰。
    private static func matchHeading(_ trimmed: String) -> (level: Int, content: String)? {
        let level = trimmed.prefix { $0 == CoreConstants.markdownHeadingMarker }.count
        guard level >= CoreConstants.markdownMinHeadingLevel, level <= CoreConstants.markdownMaxHeadingLevel else {
            return nil
        }
        let remainder = trimmed.dropFirst(level)
        guard let firstAfter = remainder.first,
              firstAfter == CoreConstants.markdownSpace || firstAfter == CoreConstants.markdownTab else {
            return nil
        }
        return (level, stripTrailingHeadingHashes(String(remainder).trimmingCharacters(in: .whitespaces)))
    }

    /// 剥离 ATX 标题末尾由空白分隔的可选闭合井号装饰。
    private static func stripTrailingHeadingHashes(_ text: String) -> String {
        let chars = Array(text)
        var end = chars.count
        while end > 0, chars[end - 1] == CoreConstants.markdownHeadingMarker {
            end -= 1
        }
        guard end < chars.count else { return text }
        guard end > 0 else { return String() }
        let beforeHashes = chars[end - 1]
        guard beforeHashes == CoreConstants.markdownSpace || beforeHashes == CoreConstants.markdownTab else {
            return text
        }
        return String(chars[..<end]).trimmingCharacters(in: .whitespaces)
    }

    /// 识别单行引用块并去除前导尖括号与可选单个空格。
    private static func matchBlockquoteLine(_ trimmed: String) -> String? {
        guard trimmed.first == CoreConstants.markdownBlockquoteMarker else { return nil }
        var content = trimmed.dropFirst()
        if content.first == CoreConstants.markdownSpace || content.first == CoreConstants.markdownTab {
            content = content.dropFirst()
        }
        return String(content)
    }

    /// 合并连续引用行并解析为单个引用块节点。
    private static func consumeBlockquote(lines: [String], startIndex: Int) -> (block: ReleaseNotesMarkdownBlock, nextIndex: Int) {
        var quoteLines: [String] = []
        var index = startIndex
        while index < lines.count, let content = matchBlockquoteLine(lines[index].trimmingCharacters(in: .whitespaces)) {
            quoteLines.append(content)
            index += 1
        }
        return (.blockquote(parseInlines(quoteLines.joined(separator: CoreConstants.markdownLF))), index)
    }

    /// 计算列表行前导空格与制表符对应的钳制缩进层级及剩余子串。
    private static func measureListIndent(_ line: String) -> (indentLevel: Int, remainder: Substring) {
        var spaces = 0
        var cursor = line.startIndex
        while cursor < line.endIndex {
            if line[cursor] == CoreConstants.markdownSpace {
                spaces += 1
            } else if line[cursor] == CoreConstants.markdownTab {
                spaces += CoreConstants.markdownTabSpaceEquivalent
            } else {
                break
            }
            cursor = line.index(after: cursor)
        }
        return (min(spaces / CoreConstants.markdownListSpacesPerLevel, CoreConstants.markdownMaxListIndentLevel), line[cursor...])
    }

    /// 识别单行无序列表项并提取缩进层级与正文文本。
    private static func matchUnorderedListLine(_ line: String) -> (indentLevel: Int, content: String)? {
        guard !isDividerLine(line.trimmingCharacters(in: .whitespaces)) else { return nil }
        let measured = measureListIndent(line)
        guard let marker = measured.remainder.first, CoreConstants.markdownUnorderedListMarkers.contains(marker) else {
            return nil
        }
        let afterMarker = measured.remainder.dropFirst()
        guard let space = afterMarker.first,
              space == CoreConstants.markdownSpace || space == CoreConstants.markdownTab else {
            return nil
        }
        return (measured.indentLevel, String(afterMarker.dropFirst()).trimmingCharacters(in: .whitespaces))
    }

    /// 合并连续无序列表行并解析为无序列表块节点。
    private static func consumeUnorderedList(lines: [String], startIndex: Int) -> (block: ReleaseNotesMarkdownBlock, nextIndex: Int) {
        var items: [ReleaseNotesMarkdownListItem] = []
        var index = startIndex
        while index < lines.count, let matched = matchUnorderedListLine(lines[index]) {
            items.append(ReleaseNotesMarkdownListItem(indentLevel: matched.indentLevel, inlines: parseInlines(matched.content)))
            index += 1
        }
        return (.unorderedList(items), index)
    }

    /// 识别单行有序列表项并提取起始序号、缩进层级与正文文本。
    private static func matchOrderedListLine(_ line: String) -> (number: Int, indentLevel: Int, content: String)? {
        let measured = measureListIndent(line)
        let digits = measured.remainder.prefix { $0.isASCII && $0.isNumber }
        guard !digits.isEmpty, digits.count <= CoreConstants.markdownOrderedListMaxDigits else { return nil }
        let afterDigits = measured.remainder.dropFirst(digits.count)
        guard afterDigits.first == CoreConstants.markdownOrderedListDot else { return nil }
        let afterDot = afterDigits.dropFirst()
        guard let space = afterDot.first,
              space == CoreConstants.markdownSpace || space == CoreConstants.markdownTab else {
            return nil
        }
        let number = Int(digits) ?? CoreConstants.markdownDefaultOrderedListStart
        return (number, measured.indentLevel, String(afterDot.dropFirst()).trimmingCharacters(in: .whitespaces))
    }

    /// 合并连续有序列表行并记录首项起始编号。
    private static func consumeOrderedList(lines: [String], startIndex: Int) -> (block: ReleaseNotesMarkdownBlock, nextIndex: Int) {
        var items: [ReleaseNotesMarkdownListItem] = []
        var startNumber = CoreConstants.markdownDefaultOrderedListStart
        var index = startIndex
        while index < lines.count, let matched = matchOrderedListLine(lines[index]) {
            if items.isEmpty { startNumber = matched.number }
            items.append(ReleaseNotesMarkdownListItem(indentLevel: matched.indentLevel, inlines: parseInlines(matched.content)))
            index += 1
        }
        return (.orderedList(start: startNumber, items: items), index)
    }

    /// 判断给定行是否为新的块级边界以终止当前段落收集。
    private static func isBlockBoundary(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty
            || isDividerLine(trimmed)
            || matchFenceOpen(trimmed) != nil
            || matchHeading(trimmed) != nil
            || matchBlockquoteLine(trimmed) != nil
            || matchUnorderedListLine(line) != nil
            || matchOrderedListLine(line) != nil
    }

    /// 合并连续非边界行为单个段落并保留软换行。
    private static func consumeParagraph(lines: [String], startIndex: Int) -> (block: ReleaseNotesMarkdownBlock, nextIndex: Int) {
        var paragraphLines = [lines[startIndex].trimmingCharacters(in: .whitespaces)]
        var index = startIndex + 1
        while index < lines.count, !isBlockBoundary(lines[index]) {
            paragraphLines.append(lines[index].trimmingCharacters(in: .whitespaces))
            index += 1
        }
        return (.paragraph(parseInlines(paragraphLines.joined(separator: CoreConstants.markdownLF))), index)
    }
}
