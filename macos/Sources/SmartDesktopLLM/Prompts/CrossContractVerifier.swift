// 提供零 I/O 确定性六项跨端契约校验器以确保 Rust 插件与沙箱前端的主题、字段与指令完全闭环。
import Foundation
import SmartDesktopCore

/// 表示单条跨端契约校验拦截到的不匹配规则标识与可读诊断说明。
public struct CrossContractViolation: Sendable, Equatable {
    public let rule: String
    public let message: String

    /// 使用规则标识与诊断说明初始化单条跨端契约违规记录。
    public init(rule: String, message: String) {
        self.rule = rule
        self.message = message
    }
}

/// 封装跨端契约六项校验的通过结论与可供大模型精准修复的汇总反馈。
public struct CrossContractResult: Sendable, Equatable {
    public let passed: Bool
    public let violations: [CrossContractViolation]

    /// 使用通过标志与违规明细列表初始化跨端契约校验结果。
    public init(passed: Bool, violations: [CrossContractViolation]) {
        self.passed = passed
        self.violations = violations
    }

    /// 将全部跨端契约违规项格式化为紧凑的定向自修正反馈文本。
    public var feedbackSummary: String {
        violations.map { "[\($0.rule)] \($0.message)" }.joined(separator: "\n")
    }
}

/// 预编译跨端契约校验器使用的静态正则表达式集合以消除重复编译开销。
private enum CrossContractRegex {
    static let camelCase = try? NSRegularExpression(pattern: LLMConstants.crossContractCamelCasePattern)
    static let commandName = try? NSRegularExpression(pattern: LLMConstants.crossContractCommandNamePattern)
    static let pluginInvoke = try? NSRegularExpression(pattern: LLMConstants.crossContractPluginInvokePattern)
    static let contextInvoke = try? NSRegularExpression(pattern: LLMConstants.crossContractContextInvokePattern)
    static let dataCommandAttr = try? NSRegularExpression(pattern: LLMConstants.crossContractDataCommandAttrPattern)
    static let topicExtract = try? NSRegularExpression(pattern: LLMConstants.crossContractTopicExtractPattern)
    static let scriptBlock = try? NSRegularExpression(pattern: LLMConstants.crossContractScriptBlockPattern)
    static let onCommandFn = try? NSRegularExpression(pattern: LLMConstants.crossContractOnCommandFnPattern)
}

/// 零 I/O 执行主题双向闭合、样本载荷验真、Rust/HTML 字段对齐与指令白名单对齐的跨端校验器。
public struct CrossContractVerifier: Sendable {
    /// 初始化跨端契约确定性校验器。
    public init() {}

    /// 对插件联合草稿、清单与组件能力执行全部六项确定性跨端校验，支持复用预词法结果。
    public func verify(
        draft: RustPluginGenerationDraft,
        manifest: RustPluginManifest,
        capabilities: WidgetCapabilities,
        preLexed: RustLexedSource? = nil
    ) -> CrossContractResult {
        let lexed = preLexed ?? RustCodeLexer.lex(draft.rustSource)
        var violations: [CrossContractViolation] = []
        violations.append(
            contentsOf: verifyTopicClosure(
                draft: draft,
                manifest: manifest,
                capabilities: capabilities,
                lexed: lexed
            )
        )
        if let dataContract = draft.dataContract {
            violations.append(contentsOf: verifySamplePayloads(dataContract))
            violations.append(contentsOf: verifyRustFieldAlignment(dataContract, lexed: lexed))
            violations.append(contentsOf: verifyHTMLFieldAlignment(dataContract, html: draft.html))
        }
        violations.append(contentsOf: verifyRustCommandAlignment(draft.commandContract ?? [], lexed: lexed))
        violations.append(contentsOf: verifyHTMLCommandAlignment(draft.commandContract ?? [], html: draft.html))
        return CrossContractResult(passed: violations.isEmpty, violations: violations)
    }

    /// 校验项 1：核验 manifest、Rust 推送、HTML 订阅、能力声明与可选 dataContract 的主题双向闭合。
    private func verifyTopicClosure(
        draft: RustPluginGenerationDraft,
        manifest: RustPluginManifest,
        capabilities: WidgetCapabilities,
        lexed: RustLexedSource
    ) -> [CrossContractViolation] {
        let manifestTopics = Set(manifest.topics)
        let capTopics = Set(capabilities.pluginSubscriptions ?? [])
        let rustTopics = extractRustEmittedTopics(from: lexed)
        let htmlTopics = extractHTMLSubscribedPluginTopics(from: draft.html)
        var found: [CrossContractViolation] = []
        if manifestTopics != capTopics {
            found.append(
                CrossContractViolation(
                    rule: "topic_capabilities_mismatch",
                    message: "manifest.topics \(manifestTopics.sorted()) must equal capabilities.pluginSubscriptions \(capTopics.sorted())"
                )
            )
        }
        if manifestTopics != rustTopics {
            found.append(
                CrossContractViolation(
                    rule: "topic_rust_mismatch",
                    message: "Rust emitted topics \(rustTopics.sorted()) must exactly match manifest.topics \(manifestTopics.sorted())"
                )
            )
        }
        if manifestTopics != htmlTopics {
            found.append(
                CrossContractViolation(
                    rule: "topic_html_mismatch",
                    message: "HTML subscribed plugin topics \(htmlTopics.sorted()) must exactly match manifest.topics \(manifestTopics.sorted())"
                )
            )
        }
        if let dataContract = draft.dataContract {
            let contractTopics = Set(dataContract.map(\.topic))
            if contractTopics != manifestTopics {
                found.append(
                    CrossContractViolation(
                        rule: "topic_contract_mismatch",
                        message: "dataContract topics \(contractTopics.sorted()) must exactly match manifest.topics \(manifestTopics.sorted())"
                    )
                )
            }
        }
        return found
    }

