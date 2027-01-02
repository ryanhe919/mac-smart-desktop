// 提供按公历 ISO 格式构造当前系统时间信号负载与线程安全格式化器复用能力。
import Foundation

/// 为 SystemTimeData 扩展基于日期与时区的标准化系统时间信号构造方法。
public extension SystemTimeData {
    /// 将当前日期与时区格式化为符合跨端契约的系统时间信号数据。
    static func makeCurrent(nowDate: Date, timeZone: TimeZone) -> SystemTimeData {
        SystemTimeData(
            now: SystemClock.timestampMs(from: nowDate),
            timezone: timeZone.identifier,
            isoDate: CachedISODateFormatter.shared.format(nowDate, timeZone: timeZone)
        )
    }
}

/// 线程安全复用单一公历 ISO 日期格式化器以避免每秒时钟刷新重复分配。
private final class CachedISODateFormatter: @unchecked Sendable {
    static let shared = CachedISODateFormatter()

    private let lock = NSLock()
    private let formatter: DateFormatter

    /// 初始化采用公历、POSIX 区域与契约 ISO 日期格式的共享格式化器。
    private init() {
        let instance = DateFormatter()
        instance.calendar = Calendar(identifier: .gregorian)
        instance.locale = Locale(identifier: CoreConstants.posixLocaleIdentifier)
        instance.dateFormat = CoreConstants.isoDateFormat
        formatter = instance
    }

    /// 在指定时区下线程安全地将日期格式化为 yyyy-MM-dd 字符串。
    func format(_ date: Date, timeZone: TimeZone) -> String {
        lock.withLock {
            if formatter.timeZone != timeZone {
                formatter.timeZone = timeZone
            }
            return formatter.string(from: date)
        }
    }
}
