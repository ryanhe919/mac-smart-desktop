// 定义 SmartDesktopAppUITests 原生壳冒烟与边界测试使用的统一常量。
import CoreGraphics
import Foundation

/// 原生外壳冒烟测试模块使用的常量集合。
enum AppUITestConstants {
    static let clockSeconds: TimeInterval = 1_798_516_800.0 // 路由测试注入时钟固定秒数
    static let utcTimeZoneIdentifier: String = "UTC" // 路由测试注入的确定性时区标识
    static let reqReadyId: String = "req-ready-1" // canvas.ready 请求关联标识
    static let reqHitRegionsId: String = "req-hit-1" // canvas.updateHitRegions 请求关联标识
    static let reqDismissId: String = "req-dismiss-1" // canvas.dismissHUD 请求关联标识
    static let reqSetLockedId: String = "req-lock-1" // widget.setLocked 请求关联标识
    static let reqPlacementId: String = "req-place-1" // widget.updatePlacement 请求关联标识
    static let reqRefreshId: String = "req-refresh-1" // signal.refresh 请求关联标识
    static let reqErrorId: String = "req-err-1" // 错误封包测试请求关联标识
    static let unknownMethodName: String = "widget.unknown" // 验证未知方法报错响应的未注册方法名
    static let reqUpdateStateId: String = "req-state-1" // widget.updateState 请求关联标识
    static let reqArchiveId: String = "req-archive-1" // widget.archive 请求关联标识
    static let reqRestoreId: String = "req-restore-1" // widget.restore 请求关联标识
    static let reqDeleteId: String = "req-delete-1" // widget.delete 请求关联标识
    static let reqActionId: String = "req-action-1" // action.invoke 请求关联标识
    static let updatedQuickNoteContent: String = "saved via bridge" // Bridge 状态回写测试便签正文
    static let validHTTPURL: String = "http://localhost:5173/preview" // 合法本机 HTTP 浏览器动作网址
    static let validHTTPSURL: String = "https://example.com/smartdesktop" // 合法 HTTPS 浏览器动作网址
    static let forbiddenFileURL: String = "file:///etc/passwd" // 应被守卫拦截的 file 协议网址负例
    static let forbiddenJavascriptURL: String = "javascript:alert(1)" // 应被守卫拦截的 javascript 协议网址负例
    static let forbiddenMissingHostURL: String = "https://" // 缺少主机名的非法网址负例
    static let forbiddenNewlineURL: String = "https://example.com/\nboom" // 含换行控制字符的非法网址负例
    static let forbiddenRelativePath: String = "relative/project/dir" // 应被拦截的相对路径负例
    static let forbiddenNullBytePath: String = "/tmp/safe\u{0000}evil" // 含空字节的非法路径负例
    static let forbiddenNewlinePath: String = "/tmp/safe\nevil" // 含换行符的非法路径负例
    static let actionTempPrefix: String = "smartdesktop-action-guard-" // 安全动作路径守卫测试临时目录前缀
    static let authorizedSubdirName: String = "authorized" // 授权工作区根目录子文件夹名称
    static let outsideSubdirName: String = "outside" // 授权工作区外越界目录名称
    static let nestedProjectName: String = "demo-repo" // 授权工作区内合法项目目录名称
    static let sampleFileName: String = "notes.txt" // 授权工作区内合法常规文件名
    static let sampleFileBody: String = "safe file content" // 临时测试常规文件正文内容
    static let sampleEditorId: String = "cursor" // 编辑器打开动作测试编辑器简称
    static let sampleCopyText: String = "pnpm --dir canvas test" // 剪贴板复制动作测试合法文本
    static let shellQuoteRawPath: String = "/Users/dev/Bob's $(rm -rf /)/app" // 含单引号与命令替换字符的 Shell 转义样本
    static let shellQuoteExpected: String = "'/Users/dev/Bob'\\''s $(rm -rf /)/app'" // POSIX 单引号安全转义预期结果
    static let appleScriptRawText: String = "cd -- \"a\\b\"" // 含反斜杠与双引号的 AppleScript 转义样本
    static let appleScriptExpected: String = "cd -- \\\"a\\\\b\\\"" // AppleScript 字符串安全转义预期结果

