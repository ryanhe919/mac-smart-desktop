// 对 AI 生成或本地导入的 Rust 插件源码执行词法级静态安全审计并校验声明权限边界。
import Foundation
import SmartDesktopCore

/// 表示单条 Rust 静态安全审计拦截到的违规项规则标识与可读说明。
public struct RustAuditViolation: Sendable, Equatable {
    public let rule: String
    public let message: String

    /// 使用规则标识与违规说明初始化单条 Rust 安全审计违规项。
    public init(rule: String, message: String) {
        self.rule = rule
        self.message = message
    }
}

/// 封装 Rust 插件源码静态安全审计的通过结果与违规诊断反馈。
public struct RustAuditResult: Sendable, Equatable {
    public let passed: Bool
    public let violations: [RustAuditViolation]

    /// 使用通过标志与违规明细列表初始化 Rust 安全审计结果。
    public init(passed: Bool, violations: [RustAuditViolation]) {
        self.passed = passed
        self.violations = violations
    }

    /// 将全部违规项拼装为可供模型自修正重试消费的紧凑反馈文本。
    public var feedbackSummary: String {
        violations.map { "[\($0.rule)] \($0.message)" }.joined(separator: "\n")
    }
}

/// 基于词法剥注释与别名展开拦截 unsafe、FFI、敏感路径、外网、文件写入与危险子进程的审计器。
public struct RustCodeAuditor: Sendable {
    /// 初始化 Rust 源码静态安全审计器。
    public init() {}

