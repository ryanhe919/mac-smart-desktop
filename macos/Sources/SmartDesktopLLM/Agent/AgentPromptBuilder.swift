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

    /// 构建包含系统规则、当前桌面精简表、脱敏工作区上下文、对话历史、本轮观测与可选瞬时截图的推理请求。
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
        workContextDescription: String? = nil
    ) -> LLMRequest {
        var sections: [String] = [
            buildDesktopOverviewSection(
                snapshot: snapshot,
                focusedWidgetId: params.focusedWidgetId,
                autoReplaceWallpaper: autoReplaceWallpaper,
                workContextDescription: workContextDescription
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

    /// 构造包含网格预算、主题壁纸、实时脱敏工作区感知、聚焦组件、活跃组件精简表与抽屉索引的桌面全貌段落。
    private func buildDesktopOverviewSection(
        snapshot: StateSnapshot,
        focusedWidgetId: String?,
        autoReplaceWallpaper: Bool,
        workContextDescription: String?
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

    /// 注入脱敏实时工作态、上下文简报、Top 3 新鲜项目、活跃开发端口与近 24 小时收件条目。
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
        if !fresh.inbox.isEmpty {
            let inboxTokens = fresh.inbox.prefix(LLMConstants.agentMaxContextInbox).map { item in
                "\(item.kind.rawValue):\(redactor.redactText(item.name))"
            }
            lines.append("Recent 24h inbox: \(inboxTokens.joined(separator: ", "))")
        }
    }

    /// 将单个活跃组件压缩为含标识、标题、渲染模式、坐标、锁态与脱敏提示词摘要的一行。
    private func formatActiveWidgetLine(_ widget: WidgetInstance) -> String {
        let safeTitle = redactor.redactText(widget.title)
        let templateLabel = templateName(for: widget)
        let rect = widget.grid
        let promptSnippet = summarizePrompt(widget.userPrompt)
        let promptPart = promptSnippet.map { " prompt=\"\($0)\"" } ?? ""
        return "- id=\(widget.id) title=\"\(safeTitle)\" mode=\(widget.renderMode.rawValue) "
            + "template=\(templateLabel) grid=(\(rect.x),\(rect.y),\(rect.w),\(rect.h)) "
            + "size=\(widget.sizeHint.rawValue) locked=\(widget.locked)\(promptPart)"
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
