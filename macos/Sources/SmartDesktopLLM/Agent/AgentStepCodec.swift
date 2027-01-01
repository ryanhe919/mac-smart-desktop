// 在单一信任边界解析并校验模型返回的单步 Agent JSON 决策、十七工具强类型参数与可选创意提案。
import Foundation
import SmartDesktopCore

/// 负责将大模型原始输出一次性解码为强类型 AgentStepDecision 决策模型。
public struct AgentStepCodec: Sendable {
    /// 初始化单步决策编解码器。
    public init() {}

    /// 剥离可选代码围栏、解码 JSON 决策并一次性校验全部工具名称与必填参数。
    public func decodeDecision(from rawOutput: String) throws -> AgentStepDecision {
        let jsonText = LLMProviderSupport.extractJSONObject(from: rawOutput)
        let raw: RawAgentStepDecision
        do {
            raw = try JSONDecoder().decode(RawAgentStepDecision.self, from: Data(jsonText.utf8))
        } catch {
            throw SmartDesktopError.llmInvalidOutput("Invalid agent step JSON: \(error.localizedDescription)")
        }
        let plannedCalls = try decodeToolCalls(raw.toolCalls ?? [])
        let trimmedReply = raw.finalReply?.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalReply = (trimmedReply?.isEmpty == false) ? trimmedReply : nil
        guard !plannedCalls.isEmpty || finalReply != nil else {
            throw SmartDesktopError.llmInvalidOutput("Agent step returned neither toolCalls nor finalReply")
        }
        let thought = raw.thoughtSummary?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let suggestions = Self.sanitizeSuggestions(raw.suggestions)
        return AgentStepDecision(
            thoughtSummary: thought,
            toolCalls: plannedCalls,
            finishAfterTools: raw.finishAfterTools ?? false,
            finalReply: finalReply,
            suggestions: suggestions
        )
    }

    /// 逐条校验工具名属于十七个标准原子工具并解码对应强类型参数枚举。
    private func decodeToolCalls(_ rawCalls: [RawAgentToolCall]) throws -> [AgentPlannedToolCall] {
        var result: [AgentPlannedToolCall] = []
        for (index, item) in rawCalls.enumerated() {
            guard let tool = AssistantToolName(rawValue: item.tool) else {
                throw SmartDesktopError.llmInvalidOutput("Unknown agent tool '\(item.tool)'")
            }
            let callId = Self.sanitizedCallId(item.callId, fallbackIndex: index)
            let rawArgs = try Self.decodeRawArguments(item.arguments)
            let typedArgs = try decodeArguments(for: tool, raw: rawArgs)
            result.append(AgentPlannedToolCall(callId: callId, tool: tool, arguments: typedArgs))
        }
        return result
    }

    /// 按工具分组分发强类型参数构造以保持各分支圈复杂度可控。
    private func decodeArguments(
        for tool: AssistantToolName,
        raw: RawToolArguments
    ) throws -> AgentToolArguments {
        if let parsed = try decodeReadOrLifecycleArguments(for: tool, raw: raw) {
            return parsed
        }
        return try decodeLayoutOrDesignArguments(for: tool, raw: raw)
    }

    /// 校验并构造感知视觉与生命周期类工具的强类型参数。
    private func decodeReadOrLifecycleArguments(
        for tool: AssistantToolName,
        raw: RawToolArguments
    ) throws -> AgentToolArguments? {
        switch tool {
        case .listWidgets:
            return .listWidgets(includeArchived: raw.includeArchived ?? true)
        case .getWidgetDetail:
            return try .getWidgetDetail(widgetId: Self.requiredWidgetId(from: raw, tool: tool))
        case .captureWidgetSnapshot:
            return try .captureWidgetSnapshot(widgetId: Self.requiredWidgetId(from: raw, tool: tool))
        case .captureDesktopSnapshot:
            return .captureDesktopSnapshot
        case .archiveWidgets:
            return try .archiveWidgets(widgetIds: Self.requiredWidgetIds(from: raw, tool: tool))
        case .restoreWidgets:
            return try .restoreWidgets(
                widgetIds: Self.requiredWidgetIds(from: raw, tool: tool),
                locked: raw.locked ?? false
            )
        case .deleteWidgets:
            return try .deleteWidgets(widgetIds: Self.requiredWidgetIds(from: raw, tool: tool))
        case .setWidgetLock:
            guard let locked = raw.locked else {
                throw SmartDesktopError.llmInvalidOutput("Tool 'set_widget_lock' requires boolean 'locked'")
            }
            return try .setWidgetLock(widgetIds: Self.requiredWidgetIds(from: raw, tool: tool), locked: locked)
        default:
            return nil
        }
    }

