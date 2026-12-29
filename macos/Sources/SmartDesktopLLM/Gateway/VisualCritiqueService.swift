// 融合确定性五维美学评分、离屏 DOM 体检与多模态视觉审校的闭环可视化评审服务。
import Foundation
import OSLog
import SmartDesktopCore

/// 负责对候选桌面快照或新建组件执行几何评估、离屏截图 DOM 体检与多模态视觉审校。
public final class VisualCritiqueService: Sendable {
    private let gateway: LLMGateway
    private let visualVerifier: (any VisualVerifying)?
    private let evaluator: LayoutAestheticEvaluator
    private let clock: any ClockProtocol
    private let logger = AppLogger.logger(for: .llm)

    /// 使用大模型网关、可选离屏渲染验证器、确定性美学评估器与时钟初始化可视化审校服务。
    public init(
        gateway: LLMGateway,
        visualVerifier: (any VisualVerifying)? = nil,
        evaluator: LayoutAestheticEvaluator = LayoutAestheticEvaluator(),
        clock: any ClockProtocol = SystemClock()
    ) {
        self.gateway = gateway
        self.visualVerifier = visualVerifier
        self.evaluator = evaluator
        self.clock = clock
    }

    /// 对候选桌面快照执行双层可视化审校并在多模态不可用时自动优雅降级。
    public func critique(
        snapshot: StateSnapshot,
        focusWidgetId: String? = nil,
        round: Int = 1,
        maxAllowedAreaOverride: Int? = nil
    ) async -> VisualCritiqueReport {
        let startMs = clock.nowTimestampMs()
        let geometry = evaluateGeometry(
            snapshot: snapshot,
            focusWidgetId: focusWidgetId,
            maxAllowedAreaOverride: maxAllowedAreaOverride
        )
        let capture = await captureOffscreen(snapshot: snapshot)
        let relevantDOMIssues = filterRelevantDOMIssues(capture.domIssues, focusWidgetId: focusWidgetId)
        let domDefects = relevantDOMIssues.map(makeDOMDefect)
        let geometryDefects = geometry.issues.map(makeGeometryDefect)
        let visionStartMs = clock.nowTimestampMs()
        let visionOutcome = await requestVisionReviewIfAvailable(
            snapshot: snapshot,
            geometry: geometry,
            domIssues: relevantDOMIssues,
            pngData: capture.pngData,
            focusWidgetId: focusWidgetId
        )
        let visionMs = elapsedMs(since: visionStartMs)
        let report = assembleReport(
            geometry: geometry,
            domDefects: domDefects,
            geometryDefects: geometryDefects,
            vision: visionOutcome,
            usedVerifier: visualVerifier != nil,
            round: round
        )
        logCritiqueOutcome(
            report: report,
            capture: capture,
            visionMs: visionMs,
            totalMs: elapsedMs(since: startMs),
            isFocused: focusWidgetId != nil
        )
        return report
    }

    /// 将审校报告中的评分与缺陷明细整理为可供大模型精修轮次直接消费的反馈文本。
    public static func formatFeedback(for report: VisualCritiqueReport) -> String {
        let header = "Visual score: \(report.overallScore)/100 "
            + "(geometry: \(report.geometryScore)/100, passed: \(report.passed))"
        var lines = [header, "Summary: \(report.summary)"]
        if !report.defects.isEmpty {
            lines.append("Defects to fix:")
            for defect in report.defects {
                let target = defect.widgetId.map { "[\($0)] " } ?? ""
                lines.append("- [\(defect.severity)] \(target)\(defect.description) -> \(defect.suggestion)")
            }
        }
        return lines.joined(separator: "\n")
    }

    /// 判断审校报告中是否包含越界、重叠、裁切或空白等 P0 级 DOM 硬缺陷。
    public static func hasDOMHardDefect(in report: VisualCritiqueReport) -> Bool {
        report.defects.contains { defect in
            defect.severity.uppercased() == CoreConstants.visualDefectSeverityP0
                && DOMVisualIssueKind(rawValue: defect.category) != nil
        }
    }

    /// 判断是否应因总耗时超出精修预算且无 P0 DOM 硬缺陷而熔断跳过次轮精修。
    public static func shouldSkipRefinementForElapsedBudget(
        elapsedMs: Int,
        report: VisualCritiqueReport
    ) -> Bool {
        let elapsedSeconds = TimeInterval(elapsedMs) / CoreConstants.millisecondsPerSecond
        return elapsedSeconds > LLMConstants.maxRefineElapsedBudgetSeconds
            && !hasDOMHardDefect(in: report)
    }

