// 扩展 AppUITestConstants 定义 Inside-Out 签名加固、健康分级与替换脚本核验常量。
import Foundation

/// 扩展原生外壳测试常量以收口嵌套 Mach-O、退化需求与替换脚本断言夹具常量。
extension AppUITestConstants {
    static let sigHardeningRustToolchainRelPath: String = "Contents/Helpers/rust-toolchain/bin" // 模拟嵌套 Rust 工具链辅助二进制的相对路径
    static let sigHardeningJSONFileName: String = "toolchain-manifest.json" // 嵌套目录内非 Mach-O JSON 数据测试文件名
    static let sigHardeningJSONPayload: String = "{\"toolchain\":\"stable\",\"version\":\"1.85.0\"}\n" // 嵌套 JSON 数据文件测试内容
    static let sigHardeningRlibFileName: String = "libsample_plugin.rlib" // 嵌套目录内非 Mach-O Rust rlib 静态库测试文件名
    static let sigHardeningRlibPayload: String = "!<arch>\nrust-rlib-deterministic-fixture-bytes\n" // 嵌套 rlib 文件模拟字节内容
    static let sigHardeningSymlinkFileName: String = "manifest-current.json" // 嵌套目录内指向同目录数据文件的符号链接名
    static let sigHardeningSystemTruePath: String = "/usr/bin/true" // 用于构造真实嵌套 Mach-O 二进制的系统标准可执行文件路径
    static let sigHardeningSignedMachOName: String = "nested-signed-helper" // Inside-Out 合法已签名嵌套 Mach-O 测试文件名
    static let sigHardeningUnsignedMachOName: String = "nested-unsigned-helper" // Inside-Out 未签名嵌套 Mach-O 拦截测试文件名
    static let sigHardeningCodesignRemoveFlag: String = "--remove-signature" // codesign 移除二进制既有代码签名参数标志
    static let sigHardeningNestedValidDirName: String = "v0.2.0-nested-valid" // 含合法非 Mach-O、符号链接与已签名 Mach-O 的临时包目录名
    static let sigHardeningNestedUnsignedDirName: String = "v0.2.0-nested-unsigned" // 含深层未签名 Mach-O 的临时包目录名
    static let sigHardeningNoReqCandidateDirName: String = "v0.2.0-missing-requirements" // 同证书签署但漏加指定代码需求的退化候选包目录名
    static let sigHardeningHealthAdHocDirName: String = "health-adhoc" // 评估签名健康度测试使用的 ad-hoc 临时包目录名
    static let sigHardeningHealthFixedDirName: String = "health-fixed" // 评估签名健康度测试使用的固定证书临时包目录名
    static let sigHardeningHealthCDHashDirName: String = "health-cdhash" // 评估签名健康度测试使用的含 cdhash 需求临时包目录名
    static let sigHardeningScriptQuarantineToken: String = "xattr -dr com.apple.quarantine" // 替换脚本必须包含的清除隔离扩展属性指令片段
    static let sigHardeningScriptDittoFallbackToken: String = "/usr/bin/ditto \"$STAGED\" \"$TARGET\"" // 替换脚本必须包含的跨卷 ditto 回退指令片段
    static let sigHardeningScriptLsregisterToken: String = "lsregister -f" // 替换脚本必须包含的刷新 LaunchServices 注册指令片段
    static let sigHardeningScriptCleanOpenToken: String = "/usr/bin/open \"$TARGET\"" // 替换脚本必须包含的不带 -n 标志的启动应用指令
    static let sigHardeningScriptForbiddenOpenNFlag: String = "open -n" // 替换脚本严禁出现的易致双实例的 open -n 标志片段
    static let sigHardeningCDHashDesignatedReqFormat: String =
        "=designated => identifier \"%@\" and cdhash H\"0123456789abcdef0123456789abcdef01234567\"" // 构造同证书但含临时 cdhash 退化需求候选包的格式模板
}
