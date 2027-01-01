// 验证 AntigravityStreamParser 与 AntigravityCLIProvider 对 agy 1.6.7 嵌套 stream-json 与旧版扁平格式的解析兼容。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 线程安全分类收集 AntigravityStreamParser 派发全部三类流式事件的测试记录器。
private final class NestedStreamEventCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var thinkingChunks: [String] = []
    private var contentChunks: [String] = []
    private var toolActivities: [String] = []

    /// 按事件枚举分类追加单条流式事件。
    func record(_ event: LLMStreamEvent) {
        lock.withLock {
            switch event {
            case let .thinkingDelta(text):
                thinkingChunks.append(text)
            case let .contentDelta(text):
                contentChunks.append(text)
            case let .toolActivity(activity):
                toolActivities.append(activity)
            }
        }
    }

    /// 返回迄今收集的全部思考增量、正文增量与工具活动快照。
    func snapshot() -> (thinking: [String], content: [String], activities: [String]) {
        lock.withLock { (thinkingChunks, contentChunks, toolActivities) }
    }
}

/// 覆盖 agy 1.6.7 嵌套 stream-json 载荷解包、噪声步骤过滤、工具调用与旧版扁平格式兼容的测试套件。
@Suite
struct AntigravityNestedStreamParserTests {
    /// 验证真实 agy 1.6.7 嵌套 NDJSON 正确流式输出正文、解码 structured_output 且不误报伪工具活动。
    @Test
    func parsesRealAgy167NestedStreamAndExtractsNestedResult() throws {
        let collector = NestedStreamEventCollector()
        let parser = AntigravityStreamParser { collector.record($0) }
        for line in LLMTestConstants.agy167NestedStreamNDJSON.split(separator: "\n") {
            parser.ingestLine(String(line))
        }
        let parsed = try parser.finalize(fullStdout: LLMTestConstants.agy167NestedStreamNDJSON)
        let captured = collector.snapshot()
        let extracted = try AntigravityCLIProvider.extractStructuredContent(
            from: LLMTestConstants.agy167NestedStreamNDJSON
        )

        #expect(parsed.content == LLMTestConstants.agy167ExpectedOKJSON)
        #expect(captured.content == [LLMTestConstants.agy167ContentChunkA, LLMTestConstants.agy167ContentChunkB])
        #expect(captured.activities.isEmpty)
        #expect(extracted == LLMTestConstants.agy167ExpectedOKJSON)
    }

    /// 验证真实 agy 1.6.7 嵌套 step_update 同时携带 thinking_delta 与 tool_call 时正确派发思考与工具事件。
    @Test
    func parsesNestedThinkingDeltaAndRealToolCallActivity() throws {
        let collector = NestedStreamEventCollector()
        let parser = AntigravityStreamParser { collector.record($0) }
        for line in LLMTestConstants.agy167ThinkingAndToolNDJSON.split(separator: "\n") {
            parser.ingestLine(String(line))
        }
        let parsed = try parser.finalize(fullStdout: LLMTestConstants.agy167ThinkingAndToolNDJSON)
        let captured = collector.snapshot()
        let parsedThinking = parsed.thinking

        #expect(parsed.content == LLMTestConstants.agy167ExpectedOKJSON)
        #expect(captured.thinking == [LLMTestConstants.agy167NestedThinkingText])
        #expect(captured.activities == [LLMTestConstants.agy167ExpectedToolActivity])
        #expect(parsedThinking == LLMTestConstants.agy167NestedThinkingText)
    }

    /// 验证旧版扁平 type/step_update/result 格式在流式解析器与静态封包提取器中保持 100% 向后兼容。
    @Test
    func preservesBackwardCompatibilityWithLegacyFlatStreamFormat() throws {
        let collector = NestedStreamEventCollector()
        let parser = AntigravityStreamParser { collector.record($0) }
        for line in LLMTestConstants.agyLegacyFlatNDJSON.split(separator: "\n") {
            parser.ingestLine(String(line))
        }
        let parsed = try parser.finalize(fullStdout: LLMTestConstants.agyLegacyFlatNDJSON)
        let captured = collector.snapshot()
        let extracted = try AntigravityCLIProvider.extractStructuredContent(
            from: LLMTestConstants.agyLegacyFlatNDJSON
        )

        #expect(parsed.content == LLMTestConstants.agy167ExpectedOKJSON)
        #expect(captured.thinking == [LLMTestConstants.agyLegacyThinkingText])
        #expect(captured.activities == [LLMTestConstants.agyLegacyExpectedToolActivity])
        #expect(captured.content == [LLMTestConstants.agy167ExpectedOKJSON])
        #expect(extracted == LLMTestConstants.agy167ExpectedOKJSON)
    }
}
