// 扩展 AILayoutDesignService 实现布局提示词构造、坐标单边界解码与仿真快照生成。
import Foundation
import OSLog
import SmartDesktopCore

/// 为 AILayoutDesignService 扩展脱敏提示词拼装、单边界坐标解码与状态仿真能力。
extension AILayoutDesignService {
    /// 向大模型请求结构化布局坐标并在单一信任边界完成解码、越界与零重叠校验。
    func requestModelPlacements(
        prompt: String,
        snapshot: StateSnapshot,
        allowMovingLocked: Bool,
        previousPlacements: [String: GridRect]?,
        critiqueFeedback: String?
    ) async -> [String: GridRect]? {
        let userPrompt = buildLayoutUserPrompt(
            prompt: prompt,
            snapshot: snapshot,
            allowMovingLocked: allowMovingLocked,
            previousPlacements: previousPlacements,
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
            return decodeAndValidatePlacements(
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

    /// 在单一信任边界解码模型坐标数组并校验边界、覆盖率、锁定锚点与零重叠硬约束。
    func decodeAndValidatePlacements(
        from raw: String,
        snapshot: StateSnapshot,
        allowMovingLocked: Bool
    ) -> [String: GridRect]? {
        let jsonText = extractJSONObject(from: raw)
        guard let decoded = try? JSONDecoder().decode(AILayoutPlanResponse.self, from: Data(jsonText.utf8)) else {
            return nil
        }
        guard let placements = extractCandidateRectMap(
            entries: decoded.placements,
            activeWidgets: snapshot.widgets,
            allowMovingLocked: allowMovingLocked
        ) else {
            return nil
        }
        return validateCandidateCoverageAndOverlap(
            placements: placements,
            snapshot: snapshot,
            allowMovingLocked: allowMovingLocked
        )
    }

    /// 组装包含网格参数、全部活跃组件现状与可选精修缺陷反馈的脱敏布局提示词。
    func buildLayoutUserPrompt(
        prompt: String,
        snapshot: StateSnapshot,
        allowMovingLocked: Bool,
        previousPlacements: [String: GridRect]?,
        critiqueFeedback: String?
    ) -> String {
        let grid = snapshot.grid
        let totalCells = Double(grid.columns * grid.rows)
        let maxCells = Int((totalCells * grid.maxCoverageRatio).rounded(.down))
        let originalArea = snapshot.widgets.reduce(0) { $0 + $1.grid.w * $1.grid.h }
        let hardMaxCells = max(maxCells, originalArea)
        let budgetSummary: String
        if originalArea > maxCells {
            budgetSummary = "currentCells: \(originalArea), hardMaxCells: \(hardMaxCells), "
                + "idealTargetCells: \(maxCells) (compact oversized cards toward 38% breathing room)"
        } else {
            budgetSummary = "hardMaxCells: \(maxCells)"
        }
        var lines = [
            "Grid: \(grid.columns)x\(grid.rows), \(budgetSummary), allowMovingLocked: \(allowMovingLocked)",
            "User instruction: \(redactor.redactText(prompt))",
            "Active widgets:",
        ]
        for widget in snapshot.widgets {
            let rect = previousPlacements?[widget.id] ?? widget.grid
            let safeTitle = redactor.redactText(widget.title)
            lines.append(
                "- id=\(widget.id) title=\"\(safeTitle)\" locked=\(widget.locked) "
                    + "sizeHint=\(widget.sizeHint.rawValue) rect=(\(rect.x),\(rect.y),\(rect.w),\(rect.h))"
            )
        }
        if let critiqueFeedback, !critiqueFeedback.isEmpty {
            lines.append("\nRound 1 visual critique feedback (fix ALL issues while keeping zero overlaps):")
            lines.append(critiqueFeedback)
        }
        return lines.joined(separator: "\n")
    }

    /// 在内存中构造应用候选坐标后的仿真状态快照供离屏渲染与视觉审校使用。
    func simulateSnapshot(
        _ base: StateSnapshot,
        placements: [String: GridRect],
        allowMovingLocked: Bool
    ) -> StateSnapshot {
        var copy = base
        if let result = try? LayoutSolver.applyValidatedPlacements(
            placements: placements,
            to: base.widgets,
            grid: base.grid,
            allowMovingLocked: allowMovingLocked,
            updatedAtMs: base.generatedAt
        ) {
            copy.widgets = result.updated
        }
        return copy
    }

    /// 校验候选矩形最小尺寸并按锁定权限收口目标坐标映射表。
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

    /// 校验候选坐标映射在边界、零重叠与总覆盖面积预算上的硬约束。
    private func validateCandidateCoverageAndOverlap(
        placements: [String: GridRect],
        snapshot: StateSnapshot,
        allowMovingLocked: Bool
    ) -> [String: GridRect]? {
        guard let validated = try? LayoutSolver.applyValidatedPlacements(
            placements: placements,
            to: snapshot.widgets,
            grid: snapshot.grid,
            allowMovingLocked: allowMovingLocked,
            updatedAtMs: clock.nowTimestampMs()
        ) else {
            return nil
        }
        let proposedArea = validated.updated.reduce(0) { $0 + $1.grid.w * $1.grid.h }
        let originalArea = snapshot.widgets.reduce(0) { $0 + $1.grid.w * $1.grid.h }
        let totalCells = Double(snapshot.grid.columns * snapshot.grid.rows)
        let maxCells = Int((totalCells * snapshot.grid.maxCoverageRatio).rounded(.down))
        guard proposedArea <= max(maxCells, originalArea) else {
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

/// 解码大模型返回的桌面布局坐标数组与可选设计说明。
private struct AILayoutPlanResponse: Decodable {
    let placements: [AILayoutPlacementItem]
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
