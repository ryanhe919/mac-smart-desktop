// 定义可供领域内核与采集器注入的统一时钟协议及系统默认实现。
import Foundation

/// 抽象获取当前时间与毫秒时间戳的外部时钟依赖接口。
public protocol ClockProtocol: Sendable {
    /// 返回当前时刻对应的日期对象。
    func now() -> Date

    /// 返回当前时刻对应的非负 Unix 毫秒整数时间戳。
    func nowTimestampMs() -> Int64
}

/// 为任意时钟协议实现提供基于日期对象的默认毫秒时间戳换算方法。
public extension ClockProtocol {
    /// 将当前日期对象换算为非负 Unix 毫秒整数时间戳。
    func nowTimestampMs() -> Int64 {
        Self.timestampMs(from: now())
    }

    /// 将指定日期对象换算为非负 Unix 毫秒整数时间戳。
    static func timestampMs(from date: Date) -> Int64 {
        max(0, Int64((date.timeIntervalSince1970 * CoreConstants.millisecondsPerSecond).rounded()))
    }
}

/// 使用系统当前壁钟时间的默认时钟实现。
public struct SystemClock: ClockProtocol {
    /// 初始化系统时钟实例。
    public init() {}

    /// 返回系统当前时刻的日期对象。
    public func now() -> Date {
        Date()
    }

    /// 返回系统当前时刻的非负 Unix 毫秒整数时间戳。
    public func nowTimestampMs() -> Int64 {
        Self.timestampMs(from: Date())
    }
}
