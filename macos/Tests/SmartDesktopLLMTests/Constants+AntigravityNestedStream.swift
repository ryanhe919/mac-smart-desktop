// 扩展 LLMTestConstants 收口 agy 1.6.7 嵌套 stream-json 与旧版扁平格式解析测试常量。
import Foundation

/// 扩展大模型测试常量以管理 agy 1.6.7 嵌套流式事件、思考增量、真实工具调用与旧版扁平夹具。
extension LLMTestConstants {
    static let agy167ExpectedOKJSON: String = "{\"ok\":true}" // agy 1.6.7 嵌套流式与提取器预期解码出的结构化 JSON
    static let agy167ContentChunkA: String = "{\"ok\":" // agy 1.6.7 agent_response 首段正文增量夹具
    static let agy167ContentChunkB: String = "true}" // agy 1.6.7 agent_response 尾段正文增量夹具
    static let agy167NestedThinkingText: String = "Inspecting local workspace files first" // agy 1.6.7 嵌套思考增量夹具文本
    static let agy167ToolNameReadFile: String = "read_file" // agy 1.6.7 嵌套真实工具调用名称夹具
    static let agy167ExpectedToolActivity: String = "正在执行：read_file" // 预期派发的真实工具活动提示文案
    static let agyLegacyThinkingText: String = "Legacy flat reasoning chunk" // 旧版扁平 step_update 思考增量夹具文本
    static let agyLegacyToolName: String = "inspect_desktop" // 旧版扁平 step_update 工具名称夹具
    static let agyLegacyExpectedToolActivity: String = "正在执行：inspect_desktop" // 旧版扁平格式预期派发的工具活动提示文案

    static let agy167NestedStreamNDJSON: String = """
    {"event":"init","session_id":"sess-agy-167"}
    {"event":"step_update","step_update":{"step_type":"user_input","text":"Return ok json"}}
    {"event":"step_update","step_update":{"step_type":"agent_response","text_delta":"{\\"ok\\":"}}
    {"event":"step_update","step_update":{"step_type":"agent_response","text_delta":"true}"}}
    {"event":"step_update","step_update":{"step_type":"finish"}}
    {"event":"result","result":{"status":"SUCCESS","structured_output":{"ok":true}}}
    """ // 实测 agy 1.6.7 --output-format stream-json 嵌套 event/step_update/result 完整 NDJSON 夹具

    static let agy167ThinkingAndToolNDJSON: String = """
    {"event":"init","session_id":"sess-agy-tool"}
    {"event":"step_update","step_update":{"step_type":"thinking","thinking_delta":"Inspecting local workspace files first"}}
    {"event":"step_update","step_update":{"step_type":"tool_call","tool_name":"read_file"}}
    {"event":"step_update","step_update":{"step_type":"agent_response","text_delta":"{\\"ok\\":true}"}}
    {"event":"step_update","step_update":{"step_type":"finish"}}
    {"event":"result","result":{"status":"SUCCESS","structured_output":{"ok":true}}}
    """ // 实测 agy 1.6.7 嵌套思考增量与真实 read_file 工具调用混合 NDJSON 夹具

    static let agyLegacyFlatNDJSON: String = """
    {"type":"step_update","step_type":"thinking","thinking_delta":"Legacy flat reasoning chunk"}
    {"type":"step_update","step_type":"tool_call","tool_name":"inspect_desktop"}
    {"type":"agent_response","text_delta":"{\\"ok\\":true}"}
    {"type":"result","status":"SUCCESS","structured_output":{"ok":true}}
    """ // 旧版扁平 type/step_update/result 兼容格式 NDJSON 夹具
}
