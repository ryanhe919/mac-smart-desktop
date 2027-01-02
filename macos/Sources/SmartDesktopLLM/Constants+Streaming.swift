// 扩展 LLMConstants 收口七类模型接口流式协议端点、思考标签、事件键名与节流推送常量。
import Foundation

/// 扩展 LLMConstants 定义多格式流式 HTTP、CLI 思考解析与对话步进轨迹所需的统一常量。
public extension LLMConstants {
    static let providerNameLocalOpenAIResponses: String = "本地模型 (OpenAI Responses)" // 本地 OpenAI Responses 通道展示名称
    static let providerNameLocalAnthropic: String = "本地模型 (Anthropic 兼容)" // 本地 Anthropic 兼容通道展示名称
    static let openAIResponsesPath: String = "/v1/responses" // OpenAI Responses API 标准完整路径
    static let openAIResponsesSubpath: String = "/responses" // 已含版本前缀时的 OpenAI Responses 子路径
    static let anthropicMessagesPath: String = "/v1/messages" // Anthropic Messages API 标准完整路径
    static let anthropicMessagesSubpath: String = "/messages" // 已含版本前缀时的 Anthropic Messages 子路径
    static let headerAnthropicVersion: String = "anthropic-version" // Anthropic Messages 接口版本请求头键名
    static let anthropicAPIVersion: String = "2023-06-01" // Anthropic Messages 接口标准版本号值
    static let anthropicDefaultMaxTokens: Int = 4096 // Anthropic Messages 请求默认最大输出令牌上限
    static let anthropicCodeGenMaxTokens: Int = 16_384 // Anthropic Messages 代码生成任务最大输出令牌上限

    /// 按任务类型返回 Anthropic Messages 兼容请求对应的最大输出令牌上限。
    static func anthropicMaxTokens(for taskKind: LLMTaskKind) -> Int {
        switch taskKind {
        case .widgetSandboxCodeGen, .rustPluginCodeGen:
            anthropicCodeGenMaxTokens
        case .contextSummarize, .layoutPlan, .widgetSchemaGen, .visualReview, .agentStep, .wallpaperImageGen:
            anthropicDefaultMaxTokens
        }
    }

    static let anthropicContentTypeText: String = "text" // Anthropic 消息文本内容块类型标识
    static let anthropicContentTypeImage: String = "image" // Anthropic 消息图像内容块类型标识
    static let anthropicImageSourceBase64: String = "base64" // Anthropic 图像内联 Base64 来源类型标识
    static let openAIResponsesInputTextType: String = "input_text" // OpenAI Responses 输入文本内容块类型标识
    static let openAIResponsesInputImageType: String = "input_image" // OpenAI Responses 输入图像内容块类型标识
    static let geminiStreamGenerateSuffix: String = ":streamGenerateContent?alt=sse" // Gemini SSE 流式生成端点后缀
    static let httpStatusBadRequest: Int = 400 // HTTP 请求参数错误状态码
    static let httpStatusNotFound: Int = 404 // HTTP 端点未找到状态码
    static let headerAccept: String = "Accept" // HTTP 期望响应媒体类型请求头键名
    static let contentTypeEventStream: String = "text/event-stream" // SSE 服务端推送事件流媒体类型值
    static let sseDataPrefix: String = "data:" // SSE 数据帧前缀标记
    static let sseEventPrefix: String = "event:" // SSE 事件名帧前缀标记
    static let sseDoneMarker: String = "[DONE]" // OpenAI 兼容 SSE 流式结束哨兵标记
    static let httpNewlineByte: UInt8 = 0x0A // HTTP 流式响应行切分使用的 LF 换行符字节
    static let httpCarriageReturnByte: UInt8 = 0x0D // HTTP 流式响应行尾剥离使用的 CR 回车符字节

    static let agyFormatStreamJSON: String = "stream-json" // Antigravity CLI 逐行流式 JSONL 输出格式值
    static let agyStreamUnsupportedNeedles: [String] = [
        "stream-json",
        "invalid value",
        "unexpected argument",
        "unknown option",
        "unrecognized",
    ] // 旧版 Antigravity CLI 不支持 stream-json 时的报错特征片段表
    static let codexFlagReasoningSummary: String = "--reasoning-summary" // Codex CLI 启用推理摘要事件参数名
    static let codexReasoningSummaryAuto: String = "auto" // Codex CLI 推理摘要自动档位参数值
    static let codexUnsupportedFlagNeedles: [String] = [
        "unexpected argument",
        "unknown option",
        "unrecognized option",
        "unknown flag",
        "invalid option",
    ] // 旧版 Codex CLI 拒绝扩展参数的报错特征片段表

