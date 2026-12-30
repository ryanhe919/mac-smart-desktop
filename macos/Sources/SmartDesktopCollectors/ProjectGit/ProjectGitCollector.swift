// 监听授权工作区目录变更并以受控深度与有界并发采集本地 Git 仓库真实活跃度与状态。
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
    private var lastFSEventByPath: [String: Int64] = [:]
    private var lastEmittedProjects: [ProjectSignalItem]?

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
            lastEmittedProjects = nil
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
            lastEmittedProjects = nil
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
            lastEmittedProjects = nil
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

    /// 立即扫描全部工作区内的 Git 仓库并在项目摘要发生实质变化时发布最新列表。
    public func refreshNow() async {
        let context = lock.withLock { () -> ([URL], (@Sendable (CollectorSignal) -> Void)?, Bool) in
            (workspaceRoots, emitHandler, isRunning && !isPaused)
        }
        guard context.2, let emit = context.1 else {
            return
        }
        let items = await scanWorkspaceRoots(context.0)
        let shouldEmit = lock.withLock { () -> Bool in
            guard lastEmittedProjects != items else {
                return false
            }
            lastEmittedProjects = items
            return true
        }
        if shouldEmit {
            emit(.projectsUpdated(items))
        }
    }

    /// 以有界并发扫描指定工作区目录集合中全部本地 Git 仓库并返回按热度降序排列的项目信号。
    public func scanWorkspaceRoots(_ roots: [URL]) async -> [ProjectSignalItem] {
        let repositories = discoverGitRepositories(in: roots)
        let nowMs = clock.nowTimestampMs()
        let results = await inspectRepositoriesBounded(repositories, nowMs: nowMs)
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
            .map(\.self)
    }

    /// 限制并发度上限并发检查多个 Git 仓库，兼顾扫描吞吐与低系统负载。
    private func inspectRepositoriesBounded(
        _ repositories: [URL],
        nowMs: Int64
    ) async -> [ProjectSignalItem] {
        guard !repositories.isEmpty else {
            return []
        }
        let maxConcurrency = max(1, CollectorsConstants.maxConcurrentGitInspections)
        var results: [ProjectSignalItem] = []
        await withTaskGroup(of: ProjectSignalItem?.self) { group in
            var nextIndex = 0
            while nextIndex < min(maxConcurrency, repositories.count) {
                let repoURL = repositories[nextIndex]
                nextIndex += 1
                group.addTask { await self.inspectRepository(at: repoURL, nowMs: nowMs) }
            }
            for await item in group {
                if let item {
                    results.append(item)
                }
                if !Task.isCancelled, nextIndex < repositories.count {
                    let repoURL = repositories[nextIndex]
                    nextIndex += 1
                    group.addTask { await self.inspectRepository(at: repoURL, nowMs: nowMs) }
                }
            }
        }
        return results
    }

    /// 在受控深度二以内发现所有授权工作区包含 .git 标记的去重仓库路径并在命中 .git 时立即停止下钻。
    private func discoverGitRepositories(in roots: [URL]) -> [URL] {
        var seenPaths: Set<String> = []
        var repositories: [URL] = []
        for root in roots {
            let standardizedRoot = root.standardizedFileURL
            guard fileSystem.directoryExists(atPath: standardizedRoot.path) else {
                continue
            }
            collectRepositories(
                at: standardizedRoot,
                remainingDepth: CollectorsConstants.maxGitDiscoveryDepth,
                seenPaths: &seenPaths,
                into: &repositories
            )
        }
        return repositories
    }

    /// 按剩余允许深度递归发现 Git 仓库，命中 .git 立即停止下钻并跳过忽略目录。
    private func collectRepositories(
        at directoryURL: URL,
        remainingDepth: Int,
        seenPaths: inout Set<String>,
        into repositories: inout [URL]
    ) {
        if hasGitMarker(at: directoryURL) {
            if seenPaths.insert(directoryURL.path).inserted {
                repositories.append(directoryURL)
            }
            return
        }
        guard remainingDepth > 0,
              let children = try? fileSystem.contentsOfDirectory(at: directoryURL, includingHidden: false) else {
            return
        }
        for child in children {
            let standardizedChild = child.standardizedFileURL
            guard !CollectorsConstants.defaultIgnoredDirectories.contains(standardizedChild.lastPathComponent),
                  let attrs = try? fileSystem.attributes(at: standardizedChild),
                  attrs.isDirectory,
                  !attrs.isPackage else {
                continue
            }
            collectRepositories(
                at: standardizedChild,
                remainingDepth: remainingDepth - 1,
                seenPaths: &seenPaths,
                into: &repositories
            )
        }
    }

    /// 对单个 Git 仓库执行只读 status 与 log 命令并融合真实 mtime 与 FSEvents 计算准确活跃度。
    private func inspectRepository(at repoURL: URL, nowMs: Int64) async -> ProjectSignalItem? {
        let rootPath = repoURL.standardizedFileURL.path
        let statusOutput = await runGitCommand(args: CollectorsConstants.gitStatusArgs, repoPath: rootPath)
        let logOutput = await runGitCommand(args: CollectorsConstants.gitLogArgs, repoPath: rootPath)
        let statusSummary = statusOutput.map(ProjectGitParser.parseGitStatusOutput)
            ?? GitStatusSummary(branch: ProjectDiscovery.readGitBranch(in: repoURL), dirtyCount: 0, aheadCount: 0)
        let logSummary = logOutput.map(ProjectGitParser.parseGitLogOutput)
            ?? GitLogSummary(lastCommitAtMs: nil, lastCommitMsg: nil)
        let lastActiveAt = resolveRealLastActiveAt(
            repoURL: repoURL,
            rootPath: rootPath,
            statusOutput: statusOutput,
            lastCommitAtMs: logSummary.lastCommitAtMs
        )
        let heat = ProjectGitParser.computeHeatScore(
            lastActiveAtMs: lastActiveAt,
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
            lastActiveAt: lastActiveAt,
            heatScore: heat,
            activePorts: [],
            hasITermSession: false,
            linkedUrls: [],
            preferredIde: nil
        )
    }

    /// 综合目录、最近提交、.git/index、采样脏文件 mtime 与 FSEvents 触发时间求真实最近活跃时刻。
    private func resolveRealLastActiveAt(
        repoURL: URL,
        rootPath: String,
        statusOutput: String?,
        lastCommitAtMs: Int64?
    ) -> Int64 {
        let dirModifiedMs = modifiedAtMs(for: repoURL)
        let indexModifiedMs = gitIndexModifiedAtMs(in: repoURL)
        let dirtyModifiedMs = sampleDirtyFilesModifiedAtMs(in: repoURL, statusOutput: statusOutput)
        let fsEventMs = latestFSEventMs(forRepoPath: rootPath)
        return max(dirModifiedMs, lastCommitAtMs ?? 0, indexModifiedMs, dirtyModifiedMs, fsEventMs)
    }

    /// 读取普通仓库或工作树 .git/index 文件的修改毫秒时间戳。
    private func gitIndexModifiedAtMs(in repoURL: URL) -> Int64 {
        let gitEntryURL = repoURL.appendingPathComponent(CoreConstants.gitDirectoryName)
        if fileSystem.directoryExists(atPath: gitEntryURL.path) {
            return modifiedAtMs(for: gitEntryURL.appendingPathComponent(CollectorsConstants.gitIndexFileName))
        }
        guard let pointer = try? fileSystem.readUTF8String(at: gitEntryURL) else {
            return 0
        }
        let trimmed = pointer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix(CoreConstants.gitDirPointerPrefix) else {
            return 0
        }
        let rawDir = String(trimmed.dropFirst(CoreConstants.gitDirPointerPrefix.count))
        let gitDirURL = URL(fileURLWithPath: rawDir, relativeTo: repoURL).standardizedFileURL
        return modifiedAtMs(for: gitDirURL.appendingPathComponent(CollectorsConstants.gitIndexFileName))
    }

    /// 读取 git status 返回的前若干条脏文件的最新真实磁盘修改毫秒时间戳。
    private func sampleDirtyFilesModifiedAtMs(in repoURL: URL, statusOutput: String?) -> Int64 {
        guard let statusOutput else {
            return 0
        }
        let relativePaths = ProjectGitParser.extractDirtyRelativePaths(
            from: statusOutput,
            limit: CollectorsConstants.maxDirtyFilesToStat
        )
        var latestMs: Int64 = 0
        for relativePath in relativePaths {
            let fileURL = repoURL.appendingPathComponent(relativePath)
            latestMs = max(latestMs, modifiedAtMs(for: fileURL))
        }
        return latestMs
    }

    /// 读取单个文件或目录属性中的修改毫秒时间戳，不可读时返回零。
    private func modifiedAtMs(for url: URL) -> Int64 {
        guard let modifiedAt = (try? fileSystem.attributes(at: url))?.modifiedAt else {
            return 0
        }
        return SystemClock.timestampMs(from: modifiedAt)
    }

    /// 记录 FSEvents 上报的变更路径时间戳供后续精准回填仓库真实活跃时刻。
    private func recordFSEventPaths(_ paths: [String]) {
        let nowMs = clock.nowTimestampMs()
        lock.withLock {
            for rawPath in paths {
                let normalized = URL(fileURLWithPath: rawPath).standardizedFileURL.path
                lastFSEventByPath[normalized] = nowMs
            }
            if lastFSEventByPath.count > CollectorsConstants.maxTrackedFSEventPaths {
                let retained = lastFSEventByPath
                    .sorted { $0.value > $1.value }
                    .prefix(CollectorsConstants.retainedFSEventPaths)
                    .map { ($0.key, $0.value) }
                lastFSEventByPath = Dictionary(uniqueKeysWithValues: retained)
            }
        }
    }

    /// 查找指定仓库根路径下最近一次 FSEvents 文件变更触发的毫秒时间戳。
    private func latestFSEventMs(forRepoPath rootPath: String) -> Int64 {
        let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
        return lock.withLock {
            var latest: Int64 = 0
            for (path, ts) in lastFSEventByPath where path == rootPath || path.hasPrefix(prefix) {
                if ts > latest {
                    latest = ts
                }
            }
            return latest
        }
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
            guard !output.timedOut, output.exitCode == 0 else {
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

    /// 按最新工作区目录列表重建并启动带 3 秒去抖与路径追踪的 FSEvents 监听器。
    private func restartWatcher(for roots: [URL]) {
        let existingPaths = roots
            .map(\.standardizedFileURL.path)
            .filter { fileSystem.directoryExists(atPath: $0) }
        let newWatcher = DirectoryWatcher(
            label: "project-git",
            debounceSeconds: CollectorsConstants.gitDebounceSeconds,
            ignoredSegments: CollectorsConstants.defaultIgnoredDirectories,
            onChangedPaths: { [weak self] paths in
                self?.recordFSEventPaths(paths)
            },
            onChange: { [weak self] in
                self?.scheduleDebouncedRefresh()
            }
        )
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
