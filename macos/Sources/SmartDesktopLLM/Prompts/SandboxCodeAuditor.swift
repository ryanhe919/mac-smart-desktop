// 对 AI 生成的沙箱 HTML/CSS/JS 执行静态安全审计并计算 SHA-256 完整性摘要。
import Foundation
import SmartDesktopCore

/// 表示单条沙箱静态安全审计拦截到的违规项规则标识与可读说明。
public struct SandboxAuditViolation: Sendable, Equatable {
    public let rule: String
    public let message: String

    /// 使用规则标识与违规说明初始化单条静态审计违规记录。
    public init(rule: String, message: String) {
        self.rule = rule
        self.message = message
    }
}

/// 封装沙箱微组件静态安全审计结果、违规列表与通过后的完整沙箱元数据。
public struct SandboxAuditResult: Sendable, Equatable {
    public let passed: Bool
    public let violations: [SandboxAuditViolation]
    public let metadata: SandboxMetadata?

    /// 使用通过标志、违规明细列表与可选沙箱元数据初始化审计结果。
    public init(passed: Bool, violations: [SandboxAuditViolation], metadata: SandboxMetadata?) {
        self.passed = passed
        self.violations = violations
        self.metadata = metadata
    }

    /// 将全部违规项拼装为可供大模型自修正重试消费的紧凑诊断文本。
    public var feedbackSummary: String {
        violations.map { "[\($0.rule)] \($0.message)" }.joined(separator: "\n")
    }
}

/// 预编译沙箱静态安全审计使用的全部正则表达式以消除逐次审计的重复编译开销。
private enum SandboxAuditRegex {
    static let forbiddenRules: [(rule: String, regex: NSRegularExpression, message: String)] =
        LLMConstants.sandboxForbiddenRules.compactMap { entry in
            guard let regex = try? NSRegularExpression(pattern: entry.pattern) else {
                return nil
            }
            return (entry.rule, regex, entry.message)
        }

    static let styleBlock = try? NSRegularExpression(pattern: LLMConstants.sandboxStyleBlockPattern)
    static let inlineStyleDoubleQuote = try? NSRegularExpression(pattern: LLMConstants.sandboxInlineStyleDoubleQuotePattern)
    static let inlineStyleSingleQuote = try? NSRegularExpression(pattern: LLMConstants.sandboxInlineStyleSingleQuotePattern)
    static let cssComment = try? NSRegularExpression(pattern: LLMConstants.sandboxCSSCommentPattern)
    static let backdropFilterDecl = try? NSRegularExpression(pattern: LLMConstants.sandboxBackdropFilterDeclPattern)
    static let cssImportant = try? NSRegularExpression(pattern: LLMConstants.sandboxCSSImportantPattern)
    static let actionCall = try? NSRegularExpression(pattern: LLMConstants.sandboxActionCallPattern)
    static let actionObject = try? NSRegularExpression(pattern: LLMConstants.sandboxActionObjectPattern)
    static let contextActionCall = try? NSRegularExpression(pattern: LLMConstants.sandboxContextActionCallPattern)
    static let contextActionObject = try? NSRegularExpression(pattern: LLMConstants.sandboxContextActionObjectPattern)
    static let dataActionAttr = try? NSRegularExpression(pattern: LLMConstants.sandboxDataActionAttrPattern)
    static let subscribeCall = try? NSRegularExpression(pattern: LLMConstants.sandboxSubscribeCallPattern)
    static let defineWidgetCall = try? NSRegularExpression(pattern: LLMConstants.sandboxDefineWidgetCallPattern)
    static let defineWidgetTopicsArray = try? NSRegularExpression(
        pattern: LLMConstants.sandboxDefineWidgetTopicsArrayPattern
    )
    static let quotedTopicToken = try? NSRegularExpression(pattern: LLMConstants.sandboxQuotedTopicTokenPattern)
    static let pluginInvoke = try? NSRegularExpression(pattern: LLMConstants.crossContractPluginInvokePattern)
    static let contextInvoke = try? NSRegularExpression(pattern: LLMConstants.crossContractContextInvokePattern)
    static let dataCommandAttr = try? NSRegularExpression(pattern: LLMConstants.crossContractDataCommandAttrPattern)
}

