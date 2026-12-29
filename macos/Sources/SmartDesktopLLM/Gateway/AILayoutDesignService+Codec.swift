// 扩展 AILayoutDesignService 实现布局提示词构造、坐标与归档单边界解码及仿真快照生成。
import Foundation
import OSLog
import SmartDesktopCore

/// 为 AILayoutDesignService 扩展脱敏提示词拼装、单边界坐标解码与状态仿真能力。
extension AILayoutDesignService {
    /// 向大模型请求结构化布局与收纳方案并在单一信任边界完成解码、越界与零重叠校验。
    func requestModelProposal(
        prompt: String,
        snapshot: StateSnapshot,
        allowMovingLocked: Bool,
        previousProposal: AILayoutProposal?,
        critiqueFeedback: String?
    ) async -> AILayoutProposal? {
        let userPrompt = buildLayoutUserPrompt(
            prompt: prompt,
            snapshot: snapshot,
            allowMovingLocked: allowMovingLocked,
            previousProposal: previousProposal,
            critiqueFeedback: critiqueFeedback
        )
        let request = LLMRequest(
            taskKind: .layoutPlan,
            systemPrompt: LLMConstants.layoutDesignSystemPrompt,
            userPrompt: userPrompt,
            jsonSchema: LLMConstants.layoutDesignJSONSchema,
            timeoutSeconds: LLMConstants.layoutDesignTimeoutSeconds
        )
        do {
            let response = try await gateway.complete(request)
            return decodeAndValidateProposal(
                from: response.content,
                snapshot: snapshot,
                allowMovingLocked: allowMovingLocked
            )
        } catch {
            let reason = error.localizedDescription
            logger.warning("AI layout plan unavailable, using Bento fallback: \(reason, privacy: .public)")
            return nil
        }
    }

    /// 在单一信任边界解码模型布局与收纳提案并校验边界、覆盖率、锁定锚点与零重叠硬约束。
    func decodeAndValidateProposal(
        from raw: String,
        snapshot: StateSnapshot,
        allowMovingLocked: Bool
    ) -> AILayoutProposal? {
        let jsonText = extractJSONObject(from: raw)
        guard let decoded = try? JSONDecoder().decode(AILayoutPlanResponse.self, from: Data(jsonText.utf8)) else {
            return nil
        }
        let safeArchiveIds = LayoutSolver.resolveSafeArchiveIds(
            requestedIds: decoded.archiveWidgetIds ?? [],
            activeWidgets: snapshot.widgets,
            allowMovingLocked: allowMovingLocked
        )
        let archiveIdSet = Set(safeArchiveIds)
        let remainingWidgets = snapshot.widgets.filter { !archiveIdSet.contains($0.id) }
        guard let placements = extractCandidateRectMap(
            entries: decoded.placements,
            activeWidgets: remainingWidgets,
            allowMovingLocked: allowMovingLocked
        ) else {
            return nil
        }
        guard let validated = validateCandidateCoverageAndOverlap(
            placements: placements,
            archiveWidgetIds: safeArchiveIds,
            snapshot: snapshot,
            allowMovingLocked: allowMovingLocked
        ) else {
            return nil
        }
        return AILayoutProposal(placements: validated, archiveWidgetIds: safeArchiveIds)
    }

