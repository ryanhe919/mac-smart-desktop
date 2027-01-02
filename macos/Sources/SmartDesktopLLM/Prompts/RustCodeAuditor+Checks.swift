// 扩展 RustCodeAuditor 提供预编译正则表、危险导入、类型别名、OpenOptions 与网络目标深度校验。
import Foundation
import SmartDesktopCore

/// 预编译 RustCodeAuditor 全部静态安全审计正则表达式以消除逐次调用重复编译开销。
enum RustAuditRegex {
    static let forbiddenRules: [(rule: String, regex: NSRegularExpression, message: String)] =
        LLMConstants.rustAuditForbiddenRules.compactMap { entry in
            guard let regex = try? NSRegularExpression(pattern: entry.pattern) else {
                return nil
            }
            return (entry.rule, regex, entry.message)
        }

    static let externABI = try? NSRegularExpression(pattern: LLMConstants.rustAuditExternABIPattern)
    static let commandUsage = try? NSRegularExpression(pattern: LLMConstants.rustAuditCommandUsagePattern)
    static let runCmdReadonly = try? NSRegularExpression(pattern: LLMConstants.rustAuditRunCmdReadonlyPattern)
    static let networkUsage = try? NSRegularExpression(pattern: LLMConstants.rustAuditNetworkUsagePattern)
    static let networkCall = try? NSRegularExpression(pattern: LLMConstants.rustAuditNetworkCallPattern)
    static let sendToCall = try? NSRegularExpression(pattern: LLMConstants.rustAuditSendToCallPattern)
    static let udpSocketMarker = try? NSRegularExpression(pattern: LLMConstants.rustAuditUdpSocketMarkerPattern)
    static let methodConnectCall = try? NSRegularExpression(pattern: LLMConstants.rustAuditMethodConnectCallPattern)
    static let httpURL = try? NSRegularExpression(pattern: LLMConstants.rustAuditHTTPURLPattern)
    static let tupleHost = try? NSRegularExpression(pattern: LLMConstants.rustAuditTupleHostPattern)
    static let loopbackTuples: [NSRegularExpression] = LLMConstants.rustAuditLoopbackTuplePatterns.compactMap {
        try? NSRegularExpression(pattern: $0)
    }

    static let sdkUsage = try? NSRegularExpression(pattern: LLMConstants.rustAuditSDKUsagePattern)
    static let loopKeyword = try? NSRegularExpression(pattern: LLMConstants.rustAuditLoopPattern)
    static let printlnMacro = try? NSRegularExpression(pattern: LLMConstants.rustAuditPrintlnPattern)
    static let flushCall = try? NSRegularExpression(pattern: LLMConstants.rustAuditFlushPattern)
    static let typeAlias = try? NSRegularExpression(pattern: LLMConstants.rustAuditTypeAliasPattern)
    static let identifier = try? NSRegularExpression(pattern: LLMConstants.rustAuditIdentifierPattern)
    static let openOptionsContext = try? NSRegularExpression(pattern: LLMConstants.rustAuditOpenOptionsContextPattern)
    static let openOptionsAnyMethod = try? NSRegularExpression(
        pattern: LLMConstants.rustAuditOpenOptionsAnyMethodPattern
    )
    static let openOptionsStrictMethod = try? NSRegularExpression(
        pattern: LLMConstants.rustAuditOpenOptionsStrictMethodPattern
    )
    static let staticStringArray = try? NSRegularExpression(pattern: LLMConstants.rustAuditStaticStringArrayPattern)
}

/// 为 RustCodeAuditor 扩展导入禁令、类型别名拦截、OpenOptions 写模式守卫与 URL/端口校验辅助方法。
extension RustCodeAuditor {
    /// 拦截直接导入或通配符导入危险文件系统写入、符号链接、进程扩展与网络解析项的 use 声明。
    func checkForbiddenImports(in lexed: RustLexedSource) -> [RustAuditViolation] {
        var found: [RustAuditViolation] = []
        var flaggedPaths: Set<String> = []
        for path in lexed.importedPaths {
            guard isForbiddenImportPath(path), flaggedPaths.insert(path).inserted else {
                continue
            }
            found.append(
                RustAuditViolation(
                    rule: "forbidden_dangerous_import",
                    message: "Forbidden dangerous use import '\(path)'"
                )
            )
        }
        return found
    }

