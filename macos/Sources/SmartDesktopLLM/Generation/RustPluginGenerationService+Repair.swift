// 扩展 RustPluginGenerationService 实现锁定 manifest/dataContract/html 的轻量 Rust 编译修复闭环。
import Foundation
import SmartDesktopCore

/// 映射 rustc --error-format=json 输出的单条结构化编译诊断消息。
private struct RustcJSONDiagnostic: Decodable {
    let level: String?
    let message: String?
    let code: RustcDiagnosticCode?
    let spans: [RustcDiagnosticSpan]?
}

/// 映射 rustc JSON 诊断中的错误码对象。
private struct RustcDiagnosticCode: Decodable {
    let code: String?
}

/// 映射 rustc JSON 诊断中的源码位置与可选自动替换建议。
private struct RustcDiagnosticSpan: Decodable {
    let fileName: String?
    let lineStart: Int?
    let columnStart: Int?
    let isPrimary: Bool?
    let suggestedReplacement: String?

    /// 映射 rustc JSON 下划线键名。
    private enum CodingKeys: String, CodingKey {
        case fileName = "file_name"
        case lineStart = "line_start"
        case columnStart = "column_start"
        case isPrimary = "is_primary"
        case suggestedReplacement = "suggested_replacement"
    }
}

/// 为 RustPluginGenerationService 扩展增量编译、锁 HTML 仅修 Rust 源码与结构化诊断提取能力。
extension RustPluginGenerationService {
    /// 执行初次双端草稿审校及最多两轮锁定 manifest/dataContract/html 仅修 Rust 源码的编译闭环。
    func generateAuditAndCompile(
        prompt: String,
        runContext: PluginGenerationRunContext
    ) async throws -> (AuditedPluginDraft, RustPluginCompileOutput) {
        let initial = try await generateAndAuditDraft(
            prompt: prompt,
            initialFeedback: nil,
            runContext: runContext
        )
        return try await compileWithRustRepairLoop(
            initial: initial,
            targetWidgetId: nil,
            runContext: runContext
        )
    }

    /// 对已通过静态三层守卫的插件草稿执行本机编译及最多两轮锁契约仅修 Rust 源码的自愈闭环。
    func compileWithRustRepairLoop(
        initial: AuditedPluginDraft,
        targetWidgetId: String?,
        runContext: PluginGenerationRunContext
    ) async throws -> (AuditedPluginDraft, RustPluginCompileOutput) {
        var current = initial
        var lastCompileError = "Rust 插件编译失败"

        for compileAttempt in 0 ... maxCompileRetries {
            guard hasRemainingLocalCompileBudget(runContext: runContext) else {
                AppLogger.warning(
                    category: .llm,
                    "Rust plugin local compile skipped due to low time budget",
                    detail: "plugin=\(current.manifest.id) attempt=\(compileAttempt + 1)"
                )
                throw SmartDesktopError.pluginCompileFailed(LLMConstants.rustPluginStatusBudgetExceeded)
            }
            await emitProgress(
                state: .generating,
                targetWidgetId: targetWidgetId,
                message: LLMConstants.rustPluginStatusCompiling,
                runContext: runContext
            )
            let compileRequest = RustPluginCompileRequest(
                manifest: current.manifest,
                rustSource: current.draft.rustSource
            )
            do {
                let output = try await compiler.compile(compileRequest)
                return (current, output)
            } catch let error as SmartDesktopError where error.code == .pluginCompileFailed {
                lastCompileError = error.userMessage
                AppLogger.warning(category: .llm, "Rust plugin compile failed (attempt \(compileAttempt + 1))", detail: lastCompileError)
                if compileAttempt < maxCompileRetries {
                    try await prepareCompileRetry(
                        attempt: compileAttempt + 1,
                        lastCompileError: lastCompileError,
                        runContext: runContext
                    )
                    current = try await repairRustSourceOnly(
                        locked: current,
                        compileError: lastCompileError,
                        runContext: runContext
                    )
                }
            }
        }
        throw SmartDesktopError.pluginCompileFailed(lastCompileError)
    }

    /// 锁定已过审的 manifest、dataContract、commandContract 与 html，仅通过轻量草稿修复 Rust 源码并复检。
    func repairRustSourceOnly(
        locked: AuditedPluginDraft,
        compileError: String,
        runContext: PluginGenerationRunContext
    ) async throws -> AuditedPluginDraft {
        var auditFeedback: String?
        var lastReason = "修复后的 Rust 源码未通过静态安全与跨端契约审计"

        for auditAttempt in 0 ... maxAuditRetries {
            if auditAttempt > 0 {
                try await prepareAuditRetry(
                    attempt: auditAttempt,
                    lastAuditReason: lastReason,
                    runContext: runContext
                )
            }
            let request = buildRustRepairRequest(
                locked: locked,
                compileError: compileError,
                auditFeedback: auditFeedback
            )
            let response = try await gateway.complete(request, deadlineMs: runContext.gatewayDeadlineMs)
            await emitProgress(
                state: .generating,
                message: LLMConstants.rustPluginStatusAuditing,
                runContext: runContext
            )
            switch verifyRepairedRust(rawOutput: response.content, locked: locked) {
            case let .success(repaired):
                return repaired
            case let .failure(failure):
                lastReason = failure.message
                AppLogger.warning(category: .llm, "Repaired Rust audit failed (attempt \(auditAttempt + 1))", detail: failure.message)
                if auditAttempt < maxAuditRetries {
                    auditFeedback = "Previous repaired rustSource failed audit or contract verification. Fix ALL issues:\n\(failure.message)"
                }
            }
        }
        throw SmartDesktopError.pluginAuditFailed(lastReason)
    }

