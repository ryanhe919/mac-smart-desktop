// 实现 DesktopStateService 的实时信号聚合、主题窗口状态更新与活动事件滚动清理。
import Foundation
import OSLog

/// 为 DesktopStateService 扩展多源本地信号更新、系统状态同步与活动记录能力。
extension DesktopStateService {
    /// 更新快照中的主题与无障碍状态并返回生效主题模型。
    @discardableResult
    public func updateTheme(_ theme: ThemeState) -> ThemeState {
        snapshot.theme = theme
        snapshot.generatedAt = clock.nowTimestampMs()
        return theme
    }

    /// 更新快照中的窗口双态模式并返回生效窗口模式。
    @discardableResult
    public func updateWindowMode(_ mode: WindowMode) -> WindowMode {
        snapshot.windowMode = mode
        snapshot.generatedAt = clock.nowTimestampMs()
        return mode
    }

    /// 刷新系统时间信号负载并更新快照时间戳。
    @discardableResult
    public func refreshSystemTime() -> SystemTimeData {
        let systemTime = M0SnapshotStore.makeSystemTimeData(nowDate: clock.now(), timeZone: timeZoneProvider())
        snapshot.signals.systemTime = systemTime
        snapshot.generatedAt = systemTime.now
        return systemTime
    }

    /// 合并实时采集的项目信号、同步 SQLite 项目表并重算规则上下文简报。
    public func updateProjectsSignal(
        _ items: [ProjectSignalItem]
    ) -> (projects: ProjectsRecentData, brief: ContextBriefData) {
        let timestampMs = clock.nowTimestampMs()
        let enriched = Self.enrichProjects(
            items,
            ports: snapshot.signals.portsListening.items,
            iTermPaths: activeITermPaths,
            linkedUrlsByProject: linkedUrlsByProjectId
        )
        let records = enriched.map(ProjectRecord.init(signal:))
        do {
            try projectRepository.upsertBatch(records)
            try projectRepository.deleteMissing(keepingIds: Set(records.map(\.id)))
        } catch {
            logger.error("Failed persisting projects batch: \(error.localizedDescription, privacy: .public)")
        }
        let projectsData = ProjectsRecentData(items: enriched, updatedAt: timestampMs)
        snapshot.signals.projectsRecent = projectsData
        let brief = rebuildAndPersistBrief(timestampMs: timestampMs)
        snapshot.generatedAt = timestampMs
        return (projectsData, brief)
    }

    /// 合并实时监听端口信号、回填项目关联端口并重算规则上下文简报。
    public func updatePortsSignal(
        _ items: [DevPortSignalItem]
    ) -> (ports: PortsListeningData, projects: ProjectsRecentData, brief: ContextBriefData) {
        let timestampMs = clock.nowTimestampMs()
        let knownProjects = snapshot.signals.projectsRecent.items
        let correlatedPorts = Self.correlatePorts(items, with: knownProjects)
        let enrichedProjects = Self.enrichProjects(
            knownProjects,
            ports: correlatedPorts,
            iTermPaths: activeITermPaths,
            linkedUrlsByProject: linkedUrlsByProjectId
        )
        let portsData = PortsListeningData(items: correlatedPorts, updatedAt: timestampMs)
        let projectsData = ProjectsRecentData(items: enrichedProjects, updatedAt: timestampMs)
        snapshot.signals.portsListening = portsData
        snapshot.signals.projectsRecent = projectsData
        let brief = rebuildAndPersistBrief(timestampMs: timestampMs)
        snapshot.generatedAt = timestampMs
        return (portsData, projectsData, brief)
    }

    /// 更新临时收件箱信号并重算规则上下文简报。
    public func updateInboxSignal(
        _ items: [InboxSignalItem]
    ) -> (inbox: InboxRecentData, brief: ContextBriefData) {
        let timestampMs = clock.nowTimestampMs()
        let inboxData = InboxRecentData(items: items, updatedAt: timestampMs)
        snapshot.signals.inboxRecent = inboxData
        let brief = rebuildAndPersistBrief(timestampMs: timestampMs)
        snapshot.generatedAt = timestampMs
        return (inboxData, brief)
    }

