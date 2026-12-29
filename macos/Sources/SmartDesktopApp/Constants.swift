// 定义 SmartDesktopApp 原生外壳窗口、热键、资源服务、外观采样与界面常量。
import CoreGraphics
import Foundation

/// macOS 原生应用外壳模块的统一常量集合。
public enum AppConstants {
    public static let desktopWindowLevelOffset: Int = 1 // 桌面画布位于系统桌面图标层之上的偏移量
    public static let defaultWindowWidth: CGFloat = 1440 // 缺少屏幕信息时的默认窗口宽度
    public static let defaultWindowHeight: CGFloat = 900 // 缺少屏幕信息时的默认窗口高度
    public static let defaultWidgetCornerRadius: CGFloat = 22 // 原生液态玻璃小组件底座默认连续圆角半径
    public static let hitRegionFallbackKeyPrefix: String = "region-" // 无显式标识热区复用玻璃视图的键前缀
    public static let glassTintAlphaLight: CGFloat = 0.10 // 亮色外观下原生液态玻璃模块微染透明度
    public static let glassTintAlphaDark: CGFloat = 0.14 // 暗色外观下原生液态玻璃模块微染透明度
    public static let hexColorPrefix: String = "#" // 六位十六进制色值前缀字符
    public static let hexDigitsCount: Int = 6 // 十六进制色值不含井号的十六进制位长度
    public static let hexRadix: Int = 16 // 十六进制色值解析基数
    public static let hexRedShift: UInt32 = 16 // 24 位 RGB 整数中红色通道的右移位数
    public static let hexGreenShift: UInt32 = 8 // 24 位 RGB 整数中绿色通道的右移位数
    public static let hexChannelMask: UInt32 = 0xFF // 24 位 RGB 整数中单通道提取掩码
    public static let hoverScaleHalfExpansion: CGFloat = 0.01 // 1.02 倍居中外扩的单边比例增量
    public static let hoverAnimationDuration: TimeInterval = 0.20 // 桌面小组件悬浮同频缩放动画时长秒数
    public static let hoverScaleAnimationKey: String = "sdHoverScale" // 玻璃底座悬浮缩放动画注册键名
    public static let transformAnimationKeyPath: String = "transform" // Core Animation 图层变换动画属性键路径
    public static let hoverEnterCurveC1X: Float = 0.22 // 悬浮放大缓动曲线控制点一横坐标
    public static let hoverEnterCurveC1Y: Float = 1.12 // 悬浮放大缓动曲线控制点一纵坐标
    public static let hoverEnterCurveC2X: Float = 0.36 // 悬浮放大缓动曲线控制点二横坐标
    public static let hoverEnterCurveC2Y: Float = 1.0 // 悬浮放大缓动曲线控制点二纵坐标
    public static let hoverExitCurveC1X: Float = 0.22 // 悬浮还原缓动曲线控制点一横坐标
    public static let hoverExitCurveC1Y: Float = 1.0 // 悬浮还原缓动曲线控制点一纵坐标
    public static let hoverExitCurveC2X: Float = 0.36 // 悬浮还原缓动曲线控制点二横坐标
    public static let hoverExitCurveC2Y: Float = 1.0 // 悬浮还原缓动曲线控制点二纵坐标
    public static let defaultHotKeyCode: UInt32 = 49 // 默认 HUD 热键对应的空格键虚拟键码
    public static let defaultHotKeyModifiers: UInt32 = 2048 // 默认 HUD 热键对应的 Option 修饰键标志
    public static let hotKeySignature: OSType = 0x5344_484B // Carbon 全局热键注册使用的四字节签名
    public static let hotKeyIdentifier: UInt32 = 1 // Carbon 全局 HUD 热键唯一数值标识
    public static let escapeKeyCode: UInt16 = 53 // 键盘 Escape 键对应的虚拟键码

