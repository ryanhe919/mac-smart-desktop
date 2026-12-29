// 扩展 AppUITestConstants 定义真实桌面背景捕获、窗口过滤、图像合成与编排测试统一常量。
import CoreGraphics
import Foundation

/// 扩展原生外壳测试常量以集中管理桌面捕获几何、窗口白名单、像素合成与多级降级测试样本。
extension AppUITestConstants {
    static let capture16x10Width: CGFloat = 1_728.0 // 16:10 屏幕逻辑总宽度像素
    static let capture16x10Height: CGFloat = 1_117.0 // 16:10 屏幕逻辑总高度像素
    static let capture16x10MenuBarH: CGFloat = 37.0 // 16:10 屏幕顶部菜单栏高度像素
    static let capture16x10DockH: CGFloat = 76.0 // 16:10 屏幕底部程序坞高度像素
    static let capture16x10ExpectedOutW: CGFloat = 1_440.0 // 16:10 屏幕缩放后整桌输出宽度像素
    static let capture16x10ExpectedOutH: CGFloat = 931.0 // 16:10 屏幕缩放后整桌输出高度像素
    static let capture16x10ExpectedCanvasY: CGFloat = 31.0 // 16:10 屏幕缩放后画布顶部偏移像素
    static let capture16x10ExpectedCanvasH: CGFloat = 837.0 // 16:10 屏幕缩放后画布高度像素

    static let capture16x9Width: CGFloat = 1_920.0 // 16:9 屏幕逻辑总宽度像素
    static let capture16x9Height: CGFloat = 1_080.0 // 16:9 屏幕逻辑总高度像素
    static let capture16x9MenuBarH: CGFloat = 28.0 // 16:9 屏幕顶部菜单栏高度像素
    static let capture16x9DockH: CGFloat = 72.0 // 16:9 屏幕底部程序坞高度像素
    static let capture16x9SideDockW: CGFloat = 80.0 // 16:9 屏幕左侧或右侧程序坞宽度像素
    static let capture16x9ExpectedOutW: CGFloat = 1_440.0 // 16:9 屏幕缩放后整桌输出宽度像素
    static let capture16x9ExpectedOutH: CGFloat = 810.0 // 16:9 屏幕缩放后整桌输出高度像素
    static let capture16x9ExpectedCanvasY: CGFloat = 21.0 // 16:9 屏幕缩放后画布顶部偏移像素
    static let capture16x9ExpectedCanvasH: CGFloat = 735.0 // 16:9 屏幕缩放后底部程序坞场景画布高度
    static let capture16x9ExpectedSideCanvasW: CGFloat = 1_380.0 // 16:9 屏幕侧边程序坞场景画布宽度
    static let capture16x9ExpectedSideCanvasH: CGFloat = 789.0 // 16:9 屏幕侧边程序坞场景画布高度
    static let capture16x9ExpectedLeftDockX: CGFloat = 60.0 // 16:9 屏幕左侧程序坞场景画布左偏移像素

    static let captureSecondaryOriginX: CGFloat = 1_920.0 // 多显示器副屏非零横坐标原点
    static let captureSecondaryOriginY: CGFloat = -120.0 // 多显示器副屏负纵坐标原点
    static let captureSecondaryWidth: CGFloat = 2_560.0 // 多显示器副屏逻辑宽度像素
    static let captureSecondaryHeight: CGFloat = 1_440.0 // 多显示器副屏逻辑高度像素
    static let captureSecondaryMenuBarH: CGFloat = 32.0 // 多显示器副屏顶部菜单栏高度像素
    static let captureSecondaryDockH: CGFloat = 80.0 // 多显示器副屏底部程序坞高度像素
    static let captureSecondaryExpectedOutH: CGFloat = 810.0 // 多显示器副屏缩放后整桌输出高度像素
    static let captureSecondaryExpectedCanvasY: CGFloat = 18.0 // 多显示器副屏缩放后画布顶部偏移像素
    static let captureSecondaryExpectedCanvasH: CGFloat = 747.0 // 多显示器副屏缩放后画布高度像素