    /// 合并实时采集的 Chrome 标签并将关联项目链接去重回填至项目表 linked_urls_json。
    public func updateChromeSignal(
        _ items: [ChromeTabSignalItem]
    ) -> (chrome: ChromeRecentData, projects: ProjectsRecentData) {
        let timestampMs = clock.nowTimestampMs()
        var urlsByProject: [String: [String]] = [:]
        for tab in items {
            guard let projectId = tab.projectId else {
                continue
            }
            urlsByProject[projectId, default: []].append(tab.url)
        }
        for (projectId, newUrls) in urlsByProject {
            let existing = linkedUrlsByProjectId[projectId] ?? []
            linkedUrlsByProjectId[projectId] = Self.mergeLinkedUrls(primary: newUrls, fallback: existing)
        }
        let enrichedProjects = Self.enrichProjects(
            snapshot.signals.projectsRecent.items,
            ports: snapshot.signals.portsListening.items,
            iTermPaths: activeITermPaths,
            linkedUrlsByProject: linkedUrlsByProjectId
        )
        let records = enrichedProjects.map(ProjectRecord.init(signal:))
        if !records.isEmpty {
            do {
                try projectRepository.upsertBatch(records)
            } catch {
                logger.error("Failed persisting project linked URLs: \(error.localizedDescription, privacy: .public)")
            }
        }
        let chromeData = ChromeRecentData(items: items, updatedAt: timestampMs)
        let projectsData = ProjectsRecentData(items: enrichedProjects, updatedAt: timestampMs)
        snapshot.signals.chromeRecent = chromeData
        snapshot.signals.projectsRecent = projectsData
        snapshot.generatedAt = timestampMs
        return (chromeData, projectsData)
    }

    /// 更新 iTerm2 活跃会话目录集合并在项目徽章状态变化时返回最新项目信号。
    public func updateITermSessions(_ paths: Set<String>) -> ProjectsRecentData? {
        activeITermPaths = paths
        let previousItems = snapshot.signals.projectsRecent.items
        let enriched = Self.enrichProjects(
            previousItems,
            ports: snapshot.signals.portsListening.items,
            iTermPaths: paths,
            linkedUrlsByProject: linkedUrlsByProjectId
        )
        guard enriched != previousItems else {
            return nil
        }
        let timestampMs = clock.nowTimestampMs()
        let projectsData = ProjectsRecentData(items: enriched, updatedAt: timestampMs)
        snapshot.signals.projectsRecent = projectsData
        snapshot.generatedAt = timestampMs
        return projectsData
    }

