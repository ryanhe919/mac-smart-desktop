// 在用户显式开启时低频查询 iTerm2 当前与其余活跃会话目录并支持去重与息屏暂停。
import AppKit
import Foundation
import OSLog
import SmartDesktopCore

/// 默认关闭且仅在 iTerm2 运行与亮屏态执行轻量 AppleScript 的终端会话感知采集器。
public final class ITerm2Collector: SignalCollector, @unchecked Sendable {
    public let collectorId: String = CollectorsConstants.collectorIdITerm2

    private let processRunner: any ProcessRunnerProtocol
    private let isITerm2RunningProvider: @Sendable () -> Bool
    private let loop: PeriodicCollectorLoop
    private let logger = AppLogger.logger(for: .collectors)
    private let lock = NSLock()

    private var emitHandler: (@Sendable (CollectorSignal) -> Void)?
    private var lastEmittedPaths: Set<String>?

    /// 使用子进程执行器、iTerm2 运行状态探测闭包与轮询间隔初始化采集器。
    public init(
        processRunner: any ProcessRunnerProtocol = LocalProcessRunner(),
        isITerm2RunningProvider: @escaping @Sendable () -> Bool = ITerm2Collector.isITerm2CurrentlyRunning,
        pollIntervalSeconds: TimeInterval = CollectorsConstants.iTerm2PollIntervalSeconds
    ) {
        self.processRunner = processRunner
        self.isITerm2RunningProvider = isITerm2RunningProvider
        loop = PeriodicCollectorLoop(pollIntervalSeconds: max(5.0, pollIntervalSeconds))
    }

    /// 检测本机当前进程列表中是否已有正在运行的 iTerm2 实例。
    public static func isITerm2CurrentlyRunning() -> Bool {
        NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == CollectorsConstants.iTerm2BundleId
        }
    }

    /// 解析 AppleScript 返回的多行会话工作目录文本为规范化的唯一绝对路径集合。
    public static func parseSessionPathsOutput(_ output: String) -> Set<String> {
        var paths: Set<String> = []
        for rawLine in output.split(whereSeparator: \.isNewline) {
            let trimmed = String(rawLine).trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.hasPrefix("/") else {
                continue
            }
            let normalized = URL(fileURLWithPath: trimmed).standardizedFileURL.path
            paths.insert(normalized)
        }
        return paths
    }

    /// 启动息屏暂停监听与低频 30 秒轮询并立即执行一次受控的 iTerm2 会话目录采集。
    public func start(emit: @escaping @Sendable (CollectorSignal) -> Void) async {
        lock.withLock {
            emitHandler = emit
            lastEmittedPaths = nil
        }
        await loop.start { [weak self] in
            await self?.refreshNow()
        }
    }

    /// 停止低频轮询任务、移除息屏休眠监听并清理信号回调句柄。
    public func stop() async {
        loop.stop()
        lock.withLock {
            emitHandler = nil
            lastEmittedPaths = nil
        }
    }

    /// 切换采集器暂停状态，暂停期间不再发起任何 AppleScript 查询。
    public func setPaused(_ paused: Bool) {
        loop.setPaused(paused)
    }

    /// 仅当 iTerm2 运行且未息屏时查询活跃会话目录并在路径集合变化时发布。
    public func refreshNow() async {
        guard loop.isActive, let emit = lock.withLock({ emitHandler }) else {
            return
        }
        let paths: Set<String> = isITerm2RunningProvider() ? await queryActiveSessionPaths() : []
        let shouldEmit = lock.withLock { () -> Bool in
            guard lastEmittedPaths != paths else {
                return false
            }
            lastEmittedPaths = paths
            return true
        }
        if shouldEmit {
            emit(.iTermSessionsUpdated(paths: paths))
        }
    }

    /// 直接调用 osascript 读取运行中 iTerm2 当前与其余会话路径变量。
    private func queryActiveSessionPaths() async -> Set<String> {
        do {
            let output = try await processRunner.run(
                executablePath: CollectorsConstants.osascriptExecutablePath,
                arguments: ["-e", CollectorsConstants.iTerm2AppleScript],
                currentDirectoryURL: nil,
                timeoutSeconds: CollectorsConstants.iTermAppleScriptTimeoutSeconds
            )
            guard !output.timedOut, output.exitCode == 0 else {
                return []
            }
            return Self.parseSessionPathsOutput(output.stdout)
        } catch {
            logger.debug("iTerm2 session query failed: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }
}
