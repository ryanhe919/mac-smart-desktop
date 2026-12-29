// 定义 SmartDesktopActions 受控安全动作模块的白名单、编辑器映射与脚本模板常量。
import Foundation

/// 受控安全动作执行模块使用的统一常量集合。
public enum ActionsConstants {
    public static let allowedURLSchemes: Set<String> = ["http", "https"] // 浏览器跳转动作允许的协议白名单
    public static let maxURLCharacterLength: Int = 2048 // 允许打开网址的最大字符长度
    public static let maxClipboardTextLength: Int = 16_384 // 允许写入剪贴板文本的最大字符长度
    public static let pathRootPrefix: String = "/" // 合法本机绝对路径必须具备的根前缀
    public static let forbiddenPathCharacters: Set<Character> = ["\u{0000}", "\n", "\r"] // 路径与脚本边界严禁包含的控制字符集合
    public static let defaultEditorBundleId: String = "com.microsoft.VSCode" // 默认代码编辑器应用包标识
    public static let iTerm2BundleId: String = "com.googlecode.iterm2" // iTerm2 终端应用包标识
    public static let terminalBundleId: String = "com.apple.Terminal" // iTerm2 未安装时的系统终端回退包标识
    public static let chromeBundleId: String = "com.google.Chrome" // Google Chrome 浏览器应用包标识
    public static let editorBundleIdsByKey: [String: String] = [
        "cursor": "com.todesktop.230313mzl4w4u92",
        "vscode": "com.microsoft.VSCode",
        "code": "com.microsoft.VSCode",
        "windsurf": "com.exafunction.windsurf",
        "zed": "dev.zed.Zed",
        "xcode": "com.apple.dt.Xcode",
    ] // 常用编辑器简称到 macOS 应用包标识的映射表
    public static let editorProbeOrder: [String] = [
        "com.todesktop.230313mzl4w4u92",
        "com.microsoft.VSCode",
        "dev.zed.Zed",
        "com.apple.dt.Xcode",
    ] // 未显式指定编辑器时按优先级探测本机应用的顺序
    public static let shellSingleQuote: String = "'" // POSIX Shell 单引号转义目标字符
    public static let shellEscapedSingleQuote: String = "'\\''" // POSIX Shell 单引号安全闭合转义序列
    public static let appleScriptBackslash: String = "\\" // AppleScript 字符串中的反斜杠字符
    public static let appleScriptEscapedBackslash: String = "\\\\" // AppleScript 字符串中转义后的反斜杠
    public static let appleScriptDoubleQuote: String = "\"" // AppleScript 字符串中的双引号字符
    public static let appleScriptEscapedDoubleQuote: String = "\\\"" // AppleScript 字符串中转义后的双引号
    public static let cdCommandPrefix: String = "cd -- " // 终端安全切换工作目录的命令前缀
    public static let iTerm2CommandPlaceholder: String = "__SD_CD_COMMAND__" // iTerm2 脚本模板中目录切换命令占位符
    public static let iTerm2OpenScriptTemplate: String = """
    tell application "iTerm2"
        activate
        if (count of windows) = 0 then
            create window with default profile
            tell current session of current window
                write text "__SD_CD_COMMAND__"
            end tell
        else
            tell current window
                create tab with default profile
                tell current session
                    write text "__SD_CD_COMMAND__"
                end tell
            end tell
        end if
    end tell
    """ // 激活或新建 iTerm2 标签页并安全切换工作目录的 AppleScript 模板
    public static let appleScriptErrorMessageKey: String = "NSAppleScriptErrorMessage" // AppleScript 报错字典描述键名
}
