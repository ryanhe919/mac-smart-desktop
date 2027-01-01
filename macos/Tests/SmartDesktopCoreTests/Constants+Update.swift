// 扩展 CoreTestConstants 定义语义化版本、GitHub Release 解析、校验和与偏好兼容测试常量。
import Foundation

/// 扩展核心测试常量以收口应用更新领域模型与安全边界测试夹具常量。
extension CoreTestConstants {
    static let semVerLowerPrefix: String = "v0.2.0" // 带小写 v 前缀的合法语义化版本输入
    static let semVerUpperPrefix: String = "V1.2.3" // 带大写 V 前缀的合法语义化版本输入
    static let semVerPrerelease: String = "1.2.3-beta.1" // 带预发布标识的合法语义化版本输入
    static let semVerWithBuild: String = "1.2.3+build.45" // 带构建元数据的合法语义化版本输入
    static let semVerRelease123: String = "1.2.3" // 正式版本 1.2.3 字符串样本
    static let semVerRC1: String = "1.2.3-rc.1" // 预发布版本 rc.1 字符串样本
    static let semVerBeta2: String = "1.2.3-beta.2" // 预发布版本 beta.2 字符串样本
    static let semVerBeta10: String = "1.2.3-beta.10" // 预发布版本 beta.10 数值比较样本
    static let semVerNumericPre: String = "1.2.3-1" // 纯数字预发布标识版本样本
    static let semVerAlphaPre: String = "1.2.3-alpha" // 字母预发布标识版本样本
    static let semVerBuild1: String = "1.2.3+build.1" // 构建元数据相等性比较样本
    static let semVerV010: String = "0.1.0" // 当前基准旧版本号样本
    static let semVerV020: String = "0.2.0" // 新版本号样本
    static let semVerInvalidInputs: [String] = [
        "",
        "1.2",
        "v1.2.a",
        "1.2.3-",
        "1.2.3+",
        "1.2.3.4",
        "1.2.3-beta..1",
    ] // 应被 SemanticVersion 解析器拒绝的全部非法版本字符串集合

