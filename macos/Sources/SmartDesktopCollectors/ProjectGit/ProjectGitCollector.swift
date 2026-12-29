// 监听授权工作区目录变更并通过安全子进程采集本地 Git 仓库实时状态与热度。
import AppKit
import Foundation
import OSLog
import SmartDesktopCore

/// 基于 FSEvents、系统唤醒事件与只读 Git 命令持续采集工作区项目实时画像。
public final class ProjectGitCollector: SignalCollector, @unchecked Sendable {
    public let collectorId: String = CollectorsConstants.collectorIdProjectGit

    private let processRunner: any ProcessRunnerProtocol
    private let fileSystem: any FileSystemProtocol
    private let clock: any ClockProtocol
    private let logger = AppLogger.logger(for: .collectors)
    private let lock = NSLock()

    private var workspaceRoots: [URL]
    private var emitHandler: (@Sendable (CollectorSignal) -> Void)?
    private var watcher: DirectoryWatcher?
    private var wakeObserver: (any NSObjectProtocol)?
    private var isPaused: Bool = false
    private var isRunning: Bool = false
    private var scanTask: Task<Void, Never>?

    /// 使用授权工作区根目录列表与外部进程、文件系统、时钟依赖初始化项目采集器。
    public init(
        workspaceRoots: [URL],
        processRunner: any ProcessRunnerProtocol = LocalProcessRunner(),
        fileSystem: any FileSystemProtocol = LocalFileSystem(),
        clock: any ClockProtocol = SystemClock()
    ) {
        self.workspaceRoots = workspaceRoots
        self.processRunner = processRunner
        self.fileSystem = fileSystem
        self.clock = clock
    }

    /// 代理调用纯函数解析 git status --porcelain=v2 --branch 输出便于单元测试复用。
    public static func parseGitStatusOutput(_ output: String) -> GitStatusSummary {
        ProjectGitParser.parseGitStatusOutput(output)
    }

    /// 代理调用纯函数解析 git log -1 输出便于单元测试复用。
    public static func parseGitLogOutput(_ output: String) -> GitLogSummary {
        ProjectGitParser.parseGitLogOutput(output)
    }

    /// 启动目录监听流、休眠唤醒监听并立即执行一次全量 Git 仓库扫描。
    public func start(emit: @escaping @Sendable (CollectorSignal) -> Void) async {
        let rootsToWatch = lock.withLock { () -> [URL] in
            emitHandler = emit
            isRunning = true
            return workspaceRoots
        }
        restartWatcher(for: rootsToWatch)
        installWakeObserver()
        await refreshNow()
    }