    /// 构造仅包含带行号 Rust 源码、锁定契约摘要与结构化 rustc 诊断的轻量修复请求。
    private func buildRustRepairRequest(
        locked: AuditedPluginDraft,
        compileError: String,
        auditFeedback: String?
    ) -> LLMRequest {
        let numberedSource = Self.formatNumberedRustSource(locked.draft.rustSource)
        let diagnosticsText = Self.formatCompileDiagnostics(compileError)
        let lockedTopics = locked.manifest.topics.joined(separator: ", ")
        var sections = [
            "Locked pluginId: \(locked.manifest.id)\nLocked topics: [\(lockedTopics)]",
            "Current rustSource with line numbers:\n```rust\n\(numberedSource)\n```",
            "rustc compiler diagnostics (fix ALL errors while keeping locked topics/fields/commands intact):\n\(diagnosticsText)",
        ]
        if let auditFeedback, !auditFeedback.isEmpty {
            sections.append(auditFeedback)
        }
        return LLMRequest(
            taskKind: .rustPluginCodeGen,
            systemPrompt: LLMConstants.rustSourceRepairSystemPrompt,
            userPrompt: sections.joined(separator: "\n\n"),
            jsonSchema: LLMConstants.rustSourceRepairJSONSchema,
            timeoutSeconds: LLMConstants.rustPluginCodeGenTimeoutSeconds
        )
    }

    /// 解码轻量修复草稿、合并至锁定草稿并复检 RustCodeAuditor 与 CrossContractVerifier。
    private func verifyRepairedRust(
        rawOutput: String,
        locked: AuditedPluginDraft
    ) -> Result<AuditedPluginDraft, AuditFailure> {
        let repairDraft: RustSourceRepairDraft
        do {
            repairDraft = try RustSourceRepairDraft.decodeAndValidate(from: rawOutput)
        } catch let error as SmartDesktopError {
            return .failure(AuditFailure(message: error.userMessage))
        } catch {
            return .failure(AuditFailure(message: error.localizedDescription))
        }
        let mergedDraft = locked.draft.withRepairedRust(
            source: repairDraft.rustSource,
            permissions: repairDraft.permissions
        )
        let mergedManifest = mergedDraft.makeManifest(preserving: locked.manifest)
        let rustAudit = rustAuditor.audit(source: mergedDraft.rustSource, permissions: mergedManifest.permissions)
        let contractResult = crossContractVerifier.verify(
            draft: mergedDraft,
            manifest: mergedManifest,
            capabilities: locked.capabilities
        )
        var feedbackParts: [String] = []
        if !rustAudit.passed {
            feedbackParts.append("RustCodeAuditor violations:\n\(rustAudit.feedbackSummary)")
        }
        if !contractResult.passed {
            feedbackParts.append("CrossContractVerifier violations:\n\(contractResult.feedbackSummary)")
        }
        guard feedbackParts.isEmpty else {
            return .failure(AuditFailure(message: feedbackParts.joined(separator: "\n\n")))
        }
        return .success(AuditedPluginDraft(
            draft: mergedDraft,
            manifest: mergedManifest,
            capabilities: locked.capabilities,
            sandboxMetadata: locked.sandboxMetadata
        ))
    }

    /// 为 Rust 源码每行添加 1 基行号前缀以便模型精准对照 rustc 诊断行号修复。
    static func formatNumberedRustSource(_ source: String) -> String {
        source.split(separator: "\n", omittingEmptySubsequences: false)
            .enumerated()
            .map { index, line in "\(index + 1) | \(line)" }
            .joined(separator: "\n")
    }

    /// 从 rustc JSON 诊断流提取最多 6 条结构化错误与替换建议，非 JSON 时原样返回 stderr 文本。
    static func formatCompileDiagnostics(_ rawError: String) -> String {
        let decoder = JSONDecoder()
        var formatted: [String] = []
        for rawLine in rawError.split(separator: "\n", omittingEmptySubsequences: true) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.hasPrefix("{"),
                  let data = trimmed.data(using: .utf8),
                  let diag = try? decoder.decode(RustcJSONDiagnostic.self, from: data),
                  let level = diag.level,
                  let message = diag.message,
                  level == "error" || level == "warning" else {
                continue
            }
            formatted.append(renderDiagnosticLine(level: level, message: message, diag: diag))
            if formatted.count >= LLMConstants.rustCompileMaxDiagnostics {
                break
            }
        }
        return formatted.isEmpty ? rawError : formatted.joined(separator: "\n")
    }

    /// 将单条 rustc JSON 诊断格式化为包含级别、错误码、行列位置与建议替换的紧凑行。
    private static func renderDiagnosticLine(
        level: String,
        message: String,
        diag: RustcJSONDiagnostic
    ) -> String {
        let codePart = diag.code?.code.map { "[\($0)]" } ?? ""
        let primary = diag.spans?.first(where: { $0.isPrimary == true }) ?? diag.spans?.first
        let location = primary.flatMap { span -> String? in
            guard let line = span.lineStart, let col = span.columnStart else {
                return nil
            }
            return " at line \(line):\(col)"
        } ?? ""
        let suggestion = primary?.suggestedReplacement
            .flatMap { $0.isEmpty ? nil : " -> suggestion: `\($0)`" } ?? ""
        return "\(level)\(codePart)\(location): \(message)\(suggestion)"
    }
}
