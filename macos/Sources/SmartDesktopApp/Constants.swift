// 定义 SmartDesktopApp 原生外壳窗口、热键、资源服务、外观采样、设置与系统权限常量。
import CoreGraphics
import Foundation

/// 封装五档状态胶囊暗亮与降透四态的十六进制配色组。
public typealias PillPalette = (
    lBg: UInt32, lBr: UInt32, lDot: UInt32, lTxt: UInt32,
    dBg: UInt32, dBr: UInt32, dDot: UInt32, dTxt: UInt32,
    rtLBg: UInt32, rtLTxt: UInt32, rtDBg: UInt32, rtDTxt: UInt32
)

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
    public static let encodedUnsafePathTokens: [String] = ["%2e", "%5c", "%00"] // 路径安全检测拦截的百分号编码序列
    public static let mimeTypesByExtension: [String: String] = [
        "html": "text/html; charset=utf-8", "js": "application/javascript; charset=utf-8",
        "mjs": "application/javascript; charset=utf-8", "css": "text/css; charset=utf-8",
        "json": "application/json; charset=utf-8", "svg": "image/svg+xml", "ico": "image/x-icon",
        "png": "image/png", "jpg": "image/jpeg", "jpeg": "image/jpeg", "webp": "image/webp",
        "woff2": "font/woff2", "txt": "text/plain; charset=utf-8",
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
    public static let menuTitlePauseSensing: String = "暂停自动感知" // 菜单栏暂停感知按钮标题
    public static let menuTitleResumeSensing: String = "恢复自动感知" // 菜单栏恢复感知按钮标题
    public static let menuTitleOpenSettings: String = "设置…" // 菜单栏打开设置窗口按钮标题
    public static let menuTitleQuit: String = "退出 SmartDesktop" // 菜单栏退出应用按钮标题
    public static let menuKeyEquivalentSettings: String = "," // 打开设置菜单项快捷键字符
    public static let menuKeyEquivalentQuit: String = "q" // 退出应用菜单项快捷键字符
    public static let mainMenuTitleApp: String = "SmartDesktop" // 应用主菜单栏顶层 App 菜单标题
    public static let mainMenuTitleEdit: String = "编辑" // 应用主菜单栏编辑菜单标题
    public static let mainMenuTitleWindow: String = "窗口" // 应用主菜单栏窗口菜单标题
    public static let mainMenuItemUndo: String = "撤销" // 编辑菜单撤销操作标题
    public static let mainMenuItemRedo: String = "重做" // 编辑菜单重做操作标题
    public static let mainMenuItemCut: String = "剪切" // 编辑菜单剪切操作标题
    public static let mainMenuItemCopy: String = "拷贝" // 编辑菜单拷贝操作标题
    public static let mainMenuItemPaste: String = "粘贴" // 编辑菜单粘贴操作标题
    public static let mainMenuItemSelectAll: String = "全选" // 编辑菜单全选操作标题
    public static let mainMenuItemMinimize: String = "最小化" // 窗口菜单最小化操作标题
    public static let mainMenuItemCloseWindow: String = "关闭窗口" // 窗口菜单关闭窗口操作标题
    public static let mainMenuKeyUndo: String = "z" // 撤销与重做菜单项快捷键字符
    public static let mainMenuKeyCut: String = "x" // 剪切菜单项快捷键字符
    public static let mainMenuKeyCopy: String = "c" // 拷贝菜单项快捷键字符
    public static let mainMenuKeyPaste: String = "v" // 粘贴菜单项快捷键字符
    public static let mainMenuKeySelectAll: String = "a" // 全选菜单项快捷键字符
    public static let mainMenuKeyMinimize: String = "m" // 最小化窗口菜单项快捷键字符
    public static let mainMenuKeyCloseWindow: String = "w" // 关闭窗口菜单项快捷键字符
    public static let mainMenuSelectorUndo: String = "undo:" // 标准响应链撤销动作选择器名
    public static let mainMenuSelectorRedo: String = "redo:" // 标准响应链重做动作选择器名
    public static let statusBarTooltipHidden: String = "SmartDesktop（桌面已隐身）" // 手动隐身态状态栏提示文案
    public static let statusBarTooltipMirroringHidden: String = "SmartDesktop（投屏镜像已自动隐身）" // 镜像隐身态状态栏提示文案
    public static let statusBarTooltipPaused: String = "SmartDesktop（自动感知已暂停）" // 暂停感知态状态栏提示文案
    public static let menuTitleMirroringHiddenShow: String = "投屏镜像已自动隐身（点击强制显示）" // 镜像隐身时菜单恢复项标题
    public static let statusBarHotKeyConflictFormat: String = "快捷键冲突（已被占用）：%@" // 全局热键冲突提示格式文案
    public static let statusBarHotKeyConflictSeparator: String = "、" // 多项热键冲突文案分隔符
    public static let hotKeyLabelHUDFormat: String = "HUD %@" // 冲突提示中 HUD 热键展示格式
    public static let hotKeyLabelStealthFormat: String = "隐身 %@" // 冲突提示中隐身热键展示格式
    public static let settingsWindowTitle: String = "SmartDesktop 设置" // 原生设置窗口标题栏文本
    public static let settingsWindowWidth: CGFloat = 780 // 原生设置窗口默认宽度
    public static let settingsWindowHeight: CGFloat = 600 // 原生设置窗口默认高度
    public static let settingsWindowAutosaveName: String = "SmartDesktopSettingsWindowFrame" // 设置窗口尺寸记忆键名
    public static let settingsWindowToolbarIdentifier: String = "com.smartdesktop.settings.toolbar" // 设置窗口统一透明工具栏标识符以使交通灯内嵌浮空侧边栏
    public static let settingsContentPadding: CGFloat = 20 // 向导与通用外层容器内边距
    public static let settingsSectionSpacing: CGFloat = 14 // 向导区块间纵向间距
    public static let settingsRowSpacing: CGFloat = 8 // 卡片内部紧凑行间距
    public static let settingsCardCornerRadius: CGFloat = 16 // 向导玻璃卡片圆角半径
    public static let settingsCardPadding: CGFloat = 14 // 向导玻璃卡片内边距
    public static let settingsCardFallbackStrokeOpacity: Double = 0.16 // 旧版系统玻璃卡片镜面描边透明度
    public static let settingsCardFallbackStrokeWidth: CGFloat = 0.75 // 旧版系统玻璃卡片镜面描边线宽像素
    public static let settingsSectionWorkspace: String = "工作区项目目录" // 工作区目录管理分区标题
    public static let settingsSectionEditor: String = "默认代码编辑器" // 默认编辑器选择分区标题
    public static let settingsSectionCollectors: String = "本地感知采集器" // 感知采集器开关分区标题
    public static let settingsWorkspaceAddButton: String = "添加目录" // 添加工作区目录按钮标题
    public static let settingsWorkspacePanelMessage: String = "选择包含本地 Git 代码仓库的工作区目录" // 目录选择弹窗提示语
    public static let settingsWorkspacePanelPrompt: String = "授权目录" // 目录选择弹窗确认按钮文案
    public static let settingsWorkspaceEmptyHint: String = "尚未添加工作区目录，点击右上角「添加目录」开启项目实时感知。" // 空工作区提示
    public static let settingsWorkspaceRemoveSymbol: String = "minus.circle.fill" // 移除单条工作区目录图标名
    public static let settingsEditorAutoTag: String = "" // 自动探测编辑器选择器绑定空值标记
    public static let settingsEditorOptions: [(id: String, label: String)] = [
        ("", "自动探测"), ("vscode", "Visual Studio Code"), ("cursor", "Cursor"),
        ("xcode", "Xcode"), ("zed", "Zed"), ("windsurf", "Windsurf"),
    ] // 默认代码编辑器下拉选择器选项列表
    public static let settingsToggleDevPorts: String = "本地端口雷达" // 端口采集器开关标题
    public static let settingsToggleInbox: String = "下载与截图浮岛" // 收件箱采集器开关标题
    public static let settingsToggleITerm2: String = "iTerm2 会话徽章（可选，需要自动化权限）" // iTerm2 采集器开关标题
    public static let settingsToggleChrome: String = "Chrome 标签关联（可选，需自动化权限，自动过滤隐私域名）" // Chrome 开关标题
    public static let settingsTabGeneral: String = "通用" // 设置窗口通用分页标题
    public static let settingsTabAI: String = "AI 模型" // 设置窗口 AI 模型分页标题
    public static let settingsTabDiagnostics: String = "开发者诊断" // 设置窗口开发者诊断分页标题
    public static let settingsAISectionHealth: String = "通道连通性状态" // AI 连通性检测分区标题
    public static let settingsAICLIAntigravity: String = "Antigravity (agy)" // Antigravity CLI 选项展示名称
    public static let settingsAICLICodex: String = "Codex (codex)" // Codex CLI 选项展示名称
    public static let settingsAIDetectedPrefix: String = "已探测：" // CLI 自动探测成功路径前缀文案
    public static let settingsAIDetectedMissing: String = "未自动检测到（可手动填写绝对路径）" // CLI 未探测到提示
    public static let settingsAISmallSpacing: CGFloat = 6 // 紧凑控件横向间距
    public static let settingsAIHealthDotSize: CGFloat = 8 // 通道健康状态指示圆点像素直径
    public static let settingsAIKeySavedNotice: String = "API Key 已加密存入 macOS Keychain。" // 保存密钥反馈
    public static let settingsAIKeyClearedNotice: String = "已从 macOS Keychain 移除 API Key。" // 清除密钥反馈
    public static let settingsAILocalModelsLoadedFormat: String = "已发现 %d 个本地模型。" // 拉取本地模型反馈格式
    public static let settingsAILocalModelsEmptyNotice: String = "本地服务在线，但未返回已安装模型。" // 本地空模型反馈
    public static let bridgeLLMUnavailableMessage: String = "AI 小组件生成服务尚未就绪，请在设置中配置模型通道。" // 未注入 AI 错误
    public static let diagnosticsCopySummaryButton: String = "复制脱敏摘要" // 诊断面板复制脱敏摘要按钮标题
    public static let diagnosticsCopiedNotice: String = "已复制不含密钥与敏感正文的脱敏诊断摘要。" // 复制成功提示
    public static let diagnosticsInvalidBridgeName: String = "invalid" // 格式受损入站 Bridge 消息占位名
    public static let onboardingInactiveStepOpacity: Double = 0.3 // 向导未激活步骤指示圆点透明度
    public static let nanosecondsPerMillisecond: UInt64 = 1_000_000 // 毫秒转异步休眠纳秒换算系数
    public static let xcTestCaseClassName: String = "XCTestCase" // 探测单元测试宿主运行时的类名标识
    public static let onboardingWindowTitle: String = "欢迎使用 SmartDesktop" // 首次启动向导窗口标题
    public static let onboardingWindowWidth: CGFloat = 560 // 首次启动向导窗口宽度
    public static let onboardingWindowHeight: CGFloat = 500 // 首次启动向导窗口高度
    public static let onboardingStepWorkspaceTitle: String = "选择工作区与默认编辑器" // 向导第一步标题
    public static let onboardingStepWorkspaceSubtitle: String = "仅在您显式授权的目录内只读感知 Git 分支与活跃项目。" // 第一步副标题
    public static let onboardingStepAITitle: String = "确认本机 AI 通道" // 向导第二步标题
    public static let onboardingStepAISubtitle: String = "按需固定单选本机订阅 CLI、本地离线模型或云端 Gemini API，随时可在设置中切换。" // 第二步副标题
    public static let onboardingStepPrivacyTitle: String = "权限与隐私边界说明" // 向导第三步标题
    public static let onboardingStepPrivacySubtitle: String = "所有感知默认仅在本地运行，银行与登录隐私域名严格屏蔽且绝不上传。" // 第三步副标题
    public static let onboardingBackButton: String = "上一步" // 向导返回上一步按钮标题
    public static let onboardingNextButton: String = "下一步" // 向导前往下一步按钮标题
    public static let onboardingFinishButton: String = "开始使用 SmartDesktop" // 向导完成并保存偏好主按钮标题
    public static let onboardingCheckAIButton: String = "一键检测通道" // 向导第二步触发通道检测按钮标题
    public static let onboardingCheckingAIButton: String = "检测中…" // 向导第二步检测进行中文案
    public static let onboardingPrivacyNote: String = "iTerm2 与 Chrome 关联默认关闭，仅在您手动勾选后按需请求只读自动化权限。" // 隐私说明
    public static let onboardingStepDotSize: CGFloat = 8 // 向导步骤进度指示圆点像素直径
    public static let autoPlanStartupDelayNanos: UInt64 = 2_000_000_000 // 启动后等待首批信号落稳的纳秒延迟
    public static let headlessEnvKeys: [String] = ["XCTestConfigurationFilePath", "SWIFT_TESTING", "CI"] // 无头测试环境键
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
    public static let offscreenSettleExtraDelayMs: Int = 120 // 组件挂载后额外等待布局落稳的毫秒数
    public static let offscreenSandboxSettleExtraDelayMs: Int = 360 // 含沙箱组件时额外等待运行期健康探针落稳的毫秒数
    public static let offscreenSnapshotTimeoutMs: UInt64 = 1500 // 离屏 WKWebView 截图捕获硬超时毫秒数
    public static let offscreenTotalBudgetMs: UInt64 = 4800 // 单次离屏可视化验证全流程总耗时硬预算毫秒数
    public static let offscreenArgExpectWidgets: String = "expectWidgets" // 渲染稳定脚本期待组件挂载的参数键名
    public static let offscreenArgMaxWaitMs: String = "maxWaitMs" // 渲染稳定脚本最大轮询等待毫秒数键名
    public static let offscreenArgPollIntervalMs: String = "pollIntervalMs" // 渲染稳定脚本轮询间隔键名
    public static let offscreenArgExtraDelayMs: String = "extraDelayMs" // 渲染稳定脚本额外稳定延迟键名
    public static let offscreenArgSandboxExtraDelayMs: String = "sandboxExtraDelayMs" // 含沙箱宿主时额外等待健康遥测的参数键名
    public static let offscreenWallpaperDarkGradient: String =
        "radial-gradient(circle at 20% 20%, #1f2e4f 0%, #0e1320 55%, #070a12 100%)" // 暗色外观离屏审校模拟壁纸渐变
    public static let offscreenWallpaperLightGradient: String =
        "linear-gradient(145deg, #dfe9f7 0%, #eef3fb 50%, #d8e5f5 100%)" // 亮色外观离屏审校模拟壁纸渐变
    public static let offscreenWallpaperVibrantGradient: String =
        "linear-gradient(135deg, #2a1b54 0%, #7a2868 48%, #1d4e89 100%)" // 鲜艳壁纸离屏审校模拟渐变背景
    public static let offscreenForceMockSurfaceScript: String =
        "if(document.documentElement){"
            + "document.documentElement.dataset.forceMockSurface='true';"
            + "document.documentElement.dataset.renderSurface='mock';"
            + "document.documentElement.dataset.reducedMotion='true';}" // 离屏审校预置清玻璃表面与静态减弱动效标记并阻断 native 覆写的注入脚本
    public static let offscreenWaitSettleScript: String = """
    return await new Promise(function(resolve){
    var deadline=Date.now()+maxWaitMs,done=false;
    function finish(ok){if(!done){done=true;resolve(ok);}}
    function poll(){
    var count=document.querySelectorAll('[data-widget-id]').length;
    if(!expectWidgets||count>0){
    var delay=document.querySelector('[data-sandbox-host]')?sandboxExtraDelayMs:extraDelayMs;
    setTimeout(function(){finish(true);},delay);return;}
    if(Date.now()>=deadline){finish(false);return;}
    setTimeout(poll,pollIntervalMs);}
    setTimeout(poll,0);});
    """ // 轮询等待组件挂载与沙箱健康探针稳定的异步脚本
}