    static let updateSampleTag: String = "v0.2.0" // 新版 GitHub Release 测试标签
    static let updateOlderTag: String = "v0.0.9" // 旧版 GitHub Release 测试标签
    static let updateSameTag: String = "v0.1.0" // 与当前版本一致的 Release 测试标签
    static let updateInvalidTag: String = "release-next" // 非语义化版本号的非法标签样本
    static let updateSampleTitle: String = "SmartDesktop v0.2.0" // Release 测试标题文本
    static let updateSampleNotes: String = "新增自动更新与应用图标工具链" // Release 测试更新说明文本
    static let updateSamplePublishedAt: String = "2026-12-30T00:00:00Z" // Release 测试发布时间戳
    static let updateTrustedHTMLURL: String = "https://github.com/ryanhe919/mac-smart-desktop/releases/tag/v0.2.0" // 受信任发布页地址
    static let updateInsecureHTMLURL: String = "http://github.com/ryanhe919/mac-smart-desktop/releases/tag/v0.2.0" // 非 HTTPS 协议发布页地址负例
    static let updateEvilHTMLURL: String = "https://evil.example.com/releases/tag/v0.2.0" // 非白名单域名发布页地址负例
    static let updateTrustedDownloadBase: String = "https://github.com/ryanhe919/mac-smart-desktop/releases/download/v0.2.0/" // 受信任下载基础前缀
    static let updateInsecureDownloadURL: String = "http://github.com/ryanhe919/mac-smart-desktop/releases/download/v0.2.0/SmartDesktop-0.2.0-arm64.zip" // 非 HTTPS 下载地址负例
    static let updateEvilDownloadURL: String = "https://evil.example.com/SmartDesktop-0.2.0-arm64.zip" // 非白名单域名下载地址负例
    static let updateArm64AssetName: String = "SmartDesktop-0.2.0-arm64.zip" // Apple Silicon 芯片架构压缩包名称
    static let updateX8664AssetName: String = "SmartDesktop-0.2.0-x86_64.zip" // Intel 芯片架构压缩包名称
    static let updateUniversalAssetName: String = "SmartDesktop-0.2.0-universal.zip" // 通用芯片架构压缩包名称
    static let updateGenericZipAssetName: String = "SmartDesktop-0.2.0.zip" // 仅含标准前缀的通用命名压缩包名称
    static let updateUnrelatedDmgName: String = "SmartDesktop-0.2.0-arm64.dmg" // 非 zip 后缀不可用资产名称
    static let updateValidAssetSize: Int64 = 18_874_368 // 合法安装包测试体积（18 MB）
    static let updateChecksumFileSize: Int64 = 128 // 校验和清单文件测试体积字节数
    static let updateZeroAssetSize: Int64 = 0 // 非法零字节资产体积负例
    static let updateOversizedAssetSize: Int64 = 524_288_001 // 超出 500 MB 上限的非法资产体积负例
    static let updateValidSHA256Lower: String = "a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f90" // 合法 64 位小写 SHA-256 摘要样本
    static let updateValidSHA256Upper: String = "A1B2C3D4E5F60718293A4B5C6D7E8F90A1B2C3D4E5F60718293A4B5C6D7E8F90" // 合法 64 位大写 SHA-256 摘要样本
    static let updateAltSHA256Lower: String = "00112233445566778899aabbccddeeff00112233445566778899aabbccddeeff" // 第二条合法 64 位小写 SHA-256 摘要样本
    static let updateShortCorruptHex: String = "a1b2c3d4" // 长度不足 64 位的损坏摘要负例
    static let updateNonHexDigest: String = "zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz" // 含非法十六进制字符的损坏摘要负例
    static let updateCorruptChecksumAssetName: String = "corrupt.zip" // 对应损坏十六进制摘要行的资产名称负例
    static let updateMissingChecksumAssetName: String = "missing.zip" // 校验和清单中不存在的资产名称负例
    static let updateBlankAssetName: String = "   " // 纯空白非法资产名称负例
    static let updateBetaPrereleaseTokens: [String] = ["beta", "1"] // 预发布版本 1.2.3-beta.1 的预期标识数组
    static let updateMalformedJSON: String = "{not-valid-json" // 损坏的 GitHub Release JSON 载荷负例
    static let updateSkippedVersionSample: String = "0.2.0" // 用户跳过版本号持久化测试样本
    static let updateLegacyPrefsWithoutUpdateFieldsJSON: String = """
    {
      "workspaceRoots": ["/tmp/sd-legacy-update"],
      "preferredEditorId": "cursor",
      "enableProjectGit": true,
      "enableDevPorts": true,
      "enableInbox": true,
      "enableActiveApp": true,
      "enableITerm2": false,
      "hudHotKeyPreset": "option_space",
      "enableChrome": false,
      "hasCompletedOnboarding": true
    }
    """ // 不含 autoCheckUpdates 与 skippedUpdateVersion 的旧版偏好 JSON 样本

