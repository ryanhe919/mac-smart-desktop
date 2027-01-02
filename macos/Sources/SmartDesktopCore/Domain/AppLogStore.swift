// 实现线程安全内存环形缓冲与磁盘滚动落盘的统一应用运行日志存储与隐私脱敏器。
import Foundation

/// 标识统一应用运行日志的四档严重级别。
public enum AppLogLevel: String, Codable, Sendable, CaseIterable, Equatable {
    case debug, info, warn, error

    /// 返回用于最低级别筛选比较的单调递增优先级数值。
    public var priority: Int {
        switch self {
        case .debug: 0
        case .info: 1
        case .warn: 2
        case .error: 3
        }
    }

    /// 返回用于持久化日志行与诊断标签展示的大写级别标签。
    public var uppercaseTag: String {
        switch self {
        case .debug: "DEBUG"
        case .info: "INFO"
        case .warn: "WARN"
        case .error: "ERROR"
        }
    }
}

/// 封装经过隐私脱敏与长度截断的单条统一应用运行日志记录。
public struct AppLogEntry: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let timestampMs: Int64
    public let level: AppLogLevel
    public let category: LogCategory
    public let message: String
    public let detail: String?

    /// 使用唯一标识、毫秒时间戳、日志级别、模块分类、主消息与可选详情初始化运行日志条目。
    public init(
        id: UUID = UUID(),
        timestampMs: Int64,
        level: AppLogLevel,
        category: LogCategory,
        message: String,
        detail: String? = nil
    ) {
        self.id = id
        self.timestampMs = timestampMs
        self.level = level
        self.category = category
        self.message = message
        self.detail = detail
    }
}

/// 维护内存环形缓冲并向本地轮转文件异步写入脱敏运行日志的线程安全存储。
public final class AppLogStore: @unchecked Sendable {
    public static let shared = AppLogStore()
    public let logsDirectoryURL: URL

    private let lock = NSLock()
    private let writeQueue: DispatchQueue
    private let maxFileBytes: Int
    private let maxRotatedFiles: Int
    private let maxMemoryEntries: Int
    private let persistToDisk: Bool
    private let homeDirectoryPath: String
    private var entries: [AppLogEntry] = []

    private static let compiledSecretRegexes: [(regex: NSRegularExpression, replacement: String)] =
        CoreConstants.appLogSecretPatterns.compactMap { item in
            (try? NSRegularExpression(pattern: item.pattern)).map { ($0, item.replacement) }
        }

