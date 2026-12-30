// 构造脱敏桌面上下文摘要与微调指令的系统与用户提示词并推断生成任务档位。
import Foundation
import SmartDesktopCore

/// 封装驱动一次组件新建或微调提示词拼装所需的桌面上下文、重试纠错与可选视觉附件。
public struct WidgetPromptContext: Sendable, Equatable {
    public let userPrompt: String
    public let targetWidget: WidgetInstance?
    public let snapshot: StateSnapshot
    public let retryFeedback: String?
    public let attachments: [LLMImageAttachment]

    /// 使用用户自然语言需求、可选微调目标组件、当前快照、重试反馈与可选截图附件初始化上下文。
    public init(
        userPrompt: String,
        targetWidget: WidgetInstance? = nil,
        snapshot: StateSnapshot,
        retryFeedback: String? = nil,
        attachments: [LLMImageAttachment] = []
    ) {
        self.userPrompt = userPrompt
        self.targetWidget = targetWidget
        self.snapshot = snapshot
        self.retryFeedback = retryFeedback
        self.attachments = attachments
    }

    /// 返回追加模型自修正错误反馈后的新提示词上下文副本。
    public func withRetryFeedback(_ feedback: String) -> WidgetPromptContext {
        WidgetPromptContext(
            userPrompt: userPrompt,
            targetWidget: targetWidget,
            snapshot: snapshot,
            retryFeedback: feedback,
            attachments: attachments
        )
    }
}

/// 负责在脱敏本地感知上下文后构建用于新建或微调桌面小组件的完整模型请求。
public struct PromptTemplateBuilder: Sendable {
    private let redactor: PrivacyRedactor

    /// 使用上下文隐私脱敏器初始化提示词模板构建器。
    public init(redactor: PrivacyRedactor = PrivacyRedactor()) {
        self.redactor = redactor
    }

    /// 根据用户自然语言意图与可选目标组件形态推断目标推理任务档位。
    public func inferTaskKind(for prompt: String, targetWidget: WidgetInstance?) -> LLMTaskKind {
        if targetWidget?.renderMode == .sandbox {
            return .widgetSandboxCodeGen
        }
        let lowercased = prompt.lowercased()
        let matchesSandboxHint = LLMConstants.sandboxHintKeywords.contains { keyword in
            lowercased.contains(keyword)
        }
        return matchesSandboxHint ? .widgetSandboxCodeGen : .widgetSchemaGen
    }

    /// 构建包含脱敏桌面上下文、微调现状与强约束 JSON Schema 的完整 LLMRequest。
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

    /// 拼装含脱敏项目/端口/收件摘要、目标微调组件与纠错指令的用户提示词正文。
    public func buildUserPrompt(context: WidgetPromptContext) -> String {
        var sections: [String] = []
        sections.append(buildDesktopContextSection(signals: context.snapshot.signals))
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

    /// 汇总并脱敏当前活跃项目、本地监听端口与近期收件文件上下文摘要。
    private func buildDesktopContextSection(signals: SignalsMap) -> String {
        var lines: [String] = [
            "Current desktop context (redacted, date \(signals.systemTime.isoDate)):",
        ]
        let projects = signals.projectsRecent.items.prefix(LLMConstants.maxContextProjectsInPrompt)
        if !projects.isEmpty {
            let summaries = projects.map(formatProjectSummary)
            lines.append("Active projects:\n" + summaries.joined(separator: "\n"))
        }
        let ports = signals.portsListening.items.prefix(LLMConstants.maxContextPortsInPrompt)
        if !ports.isEmpty {
            let summaries = ports.map(formatPortSummary)
            lines.append("Listening local ports:\n" + summaries.joined(separator: "\n"))
        }
        let inbox = signals.inboxRecent.items.prefix(LLMConstants.maxContextInboxInPrompt)
        if !inbox.isEmpty {
            let names = inbox.map { "- \($0.name) (\($0.kind.rawValue))" }
            lines.append("Recent inbox files:\n" + names.joined(separator: "\n"))
        }
        return lines.joined(separator: "\n")
    }

    /// 格式化单条脱敏后的活跃代码项目摘要行。
    private func formatProjectSummary(_ project: ProjectSignalItem) -> String {
        let safePath = redactor.redactPath(project.rootPath)
        let branch = project.gitBranch ?? "detached"
        let portsText = project.activePorts.isEmpty
            ? ""
            : " ports:\(project.activePorts.map(String.init).joined(separator: ","))"
        return "- \(project.name) (\(safePath)) branch:\(branch) dirty:\(project.dirtyCount)\(portsText)"
    }

    /// 格式化单条脱敏后的本机监听端口摘要行。
    private func formatPortSummary(_ port: DevPortSignalItem) -> String {
        let framework = port.framework ?? port.processName
        let projectTag = port.projectName.map { " project:\($0)" } ?? ""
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
