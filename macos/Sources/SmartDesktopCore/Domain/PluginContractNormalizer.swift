// 在插件摘要出站契约边界统一规范化字段长度、数值区间、权限路径与声明式规格并记录告警。
import Foundation

/// 封装经契约边界规范化后的 RustPluginSummary 字段结果。
public struct NormalizedPluginSummaryFields: Sendable, Equatable {
    public let name: String
    public let description: String
    public let version: String
    public let permissions: PluginPermissions
    public let intervalMs: Int
    public let sourcePreview: String?
    public let lastError: String?
    public let commands: [PluginCommandSpec]?
    public let configSchema: [PluginFieldSpec]?
    public let snapshotCount: Int?

    /// 使用全部已规范化字段初始化插件摘要规范化结果载体。
    public init(
        name: String,
        description: String,
        version: String,
        permissions: PluginPermissions,
        intervalMs: Int,
        sourcePreview: String?,
        lastError: String?,
        commands: [PluginCommandSpec]?,
        configSchema: [PluginFieldSpec]?,
        snapshotCount: Int?
    ) {
        self.name = name
        self.description = description
        self.version = version
        self.permissions = permissions
        self.intervalMs = intervalMs
        self.sourcePreview = sourcePreview
        self.lastError = lastError
        self.commands = commands
        self.configSchema = configSchema
        self.snapshotCount = snapshotCount
    }
}

/// 负责在插件摘要构造与富化边界按 Bridge 契约规范化字段并在发生调整时输出结构化告警。
public enum PluginContractNormalizer {
    /// 统一规范化 RustPluginSummary 全部受契约长度、范围与格式约束的字段并按需记录单条汇总告警。
    public static func normalizeSummaryFields(
        id: String,
        name: String,
        description: String,
        version: String,
        permissions: PluginPermissions,
        intervalMs: Int,
        sourcePreview: String?,
        lastError: String?,
        commands: [PluginCommandSpec]?,
        configSchema: [PluginFieldSpec]?,
        snapshotCount: Int?
    ) -> NormalizedPluginSummaryFields {
        var adjustments: [String] = []
        let identity = normalizeIdentityTexts(
            id: id, name: name, description: description, version: version, adjustments: &adjustments
        )
        let normalizedInterval = clampInt(
            intervalMs, min: CoreConstants.pluginMinIntervalMs, max: CoreConstants.pluginMaxIntervalMs,
            field: "intervalMs", adjustments: &adjustments
        )
        let normalizedPreview = normalizeOptionalText(
            sourcePreview, maxLength: CoreConstants.pluginMaxSourcePreviewLength,
            field: "sourcePreview", adjustments: &adjustments
        )
        let normalizedLastError = normalizeOptionalText(
            lastError, maxLength: CoreConstants.pluginMaxLastErrorLength,
            field: "lastError", adjustments: &adjustments
        )
        let normalizedSnapshotCount = snapshotCount.map {
            clampInt(
                $0, min: CoreConstants.pluginSnapshotCountMin, max: CoreConstants.pluginSnapshotCountMax,
                field: "snapshotCount", adjustments: &adjustments
            )
        }
        let normalizedPermissions = normalizePermissions(permissions, adjustments: &adjustments)
        let normalizedCommands = normalizeCommands(commands, adjustments: &adjustments)
        let normalizedConfigSchema = normalizeFieldSpecs(
            configSchema, fieldPath: CoreConstants.pluginContractFieldConfigSchema, adjustments: &adjustments
        )
        emitWarningIfNeeded(pluginId: id, adjustments: adjustments)
        return NormalizedPluginSummaryFields(
            name: identity.name, description: identity.description, version: identity.version,
            permissions: normalizedPermissions, intervalMs: normalizedInterval, sourcePreview: normalizedPreview,
            lastError: normalizedLastError, commands: normalizedCommands,
            configSchema: normalizedConfigSchema, snapshotCount: normalizedSnapshotCount
        )
    }

