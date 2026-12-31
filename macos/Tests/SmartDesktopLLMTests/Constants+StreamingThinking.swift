// 扩展 LLMTestConstants 收口七类模型接口流式思考解析与对话步进轨迹测试使用的统一常量。
import Foundation

/// 扩展大模型测试常量以管理流式思考标签、七类协议响应样本、CLI 事件流与隐私脱敏夹具。
extension LLMTestConstants {
    static let streamBaseOllamaURL: String = "http://127.0.0.1:11434" // Ollama 流式测试本地基础地址
    static let streamBaseOpenAIURL: String = "http://127.0.0.1:1234/v1" // OpenAI 兼容流式测试基础地址
    static let streamBaseAnthropicURL: String = "http://127.0.0.1:8088" // Anthropic 兼容流式测试基础地址
    static let streamBaseGeminiURL: String = "https://generativelanguage.googleapis.com/v1beta/models" // Gemini 测试基础地址
    static let streamModelOllama: String = "deepseek-r1:8b" // Ollama 流式思考测试模型标识
    static let streamModelOpenAI: String = "deepseek-reasoner" // OpenAI 兼容流式思考测试模型标识
    static let streamModelResponses: String = "o4-mini" // OpenAI Responses API 流式思考测试模型标识
    static let streamModelAnthropic: String = "claude-sonnet-4-5" // Anthropic Messages API 测试模型标识
    static let streamModelGemini: String = "gemini-2.5-flash" // Gemini 流式思考测试模型标识
    static let streamGeminiAPIKey: String = "AIzaSyTestStreamingKey1234567890" // Gemini 内存凭据库测试密钥
    static let streamSystemPrompt: String = "Return JSON only." // 流式测试统一系统提示词
    static let streamUserPrompt: String = "Analyze desktop layout." // 流式测试统一用户提示词
    static let streamExpectedJSON: String = "{\"ok\":true}" // 流式与非流式解析验证纯净正文的预期 JSON
    static let streamFixedNowMs: Int64 = 1_798_600_000_000 // 流式思考与轨迹耗时计算使用的基准毫秒时钟
    static let streamStepAdvanceMs: Int64 = 350 // 单步推进模拟执行耗时的毫秒增量

    static let splitterChunksMixed: [String] = [
        "前导",
        "<Th",
        "InK>第一段",
        "思考</TH",
        "INK>正文A<tho",
        "ught>第二段</thought><REA",
        "SONING>第三段",
        "</reasoning>正文B<think>未闭合尾巴",
    ] // 验证跨 chunk 任意切分三类大小写思考标签与未闭合尾部的输入分片序列
    static let splitterExpectedThinking: String = "第一段思考第二段第三段未闭合尾巴" // 标签分离器测试预期汇聚的全部思考文本
    static let splitterExpectedContent: String = "前导正文A正文B" // 标签分离器测试预期保留的纯净正文文本

    static let ollamaStreamNDJSON: String = """
    {"message":{"role":"assistant","thinking":"原生思考一","content":""},"done":false}
    {"message":{"role":"assistant","content":"<think>内联思考二</think>{\\"ok\\":"},"done":false}
    {"message":{"role":"assistant","content":"true}"},"done":true}
    """ // Ollama /api/chat 混合原生 message.thinking 与内联 think 标签的 NDJSON 流样本
    static let ollamaNonStreamJSON: String = """
    {"message":{"role":"assistant","thinking":"非流式思考","content":"<thought>补充思考</thought>{\\"ok\\":true}"},"done":true}
    """ // Ollama 非流式 JSON 兼容响应样本

    static let openAIChatStreamSSE: String = """
    data: {"choices":[{"delta":{"reasoning_content":"方言A"}}]}

    data: {"choices":[{"delta":{"reasoning":"方言B"}}]}

    data: {"choices":[{"delta":{"thinking":"方言C"}}]}

    data: {"choices":[{"delta":{"reasoning_text":"方言D"}}]}

    data: {"choices":[{"delta":{"reasoning_details":[{"summary":"方言E"}]}}]}

    data: {"choices":[{"delta":{"content":[{"type":"thinking","thinking":"分片思"},{"type":"text","text":"<think>标签思</think>{\\"ok\\":true}"}]}}]}

    data: [DONE]
    """ // OpenAI Chat Completions 覆盖五类推理方言、数组分片与内联标签的 SSE 流样本
    static let openAIChatNonStreamJSON: String = """
    {"choices":[{"message":{"reasoning_content":"静态推理","reasoning_details":[{"text":"明细推理"}],"content":"<reasoning>标签推理</reasoning>{\\"ok\\":true}"}}]}
    """ // OpenAI Chat Completions 非流式 JSON 兼容响应样本

