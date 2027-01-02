// 扩展 SettingsMetrics、SettingsColors 与 SettingsText 收口 OhMyMac 液态玻璃主题色板与布局常量。
import CoreGraphics
import Foundation

/// 扩展 SettingsMetrics 定义 OhMyMac 浮空侧边栏、双镜面分组卡、胶囊按钮、分段栏与引导壳几何参数。
public extension SettingsMetrics {
    static let sidebarSelectionMatchId: String = "sd.settings.sidebar.selection" // 侧边栏选中背景几何匹配标识
    static let segmentPillMatchId: String = "sd.settings.segment.pill" // 胶囊分段栏滑块几何匹配标识
    static let snappyDuration: Double = 0.24 // 胶囊分段滑块与状态切换弹性动画时长秒数
    static let snappyExtraBounce: Double = 0.04 // 胶囊分段滑块微弹性过冲系数
    static let tabTransitionOffsetY: CGFloat = 4.0 // 非减弱动效下详情页切换的轻量纵向位移点数
    static let tabTransitionDuration: Double = 0.16 // 非减弱动效下详情页切换的柔和过渡时长秒数
    static let numericCountSnappyDuration: Double = 0.28 // 权限就绪计数数字翻滚动画时长秒数
    static let sidebarOuterInset: CGFloat = 8.0 // 浮空天冰折射侧边栏外缘内缩边距点数
    static let sidebarCornerRadius: CGFloat = 12.0 // 浮空侧边栏同心圆角最小半径点数
    static let sidebarRowIconSpacing: CGFloat = 8.0 // 侧边栏导航行图标与分页标题横向间距
    static let sidebarRowIconWidth: CGFloat = 18.0 // 侧边栏导航行系统图标固定对齐宽度
    static let sidebarRowIconSize: CGFloat = 15.0 // 侧边栏导航行系统图标字号
    static let sidebarRowTrailingMinGap: CGFloat = 4.0 // 侧边栏导航行标题与微徽章之间最小弹性留白
    static let sidebarStatusDotSize: CGFloat = 6.0 // 侧边栏辅助项状态圆点直径点数
    static let sidebarFooterHeight: CGFloat = 34.0 // 侧边栏底部实时健康状态直跳行高度
    static let sidebarFooterDotHaloPad: CGFloat = -3.0 // 侧边栏底部健康圆点柔光外环内缩边距
    static let sidebarFooterChevronSize: CGFloat = 9.0 // 侧边栏底部健康状态行右侧箭头字号
    static let sidebarBrandTitleSize: CGFloat = 14.5 // 侧边栏顶部品牌名称字号
    static let sidebarBrandTracking: CGFloat = -0.35 // 侧边栏顶部品牌名称紧凑字距
    static let sidebarSelectionLightOpacity: Double = 0.75 // 亮色回退态侧边栏选中胶囊背板不透明度
    static let sidebarSelectionDarkOpacity: Double = 0.40 // 暗色回退态侧边栏选中胶囊背板不透明度
    static let sidebarBadgeAccessibilityFormat: String = "%@，%d 项待授权" // 侧边栏权限项携带待授权计数的无障碍朗读模板
    static let backgroundLaunchPollIntervalMs: UInt64 = 50 // 轮询等待无界面系统服务就绪的间隔毫秒数
    static let backgroundLaunchMaxPollAttempts: Int = 12 // 轮询等待无界面系统服务就绪的最大尝试次数
    static let sectionTitleSize: CGFloat = 14.0 // MacSectionTitle 小节标题字号
    static let groupVeilLightOpacity: Double = 0.58 // 亮色 MacGroup 卡片白色薄纱不透明度
    static let groupVeilDarkOpacity: Double = 0.035 // 暗色 MacGroup 卡片白色薄纱不透明度
    static let groupRimWidth: CGFloat = 0.75 // MacGroup 内外双层镜面描边线宽
    static let groupReducedStrokeWidth: CGFloat = 0.8 // 降透明态 MacGroup 单层外框描边线宽
    static let glassSurfaceHeroRadius: CGFloat = 18.0 // Hero 概览卡玻璃表面连续圆角半径
    static let glassSurfaceCardRadius: CGFloat = 16.0 // 标准 KPI 与通道卡玻璃表面连续圆角半径
    static let heroTileSize: CGFloat = 44.0 // Hero 卡片微染玻璃气泡图标瓦片边长
    static let heroTileCornerRadius: CGFloat = 12.0 // Hero 卡片微染玻璃气泡图标瓦片圆角半径
    static let heroTileSymbolSize: CGFloat = 20.0 // Hero 图标瓦片内部 SF Symbol 字号
    static let secondaryBtnHeight: CGFloat = 32.0 // 次级磨砂胶囊与顶栏玻璃气泡按钮高度
    static let secondaryBtnHPad: CGFloat = 14.0 // 次级磨砂胶囊按钮水平内边距
    static let secondaryBtnStrokeWidth: CGFloat = 0.85 // 次级磨砂胶囊按钮描边线宽
    static let bubbleBtnHPad: CGFloat = 12.0 // 顶栏玻璃气泡按钮水平内边距
    static let linkBtnHeight: CGFloat = 28.0 // 链接样式按钮点击热区高度
    static let segmentOptionHeight: CGFloat = 26.0 // 胶囊分段选择器单选项高度
    static let segmentOuterPadding: CGFloat = 3.0 // 胶囊分段选择器外槽内边距
    static let segmentSpacing: CGFloat = 3.0 // 胶囊分段选择器选项间横向间距
    static let onboardingCornerRadius: CGFloat = 26.0 // 首次启动引导窗口 macSheetSurface 大圆角半径
    static let onboardingOuterPadding: CGFloat = 24.0 // 首次启动引导窗口内容区外内边距
    static let onboardingTitleSize: CGFloat = 20.0 // 首次启动引导步骤主标题字号
    static let onboardingSubtitleSize: CGFloat = 12.5 // 首次启动引导步骤副标题字号
    static let onboardingActivePillWidth: CGFloat = 22.0 // 首次启动引导当前步骤拉长胶囊宽度
    static let onboardingStepDotSize: CGFloat = 6.0 // 首次启动引导步骤胶囊高度与圆点直径
    static let onboardingTopSafePadding: CGFloat = 34.0 // 首次启动引导透明标题栏下避让交通灯的顶部留白点数
    static let onboardingCompletionToastWidth: CGFloat = 420.0 // 引导完成后浮现的快捷唤起提示条宽度点数
    static let onboardingCompletionToastHeight: CGFloat = 52.0 // 引导完成后浮现的快捷唤起提示条高度点数
    static let onboardingCompletionToastTopOffset: CGFloat = 56.0 // 引导完成提示条距屏幕顶部安全留白点数
    static let onboardingCompletionToastAutoHideMs: UInt64 = 4_500 // 引导完成提示条自动淡出关闭时长毫秒数
    static let commandBoxCornerRadius: CGFloat = 10.0 // Rust 安装命令与内衬提示框圆角半径
    static let softwareUpdateSectionAnchorId: String = "sd.settings.general.softwareUpdate" // 通用分页软件更新分组卡片自动滚动锚点标识
    static let openSettingsTabNotificationName: String = "sd.settings.openTab.notification" // 跨原生窗口请求前置切换至指定设置分页的通知名
    static let openSettingsTabUserInfoKey: String = "tabRawValue" // 跨窗口切换设置分页通知携带的分页原始值键名
    static let preferencesSyncedNotificationName: String = "sd.settings.preferencesSynced.notification" // 设置窗口提交偏好更新后通知引导窗增量合并的通知名
    static let toolbarRefreshPulseMs: UInt64 = 260 // 感知与外观工具栏手动刷新旋转反馈的最短毫秒数
    static let diagAdaptiveKPIMinWidth: CGFloat = 148.0 // 开发者诊断 KPI 卡片自适应 4 列或 2x2 折行的最小列宽点数
}