    static let glassContainerWidth: CGFloat = 1440.0 // 原生玻璃背板测试容器宽度
    static let glassContainerHeight: CGFloat = 900.0 // 原生玻璃背板测试容器高度
    static let glassWidgetId: String = "w-glass-widget" // 原生玻璃背板小组件复用标识
    static let glassMenuId: String = "sd-context-menu" // 原生玻璃背板右键菜单复用标识
    static let glassNoneId: String = "sd-edit-scrim" // 不挂载玻璃的透明点击层标识
    static let glassPillId: String = "sd-edit-done" // 原生玻璃背板悬浮胶囊复用标识
    static let glassMovedX: Double = 320.0 // 热区移动测试新水平坐标
    static let glassMovedY: Double = 140.0 // 热区移动测试新垂直坐标
    static let glassWidgetCornerRadius: Double = 22.0 // 小组件原生玻璃连续圆角半径
    static let glassMenuCornerRadius: Double = 14.0 // 右键菜单原生玻璃连续圆角半径
    static let glassPillRequestedRadius: Double = 9999.0 // 胶囊热区请求的全圆角半径
    static let glassPillWidth: Double = 96.0 // 胶囊热区宽度
    static let glassPillHeight: Double = 34.0 // 胶囊热区高度
    static let glassExpectedPillClampedRadius: CGFloat = 17.0 // 胶囊圆角被半短边钳制后的预期半径
    static let glassExpectedFlippedY: CGFloat = 720.0 // 高度 900 容器中 y=60 height=120 翻转后的预期 AppKit Y
    static let glassExpectedMovedFlippedY: CGFloat = 640.0 // 高度 900 容器中 y=140 height=120 翻转后的预期 AppKit Y
    static let glassHoverScaleFactor: CGFloat = 1.02 // 桌面悬浮态原生玻璃底座同频缩放倍率
    static let glassGeometryTolerance: CGFloat = 0.001 // 玻璃底座坐标与透明度浮点断言允许误差
    static let glassTintSampleHex: String = "#0A84FF" // 原生玻璃彩色微染测试六位十六进制色值
    static let glassTintInvalidHex: String = "#FFF" // 应被原生玻璃微染解析忽略的非法三位色值
    static let glassTintExpectedRed: CGFloat = 0x0A / 255.0 // 微染测试色 #0A84FF 红色通道归一化值
    static let glassTintExpectedGreen: CGFloat = 0x84 / 255.0 // 微染测试色 #0A84FF 绿色通道归一化值
    static let glassTintExpectedBlue: CGFloat = 0xFF / 255.0 // 微染测试色 #0A84FF 蓝色通道归一化值
    static let glassExpectedLightTintAlpha: CGFloat = 0.10 // 亮色外观下原生玻璃微染预期透明度
    static let glassExpectedDarkTintAlpha: CGFloat = 0.14 // 暗色外观下原生玻璃微染预期透明度
    static let activeGlassSelectorName: String = "_hasActiveAppearanceIgnoringKeyFocus" // 窗口非聚焦态维持活跃外观的私有选择器名
    static let windowChangedKeyStateSelectorName: String = "_windowChangedKeyState" // 通知视图刷新窗口焦点外观的私有选择器名
    static let glassBackdropLayerClassName: String = "CABackdropLayer" // 原生液态玻璃内部承载背景滤镜的图层类名
    static let glassBackgroundFilterName: String = "glassBackground" // 原生液态玻璃折射与模糊核心滤镜名称
    static let glassFilterNameKey: String = "name" // Core Animation 滤镜名称键值编码键名
    static let glassOuterRefractionKey: String = "inputOuterRefractionAmount" // 活跃液态玻璃外缘折射强度滤镜参数键名
    static let glassBlurRadiusKey: String = "inputBlurRadius" // 液态玻璃背景模糊半径滤镜参数键名
    static let glassRunLoopPumpSeconds: TimeInterval = 0.05 // 驱动主事件循环刷新原生玻璃图层树的等待秒数
    static let glassActiveMaxBlurRadius: Double = 3.0 // 活跃清透液态玻璃允许的背景模糊半径上限阈值
    static let repoRootParentDepth: Int = 4 // 测试文件向上回溯到仓库根目录的目录层数
    static let infoPlistRelativePath: String = "macos/Sources/SmartDesktopApp/Resources/Info.plist" // 原生应用 Info.plist 相对路径
    static let appleEventsUsageDescriptionKey: String = "NSAppleEventsUsageDescription" // 自动化联动权限描述 Info.plist 键名