    /// 返回用户主目录下标准 macOS 持久化应用日志目录地址。
    public static func defaultLogsDirectoryURL() -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(CoreConstants.logsLibraryRelativePath, isDirectory: true)
            .appendingPathComponent(CoreConstants.logsDirectoryName, isDirectory: true)
    }

    /// 返回当前正在写入的活跃运行日志文件路径。
    public var activeLogFileURL: URL {
        logsDirectoryURL.appendingPathComponent(CoreConstants.appLogFileName)
    }

    /// 返回当前日志存储用于路径匿名化的用户主目录路径。
    var configuredHomeDirectoryPath: String {
        homeDirectoryPath
    }

    /// 使用日志目录、单文件字节上限、轮转保留份数、内存上限、落盘开关与用户主目录初始化日志存储。
    public init(
        logsDirectoryURL: URL? = nil,
        maxFileBytes: Int = CoreConstants.appLogSingleFileMaxBytes,
        maxRotatedFiles: Int = CoreConstants.appLogMaxRotatedFiles,
        maxMemoryEntries: Int = CoreConstants.appLogMaxMemoryEntries,
        persistToDisk: Bool? = nil,
        homeDirectoryPath: String = FileManager.default.homeDirectoryForCurrentUser.path
    ) {
        self.logsDirectoryURL = logsDirectoryURL ?? Self.defaultLogsDirectoryURL()
        self.maxFileBytes = max(1, maxFileBytes)
        self.maxRotatedFiles = max(0, maxRotatedFiles)
        self.maxMemoryEntries = max(1, maxMemoryEntries)
        self.persistToDisk = persistToDisk ?? !Self.isRunningUnderUnitTestHost()
        self.homeDirectoryPath = homeDirectoryPath
        writeQueue = DispatchQueue(label: CoreConstants.appLogQueueLabel, qos: .utility)
    }

    /// 记录一条脱敏截断后的运行日志至内存环形缓冲并按需异步追加至轮转日志文件。
    public func record(
        level: AppLogLevel,
        category: LogCategory,
        message: String,
        detail: String? = nil,
        timestampMs: Int64? = nil
    ) {
        let redactedMessage = Self.redact(message, homeDirectoryPath: homeDirectoryPath)
        let redactedDetail = detail.map { Self.redact($0, homeDirectoryPath: homeDirectoryPath) }
        recordPreRedacted(
            level: level,
            category: category,
            message: redactedMessage,
            detail: redactedDetail,
            timestampMs: timestampMs
        )
    }

    /// 将调用方已执行过隐私脱敏的日志直接折叠截断并写入内存环形缓冲与异步落盘队列。
    func recordPreRedacted(
        level: AppLogLevel,
        category: LogCategory,
        message: String,
        detail: String? = nil,
        timestampMs: Int64? = nil
    ) {
        let resolvedTs = timestampMs ?? SystemClock().nowTimestampMs()
        let safeMessage = Self.collapseAndTruncate(message, maxChars: CoreConstants.appLogMaxMessageChars)
        let safeDetail = detail.flatMap { raw -> String? in
            let cleaned = Self.collapseAndTruncate(raw, maxChars: CoreConstants.appLogMaxDetailChars)
            return cleaned.isEmpty ? nil : cleaned
        }
        let entry = AppLogEntry(
            timestampMs: resolvedTs, level: level, category: category,
            message: safeMessage, detail: safeDetail
        )
        lock.withLock {
            entries.append(entry)
            if entries.count > maxMemoryEntries {
                entries.removeFirst(entries.count - maxMemoryEntries)
            }
        }
        guard persistToDisk else {
            return
        }
        let lineText = "\(Self.formatLine(for: entry))\n"
        writeQueue.async { [weak self] in
            self?.appendLineToDisk(lineText)
        }
    }

    /// 按可选条数上限、最低严重级别与模块分类查询内存中的近期运行日志条目。
    public func recentEntries(
        limit: Int? = nil,
        minLevel: AppLogLevel? = nil,
        category: LogCategory? = nil
    ) -> [AppLogEntry] {
        let filtered = lock.withLock {
            entries.filter { entry in
                if let minLevel, entry.level.priority < minLevel.priority {
                    return false
                }
                if let category, entry.category != category {
                    return false
                }
                return true
            }
        }
        guard let limit else {
            return filtered
        }
        return limit > 0 ? Array(filtered.suffix(limit)) : []
    }

    /// 清空当前内存环形缓冲中的全部运行日志条目。
    public func clearMemoryEntries() {
        lock.withLock { entries.removeAll() }
    }

    /// 在串行写盘队列上同步等待全部挂起的异步落盘写入完成。
    public func flush() {
        writeQueue.sync {}
    }

    /// 将近期运行日志条目格式化为可直接复制的多行脱敏文本。
    public func exportTailText(limit: Int = CoreConstants.appLogDefaultExportLimit) -> String {
        recentEntries(limit: limit).map { Self.formatLine(for: $0) }.joined(separator: "\n")
    }

    /// 对原始日志文本执行密钥正则替换与用户主目录波浪号匿名化。
    public static func redact(_ text: String, homeDirectoryPath: String) -> String {
        var result = text
        for item in compiledSecretRegexes {
            let range = NSRange(result.startIndex ..< result.endIndex, in: result)
            result = item.regex.stringByReplacingMatches(in: result, options: [], range: range, withTemplate: item.replacement)
        }
        let trimmedHome = homeDirectoryPath.hasSuffix("/") && homeDirectoryPath.count > 1
            ? String(homeDirectoryPath.dropLast())
            : homeDirectoryPath
        if !trimmedHome.isEmpty, trimmedHome != "/" {
            result = result.replacingOccurrences(of: trimmedHome, with: CoreConstants.appLogHomePlaceholder)
        }
        return result
    }

    /// 将单条运行日志条目格式化为带 ISO8601 时间戳的标准单行文本。
    public static func formatLine(for entry: AppLogEntry) -> String {
        let isoTime = formatISO8601(timestampMs: entry.timestampMs)
        let prefix = "[\(isoTime)] [\(entry.level.uppercaseTag)] [\(entry.category.rawValue)] \(entry.message)"
        guard let detail = entry.detail, !detail.isEmpty else {
            return prefix
        }
        return "\(prefix) | \(detail)"
    }

    /// 将毫秒时间戳格式化为带毫秒精度的 UTC ISO8601 字符串。
    private static func formatISO8601(timestampMs: Int64) -> String {
        let date = Date(timeIntervalSince1970: Double(timestampMs) / CoreConstants.millisecondsPerSecond)
        let style = Date.ISO8601FormatStyle(timeZone: .gmt)
            .year().month().day().time(includingFractionalSeconds: true).timeZone(separator: .colon)
        return date.formatted(style)
    }

    /// 对已脱敏文本执行换行空白折叠与最大字符长度截断。
    private static func collapseAndTruncate(_ text: String, maxChars: Int) -> String {
        let singleLine = text
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard singleLine.count > maxChars else {
            return singleLine
        }
        return String(singleLine.prefix(maxChars)) + CoreConstants.appLogTruncationEllipsis
    }

    /// 在串行写盘队列上确保目录存在、按需轮转旧日志并追加单行日志字节。
    private func appendLineToDisk(_ lineText: String) {
        let fm = FileManager.default
        let lineData = Data(lineText.utf8)
        do {
            try fm.createDirectory(at: logsDirectoryURL, withIntermediateDirectories: true)
            let activeURL = activeLogFileURL
            if shouldRotate(activeURL: activeURL, incomingBytes: lineData.count, fileManager: fm) {
                rotateLogFiles(activeURL: activeURL, fileManager: fm)
            }
            if !fm.fileExists(atPath: activeURL.path) {
                try lineData.write(to: activeURL, options: .atomic)
                return
            }
            let handle = try FileHandle(forWritingTo: activeURL)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: lineData)
        } catch {
            return
        }
    }

    /// 判断写入新日志行后当前活跃日志文件是否会超出单文件字节上限。
    private func shouldRotate(activeURL: URL, incomingBytes: Int, fileManager: FileManager) -> Bool {
        guard let attrs = try? fileManager.attributesOfItem(atPath: activeURL.path),
              let existingSize = attrs[.size] as? NSNumber else {
            return false
        }
        let currentBytes = existingSize.intValue
        return currentBytes > 0 && currentBytes + incomingBytes > maxFileBytes
    }

    /// 按从高编号到低编号顺序轮转历史日志文件并释放活跃日志路径。
    private func rotateLogFiles(activeURL: URL, fileManager: FileManager) {
        guard maxRotatedFiles > 0 else {
            try? fileManager.removeItem(at: activeURL)
            return
        }
        let oldestURL = rotatedLogFileURL(index: maxRotatedFiles)
        if fileManager.fileExists(atPath: oldestURL.path) {
            try? fileManager.removeItem(at: oldestURL)
        }
        if maxRotatedFiles >= 2 {
            for index in stride(from: maxRotatedFiles - 1, through: 1, by: -1) {
                let source = rotatedLogFileURL(index: index)
                if fileManager.fileExists(atPath: source.path) {
                    try? fileManager.moveItem(at: source, to: rotatedLogFileURL(index: index + 1))
                }
            }
        }
        if fileManager.fileExists(atPath: activeURL.path) {
            try? fileManager.moveItem(at: activeURL, to: rotatedLogFileURL(index: 1))
        }
    }

    /// 返回指定轮转序号对应的归档日志文件地址。
    private func rotatedLogFileURL(index: Int) -> URL {
        logsDirectoryURL.appendingPathComponent("\(CoreConstants.appLogFileName).\(index)")
    }

    /// 检测当前进程是否运行于单元测试宿主环境以默认关闭磁盘写入。
    private static func isRunningUnderUnitTestHost() -> Bool {
        let info = ProcessInfo.processInfo
        if info.environment[CoreConstants.appLogXCTestEnvKey] != nil {
            return true
        }
        let processName = info.processName.lowercased()
        let arg0 = (info.arguments.first ?? "").lowercased()
        return CoreConstants.appLogTestProcessNeedles.contains { needle in
            processName.contains(needle) || arg0.contains(needle)
        }
    }
}