/// 扩展 SettingsColors 收口 OhMyMacTheme 全仓统一浅深色自适应语义色板十六进制常量。
public extension SettingsColors {
    static let ohMyMacInk: (light: UInt32, dark: UInt32) = (0x171A21, 0xF1F4FA) // 主正文前景色浅深色对
    static let ohMyMacDetail: (light: UInt32, dark: UInt32) = (0x4C5667, 0xC0C8D6) // 次要说明文字色浅深色对
    static let ohMyMacPanel: (light: UInt32, dark: UInt32) = (0xFCFCFD, 0x1B1D22) // 主窗口底板色浅深色对
    static let ohMyMacPaper: (light: UInt32, dark: UInt32) = (0xFFFFFF, 0x25282E) // 卡片实面纸底色浅深色对
    static let ohMyMacSoft: (light: UInt32, dark: UInt32) = (0xF3F5F8, 0x23262D) // 柔和次级底面色浅深色对
    static let ohMyMacField: (light: UInt32, dark: UInt32) = (0xEDF0F4, 0x30333A) // 输入与轨道底色浅深色对
    static let ohMyMacSegmentPillDarkRT: UInt32 = 0x3B3F4A // 暗色降透明态胶囊分段滑块高亮实底色
    static let ohMyMacSelection: (light: UInt32, dark: UInt32) = (0xE2EFFF, 0x1C426D) // 内容选中柔底色浅深色对
    static let ohMyMacSidebar: (light: UInt32, dark: UInt32) = (0xE9F1FB, 0x272C3A) // 浮空天冰侧边栏基底色浅深色对
    static let ohMyMacSidebarSelection: (light: UInt32, dark: UInt32) = (0xC3DDFF, 0x2362A5) // 侧边栏选中回退底色浅深色对
    static let ohMyMacSidebarLabel: (light: UInt32, dark: UInt32) = (0x004EA9, 0xB4DAFF) // 侧边栏激活项文字色浅深色对
    static let ohMyMacAccentBlue: (light: UInt32, dark: UInt32) = (0x005BC6, 0x80BEFF) // 品牌强调蓝色浅深色对
    static let ohMyMacPrimaryButton: (light: UInt32, dark: UInt32) = (0x0064D9, 0x0066DE) // 蓝宝石主按钮填充色浅深色对
    static let ohMyMacPrimaryButtonRT: (light: UInt32, dark: UInt32) = (0x0052B4, 0x0066DE) // 降透明蓝宝石高对比主按钮色对
    static let ohMyMacDestructiveButton: (light: UInt32, dark: UInt32) = (0xBE2D32, 0xBE2D32) // 危险操作按钮填充色对
    static let ohMyMacSafeEmerald: (light: UInt32, dark: UInt32) = (0x087344, 0x6DE6AC) // 安全与在线翡翠绿色浅深色对
    static let ohMyMacBrewAmber: (light: UInt32, dark: UInt32) = (0x935000, 0xFFC477) // 警示与提醒琥珀金色浅深色对
    static let ohMyMacDangerCoral: (light: UInt32, dark: UInt32) = (0xBD2829, 0xFF938B) // 异常与拒绝珊瑚红色浅深色对
    static let ohMyMacStoreIndigo: (light: UInt32, dark: UInt32) = (0x525BCA, 0xAEB1FF) // 工程与外观靛蓝色浅深色对
    static let ohMyMacCaskViolet: (light: UInt32, dark: UInt32) = (0x7541BC, 0xCBACFF) // AI 与扩展紫罗兰色浅深色对
    static let ohMyMacLine: (light: UInt32, dark: UInt32) = (0x24314B, 0xE4EEFF) // 细分割线基色浅深色对
    static let ohMyMacEdge: (light: UInt32, dark: UInt32) = (0x222F4E, 0xF2F7FF) // 外框描边基色浅深色对
    static let ohMyMacVeil: (light: UInt32, dark: UInt32) = (0x171E2A, 0x000000) // 模态暗幕基色浅深色对
    static let ohMyMacLineOpacity: Double = 0.105 // 细分割线透明度系数
    static let ohMyMacEdgeOpacity: Double = 0.13 // 外框描边透明度系数
}

