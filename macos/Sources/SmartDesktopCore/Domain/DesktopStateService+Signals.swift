// 实现 DesktopStateService 的跨信号热度重排、简报保鲜、工作态追踪与活动滚动清理。
import Foundation
import OSLog

/// 为 DesktopStateService 扩展多源本地信号更新、系统状态同步与活动记录能力。
public extension DesktopStateService {
    /// 更新快照中的主题与无障碍状态并返回生效主题模型。
    @discardableResult
    func updateTheme(_ theme: ThemeState) -> ThemeState {
        snapshot.theme = theme
        snapshot.generatedAt = clock.nowTimestampMs()
        return theme
    }

    /// 更新快照中的窗口双态模式并返回生效窗口模式。
    @discardableResult
    func updateWindowMode(_ mode: WindowMode) -> WindowMode {
        snapshot.windowMode = mode
        snapshot.generatedAt = clock.nowTimestampMs()
        return mode
    }

    /// 刷新系统时间信号负载并更新快照时间戳。
    @discardableResult
    func refreshSystemTime() -> SystemTimeData {
        let systemTime = SystemTimeData.makeCurrent(nowDate: clock.now(), timeZone: timeZoneProvider())
        snapshot.signals.systemTime = systemTime
        snapshot.generatedAt = systemTime.now
        return systemTime
    }

    /// 记录最新前台应用切换并更新实时工作上下文状态。
    @discardableResult
    func updateWorkContext(bundleId: String, appName: String) -> WorkContextSnapshot {
        workContextTracker.recordActiveApp(
            bundleId: bundleId,
            appName: appName,
            atMs: clock.nowTimestampMs()
        )
    }

    /// 返回当前工作上下文的紧凑中文描述供规则简报、AI 简报与对话助手消费。
    func currentWorkContextSummary() -> String? {
        workContextTracker.currentSnapshot(atMs: clock.nowTimestampMs())?.summaryText
    }

    /// 根据安全动作中的路径或本地端口归因匹配对应的项目唯一标识。
    func projectIdMatching(action: SafeAction) -> String? {
        let projects = snapshot.signals.projectsRecent.items
        switch action {
        case let .openProjectEditor(projectPath, _):
            return Self.bestMatchingProject(forPath: projectPath, in: projects)?.id
        case let .openInITerm2(directoryPath):
            return Self.bestMatchingProject(forPath: directoryPath, in: projects)?.id
        case let .revealInFinder(filePath), let .quickLookFile(filePath):
            return Self.bestMatchingProject(forPath: filePath, in: projects)?.id
        case let .openInChrome(url):
            return Self.matchProjectByURL(url, in: projects)?.id
        case .copyText:
            return nil
        }
    }

    /// 合并实时采集的项目信号、按跨信号热度重排落库并按保鲜策略更新上下文简报。
    func updateProjectsSignal(
        _ items: [ProjectSignalItem]
    ) -> (projects: ProjectsRecentData, brief: ContextBriefData) {
        let timestampMs = clock.nowTimestampMs()
        let beforeContext = captureBriefContextIfNeeded(nowMs: timestampMs)
        let enriched = Self.enrichProjects(
            items,
            ports: snapshot.signals.portsListening.items,
            iTermPaths: activeITermPaths,
            linkedUrlsByProject: linkedUrlsByProjectId,
            nowMs: timestampMs,
            interactionCounts: recentProjectInteractionCounts(nowMs: timestampMs)
        )
        let records = enriched.map(ProjectRecord.init(signal:))
        let activeProjectIds = Set(records.map(\.id))
        linkedUrlsByProjectId = linkedUrlsByProjectId.filter { activeProjectIds.contains($0.key) }
        do {
            try projectRepository.upsertBatch(records)
            try projectRepository.deleteMissing(keepingIds: activeProjectIds)
        } catch {
            logger.error("Failed persisting projects batch: \(error.localizedDescription, privacy: .public)")
        }
        let projectsData = ProjectsRecentData(items: enriched, updatedAt: timestampMs)
        snapshot.signals.projectsRecent = projectsData
        let brief = rebuildAndPersistBriefIfNeeded(timestampMs: timestampMs, previousState: beforeContext)
        snapshot.generatedAt = timestampMs
        return (projectsData, brief)
    }

