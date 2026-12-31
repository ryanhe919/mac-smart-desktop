// 扩展 CoreTestConstants 定义组件外观校验、SQLite 持久化与资产引用汇总测试常量。
import Foundation

/// 扩展核心测试常量以收口 Stage 3 组件外观正负例与持久化测试夹具。
extension CoreTestConstants {
    static let expectedWidgetStylePresetCount: Int = 7 // ADR-0011 约定的组件视觉预设枚举总数
    static let appearanceActiveAssetRef: String = "a1b2c3d4e5f60708_b22.webp" // 活跃组件引用的合法背景图资产名
    static let appearanceArchivedAssetRef: String = "b2c3d4e5f6070819_b16.webp" // 归档组件引用的合法背景图资产名
    static let appearanceDefaultAssetRef: String = "c3d4e5f60708192a_b20.webp" // 默认外观偏好引用的合法背景图资产名
    static let appearanceDominantHex: String = "#1D3557" // 合法六位主色十六进制样本
    static let appearanceAccentHex: String = "#0A84FF" // 合法六位强调色覆盖十六进制样本
    static let appearanceSolidHex: String = "#121826" // 合法六位实色背景十六进制样本
    static let appearanceInvalidHex: String = "#12345" // 不足六位的非法十六进制色值样本
    static let appearanceMeshColorsValid: [String] = ["#1D4ED8", "#7C3AED", "#06B6D4"] // 合法三色极光网格色团
    static let appearanceMeshColorsTooFew: [String] = ["#1D4ED8"] // 少于两色的非法极光网格色团
    static let appearanceMeshColorsTooMany: [String] = ["#1D4ED8", "#7C3AED", "#06B6D4", "#F59E0B"] // 超过三色的非法极光网格色团
    static let appearanceValidBlurPx: Double = 22.0 // 合法高斯模糊半径像素样本
    static let appearanceBlurOverMaxPx: Double = 41.0 // 超出 40px 上界的非法模糊半径样本
    static let appearanceBlurNegativePx: Double = -1.0 // 小于 0px 下界的非法模糊半径样本
    static let appearanceValidOpacity: Double = 0.68 // 合法背景图不透明度样本
    static let appearanceOpacityTooLow: Double = 0.24 // 低于 0.25 下界的非法不透明度样本
    static let appearanceOpacityOverMax: Double = 1.05 // 高于 1.0 上界的非法不透明度样本
    static let appearanceValidScrimFloor: Double = 0.28 // 合法护盾最小不透明度样本
    static let appearanceScrimFloorTooLow: Double = 0.19 // 低于 0.20 下界的非法护盾不透明度样本
    static let appearanceScrimFloorOverMax: Double = 0.86 // 高于 0.85 上界的非法护盾不透明度样本
    static let appearanceValidVignette: Double = 0.65 // 合法背景渐晕强度样本
    static let appearanceValidAvgLuminance: Double = 0.24 // 合法平均亮度光学元数据样本
    static let appearanceValidP90Luminance: Double = 0.42 // 合法九十分位高光亮度光学元数据样本
    static let appearanceValidSurfaceOpacity: Double = 1.15 // 合法表面不透明度乘子样本
    static let appearanceSurfaceOpacityTooLow: Double = 0.55 // 低于 0.6 下界的非法表面不透明度乘子样本
    static let appearanceSurfaceOpacityOverMax: Double = 1.45 // 高于 1.4 上界的非法表面不透明度乘子样本
    static let appearanceFocalValidX: Double = 35.0 // 合法焦点水平百分比坐标样本
    static let appearanceFocalValidY: Double = 65.0 // 合法焦点垂直百分比坐标样本
    static let appearanceFocalInvalidCoord: Double = 105.0 // 超出 100 上界的非法焦点坐标样本
    static let appearancePromptValid: String = "Soft midnight rain bokeh glow" // 合法 AI 氛围背景图提示词样本
    static let appearanceMissingWidgetId: String = "w-non-existent-appearance" // 不存在的组件标识负例
    static let appearanceRepoWidgetId: String = "w-appearance-repo-01" // 仓储持久化往返测试组件标识
    static let appearanceRepoWidgetTitle: String = "外观持久化测试卡片" // 仓储持久化往返测试组件标题
    static let appearanceFixedTimestampMs: Int64 = 1_798_800_000_000 // 外观持久化测试固定毫秒时间戳
    static let appearanceUTCTimeZoneId: String = "UTC" // 外观状态服务测试使用的固定 UTC 时区标识
}
