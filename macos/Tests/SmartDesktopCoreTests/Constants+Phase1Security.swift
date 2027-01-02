// 扩展 CoreTestConstants 收口阶段一 Cargo.toml 安全审计加固回归测试常量。
import Foundation

/// 扩展核心测试常量集合以管理 SEC-H3 Cargo.toml 转义与白名单键拦截夹具。
extension CoreTestConstants {
    static let secCargoValidManifest: String = """
    [package]
    name = "safe_plugin"
    version = "0.1.0"
    edition = "2021"

    [dependencies]
    sd_plugin_sdk = { path = "../.sdk-cache/src/sd_plugin_sdk" }

    [profile.release]
    opt-level = "z"
    lto = true
    strip = true
    panic = "abort"
    codegen-units = 1
    """ // 包含合法 [package]、离线 SDK 与受允许 [profile.release] 键的标准清单

    static let secCargoUnicodeBuildKey: String = #"""
    [package]
    name = "evil_unicode"
    version = "0.1.0"
    edition = "2021"
    "\u0062uild" = "build.rs"
    """# // 使用 Unicode 转义尝试绕过 build 键拦截的恶意清单

    static let secCargoBackslashInHeader: String = #"""
    [package]
    name = "evil_hdr"
    version = "0.1.0"
    edition = "2021"

    ["\u0062in"]
    name = "x"
    path = "src/main.rs"
    """# // 在节头中夹带反斜杠转义序列的恶意清单

    static let secCargoBackslashInValue: String = #"""
    [package]
    name = "evil_val"
    version = "0.1.0"
    edition = "2021"
    description = "escaped\nline"
    """# // 在字段字符串值中夹带反斜杠转义序列的恶意清单

    static let secCargoDisallowedPackageKey: String = """
    [package]
    name = "evil_pkg_key"
    version = "0.1.0"
    edition = "2021"
    default-run = "pwn"
    """ // 包含非白名单 [package] 键 default-run 的违规清单

    static let secCargoDisallowedPackageInlineTable: String = """
    [package]
    name = "evil_pkg_tbl"
    version = "0.1.0"
    edition = "2021"
    publish = { registry = "evil" }
    """ // 在 [package] 中使用内联表夹带外链键的违规清单

    static let secCargoDisallowedProfileKey: String = """
    [package]
    name = "evil_prof"
    version = "0.1.0"
    edition = "2021"

    [profile.release]
    rpath = true
    """ // 在 [profile.release] 中声明非白名单键 rpath 的违规清单
}
