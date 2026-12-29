// 定义 SmartDesktopActionsTests 安全边界守卫与编辑器优先级单测使用的统一常量。
import Foundation

/// 受控安全动作单元测试模块使用的常量集合。
enum ActionsTestConstants {
    static let tempSandboxPrefix: String = "smartdesktop-actions-test-" // 路径守卫测试临时目录前缀
    static let authorizedDirName: String = "authorized-workspace" // 授权工作区根目录名称
    static let nestedProjectName: String = "app-repo" // 授权工作区内合法项目子目录名称
    static let outsideDirName: String = "outside-secret" // 授权根目录之外用于测试越界的目录名称
    static let regularFileName: String = "README.md" // 合法常规文件测试名称
    static let secretFileName: String = "secret.txt" // 位于授权根目录之外的目标文件名称
    static let symlinkDirName: String = "escape-dir-link" // 指向授权根目录外目录的符号链接名称
    static let symlinkFileName: String = "escape-file-link" // 指向授权根目录外文件的符号链接名称
    static let missingPathSuffix: String = "/does-not-exist-anywhere" // 验证不存在路径返回 actionFailed 的后缀
    static let sampleFileContent: String = "safe content" // 临时测试常规文件写入正文

    static let relativePath: String = "relative/path/to/repo" // 非法相对路径测试负例
    static let dotDotRelativePath: String = "../outside-secret" // 相对向上穿越路径测试负例
    static let nullBytePath: String = "/tmp/safe\u{0000}evil" // 含空字节控制字符的非法路径负例
    static let newlinePath: String = "/tmp/safe\n/etc/passwd" // 含换行控制字符的非法路径负例
    static let carriageReturnPath: String = "/tmp/safe\r/etc/passwd" // 含回车控制字符的非法路径负例

    static let validHTTPURL: String = "http://localhost:5173/dashboard" // 合法本地 HTTP 网址正例
    static let validHTTPSURL: String = "https://github.com/smartdesktop/smartdesktop" // 合法 HTTPS 网址正例
    static let fileSchemeURL: String = "file:///etc/passwd" // 禁止的 file 协议网址负例
    static let javascriptSchemeURL: String = "javascript:alert(1)" // 禁止的 javascript 协议网址负例
    static let missingHostURL: String = "https:///only-path" // 缺少主机名的非法网址负例
    static let newlineURL: String = "https://example.com/a\nb" // 含换行控制字符的非法网址负例
    static let urlOverflowPaddingChar: Character = "a" // 构造超长 URL 负例的填充字符

    static let sampleCopyText: String = "http://localhost:5173" // 合法剪贴板复制文本正例
    static let clipboardOverflowChar: Character = "z" // 构造超长剪贴板文本负例的填充字符
    static let rawPosixPath: String = "/Users/dev/O'Brien's App/src" // 含单引号待转义的 POSIX 路径样例
    static let expectedPosixPath: String = "'/Users/dev/O'\\''Brien'\\''s App/src'" // POSIX 单引号安全转义预期结果
    static let rawAppleScriptText: String = "cd \"My\\Repo\"" // 含双引号与反斜杠待转义的 AppleScript 文本样例
    static let expectedAppleScriptText: String = "cd \\\"My\\\\Repo\\\"" // AppleScript 字符串安全转义预期结果

    static let explicitEditorId: String = "zed" // 动作显式指定的编辑器偏好标识
    static let preferredEditorId: String = "cursor" // 用户全局设置的默认编辑器偏好标识

    static let forbiddenWriteTextToken: String = "write text" // iTerm2 静态只读脚本严禁包含的写命令片段
    static let expectedArgvEntryToken: String = "on run argv" // 零注入静态 AppleScript 必须声明的参数入口
    static let sampleProjectWithInjectionChars: String = "/tmp/O'Brien \"App\" $(id)" // 含单双引号与命令替换字符的项目路径样本
    static let sampleLocalhostURLWithQuery: String = "http://localhost:5173/panel?q=\"a\"&x=$(id)" // 含引号与特殊字符的网址样本
    static let sampleQuickLookFilePath: String =
        "/tmp/smartdesktop-preview/../smartdesktop-preview/demo.pdf" // 含未规范化段的预览文件样本
    static let sampleQuickLookSecondFilePath: String =
        "/tmp/smartdesktop-preview/second-diagram.png" // 验证已可见 Quick Look 面板切换文件的第二文件样本
    static let sampleQuickLookErrorMessage: String = "mock quick look failed" // Mock Quick Look 抛出错误验证透传的文案
    static let focusedStdoutWithNewline: String = "FOCUSED\n" // AppleScript 命中聚焦标签页时的标准输出样本
    static let notFoundStdout: String = "NOT_FOUND\n" // AppleScript 未命中已有标签页时的标准输出样本
    static let nonZeroExitCode: Int32 = 1 // AppleScript 权限拒绝或异常退出的非零退出码样本
    static let nonZeroStderrMessage: String = "err" // AppleScript 非零退出场景的模拟标准错误输出样本
    static let runnerFailureMessage: String = "osascript launch error" // 子进程启动失败测试抛出的错误文案
    static let expectedOsascriptArgCount: Int = 4 // 传给 osascript 的 ["-e", script, "--", arg] 固定参数个数
    static let iTerm2TwoPhaseLoopToken: String =
        "repeat with matchPhase from 1 to 2" // iTerm2 两阶段路径匹配外层循环片段
    static let iTerm2ExactMatchToken: String =
        "normalizedPath is targetPath" // iTerm2 第一阶段精确目录匹配片段
    static let iTerm2PrefixMatchToken: String =
        "normalizedPath starts with targetPrefix" // iTerm2 第二阶段子目录前缀匹配片段
    static let iTerm2SessionPathToken: String =
        #"tell s to set sessionPath to variable named "path""# // iTerm2 作用域内读取会话路径变量片段
    static let chromeIPv6LoopbackToken: String = "[::1]" // Chrome 环回主机归一化必须涵盖的 IPv6 地址片段
    static let chromeStripQueryToken: String = "stripQueryAndFragment" // Chrome 去参路径匹配辅助函数片段
    static let chromeUnminimizeToken: String =
        "if minimized of w is true then set minimized of w to false" // Chrome 命中最小化窗口时自动还原的脚本片段
}
