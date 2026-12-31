// 定义原生子进程运行器与 WASM 沙箱运行器共享的极简插件执行器内部协议。
import Foundation
import SmartDesktopCore

/// 统一原生进程与 WASM 沙箱两种插件运行器生命周期与双向交互调度的内部协议。
protocol PluginExecutingRunner: AnyObject, Sendable {
    var pluginId: String { get }
    var generation: UInt64 { get }
    var startedAtMs: Int64 { get }
    var isV2Ready: Bool { get }

    /// 启动插件执行实例并准备接收宿主控制帧与信号采集。
    func start() throws

    /// 向运行中的插件发送单条出站 v2 控制帧。
    @discardableResult
    func sendFrame(_ frame: PluginOutboundFrame) -> Bool

    /// 向已进入 v2 就绪态的插件派发单条双向指令并返回响应对象与耗时。
    func sendCommand(
        command: String,
        params: JSONObject,
        timeoutMs: Int
    ) async throws -> (data: JSONObject, durationMs: Int)

    /// 向已进入 v2 就绪态的插件热推送最新配置与可选采样间隔覆盖。
    @discardableResult
    func sendConfigUpdate(config: JSONObject, intervalMs: Int?) -> Bool

    /// 优雅通知插件退出、释放全部底层资源并唤醒未完成命令。
    func stopGracefully(reason: String) async
}
