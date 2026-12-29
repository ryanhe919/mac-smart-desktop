// 在用户显式开启时低频查询 iTerm2 活跃会话目录以点亮项目终端徽章。
import AppKit
import Foundation
import OSLog
import SmartDesktopCore

/// 默认关闭且仅在 iTerm2 运行时执行轻量 AppleScript 的终端会话感知采集器。
public final class ITerm2Collector: SignalCollector, @unchecked Sendable {
    public let collectorId: String = CollectorsConstants.collectorIdITerm2

    private let processRunner: any ProcessRunnerProtocol
    private let isITerm2RunningProvider: @Sendable () -> Bool
    private let pollIntervalSeconds: TimeInterval
    private let logger = AppLogger.logger(for: .collectors)
    private let lock = NSLock()

    private var emitHandler: (@Sendable (CollectorSignal) -> Void)?
    private var pollTask: Task<Void, Never>?
    private var isPaused: Bool = false
    private var isRunning: Bool = false

    /// 使用子进程执行器、iTerm2 运行状态探测闭包与轮询间隔初始化采集器。
    public init(
        processRunner: any ProcessRunnerProtocol = LocalProcessRunner(),
        isITerm2RunningProvider: @escaping @Sendable () -> Bool = ITerm2Collector.isITerm2CurrentlyRunning,
        pollIntervalSeconds: TimeInterval = CollectorsConstants.iTerm2PollIntervalSeconds
    ) {
        self.processRunner = processRunner
        self.isITerm2RunningProvider = isITerm2RunningProvider
        self.pollIntervalSeconds = max(5.0, pollIntervalSeconds)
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

    /// 启动低频 30 秒轮询并立即执行一次受控的 iTerm2 会话目录采集。
    public func start(emit: @escaping @Sendable (CollectorSignal) -> Void) async {
        lock.withLock {
            emitHandler = emit
            isRunning = true
        }
        await refreshNow()
        startPollingLoop()
    }

    /// 停止低频轮询任务并清理信号回调句柄。
    public func stop() async {
        let currentTask = lock.withLock { () -> Task<Void, Never>? in
            isRunning = false
            emitHandler = nil
            let task = pollTask
            pollTask = nil
            return task
        }
        currentTask?.cancel()
    }

    /// 切换采集器暂停状态，暂停期间不再发起任何 AppleScript 查询。
    public func setPaused(_ paused: Bool) {
        lock.withLock { isPaused = paused }
    }

    /// 仅当 iTerm2 已在运行时查询其活跃会话工作目录并向事件总线发布路径集合。
    public func refreshNow() async {
        let context = lock.withLock { () -> (emit: (@Sendable (CollectorSignal) -> Void)?, active: Bool) in
            (emitHandler, isRunning && !isPaused)
        }
        guard context.active, let emit = context.emit else {
            return
        }
        guard isITerm2RunningProvider() else {
            emit(.iTermSessionsUpdated(paths: []))
            return
        }
        let paths = await queryActiveSessionPaths()
        emit(.iTermSessionsUpdated(paths: paths))
    }

    /// 直接调用 osascript 读取运行中 iTerm2 各会话的当前路径变量。
    private func queryActiveSessionPaths() async -> Set<String> {
        do {
            let output = try await processRunner.run(
                executablePath: CollectorsConstants.osascriptExecutablePath,
                arguments: ["-e", CollectorsConstants.iTerm2AppleScript],
                currentDirectoryURL: nil,
                timeoutSeconds: CollectorsConstants.iTermAppleScriptTimeoutSeconds
            )
            guard !output.timedOut && output.exitCode == 0 else {
                return []
            }
            return Self.parseSessionPathsOutput(output.stdout)
        } catch {
            logger.debug("iTerm2 session query failed: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    /// 启动按低频间隔执行 iTerm2 会话查询的可取消后台轮询协程。
    private func startPollingLoop() {
        let sleepNanos = UInt64(pollIntervalSeconds * Double(CollectorsConstants.nanosecondsPerSecond))
        let task = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: sleepNanos)
                guard !Task.isCancelled, let self else {
                    break
                }
                await self.refreshNow()
            }
        }
        let previous = lock.withLock { () -> Task<Void, Never>? in
            let old = pollTask
            pollTask = task
            return old
        }
        previous?.cancel()
    }
}