    /// 按整桌或聚焦单组件模式执行确定性五维美学评估并应用可选存量覆屏预算上限。
    private func evaluateGeometry(
        snapshot: StateSnapshot,
        focusWidgetId: String?,
        maxAllowedAreaOverride: Int?
    ) -> LayoutAestheticReport {
        if let focusWidgetId {
            return evaluator.evaluateFocusedWidget(
                grid: snapshot.grid,
                widgets: snapshot.widgets,
                focusWidgetId: focusWidgetId
            )
        }
        return evaluator.evaluate(
            grid: snapshot.grid,
            widgets: snapshot.widgets,
            maxAllowedAreaOverride: maxAllowedAreaOverride
        )
    }

    /// 输出单轮可视化审校的结构化脱敏耗时、截图体量与得分通道日志。
    private func logCritiqueOutcome(
        report: VisualCritiqueReport,
        capture: VisualCaptureResult,
        visionMs: Int,
        totalMs: Int,
        isFocused: Bool
    ) {
        let scope = isFocused ? "widget" : "desktop"
        let visionText = report.visionScore.map(String.init) ?? "none"
        let pngBytes = capture.pngData?.count ?? 0
        let summarySnippet = sanitizedLogSummary(report.summary)
        logger.info(
            """
            Visual critique round=\(report.rounds, privacy: .public) \
            scope=\(scope, privacy: .public) \
            score=\(report.overallScore, privacy: .public) \
            geo=\(report.geometryScore, privacy: .public) \
            vision=\(visionText, privacy: .public) \
            passed=\(report.passed, privacy: .public) \
            provider=\(report.providerUsed, privacy: .public) \
            pngBytes=\(pngBytes, privacy: .public) \
            captureMs=\(capture.captureLatencyMs, privacy: .public) \
            visionMs=\(visionMs, privacy: .public) \
            totalMs=\(totalMs, privacy: .public) \
            summary="\(summarySnippet, privacy: .public)"
            """
        )
    }

    /// 折叠换行并将视觉审校摘要安全截断为单行短文本供日志输出。
    private func sanitizedLogSummary(_ raw: String) -> String {
        let collapsed = raw
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return String(collapsed.prefix(LLMConstants.visualCritiqueLogSummaryMaxLength))
    }

    /// 计算相对起始时刻的非负毫秒耗时。
    private func elapsedMs(since startMs: Int64) -> Int {
        Int(max(0, clock.nowTimestampMs() - startMs))
    }

    /// 调用可选原生离屏渲染验证器捕获真实画布 PNG 与 DOM 体检缺陷。
    private func captureOffscreen(snapshot: StateSnapshot) async -> VisualCaptureResult {
        guard let visualVerifier else {
            return .unavailable
        }
        return await visualVerifier.verify(snapshot: snapshot)
    }

    /// 按整桌或单组件审校范围筛选需纳入阻断判定的相关 DOM 视觉缺陷列表。
    private func filterRelevantDOMIssues(
        _ issues: [DOMVisualIssue],
        focusWidgetId: String?
    ) -> [DOMVisualIssue] {
        guard let focusWidgetId else {
            return issues
        }
        return issues.filter { issue in
            issue.widgetId == focusWidgetId
                || (issue.kind == .domOverlap && issue.detail.contains(focusWidgetId))
        }
    }

    /// 当离屏截图字节可用时通过多模态通道发起视觉美学评审，失败时优雅降级返回空值。
    private func requestVisionReviewIfAvailable(
        snapshot: StateSnapshot,
        geometry: LayoutAestheticReport,
        domIssues: [DOMVisualIssue],
        pngData: Data?,
        focusWidgetId: String?
    ) async -> VisionReviewOutcome? {
        guard let pngData, !pngData.isEmpty else {
            return nil
        }
        let prompt = buildVisionPrompt(
            snapshot: snapshot,
            geometry: geometry,
            domIssues: domIssues,
            focusWidgetId: focusWidgetId
        )
        let attachment = LLMImageAttachment(
            data: pngData,
            mimeType: LLMConstants.imageMimeTypePNG,
            filename: LLMConstants.defaultVisualAttachmentFilename
        )
        let request = LLMRequest(
            taskKind: .visualReview,
            systemPrompt: Self.visionSystemPrompt(forFocusWidgetId: focusWidgetId),
            userPrompt: prompt,
            jsonSchema: Self.visionJSONSchema(forFocusWidgetId: focusWidgetId),
            timeoutSeconds: LLMConstants.visualCritiqueTimeoutSeconds,
            attachments: [attachment]
        )
        do {
            let response = try await gateway.complete(request)
            let parsed = try decodeVisionCritique(
                from: response.content,
                includeWallpaperHarmony: focusWidgetId == nil
            )
            return VisionReviewOutcome(output: parsed, providerId: response.providerId)
        } catch {
            let msg = (error as? SmartDesktopError)?.userMessage ?? error.localizedDescription
            logger.warning("Multimodal visual review degraded to deterministic: \(msg, privacy: .public)")
            return nil
        }
    }

