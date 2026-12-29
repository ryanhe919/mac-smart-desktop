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
    public static let promptBarHitRegionId: String = "sd-prompt-bar" // 智能需求输入条上报的稳定热区标识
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
    public static let settingsToggleChrome: String = "Chrome 标签关联（可选，需自动化权限，自动过滤隐私域名）" // Chrome 采集器开关标题
    public static let settingsReopenOnboardingButton: String = "重新打开引导向导" // 设置页重新展示首次启动向导按钮标题
    public static let settingsCardFallbackStrokeOpacity: Double = 0.16 // 旧版系统玻璃卡片镜面描边透明度
    public static let settingsCardFallbackStrokeWidth: CGFloat = 0.75 // 旧版系统玻璃卡片镜面描边线宽像素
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
    public static let settingsTabGeneral: String = "通用与感知" // 原生设置面板通用与本地感知分页标题
    public static let settingsTabAI: String = "AI 模型" // 原生设置面板 AI 模型与通道配置分页标题
    public static let settingsTabDiagnostics: String = "诊断" // 原生设置面板开发者诊断分页标题
    public static let settingsAISectionRoute: String = "智能路由模式" // AI 设置页路由策略分区标题
    public static let settingsAISectionCLI: String = "本机订阅 CLI（零 API 费）" // AI 设置页订阅 CLI 分区标题
    public static let settingsAISectionLocal: String = "本地离线模型" // AI 设置页本地模型分区标题
    public static let settingsAISectionCloud: String = "Google AI Studio（Keychain 隔离）" // AI 设置页云端 API 分区标题
    public static let settingsAISectionHealth: String = "通道连通性状态" // AI 设置页连通性检测分区标题
    public static let settingsAIRouteModeLabel: String = "路由模式" // AI 路由模式选择器标签
    public static let settingsAIRouteHybrid: String = "混合智能（推荐）" // 混合路由模式展示名称
    public static let settingsAIRouteCLIOnly: String = "仅订阅 CLI" // 仅订阅 CLI 模式展示名称
    public static let settingsAIRouteLocalOnly: String = "仅本地模型" // 仅本地模型模式展示名称
    public static let settingsAIRouteCloudOnly: String = "仅云端 API" // 仅云端 API 模式展示名称
    public static let settingsAIPrimaryCLILabel: String = "首选 CLI" // 首选订阅 CLI 选择器标签
    public static let settingsAICLIAntigravity: String = "Antigravity (agy)" // Antigravity CLI 选项展示名称
    public static let settingsAICLICodex: String = "Codex (codex)" // Codex CLI 选项展示名称
    public static let settingsAIDetectedPrefix: String = "已探测：" // CLI 自动探测成功路径前缀文案
    public static let settingsAIDetectedMissing: String = "未自动检测到（可手动填写绝对路径）" // CLI 未探测到时的提示文案
    public static let settingsAICustomPathPlaceholder: String = "自定义路径（留空自动探测）" // CLI 自定义绝对路径输入占位文案
    public static let settingsAIOptionalModelPlaceholder: String = "模型名（留空使用 CLI 默认）" // CLI 可选模型覆盖输入占位文案
    public static let settingsAILocalProtocolLabel: String = "接口协议" // 本地模型协议选择器标签
    public static let settingsAILocalOllama: String = "Ollama" // Ollama 协议展示名称
    public static let settingsAILocalOpenAI: String = "OpenAI 兼容" // OpenAI 兼容协议展示名称
    public static let settingsAILocalBaseURLLabel: String = "服务地址" // 本地模型基础地址标签
    public static let settingsAILocalModelLabel: String = "模型名称" // 本地模型名称标签
    public static let settingsAIFetchModelsButton: String = "拉取模型" // 拉取本地已安装模型列表按钮标题
    public static let settingsAIFetchingModelsButton: String = "拉取中…" // 正在拉取本地模型列表时的按钮文案
    public static let settingsAIKeychainStatusSaved: String = "已安全存入 Keychain" // 已配置 Gemini 密钥状态文案
    public static let settingsAIKeychainStatusEmpty: String = "未配置 API Key" // 未配置 Gemini 密钥状态文案
    public static let settingsAIAPIKeyPlaceholder: String = "输入新 Google AI Studio API Key" // Keychain 密钥输入占位文案
    public static let settingsAISaveKeyButton: String = "保存密钥" // 保存密钥至 Keychain 按钮标题
    public static let settingsAIClearKeyButton: String = "清除" // 清除 Keychain 密钥按钮标题
    public static let settingsAIGeminiFastLabel: String = "Flash 模型" // Gemini 轻量模型输入标签
    public static let settingsAIGeminiProLabel: String = "Pro 模型" // Gemini 高质量模型输入标签
    public static let settingsAITestConnectionsButton: String = "测试连接" // 测试全部 AI 通道连通性按钮标题
    public static let settingsAITestingConnectionsButton: String = "检测中…" // 正在测试全部 AI 通道时的按钮文案
    public static let settingsAIHealthHint: String = "点击「测试连接」实时检测本机 CLI、本地服务与云端 API 就绪状态。" // 尚未运行检测时的提示文案
    public static let settingsAIHealthDotSize: CGFloat = 8 // 通道健康状态指示圆点像素直径
    public static let settingsAIFieldLabelWidth: CGFloat = 76 // AI 设置表单左侧标签固定对齐宽度
    public static let settingsAIKeySavedNotice: String = "API Key 已加密存入 macOS Keychain。" // 保存密钥成功反馈文案
    public static let settingsAIKeyClearedNotice: String = "已从 macOS Keychain 移除 API Key。" // 清除密钥成功反馈文案
    public static let settingsAILocalModelsLoadedFormat: String = "已发现 %d 个本地模型。" // 成功拉取本地模型列表反馈格式
    public static let settingsAILocalModelsEmptyNotice: String = "本地服务在线，但未返回已安装模型。" // 本地模型列表为空提示文案
    public static let settingsAIBadgeCornerRadius: CGFloat = 9999 // AI 设置页胶囊徽标圆角半径
    public static let settingsAIBadgeHorizontalPadding: CGFloat = 8 // AI 设置页胶囊徽标水平内边距
    public static let settingsAIBadgeVerticalPadding: CGFloat = 3 // AI 设置页胶囊徽标垂直内边距
    public static let settingsAISmallSpacing: CGFloat = 6 // AI 设置页紧凑控件横向间距
    public static let bridgeLLMUnavailableMessage: String = "AI 小组件生成服务尚未就绪，请在设置中配置模型通道。" // 未注入生成服务时的默认错误提示

    public static let diagnosticsRefreshButton: String = "刷新" // 诊断面板立即刷新数据按钮标题
    public static let diagnosticsCopySummaryButton: String = "复制脱敏摘要" // 诊断面板复制脱敏排查摘要按钮标题
    public static let diagnosticsCopiedNotice: String = "已复制不含密钥与敏感正文的脱敏诊断摘要。" // 复制诊断摘要成功反馈文案
    public static let diagnosticsSectionCollectors: String = "采集器运行状态" // 诊断面板采集器健康分区标题
    public static let diagnosticsSectionBridge: String = "最近 Bridge 消息（最多 50 条）" // 诊断面板通信记录分区标题
    public static let diagnosticsSectionLLM: String = "LLM 路由与耗时（最多 30 条）" // 诊断面板模型路由分区标题
    public static let diagnosticsSectionLayout: String = "AutoPlanner / LayoutSolver 决策日志" // 诊断面板排版决策分区标题
    public static let diagnosticsSectionVisualReviews: String = "可视化审校日志（最多 20 条）" // 诊断面板可视化审校分区标题
    public static let diagnosticsVisualRoundsFormat: String = "%d 轮" // 可视化审校展示迭代轮次的文案模板
    public static let diagnosticsVisualScoreFormat: String = "%d/100" // 可视化审校综合得分徽章格式化模板
    public static let diagnosticsVisualBreakdownFormat: String = "几何 %d · 视觉 %@" // 几何分与视觉分明细格式模板
    public static let diagnosticsVisualBadgeOpacity: Double = 0.16 // 可视化审校得分徽章胶囊底色透明度
    public static let diagnosticsSummaryLineLimit: Int = 2 // 诊断列表摘要文本最多显示行数
    public static let diagnosticsEmptyHint: String = "暂无记录" // 诊断分区为空时的占位提示文案
    public static let diagnosticsFallbackTag: String = "降级" // 模型路由走备用降级链时展示的标签文案
    public static let diagnosticsPrimaryTag: String = "主路" // 模型路由命中主通道时展示的标签文案
    public static let diagnosticsTimeFormat: String = "HH:mm:ss" // 诊断日志时间戳短格式模板
    public static let diagnosticsListMaxHeight: CGFloat = 150 // 诊断分区内嵌滚动列表最大高度像素
    public static let diagnosticsRowDetailSpacing: CGFloat = 2 // 诊断决策日志主副行间纵向间距像素
    public static let diagnosticsInvalidBridgeName: String = "invalid" // 格式受损入站 Bridge 消息的诊断占位名
    public static let onboardingInactiveStepOpacity: Double = 0.3 // 向导未激活步骤指示圆点透明度
    public static let nanosecondsPerMillisecond: UInt64 = 1_000_000 // 毫秒转异步休眠纳秒换算系数
    public static let xcTestCaseClassName: String = "XCTestCase" // 探测单元测试宿主运行时的类名标识

    public static let onboardingWindowTitle: String = "欢迎使用 SmartDesktop" // 首次启动向导窗口标题
    public static let onboardingWindowWidth: CGFloat = 560 // 首次启动向导窗口宽度
    public static let onboardingWindowHeight: CGFloat = 500 // 首次启动向导窗口高度
    public static let onboardingStepWorkspaceTitle: String = "选择工作区与默认编辑器" // 向导第一步标题
    public static let onboardingStepWorkspaceSubtitle: String = "仅在您显式授权的目录内只读感知 Git 分支与活跃项目。" // 向导第一步副标题
    public static let onboardingStepAITitle: String = "确认本机 AI 通道" // 向导第二步标题
    public static let onboardingStepAISubtitle: String = "零 API 费优先复用本机订阅 CLI 或本地 Ollama，离线自动降级规则引擎。" // 向导第二步副标题
    public static let onboardingStepPrivacyTitle: String = "权限与隐私边界说明" // 向导第三步标题
    public static let onboardingStepPrivacySubtitle: String = "所有感知默认仅在本地运行，银行与登录隐私域名严格屏蔽且绝不上传。" // 向导第三步副标题
    public static let onboardingBackButton: String = "上一步" // 向导返回上一步按钮标题
    public static let onboardingNextButton: String = "下一步" // 向导前往下一步按钮标题
    public static let onboardingFinishButton: String = "开始使用 SmartDesktop" // 向导完成并保存偏好主按钮标题
    public static let onboardingCheckAIButton: String = "一键检测通道" // 向导第二步触发通道检测按钮标题
    public static let onboardingCheckingAIButton: String = "检测中…" // 向导第二步检测进行中文案
    public static let onboardingPrivacyNote: String = "iTerm2 与 Chrome 关联默认关闭，仅在您手动勾选后按需请求只读自动化权限。" // 向导第三步隐私说明文案
    public static let onboardingStepDotSize: CGFloat = 8 // 向导步骤进度指示圆点像素直径
    public static let autoPlanStartupDelayNanos: UInt64 = 2_000_000_000 // 启动后等待首批信号落稳再执行自动简报的纳秒延迟
    public static let headlessEnvKeys: [String] = [
        "XCTestConfigurationFilePath",
        "SWIFT_TESTING",
        "CI",
    ] // 识别无头测试环境以抑制向导弹窗的环境变量键列表
    public static let headlessLaunchArgument: String = "--headless" // 命令行无头启动参数标识
    public static let offscreenVerifierWidth: CGFloat = 1280 // 离屏可视化审校画布逻辑宽度像素
    public static let offscreenVerifierHeight: CGFloat = 800 // 离屏可视化审校画布逻辑高度像素
    public static let offscreenWindowOriginX: CGFloat = -20000 // 离屏可合成宿主窗口位于屏幕外的横坐标
    public static let offscreenWindowOriginY: CGFloat = -20000 // 离屏可合成宿主窗口位于屏幕外的纵坐标
    public static let offscreenWindowAlpha: CGFloat = 0.01 // 离屏宿主窗口保持 GPU 合成表面且肉眼不可见的透明度
    public static let offscreenLoadTimeoutMs: UInt64 = 2000 // 离屏画布首次导航加载等待硬超时毫秒数
    public static let offscreenScriptTimeoutMs: UInt64 = 800 // 离屏画布单次脚本执行与 DOM 体检硬超时毫秒数
    public static let offscreenSettleTimeoutMs: UInt64 = 1500 // 离屏画布渲染稳定轮询外层 Swift 硬超时毫秒数
    public static let offscreenSettleMaxWaitMs: Int = 800 // 离屏画布 JS 轮询等待组件挂载的最大毫秒数
    public static let offscreenSettlePollIntervalMs: Int = 40 // 离屏画布 JS 轮询检测组件挂载的间隔毫秒数
    public static let offscreenSettleExtraDelayMs: Int = 120 // 组件挂载后额外等待布局与沙箱落稳的毫秒数
    public static let offscreenSnapshotTimeoutMs: UInt64 = 1500 // 离屏 WKWebView 截图捕获硬超时毫秒数
    public static let offscreenTotalBudgetMs: UInt64 = 4800 // 单次离屏可视化验证全流程总耗时硬预算毫秒数
    public static let offscreenArgExpectWidgets: String = "expectWidgets" // 渲染稳定脚本标识期待组件挂载的参数键名
    public static let offscreenArgMaxWaitMs: String = "maxWaitMs" // 渲染稳定脚本最大轮询等待毫秒数的参数键名
    public static let offscreenArgPollIntervalMs: String = "pollIntervalMs" // 渲染稳定脚本轮询间隔毫秒数的参数键名
    public static let offscreenArgExtraDelayMs: String = "extraDelayMs" // 渲染稳定脚本挂载后额外稳定延迟的参数键名
    public static let offscreenWallpaperDarkGradient: String =
        "radial-gradient(circle at 20% 20%, #1f2e4f 0%, #0e1320 55%, #070a12 100%)" // 暗色外观离屏审校模拟壁纸渐变背景
    public static let offscreenWallpaperLightGradient: String =
        "linear-gradient(145deg, #dfe9f7 0%, #eef3fb 50%, #d8e5f5 100%)" // 亮色外观离屏审校模拟壁纸渐变背景
    public static let offscreenWallpaperVibrantGradient: String =
        "linear-gradient(135deg, #2a1b54 0%, #7a2868 48%, #1d4e89 100%)" // 鲜艳壁纸离屏审校模拟渐变背景
    public static let offscreenForceMockSurfaceScript: String =
        "if(document.documentElement){"
            + "document.documentElement.dataset.forceMockSurface='true';"
            + "document.documentElement.dataset.renderSurface='mock';"
            + "document.documentElement.dataset.reducedMotion='true';}" // 离屏审校预置清玻璃表面与静态减弱动效标记并阻断 native 覆写的注入脚本
    public static let offscreenDOMInspectScript: String = """
        (function(){const issues=[],vw=window.innerWidth||1280,vh=window.innerHeight||800;
        const cards=Array.from(document.querySelectorAll('[data-widget-id]')),rects=[];
        for(const el of cards){const id=el.getAttribute('data-widget-id')||'unknown',r=el.getBoundingClientRect();
        rects.push({id,r});
        if(r.left<-2||r.top<-2||r.right>vw+2||r.bottom>vh+2){
        issues.push({widgetId:id,kind:'out_of_bounds',detail:'Widget extends outside viewport'});}
        if(r.width<24||r.height<24){
        issues.push({widgetId:id,kind:'blank_render',detail:'Widget dimensions collapsed'});continue;}
        const iframe=el.querySelector('iframe');
        if(iframe){const ir=iframe.getBoundingClientRect();
        if(ir.width<20||ir.height<20){
        issues.push({widgetId:id,kind:'blank_render',detail:'Sandbox iframe collapsed'});}
        try{const doc=iframe.contentDocument;if(doc&&doc.body){
        const txt=(doc.body.innerText||'').trim(),vis=Boolean(doc.body.querySelector('svg,canvas,img,input,button'));
        if(!txt&&!vis){issues.push({widgetId:id,kind:'blank_render',detail:'Sandbox rendered empty body'});}
        if(doc.body.scrollHeight>doc.body.clientHeight+8||doc.body.scrollWidth>doc.body.clientWidth+8){
        issues.push({widgetId:id,kind:'overflow_clipping',detail:'Sandbox content overflows card'});}}}catch(_e){}
        }else{const txt=(el.innerText||'').trim(),med=Boolean(el.querySelector('svg,canvas,img,textarea,input'));
        if(!txt&&!med){issues.push({widgetId:id,kind:'blank_render',detail:'Widget body rendered blank'});}
        const boxes=Array.from(el.querySelectorAll('.overflow-hidden'));
        const hit=boxes.some(b=>!b.querySelector('textarea')
        &&(b.scrollHeight>b.clientHeight+8||b.scrollWidth>b.clientWidth+8));
        if(hit){issues.push({widgetId:id,kind:'overflow_clipping',detail:'Widget content overflows clipped area'});}}}
        for(let i=0;i<rects.length;i++){for(let j=i+1;j<rects.length;j++){const a=rects[i].r,b=rects[j].r;
        const ow=Math.min(a.right,b.right)-Math.max(a.left,b.left),oh=Math.min(a.bottom,b.bottom)-Math.max(a.top,b.top);
        if(ow>4&&oh>4){issues.push({widgetId:rects[i].id,kind:'dom_overlap',detail:'Overlaps with '+rects[j].id});}}}
        return JSON.stringify(issues);})()
        """ // 离屏扫描全部桌面小组件越界、重叠、裁切溢出与空白渲染的 DOM 体检脚本
    public static let offscreenWaitSettleScript: String = """
        return await new Promise(function(resolve){
        var deadline=Date.now()+maxWaitMs,done=false;
        function finish(ok){if(!done){done=true;resolve(ok);}}
        function poll(){
        var count=document.querySelectorAll('[data-widget-id]').length;
        if(!expectWidgets||count>0){setTimeout(function(){finish(true);},extraDelayMs);return;}
        if(Date.now()>=deadline){finish(false);return;}
        setTimeout(poll,pollIntervalMs);}
        setTimeout(poll,0);});
        """ // 不依赖 requestAnimationFrame、基于 setTimeout 轮询等待组件挂载并稳定的异步脚本
}
