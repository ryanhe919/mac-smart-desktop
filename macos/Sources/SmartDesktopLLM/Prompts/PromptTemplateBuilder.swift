// 构造全视野脱敏桌面上下文摘要与微调指令的系统与用户提示词并推断生成任务档位。
import Foundation
import SmartDesktopCore

/// 封装驱动一次组件新建或微调提示词拼装所需的桌面上下文、工作态、个人记忆、重试纠错与可选视觉附件。
public struct WidgetPromptContext: Sendable, Equatable {
    public let userPrompt: String
    public let targetWidget: WidgetInstance?
    public let snapshot: StateSnapshot
    public let retryFeedback: String?
    public let attachments: [LLMImageAttachment]
    public let workContextDescription: String?
    public let userMemories: [UserMemoryItem]

    /// 使用用户需求、可选目标组件、当前快照、重试反馈、附件、工作态描述与偏好记忆初始化上下文。
    public init(
        userPrompt: String,
        targetWidget: WidgetInstance? = nil,
        snapshot: StateSnapshot,
        retryFeedback: String? = nil,
        attachments: [LLMImageAttachment] = [],
        workContextDescription: String? = nil,
        userMemories: [UserMemoryItem] = []
    ) {
        self.userPrompt = userPrompt
        self.targetWidget = targetWidget
        self.snapshot = snapshot
        self.retryFeedback = retryFeedback
        self.attachments = attachments
        self.workContextDescription = workContextDescription
        self.userMemories = userMemories
    }

    /// 返回追加模型自修正错误反馈并保留全部上下文、工作态与个人记忆的新上下文副本。
    public func withRetryFeedback(_ feedback: String) -> WidgetPromptContext {
        WidgetPromptContext(
            userPrompt: userPrompt,
            targetWidget: targetWidget,
            snapshot: snapshot,
            retryFeedback: feedback,
            attachments: attachments,
            workContextDescription: workContextDescription,
            userMemories: userMemories
        )
    }

    /// 返回附带多模态视觉精修反馈、实渲染截图附件与可选当前待修组件快照的新上下文副本。
    public func withVisualRefinement(
        feedback: String,
        attachments: [LLMImageAttachment],
        currentWidget: WidgetInstance? = nil
    ) -> WidgetPromptContext {
        WidgetPromptContext(
            userPrompt: userPrompt,
            targetWidget: currentWidget ?? targetWidget,
            snapshot: snapshot,
            retryFeedback: feedback,
            attachments: attachments.isEmpty ? self.attachments : attachments,
            workContextDescription: workContextDescription,
            userMemories: userMemories
        )
    }
}

/// 负责在脱敏本地全视野上下文后构建用于新建或微调桌面小组件的完整模型请求。
public struct PromptTemplateBuilder: Sendable {
    private let redactor: PrivacyRedactor

    /// 使用上下文隐私脱敏器初始化提示词模板构建器。
    public init(redactor: PrivacyRedactor = PrivacyRedactor()) {
        self.redactor = redactor
    }

    /// 默认走高创意沙箱微组件档位，仅当明确指定五大内置 Schema 模板或纯静态 blocks 时路由至 Schema 档位。
    public func inferTaskKind(for prompt: String, targetWidget: WidgetInstance?) -> LLMTaskKind {
        if targetWidget?.renderMode == .sandbox {
            return .widgetSandboxCodeGen
        }
        let lowercased = prompt.lowercased()
        let matchesSandboxHint = LLMConstants.sandboxHintKeywords.contains { lowercased.contains($0) }
        if matchesSandboxHint {
            return .widgetSandboxCodeGen
        }
        let matchesSchemaTemplate = LLMConstants.schemaOnlyTemplateKeywords.contains { lowercased.contains($0) }
        return matchesSchemaTemplate ? .widgetSchemaGen : .widgetSandboxCodeGen
    }

