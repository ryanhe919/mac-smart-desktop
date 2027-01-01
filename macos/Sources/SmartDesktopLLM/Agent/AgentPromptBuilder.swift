// 拼装每步 Agent 推理所需的脱敏桌面精简索引、多轮摘要、锁定待确认态与本步观测提示词。
import Foundation
import SmartDesktopCore

/// 负责在脱敏本地敏感信息后构建轻量紧凑的对话式 Agent 步进推理请求。
public struct AgentPromptBuilder: Sendable {
    private let redactor: PrivacyRedactor

    /// 使用隐私脱敏器初始化对话 Agent 提示词构建器。
    public init(redactor: PrivacyRedactor = PrivacyRedactor()) {
        self.redactor = redactor
    }

    /// 构建包含系统规则、当前桌面精简表、全视野脱敏工作区上下文、个人偏好记忆、对话历史与可选瞬时截图的推理请求。
    public func buildStepRequest(
        snapshot: StateSnapshot,
        params: AssistantSendMessageParams,
        history: [AgentConversationTurn],
        previousPending: PendingLockedAction?,
        lockedGuard: LockedWidgetGuard,
        stepObservations: [String],
        stepIndex: Int,
        attachments: [LLMImageAttachment],
        autoReplaceWallpaper: Bool = true,
        workContextDescription: String? = nil,
        userMemories: [UserMemoryItem] = []
    ) -> LLMRequest {
        var sections: [String] = [
            buildDesktopOverviewSection(
                snapshot: snapshot,
                focusedWidgetId: params.focusedWidgetId,
                autoReplaceWallpaper: autoReplaceWallpaper,
                workContextDescription: workContextDescription,
                userMemories: userMemories
            ),
        ]
        if let pendingSection = buildPendingConfirmationSection(
            previousPending: previousPending,
            lockedGuard: lockedGuard
        ) {
            sections.append(pendingSection)
        }
        if !history.isEmpty {
            sections.append(buildHistorySection(history))
        }
        let redactedMessage = redactor.redactText(params.message)
        sections.append("Current user message:\n\(redactedMessage)")
        if !stepObservations.isEmpty {
            let joined = stepObservations.joined(separator: "\n")
            sections.append("Completed tool observations in this turn (step \(stepIndex)):\n\(joined)")
        }
        if !attachments.isEmpty {
            let names = attachments.map(\.filename).joined(separator: ", ")
            let note = "Attached real macOS desktop composite image(s) for THIS step only: \(names) "
                + "(composited with real desktop wallpaper, menu bar, and Dock, or close-up with "
                + "real wallpaper context). Inspect glass text/icon contrast against the real wallpaper, "
                + "readability, wallpaper harmony, alignment, spacing from menu bar/Dock, and clipping "
                + "before choosing next action."
            sections.append(note)
        }
        return LLMRequest(
            taskKind: .agentStep,
            systemPrompt: LLMConstants.agentSystemPrompt,
            userPrompt: sections.joined(separator: "\n\n"),
            jsonSchema: LLMConstants.agentStepDecisionJSONSchema,
            timeoutSeconds: LLMConstants.agentStepTimeoutSeconds,
            attachments: attachments
        )
    }

    /// 构造包含网格预算、主题壁纸、实时全视野感知、Rust 插件状态、用户偏好记忆与组件索引的桌面全貌段落。
    private func buildDesktopOverviewSection(
        snapshot: StateSnapshot,
        focusedWidgetId: String?,
        autoReplaceWallpaper: Bool,
        workContextDescription: String?,
        userMemories: [UserMemoryItem]
    ) -> String {
        let grid = snapshot.grid
        let totalCells = grid.columns * grid.rows
        let idealMaxCells = Int((Double(totalCells) * grid.maxCoverageRatio).rounded(.down))
        let occupiedCells = snapshot.widgets.reduce(0) { $0 + $1.grid.w * $1.grid.h }
        let focusText = focusedWidgetId ?? "none"
        let theme = snapshot.theme
        let luminanceText = String(format: LLMConstants.wallpaperLuminanceFormat, theme.wallpaperLuminance)
        var lines: [String] = [
            "Desktop overview (date=\(snapshot.signals.systemTime.isoDate)):",
            "Grid=\(grid.columns)x\(grid.rows), occupiedCells=\(occupiedCells)/\(totalCells), "
                + "idealBudgetCells=\(idealMaxCells), archivedCount=\(snapshot.archivedWidgets.count), "
                + "focusedWidgetId=\(focusText)",
            "Theme: appearance=\(theme.appearance.rawValue), accentColor=\(theme.accentColor), "
                + "wallpaperTone=\(theme.wallpaperTone.rawValue), wallpaperLuminance=\(luminanceText), "
                + "autoReplaceWallpaper=\(autoReplaceWallpaper)",
        ]
        appendWorkspaceContextLines(
            signals: snapshot.signals,
            workContextDescription: workContextDescription,
            to: &lines
        )
        appendPluginCapabilitiesLines(
            rustToolchain: snapshot.rustToolchain,
            plugins: snapshot.plugins,
            to: &lines
        )
        appendUserMemoriesLines(userMemories, to: &lines)
        lines.append("Active widgets (\(snapshot.widgets.count)):")
        if snapshot.widgets.isEmpty {
            lines.append("- (none)")
        } else {
            lines.append(contentsOf: snapshot.widgets.map(formatActiveWidgetLine))
        }
        if !snapshot.archivedWidgets.isEmpty {
            let archivedBrief = snapshot.archivedWidgets
                .map { "\($0.id):\"\(redactor.redactText($0.title))\"" }
                .joined(separator: ", ")
            lines.append("Archived drawer widgets: \(archivedBrief)")
        }
        return lines.joined(separator: "\n")
    }