/// 严格拦截外链、网络、动态执行、宿主逃逸与越权动作并产出 SHA-256 沙箱元数据的审计器。
public struct SandboxCodeAuditor: Sendable {
    /// 初始化沙箱微组件静态安全审计器。
    public init() {}

    /// 对给定沙箱 HTML 与能力白名单执行全量静态审计并在通过时生成 SandboxMetadata。
    public func audit(
        html: String,
        capabilities: WidgetCapabilities,
        auditedAtMs: Int64
    ) -> SandboxAuditResult {
        var violations: [SandboxAuditViolation] = []
        let trimmed = html.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            violations.append(SandboxAuditViolation(rule: "empty_html", message: "Sandbox HTML must not be empty"))
        } else if html.utf8.count > LLMConstants.maxSandboxHTMLBytes {
            violations.append(
                SandboxAuditViolation(rule: "html_too_large", message: "Sandbox HTML exceeds 65536 bytes")
            )
        }
        violations.append(contentsOf: checkForbiddenPatterns(in: html))
        violations.append(contentsOf: checkNestedBackdropFilter(in: html))
        violations.append(contentsOf: checkUndeclaredActions(in: html, allowed: Set(capabilities.actions)))
        violations.append(
            contentsOf: checkUndeclaredPluginCommands(in: html, allowed: Set(capabilities.pluginCommands))
        )
        violations.append(
            contentsOf: checkUndeclaredSubscriptions(
                in: html,
                allowed: Set(capabilities.subscriptions),
                allowedPluginTopics: Set(capabilities.pluginSubscriptions ?? [])
            )
        )

