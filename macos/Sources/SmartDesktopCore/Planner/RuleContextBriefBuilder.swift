// 基于严格新鲜度窗口过滤后的本地实时信号与工作态生成确定性精炼中文上下文简报。
import Foundation

/// 封装经严格新鲜度窗口过滤后的项目、端口、收件与浏览器标签信号切片。
public struct FreshBriefSignals: Sendable, Equatable {
    public let projects: [ProjectSignalItem]
    public let ports: [DevPortSignalItem]
    public let inbox: [InboxSignalItem]
    public let chromeTabs: [ChromeTabSignalItem]

    /// 判断过滤后是否不存在任何当前新鲜活跃的工作流信号。
    public var isEmpty: Bool {
        projects.isEmpty && ports.isEmpty && inbox.isEmpty && chromeTabs.isEmpty
    }

    /// 使用新鲜度过滤后的四类信号切片初始化聚合结构。
    public init(
        projects: [ProjectSignalItem],
        ports: [DevPortSignalItem],
        inbox: [InboxSignalItem],
        chromeTabs: [ChromeTabSignalItem]
    ) {
        self.projects = projects
        self.ports = ports
        self.inbox = inbox
        self.chromeTabs = chromeTabs
    }
}

/// 无大模型依赖的规则上下文简报生成器，仅提炼当下新鲜活跃的工作主线摘要。
public struct RuleContextBriefBuilder: Sendable {
    /// 初始化规则上下文简报生成器。
    public init() {}

    /// 判断单个项目是否满足近 72 小时活跃、存在监听端口或活跃 iTerm2 会话的新鲜条件。
    public static func isFreshProject(_ project: ProjectSignalItem, nowMs: Int64) -> Bool {
        if !project.activePorts.isEmpty || project.hasITermSession {
            return true
        }
        guard project.lastActiveAt > 0 else {
            return false
        }
        let ageMs = max(0, nowMs - project.lastActiveAt)
        return ageMs <= CoreConstants.briefProjectFreshnessWindowMs
    }

    /// 判断单条收件箱文件是否在近 24 小时内新增。
    public static func isFreshInboxItem(_ item: InboxSignalItem, nowMs: Int64) -> Bool {
        guard item.addedAt > 0 else {
            return false
        }
        return max(0, nowMs - item.addedAt) <= CoreConstants.briefInboxFreshnessWindowMs
    }

    /// 判断单条 Chrome 标签页是否在近 24 小时内访问过。
    public static func isFreshChromeTab(_ tab: ChromeTabSignalItem, nowMs: Int64) -> Bool {
        guard tab.lastVisitedAt > 0 else {
            return false
        }
        return max(0, nowMs - tab.lastVisitedAt) <= CoreConstants.briefChromeFreshnessWindowMs
    }

    /// 按统一新鲜度窗口过滤并排序四类本地信号供规则引擎与 AI 简报服务共享复用。
    public static func filterFreshSignals(
        projects: [ProjectSignalItem],
        ports: [DevPortSignalItem],
        inbox: [InboxSignalItem],
        chromeTabs: [ChromeTabSignalItem] = [],
        nowMs: Int64
    ) -> FreshBriefSignals {
        let freshProjects = projects
            .filter { isFreshProject($0, nowMs: nowMs) }
            .sorted { lhs, rhs in
                if lhs.heatScore != rhs.heatScore {
                    return lhs.heatScore > rhs.heatScore
                }
                return lhs.lastActiveAt > rhs.lastActiveAt
            }
        let freshInbox = inbox.filter { isFreshInboxItem($0, nowMs: nowMs) }
        let freshChrome = chromeTabs.filter { isFreshChromeTab($0, nowMs: nowMs) }
        return FreshBriefSignals(
            projects: freshProjects,
            ports: ports,
            inbox: freshInbox,
            chromeTabs: freshChrome
        )
    }

    /// 根据新鲜度过滤后的项目、端口、收件、浏览器与工作态信号构建精炼规则上下文简报。
    public func build(
        projects: [ProjectSignalItem],
        ports: [DevPortSignalItem],
        inbox: [InboxSignalItem],
        chromeTabs: [ChromeTabSignalItem] = [],
        workContextDescription: String? = nil,
        generatedAt: Int64
    ) -> ContextBriefData {
        let hasAnySignals = !projects.isEmpty || !ports.isEmpty || !inbox.isEmpty || !chromeTabs.isEmpty
        guard hasAnySignals else {
            return build(
                fresh: FreshBriefSignals(projects: [], ports: [], inbox: [], chromeTabs: []),
                hasAnySignals: false,
                workContextDescription: workContextDescription,
                generatedAt: generatedAt
            )
        }
        let fresh = Self.filterFreshSignals(
            projects: projects,
            ports: ports,
            inbox: inbox,
            chromeTabs: chromeTabs,
            nowMs: generatedAt
        )
        return build(
            fresh: fresh,
            hasAnySignals: true,
            workContextDescription: workContextDescription,
            generatedAt: generatedAt
        )
    }

    /// 直接基于已过滤的新鲜信号切片与工作态构建精炼规则上下文简报以避免重复过滤。
    public func build(
        fresh: FreshBriefSignals,
        hasAnySignals: Bool,
        workContextDescription: String? = nil,
        generatedAt: Int64
    ) -> ContextBriefData {
        let trimmedWork = workContextDescription?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveWork = (trimmedWork?.isEmpty == false) ? trimmedWork : nil
        if !hasAnySignals, effectiveWork == nil {
            return ContextBriefData(
                summary: CoreConstants.emptyBriefSummary,
                workstreams: [],
                sourceMode: .rule,
                generatedAt: generatedAt
            )
        }
        let workstreams = buildWorkstreams(fresh: fresh)
        let summary = buildSummary(fresh: fresh, workContextDescription: effectiveWork)
        return ContextBriefData(
            summary: summary,
            workstreams: workstreams,
            sourceMode: .rule,
            generatedAt: generatedAt
        )
    }

