// 扩展 CoreTestConstants 收口 Phase 2 单遍桥接编码、插件状态去重、热启动偏好与简报来源测试常量。
import Foundation

/// 扩展核心领域测试常量以集中管理 Phase 2 数据流与性能回归夹具值。
extension CoreTestConstants {
    static let phase2ReqId: String = "req-p2-typed-01" // 强类型 Bridge 响应与请求测试关联标识
    static let phase2EventTsMs: Int64 = 1_798_520_100_000 // 强类型 Bridge 事件编码测试毫秒时间戳
    static let phase2HitRegionId: String = "w-p2-hit-1" // 单遍解码热区请求测试组件标识
    static let phase2HitRegionX: Double = 24.0 // 单遍解码热区请求矩形横坐标
    static let phase2HitRegionY: Double = 48.0 // 单遍解码热区请求矩形纵坐标
    static let phase2HitRegionWidth: Double = 320.0 // 单遍解码热区请求矩形宽度
    static let phase2HitRegionHeight: Double = 180.0 // 单遍解码热区请求矩形高度
    static let phase2InvalidHeaderKind: String = "event" // 请求头负例使用的非 request 封包类型
    static let phase2InvalidHeaderMethod: String = "InvalidMethod" // 请求头负例使用的非法方法名
    static let phase2PluginId: String = "cpu-probe" // 插件状态去重测试插件标识
    static let phase2PluginName: String = "CPU Probe" // 插件状态去重测试插件名称
    static let phase2PluginDesc: String = "Monitors CPU load." // 插件状态去重测试插件简介
    static let phase2PluginTopic: String = "plugin.cpu-probe.stats" // 插件状态去重测试信号主题
    static let phase2PluginHash: String = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef" // 插件状态去重测试 64 位哈希
    static let phase2RustcPath: String = "/opt/homebrew/bin/rustc" // 插件工具链测试 rustc 路径
    static let phase2RustcVersion: String = "rustc 1.85.0" // 插件工具链测试 rustc 版本文本
    static let phase2InitialPrefsTimestampMs: Int64 = 1_700_000_000_000 // 温启动偏好预置写入毫秒时间戳
    static let phase2WarmStartTimestampMs: Int64 = 1_800_000_000_000 // 温启动构造 DesktopStateService 使用的较新时钟时间戳
    static let phase2CustomWorkspaceRoot: String = "/tmp/p2-warm-workspace" // 温启动偏好测试自定义工作区路径
    static let phase2SelectPrefsUpdatedAtSQL: String = "SELECT updated_at FROM user_preferences WHERE key = ?;" // 查询持久化偏好更新时间的只读 SQL
    static let phase2BriefSummary: String = "Phase 2 brief summary" // 上下文简报来源映射测试摘要文本
    static let phase2BriefBaseTsMs: Int64 = 1_798_520_200_000 // 上下文简报持久化递增基准时间戳
    static let phase2BriefTsStepMs: Int64 = 1_000 // 上下文简报逐条保存递增毫秒步长
    static let phase2LocalModelQwen: String = "qwen2.5-coder:7b" // 应映射为本地模型的 Ollama 模型名
    static let phase2CloudModelGemini: String = "gemini-2.5-flash" // 应映射为云端模型的 Gemini 模型名
    static let phase2CloudModelClaude: String = "claude-3-7-sonnet" // 应映射为云端模型的 Claude 模型名
    static let phase2CloudModelGPT: String = "gpt-4o" // 应映射为云端模型的 OpenAI GPT 模型名
    static let phase2CloudModelCodex: String = "codex" // 应映射为云端模型的 Codex 模型名
    static let phase2PluginClockStepMs: Int64 = 5_000 // 插件状态去重测试推进时钟的毫秒步长
}
