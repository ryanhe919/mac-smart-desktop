// 提供受最大字符上限约束的流式思考文本增量缓冲结构。
import Foundation

/// 在 CLI 流式解析器、HTTP 流式汇聚器与对话思考协调器之间共享的受限思考文本缓冲。
struct BoundedThinkingBuffer: Sendable {
    private let maxChars: Int
    private(set) var text: String = ""

    /// 使用允许保留的最大字符容量初始化受限流式思考缓冲。
    init(maxChars: Int = LLMConstants.thinkingStreamMaxBufferChars) {
        self.maxChars = maxChars
    }

    /// 返回当前思考缓冲文本是否为空。
    var isEmpty: Bool {
        text.isEmpty
    }

    /// 按剩余容量截断追加单段思考增量以防止超长推理耗尽内存。
    mutating func append(_ chunk: String) {
        let remaining = maxChars - text.count
        guard remaining > 0 else {
            return
        }
        text.append(contentsOf: chunk.prefix(remaining))
    }
}
