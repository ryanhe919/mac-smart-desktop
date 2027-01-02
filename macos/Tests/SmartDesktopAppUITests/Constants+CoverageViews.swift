// 扩展 AppUITestConstants 定义视图、弹窗、设置与控制器覆盖率测试共用的统一常量。
import CoreGraphics
import Foundation

/// 扩展原生外壳测试常量以集中管理 CoverageViews 系列测试套件使用的夹具参数。
extension AppUITestConstants {
    static let covViewRenderWidth: CGFloat = 780 // 离屏渲染 SwiftUI 视图的标准容器宽度
    static let covViewRenderHeight: CGFloat = 920 // 离屏渲染 SwiftUI 视图的标准容器高度
    static let covRowBandTolerancePx: CGFloat = 12 // 区分同一水平操作行与跨行按钮的垂直中心坐标容差
    static let covViewOffscreenOrigin: CGFloat = -12_000 // 离屏原生宿主窗口坐标原点
    static let covViewRunLoopTickSeconds: TimeInterval = 0.012 // 单次离屏渲染事件循环推进时长（秒）
    static let covViewAsyncPollIntervalNs: UInt64 = 15_000_000 // 异步状态收敛轮询间隔（纳秒）
    static let covViewAsyncPollMaxAttempts: Int = 80 // 异步状态收敛最大轮询次数
    static let covDebounceWaitNs: UInt64 = 420_000_000 // 设置窗口重激活权限刷新防抖等待时长（纳秒）
    static let covShortSleepNs: UInt64 = 1_000 // 极短默认轮询休眠验证时长（纳秒）

    static let covPresetAuthor: String = "QA Architect" // 方案导入导出测试夹具署名
    static let covPresetDescription: String = "完整液态玻璃桌面方案说明" // 方案导入导出测试夹具描述
    static let covPresetVersion: String = "0.5.0" // 方案导入导出测试来源应用版本
    static let covPresetCustomName: String = "自定义工作台方案" // 方案导出弹窗预填自定义名称
    static let covPresetRenamedName: String = "重命名后桌面方案" // 本地方案重命名测试目标名称
    static let covPresetLocalIdOne: String = "local-preset-01" // 第一套本地方案摘要唯一标识
    static let covPresetLocalIdTwo: String = "local-preset-02" // 第二套本地方案摘要唯一标识
    static let covPresetSmallBytes: Int64 = 12_800 // 触发 KB 体积格式化的本地方案字节数
    static let covPresetLargeBytes: Int64 = 2_621_440 // 触发 MB 体积格式化的本地方案字节数
    static let covPresetUpdatedAtMs: Int64 = 1_798_600_000_000 // 本地方案更新时间毫秒时间戳
    static let covPresetExportedFileName: String = "exported-demo.sdpreset" // 模拟导出方案目标文件名
    static let covPresetBlockedReason: String = "禁止调用外联网络接口" // 组件安全审计拦截原因样本
    static let covPresetPluginBlockedReason: String = "源码包含不安全内存操作" // 插件安全审计拦截原因样本
    static let covPresetErrorMessage: String = "模拟方案落盘失败" // 方案视图模型异常路径测试错误文案
    static let covPresetAccentOverrideHex: String = "#FF6B35" // 迷你预览单卡自定义强调色十六进制

    static let covPluginIdRunning: String = "plugin-running" // 运行中 Rust 插件测试标识
    static let covPluginIdPending: String = "plugin-pending" // 待批准 Rust 插件测试标识
    static let covPluginIdStopped: String = "plugin-stopped" // 已停用 Rust 插件测试标识
    static let covPluginIdCompileErr: String = "plugin-compile-err" // 编译失败 Rust 插件测试标识
    static let covPluginIdRuntimeErr: String = "plugin-runtime-err" // 运行报错 Rust 插件测试标识
    static let covPluginIdAppended: String = "plugin-appended" // 列表外新增替换插件测试标识
    static let covPluginRustcVersion: String = "rustc 1.84.0" // 工具链测试 rustc 版本字符串
    static let covPluginCargoVersion: String = "cargo 1.84.0" // 工具链测试 cargo 版本字符串
    static let covPluginRustcPath: String = "/Users/qa-tester/.rustup/bin/rustc" // 工具链测试 rustc 路径
    static let covPluginCargoPath: String = "/Users/qa-tester/.rustup/bin/cargo" // 工具链测试 cargo 路径
    static let covPluginDiagnosticMsg: String = "缺少 Xcode Command Line Tools 链接器" // 工具链诊断告警样本
    static let covPluginCacheKBBytes: Int64 = 4_096 // 触发托管缓存 KB 格式化的字节数
    static let covPluginCacheMBBytes: Int64 = 18_874_368 // 触发托管缓存 MB 格式化的字节数
    static let covPluginErrorMsg: String = "插件宿主服务暂不可用" // 插件操作异常测试文案
    static let covPluginLastError: String = "exit code 101: panic at main.rs:12" // 插件运行错误展示文案
    static let covPluginNoticeText: String = "已扫描并刷新本地插件列表" // 插件列表顶部提示文案