    static let thinkTagPairs: [(open: String, close: String)] = [
        ("<think>", "</think>"),
        ("<thought>", "</thought>"),
        ("<reasoning>", "</reasoning>"),
    ] // 兼容本地与云端模型内联输出思考内容的三组起止标签对
    static let thinkTagOpenChar: Character = "<" // 内联思考标签起始尖括号字符

    static let streamKeyType: String = "type" // 流式 JSON 事件或内容块的类型键名
    static let streamKeyEvent: String = "event" // Antigravity stream-json 顶层事件名键名
    static let agyPayloadKeyStepUpdate: String = "step_update" // Antigravity step_update 事件内嵌载荷对象键名
    static let agyPayloadKeyResult: String = "result" // Antigravity result 事件内嵌终态封包键名
    static let agyIgnoredActivityStepTypes: Set<String> = [
        "user_input",
        "finish",
        "init",
        "agent_response",
    ] // Antigravity step_update 中不作为工具活动推送的非工具步骤类型集合
    static let streamKeyMessage: String = "message" // Ollama 与 OpenAI 非流式响应消息体键名
    static let streamKeyThinking: String = "thinking" // Ollama、Anthropic 与自定义方言思考字段键名
    static let streamKeyThought: String = "thought" // Gemini 与 CLI 思考标志或思考文本键名
    static let streamKeyContent: String = "content" // 通用消息正文或内容分片键名
    static let streamKeyResponse: String = "response" // Ollama 生成接口与 Antigravity 封包响应正文键名
    static let streamKeyChoices: String = "choices" // OpenAI Chat Completions 候选结果数组键名
    static let streamKeyDelta: String = "delta" // SSE 增量载荷对象或增量字符串键名
    static let streamKeyText: String = "text" // 通用文本内容分片键名
    static let streamKeySummary: String = "summary" // 推理摘要数组或字符串键名
    static let streamKeyOutput: String = "output" // OpenAI Responses 非流式输出项数组键名
    static let streamKeyOutputText: String = "output_text" // OpenAI Responses 顶层或块级输出正文键名
    static let streamKeyItem: String = "item" // Responses 与 Codex 事件中内嵌条目对象键名
    static let streamKeyId: String = "id" // Codex 流式条目去重使用的唯一标识键名
    static let streamKeyContentBlock: String = "content_block" // Anthropic content_block_start 内嵌块键名
    static let streamKeyCandidates: String = "candidates" // Gemini 候选响应数组键名
    static let streamKeyParts: String = "parts" // Gemini 候选内容分片数组键名
    static let streamKeyStatus: String = "status" // Antigravity 响应封包执行状态键名
    static let streamKeyStructuredOutput: String = "structured_output" // Antigravity 结构化结果键名
    static let streamKeyError: String = "error" // Antigravity 封包错误信息键名
    static let streamKeyStepType: String = "step_type" // Antigravity step_update 步骤类型键名
    static let streamKeyToolName: String = "tool_name" // Antigravity step_update 工具名称键名
    static let streamKeyTool: String = "tool" // CLI 流式事件工具名称备用键名
    static let streamKeyCommand: String = "command" // Codex 命令执行活动描述键名
    static let streamKeyName: String = "name" // Codex MCP 工具调用活动名称键名
    static let streamKeyQuery: String = "query" // Codex 网页检索活动查询词键名
    static let streamKeyTextDelta: String = "text_delta" // Antigravity 与 Anthropic 增量文本键名
    static let streamKeyThinkingDelta: String = "thinking_delta" // 思考增量事件类型或字段键名
    static let streamKeyReasoningDetails: String = "reasoning_details" // OpenRouter 等端点推理详情数组键名
    static let openAIReasoningTextKeys: [String] = [
        "reasoning_content",
        "reasoning",
        "thinking",
        "reasoning_text",
    ] // OpenAI Chat Completions 兼容端点按优先顺序读取的推理文本字段键表
    static let agyThinkingFieldKeys: [String] = [
        "thinking_delta",
        "thinking",
        "thought",
        "reasoning_delta",
        "reasoning",
    ] // Antigravity stream-json 步骤更新事件中提取思考文本的字段键表
    static let agyEventStepUpdate: String = "step_update" // Antigravity 步骤更新事件名
    static let agyEventAgentResponse: String = "agent_response" // Antigravity 助手正文增量事件名
    static let agyEventResult: String = "result" // Antigravity 终态结果事件名
    static let agyTextDeltaKeys: [String] = ["text_delta", "delta", "text", "content"] // Antigravity 增量文本候选键表
    static let agyThinkingStepTypes: Set<String> = ["thinking", "reasoning", "thought"] // Antigravity 思考步骤类型集合
    static let responsesEventReasoningSummaryDelta: String = "response.reasoning_summary_text.delta" // Responses 推理摘要增量事件名
    static let responsesEventReasoningTextDelta: String = "response.reasoning_text.delta" // Responses 推理正文增量事件名
    static let responsesEventOutputTextDelta: String = "response.output_text.delta" // Responses 输出正文增量事件名
    static let responsesEventOutputItemAdded: String = "response.output_item.added" // Responses 输出项新增事件名
    static let responsesEventOutputItemDone: String = "response.output_item.done" // Responses 输出项完成事件名
    static let responsesEventCompleted: String = "response.completed" // Responses 终态完成事件名
    static let responsesItemTypeReasoning: String = "reasoning" // Responses 与 Codex 推理条目类型值
    static let responsesItemTypeMessage: String = "message" // Responses 与 Codex 消息条目类型值
    static let anthropicEventContentBlockStart: String = "content_block_start" // Anthropic 内容块开始事件名
    static let anthropicEventContentBlockDelta: String = "content_block_delta" // Anthropic 内容块增量事件名
    static let codexEventItemStarted: String = "item.started" // Codex 条目开始事件名
    static let codexItemEvents: Set<String> = ["item.started", "item.updated", "item.completed"] // Codex 条目生命周期事件集合
    static let codexReasoningDeltaEvents: Set<String> = [
        "response.reasoning_summary_text.delta",
        "response.reasoning_text.delta",
        "reasoning.delta",
    ] // Codex 推理增量事件集合
    static let codexToolActivityTypes: Set<String> = [
        "command_execution",
        "mcp_tool_call",
        "web_search",
    ] // Codex 工具活动条目类型集合
    static let codexAgentMessageType: String = "agent_message" // Codex 助手最终消息条目类型值