    /// 校验并构造空间排布、组件设计美化与桌面壁纸生图类工具的强类型参数。
    private func decodeLayoutOrDesignArguments(
        for tool: AssistantToolName,
        raw: RawToolArguments
    ) throws -> AgentToolArguments {
        switch tool {
        case .moveResizeWidgets:
            return try .moveResizeWidgets(placements: Self.requiredPlacements(from: raw))
        case .arrangeDesktopLayout:
            let note = Self.optionalNonEmptyText(raw.instruction) ?? Self.optionalNonEmptyText(raw.prompt)
            return .arrangeDesktopLayout(instruction: note, includeLocked: raw.includeLocked ?? false)
        case .designWidget:
            let prompt = try Self.requiredPrompt(from: raw, tool: tool)
            return .designWidget(prompt: prompt, preferredGrid: raw.preferredGrid?.asGridRect())
        case .designRustPluginWidget:
            let prompt = try Self.requiredPrompt(from: raw, tool: tool)
            return .designRustPluginWidget(prompt: prompt, preferredGrid: raw.preferredGrid?.asGridRect())
        case .editRustPluginWidget:
            let widgetId = try Self.requiredWidgetId(from: raw, tool: tool)
            let prompt = try Self.requiredPrompt(from: raw, tool: tool)
            let grid = raw.targetGrid?.asGridRect() ?? raw.preferredGrid?.asGridRect()
            return .editRustPluginWidget(widgetId: widgetId, prompt: prompt, targetGrid: grid)
        case .beautifyOrEditWidget:
            let widgetId = try Self.requiredWidgetId(from: raw, tool: tool)
            let prompt = try Self.requiredPrompt(from: raw, tool: tool)
            let grid = raw.targetGrid?.asGridRect() ?? raw.preferredGrid?.asGridRect()
            return .beautifyOrEditWidget(widgetId: widgetId, prompt: prompt, targetGrid: grid)
        case .generateAndApplyWallpaper:
            let rawPrompt = try Self.requiredPrompt(from: raw, tool: tool)
            let boundedPrompt = String(rawPrompt.prefix(CoreConstants.wallpaperMaxPromptLength))
            let styleHint = Self.optionalNonEmptyText(raw.styleHint)
            let aspectRatio = Self.sanitizedAspectRatio(raw.aspectRatio)
            return .generateAndApplyWallpaper(
                prompt: boundedPrompt,
                styleHint: styleHint,
                aspectRatio: aspectRatio
            )
        case .saveUserPreference:
            return try Self.decodeSaveUserPreference(from: raw)
        case .styleWidget:
            return try Self.decodeStyleWidget(from: raw)
        default:
            throw SmartDesktopError.llmInvalidOutput("Unhandled tool '\(tool.rawValue)'")
        }
    }

    /// 校验并构造 save_user_preference 偏好记忆工具的动作、键与值强类型参数。
    private static func decodeSaveUserPreference(from raw: RawToolArguments) throws -> AgentToolArguments {
        let action: UserMemoryMutationAction
        if let rawAction = optionalNonEmptyText(raw.preferenceAction) {
            guard let parsed = UserMemoryMutationAction(rawValue: rawAction.lowercased()) else {
                throw SmartDesktopError.llmInvalidOutput(
                    "Tool 'save_user_preference' has invalid preferenceAction '\(rawAction)'"
                )
            }
            action = parsed
        } else {
            action = .upsert
        }
        let key = optionalNonEmptyText(raw.preferenceKey)
        let value = optionalNonEmptyText(raw.preferenceValue)
        switch action {
        case .upsert:
            guard let key, let value else {
                throw SmartDesktopError.llmInvalidOutput(
                    "Tool 'save_user_preference' upsert requires non-empty preferenceKey and preferenceValue"
                )
            }
            return .saveUserPreference(action: .upsert, key: key, value: value)
        case .delete:
            guard let key else {
                throw SmartDesktopError.llmInvalidOutput(
                    "Tool 'save_user_preference' delete requires non-empty preferenceKey"
                )
            }
            return .saveUserPreference(action: .delete, key: key, value: nil)
        case .clear:
            return .saveUserPreference(action: .clear, key: nil, value: nil)
        }
    }

