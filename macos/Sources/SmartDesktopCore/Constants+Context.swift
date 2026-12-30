// 扩展 CoreConstants 收口项目热度衰减、工作态映射、简报新鲜度窗口与局部重排常量。
import Foundation

/// 扩展 CoreConstants 定义实时工作上下文、新鲜度窗口、交互归因与局部重排权重常量。
public extension CoreConstants {
    static let autoPlanDirtyHalfLifeHours: Double = 72.0 // 未提交与未推送改动热度加分的衰减半衰期小时数
    static let autoPlanHeatAheadBaseBonus: Double = 0.04 // 项目存在未推送提交时的基础热度加分
    static let autoPlanHeatAheadStepBonus: Double = 0.01 // 每增加一笔未推送提交叠加的热度步长
    static let autoPlanHeatAheadMaxBonus: Double = 0.08 // 项目未推送提交热度加分的最高上限
    static let autoPlanHeatLinkedUrlsBonus: Double = 0.04 // 项目关联近期浏览器标签页时的热度加分
    static let recentInteractionWindowMs: Int64 = 259_200_000 // 统计近期项目交互次数的 72 小时回溯窗口
    static let activityPruneMinIntervalMs: Int64 = 3_600_000 // 活动事件过期清理的最小一小时节流间隔

    static let defaultWorkspaceCandidatePaths: [String] = [
        "Documents/Projects",
        "Projects",
        "Developer",
        "Code",
        "Workspace",
    ] // 默认按存在性依次探测的用户本地常见工作区相对目录列表

    static let briefProjectFreshnessWindowMs: Int64 = 259_200_000 // 简报与活跃信号纳入项目的 72 小时新鲜度窗口
    static let briefInboxFreshnessWindowMs: Int64 = 86_400_000 // 简报与活跃信号纳入收件箱的 24 小时新鲜度窗口
    static let briefChromeFreshnessWindowMs: Int64 = 86_400_000 // 简报与活跃信号纳入浏览器标签的 24 小时新鲜度窗口
    static let briefAIFreshnessTTLMs: Int64 = 1_800_000 // AI 简报受保护不被规则简报覆写的 30 分钟保鲜期
    static let briefStartupSnapshotTTLMs: Int64 = 7_200_000 // 启动加载持久化上下文简报快照的 2 小时有效上限
    static let contextSnapshotKeepLatestCount: Int = 50 // context_snapshots 表滚动保留的最近快照条数上限
    static let briefMaxSummaryChars: Int = 80 // 规则上下文简报单段摘要允许的最大中文字符数
    static let idleBriefSummary: String = "当前暂无近期活跃工作流。" // 全部项目与信号均处于沉睡空闲时的清爽简报

    static let millisecondsPerMinute: Double = 60_000.0 // 单分钟对应的毫秒数用于专注时长计算
    static let workContextMinFocusMinutes: Int = 1 // 展示专注分钟数所需的最小专注时长阈值
    static let workContextCodingKeywords: [String] = [
        "com.apple.dt.xcode",
        "com.microsoft.vscode",
        "com.todesktop.230313mzl4w4u92",
        "dev.zed.zed",
        "com.exafunction.windsurf",
        "com.jetbrains.",
        "cursor",
        "xcode",
        "visual studio code",
        "zed",
        "windsurf",
        "neovim",
        "webstorm",
        "pycharm",
        "intellij",
        "goland",
        "clion",
    ] // 归类为编码开发工作态的应用包标识与名称关键字列表
    static let workContextTerminalKeywords: [String] = [
        "com.googlecode.iterm2",
        "com.apple.terminal",
        "dev.warp.warp-stable",
        "net.kovidgoyal.kitty",
        "com.mitchellh.ghostty",
        "org.alacritty",
        "iterm",
        "terminal",
        "warp",
        "ghostty",
        "kitty",
        "wezterm",
    ] // 归类为终端操作工作态的应用包标识与名称关键字列表
    static let workContextBrowsingKeywords: [String] = [
        "com.google.chrome",
        "com.apple.safari",
        "company.thebrowser.browser",
        "org.mozilla.firefox",
        "com.microsoft.edgemac",
        "com.brave.browser",
        "chrome",
        "safari",
        "arc",
        "firefox",
        "edge",
        "brave",
    ] // 归类为浏览检索工作态的应用包标识与名称关键字列表
    static let workContextDesignKeywords: [String] = [
        "com.figma.desktop",
        "com.bohemiancoding.sketch",
        "com.adobe.photoshop",
        "com.adobe.illustrator",
        "com.framerx.desktop",
        "figma",
        "sketch",
        "framer",
        "photoshop",
        "illustrator",
    ] // 归类为视觉设计工作态的应用包标识与名称关键字列表
    static let workContextCommunicationKeywords: [String] = [
        "com.tinyspeck.slackmacgap",
        "com.electron.lark",
        "com.bytedance.lark",
        "com.tencent.xinwechat",
        "com.hnc.discord",
        "us.zoom.xos",
        "com.apple.mail",
        "com.apple.mobilesms",
        "slack",
        "feishu",
        "lark",
        "wechat",
        "discord",
        "zoom",
        "teams",
        "mail",
    ] // 归类为协作沟通工作态的应用包标识与名称关键字列表
    static let workContextDocsKeywords: [String] = [
        "notion.id",
        "md.obsidian",
        "com.apple.notes",
        "com.apple.iwork.pages",
        "com.apple.preview",
        "net.shinyfrog.bear",
        "abnerworks.typora",
        "notion",
        "obsidian",
        "notes",
        "typora",
        "bear",
        "preview",
    ] // 归类为文档阅读与写作工作态的应用包标识与名称关键字列表
    static let workContextModeLabels: [String: String] = [
        "coding": "编码中",
        "terminal": "终端操作",
        "browsing": "浏览检索",
        "design": "设计创作",
        "communication": "沟通协作",
        "docs": "文档阅读",
        "other": "日常处理",
    ] // 工作上下文模式枚举原始值到简洁中文状态标签的映射表

    static let localReflowDistancePenaltyPerCell: Double = 0.45 // 局部轻推邻居时每偏移一格曼哈顿距离的惩罚扣分
    static let localReflowSameSideBonus: Double = 0.90 // 局部轻推邻居保持在原左右半区同侧轨道的视觉加分
}