    public static let canvasBundleSubdirectory: String = "canvas" // 应用包内嵌画布静态资源目录名
    public static let devCanvasDistRelativePath: String = "canvas/dist" // 开发态画布编译产物相对路径
    public static let maxAncestorSearchDepth: Int = 6 // 向上查找开发态画布目录的最大父级层数
    public static let defaultMimeType: String = "application/octet-stream" // 未知扩展名静态资源的默认 MIME
    public static let httpVersion: String = "HTTP/1.1" // 自定义 Scheme 响应头使用的协议版本
    public static let httpStatusOK: Int = 200 // 静态资源正常读取的 HTTP 状态码
    public static let httpStatusForbidden: Int = 403 // 拦截非法路径或越界访问的 HTTP 状态码
    public static let httpStatusNotFound: Int = 404 // 未命中目标静态资源时的 HTTP 状态码
    public static let schemeCacheControl: String = "no-cache" // 内嵌画布静态资源的缓存策略头
    public static let headerContentType: String = "Content-Type" // HTTP 响应内容类型头键名
    public static let headerContentLength: String = "Content-Length" // HTTP 响应内容长度头键名
    public static let headerCacheControl: String = "Cache-Control" // HTTP 响应缓存控制头键名
    public static let pathTraversalToken: String = ".." // 路径穿越检测拦截的上级目录段
    public static let backslashToken: String = "\\" // 路径安全检测拦截的反斜杠字符
    public static let nullCharacter: String = "\u{0000}" // 路径安全检测拦截的空字节字符
    public static let encodedUnsafePathTokens: [String] = ["%2e", "%5c", "%00"] // 路径安全检测拦截的百分号编码危险序列
    public static let mimeTypesByExtension: [String: String] = [
        "html": "text/html; charset=utf-8",
        "js": "application/javascript; charset=utf-8",
        "mjs": "application/javascript; charset=utf-8",
        "css": "text/css; charset=utf-8",
        "json": "application/json; charset=utf-8",
        "svg": "image/svg+xml",
        "png": "image/png",
        "jpg": "image/jpeg",
        "jpeg": "image/jpeg",
        "webp": "image/webp",
        "woff2": "font/woff2",
        "ico": "image/x-icon",
        "txt": "text/plain; charset=utf-8",
    ] // 内嵌画布静态资源扩展名到 MIME 类型映射表

    public static let appearanceThemeNotification: String = "AppleInterfaceThemeChangedNotification" // 系统外观切换通知名
    public static let wallpaperSampleSize: Int = 64 // 壁纸缩略图亮度采样的边长像素尺寸
    public static let maxDynamicWallpaperFrames: Int = 8 // 多帧动态壁纸亮度采样最多遍历的帧数上限
    public static let bytesPerPixelRGBA: Int = 4 // 采样画布每像素占用的 RGBA 字节数
    public static let bitsPerComponentRGBA: Int = 8 // 采样画布每颜色通道占用的位宽
    public static let rgbChannelMax: Double = 255.0 // 8 位颜色通道的最大浮点分母值
    public static let darkLuminanceThreshold: Double = 0.35 // 判定深色壁纸的 WCAG 相对亮度上限
    public static let lightLuminanceThreshold: Double = 0.65 // 判定浅色壁纸的 WCAG 相对亮度下限
    public static let neutralLuminanceMidpoint: Double = 0.50 // 中性亮度壁纸明暗二分阈值
    public static let vibrantSaturationThreshold: Double = 0.45 // 判定高彩度鲜艳壁纸的平均饱和度下限
    public static let sRGBLinearThreshold: Double = 0.03928 // sRGB 转线性光强的分段临界阈值
    public static let sRGBLinearDivisor: Double = 12.92 // sRGB 低亮度线性段除数系数
    public static let sRGBGammaOffset: Double = 0.055 // sRGB 伽马校正偏移量
    public static let sRGBGammaDivisor: Double = 1.055 // sRGB 伽马校正归一化分母
    public static let sRGBGammaExponent: Double = 2.4 // sRGB 伽马校正幂指数
    public static let wcagRedWeight: Double = 0.2126 // WCAG 相对亮度红色通道权重
    public static let wcagGreenWeight: Double = 0.7152 // WCAG 相对亮度绿色通道权重
    public static let wcagBlueWeight: Double = 0.0722 // WCAG 相对亮度蓝色通道权重
    public static let fallbackDarkLuminance: Double = 0.20 // 壁纸不可读时暗色外观回退亮度
    public static let fallbackLightLuminance: Double = 0.80 // 壁纸不可读时亮色外观回退亮度
    public static let hexColorFormat: String = "#%02X%02X%02X" // 强调色 6 位十六进制格式化模板
    public static let luminanceRoundingFactor: Double = 1000.0 // 壁纸亮度保留三位小数的舍入系数

