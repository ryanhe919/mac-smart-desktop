// 扩展 CollectorsTestConstants 定义 SignalBus 暂停态放行插件生命周期控制事件回归测试常量。
import Foundation

/// 扩展采集器测试常量以收口暂停隔离放行插件状态事件使用的夹具标识与时间戳。
extension CollectorsTestConstants {
    static let pauseExemptPluginId: String = "pause-exempt-plugin" // 验证暂停态放行使用的插件标识
    static let pauseExemptPluginName: String = "暂停态放行验证插件" // 验证暂停态放行使用的插件名称
    static let pauseExemptPluginDesc: String = "验证暂停采集时仍推送插件状态变更" // 插件描述文案夹具
    static let pauseExemptTopic: String = "plugin.pause-exempt-plugin.metrics" // 插件信号主题夹具
    static let pauseExemptHash: String = .init(repeating: "c", count: 64) // 插件源码 SHA-256 夹具
    static let pauseExemptTsMs: Int64 = 1_798_517_300_000 // 固定毫秒时间戳夹具
    static let pauseExemptAppBundleId: String = "com.apple.Finder" // 暂停期间应被拦截的常规应用切换信号包标识
    static let pauseExemptAppName: String = "Finder" // 暂停期间应被拦截的常规应用名称
    static let pauseExemptWaitNanos: UInt64 = 60_000_000 // 等待确认常规信号被拦截且控制信号已送达的短延迟纳秒
}