    /// 规范化插件展示名、功能简介与语义版本号的空白裁剪、空值回退与最大字符上限。
    private static func normalizeIdentityTexts(
        id: String,
        name: String,
        description: String,
        version: String,
        adjustments: inout [String]
    ) -> (name: String, description: String, version: String) {
        let normalizedName = normalizeRequiredText(
            name, fallback: id, maxLength: CoreConstants.pluginMaxNameLength,
            field: "name", adjustments: &adjustments
        )
        let normalizedDescription = normalizeRequiredText(
            description, fallback: normalizedName, maxLength: CoreConstants.pluginMaxDescriptionLength,
            field: "description", adjustments: &adjustments
        )
        let normalizedVersion = normalizeRequiredText(
            version, fallback: CoreConstants.pluginDefaultVersion, maxLength: CoreConstants.pluginMaxVersionLength,
            field: "version", adjustments: &adjustments
        )
        return (normalizedName, normalizedDescription, normalizedVersion)
    }

    /// 独立规范化双向指令规格列表并在存在过滤、截断或钳位时记录单条汇总告警。
    public static func normalizeCommands(
        _ commands: [PluginCommandSpec]?,
        pluginId: String
    ) -> [PluginCommandSpec]? {
        var adjustments: [String] = []
        let normalized = normalizeCommands(commands, adjustments: &adjustments)
        emitWarningIfNeeded(pluginId: pluginId, adjustments: adjustments)
        return normalized
    }

    /// 独立规范化声明式字段规格列表并在存在过滤或截断时记录单条汇总告警。
    public static func normalizeFieldSpecs(
        _ specs: [PluginFieldSpec]?,
        pluginId: String,
        fieldPath: String
    ) -> [PluginFieldSpec]? {
        var adjustments: [String] = []
        let normalized = normalizeFieldSpecs(specs, fieldPath: fieldPath, adjustments: &adjustments)
        emitWarningIfNeeded(pluginId: pluginId, adjustments: adjustments)
        return normalized
    }