    /// 校验项 2：核验每个主题契约字段满足 camelCase 且 samplePayload 非空且键值类型完全一致。
    private func verifySamplePayloads(_ contracts: [RustPluginTopicContract]) -> [CrossContractViolation] {
        var found: [CrossContractViolation] = []
        for contract in contracts {
            if contract.fields.isEmpty {
                found.append(
                    CrossContractViolation(
                        rule: "empty_contract_fields",
                        message: "dataContract for '\(contract.topic)' must declare at least one field"
                    )
                )
                continue
            }
            if contract.samplePayload.isEmpty {
                found.append(
                    CrossContractViolation(
                        rule: "empty_sample_payload",
                        message: "samplePayload for '\(contract.topic)' must be a non-empty JSON object"
                    )
                )
            }
            found.append(contentsOf: verifyFieldsAgainstSample(contract))
        }
        return found
    }

    /// 逐字段校验单个主题契约的 camelCase 命名规范及对应样本值存在性与基础类型匹配。
    private func verifyFieldsAgainstSample(_ contract: RustPluginTopicContract) -> [CrossContractViolation] {
        var found: [CrossContractViolation] = []
        for field in contract.fields {
            if !RegexMatchSupport.matches(CrossContractRegex.camelCase, in: field.name) {
                found.append(
                    CrossContractViolation(
                        rule: "invalid_field_name_case",
                        message: "Field '\(field.name)' in '\(contract.topic)' must be camelCase"
                    )
                )
            }
            guard let sampleValue = contract.samplePayload[field.name] else {
                found.append(
                    CrossContractViolation(
                        rule: "sample_payload_missing_field",
                        message: "samplePayload for '\(contract.topic)' is missing declared field '\(field.name)'"
                    )
                )
                continue
            }
            if !field.type.matches(sampleValue) {
                found.append(
                    CrossContractViolation(
                        rule: "sample_payload_type_mismatch",
                        message: "samplePayload['\(field.name)'] in '\(contract.topic)' does not match type '\(field.type.rawValue)'"
                    )
                )
            }
        }
        return found
    }

    /// 校验项 3：核验 dataContract 声明的每个字段键名均出现在 Rust 字符串字面量中。
    private func verifyRustFieldAlignment(
        _ contracts: [RustPluginTopicContract],
        lexed: RustLexedSource
    ) -> [CrossContractViolation] {
        var found: [CrossContractViolation] = []
        for contract in contracts {
            for field in contract.fields where !rustLiteralsContainField(field.name, in: lexed.stringLiterals) {
                found.append(
                    CrossContractViolation(
                        rule: "rust_missing_contract_field",
                        message: "Rust source does not emit declared field '\(field.name)' for topic '\(contract.topic)'"
                    )
                )
            }
        }
        return found
    }

    /// 校验项 4：核验 dataContract 声明的每个字段键名均在 HTML 脚本中被消费读取。
    private func verifyHTMLFieldAlignment(
        _ contracts: [RustPluginTopicContract],
        html: String
    ) -> [CrossContractViolation] {
        let scriptBody = extractScriptContent(from: html)
        var found: [CrossContractViolation] = []
        for contract in contracts {
            for field in contract.fields where !scriptConsumesField(field.name, in: scriptBody) {
                found.append(
                    CrossContractViolation(
                        rule: "html_missing_contract_field",
                        message: "HTML <script> does not consume declared field '\(field.name)' for topic '\(contract.topic)'"
                    )
                )
            }
        }
        return found
    }

    /// 校验项 5：核验非空 commandContract 中每条指令均符合命名规范并在 Rust on_command 中处理。
    private func verifyRustCommandAlignment(
        _ commands: [RustPluginCommandContract],
        lexed: RustLexedSource
    ) -> [CrossContractViolation] {
        guard !commands.isEmpty else {
            return []
        }
        var found: [CrossContractViolation] = []
        let handlerLiterals = extractOnCommandLiterals(from: lexed)
        for command in commands {
            if !RegexMatchSupport.matches(CrossContractRegex.commandName, in: command.name) {
                found.append(
                    CrossContractViolation(
                        rule: "invalid_command_name",
                        message: "Command '\(command.name)' must match '^[a-z][a-z0-9_-]{0,31}$'"
                    )
                )
                continue
            }
            guard let handlerLiterals else {
                found.append(
                    CrossContractViolation(
                        rule: "rust_missing_command_handler",
                        message: "Rust source must implement fn on_command to handle declared command '\(command.name)'"
                    )
                )
                continue
            }
            if !handlerLiterals.contains(command.name) {
                found.append(
                    CrossContractViolation(
                        rule: "rust_missing_command_handler",
                        message: "Rust on_command does not handle declared command '\(command.name)'"
                    )
                )
            }
        }
        return found
    }

