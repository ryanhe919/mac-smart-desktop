// 扩展 AppUITestConstants 定义系统事件后台静默唤醒探测与取消竞态测试统一常量。
import Foundation

/// 扩展原生外壳测试常量以收口系统事件后台唤醒轮询、状态计数与同步闸门断言常量。
extension AppUITestConstants {
    static let systemEventsFakeAppPath: String = "/System/Library/CoreServices/System Events.app" // 后台唤醒探测测试使用的模拟系统事件应用包路径
    static let systemEventsWhitelistCount: Int = 1 // 全量权限枚举中允许后台静默唤醒的预期项数
    static let systemEventsSingleLaunchCount: Int = 1 // 单次未运行后台唤醒预期的应用启动次数
    static let systemEventsConvergeAttempts: Int = 3 // 前两次未运行并于第三次收敛时的预期探测总次数
    static let systemEventsConvergeSleeps: Int = 2 // 第三次探测收敛前的预期轮询休眠次数
    static let systemEventsExhaustedSleeps: Int = 11 // 连续十二次未运行耗尽轮询时的预期休眠总次数
    static let systemEventsInitialGrantedCount: Int = 8 // 后台探测完成前预期已就绪的权限数量
    static let systemEventsInitialPendingCount: Int = 2 // 后台探测完成前预期未就绪徽章计数
    static let systemEventsResolvedGrantedCount: Int = 9 // 系统事件后台收敛已授权后的预期就绪总数
    static let systemEventsResolvedPendingCount: Int = 1 // 系统事件后台收敛已授权后的预期徽章计数
    static let systemEventsDoubleRefreshProbeCount: Int = 2 // 连续两次刷新且首轮挂起时的预期后台探测调度总数
    static let systemEventsIdleRaceDetermineCount: Int = 3 // 空闲退出竞态两次被动轮询加一次主动授权的预期探测总数
    static let systemEventsIdleRaceSleepCount: Int = 1 // 空闲退出竞态两次被动轮询之间的预期休眠次数
    static let systemEventsGatePollStepNanos: UInt64 = 2_000_000 // 等待异步探测进入测试同步闸门的轮询间隔纳秒数
    static let systemEventsGatePollMaxAttempts: Int = 200 // 等待异步探测进入测试同步闸门的最大轮询次数
}
