// 脱敏过滤新鲜多源桌面信号并通过四通道网关生成精炼中文上下文简报，空态或异常时回退规则引擎。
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

    /// 过滤新鲜信号并注入当前时间、工作态与相对年龄后请求结构化简报，无新鲜信号或出错自动回退规则引擎。
    public func generateBrief(
        projects: [ProjectSignalItem],
        ports: [DevPortSignalItem],
        inbox: [InboxSignalItem],
        chromeTabs: [ChromeTabSignalItem] = [],
        workContextDescription: String? = nil,
        systemTime: SystemTimeData? = nil
    ) async -> ContextBriefData {
        let nowDate = clock.now()
        let startMs = SystemClock.timestampMs(from: nowDate)
        let fresh = RuleContextBriefBuilder.filterFreshSignals(
            projects: projects,
            ports: ports,
            inbox: inbox,
            chromeTabs: chromeTabs,
            nowMs: startMs
        )
        if !fresh.isEmpty,
           let llmBrief = await requestLLMBrief(
               fresh: fresh,
               workContextDescription: workContextDescription,
               systemTime: systemTime,
               nowDate: nowDate,
               nowMs: startMs
           ) {
            return llmBrief
        }
        return fallbackBuilder.build(
            projects: projects,
            ports: ports,
            inbox: inbox,
            chromeTabs: chromeTabs,
            workContextDescription: workContextDescription,
            generatedAt: clock.nowTimestampMs()
        )
    }

    /// 构造过滤后的上下文简报推理请求并经单一边界解码为结构化简报，失败时返回空值。
    private func requestLLMBrief(
        fresh: FreshBriefSignals,
        workContextDescription: String?,
        systemTime: SystemTimeData?,
        nowDate: Date,
        nowMs: Int64
    ) async -> ContextBriefData? {
        let prompt = buildRedactedContextPrompt(
            projects: Array(fresh.projects.prefix(LLMConstants.briefMaxFreshProjects)),
            ports: Array(fresh.ports.prefix(LLMConstants.briefMaxFreshPorts)),
            inbox: Array(fresh.inbox.prefix(LLMConstants.briefMaxFreshInbox)),
            chromeTabs: Array(fresh.chromeTabs.prefix(LLMConstants.briefMaxFreshChromeTabs)),
            workContextDescription: workContextDescription,
            systemTime: systemTime,
            nowDate: nowDate,
            nowMs: nowMs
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
                projects: fresh.projects,
                inbox: fresh.inbox,
                generatedAt: clock.nowTimestampMs()
            ) {
                return parsed
            }
            logger.debug("LLM context brief output invalid, falling back to rule engine")
        } catch {
            logger.debug("LLM context brief unavailable, falling back to rule engine: \(error.localizedDescription, privacy: .public)")
        }
        return nil
    }

    /// 构建包含当前日期时刻、工作态及脱敏新鲜信号与相对时间年龄的提示词摘要。
    public func buildRedactedContextPrompt(
        projects: [ProjectSignalItem],
        ports: [DevPortSignalItem],
        inbox: [InboxSignalItem],
        chromeTabs: [ChromeTabSignalItem],
        workContextDescription: String? = nil,
        systemTime: SystemTimeData? = nil,
        nowDate: Date? = nil,
        nowMs: Int64? = nil
    ) -> String {
        let resolvedDate = nowDate ?? clock.now()
        let resolvedNowMs = nowMs ?? SystemClock.timestampMs(from: resolvedDate)
        let dateTimeLabel = Self.formatDateTimeHeader(systemTime: systemTime, nowDate: resolvedDate)
        var sections = ["Current time: \(dateTimeLabel)"]
        if let work = workContextDescription?.trimmingCharacters(in: .whitespacesAndNewlines), !work.isEmpty {
            sections.append("Current work mode: \(redactor.redactText(work))")
        }
        sections.append("Fresh active workspace signals:")
        appendProjectsSection(projects, nowMs: resolvedNowMs, to: &sections)
        appendPortsSection(ports, to: &sections)
        appendInboxSection(inbox, nowMs: resolvedNowMs, to: &sections)
        appendChromeSection(chromeTabs, nowMs: resolvedNowMs, to: &sections)
        return sections.joined(separator: "\n")
    }

    /// 将脱敏后的新鲜活跃项目与相对时间年龄追加至提示词分段列表。
    private func appendProjectsSection(
        _ projects: [ProjectSignalItem],
        nowMs: Int64,
        to sections: inout [String]
    ) {
        guard !projects.isEmpty else {
            return
        }
        sections.append("Projects (fresh <=72h or live port/terminal):")
        for project in projects.prefix(LLMConstants.briefMaxFreshProjects) {
            let branch = project.gitBranch.map { redactor.redactText($0) } ?? "unknown"
            let commit = project.lastCommitMsg.map { redactor.redactText($0) } ?? "-"
            let portsText = project.activePorts.map { ":\($0)" }.joined(separator: ",")
            let urls = project.linkedUrls.compactMap { redactor.redactURL($0) }.joined(separator: ", ")
            let ageText = Self.formatRelativeAge(timestampMs: project.lastActiveAt, nowMs: nowMs)
            let line = "- id=\(project.id) name=\(redactor.redactText(project.name)) age=\(ageText) "
                + "branch=\(branch) dirty=\(project.dirtyCount) ahead=\(project.aheadCount) "
                + "ports=[\(portsText)] iterm=\(project.hasITermSession) commit=\(commit) urls=[\(urls)]"
            sections.append(line)
        }
    }

    /// 将脱敏后的监听端口摘要追加至提示词分段列表。
    private func appendPortsSection(_ ports: [DevPortSignalItem], to sections: inout [String]) {
        guard !ports.isEmpty else {
            return
        }
        sections.append("Listening Ports:")
        for port in ports.prefix(LLMConstants.briefMaxFreshPorts) {
            let fw = port.framework.map { redactor.redactText($0) } ?? port.processName
            let projectTag = port.projectId ?? "unlinked"
            sections.append("- :\(port.port) \(fw) projectId=\(projectTag)")
        }
    }

    /// 将脱敏后的 24 小时内收件箱文件与相对时间年龄追加至提示词分段列表。
    private func appendInboxSection(
        _ inbox: [InboxSignalItem],
        nowMs: Int64,
        to sections: inout [String]
    ) {
        guard !inbox.isEmpty else {
            return
        }
        sections.append("Recent Inbox (<=24h):")
        for item in inbox.prefix(LLMConstants.briefMaxFreshInbox) {
            let safeName = redactor.redactText(item.name)
            let ageText = Self.formatRelativeAge(timestampMs: item.addedAt, nowMs: nowMs)
            sections.append("- \(item.kind.rawValue) \(safeName) age=\(ageText)")
        }
    }

    /// 将脱敏后的近期 Chrome 标签与相对访问年龄追加至提示词分段列表。
    private func appendChromeSection(
        _ chromeTabs: [ChromeTabSignalItem],
        nowMs: Int64,
        to sections: inout [String]
    ) {
        let safeTabs = chromeTabs.prefix(LLMConstants.briefMaxFreshChromeTabs).compactMap { tab -> String? in
            guard let safeURL = redactor.redactURL(tab.url) else {
                return nil
            }
            let safeTitle = redactor.redactText(tab.title)
            let projectTag = tab.projectId ?? "none"
            let ageText = Self.formatRelativeAge(timestampMs: tab.lastVisitedAt, nowMs: nowMs)
            return "- \(safeTitle) (\(safeURL)) age=\(ageText) projectId=\(projectTag)"
        }
        guard !safeTabs.isEmpty else {
            return
        }
        sections.append("Chrome Tabs (<=24h):")
        sections.append(contentsOf: safeTabs)
    }

    /// 格式化提示词头部使用的当前 ISO 日期与二十四小时制时分字符串。
    private static func formatDateTimeHeader(systemTime: SystemTimeData?, nowDate: Date) -> String {
        BriefDateFormatterCache.shared.formatHeader(systemTime: systemTime, nowDate: nowDate)
    }

    /// 将毫秒时间戳相对当前时刻格式化为紧凑的中文相对时间年龄文本。
    public static func formatRelativeAge(timestampMs: Int64, nowMs: Int64) -> String {
        guard timestampMs > 0 else {
            return "未知"
        }
        let deltaMs = max(0, nowMs - timestampMs)
        if deltaMs < LLMConstants.briefJustNowThresholdMs {
            return "刚刚"
        }
        if deltaMs < LLMConstants.briefOneHourMs {
            let minutes = max(1, Int(Double(deltaMs) / CoreConstants.millisecondsPerMinute))
            return "\(minutes)分钟前"
        }
        if deltaMs < CoreConstants.millisecondsPerDay {
            let hours = max(1, Int(Double(deltaMs) / CoreConstants.millisecondsPerHour))
            return "\(hours)小时前"
        }
        if deltaMs < LLMConstants.briefTwoDaysMs {
            return "昨天"
        }
        let days = max(2, Int(deltaMs / CoreConstants.millisecondsPerDay))
        return "\(days)天前"
    }

    /// 在单一信任边界解码模型简报 JSON、过滤无效关联标识并标记本地或云端来源模式。
    private func decodeAndNormalizeBrief(
        from response: LLMResponse,
        projects: [ProjectSignalItem],
        inbox: [InboxSignalItem],
        generatedAt: Int64
    ) -> ContextBriefData? {
        let cleaned = LLMProviderSupport.extractJSONObject(from: response.content)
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
            guard !title.isEmpty, !detail.isEmpty else {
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

/// 线程安全缓存上下文简报使用的静态日期与时分格式化器以消除重复分配开销。
private final class BriefDateFormatterCache: @unchecked Sendable {
    static let shared = BriefDateFormatterCache()

    private let lock = NSLock()
    private let isoDateFormatter: DateFormatter
    private let timeOfDayFormatter: DateFormatter

    /// 初始化采用 POSIX 区域与标准 ISO 日期及 24 小时制时分模板的共享格式化器缓存。
    private init() {
        let posix = Locale(identifier: CoreConstants.posixLocaleIdentifier)
        let dateFormatter = DateFormatter()
        dateFormatter.locale = posix
        dateFormatter.dateFormat = CoreConstants.isoDateFormat
        isoDateFormatter = dateFormatter

        let timeFormatter = DateFormatter()
        timeFormatter.locale = posix
        timeFormatter.dateFormat = LLMConstants.briefTimeOfDayFormat
        timeOfDayFormatter = timeFormatter
    }

    /// 在锁保护下按目标时区格式化提示词头部 ISO 日期与二十四小时制时分字符串。
    func formatHeader(systemTime: SystemTimeData?, nowDate: Date) -> String {
        let timeZone = systemTime.flatMap { TimeZone(identifier: $0.timezone) } ?? .current
        return lock.withLock {
            let isoDate: String
            if let provided = systemTime?.isoDate {
                isoDate = provided
            } else {
                isoDateFormatter.timeZone = timeZone
                isoDate = isoDateFormatter.string(from: nowDate)
            }
            timeOfDayFormatter.timeZone = timeZone
            let timeOfDay = timeOfDayFormatter.string(from: nowDate)
            return "\(isoDate) \(timeOfDay)"
        }
    }
}
