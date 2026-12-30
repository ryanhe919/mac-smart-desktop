// 扩展 AppConstants 并收口开机自启、一键隐身、多屏策略与菜单栏增强所需全部常量。
import CoreGraphics
import Foundation

/// 扩展 AppConstants 定义隐身热键标识、多屏属性键、开机自启提示与菜单栏新增文案常量。
public extension AppConstants {
    static let stealthHotKeyIdentifier: UInt32 = 2 // Carbon 全局一键隐身热键唯一数值标识
    static let screenNumberDeviceDescriptionKey: String = "NSScreenNumber" // NSScreen 查询显示器编号的键名
    static let appBundleExtension: String = "app" // 合法 macOS 应用程序包扩展名
    static let launchAtLoginRequiresAppBundleMessage: String =
        "请在打包后的 SmartDesktop.app 中开启「登录时自动启动」。" // 非应用包调试环境启用开机自启时的提示文案
    static let launchAtLoginRequiresApprovalMessage: String =
        "请前往「系统设置 → 登录项」允许 SmartDesktop 登录时自动启动。" // 系统要求用户手动批准登录项时的提示文案
    static let launchAtLoginFailedPrefix: String = "无法更新登录时自动启动状态：" // 系统登录项调用失败前缀文案
    static let statusBarSymbolHidden: String = "eye.slash" // 画布处于隐身态时的菜单栏状态图标名称
    static let menuTitleStealthHide: String = "一键隐身" // 画布可见时的菜单栏隐身条目基础标题
    static let menuTitleStealthShow: String = "恢复显示桌面" // 画布隐身时的菜单栏恢复条目基础标题
    static let menuTitleWithShortcutFormat: String = "%@（%@）" // 菜单项附加快捷键提示的展示格式模板
    static let menuTitleOpenDrawer: String = "打开历史收纳抽屉" // 菜单栏打开历史收纳抽屉条目文案
    static let menuTitleEnterEditMode: String = "编辑桌面布局" // 菜单栏进入桌面布局编辑模式条目文案
    static let keycapLetterH: String = "H" // 隐身快捷键物理键帽字母 H 展示文本
    static let briefStartupDebounceNanos: UInt64 = 1_500_000_000 // 首轮感知信号落稳后触发 AI 简报的 1.5 秒去抖
    static let briefPeriodicCheckIntervalNanos: UInt64 = 1_200_000_000_000 // 桌面可见时保鲜检查简报与日期的 20 分钟周期
    static let briefWakeRefreshThresholdMs: Int64 = 900_000 // 短休眠唤醒后独立刷新简报的 15 分钟休眠阈值
    static let briefSignificantChangeDebounceNanos: UInt64 = 30_000_000_000 // 重大上下文切换后触发 AI 简报的 30 秒去抖
    static let briefMinRefreshIntervalMs: Int64 = 180_000 // 自动触发 AI 简报刷新之间的最短 3 分钟冷却间隔
    static let autoPlanCooldownRetryBufferMs: Int64 = 1_000 // 自动排版冷却结束补算重试的 1 秒安全缓冲
}

/// 定义通用设置页新增启动、隐身隐私与多显示器布局分组的文案、图标及布局常量。
public enum ConvenienceSettingsText {
    public static let startupPrivacyHeader: String = "启动与隐私控制" // 通用页开机自启与隐私隐身分段标题
    public static let displayHeader: String = "多显示器布局" // 通用页多显示器与 HUD 跟随分段标题
    public static let launchAtLoginTitle: String = "登录时自动启动" // 开机自启开关行标题
    public static let launchAtLoginSub: String = "登录 macOS 后自动在后台常驻启动 SmartDesktop" // 开机自启副标题
    public static let stealthHotKeyTitle: String = "一键隐身快捷键" // 一键隐身热键配置行标题
    public static let stealthHotKeySub: String = "任意时刻瞬时隐藏或恢复整个桌面画布与浮层" // 一键隐身热键副标题
    public static let autoHideMirroringTitle: String = "外接镜像/投屏时自动隐身" // 镜像自动隐身开关行标题
    public static let autoHideMirroringSub: String = "检测到屏幕镜像投屏时自动隐藏桌面组件，断开后自动恢复" // 镜像隐身副标题
    public static let preferredDisplayTitle: String = "桌面画布显示器" // 桌面画布绑定显示器行标题
    public static let preferredDisplaySub: String = "指定桌面组件常驻屏幕，拔出外接屏时自动回退主显示器" // 桌面显示器副标题
    public static let hudFollowsMouseTitle: String = "HUD 跟随鼠标所在屏幕" // HUD 跟随鼠标开关行标题
    public static let hudFollowsMouseSub: String = "呼出智能指令栏与历史抽屉时自动对齐当前光标所在显示器" // HUD 跟随副标题
    public static let displayPrimaryOption: String = "主显示器（自动）" // 多屏选择器默认自动主显示器选项文案
    public static let displayDisconnectedFormat: String = "已断开显示器 (#%u)" // 已记录外接屏断开时的选择器占位格式
    public static let stealthSelectedSuffix: String = "，已选中" // 隐身快捷键弹出面板已选中无障碍后缀
    public static let symbolLaunchAtLogin: String = "power.circle.fill" // 开机自启行 SF Symbol 名称
    public static let symbolStealthHotKey: String = "eye.slash.fill" // 一键隐身快捷键行 SF Symbol 名称
    public static let symbolAutoHideMirroring: String = "rectangle.on.rectangle.slash" // 镜像自动隐身行图标名
    public static let symbolPreferredDisplay: String = "display" // 桌面画布显示器行 SF Symbol 名称
    public static let symbolHUDFollowsMouse: String = "cursorarrow.motionlines" // HUD 跟随鼠标行 SF Symbol 名称
    public static let symbolWarningNotice: String = "exclamationmark.triangle.fill" // 轻量失败提示告警图标名
    public static let symbolChevronUpDown: String = "chevron.up.chevron.down" // 快捷键弹出选择器上下箭头图标名
    public static let symbolCheckmark: String = "checkmark" // 快捷键弹出选择器选中对勾图标名
    public static let displayPickerWidth: CGFloat = 176 // 桌面画布显示器下拉选择器固定宽度
    public static let stealthPopoverMinWidth: CGFloat = 196 // 隐身快捷键预设弹出面板最小宽度
    public static let popoverSelectedBackgroundOpacity: Double = 0.10 // 快捷键弹出菜单选中项背景高亮透明度
    public static let openLoginItemsButton: String = "打开登录项设置" // 登录项待批准提示行跳转系统设置按钮文案
}
