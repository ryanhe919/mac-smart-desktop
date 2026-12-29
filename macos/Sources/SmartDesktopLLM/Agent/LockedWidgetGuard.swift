// 在原生代码边界硬性强制执行锁定组件二次确认与反同轮解锁绕过守卫。
import Foundation
import SmartDesktopCore

/// 封装单次受保护写操作经锁定守卫分流后的放行标识、跳过锁定标识与待确认载荷。
public struct LockedGuardDecision: Sendable, Equatable {
    public let allowedIds: [String]
    public let skippedLockedIds: [String]
    public let skippedLockedTitles: [String]
    public let confirmation: AssistantLockedConfirmation?

    /// 返回是否存在因未确认而被拦截跳过的已锁定组件。
    public var hasSkippedLocked: Bool {
        !skippedLockedIds.isEmpty
    }
}

/// 持有单轮初始锁定快照与经校验的跨轮确认白名单，强制拦截未确认及同轮解锁绕过。
public struct LockedWidgetGuard: Sendable, Equatable {
    public let initiallyLockedIds: Set<String>
    public let confirmedLockedIds: Set<String>
    public let confirmedOperation: AssistantLockedOperation?

    /// 基于轮次初始快照、上一轮挂起确认上下文与本轮请求构造确定性锁定守卫。
    public init(
        initialSnapshot: StateSnapshot,
        previousPending: PendingLockedAction?,
        params: AssistantSendMessageParams
    ) {
        initiallyLockedIds = Set(initialSnapshot.widgets.filter(\.locked).map(\.id))
        guard let previousPending else {
            confirmedLockedIds = []
            confirmedOperation = nil
            return
        }
        let pendingIdSet = Set(previousPending.confirmation.widgetIds)
        if let explicitIds = params.confirmLockedIds {
            let intersection = Set(explicitIds).intersection(pendingIdSet)
            confirmedLockedIds = intersection
            confirmedOperation = intersection.isEmpty ? nil : previousPending.confirmation.operation
            return
        }
        if Self.isNaturalLanguageConfirmation(params.message) {
            confirmedLockedIds = pendingIdSet
            confirmedOperation = previousPending.confirmation.operation
            return
        }
        confirmedLockedIds = []
        confirmedOperation = nil
    }

    /// 判定给定组件是否属于当前锁定或本轮初始锁定的受保护对象。
    public func isProtectedLocked(_ widget: WidgetInstance) -> Bool {
        widget.locked || initiallyLockedIds.contains(widget.id)
    }

    /// 判定给定组件标识在指定受保护操作下是否已通过跨轮二次确认放行。
    public func isConfirmed(widgetId: String, for operation: AssistantLockedOperation) -> Bool {
        guard let confirmedOperation, confirmedLockedIds.contains(widgetId) else {
            return false
        }
        return Self.isOperationCompatible(confirmed: confirmedOperation, requested: operation)
    }

    /// 对目标组件集合执行代码级锁定分流，仅放行未锁定或已二次确认项并生成确认提示。
    public func evaluate(
        operation: AssistantLockedOperation,
        targets: [WidgetInstance]
    ) -> LockedGuardDecision {
        var allowedIds: [String] = []
        var skippedIds: [String] = []
        var skippedTitles: [String] = []
        var seenIds: Set<String> = []
        for widget in targets where seenIds.insert(widget.id).inserted {
            if isProtectedLocked(widget) && !isConfirmed(widgetId: widget.id, for: operation) {
                skippedIds.append(widget.id)
                skippedTitles.append(Self.sanitizedTitle(for: widget))
            } else {
                allowedIds.append(widget.id)
            }
        }
        let confirmation: AssistantLockedConfirmation? = skippedIds.isEmpty
            ? nil
            : AssistantLockedConfirmation(
                operation: operation,
                widgetIds: skippedIds,
                widgetTitles: skippedTitles,
                promptText: Self.makePromptText(operation: operation, titles: skippedTitles)
            )
        return LockedGuardDecision(
            allowedIds: allowedIds,
            skippedLockedIds: skippedIds,
            skippedLockedTitles: skippedTitles,
            confirmation: confirmation
        )
    }

    /// 判断自然语言消息是否表达明确肯定确认且不包含任何否定或取消语义。
    public static func isNaturalLanguageConfirmation(_ message: String) -> Bool {
        let lowercased = message.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lowercased.isEmpty else {
            return false
        }
        let hasNegation = LLMConstants.agentNegationKeywords.contains { keyword in
            containsKeyword(keyword, in: lowercased)
        }
        guard !hasNegation else {
            return false
        }
        return LLMConstants.agentConfirmKeywords.contains { keyword in
            containsKeyword(keyword, in: lowercased)
        }
    }

    /// 校验上一轮已确认操作与本轮请求操作是否严格兼容，严禁权限升级至永久删除。
    private static func isOperationCompatible(
        confirmed: AssistantLockedOperation,
        requested: AssistantLockedOperation
    ) -> Bool {
        if confirmed == requested {
            return true
        }
        let layoutPair: Set<AssistantLockedOperation> = [.moveResize, .arrangeLayout]
        return layoutPair.contains(confirmed) && layoutPair.contains(requested)
    }

    /// 对纯 ASCII 关键词使用单词边界匹配避免误伤子串，对中文关键词执行精确包含匹配。
    private static func containsKeyword(_ keyword: String, in lowercased: String) -> Bool {
        let isPureASCII = keyword.unicodeScalars.allSatisfy(\.isASCII)
        guard isPureASCII else {
            return lowercased.contains(keyword)
        }
        let escaped = NSRegularExpression.escapedPattern(for: keyword)
        let pattern = "(?<![a-z0-9])\(escaped)(?![a-z0-9])"
        return lowercased.range(of: pattern, options: .regularExpression) != nil
    }

    /// 清洗并截断锁定组件标题以确保严格满足协议最大八十字符非空约束。
    private static func sanitizedTitle(for widget: WidgetInstance) -> String {
        let trimmed = widget.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = trimmed.isEmpty ? widget.id : trimmed
        return String(base.prefix(CoreConstants.assistantMaxWidgetTitleLength))
    }

    /// 按受保护操作类型与受影响锁定组件列表构造符合长度上限的中文二次确认文案。
    private static func makePromptText(operation: AssistantLockedOperation, titles: [String]) -> String {
        let verb = LLMConstants.agentOperationVerbMap[operation.rawValue] ?? operation.rawValue
        let joined = titles.joined(separator: LLMConstants.agentMaxTitleSeparator)
        let raw = String(format: LLMConstants.agentLockedPromptFormat, titles.count, joined, verb)
        return String(raw.prefix(CoreConstants.assistantMaxPromptTextLength))
    }
}