    /// 合并实时监听端口信号、回填项目端口并重算热度重排与按需更新上下文简报。
    func updatePortsSignal(
        _ items: [DevPortSignalItem]
    ) -> (ports: PortsListeningData, projects: ProjectsRecentData, brief: ContextBriefData) {
        let timestampMs = clock.nowTimestampMs()
        let beforeContext = captureBriefContextIfNeeded(nowMs: timestampMs)
        let knownProjects = snapshot.signals.projectsRecent.items
        let correlatedPorts = Self.correlatePorts(items, with: knownProjects)
        let enrichedProjects = Self.enrichProjects(
            knownProjects,
            ports: correlatedPorts,
            iTermPaths: activeITermPaths,
            linkedUrlsByProject: linkedUrlsByProjectId,
            nowMs: timestampMs,
            interactionCounts: recentProjectInteractionCounts(nowMs: timestampMs)
        )
        let portsData = PortsListeningData(items: correlatedPorts, updatedAt: timestampMs)
        let projectsData = ProjectsRecentData(items: enrichedProjects, updatedAt: timestampMs)
        snapshot.signals.portsListening = portsData
        snapshot.signals.projectsRecent = projectsData
        let brief = rebuildAndPersistBriefIfNeeded(timestampMs: timestampMs, previousState: beforeContext)
        snapshot.generatedAt = timestampMs
        return (portsData, projectsData, brief)
    }

    /// 更新临时收件箱信号并按新鲜度与保鲜策略更新上下文简报。
    func updateInboxSignal(
        _ items: [InboxSignalItem]
    ) -> (inbox: InboxRecentData, brief: ContextBriefData) {
        let timestampMs = clock.nowTimestampMs()
        let beforeContext = captureBriefContextIfNeeded(nowMs: timestampMs)
        let inboxData = InboxRecentData(items: items, updatedAt: timestampMs)
        snapshot.signals.inboxRecent = inboxData
        let brief = rebuildAndPersistBriefIfNeeded(timestampMs: timestampMs, previousState: beforeContext)
        snapshot.generatedAt = timestampMs
        return (inboxData, brief)
    }

