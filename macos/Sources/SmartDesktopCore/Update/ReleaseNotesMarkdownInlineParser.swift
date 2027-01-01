// 扩展发布说明 Markdown 解析器以提供行内代码与强调样式解析能力。
import Foundation

/// 扩展 ReleaseNotesMarkdownParser 实现行内扫描调度、行内代码与强调样式解析。
extension ReleaseNotesMarkdownParser {
    /// 描述对称行内样式标记的字符、宽度、词边界与嵌套行为配置。
    private struct DelimiterSpec: Sendable {
        /// 样式标记所使用的核心符号字符。
        let marker: Character
        /// 起始与闭合标记连续出现的字符宽度。
        let width: Int
        /// 指示标记外侧是否需避开 ASCII 单词字符以防误伤标识符。
        let wordBounded: Bool
        /// 指示双字符标记是否允许对齐内部同符号单字符斜体收尾。
        let nestsSingleMarker: Bool
        /// 将内部行内节点数组包装为对应富文本节点的构造闭包。
        let build: @Sendable ([ReleaseNotesMarkdownInline]) -> ReleaseNotesMarkdownInline
    }

    /// 封装单次行内扫描的字符数组、游标位置、输出缓冲与辅助索引状态。
    struct InlineScanState {
        /// 待扫描的完整字符数组。
        let chars: [Character]
        /// 当前行内递归嵌套深度。
        let depth: Int
        /// 当前扫描游标位置。
        var index: Int = 0
        /// 当前累积的纯文本字面字符缓冲。
        var plain: [Character] = []
        /// 已解析产出的有序行内节点数组。
        var nodes: [ReleaseNotesMarkdownInline] = []
        /// 记录已确认至文末无闭合符的行内样式规则下标集合。
        var unclosedSpecIndices: Set<Int> = []
        /// 缓存按反引号连续长度分组的起始位置映射表。
        var backtickRunsByLength: [Int: [Int]]?
        /// 缓存方括号平衡闭合位置映射表。
        var matchedBracketCloses: [Int: Int]?
        /// 缓存圆括号平衡闭合位置映射表。
        var matchedParenCloses: [Int: Int]?
        /// 记录最近一次失败裸链接令牌的结束边界以避免重复探测。
        var skipAutolinkBefore: Int = 0

        /// 将累积纯文本缓冲刷新为单个纯文本节点并清空缓冲。
        mutating func flushPlain() {
            guard !plain.isEmpty else { return }
            nodes.append(.text(String(plain)))
            plain.removeAll(keepingCapacity: true)
        }

        /// 刷新前序纯文本后追加新行内节点并推进游标至目标位置。
        mutating func emit(_ node: ReleaseNotesMarkdownInline, nextIndex: Int) {
            flushPlain()
            nodes.append(node)
            index = nextIndex
        }

        /// 获取当前扫描文本中按反引号长度分组的起始位置映射表。
        mutating func ensureBacktickIndex() -> [Int: [Int]] {
            if let existing = backtickRunsByLength { return existing }
            var runs: [Int: [Int]] = [:]
            var cursor = 0
            while cursor < chars.count {
                guard chars[cursor] == CoreConstants.markdownBacktickChar else {
                    cursor += 1
                    continue
                }
                let length = ReleaseNotesMarkdownParser.countRun(in: chars, from: cursor, char: CoreConstants.markdownBacktickChar)
                runs[length, default: []].append(cursor)
                cursor += length
            }
            backtickRunsByLength = runs
            return runs
        }
    }

    /// 定义按匹配优先级排列的粗体、删除线与斜体行内标记规则表。
    private static let delimiterSpecs: [DelimiterSpec] = [
        DelimiterSpec(marker: CoreConstants.markdownItalicStarChar, width: CoreConstants.markdownDoubleDelimiterWidth, wordBounded: false, nestsSingleMarker: true, build: { .bold($0) }),
        DelimiterSpec(marker: CoreConstants.markdownItalicUnderscoreChar, width: CoreConstants.markdownDoubleDelimiterWidth, wordBounded: true, nestsSingleMarker: true, build: { .bold($0) }),
        DelimiterSpec(marker: CoreConstants.markdownTildeChar, width: CoreConstants.markdownDoubleDelimiterWidth, wordBounded: false, nestsSingleMarker: false, build: { .strikethrough($0) }),
        DelimiterSpec(marker: CoreConstants.markdownItalicStarChar, width: CoreConstants.markdownSingleDelimiterWidth, wordBounded: false, nestsSingleMarker: false, build: { .italic($0) }),
        DelimiterSpec(marker: CoreConstants.markdownItalicUnderscoreChar, width: CoreConstants.markdownSingleDelimiterWidth, wordBounded: true, nestsSingleMarker: false, build: { .italic($0) }),
    ]

