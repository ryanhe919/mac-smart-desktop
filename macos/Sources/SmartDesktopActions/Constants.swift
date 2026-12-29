// 定义 SmartDesktopActions 受控安全动作模块的白名单、编辑器映射与转义常量。
import Foundation

/// 受控安全动作执行模块使用的统一常量集合。
public enum ActionsConstants {
    public static let allowedURLSchemes: Set<String> = ["http", "https"] // 浏览器跳转动作允许的协议白名单
    public static let maxURLCharacterLength: Int = 2048 // 允许打开网址的最大字符长度
    public static let maxClipboardTextLength: Int = 16384 // 允许写入剪贴板文本的最大字符长度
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
    public static let osascriptExecutablePath: String = "/usr/bin/osascript" // 系统 AppleScript 执行器绝对路径
    public static let osascriptScriptFlag: String = "-e" // osascript 传入静态脚本文本的参数标志
    public static let osascriptArgSeparator: String = "--" // osascript 分隔脚本选项与参数列表的边界标志
    public static let tabReuseTimeoutSeconds: TimeInterval = 3.0 // 智能复用已有标签页的 AppleScript 执行超时秒数
    public static let tabReuseFocusedToken: String = "FOCUSED" // AppleScript 命中并聚焦已有标签页时的约定返回值
    public static let iTerm2LogLabel: String = "iTerm2" // iTerm2 标签页复用日志标识名
    public static let chromeLogLabel: String = "Chrome" // Google Chrome 标签页复用日志标识名
    public static let quickLookHostFrameSize: CGFloat = 1 // 承载 Quick Look 响应链的隐形宿主窗口边长像素
    public static let quickLookHostOriginOffset: CGFloat = -10000 // 隐形 Quick Look 宿主窗口的离屏坐标偏移量
    public static let quickLookFallbackFailureMessage: String = "Failed previewing file" // 只读预览回退失败错误描述
    public static let iTerm2FocusTabAppleScript: String = """
    on stripTrailingSlash(rawPath)
        set p to rawPath as text
        repeat while (length of p) > 1 and (character -1 of p) is "/"
            set p to text 1 thru -2 of p
        end repeat
        return p
    end stripTrailingSlash
    on run argv
        if (count of argv) < 1 then return "NOT_FOUND"
        set targetPath to my stripTrailingSlash(item 1 of argv)
        if targetPath is "/" then
            set targetPrefix to "/"
        else
            set targetPrefix to targetPath & "/"
        end if
        tell application "iTerm2"
            repeat with matchPhase from 1 to 2
                repeat with w in windows
                    repeat with t in tabs of w
                        repeat with s in sessions of t
                            try
                                tell s to set sessionPath to variable named "path"
                                if sessionPath is not missing value and sessionPath is not "" then
                                    set normalizedPath to my stripTrailingSlash(sessionPath)
                                    set matched to false
                                    if matchPhase is 1 then
                                        set matched to (normalizedPath is targetPath)
                                    else
                                        set matched to (normalizedPath starts with targetPrefix)
                                    end if
                                    if matched then
                                        select t
                                        select s
                                        select w
                                        activate
                                        return "FOCUSED"
                                    end if
                                end if
                            end try
                        end repeat
                    end repeat
                end repeat
            end repeat
        end tell
        return "NOT_FOUND"
    end run
    """ // 经 argv 接收已校验路径并在 iTerm2 中优先精确匹配、次选子目录前缀聚焦会话的静态只读 AppleScript
    public static let chromeFocusTabAppleScript: String = """
    on stripTrailingSlash(rawText)
        set s to rawText as text
        repeat while (length of s) > 1 and (character -1 of s) is "/"
            set s to text 1 thru -2 of s
        end repeat
        return s
    end stripTrailingSlash
    on stripQueryAndFragment(rawURL)
        set u to rawURL as text
        set cutPos to length of u
        repeat with delim in {"?", "#"}
            set dPos to offset of (delim as text) in u
            if dPos > 0 and (dPos - 1) < cutPos then
                set cutPos to dPos - 1
            end if
        end repeat
        if cutPos < 1 then return ""
        return my stripTrailingSlash(text 1 thru cutPos of u)
    end stripQueryAndFragment
    on splitURLParts(rawURL)
        set u to rawURL as text
        set sepPos to offset of "://" in u
        if sepPos is 0 then return {"", "", "", ""}
        set schemePart to text 1 thru (sepPos - 1) of u
        set afterScheme to text (sepPos + 3) thru -1 of u
        set authEnd to length of afterScheme
        repeat with delim in {"/", "?", "#"}
            set dPos to offset of (delim as text) in afterScheme
            if dPos > 0 and (dPos - 1) < authEnd then
                set authEnd to dPos - 1
            end if
        end repeat
        if authEnd < 1 then return {"", "", "", ""}
        set authPart to text 1 thru authEnd of afterScheme
        if authEnd < (length of afterScheme) then
            set suffixPart to text (authEnd + 1) thru -1 of afterScheme
        else
            set suffixPart to ""
        end if
        if authPart starts with "[" then
            set closePos to offset of "]" in authPart
            if closePos > 0 then
                set hostPart to text 1 thru closePos of authPart
                if closePos < (length of authPart) then
                    set portPart to text (closePos + 1) thru -1 of authPart
                else
                    set portPart to ""
                end if
            else
                set hostPart to authPart
                set portPart to ""
            end if
        else
            set colonPos to offset of ":" in authPart
            if colonPos > 0 then
                set hostPart to text 1 thru (colonPos - 1) of authPart
                set portPart to text colonPos thru -1 of authPart
            else
                set hostPart to authPart
                set portPart to ""
            end if
        end if
        return {schemePart, hostPart, portPart, suffixPart}
    end splitURLParts
    on isLoopbackHost(hostPart)
        return (hostPart is "localhost") or (hostPart is "127.0.0.1") or (hostPart is "[::1]")
    end isLoopbackHost
    on normalizeURLParts(rawURL)
        set parts to my splitURLParts(rawURL)
        set schemePart to item 1 of parts
        set hostPart to item 2 of parts
        set portPart to item 3 of parts
        set suffixPart to item 4 of parts
        if schemePart is "" then return {"", "", "", false}
        set loopbackFlag to my isLoopbackHost(hostPart)
        if loopbackFlag then
            set normalizedHost to "localhost"
        else
            set normalizedHost to hostPart
        end if
        set normalizedOrigin to schemePart & "://" & normalizedHost & portPart
        set fullURL to my stripTrailingSlash(normalizedOrigin & suffixPart)
        set baseURL to my stripQueryAndFragment(fullURL)
        return {fullURL, baseURL, normalizedOrigin, loopbackFlag}
    end normalizeURLParts
    on run argv
        if (count of argv) < 1 then return "NOT_FOUND"
        set targetParts to my normalizeURLParts(item 1 of argv)
        set targetFull to item 1 of targetParts
        set targetBase to item 2 of targetParts
        set targetOrigin to item 3 of targetParts
        set targetLoopback to item 4 of targetParts
        if targetFull is "" then return "NOT_FOUND"
        if targetLoopback then
            set maxPhase to 3
        else
            set maxPhase to 2
        end if
        tell application "Google Chrome"
            repeat with matchPhase from 1 to maxPhase
                repeat with w in windows
                    set tabIndex to 0
                    repeat with t in tabs of w
                        set tabIndex to tabIndex + 1
                        try
                            set tabURL to URL of t
                            if tabURL is not missing value and tabURL is not "" then
                                set tabParts to my normalizeURLParts(tabURL)
                                set matched to false
                                if matchPhase is 1 then
                                    set matched to ((item 1 of tabParts) is targetFull)
                                else if matchPhase is 2 then
                                    set matched to ((item 2 of tabParts) is targetBase)
                                else
                                    set matched to ((item 3 of tabParts) is targetOrigin)
                                end if
                                if matched then
                                    try
                                        if minimized of w is true then set minimized of w to false
                                    end try
                                    set active tab index of w to tabIndex
                                    set index of w to 1
                                    activate
                                    return "FOCUSED"
                                end if
                            end if
                        end try
                    end repeat
                end repeat
            end repeat
        end tell
        return "NOT_FOUND"
    end run
    """ // 经 argv 接收链接并归一化环回主机、分阶段精确/去参路径/同源端口聚焦 Chrome 标签页并还原最小化窗口的静态脚本
}