    static let dynamicDarkFrameLuminance: Double = 0.12 // 动态壁纸暗帧相对亮度样本
    static let dynamicMidFrameLuminance: Double = 0.48 // 动态壁纸中间帧相对亮度样本
    static let dynamicLightFrameLuminance: Double = 0.86 // 动态壁纸亮帧相对亮度样本
    static let dynamicImageSidePx: Int = 8 // 合成多帧测试壁纸图像边长像素
    static let dynamicDarkByte: UInt8 = 24 // 合成多帧壁纸暗帧像素通道值
    static let dynamicLightByte: UInt8 = 238 // 合成多帧壁纸亮帧像素通道值
    static let dynamicMultiFrameThresholdMid: Double = 0.50 // 合成多帧明暗代表帧相对亮度分界阈值
    static let unknownWidgetId: String = "w-missing-404" // 验证未知组件错误响应的不存在标识
    static let malformedJSON: String = "{not-valid-json" // 无法解析的畸形 JSON 测试载荷
    static let hitRegionX: Double = 40.0 // 冒烟测试热区左上角 X 坐标
    static let hitRegionY: Double = 60.0 // 冒烟测试热区左上角 Y 坐标
    static let hitRegionWidth: Double = 200.0 // 冒烟测试热区宽度
    static let hitRegionHeight: Double = 120.0 // 冒烟测试热区高度
    static let promptBarRegionX: Double = 380.0 // 桌面微调输入条测试热区左上角 X 坐标
    static let promptBarRegionY: Double = 780.0 // 桌面微调输入条测试热区左上角 Y 坐标
    static let promptBarRegionWidth: Double = 680.0 // 桌面微调输入条测试热区宽度
    static let promptBarRegionHeight: Double = 46.0 // 桌面微调输入条测试热区高度
    static let expectedPromptBarHitRegionId: String = "sd-prompt-bar" // 契约约定的微调输入条热区稳定标识
    static let insideOffsetX: CGFloat = 100.0 // 落在测试热区内部的水平视口偏移
    static let insideOffsetY: CGFloat = 100.0 // 落在测试热区内部的垂直视口偏移
    static let outsideOffsetX: CGFloat = 500.0 // 落在测试热区外空白区的水平视口偏移
    static let outsideOffsetY: CGFloat = 500.0 // 落在测试热区外空白区的垂直视口偏移
    static let movedGridX: Int = 4 // Bridge 位置更新测试目标网格列
    static let movedGridY: Int = 3 // Bridge 位置更新测试目标网格行
    static let movedGridW: Int = 3 // Bridge 位置更新测试目标网格宽度
    static let movedGridH: Int = 2 // Bridge 位置更新测试目标网格高度
    static let expectedRefreshMessageCount: Int = 2 // signal.refresh 预期发出的事件加响应总条数