    /// 构建包含脱敏全视野桌面上下文、微调现状与强约束 JSON Schema 的完整 LLMRequest。
    public func buildWidgetGenerationRequest(
        context: WidgetPromptContext,
        timeoutSeconds: TimeInterval? = nil
    ) -> LLMRequest {
        let taskKind = inferTaskKind(for: context.userPrompt, targetWidget: context.targetWidget)
        let resolvedTimeout = timeoutSeconds ?? defaultTimeoutSeconds(for: taskKind)
        return LLMRequest(
            taskKind: taskKind,
            systemPrompt: LLMConstants.widgetGeneratorSystemPrompt,
            userPrompt: buildUserPrompt(context: context),
            jsonSchema: GeneratedWidgetDraft.compactJSONSchema,
            timeoutSeconds: resolvedTimeout,
            attachments: context.attachments
        )
    }

    /// 按组件生成任务档位返回默认的单次推理超时秒数。
    private func defaultTimeoutSeconds(for taskKind: LLMTaskKind) -> TimeInterval {
        taskKind == .widgetSandboxCodeGen
            ? LLMConstants.sandboxWidgetTimeoutSeconds
            : LLMConstants.defaultRequestTimeoutSeconds
    }

    /// 拼装含全视野脱敏桌面上下文、个人偏好记忆、目标微调组件与纠错指令的用户提示词正文。
    public func buildUserPrompt(context: WidgetPromptContext) -> String {
        var sections: [String] = []
        sections.append(buildDesktopContextSection(context: context))
        if let target = context.targetWidget {
            sections.append(buildTargetWidgetSection(target))
        }
        let sanitizedIntent = redactor.redactText(context.userPrompt)
        sections.append("User request:\n\(sanitizedIntent)")
        if let feedback = context.retryFeedback, !feedback.isEmpty {
            let prefix = "Previous output failed validation, security audit, or visual review. Fix ALL issues below:"
            sections.append("\(prefix)\n\(feedback)")
        }
        return sections.joined(separator: "\n\n")
    }

    /// 汇总并脱敏当前主题、工作态、简报、全量实时信号、Rust 插件样本、现有组件与用户偏好记忆。
    private func buildDesktopContextSection(context: WidgetPromptContext) -> String {
        let snapshot = context.snapshot
        let signals = snapshot.signals
        let theme = snapshot.theme
        let luminanceText = String(format: LLMConstants.wallpaperLuminanceFormat, theme.wallpaperLuminance)
        var lines: [String] = [
            "Current desktop context (redacted, date \(signals.systemTime.isoDate)):",
            "Canvas grid: \(snapshot.grid.columns)x\(snapshot.grid.rows)",
            "Theme: appearance=\(theme.appearance.rawValue), accentColor=\(theme.accentColor), "
                + "wallpaperTone=\(theme.wallpaperTone.rawValue), wallpaperLuminance=\(luminanceText), "
                + "reducedTransparency=\(theme.reducedTransparency)",
        ]
        if let work = context.workContextDescription?.trimmingCharacters(in: .whitespacesAndNewlines), !work.isEmpty {
            lines.append("Work mode: \(redactor.redactText(work))")
        }
        let safeBrief = redactor.redactText(signals.contextBrief.summary)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !safeBrief.isEmpty {
            lines.append("Context brief: \(safeBrief)")
        }
        appendSignalSections(signals: signals, to: &lines)
        appendPluginsSection(plugins: snapshot.plugins, pluginSignals: snapshot.pluginSignals, to: &lines)
        appendActiveWidgetsSection(widgets: snapshot.widgets, to: &lines)
        appendUserMemoriesSection(memories: context.userMemories, to: &lines)
        return lines.joined(separator: "\n")
    }

    /// 将脱敏后的活跃项目、本地端口、Chrome 标签与收件文件摘要追加至上下文段落。
    private func appendSignalSections(signals: SignalsMap, to lines: inout [String]) {
        let projects = signals.projectsRecent.items.prefix(LLMConstants.maxContextProjectsInPrompt)
        if !projects.isEmpty {
            lines.append("Active projects:\n" + projects.map(formatProjectSummary).joined(separator: "\n"))
        }
        let ports = signals.portsListening.items.prefix(LLMConstants.maxContextPortsInPrompt)
        if !ports.isEmpty {
            lines.append("Listening local ports:\n" + ports.map(formatPortSummary).joined(separator: "\n"))
        }
        let chromeTabs = formatChromeTabSummaries(signals.chromeRecent.items)
        if !chromeTabs.isEmpty {
            lines.append("Recent Chrome tabs:\n" + chromeTabs.joined(separator: "\n"))
        }
        let inbox = signals.inboxRecent.items.prefix(LLMConstants.maxContextInboxInPrompt)
        if !inbox.isEmpty {
            let names = inbox.map { "- \(redactor.redactText($0.name)) (\($0.kind.rawValue), .\($0.fileExtension))" }
            lines.append("Recent inbox files:\n" + names.joined(separator: "\n"))
        }
    }

