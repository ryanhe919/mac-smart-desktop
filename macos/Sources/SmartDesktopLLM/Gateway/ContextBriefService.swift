// 脱敏聚合多源桌面信号并通过四通道网关生成结构化上下文简报，异常时无缝回退规则引擎。
import Foundation
import OSLog
import SmartDesktopCore

/// 协调大模型结构化上下文简报生成与零阻塞规则引擎降级的服务。
public final class ContextBriefService: Sendable {
    private let gateway: LLMGateway
    private let redactor: PrivacyRedactor
    private let fallbackBuilder: RuleContextBriefBuilder
    private let clock: any ClockProtocol
    private let logger = AppLogger.logger(for: .llm)

    /// 使用大模型网关、隐私脱敏器、规则回退生成器与领域时钟初始化上下文简报服务。
    public init(
        gateway: LLMGateway,
        redactor: PrivacyRedactor = PrivacyRedactor(),
        fallbackBuilder: RuleContextBriefBuilder = RuleContextBriefBuilder(),
        clock: any ClockProtocol = SystemClock()
    ) {
        self.gateway = gateway
        self.redactor = redactor
        self.fallbackBuilder = fallbackBuilder
        self.clock = clock
    }

    /// 脱敏汇总项目、端口、收件箱与 Chrome 标签后请求结构化简报，离线或出错自动回退规则模式。
    public func generateBrief(
        projects: [ProjectSignalItem],
        ports: [DevPortSignalItem],
        inbox: [InboxSignalItem],
        chromeTabs: [ChromeTabSignalItem] = []
    ) async -> ContextBriefData {
        let startMs = clock.nowTimestampMs()
        guard !projects.isEmpty || !ports.isEmpty || !inbox.isEmpty || !chromeTabs.isEmpty else {
            return fallbackBuilder.build(projects: projects, ports: ports, inbox: inbox, generatedAt: startMs)
        }
        let prompt = buildRedactedContextPrompt(
            projects: projects,
            ports: ports,
            inbox: inbox,
            chromeTabs: chromeTabs
        )
        let request = LLMRequest(
            taskKind: .contextSummarize,
            systemPrompt: LLMConstants.contextBriefSystemPrompt,
            userPrompt: prompt,
            jsonSchema: LLMConstants.contextBriefJSONSchema,
            timeoutSeconds: LLMConstants.contextBriefTimeoutSeconds
        )
        do {
            let response = try await gateway.complete(request)
            if let parsed = decodeAndNormalizeBrief(
                from: response,
                projects: projects,
                inbox: inbox,
                generatedAt: clock.nowTimestampMs()
            ) {
                return parsed
            }
            logger.debug("LLM context brief output invalid, falling back to rule engine")
        } catch {
            logger.debug("LLM context brief unavailable, falling back to rule engine: \(error.localizedDescription, privacy: .public)")
        }
        return fallbackBuilder.build(
            projects: projects,
            ports: ports,
            inbox: inbox,
            generatedAt: clock.nowTimestampMs()
        )
    }

    /// 构建全部路径、文本与链接均经隐私脱敏后的多源信号提示词摘要。
    public func buildRedactedContextPrompt(
        projects: [ProjectSignalItem],
        ports: [DevPortSignalItem],
        inbox: [InboxSignalItem],
        chromeTabs: [ChromeTabSignalItem]
    ) -> String {
        var sections: [String] = ["Current workspace signals:"]
        appendProjectsSection(projects, to: &sections)
        appendPortsSection(ports, to: &sections)
        appendInboxSection(inbox, to: &sections)
        appendChromeSection(chromeTabs, to: &sections)
        return sections.joined(separator: "\n")
    }

    /// 将脱敏后的活跃项目状态摘要追加至提示词分段列表。
    private func appendProjectsSection(_ projects: [ProjectSignalItem], to sections: inout [String]) {
        guard !projects.isEmpty else {
            return
        }
        sections.append("Projects:")
        for project in projects.prefix(LLMConstants.maxContextProjectsInPrompt) {
            let branch = project.gitBranch.map { redactor.redactText($0) } ?? "unknown"
            let commit = project.lastCommitMsg.map { redactor.redactText($0) } ?? "-"
            let portsText = project.activePorts.map { ":\($0)" }.joined(separator: ",")
            let urls = project.linkedUrls.compactMap { redactor.redactURL($0) }.joined(separator: ", ")
            let line = "- id=\(project.id) name=\(redactor.redactText(project.name)) branch=\(branch) "
                + "dirty=\(project.dirtyCount) ahead=\(project.aheadCount) ports=[\(portsText)] "
                + "iterm=\(project.hasITermSession) commit=\(commit) urls=[\(urls)]"
            sections.append(line)
        }
    }

