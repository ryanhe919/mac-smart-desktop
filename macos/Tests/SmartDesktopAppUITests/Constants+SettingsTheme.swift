// 扩展 AppUITestConstants 定义 OhMyMac 主题色板契约、WCAG 对比度门禁与引导渲染回归常量。
import CoreGraphics
import Foundation

/// 扩展原生外壳测试常量以收口 OhMyMacTheme 色板校验、WCAG 亮度计算与双环境渲染测试参数。
extension AppUITestConstants {
    static let ohMyMacExpectedPanel: (light: UInt32, dark: UInt32) = (0xFCFCFD, 0x1B1D22) // 预期主窗口底板浅深色值对
    static let ohMyMacExpectedPaper: (light: UInt32, dark: UInt32) = (0xFFFFFF, 0x25282E) // 预期卡片实面纸底浅深色值对
    static let ohMyMacExpectedSoft: (light: UInt32, dark: UInt32) = (0xF3F5F8, 0x23262D) // 预期柔和次级底面浅深色值对
    static let ohMyMacExpectedField: (light: UInt32, dark: UInt32) = (0xEDF0F4, 0x30333A) // 预期输入框与轨道浅深色值对
    static let ohMyMacExpectedSelection: (light: UInt32, dark: UInt32) = (0xE2EFFF, 0x1C426D) // 预期内容选中柔底浅深色值对
    static let ohMyMacExpectedSidebar: (light: UInt32, dark: UInt32) = (0xE9F1FB, 0x272C3A) // 预期浮空天冰侧边栏浅深色值对
    static let ohMyMacExpectedSidebarSel: (light: UInt32, dark: UInt32) = (0xC3DDFF, 0x2362A5) // 预期侧边栏选中回退底浅深色值对
    static let ohMyMacExpectedSidebarLabel: (light: UInt32, dark: UInt32) = (0x004EA9, 0xB4DAFF) // 预期侧边栏选中字浅深色值对
    static let ohMyMacExpectedInk: (light: UInt32, dark: UInt32) = (0x171A21, 0xF1F4FA) // 预期主正文墨色浅深色值对
    static let ohMyMacExpectedDetail: (light: UInt32, dark: UInt32) = (0x4C5667, 0xC0C8D6) // 预期次要说明文字浅深色值对
    static let ohMyMacExpectedAccentBlue: (light: UInt32, dark: UInt32) = (0x005BC6, 0x80BEFF) // 预期品牌强调蓝浅深色值对
    static let ohMyMacExpectedPrimaryBtn: (light: UInt32, dark: UInt32) = (0x0064D9, 0x0066DE) // 预期蓝宝石主按钮浅深色值对
    static let ohMyMacExpectedPrimaryBtnRT: (light: UInt32, dark: UInt32) = (0x0052B4, 0x0066DE) // 预期降透明高对比主按钮浅深色值对
    static let ohMyMacExpectedDestructiveBtn: (light: UInt32, dark: UInt32) = (0xBE2D32, 0xBE2D32) // 预期危险操作主按钮色值对
    static let ohMyMacExpectedSafeEmerald: (light: UInt32, dark: UInt32) = (0x087344, 0x6DE6AC) // 预期安全翡翠绿浅深色值对
    static let ohMyMacExpectedBrewAmber: (light: UInt32, dark: UInt32) = (0x935000, 0xFFC477) // 预期警示琥珀金浅深色值对
    static let ohMyMacExpectedDangerCoral: (light: UInt32, dark: UInt32) = (0xBD2829, 0xFF938B) // 预期异常珊瑚红浅深色值对
    static let ohMyMacExpectedStoreIndigo: (light: UInt32, dark: UInt32) = (0x525BCA, 0xAEB1FF) // 预期工程靛蓝浅深色值对
    static let ohMyMacExpectedCaskViolet: (light: UInt32, dark: UInt32) = (0x7541BC, 0xCBACFF) // 预期扩展紫罗兰浅深色值对
    static let ohMyMacExpectedLine: (light: UInt32, dark: UInt32) = (0x24314B, 0xE4EEFF) // 预期细分割线基色浅深色值对
    static let ohMyMacExpectedEdge: (light: UInt32, dark: UInt32) = (0x222F4E, 0xF2F7FF) // 预期外框描边基色浅深色值对
    static let ohMyMacExpectedVeil: (light: UInt32, dark: UInt32) = (0x171E2A, 0x000000) // 预期暗幕基色浅深色值对
    static let ohMyMacExpectedLineOpacity: Double = 0.105 // 预期细分割线透明度系数
    static let ohMyMacExpectedEdgeOpacity: Double = 0.13 // 预期外框描边透明度系数
    static let ohMyMacWhiteHex: UInt32 = 0xFFFFFF // 按钮白字十六进制常量
    static let wcagAAMinContrastRatio: Double = 4.5 // WCAG AA 正文最低可读性对比度门禁阈值
    static let wcagHighContrastRatio: Double = 6.0 // 高对比主正文及降透明主按钮门禁阈值
    static let wcagLuminanceOffset: Double = 0.05 // WCAG 对比度分子分母统一偏移常数
    static let wcagSrgbThreshold: Double = 0.03928 // sRGB 通道线性化分段阈值
    static let wcagSrgbLinearDivisor: Double = 12.92 // sRGB 低亮度段线性除数
    static let wcagSrgbGammaOffset: Double = 0.055 // sRGB 伽马校正偏移量
    static let wcagSrgbGammaDivisor: Double = 1.055 // sRGB 伽马校正除数
    static let wcagSrgbGammaExponent: Double = 2.4 // sRGB 伽马指数
    static let wcagRedWeight: Double = 0.2126 // WCAG 相对亮度红色通道权重
    static let wcagGreenWeight: Double = 0.7152 // WCAG 相对亮度绿色通道权重
    static let wcagBlueWeight: Double = 0.0722 // WCAG 相对亮度蓝色通道权重
    static let srgbChannelTolerance: Int = 1 // NSColor 往返 sRGB 采样允许的最大单通道舍入偏差
    static let onboardingStepExpectedCount: Int = 3 // 首次启动引导向导预期步骤总数
    static let settingsThemeAccentHexLight: String = "#005BC6" // 亮色渲染测试注入的 OhMyMac 强调色值
    static let settingsThemeAccentHexDark: String = "#80BEFF" // 暗色渲染测试注入的 OhMyMac 强调色值
    static let settingsThemeLightLuminance: Double = 0.82 // 亮色渲染测试壁纸相对亮度样本
    static let settingsThemeDarkLuminance: Double = 0.18 // 暗色渲染测试壁纸相对亮度样本
    static let opacityTolerance: Double = 0.0001 // 浮点透明度断言允许的误差范围
}