    static let tempDirPrefix: String = "smartdesktop-scheme-test-" // 自定义 Scheme 测试临时目录前缀
    static let indexFileName: String = "index.html" // 临时画布根目录默认入口文件名
    static let assetsSubdirectory: String = "assets" // 临时画布静态子资源目录名
    static let assetScriptFileName: String = "app.js" // 临时画布子脚本文件名
    static let secretSiblingFileName: String = "secret.txt" // 位于根目录外侧用于检验越界拦截的文件名
    static let symlinkEscapeFileName: String = "escape.txt" // 指向根目录外部文件的符号链接名称
    static let sampleHTMLContent: String = "<!doctype html><html><body>ok</body></html>" // 测试入口网页内容
    static let sampleJSContent: String = "console.info('ok');" // 测试子脚本文件内容
    static let sampleSecretContent: String = "classified" // 根目录外部敏感文件内容
    static let validRootURL: String = "smartdesktop://app/" // 合法自定义 Scheme 根路径请求
    static let validIndexURL: String = "smartdesktop://app/index.html" // 合法自定义 Scheme 入口请求
    static let validAssetURL: String = "smartdesktop://app/assets/app.js" // 合法自定义 Scheme 子资源请求
    static let missingAssetURL: String = "smartdesktop://app/missing.js" // 缺失静态资源请求地址
    static let dotDotTraversalURL: String = "smartdesktop://app/../secret.txt" // 直接父级路径穿越请求
    static let nestedDotDotURL: String = "smartdesktop://app/assets/../../secret.txt" // 嵌套目录路径穿越请求
    static let encodedDotDotURL: String = "smartdesktop://app/%2e%2e/secret.txt" // 百分号编码路径穿越请求
    static let backslashEncodedURL: String = "smartdesktop://app/assets%5Capp.js" // 百分号编码反斜杠路径请求
    static let nullByteEncodedURL: String = "smartdesktop://app/index.html%00.png" // 百分号编码空字节路径请求
    static let symlinkEscapeURL: String = "smartdesktop://app/escape.txt" // 符号链接逃逸根目录请求
    static let wrongHostURL: String = "smartdesktop://evil/index.html" // 非法主机名自定义 Scheme 请求
    static let wrongSchemeURL: String = "https://app/index.html" // 非法协议 Scheme 请求
    static let unknownExtensionPath: String = "/tmp/blob.unknownext" // 触发默认 MIME 回退的未知扩展名路径
    static let htmlSamplePath: String = "/tmp/index.HTML" // 验证大小写不敏感扩展名的网页路径
    static let cssSamplePath: String = "/tmp/glass.css" // 验证 CSS MIME 映射的样式路径
    static let svgSamplePath: String = "/tmp/icon.svg" // 验证 SVG MIME 映射的矢量图路径
    static let expectedHTMLMime: String = "text/html; charset=utf-8" // HTML 预期 MIME 类型
    static let expectedCSSMime: String = "text/css; charset=utf-8" // CSS 预期 MIME 类型
    static let expectedSVGMime: String = "image/svg+xml" // SVG 预期 MIME 类型

    static let vibrantHighSaturation: Double = 0.52 // 触发鲜艳壁纸分类的高饱和度样本
    static let lowSaturation: Double = 0.15 // 常规低饱和度壁纸样本
    static let darkLuminanceSample: Double = 0.20 // 深色壁纸相对亮度样本
    static let lightLuminanceSample: Double = 0.78 // 浅色壁纸相对亮度样本
    static let neutralDarkLuminanceSample: Double = 0.42 // 中性偏暗壁纸相对亮度样本
    static let neutralLightLuminanceSample: Double = 0.58 // 中性偏亮壁纸相对亮度样本
    static let lowChannelSample: Double = 0.02 // 落入 sRGB 线性低亮度分段的通道样本
    static let luminanceTolerance: Double = 0.0001 // 浮点相对亮度断言允许误差
    static let accentRedChannel: CGFloat = 0x40 / 255.0 // 强调色 #409CFF 红色通道比例
    static let accentGreenChannel: CGFloat = 0x9C / 255.0 // 强调色 #409CFF 绿色通道比例
    static let accentBlueChannel: CGFloat = 0xFF / 255.0 // 强调色 #409CFF 蓝色通道比例
    static let expectedAccentHex: String = "#409CFF" // sRGB 强调色预期十六进制输出
    static let expectedBlackHex: String = "#000000" // 纯黑色预期十六进制输出
    static let expectedWhiteHex: String = "#FFFFFF" // 纯白色预期十六进制输出
    static let fallbackAccentHex: String = "#123456" // 非 sRGB 颜色转换失败时的回退十六进制色
    static let patternImageSize: CGFloat = 2.0 // 构造无法转 sRGB 样式颜色的图案边长