    /// 在单一边界清洗、去重、裁剪并限条规范化可选创意提案数组（最多三条）。
    private static func sanitizeSuggestions(_ rawItems: [RawSuggestedAction]?) -> [AssistantSuggestedAction] {
        guard let rawItems, !rawItems.isEmpty else {
            return []
        }
        var seenPrompts: Set<String> = []
        var sanitized: [AssistantSuggestedAction] = []
        for item in rawItems {
            guard let label = optionalNonEmptyText(item.label),
                  let prompt = optionalNonEmptyText(item.prompt) else {
                continue
            }
            let clampedLabel = String(label.prefix(CoreConstants.assistantMaxSuggestionLabelLength))
            let clampedPrompt = String(prompt.prefix(CoreConstants.assistantMaxSuggestionPromptLength))
            if seenPrompts.insert(clampedPrompt).inserted {
                sanitized.append(AssistantSuggestedAction(label: clampedLabel, prompt: clampedPrompt))
            }
            if sanitized.count >= CoreConstants.assistantMaxSuggestions {
                break
            }
        }
        return sanitized
    }

    /// 将对象或内嵌 JSON 字符串形式的原始参数字段解码为统一结构。
    private static func decodeRawArguments(_ value: JSONValue?) throws -> RawToolArguments {
        guard let value, value != .null else {
            return RawToolArguments()
        }
        let data: Data
        if case let .string(embeddedJSON) = value {
            let trimmed = embeddedJSON.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                return RawToolArguments()
            }
            data = Data(trimmed.utf8)
        } else {
            data = try JSONEncoder().encode(value)
        }
        do {
            return try JSONDecoder().decode(RawToolArguments.self, from: data)
        } catch {
            throw SmartDesktopError.llmInvalidOutput("Invalid tool arguments payload: \(error.localizedDescription)")
        }
    }

    /// 提取并校验单个必填组件标识，兼容模型误用单元素 widgetIds 数组。
    static func requiredWidgetId(from raw: RawToolArguments, tool: AssistantToolName) throws -> String {
        if let single = optionalNonEmptyText(raw.widgetId) {
            return single
        }
        if let first = raw.widgetIds?.compactMap(optionalNonEmptyText).first {
            return first
        }
        throw SmartDesktopError.llmInvalidOutput("Tool '\(tool.rawValue)' requires non-empty 'widgetId'")
    }

    /// 提取、校验并按序去重非空组件标识列表，兼容模型误传单个 widgetId。
    private static func requiredWidgetIds(from raw: RawToolArguments, tool: AssistantToolName) throws -> [String] {
        var candidates = raw.widgetIds?.compactMap(optionalNonEmptyText) ?? []
        if candidates.isEmpty, let single = optionalNonEmptyText(raw.widgetId) {
            candidates = [single]
        }
        var seen: Set<String> = []
        let unique = candidates.filter { seen.insert($0).inserted }
        guard !unique.isEmpty else {
            throw SmartDesktopError.llmInvalidOutput("Tool '\(tool.rawValue)' requires non-empty 'widgetIds'")
        }
        return unique
    }

    /// 提取并校验移动或缩放工具所需的非空组件目标坐标条目数组。
    private static func requiredPlacements(from raw: RawToolArguments) throws -> [AgentGridPlacement] {
        if let items = raw.placements, !items.isEmpty {
            return try items.map { item in
                guard let id = optionalNonEmptyText(item.widgetId) else {
                    throw SmartDesktopError.llmInvalidOutput("move_resize_widgets placement missing widgetId")
                }
                return AgentGridPlacement(
                    widgetId: id,
                    rect: GridRect(x: item.x, y: item.y, w: item.w, h: item.h)
                )
            }
        }
        if let widgetId = optionalNonEmptyText(raw.widgetId),
           let grid = raw.targetGrid?.asGridRect() ?? raw.preferredGrid?.asGridRect() {
            return [AgentGridPlacement(widgetId: widgetId, rect: grid)]
        }
        throw SmartDesktopError.llmInvalidOutput("Tool 'move_resize_widgets' requires non-empty 'placements'")
    }

    /// 提取设计或美化类工具所需的非空自然语言提示词文本。
    private static func requiredPrompt(from raw: RawToolArguments, tool: AssistantToolName) throws -> String {
        if let prompt = optionalNonEmptyText(raw.prompt) ?? optionalNonEmptyText(raw.instruction) {
            return prompt
        }
        throw SmartDesktopError.llmInvalidOutput("Tool '\(tool.rawValue)' requires non-empty 'prompt'")
    }

    /// 清洗并截断调用标识，缺失时按序号生成确定性标识。
    private static func sanitizedCallId(_ raw: String?, fallbackIndex: Int) -> String {
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let base = trimmed.isEmpty ? "\(LLMConstants.agentCallIdPrefix)\(fallbackIndex + 1)" : trimmed
        return String(base.prefix(CoreConstants.assistantMaxCallIdLength))
    }

    /// 去除首尾空白并在文本为空时返回 nil。
    static func optionalNonEmptyText(_ raw: String?) -> String? {
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    /// 校验可选壁纸宽高比是否属于允许白名单，非法或缺失时返回 nil 交由默认 16:9 回退。
    private static func sanitizedAspectRatio(_ raw: String?) -> String? {
        guard let text = optionalNonEmptyText(raw),
              CoreConstants.wallpaperAllowedAspectRatios.contains(text)
        else {
            return nil
        }
        return text
    }
}

