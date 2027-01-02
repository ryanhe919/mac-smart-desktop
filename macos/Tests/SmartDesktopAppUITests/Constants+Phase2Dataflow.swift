// 扩展 AppUITestConstants 收口 Phase 2 预设回滚、更新代际取消、桥接闸门与延迟探测回归常量。
import Foundation

/// 扩展应用壳测试常量以集中管理 DF-01、DF-02、DF-08 与 DF-10 回归验证夹具。
extension AppUITestConstants {
    static let phase2PresetName: String = "Phase 2 Undo Test" // 预设撤销快照测试名称
    static let phase2PresetPluginId: String = "p2-sensor" // 预设撤销回滚测试插件标识
    static let phase2PresetPluginTopic: String = "plugin.p2-sensor.metrics" // 预设撤销回滚测试插件主题
    static let phase2PresetSnapshotId: String = "snap-v1-before-import" // 预设撤销回滚目标快照标识
    static let phase2PresetPrevWallpaperPath: String = "/tmp/p2-original-wallpaper.png" // 预设撤销前记录的原壁纸路径
    static let phase2PresetPreRollbackAccent: String = "#FF3B30" // 回滚前陈旧主题强调色
    static let phase2PresetPostRollbackAccent: String = "#34C759" // 回滚后新主题强调色
    static let phase2PresetPreRollbackLuminance: Double = 0.85 // 回滚前陈旧主题壁纸亮度
    static let phase2PresetPostRollbackLuminance: Double = 0.18 // 回滚后新主题壁纸亮度
    static let phase2PresetV1Hash: String = "1111111111111111111111111111111111111111111111111111111111111111" // 回滚恢复的 v1 插件源码哈希
    static let phase2PresetV2Hash: String = "2222222222222222222222222222222222222222222222222222222222222222" // 导入覆盖写入的 v2 插件源码哈希
    static let phase2PresetV1Version: String = "1.0.0" // 回滚恢复的 v1 插件版本号
    static let phase2PresetV2Version: String = "2.0.0" // 导入覆盖写入的 v2 插件版本号
    static let phase2UpdateChunkedTotalBytes: Int = 4_096 // 流式分块取消测试声明的响应总字节数
    static let phase2UpdateChunkBytes: Int = 512 // 流式分块取消测试首块下发字节数
    static let phase2UpdateChunkFillByte: UInt8 = 0x5A // 流式分块取消测试填充字节值
    static let phase2UpdateStaleProgress: Double = 0.15 // 过期下载代际迟到汇报的进度值
    static let phase2UpdateStaleZipPrefix: String = "p2-stale-gen1-" // 过期下载代际临时压缩包前缀
    static let phase2UpdateRetryPayloadText: String = "phase2-valid-retry-zip-payload" // 重试下载代际合法压缩包负载
    static let phase2UpdateStalePayloadText: String = "phase2-stale-gen1-zip-payload" // 过期下载代际临时压缩包负载
    static let phase2WebHostProbeHTML: String = """
    <!doctype html><html><body><script>
    window.__received = [];
    window.__SD_BRIDGE__ = { receive: function(msg) { window.__received.push(msg); } };
    window.__probeReady = true;
    </script></body></html>
    """ // WKWebViewHost 预就绪事件闸门与命令缓冲测试探针 HTML
    static let phase2WebHostPollMaxIterations: Int = 250 // WKWebViewHost 异步页面就绪与脚本回放最大轮询次数
    static let phase2WebHostPollStepNanos: UInt64 = 20_000_000 // WKWebViewHost 异步轮询步长纳秒数
    static let phase2WebHostResponseId: String = "req-p2-ready-1" // WKWebViewHost 预就绪放行响应测试请求标识
    static let phase2PlacementReqNoReflow: String = "req-p2-place-noreflow" // 无邻居重排调位 RPC 请求标识
    static let phase2PlacementReqWithReflow: String = "req-p2-place-reflow" // 触发邻居重排调位 RPC 请求标识
    static let phase2PlacementEmptyGridX: Int = 4 // 无邻居碰撞空位网格横坐标
    static let phase2PlacementEmptyGridY: Int = 4 // 无邻居碰撞空位网格纵坐标
    static let phase2OnboardingCLIPath: String = "/bin/sh" // 引导重置探测使用的本机真实可执行文件路径
    static let phase2WallpaperBrightChannel: UInt8 = 250 // 亮色壁纸测试 PNG 通道亮度值
    static let phase2WallpaperDarkChannel: UInt8 = 8 // 暗色壁纸测试 PNG 通道亮度值
    static let phase2WallpaperMtimeBumpSeconds: TimeInterval = 120.0 // 壁纸覆盖刷新测试修改时间递增秒数
}