    /// 融合确定性几何得分、DOM 硬缺陷封顶与可选多模态视觉得分产出最终审校报告。
    private func assembleReport(
        geometry: LayoutAestheticReport,
        domDefects: [VisualCritiqueDefect],
        geometryDefects: [VisualCritiqueDefect],
        vision: VisionReviewOutcome?,
        usedVerifier: Bool,
        round: Int
    ) -> VisualCritiqueReport {
        let visionDefects = vision?.output.defects ?? []
        let allDefects = domDefects + visionDefects + geometryDefects
        let hasP0 = hasHardVisualBlocker(
            geometry: geometry,
            domDefects: domDefects,
            visionDefects: visionDefects
        )
        let fused = computeFusedScoreAndMeta(
            geometry: geometry,
            domDefects: domDefects,
            vision: vision,
            usedVerifier: usedVerifier
        )
        let finalScore = hasP0
            ? min(fused.rawScore, LLMConstants.visualCritiqueP0ScoreCap)
            : max(0, min(CoreConstants.aestheticMaxTotalScore, fused.rawScore))
        return VisualCritiqueReport(
            overallScore: finalScore,
            geometryScore: geometry.overallScore,
            visionScore: vision?.output.overallScore,
            passed: !hasP0 && finalScore >= CoreConstants.aestheticPassThreshold,
            summary: fused.summary,
            defects: allDefects,
            rounds: max(1, round),
            providerUsed: fused.provider,
            wallpaperHarmony: vision?.output.wallpaperHarmony
        )
    }

    /// 判断本次审校是否命中 DOM、视觉或几何硬缺陷一票否决条件。
    private func hasHardVisualBlocker(
        geometry: LayoutAestheticReport,
        domDefects: [VisualCritiqueDefect],
        visionDefects: [VisualCritiqueDefect]
    ) -> Bool {
        if !domDefects.isEmpty {
            return true
        }
        if visionDefects.contains(where: { $0.severity.uppercased() == CoreConstants.visualDefectSeverityP0 }) {
            return true
        }
        return !geometry.passed && geometry.overallScore <= CoreConstants.aestheticHardBlockerScoreCap
    }

    /// 按是否具备多模态视觉结果计算加权融合分、命中通道与精炼摘要。
    private func computeFusedScoreAndMeta(
        geometry: LayoutAestheticReport,
        domDefects: [VisualCritiqueDefect],
        vision: VisionReviewOutcome?,
        usedVerifier: Bool
    ) -> (rawScore: Int, provider: String, summary: String) {
        if let vision {
            let weighted = Double(geometry.overallScore) * LLMConstants.visualCritiqueGeometryWeight
                + Double(vision.output.overallScore) * LLMConstants.visualCritiqueVisionWeight
            return (Int(weighted.rounded()), vision.providerId, vision.output.summary)
        }
        let degraded = max(0, geometry.overallScore - domDefects.count * LLMConstants.visualCritiqueDOMPenalty)
        let provider = usedVerifier
            ? LLMConstants.visualProviderDeterministicDOM
            : LLMConstants.visualProviderDeterministic
        return (degraded, provider, buildDeterministicSummary(geometry: geometry, domDefects: domDefects))
    }

    /// 构建包含网格维度、壁纸明暗、几何分项分与 DOM 缺陷摘要的多模态视觉评审提示词。
    private func buildVisionPrompt(
        snapshot: StateSnapshot,
        geometry: LayoutAestheticReport,
        domIssues: [DOMVisualIssue],
        focusWidgetId: String?
    ) -> String {
        let luminanceText = String(format: LLMConstants.wallpaperLuminanceFormat, snapshot.theme.wallpaperLuminance)
        var lines = [
            "Grid: \(snapshot.grid.columns)x\(snapshot.grid.rows), appearance: \(snapshot.theme.appearance.rawValue), "
                + "wallpaperTone: \(snapshot.theme.wallpaperTone.rawValue), wallpaperLuminance: \(luminanceText)",
            "Geometry score: \(geometry.overallScore)/100 (align \(geometry.alignmentScore)/25, "
                + "breath \(geometry.breathingScore)/20, balance \(geometry.balanceScore)/20, "
                + "cohesion \(geometry.cohesionScore)/20, proportion \(geometry.proportionScore)/15)",
        ]
        if let focusWidgetId, let widget = snapshot.widgets.first(where: { $0.id == focusWidgetId }) {
            let rect = widget.grid
            lines.append(
                "Focus widget: \(widget.id) (\(widget.title), \(widget.renderMode.rawValue), "
                    + "\(rect.x),\(rect.y),\(rect.w)x\(rect.h)). Check glass contrast against real wallpaper, "
                    + "visual hierarchy, zero clipping, and no blank void."
            )
        } else {
            lines.append(Self.wallpaperThemeContextLine(for: snapshot.theme))
        }
        if !domIssues.isEmpty {
            let formatted = domIssues.map { "- [\($0.kind.rawValue)] \($0.widgetId): \($0.detail)" }
            lines.append("Measured DOM defects:\n" + formatted.joined(separator: "\n"))
        }
        if !geometry.issues.isEmpty {
            lines.append("Geometry notes: " + geometry.issues.joined(separator: "; "))
        }
        return lines.joined(separator: "\n")
    }