    static let reqSubmitPromptId: String = "req-prompt-1" // widget.submitPrompt 请求关联标识
    static let validPromptText: String = "做一个发布倒计时卡片" // 合法自然语言需求文本测试样本
    static let whitespacePromptText: String = "   \n\t  " // 仅含空白字符的非法需求文本样本
    static let overlongPromptLength: Int = 1_001 // 超出 1000 字符上限的非法需求长度
    static let overlongPromptChar: String = "p" // 构造超长非法需求文本使用的填充字符
    static let generatedPromptWidgetId: String = "w-gen-bridge-01" // 模拟异步生成服务返回的组件标识
    static let statusMsgThinking: String = "thinking" // 模拟规划器思考阶段推送文案
    static let statusMsgGenerating: String = "generating" // 模拟规划器生成阶段推送文案
    static let statusMsgReady: String = "ready" // 模拟规划器完成就绪阶段推送文案
    static let expectedPromptEnvelopeCount: Int = 4 // 三条 planner.status 事件加一条最终响应的预期消息总数
    static let asyncPollMaxIterations: Int = 100 // 等待异步 Bridge 响应落盘的最大轮询次数
    static let asyncPollStepNanoseconds: UInt64 = 5_000_000 // 单次轮询异步 Bridge 响应的间隔纳秒数

    static let offscreenFixtureRelativePath: String = "shared/fixtures/desktop-snapshot.fixture.json" // 离屏出图测试加载的五组件共享夹具相对路径
    static let offscreenExpectedWidgetCount: Int = 5 // 离屏出图测试快照预期的活跃桌面组件数量
    static let offscreenFirstVerifyMaxSeconds: TimeInterval = 5.0 // 首次离屏加载渲染并出图的最大允许耗时秒数
    static let offscreenSecondVerifyMaxSeconds: TimeInterval = 3.0 // 复用离屏画布执行二次出图的最大允许耗时秒数
    static let offscreenCIFirstVerifyMaxSeconds: TimeInterval = 20.0 // 无头 CI 虚拟机并发下首次离屏出图防挂起最大允许耗时秒数
    static let offscreenCISecondVerifyMaxSeconds: TimeInterval = 20.0 // 无头 CI 虚拟机并发下二次复用离屏出图防挂起最大允许耗时秒数
    static let offscreenUnavailableMaxSeconds: TimeInterval = 1.0 // 空资源目录短路返回不可用状态的最大允许耗时秒数
    static let offscreenMinPNGBytes: Int = 10_000 // 真实离屏画布截图 PNG 字节数的最低非空合理下限
    static let offscreenMaxPNGBytes: Int = 1_500_000 // 离屏 1x 轻量化截图 PNG 体积上限字节数
    static let offscreenExpectedPixelWidth: Int = 1_280 // 离屏 1x 轻量化截图预期像素宽度
    static let offscreenExpectedPixelHeight: Int = 800 // 离屏 1x 轻量化截图预期像素高度
    static let offscreenSampleStepPx: Int = 8 // 离屏真图抽样检测左右轨道可见卡片像素的采样步长
    static let offscreenLeftRailMaxX: Int = 420 // 离屏真图抽样检测左侧轨道卡片的右边界像素
    static let offscreenRightRailMinX: Int = 860 // 离屏真图抽样检测右侧轨道卡片的左边界像素
    static let offscreenBrightPixelThreshold: CGFloat = 0.55 // 识别卡片玻璃内容而非纯暗背景的亮像素通道阈值
    static let offscreenMinRailBrightSamples: Int = 15 // 单侧轨道有效渲染小组件时应至少命中的亮像素抽样数
    static let offscreenPNGMagicHeader: [UInt8] = [0x89, 0x50, 0x4E, 0x47] // 标准 PNG 文件头部四字节魔数签名
    static let offscreenEmptyDirPrefix: String = "smartdesktop-offscreen-empty-" // 无效空资源目录回归测试临时文件夹前缀
    static let ciEnvironmentKey: String = "CI" // 识别无窗口服务 CI 环境的标准环境变量键名