    /// 将单段文本解析为合并相邻纯文本节点的行内语法数组。
    static func parseInlines(_ text: String, depth: Int = 0) -> [ReleaseNotesMarkdownInline] {
        guard !text.isEmpty else { return [] }
        var state = InlineScanState(chars: Array(text), depth: depth)
        while state.index < state.chars.count { stepInlineScan(&state) }
        state.flushPlain()
        return state.nodes
    }

    /// 在当前游标位置按优先级消费单个行内语法元素或字面字符。
    private static func stepInlineScan(_ state: inout InlineScanState) {
        let chars = state.chars
        let index = state.index
        let char = chars[index]
        if char == CoreConstants.markdownEscapeChar, index + 1 < chars.count, CoreConstants.markdownEscapableChars.contains(chars[index + 1]) {
            state.plain.append(chars[index + 1])
            state.index = index + CoreConstants.markdownEscapeSequenceLength
            return
        }
        if char == CoreConstants.markdownBacktickChar {
            consumeInlineCode(&state)
            return
        }
        if char == CoreConstants.markdownLinkOpenBracket, consumeMarkdownLink(&state) { return }
        if index >= state.skipAutolinkBefore, let autoLink = matchBareAutolink(&state) {
            state.emit(.link(label: autoLink.label, url: autoLink.url), nextIndex: autoLink.nextIndex)
            return
        }
        if state.depth < CoreConstants.markdownMaxInlineDepth, isDelimiterMarker(char), let delimited = matchDelimitedInline(&state) {
            state.emit(delimited.node, nextIndex: delimited.nextIndex)
            return
        }
        let step = isDoubleDelimiterStart(in: chars, at: index)
            ? CoreConstants.markdownDoubleDelimiterWidth
            : CoreConstants.markdownSingleDelimiterWidth
        state.plain.append(contentsOf: chars[index ..< (index + step)])
        state.index = index + step
    }

    /// 消费合法行内代码或将未闭合反引号序列按字面文本保留。
    private static func consumeInlineCode(_ state: inout InlineScanState) {
        if let matched = matchInlineCode(&state, from: state.index) {
            state.emit(.code(matched.code), nextIndex: matched.nextIndex)
            return
        }
        let runLength = countRun(in: state.chars, from: state.index, char: CoreConstants.markdownBacktickChar)
        state.plain.append(contentsOf: state.chars[state.index ..< (state.index + runLength)])
        state.index += runLength
    }

    /// 统计从指定索引起始的相同字符连续重复次数。
    static func countRun(in chars: [Character], from start: Int, char: Character) -> Int {
        var cursor = start
        while cursor < chars.count, chars[cursor] == char { cursor += 1 }
        return cursor - start
    }

    /// 匹配由等长反引号包围的字面行内代码片段。
    private static func matchInlineCode(_ state: inout InlineScanState, from start: Int) -> (code: String, nextIndex: Int)? {
        let chars = state.chars
        let tickCount = countRun(in: chars, from: start, char: CoreConstants.markdownBacktickChar)
        let runsByLength = state.ensureBacktickIndex()
        guard let positions = runsByLength[tickCount],
              let closeCursor = firstValueGreater(than: start, in: positions) else { return nil }
        let contentStart = start + tickCount
        guard closeCursor > contentStart else { return nil }
        let raw = String(chars[contentStart ..< closeCursor])
        return (trimCodePadding(raw, tickCount: tickCount), closeCursor + tickCount)
    }

    /// 在严格递增位置数组中查找首个大于目标位置的索引值。
    private static func firstValueGreater(than target: Int, in sorted: [Int]) -> Int? {
        var low = 0
        var high = sorted.count
        while low < high {
            let mid = low + (high - low) / CoreConstants.markdownBinarySearchDivisor
            if sorted[mid] <= target {
                low = mid + 1
            } else {
                high = mid
            }
        }
        return low < sorted.count ? sorted[low] : nil
    }

