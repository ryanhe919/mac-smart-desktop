// 扩展 ActionsTestConstants 收口阶段一 SEC-H2 与 SEC-M4 动作安全加固回归测试常量。
import Foundation

/// 扩展安全动作测试常量集合以管理包目录拦截、编辑器白名单、Finder 显式定向与默认拒绝守卫样本。
extension ActionsTestConstants {
    static let secTempDirPrefix: String = "sd-sec-actions-" // 阶段一动作安全测试临时目录前缀
    static let secAppBundleName: String = "Malicious.app" // 用于验证 .app 包被视为非目录的临时包名
    static let secScriptBundleName: String = "Payload.scptd" // 用于验证 .scptd 脚本包被视为非目录的临时包名
    static let secRegularDirName: String = "SafeProject" // 用于验证普通目录正常放行并交由 Finder 打开的目录名
    static let secSampleFileName: String = "readme.txt" // 临时目录内常规测试文件名
    static let secSampleFileContent: String = "safe content" // 临时测试文件写入正文
    static let secScriptEditorBundleId: String = "com.apple.ScriptEditor2" // 不在白名单内应被拒绝的脚本编辑器包标识
    static let secControlCharEditorId: String = "vs\ncode" // 含内嵌换行控制字符应被拒绝的非法编辑器标识
    static let secCustomAllowedEditorId: String = "com.jetbrains.intellij" // 通过附加集合显式放行的自定义编辑器包标识
}