    static let downloadsFolderUsageKey: String = "NSDownloadsFolderUsageDescription" // 下载目录权限描述 Info.plist 键名
    static let desktopFolderUsageKey: String = "NSDesktopFolderUsageDescription" // 桌面目录权限描述 Info.plist 键名
    static let documentsFolderUsageKey: String = "NSDocumentsFolderUsageDescription" // 文稿目录权限描述 Info.plist 键名
    static let screenCaptureUsageKey: String = "NSScreenCaptureUsageDescription" // 屏幕录制权限描述 Info.plist 键名
    static let permSnapshotTimestampMs: Int64 = 1_798_516_800_123 // 权限快照测试使用的固定毫秒时间戳
    static let permFDASentinelTempPrefix: String = "smartdesktop-fda-sentinel-" // 完全磁盘访问哨兵临时主目录前缀
    static let permFDASentinelBody: String = "fda-ok" // 模拟可读哨兵文件的测试占位内容
    static let permTotalAllInstalled: Int = 10 // 十项系统权限全部安装时的总计数量
    static let permTotalWithOneMissing: Int = 9 // 存在一项未安装应用时纳入统计的权限总数
    static let permTotalWithTwoMissing: Int = 8 // 存在两项未安装应用时纳入统计的权限总数
    static let settingsTabCount: Int = 8 // 设置窗口侧边栏八大分页总数
    static let settingsPrimaryTabCount: Int = 7 // 设置窗口侧边栏主分组分页数量
    static let settingsAdvancedTabCount: Int = 1 // 设置窗口侧边栏高级分组分页数量
    static let settingsAllCollectorsCount: Int = 6 // 本地感知模块全部启用的采集器数量
    static let settingsFakeHomePath: String = "/Users/developer" // 工作区路径缩写测试使用的固定虚拟主目录
    static let settingsWorkspaceOne: String = "/Users/developer/Projects/SmartDesktop" // 测试工作区路径一
    static let settingsWorkspaceTwo: String = "/Users/developer/Projects/swift-agent-kit" // 测试工作区路径二
    static let settingsWorkspaceDuplicate: String = "/Users/developer/Projects/SmartDesktop/." // 含当前目录段的重复工作区路径
    static let settingsWorkspaceOutside: String = "/opt/shared/repos/demo" // 主目录外部不缩写的工作区路径
    static let settingsAbbrevHome: String = "~" // 精确匹配主目录后的波浪号缩写结果
    static let settingsAbbrevWorkspaceOne: String = "~/Projects/SmartDesktop" // 主目录子路径缩写后的预期展示文本
    static let settingsEditorCursorTag: String = "cursor" // 默认编辑器偏好测试选中的 Cursor 标识
    static let settingsRedactedDiagSummary: String = "SmartDesktop Redacted Diagnostics Summary" // 脱敏诊断摘要测试输出
    static let settingsTestAPIKey: String = "AIzaSyTestRedactedKeyValue" // 钥匙串保存回调测试使用的占位密钥
    static let settingsAntigravityPath: String = "/opt/homebrew/bin/agy" // 预览夹具展示的 Antigravity CLI 探测路径
    static let settingsLocalModelSelected: String = "qwen2.5-coder:14b" // 预览与偏好测试选中的本地模型名
    static let settingsLocalModelsFixture: [String] = [
        "qwen2.5-coder:14b", "llama3.2:latest", "deepseek-r1:8b", "gemma3:12b",
    ] // 本地离线模型胶囊标签栏预览测试夹具列表
    static let settingsDiagDurationMs: Int = 184 // 诊断日志夹具模拟的模型路由耗时毫秒数
    static let settingsDiagBridgeDurationMs: Int = 12 // 诊断日志夹具模拟的 Bridge 通信耗时毫秒数
    static let settingsDiagOverallScore: Int = 92 // 诊断审校日志夹具最新综合美学得分
    static let settingsDiagGeometryScore: Int = 94 // 诊断审校日志夹具几何评分
    static let settingsDiagVisionScore: Int = 90 // 诊断审校日志夹具视觉评分
    static let settingsDiagReviewRounds: Int = 1 // 诊断审校日志夹具审校轮次
    static let settingsDiagCollectorItems: Int = 8 // 诊断采集器夹具模拟采集条目数
    static let settingsDiagActiveCount: Int = 5 // 排版决策夹具活跃组件数
    static let settingsDiagArchivedCount: Int = 1 // 排版决策夹具历史归档组件数
    static let settingsDiagLockedCount: Int = 2 // 排版决策夹具已锁定锚点组件数
    static let settingsDiagProviders = (
        agyId: "cli_antigravity", agyName: "Antigravity CLI", agyDetail: "ready · v1.4.2",
        codexId: "cli_codex", codexName: "Codex CLI", codexDetail: "not found in PATH",
        localId: "local_ollama", localName: "Ollama Local", localDetail: "4 models · 18 ms",
        cloudId: "cloud_gemini", cloudName: "Google AI Studio", cloudDetail: "Keychain ready"
    ) // 预览夹具四通道 AI 健康状态标识与诊断文案
    static let settingsDiagSamples = (
        colGit: "project-git", colPort: "dev-port", colInbox: "inbox", colApp: "active-app",
        colTerm: "iterm2", colChrome: "chrome", bridgeKind: "request", bridgeMethod: "signal.refresh",
        taskKind: "layout_plan", target: "layout-plan", trigger: "user_beautify",
        reviewSummary: "4-4-4 Bento 双轨齐平，中央净空完整", layoutSummary: "保留 2 枚锚点，重排 3 枚自动组件"
    ) // 诊断快照预览测试使用的脱敏日志样本字段
    static let settingsPreviewEnvKey: String = "SD_EXPORT_SETTINGS_PREVIEWS" // 触发设置窗口离屏截图导出的环境变量键名
    static let settingsPreviewScale: CGFloat = 2.0 // 设置窗口预览图导出的 Retina 像素缩放倍率
    static let settingsPreviewOffscreenOrigin: CGFloat = -20_000.0 // 离屏截图宿主窗口放置于屏幕外的坐标偏移
    static let settingsPreviewRunLoopSeconds: TimeInterval = 0.08 // 等待 SwiftUI 图层树落稳的主循环泵送秒数
    static let settingsPreviewDarkLuminance: Double = 0.24 // 暗色外观预览夹具模拟壁纸相对亮度
    static let settingsPreviewLightLuminance: Double = 0.78 // 亮色外观预览夹具模拟壁纸相对亮度
    static let settingsPreviewAccentHex: String = "#0A84FF" // 预览夹具使用的系统强调色十六进制值
    static let settingsPreviewMinPNGBytes: Int = 5_000 // 导出 2x PNG 截图的合理最小字节数下限
    static let settingsPreviewDarkSuffix: String = "dark" // 暗色外观导出截图文件名后缀
    static let settingsPreviewLightSuffix: String = "light" // 亮色外观导出截图文件名后缀
    static let settingsPreviewReducedTransFile: String = "07-permissions-reduced-transparency-light.png" // 降透样本文件名
    static let settingsPreviewFullPermDarkFile: String = "03b-permissions-full-dark.png" // 权限页完整高度暗色截图文件名
    static let settingsPreviewFullPermLightFile: String = "03b-permissions-full-light.png" // 权限页完整高度亮色截图文件名
    static let settingsPreviewFullAIDarkFile: String = "04b-ai-full-dark.png" // AI 页完整高度暗色截图文件名
    static let settingsPreviewFullAILightFile: String = "04b-ai-full-light.png" // AI 页完整高度亮色截图文件名
    static let settingsPreviewFullHeight: CGFloat = 1080.0 // 展示长分页折叠下方完整内容的加高预览窗口高度
    static let settingsPreviewPNGExt: String = "png" // 导出截图文件扩展名
    static let settingsPreviewExpectedCount: Int = 21 // 16 张默认双外观加 1 张降透加 4 张长页全景的预期总数
    static let settingsWindowZeroWaitNanos: UInt64 = 10_000_000 // 等待单步异步权限回调完成的轮询间隔纳秒数
    static let settingsAsyncPollLimit: Int = 100 // 等待异步权限状态更新的最大轮询次数
    static let settingsLocalModelAlternative: String = "llama3.2:latest" // 切换本地模型测试选用的次选已安装模型名
    static let settingsLocalMissingModel: String = "missing-local:latest" // 触发本地通道待配置健康状态的未安装模型名
    static let settingsLocalFetchErrorDetail: String = "local ollama unreachable" // 本地模型拉取失败测试构造的错误详情
    static let settingsGenericErrorDomain: String = "SmartDesktopTestError" // 通用错误回调测试使用的 NSError 域标识
    static let settingsGenericErrorCode: Int = 503 // 通用错误回调测试使用的 NSError 错误码
    static let settingsGenericErrorDescription: String = "generic local endpoint timeout" // 通用错误回调测试描述文案
    static let settingsKeychainErrorDescription: String = "keychain write denied" // 钥匙串读写失败测试错误描述文案
    static let settingsTestNoticeSeed: String = "previous ai status notice" // 验证提示重置前预置的旧 AI 状态提示文案
    static let settingsBlankAPIKey: String = "   \n\t  " // 验证纯空白密钥被拦截不提交的测试输入样本
    static let settingsPaddedAPIKey: String = "  AIzaSyTestRedactedKeyValue  " // 验证保存前自动去除首尾空白的测试密钥
    static let settingsModelPreviewSeparator: String = ", " // 本地模型健康检查预览列表拼接分隔符
    static let hapticKindExpectedCount: Int = 3 // 原生触控板微震反馈支持的枚举档位总数
    static let hapticEnvXCTestKey: String = "XCTestConfigurationFilePath" // 标识 XCTest 宿主的环境变量键名
    static let hapticEnvSwiftTestingKey: String = "SWIFT_TESTING" // 标识 Swift Testing 宿主的环境变量键名
    static let hapticEnvCIKey: String = "CI" // 标识持续集成无头环境的环境变量键名
    static let hapticEnvUnrelatedKey: String = "HOME" // 不应触发无头判定的常规环境变量键名
    static let hapticEnvDummyValue: String = "1" // 构造环境变量探测样本使用的占位非空值
    static let hapticArgBinaryName: String = "SmartDesktop" // 模拟命令行参数首项的可执行程序名
    static let hapticArgHeadless: String = "--headless" // 触发无头环境判定的命令行参数值
    static let hapticArgUnrelated: String = "--verbose" // 不应触发无头判定的普通命令行参数值
    static let hapticPermissionHostHeight: CGFloat = 680.0 // 独立承载权限页验证减弱动效切换的视图高度
}