    static let captureSmallWidth: CGFloat = 1_280.0 // 小于最大宽度的测试屏幕宽度像素
    static let captureSmallHeight: CGFloat = 720.0 // 小于最大宽度的测试屏幕高度像素
    static let captureSmallMenuBarH: CGFloat = 24.0 // 小屏幕顶部菜单栏高度像素
    static let captureSmallDockH: CGFloat = 48.0 // 小屏幕底部程序坞高度像素
    static let captureSmallCanvasH: CGFloat = 648.0 // 小屏幕画布高度像素
    static let captureDisjointOriginX: CGFloat = 5_000.0 // 与主屏无交集的越界可见区横坐标

    static let filterOwnDesktopWindowID: CGWindowID = 4_201 // 测试自身桌面画布窗口的精确编号
    static let filterSettingsWindowID: CGWindowID = 4_202 // 测试自身设置窗口的区分编号
    static let filterThirdPartyWindowID: CGWindowID = 5_001 // 测试第三方应用窗口编号
    static let filterSystemWindowID: CGWindowID = 6_001 // 测试系统进程窗口编号
    static let filterOwnBundleId: String = "com.smartdesktop.app" // SmartDesktop 应用自身包标识
    static let filterChromeBundleId: String = "com.google.Chrome" // 第三方浏览器应用包标识
    static let filterSafariBundleId: String = "com.apple.Safari" // 第三方普通系统应用包标识
    static let filterWallpaperLowerBundleId: String = "com.apple.wallpaper.agent" // 小写壁纸扩展进程包标识
    static let filterWallpaperMixedBundleId: String = "com.apple.WallpaperVideoExtension" // 混合大小写壁纸扩展包标识
    static let filterWallpaperUpperBundleId: String = "com.apple.WALLPAPER.extension" // 大写壁纸扩展进程包标识
    static let filterOnePasswordBundleId: String = "com.1password.1password" // 第三方密码管理器状态栏浮窗包标识
    static let filterSlackBundleId: String = "com.tinyspeck.slackmacgap" // 第三方聊天应用状态栏浮窗包标识
    static let filterWeChatBundleId: String = "com.tencent.xinWeChat" // 第三方即时通讯状态栏浮窗包标识
    static let filterThirdPartyWallpaperBundleId: String = "com.thirdparty.wallpaper.app" // 非 Apple 第三方壁纸应用包标识
    static let filterMenuBarWidth: CGFloat = 320.0 // 菜单栏与控制中心窗口过滤测试宽度点数
    static let filterMenuBarValidHeight: CGFloat = 37.0 // 合法菜单栏条窗口高度点数
    static let filterMenuBarBoundaryHeight: CGFloat = 60.0 // 允许放行的菜单栏条最大边界高度点数
    static let filterMenuBarOverLimitHeight: CGFloat = 61.0 // 略超高度上限应被排除的弹出面板高度点数
    static let filterControlCenterPopoverHeight: CGFloat = 360.0 // 展开控制中心或 Wi-Fi 弹窗的高度点数
    static let filterMenuBarZeroHeight: CGFloat = 0.0 // 应被高度守卫拒绝的零高度窗口点数
    static let filterMenuBarNegativeHeight: CGFloat = -12.0 // 应被高度守卫拒绝的负高度窗口点数
    static let filterStatusWindowIDBase: CGWindowID = 7_001 // 状态栏与菜单栏隐私过滤测试起始窗口编号
    static let filterDockWindowIDBase: CGWindowID = 7_101 // 程序坞层级过滤测试起始窗口编号
    static let filterWallpaperWindowIDBase: CGWindowID = 7_201 // 壁纸扩展层级与前缀过滤测试起始窗口编号

    static let compositeDesktopWidth: Int = 160 // 合成方向验证整屏背景测试位图宽度像素
    static let compositeDesktopHeight: Int = 100 // 合成方向验证整屏背景测试位图高度像素
    static let compositeTopBandHeight: Int = 10 // 合成方向验证顶部菜单栏红色带高度像素
    static let compositeCanvasHeight: Int = 70 // 合成方向验证中间画布区域高度像素
    static let compositeCanvasSplitY: Int = 35 // 合成方向验证画布上下半区分界纵坐标像素
    static let compositeDockStartY: Int = 80 // 合成方向验证底部程序坞蓝色带起始纵坐标像素
    static let compositeSampleX: Int = 80 // 合成方向验证像素采样水平中线坐标
    static let compositeTopSampleY: Int = 5 // 合成方向验证顶部菜单栏采样纵坐标
    static let compositeUpperCanvasSampleY: Int = 25 // 合成方向验证画布上半区采样纵坐标
    static let compositeLowerCanvasSampleY: Int = 60 // 合成方向验证画布下半区采样纵坐标
    static let compositeBottomSampleY: Int = 90 // 合成方向验证底部程序坞采样纵坐标
    static let compositeColorHighThreshold: CGFloat = 0.75 // 像素通道命中主色的最小归一化阈值
    static let compositeColorLowThreshold: CGFloat = 0.25 // 像素通道排除非主色的最大归一化阈值