    /// 在多反引号行内代码首尾均为单个空格且含非空字符时剥离对称填充空格。
    private static func trimCodePadding(_ raw: String, tickCount: Int) -> String {
        guard tickCount > CoreConstants.markdownSingleDelimiterWidth,
              raw.count >= CoreConstants.markdownDoubleDelimiterWidth,
              raw.first == CoreConstants.markdownSpace,
              raw.last == CoreConstants.markdownSpace,
              raw.contains(where: { $0 != CoreConstants.markdownSpace }) else { return raw }
        return String(raw.dropFirst().dropLast())
    }

    /// 依次尝试匹配粗体、删除线与斜体成对行内样式标记。
    private static func matchDelimitedInline(_ state: inout InlineScanState) -> (node: ReleaseNotesMarkdownInline, nextIndex: Int)? {
        for (specIndex, spec) in delimiterSpecs.enumerated() {
            guard !state.unclosedSpecIndices.contains(specIndex),
                  let matched = matchDelimitedSpan(&state, specIndex: specIndex, spec: spec) else { continue }
            return (spec.build(matched.children), matched.nextIndex)
        }
        return nil
    }

    /// 匹配对称行内样式标记并递归解析内部行内子节点。
    private static func matchDelimitedSpan(
        _ state: inout InlineScanState,
        specIndex: Int,
        spec: DelimiterSpec
    ) -> (children: [ReleaseNotesMarkdownInline], nextIndex: Int)? {
        let chars = state.chars
        let start = state.index
        let contentStart = start + spec.width
        guard contentStart < chars.count,
              matchesDelimiterRun(in: chars, at: start, spec: spec),
              !chars[contentStart].isWhitespace,
              spec.width > CoreConstants.markdownSingleDelimiterWidth || chars[contentStart] != spec.marker else { return nil }
        if spec.wordBounded, start > 0, isASCIIWordCharacter(chars[start - 1]) { return nil }
        guard let closeStart = findClosingDelimiter(&state, contentStart: contentStart, spec: spec) else {
            state.unclosedSpecIndices.insert(specIndex)
            return nil
        }
        return (parseInlines(String(chars[contentStart ..< closeStart]), depth: state.depth + 1), closeStart + spec.width)
    }

    /// 向前扫描对称行内样式闭合标记并跳过转义与行内代码片段。
    private static func findClosingDelimiter(
        _ state: inout InlineScanState,
        contentStart: Int,
        spec: DelimiterSpec
    ) -> Int? {
        let chars = state.chars
        var cursor = contentStart
        var hasOpenSingle = false
        while cursor + spec.width - 1 < chars.count {
            if let skipped = skipNonDelimiterToken(&state, at: cursor) {
                cursor = skipped
                continue
            }
            guard chars[cursor] == spec.marker else {
                cursor += 1
                continue
            }
            let runLength = countRun(in: chars, from: cursor, char: spec.marker)
            if let closeStart = matchClosingRun(
                in: chars,
                contentStart: contentStart,
                cursor: cursor,
                runLength: runLength,
                spec: spec,
                hasOpenSingle: &hasOpenSingle
            ) {
                return closeStart
            }
            cursor += runLength
        }
        return nil
    }

    /// 判断当前连续样式标记片段是否可合法闭合外层样式或更新内嵌单标记配对状态。
    private static func matchClosingRun(
        in chars: [Character],
        contentStart: Int,
        cursor: Int,
        runLength: Int,
        spec: DelimiterSpec,
        hasOpenSingle: inout Bool
    ) -> Int? {
        let runEnd = cursor + runLength
        if spec.width == CoreConstants.markdownSingleDelimiterWidth {
            guard runLength % CoreConstants.markdownDoubleDelimiterWidth == CoreConstants.markdownSingleDelimiterWidth,
                  cursor > contentStart,
                  !chars[cursor - 1].isWhitespace else { return nil }
            let closeStart = runEnd - CoreConstants.markdownSingleDelimiterWidth
            return isValidClose(in: chars, contentStart: contentStart, closeStart: closeStart, runEnd: runEnd, spec: spec) ? closeStart : nil
        }
        if runLength == CoreConstants.markdownSingleDelimiterWidth {
            if spec.nestsSingleMarker {
                updateNestedSingleMarkerState(in: chars, contentStart: contentStart, cursor: cursor, spec: spec, hasOpenSingle: &hasOpenSingle)
            }
            return nil
        }
        guard cursor > contentStart, !chars[cursor - 1].isWhitespace else { return nil }
        let closeStart = resolveCloseStart(cursor: cursor, runLength: runLength, spec: spec, hasOpenSingle: hasOpenSingle)
        return isValidClose(in: chars, contentStart: contentStart, closeStart: closeStart, runEnd: runEnd, spec: spec) ? closeStart : nil
    }