    /// 将脱敏后的监听端口摘要追加至提示词分段列表。
    private func appendPortsSection(_ ports: [DevPortSignalItem], to sections: inout [String]) {
        guard !ports.isEmpty else {
            return
        }
        sections.append("Listening Ports:")
        for port in ports.prefix(LLMConstants.maxContextPortsInPrompt) {
            let fw = port.framework.map { redactor.redactText($0) } ?? port.processName
            let projectTag = port.projectId ?? "unlinked"
            sections.append("- :\(port.port) \(fw) projectId=\(projectTag)")
        }
    }

    /// 将脱敏后的收件箱近期文件摘要追加至提示词分段列表。
    private func appendInboxSection(_ inbox: [InboxSignalItem], to sections: inout [String]) {
        guard !inbox.isEmpty else {
            return
        }
        sections.append("Recent Inbox:")
        for item in inbox.prefix(LLMConstants.maxContextInboxInPrompt) {
            let safeName = redactor.redactText(item.name)
            sections.append("- \(item.kind.rawValue) \(safeName)")
        }
    }

    /// 将脱敏后的近期 Chrome 标签摘要追加至提示词分段列表。
    private func appendChromeSection(_ chromeTabs: [ChromeTabSignalItem], to sections: inout [String]) {
        let safeTabs = chromeTabs.prefix(LLMConstants.maxContextChromeTabsInPrompt).compactMap { tab -> String? in
            guard let safeURL = redactor.redactURL(tab.url) else {
                return nil
            }
            let safeTitle = redactor.redactText(tab.title)
            let projectTag = tab.projectId ?? "none"
            return "- \(safeTitle) (\(safeURL)) projectId=\(projectTag)"
        }
        guard !safeTabs.isEmpty else {
            return
        }
        sections.append("Chrome Tabs:")
        sections.append(contentsOf: safeTabs)
    }

    /// 在单一信任边界解码模型简报 JSON、过滤无效关联标识并标记本地或云端来源模式。
    private func decodeAndNormalizeBrief(
        from response: LLMResponse,
        projects: [ProjectSignalItem],
        inbox: [InboxSignalItem],
        generatedAt: Int64
    ) -> ContextBriefData? {
        let cleaned = LLMProviderSupport.stripCodeFences(from: response.content)
        guard let data = cleaned.data(using: .utf8),
              let draft = try? JSONDecoder().decode(ContextBriefDraft.self, from: data) else {
            return nil
        }
        let summary = draft.summary.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !summary.isEmpty else {
            return nil
        }
        let projectsById = Dictionary(uniqueKeysWithValues: projects.map { ($0.id, $0) })
        let knownFilePaths = Set(projects.map(\.rootPath) + inbox.map(\.path))
        let workstreams = normalizeWorkstreams(
            draft.workstreams,
            projectsById: projectsById,
            knownFilePaths: knownFilePaths
        )
        let sourceMode: ContextSourceMode = response.providerId == LLMConstants.providerIdLocal
            ? .localLLM
            : .cloudLLM
        return ContextBriefData(
            summary: summary,
            workstreams: workstreams,
            sourceMode: sourceMode,
            generatedAt: generatedAt
        )
    }

    /// 规约并截断工作主线数组，仅保留真实存在的项目标识与授权路径。
    private func normalizeWorkstreams(
        _ rawItems: [ContextBriefDraftWorkstream],
        projectsById: [String: ProjectSignalItem],
        knownFilePaths: Set<String>
    ) -> [ContextWorkstreamItem] {
        var result: [ContextWorkstreamItem] = []
        for item in rawItems {
            let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let detail = item.detail.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty && !detail.isEmpty else {
                continue
            }
            let validProject = item.projectId.flatMap { projectsById[$0] }
            let resolvedPath: String?
            if let rawPath = item.filePath, knownFilePaths.contains(rawPath) {
                resolvedPath = rawPath
            } else {
                resolvedPath = validProject?.rootPath
            }
            result.append(
                ContextWorkstreamItem(
                    title: title,
                    detail: detail,
                    projectId: validProject?.id,
                    filePath: resolvedPath
                )
            )
            if result.count >= CoreConstants.maxBriefWorkstreams {
                break
            }
        }
        return result
    }
}

/// 表示大模型返回的结构化上下文简报单条主线解码草稿。
private struct ContextBriefDraftWorkstream: Decodable {
    let title: String
    let detail: String
    let projectId: String?
    let filePath: String?
}

/// 表示大模型返回的结构化上下文简报原始解码草稿。
private struct ContextBriefDraft: Decodable {
    let summary: String
    let workstreams: [ContextBriefDraftWorkstream]
}