/// 扩展 SettingsText 补充侧边栏底部实时状态跳转提示与引导步骤图标常量。
public extension SettingsText {
    static let sidebarLiveStatusHelp: String = "查看采集器健康、Bridge 通信与开发者诊断" // 侧边栏底部实时健康状态行悬停提示
    static let sidebarLiveStatusA11yFormat: String = "%@，点击前往开发者诊断" // 侧边栏底部健康行无障碍朗读模板
    static let onboardingStepSymbols = (
        workspace: "folder.fill",
        ai: "sparkles",
        privacy: "checkmark.shield.fill"
    ) // 首次启动引导三步 Hero 图标符号表
    static let localProtocolTitles = (
        ollama: "Ollama",
        openAIChat: "OpenAI Chat",
        openAIResponses: "Responses",
        anthropic: "Anthropic"
    ) // 本地与兼容模型四类协议分段栏展示标题表
    static let localProtocolSymbols = (
        ollama: "cpu",
        openAI: "network",
        responses: "arrow.triangle.branch",
        anthropic: "sparkles.rectangle.stack"
    ) // 本地与兼容模型四类协议分段栏图标符号表
    static let localProtocolPlaceholders = (
        ollama: "http://127.0.0.1:11434",
        openAIChat: "http://127.0.0.1:1234/v1",
        openAIResponses: "http://127.0.0.1:1234/v1",
        anthropic: "http://127.0.0.1:8080/v1"
    ) // 四类本地与兼容模型协议对应的端点地址占位提示表
    static let diagCategorySymbols = (
        overview: "checkmark.seal",
        comm: "arrow.left.arrow.right",
        layout: "square.grid.2x2",
        runtimeLogs: "doc.text.magnifyingglass"
    ) // 开发者诊断四段筛选器图标符号表
    static let diagRuntimeLogsTitle: String = "运行日志" // 开发者诊断运行日志分段标签标题
    static let diagOpenLogsDirButton: String = "打开日志目录" // 开发者诊断打开本地持久化日志目录按钮文案
    static let diagErrorsOnlyLabel: String = "仅警告与错误" // 开发者诊断运行日志仅筛选告警与错误开关文案
    static let diagRuntimeLogsCountFormat: String = "共 %d 条 · 滚动保留 2MB × 3" // 运行日志顶部状态栏条数与容量说明模板
    static let diagRuntimeLogsEmpty: String = "当前筛选条件下暂无运行日志" // 运行日志筛选结果为空时的占位文案
    static let bundleShortVersionKey: String = "CFBundleShortVersionString" // Info.plist 中读取应用短版本号的字典键名
    static let workspaceRemoveAlertTitle: String = "确认移除工作区目录？" // 移除授权工作区目录二次确认弹窗标题
    static let workspaceRemoveAlertMessageFormat: String = "将停止感知「%@」内的项目与 Git 状态，不会删除磁盘上的任何文件。" // 移除工作区二次确认说明模板
    static let workspaceRemoveConfirmButton: String = "确认移除" // 移除工作区二次确认破坏性按钮文案
    static let cancelButton: String = "取消" // 通用弹窗取消按钮文案
    static let aiDeleteKeyAlertTitle: String = "确认清除 Google AI Studio API Key？" // 清除云端 API Key 二次确认弹窗标题
    static let aiDeleteKeyAlertMessage: String = "清除后将从 macOS 钥匙串永久移除该密钥，使用云端 Gemini 通道前需重新填写。" // 清除 API Key 二次确认说明
    static let aiClearMemoryAlertTitle: String = "确认清空全部 AI 偏好记忆？" // 清空本地用户记忆二次确认弹窗标题
    static let aiClearMemoryAlertMessage: String = "清空后无法恢复，AI 将不再记得此前为您沉淀的个人工作台偏好。" // 清空本地用户记忆二次确认说明
    static let aiClearMemoryConfirmButton: String = "全部清空" // 清空本地用户记忆二次确认破坏性按钮文案
    static let diagRefreshButton: String = "刷新诊断" // 开发者诊断顶栏刷新快照按钮文案
    static let diagCopyRowButton: String = "复制" // 单条诊断日志展开后右侧复制按钮文案
    static let diagCopiedRowButton: String = "已复制" // 单条诊断日志复制成功反馈文案
    static let diagExpandLabel: String = "展开" // 诊断日志行展开详情提示文案
    static let diagCollapseLabel: String = "收起" // 诊断日志行收起详情提示文案
    static let onboardingSkipButton: String = "跳过" // 首次启动引导左下角跳过引导按钮文案
    static let onboardingOpenAISettingsButton: String = "前往 AI 设置配置…" // 引导第二步直达 AI 设置页完善通道配置的按钮文案
    static let onboardingPermissionsSectionTitle: String = "关键系统权限当前状态" // 引导第三步关键权限概览分组标题
    static let onboardingOpenPermissionsButton: String = "前往系统权限页…" // 引导第三步跳转设置权限分页按钮文案
    static let onboardingCompletionHintFormat: String = "配置已就绪 · 随时按 %@ 呼出 SmartDesktop" // 引导完成后浮现的快捷唤起轻提示文案模板
    static let onboardingCompletionDismissButton: String = "好的" // 引导完成快捷提示条关闭按钮文案
    static let sensingRefreshedNotice: String = "已触发本地信号采集刷新。" // 本地感知刷新反馈提示
    static let appearanceRefreshedNotice: String = "已同步最新系统外观与壁纸状态。" // 外观状态刷新反馈提示
}
