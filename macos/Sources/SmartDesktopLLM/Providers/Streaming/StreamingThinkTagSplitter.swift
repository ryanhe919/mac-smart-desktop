// 实现跨分片增量分离 <think>/<thought>/<reasoning> 思考标签与纯净正文的状态机解析器。
import Foundation

/// 封装一次增量或整段分离得到的思考文本片段与纯净正文片段。
public struct ThinkSplitResult: Sendable, Equatable {
    public let thinking: String
    public let content: String

    /// 使用思考文本与净正文文本初始化标签分离结果。
    public init(thinking: String, content: String) {
        self.thinking = thinking
        self.content = content
    }
}

/// 跨任意 chunk 边界增量剥离不区分大小写思考标签并保持正文纯净的流式状态机。
public struct StreamingThinkTagSplitter: Sendable {
    private var pending: String = ""
    private var activeCloseTag: String?

    /// 初始化处于正文态的流式思考标签分离器。
    public init() {}

    /// 一次性将完整文本分离为思考内容与剥离标签后的纯净正文。
    public static func split(_ text: String) -> ThinkSplitResult {
        var splitter = StreamingThinkTagSplitter()
        let first = splitter.ingest(text)
        let tail = splitter.finish()
        return ThinkSplitResult(
            thinking: first.thinking + tail.thinking,
            content: first.content + tail.content
        )
    }

    /// 增量消费一段流式文本并立即产出已确定归属的思考片段与净正文片段。
    public mutating func ingest(_ chunk: String) -> ThinkSplitResult {
        guard !chunk.isEmpty else {
            return ThinkSplitResult(thinking: "", content: "")
        }
        pending.append(chunk)
        var thinkingOut = ""
        var contentOut = ""
        while !pending.isEmpty {
            if let closeTag = activeCloseTag {
                if !consumeInsideThinkBlock(closeTag: closeTag, thinkingOut: &thinkingOut) {
                    break
                }
            } else {
                if !consumeOutsideThinkBlock(contentOut: &contentOut) {
                    break
                }
            }
        }
        return ThinkSplitResult(thinking: thinkingOut, content: contentOut)
    }

    /// 在流结束时冲刷缓冲中残留的非完整标签文本并复位内部状态。
    public mutating func finish() -> ThinkSplitResult {
        guard !pending.isEmpty else {
            return ThinkSplitResult(thinking: "", content: "")
        }
        let remaining = pending
        pending = ""
        if activeCloseTag != nil {
            activeCloseTag = nil
            return ThinkSplitResult(thinking: remaining, content: "")
        }
        return ThinkSplitResult(thinking: "", content: remaining)
    }

    /// 在正文态扫描最早出现的任意思考开始标签或保留尾部可能的不完整标签前缀。
    private mutating func consumeOutsideThinkBlock(contentOut: inout String) -> Bool {
        if let match = findEarliestOpenTag(in: pending) {
            contentOut.append(contentsOf: pending[..<match.range.lowerBound])
            pending.removeSubrange(..<match.range.upperBound)
            activeCloseTag = match.closeTag
            return true
        }
        let keepCount = trailingPartialPrefixLength(in: pending, candidates: LLMConstants.thinkTagPairs.map(\.open))
        let safeEnd = pending.index(pending.endIndex, offsetBy: -keepCount)
        if safeEnd > pending.startIndex {
            contentOut.append(contentsOf: pending[..<safeEnd])
            pending.removeSubrange(..<safeEnd)
        }
        return false
    }

    /// 在思考态扫描对应的结束标签或保留尾部可能的不完整结束标签前缀。
    private mutating func consumeInsideThinkBlock(closeTag: String, thinkingOut: inout String) -> Bool {
        if let range = pending.range(of: closeTag, options: .caseInsensitive) {
            thinkingOut.append(contentsOf: pending[..<range.lowerBound])
            pending.removeSubrange(..<range.upperBound)
            activeCloseTag = nil
            return true
        }
        let keepCount = trailingPartialPrefixLength(in: pending, candidates: [closeTag])
        let safeEnd = pending.index(pending.endIndex, offsetBy: -keepCount)
        if safeEnd > pending.startIndex {
            thinkingOut.append(contentsOf: pending[..<safeEnd])
            pending.removeSubrange(..<safeEnd)
        }
        return false
    }

    /// 在缓冲文本中查找最先出现的不区分大小写思考起始标签及其配对结束标签。
    private func findEarliestOpenTag(in text: String) -> (range: Range<String.Index>, closeTag: String)? {
        var best: (range: Range<String.Index>, closeTag: String)?
        for pair in LLMConstants.thinkTagPairs {
            guard let found = text.range(of: pair.open, options: .caseInsensitive) else {
                continue
            }
            if let current = best, found.lowerBound >= current.range.lowerBound {
                continue
            }
            best = (found, pair.close)
        }
        return best
    }

    /// 计算文本尾部与候选标签前缀重合的最大字符长度以便跨分片拼接。
    private func trailingPartialPrefixLength(in text: String, candidates: [String]) -> Int {
        guard let lastOpen = text.lastIndex(of: LLMConstants.thinkTagOpenChar) else {
            return 0
        }
        let tailLength = text.distance(from: lastOpen, to: text.endIndex)
        let tailSlice = text[lastOpen...]
        for candidate in candidates where candidate.count > tailLength {
            if candidate.prefix(tailLength).caseInsensitiveCompare(tailSlice) == .orderedSame {
                return tailLength
            }
        }
        return 0
    }
}
