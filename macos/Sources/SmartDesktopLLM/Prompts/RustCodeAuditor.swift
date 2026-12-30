// 对 AI 生成或本地导入的 Rust 插件源码执行静态安全审计并校验声明权限边界。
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

/// 拦截 unsafe、原始 FFI、敏感路径、外网连接、文件写入与危险子进程的 Rust 静态安全审计器。
public struct RustCodeAuditor: Sendable {
    /// 初始化 Rust 源码静态安全审计器。
    public init() {}

    /// 对给定 Rust 源码与声明权限清单执行全量静态安全审查并返回审计结果。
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
        violations.append(contentsOf: checkForbiddenPatterns(in: source))
        violations.append(contentsOf: checkSensitivePaths(in: source, declaredPaths: permissions.readFilesystemPaths))
        violations.append(contentsOf: checkSubprocessUsage(in: source, declaredAllowed: permissions.spawnSubprocess))
        violations.append(contentsOf: checkNetworkUsage(in: source, declaredLocalhost: permissions.networkLocalhost))
        return RustAuditResult(passed: violations.isEmpty, violations: violations)
    }

    /// 扫描 unsafe 块、原始 C FFI 与文件系统写入或删除 API 禁用模式。
    private func checkForbiddenPatterns(in source: String) -> [RustAuditViolation] {
        var found: [RustAuditViolation] = []
        for entry in LLMConstants.rustAuditForbiddenRules where matches(pattern: entry.pattern, in: source) {
            found.append(RustAuditViolation(rule: entry.rule, message: entry.message))
        }
        return found
    }

    /// 拦截源码或权限路径列表中涉及 SSH、AWS、Keychain 与浏览器凭据库等敏感路径。
    private func checkSensitivePaths(in source: String, declaredPaths: [String]) -> [RustAuditViolation] {
        var found: [RustAuditViolation] = []
        let loweredSource = source.lowercased()
        for needle in LLMConstants.rustAuditSensitivePathNeedles where loweredSource.contains(needle) {
            found.append(
                RustAuditViolation(
                    rule: "sensitive_path",
                    message: "Forbidden sensitive path reference '\(needle)' in Rust source"
                )
            )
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

    /// 校验子进程调用权限声明并拦截危险命令行或写操作 osascript 调用。
    private func checkSubprocessUsage(in source: String, declaredAllowed: Bool) -> [RustAuditViolation] {
        var found: [RustAuditViolation] = []
        let usesCommand = matches(pattern: LLMConstants.rustAuditCommandUsagePattern, in: source)
        if usesCommand, !declaredAllowed {
            found.append(
                RustAuditViolation(
                    rule: "undeclared_subprocess",
                    message: "Rust source uses Command::new but permissions.spawnSubprocess is false"
                )
            )
        }
        let commands = extractCaptureGroup(pattern: LLMConstants.rustAuditCommandNewPattern, in: source)
        for rawCommand in commands {
            let baseName = URL(fileURLWithPath: rawCommand).lastPathComponent.lowercased()
            if LLMConstants.rustAuditDangerousCommands.contains(baseName) {
                found.append(
                    RustAuditViolation(
                        rule: "dangerous_subprocess",
                        message: "Forbidden dangerous subprocess '\(rawCommand)'"
                    )
                )
            } else if baseName == "osascript" {
                let lowered = source.lowercased()
                if LLMConstants.rustAuditOsascriptWriteNeedles.contains(where: { lowered.contains($0) }) {
                    found.append(
                        RustAuditViolation(
                            rule: "dangerous_osascript",
                            message: "Forbidden mutating or shell-invoking osascript usage"
                        )
                    )
                }
            }
        }
        return found
    }

    /// 校验网络 API 使用必须声明 networkLocalhost 且目标主机严格限定为本机回环地址。
    private func checkNetworkUsage(in source: String, declaredLocalhost: Bool) -> [RustAuditViolation] {
        var found: [RustAuditViolation] = []
        let usesNet = matches(pattern: LLMConstants.rustAuditNetworkUsagePattern, in: source)
        if usesNet, !declaredLocalhost {
            found.append(
                RustAuditViolation(
                    rule: "undeclared_network",
                    message: "Rust source uses std::net socket APIs but permissions.networkLocalhost is false"
                )
            )
        }
        let targets = extractCaptureGroup(pattern: LLMConstants.rustAuditNetworkTargetPattern, in: source)
        for target in targets where !isLoopbackEndpoint(target) {
            found.append(
                RustAuditViolation(
                    rule: "non_loopback_network",
                    message: "Forbidden non-loopback network endpoint '\(target)'"
                )
            )
        }
        let urlHosts = extractCaptureGroup(pattern: LLMConstants.rustAuditHTTPURLPattern, in: source)
        for host in urlHosts where !isLoopbackHost(host) {
            found.append(
                RustAuditViolation(
                    rule: "external_http_url",
                    message: "Forbidden external HTTP(S) host '\(host)'"
                )
            )
        }
        return found
    }

    /// 判断套接字地址字符串（如 127.0.0.1:8080 或 [::1]:9000）是否指向本机回环地址。
    private func isLoopbackEndpoint(_ endpoint: String) -> Bool {
        let trimmed = endpoint.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed.hasPrefix("[::1]") {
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