    /// 在双字符样式扫描期间跟踪内部同符号单字符斜体的开闭状态。
    private static func updateNestedSingleMarkerState(
        in chars: [Character],
        contentStart: Int,
        cursor: Int,
        spec: DelimiterSpec,
        hasOpenSingle: inout Bool
    ) {
        if !hasOpenSingle {
            let canOpenAfter = cursor + 1 < chars.count && !chars[cursor + 1].isWhitespace
            let canOpenBefore = !spec.wordBounded || cursor == contentStart || !isASCIIWordCharacter(chars[cursor - 1])
            if canOpenAfter, canOpenBefore { hasOpenSingle = true }
            return
        }
        let canCloseBefore = cursor > contentStart && !chars[cursor - 1].isWhitespace
        let canCloseAfter = !spec.wordBounded || cursor + 1 == chars.count || !isASCIIWordCharacter(chars[cursor + 1])
        if canCloseBefore, canCloseAfter { hasOpenSingle = false }
    }

    /// 在存在未闭合内层斜体的三连收尾标记处对齐外层双字符闭合起点。
    private static func resolveCloseStart(
        cursor: Int,
        runLength: Int,
        spec: DelimiterSpec,
        hasOpenSingle: Bool
    ) -> Int {
        guard spec.nestsSingleMarker, hasOpenSingle, runLength >= CoreConstants.markdownTripleDelimiterWidth else { return cursor }
        return cursor + CoreConstants.markdownSingleDelimiterWidth
    }

    /// 校验候选闭合标记是否满足非空内容、非前导空白与单词边界条件。
    private static func isValidClose(
        in chars: [Character],
        contentStart: Int,
        closeStart: Int,
        runEnd: Int,
        spec: DelimiterSpec
    ) -> Bool {
        guard closeStart > contentStart, !chars[closeStart - 1].isWhitespace else { return false }
        guard spec.wordBounded else { return true }
        return runEnd == chars.count || !isASCIIWordCharacter(chars[runEnd])
    }

    /// 在扫描闭合标记时跳过反斜杠转义序列或完整行内代码片段。
    private static func skipNonDelimiterToken(_ state: inout InlineScanState, at cursor: Int) -> Int? {
        let chars = state.chars
        if chars[cursor] == CoreConstants.markdownEscapeChar, cursor + 1 < chars.count {
            return cursor + CoreConstants.markdownEscapeSequenceLength
        }
        guard chars[cursor] == CoreConstants.markdownBacktickChar else { return nil }
        if let code = matchInlineCode(&state, from: cursor) { return code.nextIndex }
        return cursor + countRun(in: chars, from: cursor, char: CoreConstants.markdownBacktickChar)
    }

    /// 判断当前位置是否为双字符粗体或删除线起始标记。
    private static func isDoubleDelimiterStart(in chars: [Character], at index: Int) -> Bool {
        guard index + 1 < chars.count, chars[index] == chars[index + 1] else { return false }
        return isDelimiterMarker(chars[index])
    }

    /// 判断给定字符是否属于行内强调或删除线样式标记符号。
    private static func isDelimiterMarker(_ char: Character) -> Bool {
        char == CoreConstants.markdownItalicStarChar
            || char == CoreConstants.markdownItalicUnderscoreChar
            || char == CoreConstants.markdownTildeChar
    }

    /// 判断指定位置是否连续匹配目标行内样式规则所需宽度的标记符号。
    private static func matchesDelimiterRun(in chars: [Character], at start: Int, spec: DelimiterSpec) -> Bool {
        if spec.width == CoreConstants.markdownSingleDelimiterWidth {
            return chars[start] == spec.marker
        }
        return chars[start] == spec.marker && chars[start + 1] == spec.marker
    }

    /// 判断给定字符是否为用于保护标识符词边界的 ASCII 字母或数字。
    static func isASCIIWordCharacter(_ char: Character) -> Bool {
        char.isASCII && (char.isLetter || char.isNumber)
    }
}