    /// 组装包含网格参数、活跃组件模板来源元数据与可选精修缺陷反馈的脱敏布局提示词。
    func buildLayoutUserPrompt(
        prompt: String,
        snapshot: StateSnapshot,
        allowMovingLocked: Bool,
        previousProposal: AILayoutProposal?,
        critiqueFeedback: String?
    ) -> String {
        let grid = snapshot.grid
        let budgetSummary = formatCoverageBudgetSummary(grid: grid, widgets: snapshot.widgets)
        var lines = [
            "Grid: \(grid.columns)x\(grid.rows), \(budgetSummary), allowMovingLocked: \(allowMovingLocked)",
            "User instruction: \(redactor.redactText(prompt))",
            "Active widgets:",
        ]
        for widget in snapshot.widgets {
            let rect = previousProposal?.placements[widget.id] ?? widget.grid
            lines.append(formatActiveWidgetLine(widget, rect: rect))
        }
        if let previousArchiveIds = previousProposal?.archiveWidgetIds, !previousArchiveIds.isEmpty {
            lines.append("Round 1 archiveWidgetIds: \(previousArchiveIds.joined(separator: ", "))")
        }
        if let critiqueFeedback, !critiqueFeedback.isEmpty {
            lines.append("\nRound 1 visual critique feedback (fix ALL issues while keeping zero overlaps):")
            lines.append(critiqueFeedback)
        }
        return lines.joined(separator: "\n")
    }

    /// 在内存中构造同步应用归档与候选坐标后的仿真状态快照供离屏渲染与视觉审校使用。
    func simulateSnapshot(
        _ base: StateSnapshot,
        proposal: AILayoutProposal,
        allowMovingLocked: Bool
    ) -> StateSnapshot {
        var copy = base
        if let result = try? LayoutSolver.applyValidatedLayout(
            placements: proposal.placements,
            archiveWidgetIds: proposal.archiveWidgetIds,
            to: base.widgets,
            grid: base.grid,
            allowMovingLocked: allowMovingLocked,
            updatedAtMs: base.generatedAt
        ) {
            copy.widgets = result.updated
            for item in result.archived.reversed() {
                copy.archivedWidgets.insert(item, at: 0)
            }
        }
        return copy
    }

    /// 生成单行网格覆盖预算说明文案以辅助模型在存量超额时向理想呼吸感收敛。
    private func formatCoverageBudgetSummary(grid: GridConfig, widgets: [WidgetInstance]) -> String {
        let totalCells = Double(grid.columns * grid.rows)
        let maxCells = Int((totalCells * grid.maxCoverageRatio).rounded(.down))
        let originalArea = widgets.reduce(0) { $0 + $1.grid.w * $1.grid.h }
        guard originalArea > maxCells else {
            return "hardMaxCells: \(maxCells)"
        }
        return "currentCells: \(originalArea), hardMaxCells: \(max(maxCells, originalArea)), "
            + "idealTargetCells: \(maxCells) (compact oversized cards toward 38% breathing room)"
    }

    /// 格式化单张活跃组件的模板类型、渲染模式、坐标与精简来源提示词供重复识别使用。
    private func formatActiveWidgetLine(_ widget: WidgetInstance, rect: GridRect) -> String {
        let safeTitle = redactor.redactText(widget.title)
        let kindField = describeWidgetTemplateField(widget)
        var line = "- id=\(widget.id) title=\"\(safeTitle)\" renderMode=\(widget.renderMode.rawValue)\(kindField) "
            + "locked=\(widget.locked) sizeHint=\(widget.sizeHint.rawValue) "
            + "rect=(\(rect.x),\(rect.y),\(rect.w),\(rect.h))"
        if let promptSnippet = sanitizedWidgetPromptSnippet(widget.userPrompt) {
            line += " prompt=\"\(promptSnippet)\""
        }
        return line
    }

    /// 提取声明式 Schema 组件的模板名称后缀片段，沙箱组件返回空字符串。
    private func describeWidgetTemplateField(_ widget: WidgetInstance) -> String {
        guard case let .schema(spec) = widget.payload else {
            return ""
        }
        let templateName: String
        switch spec {
        case .projectPods: templateName = SchemaTemplateKind.projectPods.rawValue
        case .devPorts: templateName = SchemaTemplateKind.devPorts.rawValue
        case .contextBrief: templateName = SchemaTemplateKind.contextBrief.rawValue
        case .inboxDock: templateName = SchemaTemplateKind.inboxDock.rawValue
        case .quickNote: templateName = SchemaTemplateKind.quickNote.rawValue
        case .blocks: templateName = SchemaTemplateKind.blocks.rawValue
        }
        return " template=\(templateName)"
    }

