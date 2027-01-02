// 扩展 LLMTestConstants 收口 Phase 2 协作取消传播、延迟检查点、详情保留与 Anthropic/简报回归常量。
import Foundation

/// 扩展大模型测试常量以集中管理 DF-03 与 DF-05 回归验证夹具。
extension LLMTestConstants {
    static let phase2CancelRequestId: String = "req-p2-cancel-01" // 协作取消测试请求标识
    static let phase2CancelPrompt: String = "创建一个番茄专注倒计时沙箱小组件" // 触发沙箱组件生成取消测试的提示词
    static let phase2CancelLayoutPrompt: String = "重新排布整个桌面为 Bento 布局" // 触发布局设计取消测试的提示词
    static let phase2CancelRustPrompt: String = "创建一个读取本机温度的 Rust 插件小组件" // 触发 Rust 插件生成取消测试的提示词
    static let phase2CancelSleepNanos: UInt64 = 5_000_000_000 // 模拟长耗时模型调用挂起的纳秒等待上限
    static let phase2CheckpointSessionFail: String = "sess-p2-ckpt-fail" // Rust 插件失败零检查点测试会话标识
    static let phase2CheckpointSessionOk: String = "sess-p2-ckpt-ok" // Rust 插件成功单检查点测试会话标识
    static let phase2CheckpointTurnFail: String = "turn-p2-ckpt-fail" // Rust 插件失败零检查点测试轮次标识
    static let phase2CheckpointTurnOk: String = "turn-p2-ckpt-ok" // Rust 插件成功单检查点测试轮次标识
    static let phase2CheckpointCallId: String = "call-p2-rust-01" // Rust 插件设计工具调用标识
    static let phase2DetailWidgetId: String = "w-p2-detail-3900" // 3900 字符沙箱源码保留测试组件标识
    static let phase2DetailWidgetTitle: String = "Long Sandbox Detail" // 3900 字符沙箱源码保留测试组件标题
    static let phase2DetailTargetLength: Int = 3_900 // 非插件沙箱源码期望完整保留的目标字符数
    static let phase2DetailHTMLPrefix: String = "<div class=\"sd-widget-root\">" // 3900 字符沙箱 HTML 头部标签
    static let phase2DetailHTMLSuffix: String = "PHASE2_DETAIL_TAIL_MARKER</div>" // 3900 字符沙箱 HTML 尾部哨兵标记
    static let phase2DetailCallId: String = "call-p2-detail-01" // get_widget_detail 工具调用标识
    static let phase2AnthropicBaseURL: String = "http://127.0.0.1:11434" // Anthropic 兼容协议测试本地环回基地址
    static let phase2AnthropicModel: String = "claude-3-7-sonnet" // Anthropic 兼容协议测试模型名
    static let phase2AnthropicExpectedCodeGenTokens: Int = 16_384 // 代码生成任务期望发送的 Anthropic max_tokens 值
    static let phase2AnthropicExpectedLightTokens: Int = 4_096 // 轻量任务期望发送的 Anthropic max_tokens 值
    static let phase2AnthropicResponseJSON: String = #"{"content":[{"type":"text","text":"{\"ok\":true}"}]}"# // Anthropic 兼容接口模拟成功响应体
    static let phase2BriefClockMs: Int64 = 1_798_520_500_000 // 上下文简报前缀解析测试固定毫秒时钟
    static let phase2BriefProjectFreshOffsetMs: Int64 = 60_000 // 新鲜项目相对当前时钟的活跃偏移毫秒数
    static let phase2BriefProjectId: String = "proj-p2-brief" // 上下文简报前缀解析测试项目标识
    static let phase2BriefProjectName: String = "SmartDesktop" // 上下文简报前缀解析测试项目名称
    static let phase2BriefProjectPath: String = "/tmp/p2-brief-project" // 上下文简报前缀解析测试项目路径
    static let phase2BriefExpectedSummary: String = "正在推进 Phase 2 数据流加固与回归验证" // 预期从含散文前缀输出中解析出的简报摘要
    static let phase2BriefProseResponse: String = """
    Here is your workspace brief based on active signals:
    {"summary":"正在推进 Phase 2 数据流加固与回归验证","workstreams":[{"title":"数据流回归","detail":"补齐核心测试","projectId":"proj-p2-brief","filePath":null}]}
    Hope this summary helps your focus!
    """ // 含自然语言散文前后缀的大模型简报原始响应文本
}