    static let codeSignValidSHA1Upper: String = "A1B2C3D4E5F60718293A4B5C6D7E8F90AABBCCDD" // 合法 40 位大写十六进制叶证书 SHA-1 指纹样本
    static let codeSignValidSHA1Lower: String = "a1b2c3d4e5f60718293a4b5c6d7e8f90aabbccdd" // 合法 40 位小写十六进制叶证书 SHA-1 指纹样本
    static let codeSignValidSHA1Mixed: String = "0123456789abcdefABCDEF0123456789abcdef01" // 合法 40 位大小写混合十六进制 SHA-1 指纹样本
    static let codeSignAltSHA1Lower: String = "11223344556677889900aabbccddeeff00112233" // 第二张不同叶证书的 40 位小写 SHA-1 指纹样本
    static let codeSignInvalidSHA1Inputs: [String] = [
        "",
        "a1b2c3d4e5f60718293a4b5c6d7e8f90aabbccd",
        "a1b2c3d4e5f60718293a4b5c6d7e8f90aabbccdde",
        "a1b2c3d4e5f60718293a4b5c6d7e8f90aabbccdg",
        "ZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZ",
        " a1b2c3d4e5f60718293a4b5c6d7e8f90aabbccdd ",
    ] // 应被 isValidSHA1Hex 拒绝的空串、39 位、41 位、非十六进制字符与含空白负例集合
    static let codeSignTeamIdPrimary: String = "AB12CD34EF" // 主 Apple Developer Team ID 测试样本
    static let codeSignTeamIdSecondary: String = "ZZ99YY88XX" // 异源 Apple Developer Team ID 测试样本
    static let codeSignAdHocVerboseOutput: String = """
    Executable=/Applications/SmartDesktop.app/Contents/MacOS/SmartDesktop
    Identifier=com.smartdesktop.app
    Format=app bundle with Mach-O universal (x86_64 arm64)
    CodeDirectory v=20400 size=512 flags=0x2(adhoc) hashes=9+5 location=embedded
    Signature=adhoc
    Info.plist entries=12
    TeamIdentifier=not set
    """ // codesign -dv --verbose=2 的临时 ad-hoc 签名标准错误输出夹具
    static let codeSignDeveloperIDVerboseOutput: String = """
    Executable=/Applications/SmartDesktop.app/Contents/MacOS/SmartDesktop
    Identifier=com.smartdesktop.app
    Format=app bundle with Mach-O universal (x86_64 arm64)
    Signature size=9024
    Authority=Developer ID Application: SmartDesktop Team (AB12CD34EF)
    Authority=Developer ID Certification Authority
    Authority=Apple Root CA
    TeamIdentifier=AB12CD34EF
    """ // codesign -dv --verbose=2 的 Apple Developer ID 签名标准错误输出夹具
    static let codeSignSelfSignedVerboseOutput: String = """
    Executable=/Applications/SmartDesktop.app/Contents/MacOS/SmartDesktop
    Identifier=com.smartdesktop.app
    Format=app bundle with Mach-O universal (x86_64 arm64)
    Signature size=2482
    Authority=SmartDesktop Release Signing
    TeamIdentifier=not set
    """ // codesign -dv --verbose=2 的固定自签名证书标准错误输出夹具
    static let codeSignEmptyVerboseOutput: String = "" // 空 codesign 输出用于校验回退 ad-hoc 判定
    static let codeSignExpectedDesignatedReq: String =
        "identifier \"com.smartdesktop.app\" and certificate leaf = H\"a1b2c3d4e5f60718293a4b5c6d7e8f90aabbccdd\"" // 期望提取的固定叶证书指定代码需求表达式
    static let codeSignDesignatedReqOutput: String = """
    Executable=/Applications/SmartDesktop.app/Contents/MacOS/SmartDesktop
    # designated => identifier "com.smartdesktop.ignored" and cdhash H"0000000000000000000000000000000000000000"
    host => identifier "com.apple.sh" and anchor apple
    designated => identifier "com.smartdesktop.app" and certificate leaf = H"a1b2c3d4e5f60718293a4b5c6d7e8f90aabbccdd"
    """ // 同时包含注释行、host 行与有效 designated 行的 codesign -d -r - 输出夹具
    static let codeSignCommentOnlyReqOutput: String = """
    Executable=/Applications/SmartDesktop.app/Contents/MacOS/SmartDesktop
    # designated => identifier "com.smartdesktop.commented"
    """ // 仅含注释化 designated 行的 codesign 需求输出负例
    static let codeSignBlankDesignatedReqOutput: String = "designated =>    \n" // 需求表达式为空白的 codesign 需求输出负例
    static let codeSignCDHashLowerReq: String =
        "identifier \"com.smartdesktop.app\" and cdhash H\"0123456789abcdef0123456789abcdef01234567\"" // 含小写 cdhash 约束的退化指定代码需求样本
    static let codeSignCDHashMixedReq: String =
        "identifier \"com.smartdesktop.app\" and CDHash H\"0123456789abcdef0123456789abcdef01234567\"" // 含大小写混合 CDHash 约束的退化指定代码需求样本
    static let codeSignBlankReq: String = "   \t\n  " // 纯空白指定代码需求用于验证归一化后不误判 cdhash
    static let codeSignExpectedTeamIdentityKey: String = "team:AB12CD34EF" // 同时具备 Team ID 与叶证书时优先生成的团队身份键
    static let codeSignExpectedLeafIdentityKey: String =
        "leaf:a1b2c3d4e5f60718293a4b5c6d7e8f90aabbccdd" // 仅具备固定自签名叶证书时生成的叶指纹身份键
    static let diagnosticsSigningSummarySample: String = "Developer ID · AB12CD34EF" // 诊断摘要导出测试传入的签名健康状态样本
    static let diagnosticsExpectedHeaderLine: String = "SmartDesktop Diagnostics Summary" // 诊断摘要首行固定标题文本
    static let diagnosticsExpectedSigningLine: String = "Signing Health: Developer ID · AB12CD34EF" // 传入签名健康状态时的预期输出行
    static let diagnosticsEmptyCollectorsHeader: String = "[Collectors (0)]" // 空诊断记录导出时的采集器分段标题文本
    static let diagnosticsEmptyString: String = "" // 空字符串输入用于校验不输出空白签名健康行
}