/// 定义原生 OhMyMac × Apple Liquid Glass 双栏窗口、分组卡片、键帽与胶囊尺寸及动效常量。
public enum SettingsMetrics {
    public static let windowMinSize = (width: 700.0, height: 520.0) // 设置窗口最小缩放宽高
    public static let sidebar = (width: 212.0, topInset: 38.0, headerH: 10.0, headerBot: 12.0) // 侧边栏尺寸与避让留白
    public static let sidebarRow = (height: 34.0, radius: 9999.0, hPad: 9.0, listPad: 8.0, gap: 3.0) // 导航行几何尺寸
    public static let sidebarBadge = (minW: 18.0, height: 18.0, hPad: 6.0, dot: 7.0, brand: 24.0) // 徽章与状态点尺寸
    public static let detail = (headerH: 66.0, hPad: 24.0, topPad: 8.0, botPad: 20.0, maxW: 700.0) // 右侧标题与滚动留白
    public static let section = (gap: 16.0, headerGap: 8.0, headerLead: 4.0, cardRadius: 18.0) // 分组间距与卡片圆角
    public static let cardPad = (hero: 16.0, compactV: 12.0, compactH: 17.0, emptyV: 22.0) // 卡片内边距阶梯
    public static let row = (minH: 46.0, singleH: 40.0, hPad: 17.0, vPad: 10.0, iconGap: 12.0) // 标准设置行几何
    public static let divider = (thickness: 0.75, iconLead: 55.0, plainLead: 17.0, trail: 17.0) // 内缩分割线尺寸
    public static let badgeSize = (sidebar: 22.0, row: 26.0, header: 28.0, hero: 44.0) // 四档 Apple 方标边长
    public static let badgeSym = (sidebar: 11.5, row: 13.0, header: 14.0, hero: 22.0) // 四档方标内嵌符号字号
    public static let badgeRadiusRatio: CGFloat = 0.25 // 方标连续圆角与边长比例系数
    public static let keycap = (h: 24.0, hPad: 8.0, minW: 26.0, spaceW: 54.0, r: 6.0, gap: 5.0) // 快捷键物理键帽几何
    public static let pill = (h: 20.0, hPad: 8.0, dot: 6.0, dotGap: 5.0, capsule: 9999.0) // 五档语义状态胶囊几何
    public static let btn = (stdH: 34.0, compactH: 24.0, hPad: 16.0, microH: 18.0) // 主次胶囊按钮与微标签高度
    public static let ctrl = (editorW: 156.0, ring: 54.0, ringW: 5.0, step: 16.0, fieldW: 78.0) // 控件与进度环尺寸
    public static let grid = (routeH: 82.0, gap: 10.0, stroke: 1.5, check: 18.0, kpiH: 82.0) // 路由卡与诊断 KPI 网格
    public static let preview = (h: 168.0, r: 18.0, menuH: 14.0, lumW: 110.0, lumH: 6.0) // 迷你壁纸预览与亮度条尺寸
    public static let diag = (minH: 260.0, pass: 82, logV: 8.0, logH: 14.0, tagR: 4.0) // 诊断日志几何与通过分阈值
    public static let timing = (reactivateMs: UInt64(300), copyMs: UInt64(1500), launchMs: UInt64(600), fade: 0.12) // 时序
    public static let font = (hero: 15.0, header: 21.0, body: 13.0, sub: 12.0, mono: 11.5, micro: 10.5) // 标准化字号阶梯
    public static let icons = (empty: 28.0, shield: 24.0, swatch: 14.0, dot: 8.0) // 装饰与状态图标尺寸
}

