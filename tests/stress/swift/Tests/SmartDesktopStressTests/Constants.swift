// 定义 SmartDesktop 隔离原生压力测试套件使用的全部规模、阈值、随机种子与定时常量。
import Foundation

/// 统一收口 Swift 隔离压测使用的样本规模、定量红线与确定性参数常量集合。
enum StressConstants {
    static let fsStormTempDirPrefix: String = "smartdesktop-fs-storm-" // FSEvents 写入风暴压测临时目录前缀
    static let fsStormWatcherLabel: String = "stress-fs-storm" // FSEvents 压测目录监听器队列标签
    static let fsStormDebounceSeconds: TimeInterval = 0.35 // FSEvents 写入风暴压测使用的去抖窗口秒数
    static let fsStormWarmupNanos: UInt64 = 250_000_000 // FSEvents 监听器启动后等待内核流就绪的纳秒数
    static let fsStormTotalWrites: Int = 3_000 // FSEvents 风暴压测在临时目录内制造的总写入次数
    static let fsStormFileSlots: Int = 300 // FSEvents 风暴压测循环覆盖写入的槽位文件数
    static let fsStormSettleNanos: UInt64 = 1_500_000_000 // 写入风暴结束后等待最后一批去抖回调落稳的纳秒数
    static let fsStormPollStepNanos: UInt64 = 50_000_000 // 轮询等待至少一次去抖回调触发的步长纳秒数
    static let fsStormMaxWaitSteps: Int = 60 // 等待去抖回调触发的最大轮询步数上限
    static let fsStormMaxCallbacks: Int = 60 // 3000 次写入经去抖合批后允许的最大回调次数上限
    static let fsStormMaxCPUPercent: Double = 5.0 // 采集进程在 FSEvents 风暴期间允许的平均 CPU 占比红线
    static let fsStormWriterExecutable: String = "/usr/bin/python3" // 独立制造外部文件写入风暴的解释器路径
    static let fsStormWriterTimeoutSeconds: TimeInterval = 15.0 // 外部写入风暴子进程最大超时秒数
    static let fsStormWriterScript: String = """
        import os, sys, time
        root, total, slots = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
        for i in range(total):
            p = os.path.join(root, f"burst-{i % slots}.txt")
            with open(p, "w", encoding="utf-8") as fh:
                fh.write(f"write-{i}\\n")
            if i % 300 == 299:
                time.sleep(0.08)
        """ // 在外部子进程模拟 3000 次仓库突发文件变更的轻量脚本

    static let layoutRngSeed: UInt64 = 0x5344_4D33_5354_5245 // 排版压测高密度随机场景确定性伪随机种子
    static let layoutScenarioGroups: Int = 50 // 高密度随机锁定锚点场景组数
    static let layoutSolvesPerGroup: Int = 20 // 每组高密度场景连续执行的排版求解次数
    static let layoutTotalSolves: Int = 1_000 // 排版求解压测总执行次数（50 组 × 20 次）
    static let layoutMinLockedAnchors: Int = 3 // 单组高密度场景最少随机放置的锁定锚点数
    static let layoutMaxLockedAnchors: Int = 5 // 单组高密度场景最多随机放置的锁定锚点数
    static let layoutUnlockedCandidates: Int = 10 // 单组高密度场景参与竞争的未锁定候选组件数
    static let layoutMaxPlacementAttempts: Int = 40 // 生成单个随机不重叠锁定锚点的最大尝试次数
    static let layoutP50Percentile: Double = 0.50 // 中位延迟统计分位点
    static let layoutP99Percentile: Double = 0.99 // 尾部 P99 延迟统计分位点
    static let layoutMaxP99Ms: Double = 5.0 // LayoutSolver 单次求解 P99 延迟定量红线毫秒数
    static let layoutBaseTimestampMs: Int64 = 1_798_516_800_000 // 排版压测构造组件使用的基准毫秒时间戳

    static let sqliteTempDirPrefix: String = "smartdesktop-sqlite-stress-" // SQLite 十万行压测临时目录前缀
    static let sqliteTempFileName: String = "stress-100k.db" // SQLite 十万行压测磁盘 WAL 数据库文件名
    static let sqliteTotalRows: Int = 100_000 // activity_events 表批量事务写入的总记录行数
    static let sqliteInsertBatchSize: Int = 200 // 单条多值 INSERT 语句包含的行数以加速事务装载
    static let sqliteSpanDays: Int64 = 20 // 十万条活动事件跨越的总历史天数
    static let sqliteRecentQueryDays: Int64 = 7 // 验证近期活跃查询延迟使用的七天窗口天数
    static let sqliteRetentionDays: Int64 = 14 // 验证滚动清理使用的十四天保留窗口天数
    static let sqliteDistinctProjects: Int = 10 // 模拟活动事件分布的关联项目标识数量
    static let sqliteMaxQueryMs: Double = 20.0 // 十万行规模下近 7 天查询延迟定量红线毫秒数
    static let sqliteBaseNowMs: Int64 = 1_798_516_800_000 // SQLite 压测基准当前毫秒时间戳

    static let nanosPerMillisecond: Double = 1_000_000.0 // 纳秒转换为毫秒的除数系数
    static let nanosPerSecond: Double = 1_000_000_000.0 // 纳秒转换为秒的除数系数
    static let microsPerSecond: Double = 1_000_000.0 // rusage 微秒转换为秒的除数系数
    static let percentScale: Double = 100.0 // 比例转换为百分比的乘数系数
    static let minWallFloorSeconds: Double = 0.001 // 防止除零的最小墙钟耗时下限秒数
}