    /// 去除首尾空白、空值回退并按字符上限截断必填文本字段。
    private static func normalizeRequiredText(
        _ raw: String,
        fallback: String,
        maxLength: Int,
        field: String,
        adjustments: inout [String]
    ) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolved: String
        if trimmed.isEmpty {
            adjustments.append("\(field) empty->fallback(\(fallback))")
            resolved = fallback
        } else {
            resolved = trimmed
        }
        if resolved.count > maxLength {
            adjustments.append("\(field) len=\(resolved.count)>max=\(maxLength)")
            return String(resolved.prefix(maxLength))
        }
        return resolved
    }

    /// 按字符上限截断可选文本字段并保留空值语义。
    private static func normalizeOptionalText(
        _ raw: String?,
        maxLength: Int,
        field: String,
        adjustments: inout [String]
    ) -> String? {
        guard let raw else {
            return nil
        }
        if raw.count > maxLength {
            adjustments.append("\(field) len=\(raw.count)>max=\(maxLength)")
            return String(raw.prefix(maxLength))
        }
        return raw
    }

    /// 将整数值钳位至闭区间范围并在发生钳位时记录诊断条目。
    private static func clampInt(
        _ value: Int,
        min lower: Int,
        max upper: Int,
        field: String,
        adjustments: inout [String]
    ) -> Int {
        let clamped = Swift.min(upper, Swift.max(lower, value))
        if clamped != value {
            adjustments.append("\(field)=\(value) clamped to \(lower)...\(upper)")
        }
        return clamped
    }

    /// 规范化权限清单中的只读路径列表：去空白、滤空、截断单条、保序去重并限条。
    private static func normalizePermissions(
        _ permissions: PluginPermissions,
        adjustments: inout [String]
    ) -> PluginPermissions {
        var uniquePaths: [String] = []
        var seen: Set<String> = []
        var droppedEmptyCount = 0
        var dedupedCount = 0
        for (index, rawPath) in permissions.readFilesystemPaths.enumerated() {
            let trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                droppedEmptyCount += 1
                continue
            }
            let bounded = truncatePathIfNeeded(trimmed, index: index, adjustments: &adjustments)
            guard seen.insert(bounded).inserted else {
                dedupedCount += 1
                continue
            }
            uniquePaths.append(bounded)
        }
        recordPathListCounts(
            droppedEmptyCount: droppedEmptyCount,
            dedupedCount: dedupedCount,
            uniqueCount: uniquePaths.count,
            adjustments: &adjustments
        )
        let cappedPaths = uniquePaths.count > CoreConstants.pluginMaxFilesystemPaths
            ? Array(uniquePaths.prefix(CoreConstants.pluginMaxFilesystemPaths))
            : uniquePaths
        return PluginPermissions(
            readSystemMetrics: permissions.readSystemMetrics,
            readFilesystemPaths: cappedPaths,
            networkLocalhost: permissions.networkLocalhost,
            spawnSubprocess: permissions.spawnSubprocess
        )
    }

    /// 按路径最大长度截断单条文件系统路径并在超长时记录诊断条目。
    private static func truncatePathIfNeeded(
        _ path: String,
        index: Int,
        adjustments: inout [String]
    ) -> String {
        guard path.count > CoreConstants.pluginMaxPathLength else {
            return path
        }
        adjustments.append(
            "permissions.readFilesystemPaths[\(index)] len=\(path.count)>max=\(CoreConstants.pluginMaxPathLength)"
        )
        return String(path.prefix(CoreConstants.pluginMaxPathLength))
    }

    /// 汇总权限路径列表的过滤空项、去重与截断条数诊断条目。
    private static func recordPathListCounts(
        droppedEmptyCount: Int,
        dedupedCount: Int,
        uniqueCount: Int,
        adjustments: inout [String]
    ) {
        if droppedEmptyCount > 0 {
            adjustments.append("permissions.readFilesystemPaths droppedEmpty=\(droppedEmptyCount)")
        }
        if dedupedCount > 0 {
            adjustments.append("permissions.readFilesystemPaths deduped=\(dedupedCount)")
        }
        if uniqueCount > CoreConstants.pluginMaxFilesystemPaths {
            adjustments.append(
                "permissions.readFilesystemPaths count=\(uniqueCount)>max=\(CoreConstants.pluginMaxFilesystemPaths)"
            )
        }
    }

    /// 过滤非法指令名并规范化全部合法双向指令规格条目。
    private static func normalizeCommands(
        _ commands: [PluginCommandSpec]?,
        adjustments: inout [String]
    ) -> [PluginCommandSpec]? {
        guard let commands else {
            return nil
        }
        var result: [PluginCommandSpec] = []
        for (index, command) in commands.enumerated() {
            guard PluginSignalTopicValidator.isValidPluginCommandName(command.name) else {
                adjustments.append("commands[\(index)].name filteredInvalid('\(command.name)')")
                continue
            }
            result.append(normalizeSingleCommand(command, index: index, adjustments: &adjustments))
        }
        return result
    }

    /// 规范化单条合法双向指令规格的标签、说明、超时与参数规格列表。
    private static func normalizeSingleCommand(
        _ command: PluginCommandSpec,
        index: Int,
        adjustments: inout [String]
    ) -> PluginCommandSpec {
        let prefix = "commands[\(index)]"
        let normalizedLabel = normalizeRequiredText(
            command.label,
            fallback: command.name,
            maxLength: CoreConstants.pluginFieldLabelMaxLength,
            field: "\(prefix).label",
            adjustments: &adjustments
        )
        let normalizedDesc = normalizeOptionalText(
            command.description,
            maxLength: CoreConstants.pluginFieldDescMaxLength,
            field: "\(prefix).description",
            adjustments: &adjustments
        )
        let normalizedTimeout = command.timeoutMs.map {
            clampInt(
                $0,
                min: CoreConstants.pluginCommandMinTimeoutMs,
                max: CoreConstants.pluginCommandMaxTimeoutMs,
                field: "\(prefix).timeoutMs",
                adjustments: &adjustments
            )
        }
        let normalizedParams = normalizeFieldSpecs(
            command.paramsSchema,
            fieldPath: "\(prefix)\(CoreConstants.pluginContractFieldParamsSchemaSuffix)",
            adjustments: &adjustments
        )
        return PluginCommandSpec(
            name: command.name,
            label: normalizedLabel,
            description: normalizedDesc,
            mutating: command.mutating,
            paramsSchema: normalizedParams,
            timeoutMs: normalizedTimeout
        )
    }

    /// 过滤空键并规范化声明式字段规格列表中的每一项字段定义。
    private static func normalizeFieldSpecs(
        _ specs: [PluginFieldSpec]?,
        fieldPath: String,
        adjustments: inout [String]
    ) -> [PluginFieldSpec]? {
        guard let specs else {
            return nil
        }
        var result: [PluginFieldSpec] = []
        for (index, spec) in specs.enumerated() {
            let prefix = "\(fieldPath)[\(index)]"
            let trimmedKey = spec.key.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedKey.isEmpty else {
                adjustments.append("\(prefix).key filteredEmpty")
                continue
            }
            result.append(
                normalizeSingleFieldSpec(
                    spec,
                    trimmedKey: trimmedKey,
                    fieldPrefix: prefix,
                    adjustments: &adjustments
                )
            )
        }
        return result
    }

    /// 规范化单个非空键字段规格的键名、标签、说明与枚举选项数组。
    private static func normalizeSingleFieldSpec(
        _ spec: PluginFieldSpec,
        trimmedKey: String,
        fieldPrefix: String,
        adjustments: inout [String]
    ) -> PluginFieldSpec {
        let normalizedKey: String
        if trimmedKey.count > CoreConstants.pluginFieldKeyMaxLength {
            adjustments.append("\(fieldPrefix).key len=\(trimmedKey.count)>max=\(CoreConstants.pluginFieldKeyMaxLength)")
            normalizedKey = String(trimmedKey.prefix(CoreConstants.pluginFieldKeyMaxLength))
        } else {
            normalizedKey = trimmedKey
        }
        let normalizedLabel = normalizeRequiredText(
            spec.label,
            fallback: normalizedKey,
            maxLength: CoreConstants.pluginFieldLabelMaxLength,
            field: "\(fieldPrefix).label",
            adjustments: &adjustments
        )
        let normalizedDesc = normalizeOptionalText(
            spec.description,
            maxLength: CoreConstants.pluginFieldDescMaxLength,
            field: "\(fieldPrefix).description",
            adjustments: &adjustments
        )
        let normalizedOptions = normalizeOptions(
            spec.options,
            fieldPrefix: fieldPrefix,
            adjustments: &adjustments
        )
        return PluginFieldSpec(
            key: normalizedKey,
            label: normalizedLabel,
            type: spec.type,
            required: spec.required,
            defaultValue: spec.defaultValue,
            min: spec.min,
            max: spec.max,
            options: normalizedOptions,
            description: normalizedDesc
        )
    }

    /// 过滤枚举字段选项数组中的空串并在发生过滤时记录诊断条目。
    private static func normalizeOptions(
        _ options: [String]?,
        fieldPrefix: String,
        adjustments: inout [String]
    ) -> [String]? {
        guard let options else {
            return nil
        }
        let filtered = options.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let removedCount = options.count - filtered.count
        if removedCount > 0 {
            adjustments.append("\(fieldPrefix).options filteredEmpty=\(removedCount)")
        }
        return filtered
    }

    /// 存在任意契约字段规范化调整时通过插件日志分类输出单条汇总告警。
    private static func emitWarningIfNeeded(pluginId: String, adjustments: [String]) {
        guard !adjustments.isEmpty else {
            return
        }
        AppLogger.warning(
            category: .plugin,
            "\(CoreConstants.pluginContractNormalizedLogPrefix) (pluginId=\(pluginId))",
            detail: adjustments.joined(separator: CoreConstants.pluginContractAdjustmentSeparator)
        )
    }
}
