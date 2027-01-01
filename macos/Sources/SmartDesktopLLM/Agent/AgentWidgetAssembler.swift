// 将通过安全审计的结构化生成草稿组装为新建或原地改造的强类型桌面小组件实例。
import Foundation
import SmartDesktopCore

/// 提供对话式 Agent 新建与原地美化改造组件共用的强类型小组件实例组装器。
enum AgentWidgetAssembler {
    /// 根据是否存在既有组件分发构造新建或原地改造小组件实例并支持指定当前网格与固定新建标识。
    static func assemble(
        verified: VerifiedWidgetDraft,
        prompt: String,
        existing: WidgetInstance?,
        grid: GridConfig = .defaultConfig,
        timestampMs: Int64,
        forcedId: String? = nil
    ) -> WidgetInstance {
        if let existing {
            return assembleEdited(verified: verified, prompt: prompt, existing: existing, timestampMs: timestampMs)
        }
        return assembleNew(
            verified: verified,
            prompt: prompt,
            grid: grid,
            timestampMs: timestampMs,
            forcedId: forcedId
        )
    }

    /// 合并保留插件绑定组件既有的插件信号主题与双向指令白名单，防止前端微调静默丢弃插件能力。
    static func mergedCapabilities(
        draft: WidgetCapabilities,
        existing: WidgetInstance
    ) -> WidgetCapabilities {
        guard existing.pluginId != nil else {
            return draft
        }
        var seenTopics: Set<String> = []
        let mergedTopics = ((existing.capabilities.pluginSubscriptions ?? []) + (draft.pluginSubscriptions ?? []))
            .filter { !$0.isEmpty && seenTopics.insert($0).inserted }
        var seenCommands: Set<String> = []
        let mergedCommands = (existing.capabilities.pluginCommands + draft.pluginCommands)
            .filter { !$0.isEmpty && seenCommands.insert($0).inserted }
        return WidgetCapabilities(
            subscriptions: draft.subscriptions,
            pluginSubscriptions: mergedTopics.isEmpty ? nil : mergedTopics,
            pluginCommands: mergedCommands,
            actions: draft.actions,
            storage: draft.storage
        )
    }

    /// 原地升级已有组件样式与内容时严格保留原坐标、锁态、插件绑定能力、创建时间与私有状态。
    private static func assembleEdited(
        verified: VerifiedWidgetDraft,
        prompt: String,
        existing: WidgetInstance,
        timestampMs: Int64
    ) -> WidgetInstance {
        let capabilities = mergedCapabilities(draft: verified.draft.capabilities, existing: existing)
        return WidgetInstance(
            id: existing.id,
            title: verified.draft.title,
            source: existing.source,
            status: existing.status,
            locked: existing.locked,
            sizeHint: existing.sizeHint,
            grid: existing.grid,
            priorityScore: existing.priorityScore,
            userPrompt: prompt,
            pluginId: existing.pluginId,
            capabilities: capabilities,
            state: existing.state,
            appearance: existing.appearance,
            version: existing.version + 1,
            createdAt: existing.createdAt,
            updatedAt: timestampMs,
            lastInteractedAt: timestampMs,
            payload: verified.payload
        )
    }

    /// 基于校验草稿建议尺寸或语义尺寸档位构造全新桌面小组件实例。
    private static func assembleNew(
        verified: VerifiedWidgetDraft,
        prompt: String,
        grid: GridConfig,
        timestampMs: Int64,
        forcedId: String?
    ) -> WidgetInstance {
        let dims = WidgetGridSize.resolveDimensions(
            preferredSize: verified.draft.preferredSize,
            sizeHint: verified.draft.sizeHint,
            in: grid
        )
        let gridRect = GridRect(x: 0, y: 0, w: dims.w, h: dims.h)
        let suffix = UUID().uuidString
            .replacingOccurrences(of: "-", with: "")
            .lowercased()
            .prefix(LLMConstants.generatedWidgetIdHexLength)
        let resolvedId = forcedId ?? "\(CoreConstants.generatedWidgetIdPrefix)\(suffix)"
        return WidgetInstance(
            id: resolvedId,
            title: verified.draft.title,
            source: .userPrompt,
            status: .active,
            locked: false,
            sizeHint: LayoutSolver.inferredSizeHint(for: gridRect),
            grid: gridRect,
            priorityScore: CoreConstants.generatedWidgetDefaultPriority,
            userPrompt: prompt,
            capabilities: verified.draft.capabilities,
            state: [:],
            version: CoreConstants.generatedWidgetInitialVersion,
            createdAt: timestampMs,
            updatedAt: timestampMs,
            lastInteractedAt: timestampMs,
            payload: verified.payload
        )
    }
}
