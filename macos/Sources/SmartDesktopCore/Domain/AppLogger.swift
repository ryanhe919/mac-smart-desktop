// 提供面向全仓库各原生模块的统一结构化日志工厂。
import OSLog

/// 标识原生各业务模块使用的日志分类。
public enum LogCategory: String, Sendable, CaseIterable {
    case core = "core"
    case window = "window"
    case bridge = "bridge"
    case appearance = "appearance"
    case statusBar = "statusBar"
    case settings = "settings"
    case llm = "llm"
    case collectors = "collectors"
    case actions = "actions"
}

/// 按模块分类创建统一子系统的结构化日志实例。
public enum AppLogger {
    /// 返回指定模块分类对应的系统日志记录器。
    public static func logger(for category: LogCategory) -> Logger {
        Logger(subsystem: CoreConstants.loggerSubsystem, category: category.rawValue)
    }
}