    /// 校验项 6：核验 HTML 中调用的全部插件指令（plugin.invoke、ctx.invoke 与 data-sd-command）均位于白名单内。
    private func verifyHTMLCommandAlignment(
        _ commands: [RustPluginCommandContract],
        html: String
    ) -> [CrossContractViolation] {
        let allowed = Set(commands.map(\.name))
        let directInvoked = RegexMatchSupport.extractCaptureGroup(CrossContractRegex.pluginInvoke, in: html)
        let ctxInvoked = RegexMatchSupport.extractCaptureGroup(CrossContractRegex.contextInvoke, in: html)
        let attrInvoked = RegexMatchSupport.extractCaptureGroup(CrossContractRegex.dataCommandAttr, in: html)
        let invoked = Set(directInvoked + ctxInvoked + attrInvoked)
        var found: [CrossContractViolation] = []
        for commandName in invoked.sorted() where !allowed.contains(commandName) {
            found.append(
                CrossContractViolation(
                    rule: "html_undeclared_plugin_command",
                    message: "HTML invokes undeclared plugin command '\(commandName)' missing from commandContract"
                )
            )
        }
        return found
    }

    /// 从词法抽取的 Rust 字符串字面量池中提取全部合法插件信号主题集合。
    private func extractRustEmittedTopics(from lexed: RustLexedSource) -> Set<String> {
        var topics: Set<String> = []
        for literal in lexed.stringLiterals {
            for candidate in RegexMatchSupport.extractFullMatches(CrossContractRegex.topicExtract, in: literal)
                where PluginSignalTopicValidator.isValidPluginSignalTopic(candidate) {
                topics.insert(candidate)
            }
        }
        return topics
    }

    /// 从沙箱 HTML 中提取全部已订阅的插件信号主题集合（兼容 subscribe 与 defineWidget.topics）。
    private func extractHTMLSubscribedPluginTopics(from html: String) -> Set<String> {
        let allTopics = SandboxCodeAuditor.extractSubscribedTopics(from: html)
        return Set(allTopics.filter { PluginSignalTopicValidator.isValidPluginSignalTopic($0) })
    }

    /// 判断 Rust 字符串字面量池中是否包含指定字段名的独立键或内嵌 JSON 键字面量。
    private func rustLiteralsContainField(_ fieldName: String, in literals: [String]) -> Bool {
        let quotedKey = "\"\(fieldName)\""
        return literals.contains { literal in
            literal == fieldName || literal.contains(quotedKey)
        }
    }

    /// 抽取 HTML 中全部 script 标签正文，若无独立 script 标签则回退至完整 HTML 文本。
    private func extractScriptContent(from html: String) -> String {
        let scripts = RegexMatchSupport.extractCaptureGroup(CrossContractRegex.scriptBlock, in: html)
        return scripts.isEmpty ? html : scripts.joined(separator: "\n")
    }

    /// 判断脚本正文是否通过点访问、可选链、下标访问或对象解构消费了指定字段名。
    private func scriptConsumesField(_ fieldName: String, in script: String) -> Bool {
        let escaped = NSRegularExpression.escapedPattern(for: fieldName)
        let dotPattern = #"(?:\?\.|\.)\s*"# + escaped + #"\b"#
        if RegexMatchSupport.matches(pattern: dotPattern, in: script) {
            return true
        }
        let bracketPattern = #"\[\s*['\"]"# + escaped + #"['\"]\s*\]"#
        if RegexMatchSupport.matches(pattern: bracketPattern, in: script) {
            return true
        }
        let destructurePattern = #"\{[^}]*\b"# + escaped + #"\b[^}]*\}"#
        return RegexMatchSupport.matches(pattern: destructurePattern, in: script)
    }

    /// 定位 Rust 去注释代码视图中的 fn on_command 函数体并提取其中的全部字符串字面量。
    private func extractOnCommandLiterals(from lexed: RustLexedSource) -> Set<String>? {
        let code = lexed.codeView
        guard let regex = CrossContractRegex.onCommandFn else {
            return nil
        }
        let fullRange = NSRange(code.startIndex ..< code.endIndex, in: code)
        guard let match = regex.firstMatch(in: code, range: fullRange),
              let matchRange = Range(match.range, in: code),
              let body = RustCodeLexer.extractFirstBracedBlock(from: matchRange.upperBound, in: code) else {
            return nil
        }
        return Set(lexed.extractStringLiterals(in: body))
    }
}
