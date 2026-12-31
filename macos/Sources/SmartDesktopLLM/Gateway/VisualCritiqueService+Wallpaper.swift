// 扩展 VisualCritiqueService 实现整桌壁纸搭配评审提示词、Schema 选择与单边界规范化。
import Foundation
import SmartDesktopCore

/// 为 VisualCritiqueService 扩展整桌真实壁纸搭配评审所需的提示词、Schema 与单边界清洗能力。
extension VisualCritiqueService {
    /// 按整桌或聚焦单组件审校模式返回对应的多模态系统提示词模板。
    static func visionSystemPrompt(forFocusWidgetId focusWidgetId: String?) -> String {
        focusWidgetId == nil
            ? LLMConstants.visualCritiqueDesktopSystemPrompt
            : LLMConstants.visualCritiqueSingleWidgetSystemPrompt
    }

    /// 按整桌或聚焦单组件审校模式返回对应的多模态结构化输出 JSON Schema。
    static func visionJSONSchema(forFocusWidgetId focusWidgetId: String?) -> String {
        focusWidgetId == nil
            ? LLMConstants.visualCritiqueDesktopJSONSchema
            : LLMConstants.visualCritiqueJSONSchema
    }

    /// 为整桌可视化评审拼装包含强调色与实景桌面壁纸搭配评估要求的上下文引导行。
    static func wallpaperThemeContextLine(for theme: ThemeState) -> String {
        "Theme context: accentColor=\(theme.accentColor). "
            + "Assess whether the visible real desktop wallpaper harmonizes with the translucent Liquid Glass "
            + "widgets alongside the macOS menu bar and Dock."
    }

    /// 在单一信任边界将多模态壁纸搭配评估分钳制至 0...100 并截断清洗原因与推荐生图提示词。
    public static func normalizeWallpaperHarmony(
        _ raw: WallpaperHarmonyAssessment?
    ) -> WallpaperHarmonyAssessment? {
        guard let raw else {
            return nil
        }
        let clampedScore = max(0, min(CoreConstants.aestheticMaxTotalScore, raw.score))
        let trimmedReason = raw.reason?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let safeReason = trimmedReason.isEmpty
            ? nil
            : String(trimmedReason.prefix(CoreConstants.wallpaperMaxReasonLength))
        let trimmedPrompt = raw.recommendedPrompt?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let safePrompt = trimmedPrompt.isEmpty
            ? nil
            : String(trimmedPrompt.prefix(CoreConstants.wallpaperMaxPromptLength))
        return WallpaperHarmonyAssessment(
            score: clampedScore,
            mismatch: raw.mismatch,
            reason: safeReason,
            recommendedPrompt: safePrompt
        )
    }
}
