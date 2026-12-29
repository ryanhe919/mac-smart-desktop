// 基于本地项目、监听端口与收件箱实时信号生成确定性中文上下文简报。
import Foundation

/// 无大模型依赖的规则上下文简报生成器，负责提炼当前工作主线摘要。
public struct RuleContextBriefBuilder: Sendable {
    /// 初始化规则上下文简报生成器。
    public init() {}

    /// 根据当前项目、监听端口与收件箱信号构建规则上下文简报负载。
    public func build(
        projects: [ProjectSignalItem],
        ports: [DevPortSignalItem],
        inbox: [InboxSignalItem],
        generatedAt: Int64
    ) -> ContextBriefData {
        let sortedProjects = projects.sorted { lhs, rhs in
            if lhs.heatScore != rhs.heatScore {
                return lhs.heatScore > rhs.heatScore
            }
            return lhs.lastActiveAt > rhs.lastActiveAt
        }
        let workstreams = buildWorkstreams(projects: sortedProjects, ports: ports, inbox: inbox)
        let summary = buildSummary(projects: sortedProjects, ports: ports, inbox: inbox)
        return ContextBriefData(
            summary: summary,
            workstreams: workstreams,
            sourceMode: .rule,
            generatedAt: generatedAt
        )
    }

    /// 组合最活跃项目、运行服务端口与近期收件数生成单段精炼中文摘要。
    private func buildSummary(
        projects: [ProjectSignalItem],
        ports: [DevPortSignalItem],
        inbox: [InboxSignalItem]
    ) -> String {
        guard !projects.isEmpty || !ports.isEmpty || !inbox.isEmpty else {
            return CoreConstants.emptyBriefSummary
        }
        var segments: [String] = []
        if let primary = projects.first {
            segments.append(describePrimaryProject(primary))
        }
        if !ports.isEmpty {
            let portLabels = ports.prefix(2).map { portLabel(for: $0) }.joined(separator: "、")
            segments.append("本地运行 \(ports.count) 个服务（\(portLabels)）")
        }
        if !inbox.isEmpty {
            segments.append("收件浮岛有 \(inbox.count) 个近期文件")
        }
        return segments.joined(separator: "；") + "。"
    }

    /// 生成主活跃项目的分支与未提交/未推送状态简述。
    private func describePrimaryProject(_ project: ProjectSignalItem) -> String {
        let branchText = project.gitBranch.map { "（\($0)）" } ?? ""
        if project.dirtyCount > 0 && project.aheadCount > 0 {
            return "当前聚焦 \(project.name)\(branchText)，\(project.dirtyCount) 项未提交、\(project.aheadCount) 笔待推送"
        }
        if project.dirtyCount > 0 {
            return "当前聚焦 \(project.name)\(branchText)，存在 \(project.dirtyCount) 项未提交改动"
        }
        if project.aheadCount > 0 {
            return "当前聚焦 \(project.name)\(branchText)，有 \(project.aheadCount) 笔提交待推送"
        }
        return "当前聚焦 \(project.name)\(branchText)，工作树干净"
    }

    /// 提炼最多三条可一键跳转的工作主线条目。
    private func buildWorkstreams(
        projects: [ProjectSignalItem],
        ports: [DevPortSignalItem],
        inbox: [InboxSignalItem]
    ) -> [ContextWorkstreamItem] {
        var items: [ContextWorkstreamItem] = []
        for project in projects.prefix(CoreConstants.maxBriefWorkstreams) {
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
           let firstUnlinkedPort = ports.first(where: { $0.projectId == nil }) {
            items.append(
                ContextWorkstreamItem(
                    title: portLabel(for: firstUnlinkedPort),
                    detail: "进程 \(firstUnlinkedPort.processName) 正在监听 \(firstUnlinkedPort.url)",
                    projectId: nil,
                    filePath: firstUnlinkedPort.cwd
                )
            )
        }
        if items.count < CoreConstants.maxBriefWorkstreams, let latestInbox = inbox.first {
            items.append(
                ContextWorkstreamItem(
                    title: latestInbox.name,
                    detail: latestInbox.kind == .screenshot ? "最新桌面截图，可快速预览或定位" : "近期下载文件，可快速预览或定位",
                    projectId: nil,
                    filePath: latestInbox.path
                )
            )
        }
        return Array(items.prefix(CoreConstants.maxBriefWorkstreams))
    }

    /// 组装单个活跃项目的分支、变更、端口与终端状态详情行。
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
        return parts.isEmpty ? "工作区已就绪" : parts.joined(separator: " · ")
    }

    /// 将单个监听端口项格式化为带框架名的可读标签。
    private func portLabel(for port: DevPortSignalItem) -> String {
        if let framework = port.framework, !framework.isEmpty {
            return "\(framework) :\(port.port)"
        }
        return "\(port.processName) :\(port.port)"
    }
}
