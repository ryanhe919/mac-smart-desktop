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
}
