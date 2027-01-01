// 扩展 SmartDesktopCore 核心常量集合以收口版本发布识别、下载校验与自动更新常量。
import Foundation

/// 扩展 CoreConstants 统一管理 GitHub Releases 检查、下载白名单、SemVer 解析与安装包校验常量。
public extension CoreConstants {
    static let updateGitHubOwner: String = "ryanhe919" // GitHub 发布仓库所属组织或用户标识
    static let updateGitHubRepo: String = "mac-smart-desktop" // GitHub 发布仓库名称
    static let updateLatestReleaseURL: String =
        "https://api.github.com/repos/ryanhe919/mac-smart-desktop/releases/latest" // GitHub 最新正式版本查询接口地址
    static let updateReleasesPageURL: String =
        "https://github.com/ryanhe919/mac-smart-desktop/releases" // GitHub Releases 人工下载发布总页地址
    static let updateAllowedDownloadHosts: Set<String> = [
        "github.com",
        "objects.githubusercontent.com",
        "release-assets.githubusercontent.com",
    ] // 更新包与发布页严格允许访问的 HTTPS 可信主机白名单
    static let updateHTTPScheme: String = "https" // 更新接口与安装包下载强制要求的加密协议
    static let updateCheckIntervalMs: Int64 = 86_400_000 // 自动后台静默检查更新的周期毫秒数（24 小时）
    static let updateStartupDelayNanos: UInt64 = 5_000_000_000 // 应用启动后延迟发起首次静默更新检查的纳秒数
    static let updateRequestTimeoutSeconds: TimeInterval = 20.0 // 更新元数据与校验和请求的单次超时秒数
    static let updateDownloadTimeoutSeconds: TimeInterval = 300.0 // 更新压缩包流式下载的单次超时秒数
    static let updateMaxArchiveBytes: Int64 = 524_288_000 // 更新安装包允许下载的最大安全字节上限（500 MB）
    static let updateMaxReleaseNotesLength: Int = 4000 // 展示发布说明文本允许保留的最大字符长度
    static let updateChecksumFileName: String = "SHA256SUMS.txt" // 发布附带的 SHA-256 校验和清单文件名
    static let updateAssetNamePrefix: String = "SmartDesktop-" // 应用压缩包发布资产名称标准前缀
    static let updateAssetZipExtension: String = ".zip" // 应用压缩包发布资产标准文件后缀
    static let updateUniversalArchToken: String = "universal" // 通用二进制架构压缩包名称识别标记
    static let updateArm64ArchToken: String = "arm64" // Apple Silicon 芯片架构压缩包名称识别标记
    static let updateX8664ArchToken: String = "x86_64" // Intel 芯片架构压缩包名称识别标记
    static let updateDigestSHA256Prefix: String = "sha256:" // GitHub Release 资产摘要字段的 SHA-256 前缀
    static let updateSHA256HexLength: Int = 64 // 标准 SHA-256 十六进制摘要固定字符长度
    static let updateBundleIdentifier: String = "com.smartdesktop.app" // 更新包解压后必须匹配的合法 Bundle ID
    static let updateExecutableName: String = "SmartDesktop" // 更新包解压后必须存在的主可执行文件名称
    static let updateGitHubAcceptHeader: String = "application/vnd.github+json" // GitHub REST API 响应媒体类型头取值
    static let updateGitHubAPIVersionHeaderName: String = "X-GitHub-Api-Version" // GitHub REST API 版本控制头键名
    static let updateGitHubAPIVersionValue: String = "2022-11-28" // GitHub REST API 固定声明版本号
    static let updateUserAgentPrefix: String = "SmartDesktop/" // 更新网络请求标识客户端的 User-Agent 前缀
    static let updateAcceptHeaderName: String = "Accept" // HTTP 请求内容协商 Accept 头键名
    static let updateUserAgentHeaderName: String = "User-Agent" // HTTP 请求客户端标识 User-Agent 头键名
    static let updateHTTPMethodGET: String = "GET" // 更新检查与下载使用的标准只读 HTTP 方法
    static let updateHTTPStatusOKMin: Int = 200 // 更新网络请求成功状态码闭区间下界
    static let updateHTTPStatusOKMax: Int = 299 // 更新网络请求成功状态码闭区间上界
    static let updateHTTPStatusForbidden: Int = 403 // GitHub API 触发频率限制或拒绝访问时的 HTTP 状态码
    static let updateHTTPStatusNotFound: Int = 404 // 仓库暂无已发布正式版本时的 HTTP 状态码
    static let updateHTTPStatusTooManyRequests: Int = 429 // 触发服务端请求速率上限时的 HTTP 状态码
    static let updateVersionPrefixLower: String = "v" // 语义化版本标签允许剥离的小写前缀
    static let updateVersionPrefixUpper: String = "V" // 语义化版本标签允许剥离的大写前缀
    static let updateSemVerCorePartCount: Int = 3 // 语义化版本主次修订三段核心数字个数
    static let updateChecksumBinaryPrefix: String = "*" // shasum 二进制模式文件名前导星号标识
    static let updateChecksumRelativePrefix: String = "./" // shasum 相对路径文件名前导目录标识
    static let updateDefaultAppVersion: String = "0.1.0" // 无法从应用包读取版本号时的兜底语义化版本文本
    static let updateSHA1HexLength: Int = 40 // 标准叶证书 SHA-1 十六进制指纹固定字符长度
    static let codeSignSignatureKeyPrefix: String = "Signature=" // codesign 详细输出中签名类型字段前缀
    static let codeSignAdHocValue: String = "adhoc" // codesign 输出标识临时 ad-hoc 签名的字段值
    static let codeSignTeamIdentifierKeyPrefix: String = "TeamIdentifier=" // codesign 详细输出中开发团队标识字段前缀
    static let codeSignNotSetValue: String = "not set" // codesign 输出标识未设置开发团队的占位文本
    static let codeSignDesignatedRequirementPrefix: String = "designated =>" // codesign 需求输出中指定代码需求行前缀
    static let codeSignCDHashKeyword: String = "cdhash" // codesign 指定代码需求退化为临时哈希时的关键字
    static let codeSignTeamIdentityKeyPrefix: String = "team:" // 绑定开发团队标识的签名身份持久化键前缀
    static let codeSignLeafIdentityKeyPrefix: String = "leaf:" // 绑定固定叶证书指纹的签名身份持久化键前缀
    static let diagnosticsSigningHealthPrefix: String = "Signing Health: " // 诊断脱敏摘要中标识代码签名健康状态的行前缀
}
