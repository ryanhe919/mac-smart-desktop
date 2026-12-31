// 将通过安全审计的结构化生成草稿组装为新建或原地改造的强类型桌面小组件实例。
import Foundation
import SmartDesktopCore

/// 提供对话式 Agent 新建与原地美化改造组件共用的强类型小组件实例组装器。
enum AgentWidgetAssembler {
    /// 根据是否存在既有组件分发构造新建或原地改造小组件实例并支持指定固定新建标识。
    static func assemble(
        verified: VerifiedWidgetDraft,
        prompt: String,
        existing: WidgetInstance?,
        timestampMs: Int64,
        forcedId: String? = nil
    ) -> WidgetInstance {
        if let existing {
            return assembleEdited(verified: verified, prompt: prompt, existing: existing, timestampMs: timestampMs)
        }
        return assembleNew(verified: verified, prompt: prompt, timestampMs: timestampMs, forcedId: forcedId)
    }

    /// 原地升级已有组件样式与内容时严格保留原坐标、锁态、创建时间与私有状态。
    private static func assembleEdited(
        verified: VerifiedWidgetDraft,
        prompt: String,
        existing: WidgetInstance,
        timestampMs: Int64
    ) -> WidgetInstance {
        WidgetInstance(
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
            capabilities: verified.draft.capabilities,
            state: existing.state,
            appearance: existing.appearance,
            version: existing.version + 1,
            createdAt: existing.createdAt,
            updatedAt: timestampMs,
            lastInteractedAt: timestampMs,
            payload: verified.payload
        )
    }

    /// 基于校验草稿与语义尺寸档位构造全新桌面小组件实例。
    private static func assembleNew(
        verified: VerifiedWidgetDraft,
        prompt: String,
        timestampMs: Int64,
        forcedId: String?
    ) -> WidgetInstance {
        let dims = LayoutSolver.dimensions(for: verified.draft.sizeHint)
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
            sizeHint: verified.draft.sizeHint,
            grid: GridRect(x: 0, y: 0, w: dims.w, h: dims.h),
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