/// 定义原生设置窗口材质底衬、方标渐变、键帽与五档状态胶囊的 OhMyMac 自适应 WCAG 配色常量。
public enum SettingsColors {
    public static let slateInk: UInt32 = 0x222F4E // 亮色模式描边、分割线与悬停基准冷蓝灰
    public static let surfaceL: (side: UInt32, can: UInt32, canSol: UInt32, card: UInt32, btn: UInt32) =
        (0xE9F1FB, 0xFCFCFD, 0xFCFCFD, 0xFFFFFF, 0xEDF0F4) // 亮色模式侧边栏、画布、卡片与胶囊实面底色
    public static let surfaceD: (side: UInt32, can: UInt32, canSol: UInt32, card: UInt32, btn: UInt32) =
        (0x272C3A, 0x1B1D22, 0x1B1D22, 0x25282E, 0x30333A) // 暗色模式侧边栏、画布、卡片与胶囊实面底色
    public static let keycapL: (top: UInt32, bot: UInt32, txt: UInt32, sol: UInt32, brd: UInt32) =
        (0xFFFFFF, 0xEDF0F4, 0x171A21, 0xEDF0F4, 0xB8C0CE) // 亮色物理键帽渐变、文本与降透色值
    public static let keycapD = (sol: UInt32(0x30333A), brd: UInt32(0x5C6270)) // 暗色降透物理键帽底色与边框
    public static let statusDot = (green: UInt32(0x087344), amber: UInt32(0x935000), gray: UInt32(0x4C5667)) // 状态点色
    public static let badgeAlert: (redL: UInt32, redD: UInt32, ambL: UInt32, ambD: UInt32, ambTxt: UInt32) =
        (0xBE2D32, 0xBE2D32, 0x935000, 0xFFC477, 0x171A21) // 侧边栏未授权数字微徽章红琥珀色阶
    public static let grads = (
        brand: (UInt32(0x0064D9), UInt32(0x525BCA)), general: (UInt32(0x4C5667), UInt32(0x334155)),
        sensing: (UInt32(0x12A163), UInt32(0x087344)), perm: (UInt32(0x0064D9), UInt32(0x004EA9)),
        ai: (UInt32(0x7541BC), UInt32(0x525BCA)), appear: (UInt32(0x32ADE6), UInt32(0x005BC6)),
        diag: (UInt32(0xD97706), UInt32(0x935000)), folder: (UInt32(0x3B9EFF), UInt32(0x0064D9)),
        git: (UInt32(0x0066DE), UInt32(0x004EA9)), inbox: (UInt32(0x32ADE6), UInt32(0x0284C7)),
        term: (UInt32(0x4C5667), UInt32(0x272C3A)), finder: (UInt32(0x38BDF8), UInt32(0x0284C7)),
        fda: (UInt32(0x525BCA), UInt32(0x3730A3)), desktop: (UInt32(0x06B6D4), UInt32(0x0284C7)),
        docs: (UInt32(0x6366F1), UInt32(0x4338CA))
    ) // 全设置页 Apple 彩色圆角方标顶亮至底饱和渐变色对表
    public static let pillGranted: PillPalette = (0x087344, 0x087344, 0x087344, 0x065C36, 0x6DE6AC, 0x6DE6AC,
                                                  0x6DE6AC, 0x9BF2C7, 0xDCF4E7, 0x065C36, 0x1A3429, 0x9BF2C7) // 已授权绿胶囊四态色板
    public static let pillWarning: PillPalette = (0x935000, 0x935000, 0x935000, 0x7A4200, 0xFFC477, 0xFFC477,
                                                  0xFFC477, 0xFFDAA3, 0xFBEED8, 0x7A4200, 0x382C1B, 0xFFDAA3) // 待授权琥珀胶囊四态色板
    public static let pillDanger: PillPalette = (0xBD2829, 0xBD2829, 0xBD2829, 0x9E1D1E, 0xFF938B, 0xFF938B,
                                                 0xFF938B, 0xFFB8B3, 0xFCE2E2, 0x9E1D1E, 0x3D2123, 0xFFB8B3) // 已拒绝红胶囊四态色板
    public static let pillNeutral: PillPalette = (0x4C5667, 0x222F4E, 0x4C5667, 0x384152, 0xC0C8D6, 0xF2F7FF,
                                                  0xC0C8D6, 0xD8E0EC, 0xE8ECF2, 0x2C3544, 0x2E323C, 0xD8E0EC) // 未运行灰胶囊四态色板
    public static let pillMuted: PillPalette = (0x4C5667, 0x222F4E, 0x4C5667, 0x4C5667, 0xC0C8D6, 0xF2F7FF,
                                                0xC0C8D6, 0xA5B0C2, 0xEFF2F6, 0x4C5667, 0x262930, 0xB0BAC9) // 未安装淡灰胶囊四态色板
    public static let destructiveBtn = (lightTxt: UInt32(0xBD2829), darkTxt: UInt32(0xFF938B)) // 清除密钥危险按钮高对比字色
    public static let wallpaperBg = (
        darkA: UInt32(0x162447), darkB: UInt32(0x0B0F1A), lightA: UInt32(0xCFE4FA), lightB: UInt32(0xEEF4FC),
        vibA: UInt32(0x311B66), vibB: UInt32(0xA83279), vibC: UInt32(0x1E6091)
    ) // 迷你壁纸预览暗亮鲜艳渐变色
}