    /// 在单一信任边界解码多模态视觉审校 JSON 并将评分与可选壁纸搭配评估规范化至安全区间。
    private func decodeVisionCritique(
        from raw: String,
        includeWallpaperHarmony: Bool
    ) throws -> VisionCritiquePayload {
        let jsonText = LLMProviderSupport.extractJSONObject(from: raw)
        let decoded = try JSONDecoder().decode(VisionCritiquePayload.self, from: Data(jsonText.utf8))
        let clamped = max(0, min(CoreConstants.aestheticMaxTotalScore, decoded.overallScore))
        let trimmedSummary = decoded.summary.trimmingCharacters(in: .whitespacesAndNewlines)
        let safeSummary = trimmedSummary.isEmpty
            ? "多模态视觉审校已完成"
            : String(trimmedSummary.prefix(LLMConstants.visualCritiqueMaxSummaryLength))
        let harmony = includeWallpaperHarmony
            ? Self.normalizeWallpaperHarmony(decoded.wallpaperHarmony)
            : nil
        return VisionCritiquePayload(
            overallScore: clamped,
            passed: decoded.passed,
            summary: safeSummary,
            defects: decoded.defects,
            wallpaperHarmony: harmony
        )
    }

    /// 将单条离屏 DOM 硬缺陷转换为 P0 级审校缺陷记录。
    private func makeDOMDefect(_ issue: DOMVisualIssue) -> VisualCritiqueDefect {
        let suggestion = switch issue.kind {
        case .overflowClipping:
            "精简组件内容密度或增大网格尺寸以消除文字与控件溢出裁切"
        case .blankRender:
            "确保组件渲染可见主体指标且高度不坍塌"
        case .domOverlap:
            "调整坐标消除组件像素重叠"
        case .outOfBounds:
            "将组件坐标收束在画布网格安全边界内"
        }
        return VisualCritiqueDefect(
            widgetId: issue.widgetId,
            severity: CoreConstants.visualDefectSeverityP0,
            category: issue.kind.rawValue,
            description: issue.detail,
            suggestion: suggestion
        )
    }

    /// 将确定性几何美学问题映射为中等级别可修复审校缺陷记录。
    private func makeGeometryDefect(_ issue: String) -> VisualCritiqueDefect {
        VisualCritiqueDefect(
            widgetId: nil,
            severity: CoreConstants.visualDefectSeverityP1,
            category: LLMConstants.visualDefectCategoryGeometry,
            description: issue,
            suggestion: "保持左右四列轨道齐平、留出中央呼吸区并消除一格孤立裂缝"
        )
    }

    /// 在未启用多模态视觉评审时生成简洁清晰的中文确定性审校结论摘要。
    private func buildDeterministicSummary(
        geometry: LayoutAestheticReport,
        domDefects: [VisualCritiqueDefect]
    ) -> String {
        if !domDefects.isEmpty {
            return "检测到 \(domDefects.count) 项渲染硬缺陷，需自动精修后提交"
        }
        if geometry.passed {
            return "确定性五维美学评估通过（\(geometry.overallScore)/100）"
        }
        return geometry.issues.first ?? "几何布局美学评分偏低（\(geometry.overallScore)/100）"
    }
}

/// 封装多模态视觉审校接口解码后的强类型评分、摘要、缺陷与可选壁纸搭配评估结构。
private struct VisionCritiquePayload: Decodable {
    let overallScore: Int
    let passed: Bool
    let summary: String
    let defects: [VisualCritiqueDefect]
    let wallpaperHarmony: WallpaperHarmonyAssessment?
}

/// 封装成功执行的多模态视觉审校输出及其实际命中通道标识。
private struct VisionReviewOutcome {
    let output: VisionCritiquePayload
    let providerId: String
}
