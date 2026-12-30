// 扩展 CoreTestConstants 收口感知热度衰减、工作态追踪、简报保鲜与局部重排测试常量。
import Foundation

/// 扩展核心领域测试常量以覆盖跨信号热度衰减、工作上下文、简报防过期与锚点局部重排场景。
extension CoreTestConstants {
    static let sensingNowSeconds: TimeInterval = 1_798_606_800.0 // 感知与简报测试基准当前时钟秒数（2026-12-30T05:00:00Z）
    static let sensingNowMs: Int64 = 1_798_606_800_000 // 感知与简报测试基准当前毫秒时间戳
    static let sensingThirtyDaysMs: Int64 = 2_592_000_000 // 模拟三十天前沉睡仓库的回溯毫秒差
    static let sensingTwoDaysMs: Int64 = 172_800_000 // 模拟两天前活跃干净仓库的回溯毫秒差
    static let sensingFourDaysMs: Int64 = 345_600_000 // 超过七十二小时简报新鲜窗口的四天回溯毫秒差
    static let sensingThirtyHoursMs: Int64 = 108_000_000 // 超过二十四小时收件新鲜窗口的三十小时回溯毫秒差
    static let sensingOneHourMs: Int64 = 3_600_000 // 处于新鲜窗口内的一小时回溯毫秒差
    static let sensingTenMinutesSeconds: TimeInterval = 600.0 // AI 简报三十分钟保鲜期内的十分钟推进秒数
    static let sensingThreeHoursSeconds: TimeInterval = 10_800.0 // 超过两小时启动快照 TTL 的三小时推进秒数
    static let sensingFifteenMinutesMs: Int64 = 900_000 // 模拟十五分钟专注时长对应的毫秒差
    static let sensingThirtySecondsMs: Int64 = 30_000 // 低于一分钟专注展示阈值的三十秒毫秒差
    static let sensingCrossDayBeforeMidnightSeconds: TimeInterval = 1_798_558_200.0 // 上海时区 2026-12-29 23:30:00 对应秒数
    static let sensingCrossDayAfterMidnightSeconds: TimeInterval = 1_798_561_800.0 // 上海时区 2026-12-30 00:30:00 对应秒数（仅隔一小时但跨日）

    static let sensingDormantDirtyCount: Int = 25 // 三十天前沉睡仓库携带的大量未提交脏文件计数
    static let sensingDormantAheadCount: Int = 12 // 三十天前沉睡仓库携带的大量待推送提交计数
    static let sensingExtremeInteractionCount: Int = 200 // 验证热度评分上限钳制的极大交互次数
    static let sensingProjectAlphaId: String = "proj-sensing-alpha" // 跨信号重排测试甲项目唯一标识
    static let sensingProjectAlphaName: String = "AlphaCore" // 跨信号重排测试甲项目名称
    static let sensingProjectAlphaRoot: String = "/tmp/sensing/alpha-core" // 跨信号重排测试甲项目根目录
    static let sensingProjectBetaId: String = "proj-sensing-beta" // 跨信号重排测试乙项目唯一标识
    static let sensingProjectBetaName: String = "BetaStudio" // 跨信号重排测试乙项目名称
    static let sensingProjectBetaRoot: String = "/tmp/sensing/beta-studio" // 跨信号重排测试乙项目根目录
    static let sensingProjectBetaChildPath: String = "/tmp/sensing/beta-studio/packages/web" // 乙项目子目录路径
    static let sensingBetaPort: Int = 5174 // 归属乙项目的本地开发监听端口号
    static let sensingBetaPid: Int = 9201 // 归属乙项目的本地开发进程号
    static let sensingBetaURL: String = "http://localhost:5174" // 归属乙项目的本地访问链接
    static let sensingBetaDocURL: String = "https://github.com/org/beta-studio/pull/18" // 归属乙项目的外部文档链接
    static let sensingExtraPort: Int = 8089 // 触发重大上下文切换的新增监听端口号
    static let sensingExtraPid: Int = 9209 // 触发重大上下文切换的新增监听进程号
    static let sensingInteractionBoostRepeats: Int = 4 // 驱动乙项目近期交互加权的点击活动记录次数

    static let workContextExpectedFocusMinutes: Int = 15 // 持续十五分钟后预期的专注分钟整数值
    static let workContextXcodeBundleId: String = "com.apple.dt.Xcode" // 编码工作态测试包标识
    static let workContextCursorBundleId: String = "com.todesktop.230313mzl4w4u92" // 同为编码态切换验证包标识
    static let workContextITermBundleId: String = "com.googlecode.iterm2" // 终端工作态测试包标识
    static let workContextChromeBundleId: String = "com.google.Chrome" // 浏览工作态测试包标识
    static let workContextFigmaBundleId: String = "com.figma.desktop" // 设计工作态测试包标识
    static let workContextSlackBundleId: String = "com.tinyspeck.slackmacgap" // 沟通工作态测试包标识
    static let workContextNotionBundleId: String = "notion.id" // 文档工作态测试包标识
    static let workContextOtherBundleId: String = "com.example.calculator" // 其他日常工作态测试包标识

    static let briefAISummarySample: String = "AI 聚焦 BetaStudio 本地服务联调。" // 受三十分钟保鲜保护的 AI 简报样本摘要
    static let briefPruneSeedCount: Int = 6 // 验证 context_snapshots 裁剪前写入的快照总条数
    static let briefPruneKeepCount: Int = 2 // 验证 context_snapshots 裁剪保留的最新条数
    static let briefPruneExpectedDeleted: Int = 4 // 写入六条保留两条后的预期删除条数

    static let reflowUpdatedAtMs: Int64 = 1_798_607_000_000 // 局部重排求解测试统一写入时间戳
    static let reflowLockedAnchorId: String = "w-reflow-locked" // 局部重排测试右侧锁定锚点组件标识
    static let reflowTargetId: String = "w-reflow-target" // 局部重排测试目标扩容组件标识
    static let reflowNeighborId: String = "w-reflow-neighbor" // 局部重排测试碰撞未锁定邻居组件标识
    static let reflowLeftStationaryId: String = "w-reflow-left-fixed" // 局部重排测试对侧非碰撞不动组件标识
    static let reflowExtraOverBudgetCells: Int = 40 // 五组件其中一张切 L 4×3 后超过 36 格的存量面积
}
