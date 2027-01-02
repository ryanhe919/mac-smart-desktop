// 扩展 CollectorsTestConstants 收口阶段三插件诊断字段重启恢复与日志 200 行上限回归常量。
import Foundation

/// 扩展采集器测试常量以集中管理阶段三 RustPluginHost 回归夹具值。
extension CollectorsTestConstants {
    static let phase3TempDirPrefix: String = "sd-p3-plugin-reg-" // 阶段三插件回归临时目录前缀
    static let phase3PluginId: String = "phase3-diag-plugin" // 阶段三持久化诊断字段回归测试插件标识
    static let phase3PluginTopic: String = "plugin.phase3-diag-plugin.metrics" // 阶段三插件回归测试信号主题
    static let phase3PersistedError: String = "previous run exited with code 2" // 重启前落盘的最近运行错误文本样本
    static let phase3PersistedLastSignalAt: Int64 = 1_798_700_123_456 // 重启前落盘的最近信号毫秒时间戳
    static let phase3TotalLogLines: Int = 260 // 超出 200 行统一上限的合成日志总行数
    static let phase3OverCeilingLimit: Int = 500 // 超过 CoreConstants.pluginLogsMaxLimit 的日志查询请求上限
    static let phase3LogLinePrefix: String = "p3-log-line-" // 合成日志行用于断言保留尾部顺序的前缀
}