    /// 追加单条脱敏活动事件记录至 SQLite 供后续热度与上下文分析使用。
    public func recordActivity(source: String, entityKey: String?, summary: String) {
        let timestampMs = clock.nowTimestampMs()
        do {
            _ = try activityRepository.append(
                source: source,
                entityKey: entityKey,
                summary: summary,
                createdAt: timestampMs
            )
        } catch {
            logger.error("Failed recording activity event: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// 清理超过 14 天保留窗口的历史活动事件并返回清理记录条数。
    @discardableResult
    public func pruneExpiredActivities() -> Int {
        let retentionMs = Int64(CoreConstants.activityRetentionDays) * CoreConstants.millisecondsPerDay
        let cutoffMs = max(0, clock.nowTimestampMs() - retentionMs)
        do {
            return try activityRepository.pruneOlderThan(cutoffMs: cutoffMs)
        } catch {
            logger.error("Failed pruning expired activity events: \(error.localizedDescription, privacy: .public)")
            return 0
        }
    }

    /// 基于当前最新项目、端口与收件信号重算规则上下文简报并写入快照表。
    private func rebuildAndPersistBrief(timestampMs: Int64) -> ContextBriefData {
        let brief = briefBuilder.build(
            projects: snapshot.signals.projectsRecent.items,
            ports: snapshot.signals.portsListening.items,
            inbox: snapshot.signals.inboxRecent.items,
            generatedAt: timestampMs
        )
        snapshot.signals.contextBrief = brief
        do {
            try activityRepository.saveContextSnapshot(brief, modelUsed: CoreConstants.contextBriefRuleModelId)
        } catch {
            logger.error("Failed persisting context brief snapshot: \(error.localizedDescription, privacy: .public)")
        }
        return brief
    }

    /// 将监听端口、iTerm2 活跃路径与 Chrome 关联链接归属信息叠加到项目信号列表中。
    static func enrichProjects(
        _ projects: [ProjectSignalItem],
        ports: [DevPortSignalItem],
        iTermPaths: Set<String>,
        linkedUrlsByProject: [String: [String]] = [:]
    ) -> [ProjectSignalItem] {
        projects.map { project in
            let matching = ports.filter { portMatchesProject($0, project: project) }.map(\.port)
            let matchedPorts = Array(Set(matching)).sorted()
            let hasITerm = iTermPaths.contains { pathMatchesRoot($0, rootPath: project.rootPath) }
            let mergedUrls = mergeLinkedUrls(
                primary: linkedUrlsByProject[project.id] ?? [],
                fallback: project.linkedUrls
            )
            return ProjectSignalItem(
                id: project.id,
                name: project.name,
                rootPath: project.rootPath,
                gitBranch: project.gitBranch,
                dirtyCount: project.dirtyCount,
                aheadCount: project.aheadCount,
                lastCommitMsg: project.lastCommitMsg,
                lastCommitAt: project.lastCommitAt,
                lastActiveAt: project.lastActiveAt,
                heatScore: project.heatScore,
                activePorts: matchedPorts,
                hasITermSession: hasITerm,
                linkedUrls: mergedUrls,
                preferredIde: project.preferredIde
            )
        }
    }

    /// 合并主备项目关联链接列表，按首次出现顺序去重并截断至最多四条。
    static func mergeLinkedUrls(primary: [String], fallback: [String]) -> [String] {
        var result: [String] = []
        var seen: Set<String> = []
        for url in primary + fallback {
            guard !url.isEmpty, seen.insert(url).inserted else {
                continue
            }
            result.append(url)
            if result.count >= CoreConstants.maxProjectLinkedUrls {
                break
            }
        }
        return result
    }

    /// 按最长目录前缀将实时监听端口的工作目录归属到已知代码项目。
    static func correlatePorts(
        _ ports: [DevPortSignalItem],
        with projects: [ProjectSignalItem]
    ) -> [DevPortSignalItem] {
        ports.map { port in
            guard let cwd = port.cwd,
                  let matched = bestMatchingProject(forPath: cwd, in: projects) else {
                return port
            }
            return DevPortSignalItem(
                port: port.port,
                pid: port.pid,
                processName: port.processName,
                framework: port.framework,
                url: port.url,
                cwd: cwd,
                projectId: matched.id,
                projectName: matched.name
            )
        }
    }

    /// 判断单条端口信号是否已归属或工作目录落在目标项目根目录下。
    private static func portMatchesProject(_ port: DevPortSignalItem, project: ProjectSignalItem) -> Bool {
        if port.projectId == project.id {
            return true
        }
        return port.cwd.map { pathMatchesRoot($0, rootPath: project.rootPath) } ?? false
    }

    /// 按最长根目录前缀查找包含指定工作目录的最佳匹配项目。
    private static func bestMatchingProject(
        forPath path: String,
        in projects: [ProjectSignalItem]
    ) -> ProjectSignalItem? {
        projects
            .filter { pathMatchesRoot(path, rootPath: $0.rootPath) }
            .max { $0.rootPath.count < $1.rootPath.count }
    }

    /// 判断目标路径是否等于指定项目根目录或位于其子目录下。
    private static func pathMatchesRoot(_ path: String, rootPath: String) -> Bool {
        let normalizedPath = trimTrailingSlash(path)
        let normalizedRoot = trimTrailingSlash(rootPath)
        return normalizedPath == normalizedRoot || normalizedPath.hasPrefix(normalizedRoot + "/")
    }

    /// 移除非根路径末尾多余的斜杠以便规范前缀比对。
    private static func trimTrailingSlash(_ path: String) -> String {
        (path.count > 1 && path.hasSuffix("/")) ? String(path.dropLast()) : path
    }
}