    /// 对给定 Rust 源码与声明权限清单执行词法级全量静态安全审查并返回审计结果。
    public func audit(source: String, permissions: PluginPermissions) -> RustAuditResult {
        var violations: [RustAuditViolation] = []
        let trimmed = source.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            violations.append(RustAuditViolation(rule: "empty_source", message: "Rust source code must not be empty"))
            return RustAuditResult(passed: false, violations: violations)
        }
        if source.utf8.count > LLMConstants.rustPluginMaxSourceBytes {
            violations.append(
                RustAuditViolation(rule: "source_too_large", message: "Rust source exceeds 65536 byte safety limit")
            )
        }
        let lexed = RustCodeLexer.lex(source)
        violations.append(contentsOf: checkForbiddenPatterns(in: lexed))
        violations.append(contentsOf: checkSensitivePaths(in: lexed, declaredPaths: permissions.readFilesystemPaths))
        violations.append(contentsOf: checkSubprocessUsage(in: lexed, declaredAllowed: permissions.spawnSubprocess))
        violations.append(contentsOf: checkNetworkUsage(in: lexed, declaredLocalhost: permissions.networkLocalhost))
        violations.append(contentsOf: checkStdoutFlushDiscipline(in: lexed))
        return RustAuditResult(passed: violations.isEmpty, violations: violations)
    }

    /// 在去注释且展开导入别名的代码视图上扫描 unsafe、原始 C FFI 与文件写入删除禁令。
    private func checkForbiddenPatterns(in lexed: RustLexedSource) -> [RustAuditViolation] {
        var found: [RustAuditViolation] = []
        let code = lexed.expandedCodeView
        for entry in LLMConstants.rustAuditForbiddenRules where matches(pattern: entry.pattern, in: code) {
            found.append(RustAuditViolation(rule: entry.rule, message: entry.message))
        }
        let abiTokens = extractCaptureGroup(pattern: LLMConstants.rustAuditExternABIPattern, in: code)
        for token in abiTokens {
            guard let idx = Int(token), lexed.stringLiterals.indices.contains(idx) else {
                continue
            }
            if LLMConstants.rustAuditForbiddenExternABIs.contains(lexed.stringLiterals[idx]) {
                found.append(
                    RustAuditViolation(
                        rule: "forbidden_extern_c",
                        message: "Forbidden raw C FFI extern \"\(lexed.stringLiterals[idx])\" declaration"
                    )
                )
            }
        }
        return found
    }

    /// 仅扫描字符串字面量池与权限路径声明以拦截敏感凭据路径并杜绝注释误杀。
    private func checkSensitivePaths(
        in lexed: RustLexedSource,
        declaredPaths: [String]
    ) -> [RustAuditViolation] {
        var found: [RustAuditViolation] = []
        var matchedNeedles: Set<String> = []
        for literal in lexed.stringLiterals {
            let lowered = literal.lowercased()
            for needle in LLMConstants.rustAuditSensitivePathNeedles where lowered.contains(needle) {
                if matchedNeedles.insert(needle).inserted {
                    found.append(
                        RustAuditViolation(
                            rule: "sensitive_path",
                            message: "Forbidden sensitive path reference '\(needle)' in Rust source"
                        )
                    )
                }
            }
        }
        for path in declaredPaths {
            let loweredPath = path.lowercased()
            if LLMConstants.rustAuditSensitivePathNeedles.contains(where: { loweredPath.contains($0) }) {
                found.append(
                    RustAuditViolation(
                        rule: "sensitive_declared_path",
                        message: "Declared filesystem path '\(path)' touches a forbidden sensitive location"
                    )
                )
            }
        }
        return found
    }

    /// 校验子进程权限声明、拦截动态变量命令绕过与危险命令，并仅扫描 osascript 相邻参数。
    private func checkSubprocessUsage(in lexed: RustLexedSource, declaredAllowed: Bool) -> [RustAuditViolation] {
        let code = lexed.expandedCodeView
        let commandCalls = matchRanges(pattern: LLMConstants.rustAuditCommandUsagePattern, in: code)
        let sdkCmdCalls = matchRanges(pattern: LLMConstants.rustAuditRunCmdReadonlyPattern, in: code)
        var found: [RustAuditViolation] = []
        if !commandCalls.isEmpty || !sdkCmdCalls.isEmpty, !declaredAllowed {
            found.append(
                RustAuditViolation(
                    rule: "undeclared_subprocess",
                    message: "Rust source spawns subprocesses but permissions.spawnSubprocess is false"
                )
            )
        }
        for callRange in commandCalls {
            found.append(contentsOf: auditCommandNewCall(after: callRange.upperBound, in: lexed))
        }
        for callRange in sdkCmdCalls {
            found.append(contentsOf: auditSDKCommandCall(after: callRange.upperBound, in: lexed))
        }
        return found
    }

    /// 审查单次 Command::new(...) 调用，强制可执行文件为静态字符串字面量并局部检查 osascript 参数。
    private func auditCommandNewCall(after openParenEnd: String.Index, in lexed: RustLexedSource) -> [RustAuditViolation] {
        let code = lexed.expandedCodeView
        guard let extracted = RustCodeLexer.extractBalancedParentheses(afterOpenParen: openParenEnd, in: code),
              let rawCommand = lexed.resolveSingleStringLiteral(extracted.content) else {
            return [
                RustAuditViolation(
                    rule: "dynamic_subprocess",
                    message: "Command::new argument must be a static string literal"
                ),
            ]
        }
        let tail = RustCodeLexer.extractStatementTail(from: extracted.endIndex, in: code)
        let argLiterals = lexed.extractStringLiterals(in: tail)
        return validateSubprocessTarget(rawCommand: rawCommand, adjacentArgs: argLiterals)
    }

    /// 审查单次 ctx.run_cmd_readonly(bin, args) 调用并校验首参为静态字符串字面量。
    private func auditSDKCommandCall(after openParenEnd: String.Index, in lexed: RustLexedSource) -> [RustAuditViolation] {
        let code = lexed.expandedCodeView
        guard let extracted = RustCodeLexer.extractBalancedParentheses(afterOpenParen: openParenEnd, in: code) else {
            return [
                RustAuditViolation(
                    rule: "dynamic_subprocess",
                    message: "run_cmd_readonly executable must be a static string literal"
                ),
            ]
        }
        let args = RustCodeLexer.splitTopLevelArguments(extracted.content)
        guard let firstArg = args.first,
              let rawCommand = lexed.resolveSingleStringLiteral(firstArg) else {
            return [
                RustAuditViolation(
                    rule: "dynamic_subprocess",
                    message: "run_cmd_readonly executable must be a static string literal"
                ),
            ]
        }
        let remainingSlice = args.dropFirst().joined(separator: ",")
        let argLiterals = lexed.extractStringLiterals(in: remainingSlice)
        return validateSubprocessTarget(rawCommand: rawCommand, adjacentArgs: argLiterals)
    }

    /// 校验静态子进程可执行文件名是否命中危险黑名单或 osascript 相邻参数写操作禁令。
    private func validateSubprocessTarget(rawCommand: String, adjacentArgs: [String]) -> [RustAuditViolation] {
        let baseName = URL(fileURLWithPath: rawCommand).lastPathComponent.lowercased()
        if LLMConstants.rustAuditDangerousCommands.contains(baseName) {
            return [
                RustAuditViolation(
                    rule: "dangerous_subprocess",
                    message: "Forbidden dangerous subprocess '\(rawCommand)'"
                ),
            ]
        }
        if baseName == LLMConstants.rustAuditOsascriptName {
            let joinedArgs = adjacentArgs.joined(separator: " ").lowercased()
            if LLMConstants.rustAuditOsascriptWriteNeedles.contains(where: { joinedArgs.contains($0) }) {
                return [
                    RustAuditViolation(
                        rule: "dangerous_osascript",
                        message: "Forbidden mutating or shell-invoking osascript usage"
                    ),
                ]
            }
        }
        return []
    }

    /// 校验网络权限声明、单字符串/元组/非常量连接目标及字符串池中显式外网 HTTP 主机。
    private func checkNetworkUsage(in lexed: RustLexedSource, declaredLocalhost: Bool) -> [RustAuditViolation] {
        let code = lexed.expandedCodeView
        var found: [RustAuditViolation] = []
        if matches(pattern: LLMConstants.rustAuditNetworkUsagePattern, in: code), !declaredLocalhost {
            found.append(
                RustAuditViolation(
                    rule: "undeclared_network",
                    message: "Rust source uses std::net socket APIs but permissions.networkLocalhost is false"
                )
            )
        }
        let netCalls = matchRanges(pattern: LLMConstants.rustAuditNetworkCallPattern, in: code)
        for callRange in netCalls {
            found.append(contentsOf: auditNetworkCall(after: callRange.upperBound, in: lexed))
        }
        for literal in lexed.stringLiterals {
            let urlHosts = extractCaptureGroup(pattern: LLMConstants.rustAuditHTTPURLPattern, in: literal)
            for host in urlHosts where !isLoopbackHost(host) {
                found.append(
                    RustAuditViolation(
                        rule: "external_http_url",
                        message: "Forbidden external HTTP(S) host '\(host)'"
                    )
                )
            }
        }
        return found
    }

    /// 审查单次 connect/bind/connect_timeout 调用参数，覆盖单字符串、元组与非常量绕过。
    private func auditNetworkCall(after openParenEnd: String.Index, in lexed: RustLexedSource) -> [RustAuditViolation] {
        let code = lexed.expandedCodeView
        guard let extracted = RustCodeLexer.extractBalancedParentheses(afterOpenParen: openParenEnd, in: code),
              let firstArg = RustCodeLexer.splitTopLevelArguments(extracted.content).first else {
            return [makeDynamicNetworkViolation()]
        }
        if let target = lexed.resolveSingleStringLiteral(firstArg) {
            return isLoopbackEndpoint(target) ? [] : [makeNonLoopbackViolation(target)]
        }
        if let tupleHost = resolveTupleHostLiteral(firstArg, in: lexed) {
            return isLoopbackHost(tupleHost) ? [] : [makeNonLoopbackViolation(tupleHost)]
        }
        if LLMConstants.rustAuditLoopbackTuplePatterns.contains(where: { matches(pattern: $0, in: firstArg) }) {
            return []
        }
        return [makeDynamicNetworkViolation()]
    }

    /// 在未使用 sd_plugin_sdk 且存在循环 println! 时校验是否显式调用 flush() 避免管道缓冲卡死。
    private func checkStdoutFlushDiscipline(in lexed: RustLexedSource) -> [RustAuditViolation] {
        let code = lexed.codeView
        if matches(pattern: LLMConstants.rustAuditSDKUsagePattern, in: code) {
            return []
        }
        guard matches(pattern: LLMConstants.rustAuditLoopPattern, in: code),
              matches(pattern: LLMConstants.rustAuditPrintlnPattern, in: code),
              !matches(pattern: LLMConstants.rustAuditFlushPattern, in: code) else {
            return []
        }
        return [
            RustAuditViolation(
                rule: "missing_stdout_flush",
                message: "Looping println! without sd_plugin_sdk must call stdout().flush() to avoid pipe buffering"
            ),
        ]
    }

    /// 解析元组写法 ("host", port) 中的静态主机字符串字面量。
    private func resolveTupleHostLiteral(_ expr: String, in lexed: RustLexedSource) -> String? {
        let trimmed = expr.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let token = extractCaptureGroup(pattern: LLMConstants.rustAuditTupleHostPattern, in: trimmed).first,
              let idx = Int(token),
              lexed.stringLiterals.indices.contains(idx) else {
            return nil
        }
        return lexed.stringLiterals[idx]
    }

    /// 构造非本机回环静态网络目标的违规项。
    private func makeNonLoopbackViolation(_ target: String) -> RustAuditViolation {
        RustAuditViolation(
            rule: "non_loopback_network",
            message: "Forbidden non-loopback network endpoint '\(target)'"
        )
    }

    /// 构造网络目标为非常量变量或动态表达式时的违规项。
    private func makeDynamicNetworkViolation() -> RustAuditViolation {
        RustAuditViolation(
            rule: "non_loopback_network",
            message: "Network connect/bind target must be a static loopback literal (127.0.0.1, localhost, or ::1)"
        )
    }

    /// 判断套接字地址字符串（如 127.0.0.1:8080 或 [::1]:9000）是否指向本机回环地址。
    private func isLoopbackEndpoint(_ endpoint: String) -> Bool {
        let trimmed = endpoint.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed == "[::1]" || trimmed.hasPrefix("[::1]:") || trimmed == "::1" {
            return true
        }
        let host = trimmed.split(separator: ":").first.map(String.init) ?? trimmed
        return isLoopbackHost(host)
    }

    /// 判断裸主机名或 IP 字面量是否位于本机回环白名单中。
    private func isLoopbackHost(_ host: String) -> Bool {
        let normalized = host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return LLMConstants.rustAuditLoopbackHosts.contains(normalized)
    }

    /// 判断源码是否命中指定正则表达式模式。
    private func matches(pattern: String, in text: String) -> Bool {
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return false
        }
        let range = NSRange(text.startIndex ..< text.endIndex, in: text)
        return regex.firstMatch(in: text, range: range) != nil
    }

    /// 返回指定正则表达式在文本中的全部匹配区间列表。
    private func matchRanges(pattern: String, in text: String) -> [Range<String.Index>] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return []
        }
        let range = NSRange(text.startIndex ..< text.endIndex, in: text)
        return regex.matches(in: text, range: range).compactMap { Range($0.range, in: text) }
    }

    /// 提取源码中指定正则表达式全部匹配项的第一捕获组字符串列表。
    private func extractCaptureGroup(pattern: String, in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return []
        }
        let range = NSRange(text.startIndex ..< text.endIndex, in: text)
        return regex.matches(in: text, range: range).compactMap { match in
            guard match.numberOfRanges > 1,
                  let swiftRange = Range(match.range(at: 1), in: text) else {
                return nil
            }
            return String(text[swiftRange])
        }
    }
}
