// 扩展 AppUITestConstants 定义双热键、多屏窗口、镜像隐身、状态栏与开机自启测试常量。
import CoreGraphics
import Foundation

/// 扩展原生外壳测试常量以收口第一批优化 App 层交互与状态机测试夹具常量。
extension AppUITestConstants {
    static let unknownHotKeyIdentifier: UInt32 = 999 // 应被 GlobalHotKeyController 静默忽略的未知热键编号
    static let primaryScreenId: UInt32 = 1001 // 多屏窗口测试主显示器标识
    static let externalScreenId: UInt32 = 2002 // 多屏窗口测试外接显示器标识
    static let primaryScreenName: String = "Built-in Retina Display" // 多屏测试主显示器名称
    static let externalScreenName: String = "Pro Display XDR" // 多屏测试外接显示器名称
    static let primaryFrameWidth: Double = 1440.0 // 多屏测试主显示器总宽度
    static let primaryFrameHeight: Double = 900.0 // 多屏测试主显示器总高度
    static let primaryVisibleMinY: Double = 40.0 // 多屏测试主显示器可用区底缘坐标
    static let primaryVisibleHeight: Double = 835.0 // 多屏测试主显示器可用区高度
    static let externalOriginX: Double = 1440.0 // 多屏测试外接显示器水平起始坐标
    static let externalFrameWidth: Double = 1920.0 // 多屏测试外接显示器总宽度
    static let externalFrameHeight: Double = 1080.0 // 多屏测试外接显示器总高度
    static let externalVisibleHeight: Double = 1055.0 // 多屏测试外接显示器可用区高度
    static let cursorOnExternalX: CGFloat = 2100.0 // 位于外接显示器内部的光标横坐标
    static let cursorOnExternalY: CGFloat = 520.0 // 位于外接显示器内部的光标纵坐标
    static let cursorOnPrimaryX: CGFloat = 500.0 // 位于主显示器内部的光标横坐标
    static let cursorOnPrimaryY: CGFloat = 420.0 // 位于主显示器内部的光标纵坐标
    static let statusItemMirrorPropertyName: String = "statusItem" // StatusBarController 内部状态栏句柄反射属性名
    static let expectedStealthHideOptionShiftH: String = "一键隐身（⌥⇧H）" // 可见态 Option+Shift+H 菜单预期文案
    static let expectedStealthHideControlOptionH: String = "一键隐身（⌃⌥H）" // 可见态 Control+Option+H 菜单预期文案
    static let expectedStealthShowCommandShiftH: String = "恢复显示桌面（⌘⇧H）" // 隐身态 Command+Shift+H 菜单预期文案
    static let expectedStealthHideDisabled: String = "一键隐身" // 可见态禁用隐身热键时的无括号预期文案
    static let expectedStealthShowDisabled: String = "恢复显示桌面" // 隐身态禁用隐身热键时的无括号预期文案
    static let fullWidthOpenParenthesis: String = "（" // 菜单栏快捷键后缀使用的中文左括号分隔符
    static let bridgeEventKindKey: String = "kind" // 桥接事件封包类型顶层键名
    static let bridgeEventTopicKey: String = "topic" // 桥接事件主题顶层键名
    static let bridgeEventTimestampKey: String = "ts" // 桥接事件毫秒时间戳顶层键名
    static let bridgeEventPayloadKey: String = "payload" // 桥接事件载荷顶层键名
    static let canvasCommandPayloadKey: String = "command" // 画布控制指令载荷字段键名
    static let expectedCanvasCommandEventKeys: Set<String> = [
        "kind",
        "topic",
        "payload",
        "ts",
    ] // canvas.command 推送事件封包允许的唯一顶层字段集合
    static let expectedClockTimestampMs: Int64 = 1_798_516_800_000 // BridgeRouter 固定时钟预期毫秒时间戳
    static let expectedPreferenceCommitCount: Int = 4 // 四项便利性偏好逐项更新后的预期有效提交次数
    static let escapeKeyCharacter: String = "\u{1B}" // 构造 Escape 键盘测试事件使用的 ASCII ESC 字符
    static let launchAtLoginCustomFailureMsg: String = "系统登录项注册被拒绝" // 开机自启切换失败测试领域错误文案
    static let launchAtLoginNSErrorDomain: String = "LaunchAtLoginTestError" // 开机自启通用错误域标识
    static let launchAtLoginNSErrorCode: Int = 500 // 开机自启通用错误码
    static let launchAtLoginNSErrorDesc: String = "SMAppService unavailable" // 开机自启通用错误描述文案
}