    /// 将已安装 Rust 插件主题及最新插件信号 JSON 顶层字段键名追加至上下文段落。
    private func appendPluginsSection(
        plugins: [RustPluginSummary],
        pluginSignals: [String: PluginSignalData],
        to lines: inout [String]
    ) {
        guard !plugins.isEmpty else {
            return
        }
        let summaries = plugins.map { plugin in
            let topicSamples = plugin.topics.map { topic -> String in
                let keys = extractTopLevelKeys(from: pluginSignals[topic]?.data)
                return keys.isEmpty ? topic : "\(topic){\(keys.joined(separator: ","))}"
            }
            return "- \(plugin.id) [\(plugin.status.rawValue)] topics: \(topicSamples.joined(separator: "; "))"
        }
        lines.append("Installed Rust plugins & live signal keys:\n" + summaries.joined(separator: "\n"))
    }

    /// 将当前桌面已有活跃组件摘要追加至上下文以避免生成功能重复的卡片。
    private func appendActiveWidgetsSection(widgets: [WidgetInstance], to lines: inout [String]) {
        guard !widgets.isEmpty else {
            return
        }
        let summary = widgets.prefix(LLMConstants.maxContextWidgetsSummaryInPrompt).map { widget in
            let rect = widget.grid
            return "- \(redactor.redactText(widget.title)) (\(widget.renderMode.rawValue), \(rect.w)x\(rect.h))"
        }
        lines.append("Existing active desktop widgets (avoid duplicates):\n" + summary.joined(separator: "\n"))
    }