    /// 拦截指向 Command、TcpStream、TcpListener、UdpSocket、OpenOptions 或 File 的 Rust type 别名声明。
    func checkForbiddenTypeAliases(in lexed: RustLexedSource) -> [RustAuditViolation] {
        let rhsExpressions = RegexMatchSupport.extractCaptureGroup(RustAuditRegex.typeAlias, in: lexed.expandedCodeView)
        var found: [RustAuditViolation] = []
        for rhs in rhsExpressions {
            let identifiers = RegexMatchSupport.extractFullMatches(RustAuditRegex.identifier, in: rhs)
            if identifiers.contains(where: { referencesForbiddenAliasTarget($0, useAliases: lexed.useAliases) }) {
                found.append(
                    RustAuditViolation(
                        rule: "forbidden_type_alias",
                        message: "Forbidden type alias referencing restricted process, socket, or file type"
                    )
                )
            }
        }
        return found
    }

    /// 拦截 OpenOptions 写/创建/截断/追加调用中所有非静态 false 的参数表达式以阻断布尔变量绕过。
    func checkOpenOptionsWriteModes(in lexed: RustLexedSource) -> [RustAuditViolation] {
        let code = lexed.expandedCodeView
        let hasContext = RegexMatchSupport.matches(RustAuditRegex.openOptionsContext, in: code)
        let methodRegex = hasContext ? RustAuditRegex.openOptionsAnyMethod : RustAuditRegex.openOptionsStrictMethod
        for callRange in RegexMatchSupport.matchRanges(methodRegex, in: code) {
            guard let extracted = RustCodeLexer.extractBalancedParentheses(
                afterOpenParen: callRange.upperBound,
                in: code
            ) else {
                return [makeOpenOptionsWriteViolation()]
            }
            let arg = extracted.content.trimmingCharacters(in: .whitespacesAndNewlines)
            if arg != LLMConstants.rustAuditOpenOptionsFalseLiteral {
                return [makeOpenOptionsWriteViolation()]
            }
        }
        return []
    }

    /// 扫描字符串字面量池中的 HTTP(S) 链接并使用 URL.host 校验回环白名单以防 userinfo 绕过。
    func checkHTTPURLLiterals(in lexed: RustLexedSource) -> [RustAuditViolation] {
        var found: [RustAuditViolation] = []
        for literal in lexed.stringLiterals {
            for rawMatch in RegexMatchSupport.extractFullMatches(RustAuditRegex.httpURL, in: literal) {
                let cleaned = rawMatch.trimmingCharacters(in: LLMConstants.rustAuditURLTrimCharacters)
                guard let host = URL(string: cleaned)?.host, !host.isEmpty else {
                    found.append(
                        RustAuditViolation(
                            rule: "external_http_url",
                            message: "Malformed or unparseable HTTP(S) URL '\(cleaned)'"
                        )
                    )
                    continue
                }
                if !isLoopbackHost(host) {
                    found.append(
                        RustAuditViolation(
                            rule: "external_http_url",
                            message: "Forbidden external HTTP(S) host '\(host)'"
                        )
                    )
                }
            }
        }
        return found
    }

    /// 判断规范化后的 use 导入路径是否命中危险文件系统、进程或网络后缀禁令。
    private func isForbiddenImportPath(_ path: String) -> Bool {
        LLMConstants.rustAuditForbiddenImportSuffixes.contains { suffix in
            path == suffix || path.hasSuffix("::\(suffix)")
        }
    }

    /// 判断类型别名右值标识符是否直接或经由 use 别名指向受限系统类型。
    private func referencesForbiddenAliasTarget(_ identifier: String, useAliases: [String: String]) -> Bool {
        if LLMConstants.rustAuditForbiddenTypeAliasTargets.contains(identifier) {
            return true
        }
        guard let target = useAliases[identifier] else {
            return false
        }
        let leaf = target.components(separatedBy: "::").last ?? target
        return LLMConstants.rustAuditForbiddenTypeAliasTargets.contains(leaf)
    }

    /// 构造 OpenOptions 非静态 false 写模式参数的统一审计违规项。
    private func makeOpenOptionsWriteViolation() -> RustAuditViolation {
        RustAuditViolation(
            rule: "forbidden_open_options_write",
            message: "Forbidden OpenOptions write mode; argument must be literal false"
        )
    }

    /// 校验套接字地址端口部分为 0 至 65535 的纯数字字符串。
    func isValidPortString(_ portText: Substring) -> Bool {
        guard !portText.isEmpty,
              portText.allSatisfy(\.isASCII),
              portText.allSatisfy(\.isNumber),
              let port = Int(portText) else {
            return false
        }
        return port >= 0 && port <= LLMConstants.rustAuditMaxPortNumber
    }
}
