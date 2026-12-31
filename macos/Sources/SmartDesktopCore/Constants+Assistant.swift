// 扩展 SmartDesktopCore 核心常量集合以收口对话式桌面助手协议边界上限常量。
import Foundation

/// 扩展 CoreConstants 定义对话式桌面助手 RPC 与事件字段的长度及数值边界常量。
public extension CoreConstants {
    static let assistantMaxSessionIdLength: Int = 128 // 对话会话与轮次标识最大允许字符长度
    static let assistantMaxMessageLength: Int = 1000 // 用户单轮对话消息最大允许字符长度
    static let assistantMaxCallIdLength: Int = 64 // 工具调用关联标识最大允许字符长度
    static let assistantMaxToolSummaryLength: Int = 200 // 单条工具调用摘要最大允许字符长度
    static let assistantMaxProgressMessageLength: Int = 200 // 助手实时进度提示文案最大字符长度
    static let assistantMaxPromptTextLength: Int = 240 // 锁定确认提示与撤销回复最大字符长度
    static let assistantMaxReplyLength: Int = 2000 // 助手最终中文回复最大允许字符长度
    static let assistantMaxWidgetTitleLength: Int = 80 // 锁定确认展示的单组件标题最大字符长度
    static let assistantMaxStepIndex: Int = 20 // 助手进度事件协议允许的最大步骤索引上限
    static let assistantMaxThinkingLength: Int = 4000 // 单条进度或步骤思考轨迹允许的最大脱敏字符长度
    static let assistantMaxStepDurationMs: Int = 600_000 // 单步执行轨迹记录允许的最大耗时毫秒上限
    static let assistantMaxStepLogs: Int = 20 // 单步执行轨迹允许记录的最大子步骤日志条数上限
    static let assistantMaxSteps: Int = 20 // 单轮对话响应允许返回的最大步骤轨迹条数上限
    static let assistantMinVisualScore: Int = 0 // 桌面与组件视觉评分闭区间下界
    static let assistantMaxVisualScore: Int = 100 // 桌面与组件视觉评分闭区间上界
    static let assistantMaxSuggestions: Int = 3 // 助手单轮回复附带的可点击创意建议最大条数
    static let assistantMaxSuggestionLabelLength: Int = 40 // 单条创意建议胶囊展示文案最大字符长度
    static let assistantMaxSuggestionPromptLength: Int = 300 // 单条创意建议点击发起指令的最大字符长度
    static let userMemoryMaxEntries: Int = 16 // 本地偏好记忆表 user_memories 允许保存的最大条数上限
    static let userMemoryMaxKeyLength: Int = 40 // 单条用户偏好记忆语义键名最大字符长度
    static let userMemoryMaxValueLength: Int = 160 // 单条用户偏好记忆脱敏值最大字符长度
}
