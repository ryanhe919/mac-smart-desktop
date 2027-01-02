// 扩展 AppUITestConstants 定义 Stage 4 四条双向插件 RPC 路由与权限拦截测试常量。
import Foundation

/// 扩展应用壳测试常量以收口 Stage 4 BridgeRouter 双向插件指令、热配置、日志与回滚路由测试夹具。
extension AppUITestConstants {
    static let stage4PluginId: String = "gpu-thermal" // Stage 4 路由测试合法插件标识
    static let stage4Topic: String = "plugin.gpu-thermal.metrics" // Stage 4 路由测试合法信号主题
    static let stage4BoundWidgetId: String = "w-stage4-plugin-01" // 绑定插件且授权 refresh_now 指令的沙箱组件标识
    static let stage4UnboundWidgetId: String = "w-stage4-unbound-02" // 未绑定插件用于验证 CAPABILITY_DENIED 的组件标识
    static let stage4AllowedCommand: String = "refresh_now" // 授权在 widget.capabilities.pluginCommands 中的合法指令名
    static let stage4DeniedCommand: String = "reset_all" // 未授权应被拦截返回 CAPABILITY_DENIED 的指令名
    static let stage4InvalidCommand: String = "BadCommand" // 含大写字母应被单一边界拦截返回 INVALID_PARAMS 的指令名
    static let stage4ReqInvokeOK: String = "req-s4-invoke-ok" // plugin.invokeCommand 成功请求标识
    static let stage4ReqInvokeDenied: String = "req-s4-invoke-denied" // plugin.invokeCommand 越权指令请求标识
    static let stage4ReqInvokeUnbound: String = "req-s4-invoke-unbound" // plugin.invokeCommand 未绑定组件请求标识
    static let stage4ReqUpdateConfig: String = "req-s4-update-cfg" // plugin.updateConfig 成功请求标识
    static let stage4ReqGetLogs: String = "req-s4-get-logs" // plugin.getLogs 成功请求标识
    static let stage4ReqRollback: String = "req-s4-rollback" // plugin.rollback 成功请求标识
    static let stage4SampleSnapshotId: String = "1798516950000-snap01" // plugin.rollback 测试快照标识
    static let stage4ConfigIntervalMs: Int = 1_500 // plugin.updateConfig 测试采样间隔毫秒数
    static let stage4LogsLimit: Int = 25 // plugin.getLogs 测试行数上限
    static let stage4InvokeDurationMs: Int = 12 // plugin.invokeCommand 模拟执行耗时毫秒数
    static let stage4RollbackTimestampDeltaMs: Int64 = 1_000 // plugin.rollback 模拟推进的插件更新时间毫秒增量
}
