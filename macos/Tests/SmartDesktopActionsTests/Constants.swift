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
}
