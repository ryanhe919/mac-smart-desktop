// 定义 SmartDesktopCollectors 本地信号采集模块的基础去抖与轮询常量。
import Foundation

/// 本地感知采集模块使用的统一常量集合。
public enum CollectorsConstants {
    public static let gitDebounceSeconds: TimeInterval = 3.0 // 项目仓库文件变更去抖秒数
    public static let devPortPollIntervalSeconds: TimeInterval = 8.0 // 本机监听开发端口轮询间隔秒数
    public static let iTerm2PollIntervalSeconds: TimeInterval = 30.0 // iTerm2 会话低频采集间隔秒数
    public static let chromeMinIntervalSeconds: TimeInterval = 10.0 // Chrome 标签采集最小间隔秒数
    public static let inboxDebounceSeconds: TimeInterval = 1.0 // 下载与截图收件箱变更去抖秒数
    public static let defaultIgnoredDirectories: [String] = [
        ".git/objects",
        "node_modules",
        ".build",
        "DerivedData",
    ] // 文件系统事件监听默认忽略的高噪目录列表
}