    static let mapDesktopWidth: CGFloat = 1_440.0 // 单组件桌面坐标映射基准桌面宽度
    static let mapDesktopHeight: CGFloat = 900.0 // 单组件桌面坐标映射基准桌面高度
    static let mapCanvasTopY: CGFloat = 32.0 // 单组件桌面坐标映射画布顶栏偏移
    static let mapCanvasHeightStandard: CGFloat = 796.0 // 标准程序坞高度下的画布高度
    static let mapCanvasHeightTall: CGFloat = 840.0 // 触发底边夹紧的加高画布高度
    static let mapInteriorWidgetX: CGFloat = 300.0 // 内部组件测试横坐标
    static let mapInteriorWidgetY: CGFloat = 200.0 // 内部组件测试纵坐标
    static let mapInteriorWidgetW: CGFloat = 320.0 // 内部组件测试宽度
    static let mapInteriorWidgetH: CGFloat = 240.0 // 内部组件测试高度
    static let mapTopLeftWidgetX: CGFloat = 10.0 // 左上角组件测试横坐标
    static let mapTopLeftWidgetY: CGFloat = 10.0 // 左上角组件测试纵坐标
    static let mapCornerWidgetW: CGFloat = 300.0 // 角落组件测试宽度
    static let mapTopLeftWidgetH: CGFloat = 200.0 // 左上角组件测试高度
    static let mapBottomRightWidgetX: CGFloat = 1_130.0 // 右下角组件测试横坐标
    static let mapBottomRightWidgetY: CGFloat = 660.0 // 右下角组件测试纵坐标
    static let mapBottomRightWidgetH: CGFloat = 170.0 // 右下角组件测试高度

    static let aspectLongSidePx: Int = 200 // 等比铺满测试源图长边像素
    static let aspectShortSidePx: Int = 50 // 等比铺满测试源图短边像素
    static let aspectTargetSidePx: Int = 100 // 等比铺满测试目标方形边长像素
    static let aspectCenterSamplePx: Int = 50 // 等比铺满测试输出中心采样像素坐标
    static let aspectEdgeSamplePx: Int = 10 // 等比铺满测试输出近边缘采样像素坐标
    static let aspectFarEdgeSamplePx: Int = 90 // 等比铺满测试输出远边缘采样像素坐标
    static let repFrameMaxPixelSize: Int = 16 // 动态壁纸代表帧解码测试最大边长像素

