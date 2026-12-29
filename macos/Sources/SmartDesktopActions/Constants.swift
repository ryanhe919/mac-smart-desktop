// 定义 SmartDesktopActions 受控安全动作模块的基础白名单与边界常量。
import Foundation

/// 受控安全动作执行模块使用的统一常量集合。
public enum ActionsConstants {
    public static let allowedURLSchemes: Set<String> = ["http", "https"] // 浏览器跳转动作允许的协议白名单
    public static let maxURLCharacterLength: Int = 2048 // 允许打开网址的最大字符长度
    public static let maxClipboardTextLength: Int = 16_384 // 允许写入剪贴板文本的最大字符长度
    public static let defaultEditorBundleId: String = "com.microsoft.VSCode" // 默认代码编辑器应用包标识
    public static let iTerm2BundleId: String = "com.googlecode.iterm2" // iTerm2 终端应用包标识
    public static let chromeBundleId: String = "com.google.Chrome" // Google Chrome 浏览器应用包标识
}
