// 扩展 SmartDesktopCore 核心常量集合以收口组件级外观预设、背景图边界与受控资产通道常量。
import Foundation

/// 扩展 CoreConstants 统一管理组件外观契约上下界、资产命名正则与受控存储常量。
public extension CoreConstants {
    static let customAssetsSchemeHost: String = "assets" // 受控组件背景图资产使用的自定义 Scheme 主机名
    static let widgetAssetsDirectoryName: String = "WidgetAssets" // 应用支持目录下存储预模糊背景图资产的子目录名
    static let widgetAssetIdRegexPattern: String =
        "^[a-z0-9_-]{8,64}\\.(png|jpg|jpeg|webp)$" // 受控组件背景图单段安全文件名校验正则
    static let widgetAssetMaxRefLength: Int = 256 // 组件背景图资产引用字符串允许的最大字符长度
    static let widgetAssetMaxPromptLength: Int = 400 // 组件背景图 AI 生图提示词允许的最大字符长度
    static let widgetAssetMinBytes: Int = 64 // 组件背景图字节魔数校验允许的最小文件字节数
    static let widgetAssetMaxBytes: Int = 25_165_824 // 组件背景图字节校验允许的最大体积上限（24MB）
    static let widgetAssetInlineMaxBase64Length: Int = 14_000_000 // 拖图直传 Base64 文本允许的最大字符长度
    static let widgetAssetInlineMinBytes: Int = 1_024 // 拖图直传图片解码字节允许的最小体积下限（1KB）
    static let widgetAssetInlineMaxBytes: Int = 10_485_760 // 拖图直传图片解码字节允许的最大体积上限（10MB）
    static let widgetAssetMaxFileNameLength: Int = 256 // 拖图直传可选原始文件名允许的最大字符长度
    static let widgetBackdropDefaultBlurRadiusPx: Double = 22.0 // 组件背景图预烘焙默认高斯模糊半径像素
    static let widgetBackdropMinBlurRadiusPx: Double = 0.0 // 组件背景图模糊半径允许的最小值像素
    static let widgetBackdropMaxBlurRadiusPx: Double = 40.0 // 组件背景图模糊半径允许的最大值像素
    static let widgetBackdropDefaultOpacity: Double = 0.68 // 组件背景图图层默认不透明度
    static let widgetBackdropMinOpacity: Double = 0.25 // 组件背景图图层不透明度允许的最小下界
    static let widgetBackdropMaxOpacity: Double = 1.0 // 组件背景图图层不透明度允许的最大上界
    static let widgetBackdropDefaultVignette: Double = 0.65 // 组件背景图方向渐晕默认强度
    static let widgetBackdropMinVignette: Double = 0.0 // 组件背景图方向渐晕强度的最小下界
    static let widgetBackdropMaxVignette: Double = 1.0 // 组件背景图方向渐晕强度的最大上界
    static let widgetBackdropMinScrimOpacityFloor: Double = 0.20 // 护盾遮罩不透明度的 WCAG 硬性最低下限
    static let widgetBackdropMaxScrimOpacityFloor: Double = 0.85 // 护盾遮罩不透明度下限允许的最大上界
    static let widgetBackdropMinFocalPoint: Double = 0.0 // 背景图焦点百分比坐标的最小下界
    static let widgetBackdropMaxFocalPoint: Double = 100.0 // 背景图焦点百分比坐标的最大上界
    static let widgetBackdropDefaultFocalPoint: Double = 50.0 // 背景图焦点百分比默认居中坐标
    static let widgetBackdropMinMeshColors: Int = 2 // 极光柔光网背景色团数组允许的最少颜色数
    static let widgetBackdropMaxMeshColors: Int = 3 // 极光柔光网背景色团数组允许的最多颜色数
    static let widgetBackdropMinMeshAngleDeg: Double = 0.0 // 极光柔光网渐变角度的最小下界度数
    static let widgetBackdropMaxMeshAngleDeg: Double = 360.0 // 极光柔光网渐变角度的最大上界度数
    static let widgetBackdropMinLuminance: Double = 0.0 // 背景图光学亮度指标的归一化最小下界
    static let widgetBackdropMaxLuminance: Double = 1.0 // 背景图光学亮度指标的归一化最大上界
    static let widgetAppearanceMinSurfaceOpacity: Double = 0.6 // 组件表面不透明度乘子的最小下界
    static let widgetAppearanceMaxSurfaceOpacity: Double = 1.4 // 组件表面不透明度乘子的最大上界
}
