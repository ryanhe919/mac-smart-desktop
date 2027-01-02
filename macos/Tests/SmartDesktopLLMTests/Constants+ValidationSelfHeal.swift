// 扩展 LLMTestConstants 定义全量多违例校验反馈与 Agent 单步解码自愈测试常量。
import Foundation

/// 扩展大模型测试常量以收口草稿多违例校验反馈与对话 Agent 单步解码自愈测试夹具。
extension LLMTestConstants {
    static let selfHealInvalidPluginId: String = "BadPluginId" // 触发 pluginId 正则违例的非法大写标识夹具
    static let selfHealForeignTopic: String = "plugin.other-agent.status" // 触发命名空间越界与重复项校验的主题夹具
    static let selfHealOverlongNameLength: Int = 88 // 超出 80 字符上限的插件名称测试长度
    static let selfHealOverlongDescriptionLength: Int = 244 // 超出 240 字符上限的插件简介测试长度
    static let selfHealIntervalTooLow: Int = 100 // 低于 500ms 下限的越界采样间隔测试值
    static let selfHealIntervalTooHigh: Int = 9_999_999 // 高于 3_600_000ms 上限的越界采样间隔测试值
    static let selfHealOverlongPathLength: Int = 520 // 超出 512 字符上限的权限路径测试长度
    static let selfHealExtraPathCount: Int = 14 // 配合特殊违例路径使总数超过 16 条的附加路径数
    static let selfHealDuplicatePath: String = "/Users/alice/projects/shared" // 验证权限路径重复违例的共享路径夹具
    static let selfHealPathPrefix: String = "/Users/alice/p/" // 批量构造只读权限路径使用的公共前缀
    static let selfHealInvalidCommandName: String = "BadCmd" // 触发指令名格式违例的非法命令名夹具
    static let selfHealValidCommandName: String = "refresh" // 触发指令名重复违例的合法命令名夹具
    static let selfHealOverlongCommandLabelLength: Int = 85 // 超出 80 字符上限的指令标签测试长度
    static let selfHealOverlongCommandDescLength: Int = 246 // 超出 240 字符上限的指令说明测试长度
    static let selfHealFillCharD: String = "d" // 构造超长简介与说明夹具使用的填充字符 d
    static let selfHealFillCharL: String = "l" // 构造超长标签夹具使用的填充字符 l
    static let selfHealFillCharN: String = "n" // 构造超长名称夹具使用的填充字符 n
    static let selfHealFillCharP: String = "p" // 构造超长路径夹具使用的填充字符 p
    static let selfHealPromptGeneratePlugin: String = "做一个监控 GPU 温度与负载的 Rust 原生插件小组件" // 驱动 RustPluginGenerationService 审计自愈闭环的提示词

    static let selfHealMalformedStepJSON: String = "{not valid step json" // 触发单步解码 JSON 解析失败的畸形输出样本
    static let selfHealMissingLockedFieldReason: String =
        "Tool 'set_widget_lock' requires boolean 'locked'" // 缺失 locked 布尔参数时预期的字段级校验失败原因
    static let selfHealInvalidJSONReasonPrefix: String = "Invalid agent step JSON:" // 畸形 JSON 触发解码失败时预期的错误前缀
    static let selfHealStepValidationMarker: String = "[STEP_VALIDATION_ERROR]" // 注入模型观测区的单步校验失败结构化标记
    static let selfHealRecoveredReply: String = "已按校验反馈修正并完成桌面操作。" // 单步解码自愈成功后的预期回复文案
    static let selfHealMultiCycleReply: String = "连续自愈并清零失败计数后完成。" // 验证失败计数清零两轮自愈收敛后的预期回复文案
    static let selfHealUserMessage: String = "帮我检查并更新桌面小组件状态" // 驱动对话 Agent 单步自愈测试的用户消息
    static let selfHealUpstreamUnavailableReason: String = "upstream provider offline" // 验证非 llmInvalidOutput 错误直接透传的上游离线原因
    static let selfHealExpectedRetryCountPerCycle: Int = 2 // 单次连续自愈允许的最大重试次数预期值
    static let selfHealExpectedTotalCallsOnReset: Int = 6 // 两轮连续失败并清零后总计调用网关的预期次数
    static let selfHealExpectedTotalCallsOnExhaust: Int = 3 // 初次加两次重试全部失败超限时的预期网关调用总次数
    static let selfHealExpectedTotalCallsOnPassthrough: Int = 2 // 首步失败次步遇非解码错误直接透传时的预期调用次数
}