    /// 合并实时采集的 Chrome 标签并将关联链接回填项目、重算综合热度与排序。
    func updateChromeSignal(
        _ items: [ChromeTabSignalItem]
    ) -> (chrome: ChromeRecentData, projects: ProjectsRecentData) {
        let timestampMs = clock.nowTimestampMs()
        let previousProjects = snapshot.signals.projectsRecent.items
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
            previousProjects,
            ports: snapshot.signals.portsListening.items,
            iTermPaths: activeITermPaths,
            linkedUrlsByProject: linkedUrlsByProjectId,
            nowMs: timestampMs,
            interactionCounts: recentProjectInteractionCounts(nowMs: timestampMs)
        )
        let changedRecords = Self.changedProjectRecordsForChromeUpdate(
            before: previousProjects,
            after: enrichedProjects
        )
        if !changedRecords.isEmpty {
            do {
                try projectRepository.upsertBatch(changedRecords)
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

    /// 更新 iTerm2 活跃会话目录集合并在项目状态或排位变化时返回最新项目信号。
    func updateITermSessions(_ paths: Set<String>) -> ProjectsRecentData? {
        activeITermPaths = paths
        let timestampMs = clock.nowTimestampMs()
        let previousItems = snapshot.signals.projectsRecent.items
        let enriched = Self.enrichProjects(
            previousItems,
            ports: snapshot.signals.portsListening.items,
            iTermPaths: paths,
            linkedUrlsByProject: linkedUrlsByProjectId,
            nowMs: timestampMs,
            interactionCounts: recentProjectInteractionCounts(nowMs: timestampMs)
        )
        guard enriched != previousItems else {
            return nil
        }
        let projectsData = ProjectsRecentData(items: enriched, updatedAt: timestampMs)
        snapshot.signals.projectsRecent = projectsData
        snapshot.generatedAt = timestampMs
        return projectsData
    }

    /// 追加单条脱敏活动事件记录至 SQLite 供后续热度与上下文分析使用。
    func recordActivity(source: String, entityKey: String?, summary: String) {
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

    /// 按每小时最多一次的节流节奏清理超过 14 天保留窗口的历史活动事件。
    @discardableResult
    func pruneExpiredActivitiesIfNeeded() -> Int {
        let nowMs = clock.nowTimestampMs()
        guard nowMs - lastActivityPruneAtMs >= CoreConstants.activityPruneMinIntervalMs else {
            return 0
        }
        lastActivityPruneAtMs = nowMs
        return pruneExpiredActivities()
    }

    /// 清理超过 14 天保留窗口的历史活动事件并返回清理记录条数。
    @discardableResult
    func pruneExpiredActivities() -> Int {
        let retentionMs = Int64(CoreConstants.activityRetentionDays) * CoreConstants.millisecondsPerDay
        let cutoffMs = max(0, clock.nowTimestampMs() - retentionMs)
        do {
            return try activityRepository.pruneOlderThan(cutoffMs: cutoffMs)
        } catch {
            logger.error("Failed pruning expired activity events: \(error.localizedDescription, privacy: .public)")
            return 0
        }
    }

    /// 查询近 72 小时内按项目标识分组的小组件交互次数映射用于项目综合热度加权。
    private func recentProjectInteractionCounts(nowMs: Int64) -> [String: Int] {
        let sinceMs = max(0, nowMs - CoreConstants.recentInteractionWindowMs)
        return (try? activityRepository.fetchEntityCounts(
            source: CoreConstants.activitySourceWidgetClick,
            sinceMs: sinceMs
        )) ?? [:]
    }

    /// 对比浏览器信号更新前后的项目列表，仅提取关联链接或热度分发生变化的待落库记录。
    private static func changedProjectRecordsForChromeUpdate(
        before: [ProjectSignalItem],
        after: [ProjectSignalItem]
    ) -> [ProjectRecord] {
        let previousById = Dictionary(uniqueKeysWithValues: before.map { ($0.id, $0) })
        return after.compactMap { current in
            if let previous = previousById[current.id],
               previous.linkedUrls == current.linkedUrls,
               previous.heatScore == current.heatScore {
                return nil
            }
            return ProjectRecord(signal: current)
        }
    }

    /// 仅在当前存在保鲜期内的 AI 简报时捕获信号更新前的上下文指纹，避免规则态多余过滤。
    private func captureBriefContextIfNeeded(nowMs: Int64) -> BriefContextFingerprint? {
        let currentBrief = snapshot.signals.contextBrief
        guard currentBrief.sourceMode != .rule,
              max(0, nowMs - currentBrief.generatedAt) < CoreConstants.briefAIFreshnessTTLMs else {
            return nil
        }
        return BriefContextFingerprint(fresh: filterCurrentFreshSignals(nowMs: nowMs))
    }

    /// 按统一新鲜度窗口提取当前快照四类信号的新鲜切片供指纹比对与规则简报共享复用。
    private func filterCurrentFreshSignals(nowMs: Int64) -> FreshBriefSignals {
        RuleContextBriefBuilder.filterFreshSignals(
            projects: snapshot.signals.projectsRecent.items,
            ports: snapshot.signals.portsListening.items,
            inbox: snapshot.signals.inboxRecent.items,
            chromeTabs: snapshot.signals.chromeRecent.items,
            nowMs: nowMs
        )
    }

    /// 判断当前快照中是否存在任意项目、端口、收件或浏览器原始信号。
    private func hasAnyRawBriefSignals() -> Bool {
        !snapshot.signals.projectsRecent.items.isEmpty
            || !snapshot.signals.portsListening.items.isEmpty
            || !snapshot.signals.inboxRecent.items.isEmpty
            || !snapshot.signals.chromeRecent.items.isEmpty
    }

    /// 保护未过期 AI 简报不被规则简报覆写，并在规则内容未变时避免伪造时间戳与重复写库。
    private func rebuildAndPersistBriefIfNeeded(
        timestampMs: Int64,
        previousState: BriefContextFingerprint?
    ) -> ContextBriefData {
        let currentBrief = snapshot.signals.contextBrief
        let afterFresh = filterCurrentFreshSignals(nowMs: timestampMs)
        let ageMs = max(0, timestampMs - currentBrief.generatedAt)
        if let previousState {
            let afterState = BriefContextFingerprint(fresh: afterFresh)
            if !afterState.hasMajorShift(comparedTo: previousState) {
                return currentBrief
            }
        }
        let candidate = briefBuilder.build(
            fresh: afterFresh,
            hasAnySignals: hasAnyRawBriefSignals(),
            workContextDescription: currentWorkContextSummary(),
            generatedAt: timestampMs
        )
        if currentBrief.sourceMode == .rule,
           currentBrief.summary == candidate.summary,
           currentBrief.workstreams == candidate.workstreams,
           ageMs < CoreConstants.briefAIFreshnessTTLMs {
            return currentBrief
        }
        snapshot.signals.contextBrief = candidate
        do {
            try activityRepository.saveContextSnapshot(candidate, modelUsed: CoreConstants.contextBriefRuleModelId)
            _ = try activityRepository.pruneContextSnapshots(keepLatest: CoreConstants.contextSnapshotKeepLatestCount)
        } catch {
            logger.error("Failed persisting context brief snapshot: \(error.localizedDescription, privacy: .public)")
        }
        return candidate
    }
}

/// 封装用于判定是否发生重大上下文切换的新鲜主项目、监听端口与当日收件指纹。
private struct BriefContextFingerprint: Equatable {
    let topFreshProjectId: String?
    let listeningPorts: Set<Int>
    let freshInboxIds: Set<String>

    /// 从新鲜信号切片提取用于判定上下文重大切换的轻量指纹。
    init(fresh: FreshBriefSignals) {
        topFreshProjectId = fresh.projects.first?.id
        listeningPorts = Set(fresh.ports.map(\.port))
        freshInboxIds = Set(fresh.inbox.map(\.id))
    }

    /// 判断当前指纹相对旧指纹是否出现了主项目切换、新监听端口或新增当日收件文件。
    func hasMajorShift(comparedTo previous: BriefContextFingerprint) -> Bool {
        if topFreshProjectId != previous.topFreshProjectId {
            return true
        }
        if !listeningPorts.subtracting(previous.listeningPorts).isEmpty {
            return true
        }
        return !freshInboxIds.subtracting(previous.freshInboxIds).isEmpty
    }
}
