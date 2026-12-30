// 扩展 LLMTestConstants 收口简报新鲜度、工作区上下文注入与局部重排工具测试常量。
import Foundation

/// 扩展大模型测试常量以覆盖简报保鲜窗口、Agent 上下文注入与锚点安全局部重排场景。
extension LLMTestConstants {
    static let briefFreshClockSeconds: TimeInterval = 1_798_516_860.0 // 晚于 auditTimestampMs 一分钟的确定性简报测试时钟秒数
    static let briefClockStepZeroSeconds: TimeInterval = 0.0 // 保持简报确定性测试时钟恒定的零步进秒数
    static let briefStaleProjectAgeMs: Int64 = 345_600_000 // 超过 72 小时新鲜窗口的四天沉睡项目年龄毫秒数
    static let briefStaleInboxAgeMs: Int64 = 172_800_000 // 超过 24 小时新鲜窗口的两天过期收件年龄毫秒数
    static let briefFreshProjectAgeMs: Int64 = 7_200_000 // 处于 72 小时窗口内的两小时活跃项目年龄毫秒数
    static let briefFreshInboxAgeMs: Int64 = 1_800_000 // 处于 24 小时窗口内的三十分钟新鲜收件年龄毫秒数
    static let briefWorkContextText: String = "编码中（Xcode · 已专注 18 分钟）" // 简报与对话助手注入的模拟工作态文本
    static let briefExpectedDateTimePrefix: String = "Current time: 2026-12-29" // 简报提示词预期的当前日期时间前缀
    static let briefExpectedRelativeHoursLabel: String = "age=2小时前" // 两小时前活跃项目预期的中文相对年龄标记
    static let briefExpectedRelativeMinutesLabel: String = "age=30分钟前" // 三十分钟前新鲜收件预期的中文相对年龄标记
    static let briefStaleProjectId: String = "proj-stale-dormant" // 超过 72 小时无端口终端的沉睡项目标识
    static let briefStaleProjectName: String = "LegacyArchive" // 超过 72 小时无端口终端的沉睡项目名称
    static let briefStaleProjectRoot: String = "/Users/alice/Projects/LegacyArchive" // 沉睡项目根目录样本
    static let briefStaleInboxId: String = "inbox-stale-old" // 超过 24 小时的老收件条目标识
    static let briefStaleInboxName: String = "old-spec.pdf" // 超过 24 小时的老收件文件名
    static let briefStaleInboxPath: String = "/Users/alice/Downloads/old-spec.pdf" // 超过 24 小时的老收件路径

    static let agentContextWorkMode: String = "终端操作（iTerm2 · 已专注 12 分钟）" // 注入对话 Agent 概览的模拟工作态文案
    static let agentContextBriefSummary: String = "聚焦 SmartDesktop，运行 Vite :5173。" // 注入对话 Agent 概览的简报摘要样本
    static let agentContextProjectId: String = "proj-agent-active" // 注入对话 Agent 概览的新鲜活跃项目标识
    static let agentContextProjectName: String = "SmartDesktop" // 注入对话 Agent 概览的新鲜活跃项目名
    static let agentContextProjectRoot: String = "/Users/alice/Projects/SmartDesktop" // 注入对话 Agent 概览的含主目录项目路径
    static let agentContextPortNumber: Int = 5173 // 注入对话 Agent 概览的活跃开发端口号
    static let agentContextInboxName: String = "today-capture.png" // 注入对话 Agent 概览的 24 小时内收件文件名
    static let agentContextInboxPath: String = "/Users/alice/Desktop/today-capture.png" // 注入对话 Agent 概览的 24 小时内收件路径

    static let reflowConflictCallId: String = "c-reflow-conflict" // 验证撞锁定锚点诚实报错的工具调用标识
    static let reflowNudgeCallId: String = "c-reflow-nudge" // 验证自动轻推未锁定邻居的工具调用标识
    static let reflowDesignCallId: String = "c-reflow-design" // 验证首选网格无驱逐落位的工具调用标识
    static let reflowBeautifyPrompt: String = "优化项目卡片排版并加大高度" // 触发 beautify_or_edit_widget 尺寸碰撞的提示词
    static let reflowDesignPrompt: String = "新建一个轻量番茄钟便签" // 触发 design_widget 首选网格落位的提示词
    static let reflowLockedConflictMarker: String = "PARTIAL_RESIZE_CONFLICT" // 美化改尺寸撞锁定组件时的诚实观测标记
    static let promptExpectedGridToken: String = "grid=4x3" // 单组件微调提示词应包含的真实网格宽高标记
}