        guard violations.isEmpty else {
            return SandboxAuditResult(passed: false, violations: violations, metadata: nil)
        }
        let metadata = SandboxMetadata(
            bundleVersion: CoreConstants.sandboxBundleVersionCurrent,
            html: html,
            cspProfile: CoreConstants.sandboxStrictCSPProfile,
            auditedAt: auditedAtMs,
            contentHash: Self.sha256Hex(of: html)
        )
        return SandboxAuditResult(passed: true, violations: [], metadata: metadata)
    }

    /// 计算输入 UTF-8 字符串的 64 位小写十六进制 SHA-256 哈希摘要。
    public static func sha256Hex(of content: String) -> String {
        CoreHashing.sha256Hex(of: Data(content.utf8))
    }

    /// 提取沙箱 HTML 中通过 SmartDesktop.subscribe 与 defineWidget.topics 声明的全部唯一主题名。
    public static func extractSubscribedTopics(from html: String) -> [String] {
        let directTopics = RegexMatchSupport.extractCaptureGroup(SandboxAuditRegex.subscribeCall, in: html)
        let defineWidgetTopics = extractDefineWidgetTopics(in: html)
        return Set(directTopics + defineWidgetTopics).sorted()
    }

    /// 扫描全部禁用的外链标签、导航跳转、网络接口、动态求值、宿主逃逸与 shell 动作模式。
    private func checkForbiddenPatterns(in html: String) -> [SandboxAuditViolation] {
        var found: [SandboxAuditViolation] = []
        for entry in SandboxAuditRegex.forbiddenRules where RegexMatchSupport.matches(entry.regex, in: html) {
            found.append(SandboxAuditViolation(rule: entry.rule, message: entry.message))
        }
        return found
    }

    /// 拦截样式块与内联样式中所有非 none 的 backdrop-filter 声明以守卫 Liquid Glass 单层模糊红线。
    private func checkNestedBackdropFilter(in html: String) -> [SandboxAuditViolation] {
        let styleBlocks = RegexMatchSupport.extractCaptureGroup(SandboxAuditRegex.styleBlock, in: html)
        let doubleInline = RegexMatchSupport.extractCaptureGroup(SandboxAuditRegex.inlineStyleDoubleQuote, in: html)
        let singleInline = RegexMatchSupport.extractCaptureGroup(SandboxAuditRegex.inlineStyleSingleQuote, in: html)
        var found: [SandboxAuditViolation] = []
        for rawCSS in styleBlocks + doubleInline + singleInline {
            let uncommented = RegexMatchSupport.replace(SandboxAuditRegex.cssComment, in: rawCSS, with: " ")
            let values = RegexMatchSupport.extractCaptureGroup(SandboxAuditRegex.backdropFilterDecl, in: uncommented)
            for rawValue in values {
                let normalized = RegexMatchSupport.replace(SandboxAuditRegex.cssImportant, in: rawValue, with: "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased()
                if normalized != LLMConstants.sandboxBackdropFilterAllowedValue {
                    found.append(
                        SandboxAuditViolation(
                            rule: "nested_backdrop_filter",
                            message: "Forbidden nested backdrop-filter '\(rawValue.trimmingCharacters(in: .whitespacesAndNewlines))'; omit or use 'none'"
                        )
                    )
                }
            }
        }
        return found
    }

    /// 校验脚本与声明式属性调用的每一项安全动作均属于合法白名单且已声明在能力列表中。
    private func checkUndeclaredActions(in html: String, allowed: Set<ActionType>) -> [SandboxAuditViolation] {
        let directCalls = RegexMatchSupport.extractCaptureGroup(SandboxAuditRegex.actionCall, in: html)
        let objectCalls = RegexMatchSupport.extractCaptureGroup(SandboxAuditRegex.actionObject, in: html)
        let ctxCalls = RegexMatchSupport.extractCaptureGroup(SandboxAuditRegex.contextActionCall, in: html)
        let ctxObjectCalls = RegexMatchSupport.extractCaptureGroup(SandboxAuditRegex.contextActionObject, in: html)
        let attrCalls = RegexMatchSupport.extractCaptureGroup(SandboxAuditRegex.dataActionAttr, in: html)
        let uniqueActions = Set(directCalls + objectCalls + ctxCalls + ctxObjectCalls + attrCalls).sorted()
        var found: [SandboxAuditViolation] = []
        for rawAction in uniqueActions {
            guard let actionType = ActionType(rawValue: rawAction) else {
                found.append(
                    SandboxAuditViolation(
                        rule: "unknown_action",
                        message: "Action '\(rawAction)' is not in the 6 allowed safe actions"
                    )
                )
                continue
            }
            if !allowed.contains(actionType) {
                let message = "Action '\(rawAction)' is invoked in sandboxHtml but missing from capabilities.actions"
                found.append(SandboxAuditViolation(rule: "undeclared_action", message: message))
            }
        }
        return found
    }

    /// 校验沙箱中通过 plugin.invoke、ctx.invoke 与 data-sd-command 调用的插件指令均已声明在能力白名单内。
    private func checkUndeclaredPluginCommands(
        in html: String,
        allowed: Set<String>
    ) -> [SandboxAuditViolation] {
        let directInvoked = RegexMatchSupport.extractCaptureGroup(SandboxAuditRegex.pluginInvoke, in: html)
        let ctxInvoked = RegexMatchSupport.extractCaptureGroup(SandboxAuditRegex.contextInvoke, in: html)
        let attrInvoked = RegexMatchSupport.extractCaptureGroup(SandboxAuditRegex.dataCommandAttr, in: html)
        let uniqueCommands = Set(directInvoked + ctxInvoked + attrInvoked).sorted()
        var found: [SandboxAuditViolation] = []
        for rawCommand in uniqueCommands {
            guard PluginSignalTopicValidator.isValidPluginCommandName(rawCommand) else {
                found.append(
                    SandboxAuditViolation(
                        rule: "invalid_plugin_command",
                        message: "Plugin command '\(rawCommand)' is not a valid command identifier"
                    )
                )
                continue
            }
            if !allowed.contains(rawCommand) {
                let message = "Plugin command '\(rawCommand)' is invoked in sandboxHtml but missing from capabilities.pluginCommands"
                found.append(SandboxAuditViolation(rule: "undeclared_plugin_command", message: message))
            }
        }
        return found
    }

    /// 校验脚本订阅的每一项只读内置主题或 Rust 插件主题均合法且已声明在能力列表中。
    private func checkUndeclaredSubscriptions(
        in html: String,
        allowed: Set<SignalTopic>,
        allowedPluginTopics: Set<String>
    ) -> [SandboxAuditViolation] {
        let topics = Self.extractSubscribedTopics(from: html)
        var found: [SandboxAuditViolation] = []
        for rawTopic in topics {
            if let topic = SignalTopic(rawValue: rawTopic) {
                if !allowed.contains(topic) {
                    let message = "Topic '\(rawTopic)' is subscribed in sandboxHtml but missing from capabilities"
                    found.append(SandboxAuditViolation(rule: "undeclared_subscription", message: message))
                }
                continue
            }
            if PluginSignalTopicValidator.isValidPluginSignalTopic(rawTopic) {
                if !allowedPluginTopics.contains(rawTopic) {
                    let message = "Plugin topic '\(rawTopic)' is subscribed in sandboxHtml but missing from pluginSubscriptions"
                    found.append(SandboxAuditViolation(rule: "undeclared_plugin_subscription", message: message))
                }
                continue
            }
            found.append(
                SandboxAuditViolation(
                    rule: "unknown_subscription",
                    message: "Subscription topic '\(rawTopic)' is not in allowed read-only signal topics"
                )
            )
        }
        return found
    }

    /// 提取沙箱 HTML 中所有 SmartDesktop.defineWidget({ topics: [...] }) 声明的主题字符串列表。
    private static func extractDefineWidgetTopics(in html: String) -> [String] {
        guard let callRegex = SandboxAuditRegex.defineWidgetCall else {
            return []
        }
        let fullRange = NSRange(html.startIndex ..< html.endIndex, in: html)
        var topics: [String] = []
        for match in callRegex.matches(in: html, range: fullRange) {
            guard let swiftRange = Range(match.range, in: html),
                  let configBody = extractBalancedJSObject(from: swiftRange.upperBound, in: html) else {
                continue
            }
            let arrayBodies = RegexMatchSupport.extractCaptureGroup(
                SandboxAuditRegex.defineWidgetTopicsArray,
                in: configBody
            )
            for body in arrayBodies {
                topics.append(
                    contentsOf: RegexMatchSupport.extractCaptureGroup(SandboxAuditRegex.quotedTopicToken, in: body)
                )
            }
        }
        return topics
    }

    /// 从 defineWidget 调用位置起提取跳过字符串字面量的首个平衡对象配置块正文。
    private static func extractBalancedJSObject(from start: String.Index, in text: String) -> String? {
        guard let openBrace = text[start...].firstIndex(of: "{") else {
            return nil
        }
        var depth = 1
        var activeQuote: Character?
        var escaped = false
        var cursor = text.index(after: openBrace)
        while cursor < text.endIndex {
            let ch = text[cursor]
            if activeQuote != nil {
                updateQuoteState(ch, activeQuote: &activeQuote, escaped: &escaped)
            } else if ch == "'" || ch == "\"" || ch == "`" {
                activeQuote = ch
            } else if ch == "{" {
                depth += 1
            } else if ch == "}", depth == 1 {
                return String(text[text.index(after: openBrace) ..< cursor])
            } else if ch == "}" {
                depth -= 1
            }
            cursor = text.index(after: cursor)
        }
        return String(text[text.index(after: openBrace)...])
    }

    /// 更新扫描 JS 字符串字面量时的转义与当前引号闭合状态。
    private static func updateQuoteState(_ ch: Character, activeQuote: inout Character?, escaped: inout Bool) {
        if escaped {
            escaped = false
        } else if ch == "\\" {
            escaped = true
        } else if ch == activeQuote {
            activeQuote = nil
        }
    }
}