    static let openAIResponsesStreamSSE: String = """
    event: response.reasoning_summary_text.delta
    data: {"type":"response.reasoning_summary_text.delta","delta":"摘要一段"}

    event: response.reasoning_text.delta
    data: {"type":"response.reasoning_text.delta","delta":"正文推理二段"}

    event: response.output_text.delta
    data: {"type":"response.output_text.delta","delta":"{\\"ok\\":true}"}

    event: response.output_item.done
    data: {"type":"response.output_item.done","item":{"type":"reasoning","summary":[{"text":"摘要一段"}]}}

    event: response.output_item.done
    data: {"type":"response.output_item.done","item":{"type":"message","content":[{"type":"output_text","text":"{\\"ok\\":true}"}]}}
    """ // OpenAI Responses API SSE 增量与 output_item.done 去重验证流样本
    static let openAIResponsesNonStreamJSON: String = """
    {"output":[{"type":"reasoning","summary":[{"text":"离线推理摘要"}]},{"type":"message","content":[{"type":"output_text","text":"{\\"ok\\":true}"}]}]}
    """ // OpenAI Responses API 非流式 output 数组响应样本

    static let anthropicStreamSSE: String = """
    event: content_block_start
    data: {"type":"content_block_start","content_block":{"type":"thinking","thinking":""}}

    event: content_block_delta
    data: {"type":"content_block_delta","delta":{"type":"thinking_delta","thinking":"克劳德思考中"}}

    event: content_block_delta
    data: {"type":"content_block_delta","delta":{"type":"text_delta","text":"{\\"ok\\":true}"}}
    """ // Anthropic Messages API SSE thinking_delta 与 text_delta 流样本
    static let anthropicNonStreamJSON: String = """
    {"content":[{"type":"thinking","thinking":"静态块思考"},{"type":"text","text":"{\\"ok\\":true}"}]}
    """ // Anthropic Messages API 非流式 content 块分离响应样本

    static let geminiStreamSSE: String = """
    data: {"candidates":[{"content":{"parts":[{"text":"思考不应污染正文","thought":true}]}}]}

    data: {"candidates":[{"content":{"parts":[{"text":"{\\"ok\\":","thought":false},{"text":"更多内部推理","thought":true},{"text":"true}"}]}}]}
    """ // Gemini streamGenerateContent SSE 严格分离 part.thought 与正文 JSON 的样本
    static let geminiBadRequestJSON: String = """
    {"error":{"code":400,"message":"Unknown name thinkingConfig"}}
    """ // Gemini 不支持 thinkingConfig 时返回的 HTTP 400 错误体样本

    static let cliFakeAgyPath: String = "/usr/local/bin/agy" // Antigravity CLI 流式测试桩二进制路径
    static let cliFakeCodexPath: String = "/usr/local/bin/codex" // Codex CLI 流式测试桩二进制路径
    static let agyStreamJSONL: String = """
    {"type":"step_update","step_type":"thinking","thinking_delta":"检查当前桌面布局"}
    {"type":"step_update","step_type":"tool_call","tool_name":"inspect_grid"}
    {"type":"agent_response","delta":"{\\"ok\\":true}"}
    {"type":"result","status":"SUCCESS","structured_output":{"ok":true}}
    """ // Antigravity CLI stream-json 思考、工具活动、正文与结果事件流样本
    static let agyLegacySingleLineJSON: String = """
    {"status":"SUCCESS","thinking":"旧版封包思考","structured_output":{"ok":true}}
    """ // Antigravity CLI 兼容旧版单行 json 封包样本
    static let agyUnsupportedStreamStderr: String = "error: invalid value 'stream-json' for '--output-format'" // 旧版 agy 拒绝 stream-json 的标准错误样本