    static let thinkingStreamThrottleIntervalMs: Int64 = 80 // 对话思考流增量合批推送的最小节流毫秒间隔
    static let thinkingStreamFlushCharThreshold: Int = 160 // 思考流缓冲达到该字符数时立即冲刷推送的阈值
    static let thinkingStreamRedactionTailHoldbackChars: Int = 64 // 思考流脱敏为防跨分片截断敏感令牌保留的尾部最大字符数
    static let thinkingStreamMaxBufferChars: Int = 32_768 // 底层流式思考解析器与协调器单步内存累积思考文本的最大字符上限
    static let thinkingStreamSecretIntroducers: Set<String> = [
        "bearer",
        "password",
        "passwd",
        "pwd",
        "secret",
        "client_secret",
        "client-secret",
        "private_key",
        "private-key",
        "api_key",
        "api-key",
        "apikey",
        "access_token",
        "access-token",
        "auth_token",
        "auth-token",
        "refresh_token",
        "refresh-token",
        "token",
    ] // 思考流跨分片脱敏时需连同后缀空白一并暂留的敏感键值引导词集合
    static let thinkingStreamIntroducerSeparators: Set<Character> = [":", "="] // 敏感键值引导词与值之间可出现的分隔字符集合
    static let agentThinkingStreamMessage: String = "正在深度思考与推理…" // 推送流式思考增量时附带的简短状态文案
    static let agentQuickConfirmStepTitle: String = "按确认执行已锁定组件操作" // 快速确认路径记录的执行步骤标题
    static let agentDefaultStepTitleFormat: String = "步骤 %d" // 缺少模型摘要时使用的默认步骤标题模板
    static let agentToolActivityPrefix: String = "正在执行：" // CLI 工具活动实时提示的中文前缀文案
}