    public static let webViewDrawsBackgroundKey: String = "drawsBackground" // 控制 WKWebView 透明底板的键值名
    public static let jsLineSeparator: String = "\u{2028}" // 需在注入脚本中转义的行分隔符
    public static let jsParagraphSeparator: String = "\u{2029}" // 需在注入脚本中转义的段落分隔符
    public static let jsEscapedLineSeparator: String = "\\u2028" // 行分隔符对应的安全脚本转义序列
    public static let jsEscapedParagraphSeparator: String = "\\u2029" // 段落分隔符对应的安全脚本转义序列
    public static let allowedDevSchemes: Set<String> = ["http", "https"] // 开发调试地址允许加载的协议集合

    public static let statusBarSymbolActive: String = "sparkles.rectangle.stack" // 菜单栏正常运行态图标名称
    public static let statusBarSymbolPaused: String = "pause.circle" // 菜单栏暂停感知态图标名称
    public static let statusBarAccessibilityTitle: String = "SmartDesktop" // 菜单栏状态项无障碍标题
    public static let menuTitleEnterHUDFormat: String = "呼出 HUD（%@）" // 菜单栏呼出 HUD 按钮带热键文案格式
    public static let menuTitleEnterHUD: String = "呼出 HUD（⌥Space）" // 菜单栏呼出 HUD 按钮默认标题
    public static let menuTitleExitHUD: String = "关闭 HUD（Esc）" // 菜单栏关闭 HUD 按钮标题
    public static let menuTitleHideCanvas: String = "隐藏桌面画布" // 菜单栏隐藏画布按钮标题
    public static let menuTitleShowCanvas: String = "显示桌面画布" // 菜单栏显示画布按钮标题
    public static let menuTitlePauseSensing: String = "暂停自动感知" // 菜单栏暂停感知按钮标题
    public static let menuTitleResumeSensing: String = "恢复自动感知" // 菜单栏恢复感知按钮标题
    public static let menuTitleOpenSettings: String = "设置…" // 菜单栏打开设置窗口按钮标题
    public static let menuTitleQuit: String = "退出 SmartDesktop" // 菜单栏退出应用按钮标题
    public static let menuKeyEquivalentSettings: String = "," // 打开设置菜单项快捷键字符
    public static let menuKeyEquivalentQuit: String = "q" // 退出应用菜单项快捷键字符