    static let codexStreamJSONL: String = """
    {"type":"response.reasoning_summary_text.delta","delta":"先梳理目标"}
    {"type":"item.updated","item":{"id":"rs-1","type":"reasoning","text":"阶段一"}}
    {"type":"item.completed","item":{"id":"rs-1","type":"reasoning","text":"阶段一与阶段二"}}
    {"type":"item.completed","item":{"id":"rs-1","type":"reasoning","text":"阶段一与阶段二"}}
    {"type":"item.started","item":{"id":"cmd-1","type":"command_execution","command":"git status"}}
    {"type":"item.completed","item":{"id":"msg-1","type":"agent_message","text":"{\\"ok\\":true}"}}
    """ // Codex CLI --json 推理增量、条目去重、工具活动与 agent_message 兜底样本
    static let codexUnsupportedFlagStderr: String = "error: unexpected argument '--reasoning-summary' found" // 旧版 codex 拒绝 --reasoning-summary 参数的标准错误样本
    static let codexFallbackAgentMessageJSONL: String = """
    {"type":"item.completed","item":{"id":"msg-fallback","type":"agent_message","text":"{\\"ok\\":true}"}}
    """ // Codex 回退基础 --json 模式时输出的 agent_message 兜底样本

    static let secretLeakAPIKey: String = "AIzaSyLeakSecretToken98765432101234" // 验证思考流与日志强脱敏的模拟 API Key
    static let secretLeakOpenAIKey: String = "sk-proj-leaksecret1234567890abcd" // 验证思考流强脱敏的模拟 OpenAI Key
    static let secretLeakBlockedDomain: String = "vault.1password.com" // 验证思考流与工具活动强脱敏的黑名单域名
    static let secretLeakBlockedURL: String = "https://vault.1password.com/items/private" // 验证完整黑名单链接脱敏的样本链接
    static let secretLeakBearerToken: String = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9_secret" // 验证跨分片 Bearer 凭据脱敏的测试令牌
    static let secretLeakPasswordValue: String = "Sup3rS3cretP@ss99" // 验证跨分片 password 键值赋值脱敏的测试密码
    static let secretLeakHomeSuffix: String = "/Projects/SmartDesktop/private-key.env" // 拼接当前用户主目录验证路径跨分片脱敏的后缀路径
    static let crossChunkStepSizes: [Int] = [4, 7, 3, 6, 5, 8] // 跨分片隐私脱敏测试使用的 3 到 8 字符循环分片长度表
    static let crossChunkClockStepMs: Int64 = 120 // 确保每次跨分片投递越过 80ms 节流窗口的时钟推进步长
    static let overflowThinkingChunkCount: Int = 60 // 触发超过 5000 字符流式思考上限测试的投递分片数
    static let overflowThinkingChunkLength: Int = 100 // 思考流总长上限测试单片字符长度
    static let overflowThinkingUnitChar: String = "思" // 构造超长思考流分片使用的单字符单元
    static let errorDrainChunkCount: Int = 24 // 异常前连续派发以验证 cancelAndDrain 零残留的思考分片数
    static let errorDrainThinkingPrefix: String = "即将发生错误前的推理片段：" // 异常排空回归测试注入的思考增量前缀文案
    static let errorDrainInvalidDecisionJSON: String = "not-valid-decision-json" // 触发 stepCodec.decodeDecision 抛错的非法决策响应文本
    static let errorDrainSimulatedFailureMsg: String = "simulated upstream streaming failure" // 模拟 gateway.complete 抛错的诊断提示文案
    static let codexOutputFileThinkPayload: String = "<think>输出文件内联思考</think>{\"ok\":true}" // Codex 未流式输出时在 -o 文件中携带 think 标签的样本
    static let codexOutputFileExpectedThinking: String = "输出文件内联思考" // Codex -o 文件 think 标签剥离后预期补发的思考文本
    static let codexUnsupportedIsolationStderr: String = "error: unexpected argument '--ignore-user-config' found" // 旧版 codex 拒绝隔离参数的标准错误样本
    static let codexUnsupportedJSONStderr: String = "error: unexpected argument '--json' found" // 更旧版 codex 拒绝 --json 参数的标准错误样本
    static let responseFallbackThinkingPrefix: String = "非流式模型响应直出的深度思考：" // 验证 LLMResponse.thinking 回退通道的思考前缀样本
    static let responseFallbackReplyText: String = "已完成非流式思考汇总。" // 验证 LLMResponse.thinking 回退通道的最终回复文案
    static let traceNonReasoningSummary: String = "检查桌面已有组件并整理排布计划" // 非推理模型无原生思考流时补推的决策思考摘要样本
    static let traceNativeThinkingChunkA: String = "原生推理片段一：分析用户时钟组件需求，" // 推理模型首段流式思考样本
    static let traceNativeThinkingChunkB: String = "原生推理片段二：准备调用设计工具。" // 推理模型次段流式思考样本
    static let traceSandboxValidHTML: String = "<div class=\"sd-bento-tile\"><span class=\"sd-hero-value\">12:00</span></div>" // 触发长耗时设计工具子步骤日志的合法沙箱组件 HTML
}
