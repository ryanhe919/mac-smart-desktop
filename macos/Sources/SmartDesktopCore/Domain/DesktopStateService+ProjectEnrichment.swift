// 扩展 DesktopStateService 提供跨信号项目热度融合重排、端口归属与路径链接匹配纯函数。
import Foundation

/// 为 DesktopStateService 扩展项目跨信号融合评分、端口关联及动作归因匹配能力。
extension DesktopStateService {
    /// 将端口、终端、链接与交互融合进项目信号，并在提供当前时间时重算热度与降序重排。
    static func enrichProjects(
        _ projects: [ProjectSignalItem],
        ports: [DevPortSignalItem],
        iTermPaths: Set<String>,
        linkedUrlsByProject: [String: [String]] = [:],
        nowMs: Int64? = nil,
        interactionCounts: [String: Int] = [:]
    ) -> [ProjectSignalItem] {
        let enriched = projects.map { project in
            enrichSingleProject(
                project,
                ports: ports,
                iTermPaths: iTermPaths,
                linkedUrlsByProject: linkedUrlsByProject,
                nowMs: nowMs,
                interactionCount: interactionCounts[project.id] ?? 0
            )
        }
        guard nowMs != nil else {
            return enriched
        }
        return enriched.sorted { lhs, rhs in
            if lhs.heatScore != rhs.heatScore {
                return lhs.heatScore > rhs.heatScore
            }
            if lhs.lastActiveAt != rhs.lastActiveAt {
                return lhs.lastActiveAt > rhs.lastActiveAt
            }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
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

    /// 按最长目录前缀将实时监听端口的工作目录归属到已知代码项目，已精准匹配项直接跳过重复扫描。
    static func correlatePorts(
        _ ports: [DevPortSignalItem],
        with projects: [ProjectSignalItem]
    ) -> [DevPortSignalItem] {
        guard !ports.isEmpty, !projects.isEmpty else {
            return ports
        }
        let projectsById = Dictionary(uniqueKeysWithValues: projects.map { ($0.id, $0) })
        return ports.map { port in
            if isPortCleanlyMatched(port, projectsById: projectsById) {
                return port
            }
            guard let cwd = port.cwd,
                  let matched = bestMatchingProject(forPath: cwd, in: projects) else {
                return port
            }
            if port.projectId == matched.id, port.projectName == matched.name {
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

    /// 判断端口记录是否已经与已知项目标识、名称及根目录精准匹配无需重新扫描。
    private static func isPortCleanlyMatched(
        _ port: DevPortSignalItem,
        projectsById: [String: ProjectSignalItem]
    ) -> Bool {
        guard let projectId = port.projectId,
              let projectName = port.projectName,
              let matched = projectsById[projectId],
              matched.name == projectName else {
            return false
        }
        guard let cwd = port.cwd else {
            return true
        }
        return pathMatchesRoot(cwd, rootPath: matched.rootPath)
    }

    /// 按已关联 URL 或本地监听端口反查对应代码项目。
    static func matchProjectByURL(_ urlString: String, in projects: [ProjectSignalItem]) -> ProjectSignalItem? {
        if let direct = projects.first(where: { $0.linkedUrls.contains(urlString) }) {
            return direct
        }
        guard let components = URLComponents(string: urlString),
              let port = components.port else {
            return nil
        }
        return projects.first { $0.activePorts.contains(port) }
    }

    /// 按最长根目录前缀查找包含指定工作目录的最佳匹配项目。
    static func bestMatchingProject(
        forPath path: String,
        in projects: [ProjectSignalItem]
    ) -> ProjectSignalItem? {
        projects
            .filter { pathMatchesRoot(path, rootPath: $0.rootPath) }
            .max { $0.rootPath.count < $1.rootPath.count }
    }

    /// 融合单个项目的端口、终端、关联链接与近期交互并按需重算综合热度分。
    private static func enrichSingleProject(
        _ project: ProjectSignalItem,
        ports: [DevPortSignalItem],
        iTermPaths: Set<String>,
        linkedUrlsByProject: [String: [String]],
        nowMs: Int64?,
        interactionCount: Int
    ) -> ProjectSignalItem {
        let matching = ports.filter { portMatchesProject($0, project: project) }.map(\.port)
        let matchedPorts = Array(Set(matching)).sorted()
        let hasITerm = iTermPaths.contains { pathMatchesRoot($0, rootPath: project.rootPath) }
        let mergedUrls = mergeLinkedUrls(
            primary: linkedUrlsByProject[project.id] ?? [],
            fallback: project.linkedUrls
        )
        let computedHeat = resolveProjectHeat(
            project: project,
            matchedPorts: matchedPorts,
            hasITerm: hasITerm,
            hasLinkedUrls: !mergedUrls.isEmpty,
            nowMs: nowMs,
            interactionCount: interactionCount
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
            heatScore: computedHeat,
            activePorts: matchedPorts,
            hasITermSession: hasITerm,
            linkedUrls: mergedUrls,
            preferredIde: project.preferredIde
        )
    }

    /// 在提供当前时间戳时通过统一热度模型重算并舍入项目综合热度分。
    private static func resolveProjectHeat(
        project: ProjectSignalItem,
        matchedPorts: [Int],
        hasITerm: Bool,
        hasLinkedUrls: Bool,
        nowMs: Int64?,
        interactionCount: Int
    ) -> Double {
        guard let nowMs else {
            return project.heatScore
        }
        let rawHeat = AutoPlanner.computeProjectHeat(
            lastActiveAt: project.lastActiveAt,
            nowMs: nowMs,
            dirtyCount: project.dirtyCount,
            hasActivePort: !matchedPorts.isEmpty,
            hasITermSession: hasITerm,
            recentInteractionCount: interactionCount,
            aheadCount: project.aheadCount,
            hasLinkedUrls: hasLinkedUrls
        )
        return (rawHeat * CoreConstants.discoveredProjectHeatRounding).rounded()
            / CoreConstants.discoveredProjectHeatRounding
    }

    /// 判断单条端口信号是否已归属或工作目录落在目标项目根目录下。
    private static func portMatchesProject(_ port: DevPortSignalItem, project: ProjectSignalItem) -> Bool {
        if port.projectId == project.id {
            return true
        }
        return port.cwd.map { pathMatchesRoot($0, rootPath: project.rootPath) } ?? false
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