/// 映射大模型原始 JSON 输出的单步决策解码载体。
private struct RawAgentStepDecision: Decodable {
    let thoughtSummary: String?
    let toolCalls: [RawAgentToolCall]?
    let finishAfterTools: Bool?
    let finalReply: String?
    let suggestions: [RawSuggestedAction]?
}

/// 映射大模型原始 JSON 输出的单条创意跟进提案解码载体。
private struct RawSuggestedAction: Decodable {
    let label: String?
    let prompt: String?
}

/// 映射大模型原始 JSON 输出的单条工具调用解码载体。
private struct RawAgentToolCall: Decodable {
    let callId: String?
    let tool: String
    let arguments: JSONValue?
}

/// 映射十六类原子工具参数并集的宽容解码载体。
struct RawToolArguments: Decodable {
    let widgetId: String?
    let widgetIds: [String]?
    let includeArchived: Bool?
    let locked: Bool?
    let includeLocked: Bool?
    let prompt: String?
    let instruction: String?
    let placements: [RawPlacementItem]?
    let preferredGrid: RawGridRect?
    let targetGrid: RawGridRect?
    let styleHint: String?
    let aspectRatio: String?
    let preferenceAction: String?
    let preferenceKey: String?
    let preferenceValue: String?
    let preset: String?
    let backdropKind: String?
    let aiBackdropPrompt: String?
    let builtinAssetId: String?
    let blurRadiusPx: Double?
    let opacity: Double?
    let scrimStrength: String?
    let scrimOpacityFloor: Double?
    let inkMode: String?
    let accentOverride: String?
    let borderStyle: String?
    let cornerStyle: String?
    let density: String?
    let decorations: RawStyleDecorations?
    let clearBackdrop: Bool?

    /// 初始化全部字段为空的默认原始工具参数结构。
    init() {
        widgetId = nil
        widgetIds = nil
        includeArchived = nil
        locked = nil
        includeLocked = nil
        prompt = nil
        instruction = nil
        placements = nil
        preferredGrid = nil
        targetGrid = nil
        styleHint = nil
        aspectRatio = nil
        preferenceAction = nil
        preferenceKey = nil
        preferenceValue = nil
        preset = nil
        backdropKind = nil
        aiBackdropPrompt = nil
        builtinAssetId = nil
        blurRadiusPx = nil
        opacity = nil
        scrimStrength = nil
        scrimOpacityFloor = nil
        inkMode = nil
        accentOverride = nil
        borderStyle = nil
        cornerStyle = nil
        density = nil
        decorations = nil
        clearBackdrop = nil
    }
}

/// 映射 style_widget 表面装饰开关对象的解码载体。
struct RawStyleDecorations: Decodable {
    let showEyebrow: Bool?
    let topAccentBar: Bool?
    let grainOverlay: Bool?
    let cursorSpecular: Bool?
}

/// 映射模型输出的单个组件坐标变更条目。
struct RawPlacementItem: Decodable {
    let widgetId: String
    let x: Int
    let y: Int
    let w: Int
    let h: Int
}

/// 映射模型输出的可选网格矩形坐标对象。
struct RawGridRect: Decodable {
    let x: Int
    let y: Int
    let w: Int
    let h: Int

    /// 转换为领域强类型网格矩形。
    func asGridRect() -> GridRect {
        GridRect(x: x, y: y, w: w, h: h)
    }
}
