// 扩展 AppUITestConstants 定义 BridgeRouter 五条 plugin.* RPC 路由与清理验证测试常量。
import Foundation

/// 扩展原生壳测试常量以收口 Rust 插件 Bridge 路由、边界拦截与组件清理测试夹具。
extension AppUITestConstants {
    static let pluginRouteSampleId: String = "gpu-thermal" // 合法 Rust 插件测试标识
    static let pluginRouteInvalidId: String = "InvalidPlugin!" // 含大写与特殊字符应被拦截的非法插件标识
    static let pluginRouteTopic: String = "plugin.gpu-thermal.metrics" // 测试插件声明的合法信号主题
    static let pluginRouteName: String = "GPU Thermal" // 测试插件摘要展示名称
    static let pluginRouteDesc: String = "Reads Apple Silicon GPU thermal metrics." // 测试插件摘要简介
    static let pluginRouteHash: String = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef" // 测试固定 64 位 SHA-256 哈希
    static let pluginRouteWidgetId: String = "w-plugin-gpu-01" // 绑定到测试 Rust 插件的桌面沙箱组件标识
    static let pluginRouteWidgetTitle: String = "GPU 温度" // 绑定到测试 Rust 插件的桌面沙箱组件标题
    static let pluginRouteTsMs: Int64 = 1_798_516_980_000 // 插件路由测试固定毫秒时间戳
    static let pluginRouteReqList: String = "req-plugin-list-1" // plugin.list 请求标识
    static let pluginRouteReqApprove: String = "req-plugin-approve-1" // plugin.approve 请求标识
    static let pluginRouteReqSetEnabled: String = "req-plugin-enable-1" // plugin.setEnabled 请求标识
    static let pluginRouteReqRemove: String = "req-plugin-remove-1" // plugin.remove 请求标识
    static let pluginRouteReqScan: String = "req-plugin-scan-1" // plugin.scanLocal 请求标识
    static let pluginRouteReqInvalid: String = "req-plugin-invalid-1" // 非法 pluginId 负例请求标识
    static let pluginRouteRustcPath: String = "/Users/dev/.cargo/bin/rustc" // 模拟可用 rustc 绝对路径
    static let pluginRouteRustcVersion: String = "rustc 1.84.0 (mock)" // 模拟可用 rustc 版本号
}