    /// 注入脱敏实时工作态、上下文简报、新鲜项目、活跃开发端口、Chrome 资料标签与收件条目。
    private func appendWorkspaceContextLines(
        signals: SignalsMap,
        workContextDescription: String?,
        to lines: inout [String]
    ) {
        let nowMs = max(signals.systemTime.now, signals.projectsRecent.updatedAt)
        let fresh = RuleContextBriefBuilder.filterFreshSignals(
            projects: signals.projectsRecent.items,
            ports: signals.portsListening.items,
            inbox: signals.inboxRecent.items,
            chromeTabs: signals.chromeRecent.items,
            nowMs: nowMs
        )
        if let work = workContextDescription?.trimmingCharacters(in: .whitespacesAndNewlines), !work.isEmpty {
            lines.append("Work mode: \(redactor.redactText(work))")
        }
        let safeBrief = redactor.redactText(signals.contextBrief.summary)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !safeBrief.isEmpty {
            lines.append("Context brief: \(safeBrief)")
        }
        appendFreshProjectsAndPorts(fresh: fresh, to: &lines)
        appendFreshChromeAndInbox(fresh: fresh, to: &lines)
    }

    /// 将脱敏后的新鲜活跃项目与本地监听端口摘要行追加至桌面全貌。
    private func appendFreshProjectsAndPorts(fresh: FreshBriefSignals, to lines: inout [String]) {
        if !fresh.projects.isEmpty {
            let projectTokens = fresh.projects.prefix(LLMConstants.agentMaxContextProjects).map { project in
                let branch = project.gitBranch.map { redactor.redactText($0) } ?? "-"
                let ports = project.activePorts.map { ":\($0)" }.joined(separator: ",")
                return "\(redactor.redactText(project.name))(\(branch),dirty=\(project.dirtyCount),"
                    + "ahead=\(project.aheadCount),ports=[\(ports)],iterm=\(project.hasITermSession))"
            }
            lines.append("Active fresh projects: \(projectTokens.joined(separator: "; "))")
        }
        if !fresh.ports.isEmpty {
            let portTokens = fresh.ports.prefix(LLMConstants.agentMaxContextPorts).map { port in
                let label = port.framework.map { redactor.redactText($0) } ?? port.processName
                let proj = port.projectName.map { "(\(redactor.redactText($0)))" } ?? ""
                return ":\(port.port) \(label)\(proj)"
            }
            lines.append("Active dev ports: \(portTokens.joined(separator: ", "))")
        }
    }

    /// 将脱敏后的新鲜 Chrome 资料标签与近 24 小时收件条目追加至桌面全貌。
    private func appendFreshChromeAndInbox(fresh: FreshBriefSignals, to lines: inout [String]) {
        let chromeTokens = formatFreshChromeTokens(fresh.chromeTabs)
        if !chromeTokens.isEmpty {
            lines.append("Recent Chrome tabs: \(chromeTokens.joined(separator: "; "))")
        }
        if !fresh.inbox.isEmpty {
            let inboxTokens = fresh.inbox.prefix(LLMConstants.agentMaxContextInbox).map { item in
                "\(item.kind.rawValue):\(redactor.redactText(item.name))"
            }
            lines.append("Recent 24h inbox: \(inboxTokens.joined(separator: ", "))")
        }
    }

    /// 过滤黑名单隐私域名并格式化最多四条脱敏 Chrome 近期标签紧凑摘要。
    private func formatFreshChromeTokens(_ tabs: [ChromeTabSignalItem]) -> [String] {
        var result: [String] = []
        for tab in tabs where !redactor.isDomainBlocked(tab.url) && !redactor.isDomainBlocked(tab.domain) {
            let title = redactor.redactText(tab.title)
            let domain = redactor.redactText(tab.domain)
            let proj = tab.projectId.map { ",project=\($0)" } ?? ""
            result.append("\"\(title)\"[\(domain)\(proj)]")
            if result.count >= LLMConstants.maxAgentChromeTabsInPrompt {
                break
            }
        }
        return result
    }

    /// 注入本机 Rust 工具链就绪状态与已安装 Rust 插件主题摘要。
    private func appendPluginCapabilitiesLines(
        rustToolchain: RustToolchainStatus,
        plugins: [RustPluginSummary],
        to lines: inout [String]
    ) {
        let versionPart = rustToolchain.rustcVersion.map { " (\($0))" } ?? ""
        lines.append("Rust toolchain: available=\(rustToolchain.available)\(versionPart)")
        guard !plugins.isEmpty else {
            return
        }
        let pluginTokens = plugins.map { plugin in
            let topics = plugin.topics.joined(separator: ",")
            return "\(plugin.id)(\"\(redactor.redactText(plugin.name))\",status=\(plugin.status.rawValue),topics=[\(topics)])"
        }
        lines.append("Installed Rust plugins: \(pluginTokens.joined(separator: "; "))")
    }