    /// 组合当前工作态与最核心新鲜信号生成不超过八十字的精炼中文摘要。
    private func buildSummary(
        fresh: FreshBriefSignals,
        workContextDescription: String?
    ) -> String {
        guard !fresh.isEmpty else {
            if let workContextDescription {
                return clampSummary("当前\(workContextDescription)，暂无近期活跃项目。")
            }
            return CoreConstants.idleBriefSummary
        }
        var segments: [String] = []
        if let primary = fresh.projects.first {
            segments.append(describePrimaryProject(primary))
        } else if let workContextDescription {
            segments.append("当前\(workContextDescription)")
        }
        appendSecondarySegment(fresh: fresh, to: &segments)
        return clampSummary(segments.joined(separator: "；") + "。")
    }

    /// 按端口、24 小时收件与近期标签优先级补充至多一条精简辅助状态子句。
    private func appendSecondarySegment(fresh: FreshBriefSignals, to segments: inout [String]) {
        if !fresh.ports.isEmpty {
            let portLabels = fresh.ports.prefix(2).map { portLabel(for: $0) }.joined(separator: "、")
            segments.append("运行 \(fresh.ports.count) 个服务（\(portLabels)）")
            return
        }
        if !fresh.inbox.isEmpty {
            segments.append("今日新增 \(fresh.inbox.count) 个收件文件")
            return
        }
        if let topTab = fresh.chromeTabs.first, segments.isEmpty {
            segments.append("正在浏览 \(topTab.title)")
        }
    }

    /// 生成主活跃项目的分支与未提交/未推送状态简述。
    private func describePrimaryProject(_ project: ProjectSignalItem) -> String {
        let branchText = project.gitBranch.map { "（\($0)）" } ?? ""
        if project.dirtyCount > 0, project.aheadCount > 0 {
            return "聚焦 \(project.name)\(branchText)，\(project.dirtyCount) 项未提交、\(project.aheadCount) 笔待推送"
        }
        if project.dirtyCount > 0 {
            return "聚焦 \(project.name)\(branchText)，\(project.dirtyCount) 项未提交改动"
        }
        if project.aheadCount > 0 {
            return "聚焦 \(project.name)\(branchText)，\(project.aheadCount) 笔待推送"
        }
        return "聚焦 \(project.name)\(branchText)"
    }

    /// 仅基于真实新鲜活跃信号提炼零至三条工作主线，绝不强行凑数。
    private func buildWorkstreams(fresh: FreshBriefSignals) -> [ContextWorkstreamItem] {
        var items: [ContextWorkstreamItem] = []
        for project in fresh.projects.prefix(CoreConstants.maxBriefWorkstreams) {
            items.append(
                ContextWorkstreamItem(
                    title: project.name,
                    detail: makeProjectDetail(project),
                    projectId: project.id,
                    filePath: project.rootPath
                )
            )
        }
        if items.count < CoreConstants.maxBriefWorkstreams,
           let firstUnlinkedPort = fresh.ports.first(where: { $0.projectId == nil }) {
            items.append(
                ContextWorkstreamItem(
                    title: portLabel(for: firstUnlinkedPort),
                    detail: "监听 \(firstUnlinkedPort.url)",
                    projectId: nil,
                    filePath: firstUnlinkedPort.cwd
                )
            )
        }
        if items.count < CoreConstants.maxBriefWorkstreams, let latestInbox = fresh.inbox.first {
            items.append(
                ContextWorkstreamItem(
                    title: latestInbox.name,
                    detail: latestInbox.kind == .screenshot ? "今日新增截图" : "今日新增下载文件",
                    projectId: nil,
                    filePath: latestInbox.path
                )
            )
        }
        return Array(items.prefix(CoreConstants.maxBriefWorkstreams))
    }

    /// 组装单个新鲜活跃项目的分支、变更、端口与终端状态详情行。
    private func makeProjectDetail(_ project: ProjectSignalItem) -> String {
        var parts: [String] = []
        if let branch = project.gitBranch {
            parts.append("分支 \(branch)")
        }
        if project.dirtyCount > 0 {
            parts.append("\(project.dirtyCount) 项未提交")
        }
        if project.aheadCount > 0 {
            parts.append("\(project.aheadCount) 笔未推送")
        }
        if !project.activePorts.isEmpty {
            let portsText = project.activePorts.map { ":\($0)" }.joined(separator: " ")
            parts.append("运行 \(portsText)")
        }
        if project.hasITermSession {
            parts.append("已连 iTerm2")
        }
        if parts.isEmpty, let message = project.lastCommitMsg, !message.isEmpty {
            return message
        }
        return parts.isEmpty ? "近期活跃" : parts.joined(separator: " · ")
    }

    /// 将单个监听端口项格式化为带框架名的可读标签。
    private func portLabel(for port: DevPortSignalItem) -> String {
        if let framework = port.framework, !framework.isEmpty {
            return "\(framework) :\(port.port)"
        }
        return "\(port.processName) :\(port.port)"
    }

    /// 将摘要文本裁剪至八十字硬上限以内并确保收尾语义整洁。
    private func clampSummary(_ text: String) -> String {
        guard text.count > CoreConstants.briefMaxSummaryChars else {
            return text
        }
        let prefix = String(text.prefix(CoreConstants.briefMaxSummaryChars - 1))
        return prefix + "…"
    }
}
