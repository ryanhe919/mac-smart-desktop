// 基于前台应用切换信号追踪当前工作模式、专注时长并生成紧凑中文工作态摘要。
import Foundation

/// 标识桌面实时工作上下文的七类核心工作模式枚举。
public enum WorkContextMode: String, Codable, Sendable, Equatable {
    case coding
    case terminal
    case browsing
    case design
    case communication
    case docs
    case other

    /// 返回当前工作模式对应的简洁中文展示标签。
    public var displayLabel: String {
        CoreConstants.workContextModeLabels[rawValue] ?? rawValue
    }
}

/// 封装当前识别到的工作模式、前台应用信息、持续专注分钟数与紧凑中文描述。
public struct WorkContextSnapshot: Sendable, Equatable {
    public let mode: WorkContextMode
    public let appName: String
    public let bundleId: String
    public let focusedMinutes: Int
    public let updatedAtMs: Int64
    public let summaryText: String

    /// 使用工作模式、应用名称、包标识、专注分钟数、时间戳与摘要文案初始化工作态快照。
    public init(
        mode: WorkContextMode,
        appName: String,
        bundleId: String,
        focusedMinutes: Int,
        updatedAtMs: Int64,
        summaryText: String
    ) {
        self.mode = mode
        self.appName = appName
        self.bundleId = bundleId
        self.focusedMinutes = focusedMinutes
        self.updatedAtMs = updatedAtMs
        self.summaryText = summaryText
    }
}

/// 纯领域线程安全工作上下文追踪器，仅依赖静态应用映射与时间戳且零 AppKit 依赖。
public final class WorkContextTracker: @unchecked Sendable {
    private let lock = NSLock()
    private var currentMode: WorkContextMode?
    private var modeStartedAtMs: Int64 = 0
    private var lastAppName: String = ""
    private var lastBundleId: String = ""
    private var lastUpdatedAtMs: Int64 = 0

    /// 初始化工作上下文追踪器。
    public init() {}

    /// 根据应用包标识与显示名称按静态规则表归类为标准工作模式。
    public static func classifyMode(bundleId: String, appName: String) -> WorkContextMode {
        let lowerBundle = bundleId.lowercased()
        let lowerName = appName.lowercased()
        if matchesAny(lowerBundle, lowerName, keywords: CoreConstants.workContextCodingKeywords) {
            return .coding
        }
        if matchesAny(lowerBundle, lowerName, keywords: CoreConstants.workContextTerminalKeywords) {
            return .terminal
        }
        if matchesAny(lowerBundle, lowerName, keywords: CoreConstants.workContextBrowsingKeywords) {
            return .browsing
        }
        if matchesAny(lowerBundle, lowerName, keywords: CoreConstants.workContextDesignKeywords) {
            return .design
        }
        if matchesAny(lowerBundle, lowerName, keywords: CoreConstants.workContextCommunicationKeywords) {
            return .communication
        }
        if matchesAny(lowerBundle, lowerName, keywords: CoreConstants.workContextDocsKeywords) {
            return .docs
        }
        return .other
    }

    /// 记录最新前台应用激活事件、更新同模式专注起点并返回当前工作上下文快照。
    @discardableResult
    public func recordActiveApp(
        bundleId: String,
        appName: String,
        atMs: Int64
    ) -> WorkContextSnapshot {
        let mode = Self.classifyMode(bundleId: bundleId, appName: appName)
        return lock.withLock {
            if currentMode != mode {
                currentMode = mode
                modeStartedAtMs = atMs
            }
            lastBundleId = bundleId
            lastAppName = appName
            lastUpdatedAtMs = atMs
            return buildSnapshotLocked(mode: mode, atMs: atMs)
        }
    }

    /// 按指定当前时间计算最新工作态与持续专注分钟数快照，尚未收到任何应用事件时返回空值。
    public func currentSnapshot(atMs: Int64) -> WorkContextSnapshot? {
        lock.withLock {
            guard let mode = currentMode else {
                return nil
            }
            return buildSnapshotLocked(mode: mode, atMs: atMs)
        }
    }

    /// 在持锁状态下组装包含专注分钟数与紧凑中文描述的工作态快照。
    private func buildSnapshotLocked(mode: WorkContextMode, atMs: Int64) -> WorkContextSnapshot {
        let elapsedMs = max(0, atMs - modeStartedAtMs)
        let focusedMinutes = Int(Double(elapsedMs) / CoreConstants.millisecondsPerMinute)
        let summaryText = Self.formatSummary(mode: mode, appName: lastAppName, focusedMinutes: focusedMinutes)
        return WorkContextSnapshot(
            mode: mode,
            appName: lastAppName,
            bundleId: lastBundleId,
            focusedMinutes: focusedMinutes,
            updatedAtMs: lastUpdatedAtMs,
            summaryText: summaryText
        )
    }

    /// 将工作模式、应用名与专注分钟数组合为供简报和助手消费的紧凑中文描述。
    private static func formatSummary(mode: WorkContextMode, appName: String, focusedMinutes: Int) -> String {
        let trimmedApp = appName.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasFocus = focusedMinutes >= CoreConstants.workContextMinFocusMinutes
        if trimmedApp.isEmpty {
            return hasFocus ? "\(mode.displayLabel)（已专注 \(focusedMinutes) 分钟）" : mode.displayLabel
        }
        if hasFocus {
            return "\(mode.displayLabel)（\(trimmedApp) · 已专注 \(focusedMinutes) 分钟）"
        }
        return "\(mode.displayLabel)（\(trimmedApp)）"
    }

    /// 判断小写包标识或应用名是否命中给定关键字集合中的任意一项。
    private static func matchesAny(_ lowerBundle: String, _ lowerName: String, keywords: [String]) -> Bool {
        keywords.contains { keyword in
            lowerBundle.contains(keyword) || lowerName.contains(keyword)
        }
    }
}