    static let covDiagSummaryText: String = "SmartDesktop Diagnostics Report" // 诊断导出摘要测试文案
    static let covDiagNoticeText: String = "已复制脱敏诊断摘要" // 诊断分页顶部操作确认提示横幅文案
    static let covDiagReviewPassScore: Int = 92 // 诊断审校通过高分样本
    static let covDiagReviewWarnScore: Int = 61 // 诊断审校偏低告警分样本
    static let covDiagTimestampMs: Int64 = 1_798_610_000_000 // 诊断日志毫秒时间戳基线
    static let covDiagDurationMs: Int = 48 // 诊断通信耗时毫秒数

    static let covDisplayPrimaryId: UInt32 = 101 // 测试主显示器硬件标识
    static let covDisplayExternalId: UInt32 = 202 // 测试外接显示器硬件标识
    static let covDisplayMissingId: UInt32 = 999 // 测试已断开外接显示器硬件标识
    static let covDisplayPrimaryName: String = "Built-in Retina Display" // 测试主显示器名称
    static let covDisplayExternalName: String = "Studio Display" // 测试外接显示器名称
    static let covLaunchNoticeText: String = "请在系统设置登录项中批准 SmartDesktop" // 登录项待批准内联提示文案

    static let covUpdateVersion: String = "0.9.5" // 软件更新测试目标新版本号
    static let covUpdateTag: String = "v0.9.5" // 软件更新测试 Git 标签名
    static let covUpdateSizeBytes: Int64 = 42_991_616 // 软件更新测试安装包体积字节数
    static let covUpdateSHA256: String = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef" // 软件更新测试安装包校验和
    static let covUpdateReleaseURL: String = "https://github.com/smartdesktop/releases/v0.9.5" // 软件更新测试发布页地址
    static let covUpdateAssetURL: String = "https://github.com/smartdesktop/releases/download/v0.9.5/SmartDesktop.zip" // 软件更新测试压缩包下载地址
    static let covUpdateMarkdownNotes: String = "## 新增特性\n- 支持液态玻璃方案导入\n- 修复多屏切换闪烁" // 软件更新测试 Markdown 发布说明
    static let covUpdateFailMessage: String = "网络连接超时，无法获取更新清单" // 软件更新失败状态错误文案
    static let covUpdateDownloadProgress: Double = 0.64 // 软件更新下载进度条测试比例

    static let covMemoryKeyOne: String = "work_style" // 第一条 AI 用户记忆键名
    static let covMemoryValOne: String = "偏好紧凑等宽监控面板" // 第一条 AI 用户记忆内容
    static let covMemoryKeyTwo: String = "theme_pref" // 第二条 AI 用户记忆键名
    static let covMemoryValTwo: String = "晚间自动切换深色玻璃" // 第二条 AI 用户记忆内容
    static let covMemoryNoticeText: String = "已从本地 SQLite 删除记忆" // AI 记忆卡片内联反馈文案
    static let covWallpaperNoticeText: String = "已恢复上一张桌面壁纸" // 壁纸卡片内联反馈文案

    static let covFakeBundleIdMissing: String = "com.smartdesktop.qa.nonexistent.app" // 不存在应用包标识用于零弹窗探测测试
    static let covFDASentinelRelPath: String = "Library/Application Support/com.apple.TCC/TCC.db" // 模拟完全磁盘访问哨兵文件相对路径
    static let covFolderPermDeniedMode: Int = 0o000 // 目录只读拒绝探测测试权限掩码
    static let covFolderPermWritableMode: Int = 0o755 // 目录权限恢复掩码以便安全清理
    static let covGeminiTestKey: String = "AIzaSyCoverageTestKey0001" // 设置控制器测试转发的模拟云端密钥
    static let covTempDirPrefix: String = "smartdesktop-cov-views-" // CoverageViews 临时目录前缀
    static let covMiniPreviewCompactHeight: CGFloat = 68 // 迷你网格预览紧凑模式测试高度
    static let covMiniPreviewLargeHeight: CGFloat = 180 // 迷你网格预览大图模式测试高度
    static let covThemeLightLuminance: Double = 0.84 // 浅色主题测试壁纸亮度
    static let covThemeDarkLuminance: Double = 0.16 // 深色主题测试壁纸亮度
    static let covThemeAccentLightHex: String = "#007AFF" // 浅色主题强调色十六进制
    static let covThemeAccentDarkHex: String = "#0A84FF" // 深色主题强调色十六进制
    static let covWorkspaceExtraPath: String = "/Users/qa-tester/Projects/SmartDesktopExtra" // 引导向导与设置控制器测试附加工作区路径
}