    /// 停止目录监听流、移除唤醒观察者并取消正在进行的后台扫描任务。
    public func stop() async {
        let resources = lock.withLock { () -> (DirectoryWatcher?, (any NSObjectProtocol)?, Task<Void, Never>?) in
            isRunning = false
            emitHandler = nil
            let currentWatcher = watcher
            let currentObserver = wakeObserver
            let currentTask = scanTask
            watcher = nil
            wakeObserver = nil
            scanTask = nil
            return (currentWatcher, currentObserver, currentTask)
        }
        resources.0?.stop()
        if let observer = resources.1 {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        resources.2?.cancel()
    }

    /// 动态更新监控的工作区根目录列表，运行态下热重启目录监听并立即重扫。
    public func updateWorkspaceRoots(_ roots: [URL]) async {
        let running = lock.withLock { () -> Bool in
            workspaceRoots = roots
            return isRunning
        }
        guard running else {
            return
        }
        restartWatcher(for: roots)
        await refreshNow()
    }

    /// 切换采集器暂停状态，暂停期间跳过定时与文件变更触发的扫描。
    public func setPaused(_ paused: Bool) {
        lock.withLock { isPaused = paused }
    }

    /// 立即扫描全部工作区内的 Git 仓库并向事件总线发布最新活跃项目列表。
    public func refreshNow() async {
        let context = lock.withLock { () -> ([URL], (@Sendable (CollectorSignal) -> Void)?, Bool) in
            (workspaceRoots, emitHandler, isRunning && !isPaused)
        }
        guard context.2, let emit = context.1 else {
            return
        }
        let items = await scanWorkspaceRoots(context.0)
        emit(.projectsUpdated(items))
    }

    /// 扫描指定工作区目录集合中全部本地 Git 仓库并返回按热度降序排列的项目信号。
    public func scanWorkspaceRoots(_ roots: [URL]) async -> [ProjectSignalItem] {
        let repositories = discoverGitRepositories(in: roots)
        let nowMs = clock.nowTimestampMs()
        var results: [ProjectSignalItem] = []
        for repoURL in repositories {
            if Task.isCancelled {
                break
            }
            if let item = await inspectRepository(at: repoURL, nowMs: nowMs) {
                results.append(item)
            }
        }
        return results
            .sorted { lhs, rhs in
                if lhs.heatScore != rhs.heatScore {
                    return lhs.heatScore > rhs.heatScore
                }
                if lhs.lastActiveAt != rhs.lastActiveAt {
                    return lhs.lastActiveAt > rhs.lastActiveAt
                }
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
            .prefix(CollectorsConstants.maxProjectsCount)
            .map { $0 }
    }

    /// 发现所有授权工作区自身或其直接子目录中包含 .git 标记的去重仓库路径列表。
    private func discoverGitRepositories(in roots: [URL]) -> [URL] {
        var seenPaths: Set<String> = []
        var repositories: [URL] = []
        for root in roots {
            let standardizedRoot = root.standardizedFileURL
            guard fileSystem.directoryExists(atPath: standardizedRoot.path) else {
                continue
            }
            if hasGitMarker(at: standardizedRoot) && seenPaths.insert(standardizedRoot.path).inserted {
                repositories.append(standardizedRoot)
                continue
            }
            guard let children = try? fileSystem.contentsOfDirectory(
                at: standardizedRoot,
                includingHidden: false
            ) else {
                continue
            }
            for child in children {
                let standardizedChild = child.standardizedFileURL
                guard !CollectorsConstants.defaultIgnoredDirectories.contains(standardizedChild.lastPathComponent),
                      let attrs = try? fileSystem.attributes(at: standardizedChild),
                      attrs.isDirectory,
                      !attrs.isPackage,
                      hasGitMarker(at: standardizedChild),
                      seenPaths.insert(standardizedChild.path).inserted else {
                    continue
                }
                repositories.append(standardizedChild)
            }
        }
        return repositories
    }

    /// 对单个 Git 仓库执行只读 status 与 log 命令并组装完整项目信号条目。
    private func inspectRepository(at repoURL: URL, nowMs: Int64) async -> ProjectSignalItem? {
        let rootPath = repoURL.standardizedFileURL.path
        let statusOutput = await runGitCommand(args: CollectorsConstants.gitStatusArgs, repoPath: rootPath)
        let logOutput = await runGitCommand(args: CollectorsConstants.gitLogArgs, repoPath: rootPath)
        let statusSummary = statusOutput.map(ProjectGitParser.parseGitStatusOutput)
            ?? GitStatusSummary(branch: ProjectDiscovery.readGitBranch(in: repoURL), dirtyCount: 0, aheadCount: 0)
        let logSummary = logOutput.map(ProjectGitParser.parseGitLogOutput)
            ?? GitLogSummary(lastCommitAtMs: nil, lastCommitMsg: nil)
        let modifiedDate = (try? fileSystem.attributes(at: repoURL))?.modifiedAt
        let dirModifiedMs = modifiedDate.map { SystemClock.timestampMs(from: $0) } ?? 0
        let lastActiveAt = max(dirModifiedMs, logSummary.lastCommitAtMs ?? 0)
        let effectiveActiveAt = lastActiveAt > 0 ? lastActiveAt : nowMs
        let heat = ProjectGitParser.computeHeatScore(
            lastActiveAtMs: effectiveActiveAt,
            lastCommitAtMs: logSummary.lastCommitAtMs,
            dirtyCount: statusSummary.dirtyCount,
            aheadCount: statusSummary.aheadCount,
            nowMs: nowMs
        )
        return ProjectSignalItem(
            id: ProjectGitParser.stableProjectId(for: rootPath),
            name: repoURL.lastPathComponent,
            rootPath: rootPath,
            gitBranch: statusSummary.branch,
            dirtyCount: statusSummary.dirtyCount,
            aheadCount: statusSummary.aheadCount,
            lastCommitMsg: logSummary.lastCommitMsg,
            lastCommitAt: logSummary.lastCommitAtMs,
            lastActiveAt: effectiveActiveAt,
            heatScore: heat,
            activePorts: [],
            hasITermSession: false,
            linkedUrls: [],
            preferredIde: nil
        )
    }

    /// 直接通过二进制参数数组运行只读 git 子命令并在失败或超时时返回空值。
    private func runGitCommand(args: [String], repoPath: String) async -> String? {
        do {
            let output = try await processRunner.run(
                executablePath: CollectorsConstants.gitExecutablePath,
                arguments: ["-C", repoPath] + args,
                currentDirectoryURL: nil,
                timeoutSeconds: CollectorsConstants.gitCommandTimeoutSeconds
            )
            guard !output.timedOut && output.exitCode == 0 else {
                return nil
            }
            return output.stdout
        } catch {
            logger.debug("Git command failed for repository: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// 判断目录中是否存在普通 .git 目录或工作树 .git 指针文件。
    private func hasGitMarker(at directoryURL: URL) -> Bool {
        let markerPath = directoryURL.appendingPathComponent(CoreConstants.gitDirectoryName).path
        return fileSystem.fileExists(atPath: markerPath)
    }

    /// 按最新工作区目录列表重建并启动带 3 秒去抖的 FSEvents 监听器。
    private func restartWatcher(for roots: [URL]) {
        let existingPaths = roots
            .map { $0.standardizedFileURL.path }
            .filter { fileSystem.directoryExists(atPath: $0) }
        let newWatcher = DirectoryWatcher(
            label: "project-git",
            debounceSeconds: CollectorsConstants.gitDebounceSeconds,
            ignoredSegments: CollectorsConstants.defaultIgnoredDirectories
        ) { [weak self] in
            self?.scheduleDebouncedRefresh()
        }
        let oldWatcher = lock.withLock { () -> DirectoryWatcher? in
            let previous = watcher
            watcher = newWatcher
            return previous
        }
        oldWatcher?.stop()
        newWatcher.start(paths: existingPaths)
    }

    /// 注册系统休眠唤醒通知以在唤醒后立即刷新工作区项目状态。
    private func installWakeObserver() {
        let observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.scheduleDebouncedRefresh()
        }
        let previous = lock.withLock { () -> (any NSObjectProtocol)? in
            let old = wakeObserver
            wakeObserver = observer
            return old
        }
        if let previous {
            NSWorkspace.shared.notificationCenter.removeObserver(previous)
        }
    }

    /// 取消旧的未完成后台扫描并派发新一轮非阻塞全量项目刷新任务。
    private func scheduleDebouncedRefresh() {
        let nextTask = Task<Void, Never> { [weak self] in
            await self?.refreshNow()
        }
        let previous = lock.withLock { () -> Task<Void, Never>? in
            let old = scanTask
            scanTask = nextTask
            return old
        }
        previous?.cancel()
    }
}
