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
    static let offscreenUnavailableMaxSeconds: TimeInterval = 1.0 // 空资源目录短路返回不可用状态的最大允许耗时秒数
    static let offscreenMinPNGBytes: Int = 10_000 // 真实离屏画布截图 PNG 字节数的最低非空合理下限
    static let offscreenPNGMagicHeader: [UInt8] = [0x89, 0x50, 0x4E, 0x47] // 标准 PNG 文件头部四字节魔数签名
    static let offscreenEmptyDirPrefix: String = "smartdesktop-offscreen-empty-" // 无效空资源目录回归测试临时文件夹前缀
    static let ciEnvironmentKey: String = "CI" // 识别无窗口服务 CI 环境的标准环境变量键名
}
