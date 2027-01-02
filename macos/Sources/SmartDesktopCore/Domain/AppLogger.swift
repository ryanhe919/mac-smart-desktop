// 提供面向全仓库各原生模块的统一结构化日志工厂与持久化运行日志桥接入口。
import Foundation
import OSLog

/// 标识原生各业务模块与画布、插件上报使用的日志分类。
public enum LogCategory: String, Codable, Sendable, CaseIterable, Equatable {
    case core
    case window
    case bridge
    case appearance
    case statusBar
    case settings
    case llm
    case collectors
    case actions
    case canvas
    case plugin
}

/// 按模块分类创建系统日志实例并同步写入统一持久化轮转运行日志存储。
public enum AppLogger {
    /// 返回指定模块分类对应的系统日志记录器。
    public static func logger(for category: LogCategory) -> Logger {
        Logger(subsystem: CoreConstants.loggerSubsystem, category: category.rawValue)
    }

    /// 按指定严重级别同时写入系统统一日志与本地持久化轮转运行日志存储。
    public static func record(
        _ level: AppLogLevel,
        category: LogCategory,
        message: String,
        detail: String? = nil
    ) {
        let osLogger = logger(for: category)
        let homePath = AppLogStore.shared.configuredHomeDirectoryPath
        let safeMessage = AppLogStore.redact(message, homeDirectoryPath: homePath)
        let safeDetail = detail.map { AppLogStore.redact($0, homeDirectoryPath: homePath) }
        let formatted: String = if let safeDetail, !safeDetail.isEmpty {
            "\(safeMessage) | \(safeDetail)"
        } else {
            safeMessage
        }
        switch level {
        case .debug:
            osLogger.debug("\(formatted, privacy: .public)")
        case .info:
            osLogger.info("\(formatted, privacy: .public)")
        case .warn:
            osLogger.warning("\(formatted, privacy: .public)")
        case .error:
            osLogger.error("\(formatted, privacy: .public)")
        }
        AppLogStore.shared.recordPreRedacted(
            level: level,
            category: category,
            message: safeMessage,
            detail: safeDetail
        )
    }

    /// 记录一条调试级别运行日志并同步写入系统日志与持久化存储。
    public static func debug(category: LogCategory, _ message: String, detail: String? = nil) {
        record(.debug, category: category, message: message, detail: detail)
    }

    /// 记录一条常规信息级别运行日志并同步写入系统日志与持久化存储。
    public static func info(category: LogCategory, _ message: String, detail: String? = nil) {
        record(.info, category: category, message: message, detail: detail)
    }

    /// 记录一条警告级别运行日志并同步写入系统日志与持久化存储。
    public static func warning(category: LogCategory, _ message: String, detail: String? = nil) {
        record(.warn, category: category, message: message, detail: detail)
    }

    /// 记录一条错误级别运行日志并同步写入系统日志与持久化存储。
    public static func error(category: LogCategory, _ message: String, detail: String? = nil) {
        record(.error, category: category, message: message, detail: detail)
    }
}