    /// 将经二次脱敏的本地长期用户偏好记忆追加至组件生成器上下文。
    private func appendUserMemoriesSection(memories: [UserMemoryItem], to lines: inout [String]) {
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
            lines.append("User preferences & memory (redacted):\n" + entries.joined(separator: "\n"))
        }
    }

    /// 过滤隐私域名并格式化最多五条近期浏览器参考标签摘要行。
    private func formatChromeTabSummaries(_ tabs: [ChromeTabSignalItem]) -> [String] {
        var result: [String] = []
        for tab in tabs where !redactor.isDomainBlocked(tab.url) && !redactor.isDomainBlocked(tab.domain) {
            let safeTitle = redactor.redactText(tab.title)
            let safeDomain = redactor.redactText(tab.domain)
            let projectTag = tab.projectId.map { " projectId:\($0)" } ?? ""
            result.append("- \(safeTitle) [\(safeDomain)]\(projectTag)")
            if result.count >= LLMConstants.maxContextChromeTabsInWidgetPrompt {
                break
            }
        }
        return result
    }

    /// 提取插件最新 JSON 对象载荷的有序顶层字段键名样本。
    private func extractTopLevelKeys(from value: JSONValue?) -> [String] {
        guard case let .object(dict) = value else {
            return []
        }
        return Array(dict.keys.sorted().prefix(LLMConstants.maxContextPluginSignalKeys))
    }

    /// 格式化单条包含分支、脏改、未推送提交、端口、终端与关联链接的脱敏项目摘要行。
    private func formatProjectSummary(_ project: ProjectSignalItem) -> String {
        let safePath = redactor.redactPath(project.rootPath)
        let branch = project.gitBranch.map { redactor.redactText($0) } ?? "detached"
        let portsText = project.activePorts.isEmpty
            ? ""
            : " ports:\(project.activePorts.map(String.init).joined(separator: ","))"
        let commitText = project.lastCommitMsg
            .flatMap { raw -> String? in
                let trimmed = redactor.redactText(raw).trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed.isEmpty ? nil : trimmed
            }
            .map { " commit:\"\(String($0.prefix(LLMConstants.agentMaxPromptSummaryChars)))\"" } ?? ""
        let urls = project.linkedUrls.compactMap { redactor.redactURL($0) }
        let urlsText = urls.isEmpty ? "" : " urls:[\(urls.joined(separator: ","))]"
        return "- \(redactor.redactText(project.name)) (\(safePath)) branch:\(branch) "
            + "dirty:\(project.dirtyCount) ahead:\(project.aheadCount) iterm:\(project.hasITermSession)"
            + "\(portsText)\(commitText)\(urlsText)"
    }

    /// 格式化单条脱敏后的本机监听端口摘要行。
    private func formatPortSummary(_ port: DevPortSignalItem) -> String {
        let framework = port.framework.map { redactor.redactText($0) } ?? port.processName
        let projectTag = port.projectName.map { " project:\(redactor.redactText($0))" } ?? ""
        return "- :\(port.port) \(framework) (\(port.url))\(projectTag)"
    }

    /// 序列化并脱敏待微调目标组件的当前形态、提示词与负载定义。
    private func buildTargetWidgetSection(_ widget: WidgetInstance) -> String {
        var lines: [String] = [
            "Modify existing widget (preserve user intent while applying the tweak):",
            "id: \(widget.id)",
            "title: \(redactor.redactText(widget.title))",
            "renderMode: \(widget.renderMode.rawValue), sizeHint: \(widget.sizeHint.rawValue), "
                + "grid=\(widget.grid.w)x\(widget.grid.h) at (\(widget.grid.x),\(widget.grid.y))",
        ]
        if let prompt = widget.userPrompt, !prompt.isEmpty {
            lines.append("previousPrompt: \(redactor.redactText(prompt))")
        }
        appendTargetPluginBindingLines(for: widget, to: &lines)
        switch widget.payload {
        case let .schema(spec):
            if let data = try? JSONEncoder().encode(spec), let json = String(data: data, encoding: .utf8) {
                lines.append("currentSpec:\n\(redactor.redactText(json))")
            }
        case let .sandbox(bundle):
            lines.append(contentsOf: formatTargetSandboxHTML(bundle.html))
        }
        return lines.joined(separator: "\n")
    }

    /// 在目标微调组件绑定 Rust 插件或声明插件能力时注入绑定标识与保留指引。
    private func appendTargetPluginBindingLines(for widget: WidgetInstance, to lines: inout [String]) {
        let pluginTopics = widget.capabilities.pluginSubscriptions ?? []
        let pluginCommands = widget.capabilities.pluginCommands
        guard widget.pluginId != nil || !pluginTopics.isEmpty || !pluginCommands.isEmpty else {
            return
        }
        if let pluginId = widget.pluginId {
            lines.append("pluginId: \(pluginId)")
        }
        if !pluginTopics.isEmpty {
            lines.append("pluginSubscriptions: [\(pluginTopics.joined(separator: ", "))]")
        }
        if !pluginCommands.isEmpty {
            lines.append("pluginCommands: [\(pluginCommands.joined(separator: ", "))]")
        }
        lines.append(
            "Plugin binding preservation note: this widget is bound to a native Rust plugin. "
                + "Keep renderMode='sandbox', preserve ALL pluginSubscriptions and SmartDesktop.subscribe(...) "
                + "handlers, and preserve ALL pluginCommands and SmartDesktop.plugin.invoke(...) calls during UI edits."
        )
    }

    /// 脱敏并限长截断待微调沙箱 HTML，检测到旧版文档壳时追加去壳重写指引。
    private func formatTargetSandboxHTML(_ html: String) -> [String] {
        let redacted = redactor.redactText(html)
        let bounded = redacted.count > LLMConstants.maxTargetSandboxHTMLPromptChars
            ? String(redacted.prefix(LLMConstants.maxTargetSandboxHTMLPromptChars))
            : redacted
        var lines = ["currentSandboxHtml:\n\(bounded)"]
        let lowercased = redacted.lowercased()
        if lowercased.contains(LLMConstants.legacyHTMLDocTypeMarker)
            || lowercased.contains(LLMConstants.legacyHTMLTagMarker) {
            lines.append(
                "Legacy wrapper note: currentSandboxHtml includes an outer HTML document shell "
                    + "(<!DOCTYPE>/<html>/<body>). Strip all outer document wrapper tags and return "
                    + "ONLY a clean, compact inner Bento HTML fragment with scoped <style>/<script>."
            )
        }
        return lines
    }
}