/// 定义原生设置窗口六大分页标题、文案、微标签与操作按钮文本常量。
public enum SettingsText {
    public static let defaultAppVersion: String = "0.1.0" // 未读取到包版本号时的默认展示版本
    public static let tabTitles = (sensing: "本地感知", permissions: "系统权限", appearance: "外观与状态") // 新增三分页名
    public static let tabSubtitles = (
        general: "工作区目录、默认编辑器与全局快捷键", sensing: "控制本地只读信号采集与可选自动化联动",
        permissions: "提前完成授权，避免运行中反复弹出系统确认框", ai: "固定单选 AI 通道，配置订阅 CLI、本地模型与云端密钥",
        appearance: "实时预览 Liquid Glass 效果与系统主题壁纸状态", diagnostics: "采集器在线率、Bridge 通信、LLM 调用与审校日志"
    ) // 六大分页顶栏一句话副标题
    public static let tabSymbols = (
        general: "gearshape.fill", sensing: "dot.radiowaves.left.and.right", permissions: "hand.raised.fill",
        ai: "sparkles", appearance: "circle.lefthalf.filled", diagnostics: "waveform.path.ecg"
    ) // 六大分页 SF Symbol 名称
    public static let toolbar = (
        refreshSig: "立即刷新", recheckPerm: "重新检测", testAI: "检测通道", refreshApp: "刷新状态", copied: "已复制"
    ) // 各分页顶栏右侧快捷操作按钮文案
    public static let general = (
        reopen: "重新打开引导", wsHeader: "授权工作区目录", addBtn: "添加目录…", emptyTitle: "尚未授权工作区目录",
        emptySub: "授权本地代码仓库根目录以激活项目舱与 Git 感知", emptyCTA: "选择工作区目录…",
        effHeader: "效率与快捷唤起", editorTitle: "默认编辑器", editorSub: "从活跃项目舱一键打开代码目录",
        hotKeyTitle: "HUD 快捷唤起", hotKeySub: "在任意应用上方呼出智能指令栏", verFmt: "v%@ · 已授权 %d 个工作区"
    ) // 通用分页卡片标题、空态与行说明文案
    public static let sensing = (
        onFmt: "本地信号感知已开启（%d / 6 项启用）", offFmt: "本地信号感知已暂停（%d / 6 项启用）",
        privacySub: "纯本机只读运行，自动跳过 .env、密钥与敏感目录", onlineFmt: "%d 项在线",
        coreHeader: "核心本地感知", autoHeader: "可选自动化联动", autoBadge: "需自动化权限",
        guide: "自动化联动需授予对应 AppleEvents 权限，避免运行中弹窗中断", goPerm: "前往系统权限 ›",
        running: "感知运行中", limited: "待完善权限", paused: "感知已暂停"
    ) // 本地感知分页总览、分组头与底部引导提示文案
    public static let collectors = (
        gitT: "项目与 Git", gitS: "追踪授权工作区的 Git 分支、脏改文件与活跃热度",
        portT: "本地端口", portS: "识别本机开发服务端口与常见框架进程",
        inboxT: "下载与截图", inboxS: "感应 ~/Downloads 与桌面近期截图文件",
        appT: "活跃应用", appS: "识别当前前台应用与工作流上下文切换",
        itermT: "iTerm2", itermS: "读取终端工作目录并支持项目一键切入会话",
        chromeT: "Chrome", chromeS: "聚合本地开发预览标签页与快捷打开端口"
    ) // 本地感知六项开关标题与副标题文案
    public static let aiProviders = (
        section: "固定 AI 通道",
        agyT: "Antigravity CLI", agyD: "固定使用本机 agy 订阅代理，零 API 费",
        codexT: "Codex CLI", codexD: "固定使用本机 codex 订阅代理，零 API 费",
        localT: "本地离线模型", localD: "固定调用 Ollama / OpenAI / Anthropic 兼容服务",
        geminiT: "云端 Gemini API", geminiD: "固定调用钥匙串托管的 Google AI Studio"
    ) // 固定 AI 通道 2x2 单选卡片标题与说明文案
    public static let aiCopy = (
        cliSec: "订阅 CLI", localSec: "本地离线模型", cloudSec: "云端 API（macOS 钥匙串）",
        redetect: "重新探测", advCLI: "高级自定义路径与模型",
        customPath: "自定义绝对路径（留空自动探测）", customModel: "模型覆写（留空使用 CLI 默认）",
        proto: "接口协议", ollama: "Ollama", openAI: "OpenAI 兼容", endpoint: "服务地址", model: "模型名称",
        fetch: "拉取模型", fetching: "拉取中…", keyT: "Google AI Studio API Key",
        keyS: "加密存储于系统 Keychain，不落明文配置", keyHint: "输入新 Google AI Studio API Key",
        save: "保存", clear: "清除", fast: "Flash 模型", pro: "Pro 模型", test: "测试连接", testing: "检测中…",
        healthHint: "点击「测试连接」实时探测本机 CLI、本地服务与云端 API 就绪状态。",
        keySaved: "已保存", keyEmpty: "未配置", cliFound: "已探测", cliMiss: "未找到"
    ) // AI 设置分页表单、折叠区与胶囊状态文案
    public static let appearance = (
        sec: "实时系统联动状态", mode: "外观模式", wall: "壁纸色调与亮度", accent: "系统强调色",
        win: "窗口模式", a11y: "无障碍状态", light: "浅色", dark: "深色", vibrant: "鲜艳",
        desktop: "桌面底层态", hud: "HUD 浮现态", rtOn: "降低透明度：开", rtOff: "降低透明度：关",
        rmOn: "减弱动态效果：开", rmOff: "减弱动态效果：关", badgeFmt: "%@ · %@ · L %.2f",
        lumFmt: "%.2f", mProj: "项目舱", mBrief: "上下文简报", mPorts: "端口 :5173", mInbox: "最近文件", mNote: "速记便签"
    ) // 外观与状态分页迷你预览与系统联动标签文案
    public static let diag = (
        cOver: "总览与审校", cComm: "通信与路由", cLay: "排版决策",
        kCol: "采集器在线", kBr: "Bridge 通信", kLLM: "LLM 调用", kRev: "最新审校得分",
        empty: "当前分类暂无诊断记录", timeFmt: "HH:mm:ss.SSS",
        tCol: "COLLECTOR", tRev: "CRITIC", tBr: "BRIDGE", tLLM: "LLM", tLay: "LAYOUT",
        fb: "降级", pri: "主路", unit: "/100", none: "--"
    ) // 开发者诊断分页分段标题、KPI 标题与日志标签文案
    public static let keycaps = (opt: "⌥", ctrl: "⌃", shift: "⇧", cmd: "⌘", space: "Space") // 快捷键物理键帽标签
}

