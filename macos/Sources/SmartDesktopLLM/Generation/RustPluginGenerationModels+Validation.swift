// 为 RustPluginGenerationDraft 提供一次性收集全部字段级契约违例的边界校验实现。
import Foundation
import SmartDesktopCore

/// 为 RustPluginGenerationDraft 扩展一次性全量字段契约校验与可修复诊断反馈能力。
extension RustPluginGenerationDraft {
    /// 一次性收集全部字段契约违例并以精确字段路径、当前值与上限抛出 llmInvalidOutput 错误。
    static func validate(_ draft: RustPluginGenerationDraft) throws {
        var violations: [String] = []
        if !PluginSignalTopicValidator.isValidPluginId(draft.pluginId) {
            violations.append(
                "pluginId: invalid value '\(draft.pluginId)' "
                    + "(must match \(CoreConstants.pluginIdRegexPattern), maxLength \(CoreConstants.pluginIdMaxLength))"
            )
        }
        validateRequiredTextFields(draft, violations: &violations)
        validateTopics(draft, violations: &violations)
        if draft.intervalMs < CoreConstants.pluginMinIntervalMs || draft.intervalMs > CoreConstants.pluginMaxIntervalMs {
            violations.append(
                "intervalMs: value \(draft.intervalMs) is out of allowed range "
                    + "\(CoreConstants.pluginMinIntervalMs)...\(CoreConstants.pluginMaxIntervalMs)"
            )
        }
        validateFilesystemPaths(draft.permissions.readFilesystemPaths, violations: &violations)
        validateCommandContract(draft.commandContract, violations: &violations)
        if draft.rustSource.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            violations.append("rustSource: must not be empty")
        }
        if draft.html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            violations.append("html: must not be empty")
        }
        guard violations.isEmpty else {
            let detail = violations.map { "- \($0)" }.joined(separator: "\n")
            throw SmartDesktopError.llmInvalidOutput("\(LLMConstants.rustPluginDraftValidationErrorPrefix)\n\(detail)")
        }
    }

    /// 校验插件名称、功能简介与小组件标题非空且未超过各自最大字符上限。
    private static func validateRequiredTextFields(
        _ draft: RustPluginGenerationDraft,
        violations: inout [String]
    ) {
        validateBoundedText(
            draft.name,
            field: "name",
            maxLength: CoreConstants.pluginMaxNameLength,
            violations: &violations
        )
        validateBoundedText(
            draft.description,
            field: "description",
            maxLength: CoreConstants.pluginMaxDescriptionLength,
            violations: &violations
        )
        validateBoundedText(
            draft.widgetTitle,
            field: "widgetTitle",
            maxLength: CoreConstants.pluginMaxNameLength,
            violations: &violations
        )
    }

    /// 校验单个必填文本去首尾空白后非空且字符长度不高于目标上限。
    private static func validateBoundedText(
        _ value: String,
        field: String,
        maxLength: Int,
        violations: inout [String]
    ) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            violations.append("\(field): must not be empty")
        } else if trimmed.count > maxLength {
            violations.append("\(field): length \(trimmed.count) exceeds maximum \(maxLength) characters")
        }
    }

    /// 校验插件信号主题列表非空、无重复且每项严格归属于当前 pluginId 命名空间。
    private static func validateTopics(
        _ draft: RustPluginGenerationDraft,
        violations: inout [String]
    ) {
        guard !draft.topics.isEmpty else {
            violations.append("topics: must contain at least 1 topic")
            return
        }
        var seen: Set<String> = []
        for (index, topic) in draft.topics.enumerated() {
            if !seen.insert(topic).inserted {
                violations.append("topics[\(index)]: duplicate topic '\(topic)' (items must be unique)")
            }
            if !PluginSignalTopicValidator.isTopic(topic, ownedBy: draft.pluginId) {
                violations.append("topics[\(index)]: '\(topic)' must match 'plugin.\(draft.pluginId).<metric>'")
            }
        }
    }

    /// 校验权限只读路径列表条数、去重约束与单条非空及长度上限。
    private static func validateFilesystemPaths(
        _ paths: [String],
        violations: inout [String]
    ) {
        if paths.count > CoreConstants.pluginMaxFilesystemPaths {
            violations.append(
                "permissions.readFilesystemPaths: count \(paths.count) exceeds maximum "
                    + "\(CoreConstants.pluginMaxFilesystemPaths) items"
            )
        }
        var seen: Set<String> = []
        for (index, rawPath) in paths.enumerated() {
            let trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                violations.append("permissions.readFilesystemPaths[\(index)]: must not be empty")
            } else {
                if trimmed.count > CoreConstants.pluginMaxPathLength {
                    violations.append(
                        "permissions.readFilesystemPaths[\(index)]: length \(trimmed.count) exceeds maximum "
                            + "\(CoreConstants.pluginMaxPathLength) characters"
                    )
                }
                if !seen.insert(trimmed).inserted {
                    violations.append(
                        "permissions.readFilesystemPaths[\(index)]: duplicate path '\(trimmed)' (items must be unique)"
                    )
                }
            }
        }
    }

    /// 校验可选双向指令契约中每条指令的名称格式、唯一性、标签长度与可选说明长度。
    private static func validateCommandContract(
        _ commands: [RustPluginCommandContract]?,
        violations: inout [String]
    ) {
        guard let commands, !commands.isEmpty else {
            return
        }
        var seenNames: Set<String> = []
        for (index, command) in commands.enumerated() {
            let prefix = "commandContract[\(index)]"
            if !PluginSignalTopicValidator.isValidPluginCommandName(command.name) {
                violations.append(
                    "\(prefix).name: invalid command name '\(command.name)' "
                        + "(must match \(CoreConstants.pluginCommandNameRegexPattern))"
                )
            } else if !seenNames.insert(command.name).inserted {
                violations.append("\(prefix).name: duplicate command name '\(command.name)'")
            }
            validateBoundedText(
                command.label,
                field: "\(prefix).label",
                maxLength: CoreConstants.pluginFieldLabelMaxLength,
                violations: &violations
            )
            if let description = command.description {
                let trimmedDesc = description.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmedDesc.count > CoreConstants.pluginFieldDescMaxLength {
                    violations.append(
                        "\(prefix).description: length \(trimmedDesc.count) exceeds maximum "
                            + "\(CoreConstants.pluginFieldDescMaxLength) characters"
                    )
                }
            }
        }
    }
}
