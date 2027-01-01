// 扩展 SmartDesktopCore 核心常量集合以收口自动更新、签名校验与发布说明 Markdown 解析常量。
import Foundation

/// 扩展 CoreConstants 统一管理 GitHub Releases 检查、安装包签名校验与发布说明 Markdown 解析常量。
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
    static let markdownCRLF: String = "\r\n" // Windows 风格回车换行符序列
    static let markdownCR: String = "\r" // 旧式单回车换行符序列
    static let markdownLF: String = "\n" // 统一归一化后的标准换行符序列
    static let markdownLFChar: Character = "\n" // 按行切分归一化文本使用的换行字符
    static let markdownSpace: Character = " " // Markdown 语法识别使用的标准空格字符
    static let markdownTab: Character = "\t" // Markdown 语法识别使用的制表符字符
    static let markdownHeadingMarker: Character = "#" // ATX 标题前缀与可选尾缀的井号标记
    static let markdownMinHeadingLevel: Int = 1 // ATX 标题允许的最小层级
    static let markdownMaxHeadingLevel: Int = 6 // ATX 标题允许的最大层级
    static let markdownDividerMinCount: Int = 3 // 水平分隔线要求的同符号最少重复次数
    static let markdownDividerMarkers: Set<Character> = ["-", "*", "_"] // 水平分隔线支持的三种标点符号集合
    static let markdownFenceMinCount: Int = 3 // 围栏代码块起止标记的最少连续字符数
    static let markdownBacktickChar: Character = "`" // 反引号代码块与行内代码标记字符
    static let markdownTildeChar: Character = "~" // 波浪号围栏代码块与删除线标记字符
    static let markdownBlockquoteMarker: Character = ">" // 引用块行首引导标记字符
    static let markdownUnorderedListMarkers: Set<Character> = ["-", "*", "+"] // 无序列表支持的行首符号集合
    static let markdownOrderedListDot: Character = "." // 有序列表数字编号后的英文句点分隔符
    static let markdownOrderedListMaxDigits: Int = 9 // CommonMark 规范允许的有序列表编号最大十进制位数上限
    static let markdownDefaultOrderedListStart: Int = 1 // 有序列表编号异常或嵌套子列表默认起始序号
    static let markdownTabSpaceEquivalent: Int = 2 // 列表缩进计算中单个制表符等效的空格宽度
    static let markdownListSpacesPerLevel: Int = 2 // 列表嵌套每增加一级对应的前导空格步长
    static let markdownMaxListIndentLevel: Int = 4 // 列表嵌套缩进层级允许的最大钳制上限
    static let markdownEscapeChar: Character = "\\" // 行内反斜杠转义引导字符
    static let markdownEscapeSequenceLength: Int = 2 // 反斜杠与紧随被转义字符共同消耗的字符步长
    static let markdownEscapableChars: Set<Character> = ["*", "`", "[", "]", "_", "~", "\\"] // 支持反斜杠转义的 Markdown 语法字符集合
    static let markdownLinkOpenBracket: Character = "[" // Markdown 链接文本起始左方括号
    static let markdownLinkCloseBracket: Character = "]" // Markdown 链接文本结束右方括号
    static let markdownLinkOpenParen: Character = "(" // Markdown 链接目标起始左圆括号
    static let markdownLinkCloseParen: Character = ")" // Markdown 链接目标结束右圆括号
    static let markdownDoubleQuoteChar: Character = "\"" // Markdown 链接可选标题的双引号起止字符
    static let markdownSingleQuoteChar: Character = "'" // Markdown 链接可选标题的单引号起止字符
    static let markdownBackslashScalar: UnicodeScalar = "\\" // 链接单一信任边界严格禁止的反斜杠标量
    static let markdownTabScalar: UnicodeScalar = "\t" // 链接目标与可选标题间允许使用的制表符水平空白标量
    static let markdownLFScalar: UnicodeScalar = "\n" // 链接目标外层空白允许裁剪的换行标量
    static let markdownCRScalar: UnicodeScalar = "\r" // 链接目标外层空白允许裁剪的回车标量
    static let markdownItalicStarChar: Character = "*" // 星号粗体与斜体行内起止标记字符
    static let markdownItalicUnderscoreChar: Character = "_" // 下划线粗体与斜体行内起止标记字符
    static let markdownSingleDelimiterWidth: Int = 1 // 单字符斜体行内样式起止标记宽度
    static let markdownDoubleDelimiterWidth: Int = 2 // 双字符粗体与删除线行内样式起止标记宽度
    static let markdownTripleDelimiterWidth: Int = 3 // 三连字符粗斜体合并收尾标记宽度
    static let markdownBinarySearchDivisor: Int = 2 // 反引号索引二分查找计算中点使用的除数
    static let markdownSchemeFirstLower: Character = "h" // 裸链接协议前缀快速初筛的小写首字母
    static let markdownSchemeFirstUpper: Character = "H" // 裸链接协议前缀快速初筛的大写首字母
    static let markdownHTTPPrefix: String = "http://" // 裸链接自动识别的 HTTP 协议前缀
    static let markdownHTTPSPrefix: String = "https://" // 裸链接自动识别的 HTTPS 协议前缀
    static let markdownHTTPPrefixChars: [Character] = Array(markdownHTTPPrefix) // 预展开的 HTTP 裸链接协议前缀字符数组
    static let markdownHTTPSPrefixChars: [Character] = Array(markdownHTTPSPrefix) // 预展开的 HTTPS 裸链接协议前缀字符数组
    static let markdownASCIIUpperA: UInt8 = 65 // ASCII 大写字母 A 编码下界
    static let markdownASCIIUpperZ: UInt8 = 90 // ASCII 大写字母 Z 编码上界
    static let markdownASCIICaseOffset: UInt8 = 32 // ASCII 大写字母转小写字母的编码偏移量
    static let markdownASCIIPrintableMin: UInt32 = 0x20 // ASCII 可见字符标量编码下界（空格）
    static let markdownASCIIPrintableMax: UInt32 = 0x7E // ASCII 可见字符标量编码上界（波浪号）
    static let markdownControlCharacterSet: CharacterSet = .controlCharacters // 预缓存的控制与格式字符集以校验链接安全边界
    static let markdownNewlineCharacterSet: CharacterSet = .newlines // 预缓存的换行字符集以拒绝多行链接目标
    static let markdownWhitespaceAndNewlineSet: CharacterSet = .whitespacesAndNewlines // 预缓存的空白与换行字符集以校验 URL 标量
    static let markdownAllowedURLSchemes: Set<String> = ["https", "http"] // 发布说明链接单一信任边界严格允许的协议白名单
    static let markdownAutolinkStopChars: Set<Character> = [
        " ",
        "\t",
        "\n",
        "<",
        ">",
        "\"",
        "'",
        "。",
        "，",
        "；",
        "：",
        "（",
        "）",
        "【",
        "】",
        "《",
        "》",
        "、",
        "！",
        "？",
    ] // 裸链接扫描终止边界字符集合
    static let markdownAutolinkTrailingPunctuation: Set<Character> = [
        ".",
        ",",
        ";",
        ":",
        "!",
        "?",
        ")",
        "]",
        "}",
        "。",
        "，",
        "；",
        "：",
        "）",
        "】",
        "》",
        "、",
    ] // 裸链接尾部需剥离并还原为正文的常见中英文标点集合
    static let markdownMaxInlineDepth: Int = 4 // 行内样式递归解析允许的最大嵌套深度上限
}