/// 定义系统权限项元数据、静默检测哨兵路径、macOS 系统设置深链与引导文案常量。
public enum PermissionConstants {
    public static let axPromptOptionKey: String = "AXTrustedCheckOptionPrompt" // 辅助功能主动提示选项键名
    public static let systemEventsAppPath: String = "/System/Library/CoreServices/System Events.app" // 系统事件内置路径
    public static let bundleIds = (
        iterm2: "com.googlecode.iterm2", chrome: "com.google.Chrome",
        finder: "com.apple.finder", systemEvents: "com.apple.systemevents"
    ) // AppleEvents 自动化目标应用 Bundle ID 集合
    public static let settingsURLs = (
        ax: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility",
        scr: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture",
        auto: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation",
        fda: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles",
        files: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders"
    ) // macOS 系统设置隐私与安全性子页深链地址表
    public static let fdaUserSentinels: [String] = [
        "Library/Safari/CloudTabs.db", "Library/Containers/com.apple.Safari/Data/Library/Safari/CloudTabs.db",
        "Library/Application Support/com.apple.TCC/TCC.db",
    ] // 用户主目录下零弹窗探测完全磁盘访问权限的哨兵相对路径
    public static let fdaSystemSentinels: [String] = ["/Library/Application Support/com.apple.TCC/TCC.db"] // 系统级哨兵
    public static let folders = (downloads: "Downloads", desktop: "Desktop", documents: "Documents") // 受保护目录名
    public static let hero = (
        readyFmt: "已就绪 %d / %d 项", allReady: "系统权限已全部就绪",
        sub: "提前完成授权可避免自动感知、终端跳转与文件预览过程中频繁弹出 macOS 权限提示框",
        guide: "一键引导授权", doneBtn: "已全部就绪", recheck: "重新检测", checking: "检测中…",
        doneMsg: "所有已安装权限均已就绪。", nextFmt: "已引导授权「%@」，完成系统设置切回窗口将自动刷新。"
    ) // 系统权限页 Hero 卡标题、说明与引导提示文案
    public static let sections = (
        core: "核心自动化权限", auto: "应用自动化联动（AppleEvents）", files: "文件与目录免弹窗",
        privT: "本机只读 · 敏感黑名单自动过滤", addWs: "添加工作区 ›",
        privS: "仅在本地处理授权目录与系统状态，自动跳过 .env、私钥与凭据目录，不上传本地文件内容"
    ) // 系统权限页四大分区标题与隐私承诺文案
    public static let fdaSteps: [String] = [
        "点击「打开系统设置」", "在列表中启用 SmartDesktop（或点左下角 + 添加）", "切回本窗口自动刷新状态",
    ] // 完全磁盘访问权限三步微型操作指引
    public static let pills = (
        ok: "已授权", cov: "已覆盖", pend: "待授权", off: "未开启", den: "已拒绝", stop: "未运行", miss: "未安装"
    ) // 权限状态胶囊展示标签
    public static let btns = (
        grant: "前往授权", open: "打开系统设置", now: "立即授权", go: "前往系统设置", launch: "启动并授权", req: "请求访问"
    ) // 权限行智能操作按钮文案
    public static let tags = (req: "必需", opt: "可选", rec: "推荐 · 一次免除所有目录弹窗") // 权限项微标签文案
    public static let items = (
        axT: "辅助功能", axS: "支持全局快捷键、窗口双态切换与快捷自动化操作",
        scrT: "屏幕录制", scrS: "捕获真实桌面与壁纸合成效果，提升 Liquid Glass 对比度与 Agent 视觉判断准确度",
        itT: "iTerm2", itS: "读取终端工作目录与一键打开项目会话",
        chT: "Google Chrome", chS: "同步开发预览页签与本地端口直达",
        fiT: "访达（Finder）", fiS: "一键定位工作区目录与最近下载文件",
        syT: "系统事件（System Events）", syS: "协助获取前台应用与系统状态",
        fdaT: "完全磁盘访问权限", fdaS: "授予后一次性免除下载、桌面与文稿目录重复弹窗",
        dlT: "下载", dlS: "~/Downloads · 感应近期下载文件并提供快捷预览",
        dkT: "桌面", dkS: "~/Desktop · 感应桌面截图与近期工作文件",
        dcT: "文稿", dcS: "~/Documents · 发现并追踪本地项目工作区目录"
    ) // 十项系统权限标题与说明文案
}
