// 扩展 VisualCritiqueService 提供单组件质量准入门禁判定、缺陷识别、择优比较与精修反馈格式化能力。
import Foundation
import SmartDesktopCore

/// 为 VisualCritiqueService 扩展单组件严格质量门禁、缺陷查询与多模态精修反馈拼装能力。
public extension VisualCritiqueService {
    /// 判断单组件审校报告是否满足无 P0 缺陷且综合评分不低于严格准入底线的落盘门禁。
    static func meetsWidgetAcceptanceGate(_ report: VisualCritiqueReport) -> Bool {
        !hasAnyP0Defect(in: report) && report.overallScore >= CoreConstants.widgetQualityMinAcceptScore
    }

    /// 判断审校报告中是否存在任意 DOM 或多模态视觉 P0 级硬缺陷。
    static func hasAnyP0Defect(in report: VisualCritiqueReport) -> Bool {
        report.defects.contains { $0.severity.uppercased() == CoreConstants.visualDefectSeverityP0 }
    }

    /// 判断审校报告中是否包含内容溢出裁切类 DOM 视觉缺陷。
    static func hasOverflowDefect(in report: VisualCritiqueReport) -> Bool {
        report.defects.contains { $0.category == DOMVisualIssueKind.overflowClipping.rawValue }
    }

    /// 判断审校报告中是否包含越界、重叠、裁切或空白等 P0 级 DOM 硬缺陷。
    static func hasDOMHardDefect(in report: VisualCritiqueReport) -> Bool {
        report.defects.contains { defect in
            defect.severity.uppercased() == CoreConstants.visualDefectSeverityP0
                && DOMVisualIssueKind(rawValue: defect.category) != nil
        }
    }

    /// 按达标通过、满足准入底线、零 P0 缺陷及更高总分的严格优先级比较两份单组件审校报告。
    static func isBetterWidgetReport(
        _ candidate: VisualCritiqueReport,
        than incumbent: VisualCritiqueReport
    ) -> Bool {
        if candidate.passed != incumbent.passed {
            return candidate.passed
        }
        let candidateAccepted = meetsWidgetAcceptanceGate(candidate)
        let incumbentAccepted = meetsWidgetAcceptanceGate(incumbent)
        if candidateAccepted != incumbentAccepted {
            return candidateAccepted
        }
        let candidateHasP0 = hasAnyP0Defect(in: candidate)
        let incumbentHasP0 = hasAnyP0Defect(in: incumbent)
        if candidateHasP0 != incumbentHasP0 {
            return !candidateHasP0
        }
        return candidate.overallScore > incumbent.overallScore
    }

    /// 将审校报告中的评分、达标阈值、网格尺寸、晋升提示与逐条缺陷修复指引整理为精修反馈文本。
    static func formatFeedback(
        for report: VisualCritiqueReport,
        targetGrid: GridRect? = nil,
        promotedSizeHint: SizeHint? = nil
    ) -> String {
        let header = "Visual score: \(report.overallScore)/100 "
            + "(geometry: \(report.geometryScore)/100, passed: \(report.passed))"
        let targetLine = "Target score: >= \(CoreConstants.widgetQualityPassThreshold)/100 "
            + "(minimum acceptance gate: \(CoreConstants.widgetQualityMinAcceptScore)/100, zero P0 defects)"
        var lines = [header, targetLine, "Summary: \(report.summary)"]
        if let targetGrid {
            lines.append(formatTargetGridLine(targetGrid))
        }
        if let promotedSizeHint {
            let dims = LayoutSolver.dimensions(for: promotedSizeHint)
            lines.append(
                "Size promotion allowed for final round: previous rounds still had overflow_clipping. "
                    + "Upgrade sizeHint to \"\(promotedSizeHint.rawValue)\" (\(dims.w)x\(dims.h)) and wrap root "
                    + "content cleanly in .sd-widget-root (with .sd-scroll for lists) to eliminate all overflow."
            )
        }
        if let pngData = report.capturedPNGData, !pngData.isEmpty {
            lines.append(
                "Attached PNG is the actual rendered screenshot of your previous output. Inspect it directly "
                    + "and fix EVERY visual, contrast, spacing, clipping, and overflow defect below."
            )
        }
        if !report.defects.isEmpty {
            lines.append("Defects to fix (resolve all P0 blockers first, then every P1/P2 item):")
            for defect in report.defects {
                let target = defect.widgetId.map { "[\($0)] " } ?? ""
                lines.append(
                    "- [\(defect.severity)] \(target)(\(defect.category)) \(defect.description) -> \(defect.suggestion)"
                )
            }
        }
        return lines.joined(separator: "\n")
    }

    /// 构造外部任务协作取消时供非抛错调用方安全收口的未通过视觉审校报告。
    static func makeCancelledReport(round: Int) -> VisualCritiqueReport {
        VisualCritiqueReport(
            overallScore: 0,
            geometryScore: 0,
            visionScore: nil,
            passed: false,
            summary: LLMConstants.visualCritiqueCancelledSummary,
            defects: [],
            rounds: max(1, round),
            providerUsed: LLMConstants.visualProviderDeterministic,
            wallpaperHarmony: nil,
            capturedPNGData: nil
        )
    }

    /// 格式化精修目标网格尺寸行，对非标准自定义尺寸显式提示保留 preferredSize 以防缩回默认档位。
    private static func formatTargetGridLine(_ targetGrid: GridRect) -> String {
        let defaultDims = LayoutSolver.dimensions(for: LayoutSolver.inferredSizeHint(for: targetGrid))
        guard targetGrid.w != defaultDims.w || targetGrid.h != defaultDims.h else {
            return "Target grid size: \(targetGrid.w)x\(targetGrid.h)"
        }
        return "Target grid size: \(targetGrid.w)x\(targetGrid.h) "
            + "(custom size — keep \"preferredSize\": {\"w\": \(targetGrid.w), \"h\": \(targetGrid.h)} "
            + "if preserving custom dimensions)"
    }
}