    public static let settingsWindowTitle: String = "SmartDesktop 设置" // 原生设置窗口标题栏文本
    public static let settingsWindowWidth: CGFloat = 540 // 原生设置窗口默认宽度
    public static let settingsWindowHeight: CGFloat = 600 // 原生设置窗口默认高度
    public static let settingsContentPadding: CGFloat = 20 // 设置视图外层容器内边距
    public static let settingsSectionSpacing: CGFloat = 14 // 设置视图区块间纵向间距
    public static let settingsRowSpacing: CGFloat = 8 // 设置视图卡片内部行间距
    public static let settingsCardCornerRadius: CGFloat = 16 // 设置视图玻璃卡片圆角半径
    public static let settingsCardPadding: CGFloat = 14 // 设置视图玻璃卡片内边距
    public static let settingsAccentSwatchSize: CGFloat = 14 // 设置视图强调色圆点尺寸
    public static let settingsAccentSwatchSpacing: CGFloat = 6 // 设置视图强调色圆点与色值文本间距
    public static let settingsHeaderSubtitle: String = "本地感知工作区、编辑器、快捷键与 Apple Liquid Glass 状态" // 设置页副标题文案
    public static let settingsSectionWorkspace: String = "工作区项目目录" // 工作区目录管理分区标题
    public static let settingsSectionEditor: String = "默认代码编辑器" // 默认编辑器选择分区标题
    public static let settingsSectionCollectors: String = "本地感知采集器" // 感知采集器开关分区标题
    public static let settingsSectionHotKey: String = "全局 HUD 快捷键" // 全局快捷键分区标题
    public static let settingsSectionStatus: String = "系统视觉与运行状态" // 系统状态摘要分区标题
    public static let settingsWorkspaceAddButton: String = "添加目录" // 添加工作区目录按钮标题
    public static let settingsWorkspacePanelMessage: String = "选择包含本地 Git 代码仓库的工作区目录" // 目录选择弹窗提示语
    public static let settingsWorkspacePanelPrompt: String = "授权目录" // 目录选择弹窗确认按钮文案
    public static let settingsWorkspaceEmptyHint: String = "尚未添加工作区目录，点击右上角「添加目录」开启项目实时感知。" // 空工作区提示文本
    public static let settingsWorkspaceRemoveSymbol: String = "minus.circle.fill" // 移除单条工作区目录图标名
    public static let settingsEditorAutoTag: String = "" // 自动探测编辑器选择器绑定空值标记
    public static let settingsEditorOptions: [(id: String, label: String)] = [
        ("", "自动探测"),
        ("vscode", "Visual Studio Code"),
        ("cursor", "Cursor"),
        ("xcode", "Xcode"),
        ("zed", "Zed"),
        ("windsurf", "Windsurf"),
    ] // 默认代码编辑器下拉选择器选项列表
    public static let settingsToggleProjectGit: String = "项目与 Git 状态" // 项目采集器开关标题
    public static let settingsToggleDevPorts: String = "本地端口雷达" // 端口采集器开关标题
    public static let settingsToggleInbox: String = "下载与截图浮岛" // 收件箱采集器开关标题
    public static let settingsToggleActiveApp: String = "活跃应用感知" // 活跃应用采集器开关标题
    public static let settingsToggleITerm2: String = "iTerm2 会话徽章（可选，需要自动化权限）" // iTerm2 采集器开关标题
    public static let settingsLabelWindowMode: String = "窗口模式" // 设置页窗口模式字段标签
    public static let settingsLabelAppearance: String = "系统外观" // 设置页系统外观字段标签
    public static let settingsLabelAccentColor: String = "系统强调色" // 设置页系统强调色字段标签
    public static let settingsLabelWallpaper: String = "壁纸感知" // 设置页壁纸感知字段标签
    public static let settingsLabelAccessibility: String = "无障碍降级" // 设置页无障碍降级字段标签
    public static let settingsLabelHotKey: String = "HUD 快捷键" // 设置页快捷键字段标签
    public static let settingsLabelSensing: String = "自动感知" // 设置页自动感知状态字段标签
    public static let settingsValueSensingPaused: String = "已暂停" // 设置页感知暂停状态文案
    public static let settingsValueSensingReady: String = "运行中" // 设置页感知运行状态文案
    public static let settingsLuminanceFormat: String = "%.3f" // 设置页壁纸亮度展示数值格式
    public static let settingsTransparencyReduced: String = "降透=开" // 设置页降低透明度开启标识
    public static let settingsTransparencyNormal: String = "降透=关" // 设置页降低透明度关闭标识
    public static let settingsMotionReduced: String = "减动=开" // 设置页减弱动效开启标识
    public static let settingsMotionNormal: String = "减动=关" // 设置页减弱动效关闭标识
}