    static let mockDesktopWidth: Int = 1_440 // 编排测试模拟真实整屏桌面宽度像素
    static let mockDesktopHeight: Int = 900 // 编排测试模拟真实整屏桌面高度像素
    static let mockMenuBarHeight: Int = 32 // 编排测试模拟顶部菜单栏高度像素
    static let mockCanvasHeight: Int = 796 // 编排测试模拟画布区域高度像素
    static let mockDockStartY: Int = 828 // 编排测试模拟底部程序坞起始纵坐标像素
    static let mockMenuBarSampleY: Int = 16 // 编排测试顶部菜单栏像素采样纵坐标
    static let mockCanvasSampleY: Int = 420 // 编排测试画布中部像素采样纵坐标
    static let mockDockSampleY: Int = 864 // 编排测试底部程序坞像素采样纵坐标
    static let mockCenterSampleX: Int = 720 // 编排测试水平中线像素采样横坐标
    static let mockLiveWindowNumber: Int = 7_701 // 编排测试模拟在线桌面画布窗口编号
    static let mockLiveDisplayID: CGDirectDisplayID = 1 // 编排测试模拟在线显示器编号
    static let mockLiveWidgetX: Int = 24 // Tier 1A 单组件特写测试在线组件左坐标
    static let mockLiveWidgetY: Int = 24 // Tier 1A 单组件特写测试在线组件顶坐标
    static let mockLiveWidgetW: Int = 440 // Tier 1A 单组件特写测试在线组件宽度
    static let mockLiveWidgetH: Int = 260 // Tier 1A 单组件特写测试在线组件高度
    static let mockLiveExpectedCropW: Int = 512 // Tier 1A 单组件特写含 48px 留白预期裁剪宽度
    static let mockLiveExpectedCropH: Int = 356 // Tier 1A 单组件特写含 48px 留白预期裁剪高度
    static let mockLiveDOMIssuesJSON: String = """
    [{"widgetId":"w-project-pods","kind":"overflow_clipping","detail":"clipped"},\
    {"widgetId":"w-quick-note","kind":"blank_render","detail":"empty"}]
    """ // Tier 1A 在线 DOM 体检返回的含目标与无关缺陷的 JSON 载荷
    static let mockLiveWidgetBoxJSON: String = """
    {"x":24,"y":24,"width":440,"height":260,"viewportWidth":1440,"viewportHeight":796}
    """ // Tier 1A 在线单组件边界查询返回的 JSON 载荷
    static let mockTier1BLeftRailMaxX: Int = 460 // Tier 1B 1440px 合成图左侧轨道抽样右边界
    static let mockTier1BRightRailMinX: Int = 980 // Tier 1B 1440px 合成图右侧轨道抽样左边界
    static let mockTier1BHUDZoneMinX: Int = 540 // Tier 1B 底部中央 HUD 输入条禁止区域左边界
    static let mockTier1BHUDZoneMaxX: Int = 900 // Tier 1B 底部中央 HUD 输入条禁止区域右边界
    static let mockTier1BHUDZoneMinY: Int = 740 // Tier 1B 底部中央 HUD 输入条禁止区域顶边界
    static let mockTier1BHUDZoneMaxY: Int = 815 // Tier 1B 底部中央 HUD 输入条禁止区域底边界
    static let mockTier1BWidgetMinCropW: Int = 500 // Tier 1B 单组件桌面特写包含 48px 留白后的最小预期宽度
    static let mockTier1BWidgetMinCropH: Int = 300 // Tier 1B 单组件桌面特写包含 48px 留白后的最小预期高度
    static let mockMutatedWidgetTitle: String = "Signature Changed Title" // 触发快照指纹失配降级的变更组件标题
    static let staticResetRequestId: String = "req-static-reset-1" // 离屏静态快照重置规划状态的测试请求标识
    static let staticResetMessage: String = "正在生成并执行安全审计…" // 离屏静态快照重置前的非空规划提示文案
    static let customWidgetHitRegionId: String = "sd-custom-clock" // 不属于浮层热区的自定义小组件测试标识
    static let offscreenWindowCoord: CGFloat = -50_000.0 // 使窗口脱离全部物理屏幕以触发多屏回退的屏幕外坐标
    static let fallbackZeroDisplayId: UInt32 = 0 // 无效显示器编号用于校验实景上下文返回空值
    static let corruptedJPEGPayloadText: String = "not-a-valid-jpeg-stream" // 触发离屏壁纸解码失败并回退纯渐变的损坏字节样本
    static let wallpaperCacheTempDirPrefix: String = "smartdesktop-wallpaper-cache-test-" // 验证壁纸变更清空缓存使用的临时目录前缀
    static let wallpaperCacheTestImageSide: Int = 192 // 验证同色调壁纸替换回调使用的暗色测试图边长像素
    static let wallpaperCacheDarkByte: UInt8 = 28 // 验证同暗色调壁纸替换不改变主题的暗像素基线通道值
    static let wallpaperCacheDarkJitterMask: UInt8 = 7 // 防止测试暗图过度压缩低于校验下限的微幅像素扰动掩码
    static let wallpaperCallbackPollLimit: Int = 100 // 等待异步绑定壁纸变更回调完成的最大轮询次数
    static let wallpaperCallbackPollNanos: UInt64 = 5_000_000 // 单次轮询异步壁纸变更回调的间隔纳秒数
}