    /// 注入经二次脱敏的本地持久化用户长期偏好与记忆条目。
    private func appendUserMemoriesLines(_ memories: [UserMemoryItem], to lines: inout [String]) {
        guard !memories.isEmpty else {
            return
        }
        let entries = memories.prefix(CoreConstants.userMemoryMaxEntries).compactMap { item -> String? in
            let key = redactor.redactText(item.key).trimmingCharacters(in: .whitespacesAndNewlines)
            let value = redactor.redactText(item.value).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty, !value.isEmpty else {
                return nil
            }
            return "- \(key): \(value)"
        }
        if !entries.isEmpty {
            lines.append("User preferences & memory (local, redacted):")
            lines.append(contentsOf: entries)
        }
    }

    /// 将单个活跃组件压缩为含标识、标题、渲染模式、坐标、锁态、插件绑定与脱敏提示词摘要的一行。
    private func formatActiveWidgetLine(_ widget: WidgetInstance) -> String {
        let safeTitle = redactor.redactText(widget.title)
        let templateLabel = templateName(for: widget)
        let rect = widget.grid
        let promptSnippet = summarizePrompt(widget.userPrompt)
        let promptPart = promptSnippet.map { " prompt=\"\($0)\"" } ?? ""
        let presetPart = widget.appearance?.preset.map { " preset=\($0.rawValue)" } ?? ""
        let pluginPart = widget.pluginId.map { " pluginId=\($0)" } ?? ""
        return "- id=\(widget.id) title=\"\(safeTitle)\" mode=\(widget.renderMode.rawValue) "
            + "template=\(templateLabel) grid=(\(rect.x),\(rect.y),\(rect.w),\(rect.h)) "
            + "size=\(widget.sizeHint.rawValue) locked=\(widget.locked)\(pluginPart)\(presetPart)\(promptPart)"
    }

    /// 构造上一轮跳过锁定组件待确认上下文及本轮是否已确认放行的说明段落。
    private func buildPendingConfirmationSection(
        previousPending: PendingLockedAction?,
        lockedGuard: LockedWidgetGuard
    ) -> String? {
        guard let previousPending else {
            return nil
        }
        let conf = previousPending.confirmation
        let confirmedIds = lockedGuard.confirmedLockedIds.sorted().joined(separator: ", ")
        let status = confirmedIds.isEmpty ? "NOT confirmed in this message" : "CONFIRMED ids=[\(confirmedIds)]"
        return "Previous turn pending locked confirmation: operation=\(conf.operation.rawValue), "
            + "widgetIds=[\(conf.widgetIds.joined(separator: ", "))], "
            + "titles=[\(conf.widgetTitles.joined(separator: ", "))], status=\(status)"
    }

    /// 汇总近期多轮精简问答与工具执行摘要以提供连贯多轮语境。
    private func buildHistorySection(_ history: [AgentConversationTurn]) -> String {
        var lines = ["Recent conversation history (oldest to newest):"]
        for turn in history {
            let safeUser = redactor.redactText(turn.userMessage)
            let safeReply = redactor.redactText(turn.assistantReply)
            let toolsSuffix = turn.toolSummaries.isEmpty
                ? ""
                : " [tools: \(turn.toolSummaries.joined(separator: "; "))]"
            lines.append("User: \(safeUser)")
            lines.append("Assistant: \(safeReply)\(toolsSuffix)")
        }
        return lines.joined(separator: "\n")
    }

    /// 解析组件用于桌面索引展示的声明式模板名或沙箱标识。
    private func templateName(for widget: WidgetInstance) -> String {
        switch widget.payload {
        case let .schema(spec):
            schemaTemplateName(spec)
        case .sandbox:
            "sandbox"
        }
    }

    /// 返回声明式 Schema 规格对应的标准模板名称。
    private func schemaTemplateName(_ spec: SchemaSpec) -> String {
        switch spec {
        case .projectPods:
            SchemaTemplateKind.projectPods.rawValue
        case .devPorts:
            SchemaTemplateKind.devPorts.rawValue
        case .contextBrief:
            SchemaTemplateKind.contextBrief.rawValue
        case .inboxDock:
            SchemaTemplateKind.inboxDock.rawValue
        case .quickNote:
            SchemaTemplateKind.quickNote.rawValue
        case .blocks:
            SchemaTemplateKind.blocks.rawValue
        }
    }

    /// 脱敏并截断单组件来源提示词为单行紧凑摘要。
    private func summarizePrompt(_ raw: String?) -> String? {
        guard let raw else {
            return nil
        }
        let collapsed = redactor.redactText(raw)
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !collapsed.isEmpty else {
            return nil
        }
        return String(collapsed.prefix(LLMConstants.agentMaxPromptSummaryChars))
    }
}