    /// 将组件来源用户提示词脱敏、折叠换行并精简截断为单行摘要文本。
    private func sanitizedWidgetPromptSnippet(_ rawPrompt: String?) -> String? {
        guard let rawPrompt else {
            return nil
        }
        let collapsed = redactor.redactText(rawPrompt)
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\"", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !collapsed.isEmpty else {
            return nil
        }
        return String(collapsed.prefix(LLMConstants.layoutPromptWidgetPromptMaxLength))
    }

    /// 校验候选矩形最小尺寸并按锁定权限收口剩余活跃组件的目标坐标映射表。
    private func extractCandidateRectMap(
        entries: [AILayoutPlacementItem],
        activeWidgets: [WidgetInstance],
        allowMovingLocked: Bool
    ) -> [String: GridRect]? {
        let activeById = Dictionary(uniqueKeysWithValues: activeWidgets.map { ($0.id, $0) })
        var placements: [String: GridRect] = [:]
        for entry in entries {
            guard let widget = activeById[entry.widgetId] else {
                continue
            }
            if widget.locked && !allowMovingLocked {
                placements[widget.id] = widget.grid
                continue
            }
            let rect = GridRect(x: entry.x, y: entry.y, w: entry.w, h: entry.h)
            guard rect.w >= CoreConstants.layoutMinWidgetDimension,
                  rect.h >= CoreConstants.layoutMinWidgetDimension else {
                return nil
            }
            placements[widget.id] = rect
        }
        return placements
    }

    /// 校验候选坐标与归档方案在边界、零重叠与剩余总覆盖面积预算上的硬约束。
    private func validateCandidateCoverageAndOverlap(
        placements: [String: GridRect],
        archiveWidgetIds: [String],
        snapshot: StateSnapshot,
        allowMovingLocked: Bool
    ) -> [String: GridRect]? {
        guard let validated = try? LayoutSolver.applyValidatedLayout(
            placements: placements,
            archiveWidgetIds: archiveWidgetIds,
            to: snapshot.widgets,
            grid: snapshot.grid,
            allowMovingLocked: allowMovingLocked,
            updatedAtMs: clock.nowTimestampMs()
        ) else {
            return nil
        }
        let archiveIdSet = Set(archiveWidgetIds)
        let remainingOriginalArea = snapshot.widgets
            .filter { !archiveIdSet.contains($0.id) }
            .reduce(0) { $0 + $1.grid.w * $1.grid.h }
        let proposedArea = validated.updated.reduce(0) { $0 + $1.grid.w * $1.grid.h }
        let totalCells = Double(snapshot.grid.columns * snapshot.grid.rows)
        let maxCells = Int((totalCells * snapshot.grid.maxCoverageRatio).rounded(.down))
        guard proposedArea <= max(maxCells, remainingOriginalArea) else {
            return nil
        }
        return Dictionary(uniqueKeysWithValues: validated.updated.map { ($0.id, $0.grid) })
    }

    /// 剥离可选代码围栏并提取最外层 JSON 对象文本。
    private func extractJSONObject(from raw: String) -> String {
        let cleaned = LLMProviderSupport.stripCodeFences(from: raw)
        if let start = cleaned.firstIndex(of: "{"),
           let end = cleaned.lastIndex(of: "}"),
           start <= end {
            return String(cleaned[start ... end])
        }
        return cleaned
    }
}

/// 解码大模型返回的桌面布局坐标数组、可选归档组件列表与设计说明。
private struct AILayoutPlanResponse: Decodable {
    let placements: [AILayoutPlacementItem]
    let archiveWidgetIds: [String]?
    let rationale: String?
}

/// 解码单个活跃组件的目标网格坐标条目。
private struct AILayoutPlacementItem: Decodable {
    let widgetId: String
    let x: Int
    let y: Int
    let w: Int
    let h: Int
}
