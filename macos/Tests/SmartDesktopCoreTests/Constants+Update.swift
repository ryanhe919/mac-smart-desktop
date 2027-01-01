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

    static let mdEmptyInput: String = "" // 空发布说明 Markdown 输入夹具
    static let mdWhitespaceOnlyInput: String = "   \t\r\n  \r  \n " // 仅包含空白与混合换行符的发布说明夹具
    static let mdCRLFInput: String = "First line\r\nSecond line\r\n\r\nThird line" // Windows CRLF 换行归一化测试输入
    static let mdCRInput: String = "Alpha\rBeta\r\rGamma" // 旧式 CR 换行归一化测试输入
    static let mdCRLFExpectedFirstParagraph: String = "First line\nSecond line" // CRLF 归一化后的首段软换行文本
    static let mdCRLFExpectedSecondParagraph: String = "Third line" // CRLF 归一化后的次段文本
    static let mdCRExpectedFirstParagraph: String = "Alpha\nBeta" // CR 归一化后的首段软换行文本
    static let mdCRExpectedSecondParagraph: String = "Gamma" // CR 归一化后的次段文本
    static let mdHeadingsAllLevelsInput: String = "# H1\n## H2\n### H3\n#### H4\n##### H5\n###### H6" // ATX H1 至 H6 全层级标题输入
    static let mdHeadingsExpectedTitles: [String] = ["H1", "H2", "H3", "H4", "H5", "H6"] // ATX H1 至 H6 标题预期正文数组
    static let mdHeadingNonHeadingHashtag: String = "#hashtag" // 井号后无空白不应误判为标题的输入
    static let mdHeadingSevenHashes: String = "####### Too Deep" // 超出 6 级井号不应解析为标题的输入
    static let mdHeadingTrailingDecoration: String = "## Title ##" // 带空白分隔尾部闭合井号装饰的标题输入
    static let mdHeadingTrailingDecorationExpected: String = "Title" // 剥离尾部装饰井号后的预期标题文本
    static let mdHeadingCSharp: String = "## C#" // 末尾含合法语言井号的标题输入
    static let mdHeadingCSharpExpected: String = "C#" // 保留合法井号后的预期标题文本
    static let mdHeadingInlineInput: String = "### Release **v0.2.0** `arm64`" // 内含粗体与行内代码的标题输入
    static let mdHeadingInlinePrefix: String = "Release " // 富文本标题预期前缀文本
    static let mdHeadingInlineBold: String = "v0.2.0" // 富文本标题预期粗体文本
    static let mdHeadingInlineSpace: String = " " // 富文本标题节点间预期空格文本
    static let mdHeadingInlineCode: String = "arm64" // 富文本标题预期行内代码文本
    static let mdDividerCases: [String] = ["---", "***", "___", "* * *"] // 四种合法水平分隔线输入集合
    static let mdDividerAfterListInput: String = "- item\n* * *\nnext" // 无序列表紧接星号分隔线与段落的输入
    static let mdDividerListItemText: String = "item" // 分隔线前无序列表项预期文本
    static let mdDividerAfterText: String = "next" // 分隔线后段落预期文本
    static let mdNotDividerShortDashes: String = "--" // 少于三个连字符不构成水平分隔线的输入
    static let mdParagraphBoundariesInput: String = "Line A\nLine B\n## Heading\nPara C\n> Quote\nPara D\n- Bullet\nPara E\n1. Step\nPara F\n---\nPara G\n```\ncode\n```" // 验证连续段落软换行保留与全块级边界切分的输入
    static let mdParagraphSoftBreakText: String = "Line A\nLine B" // 连续段落合并保留软换行后的预期文本
    static let mdBoundaryHeadingText: String = "Heading" // 边界切分测试中的预期标题文本
    static let mdBoundaryParaCText: String = "Para C" // 边界切分测试中的预期段落 C 文本
    static let mdBoundaryQuoteText: String = "Quote" // 边界切分测试中的预期引用文本
    static let mdBoundaryParaDText: String = "Para D" // 边界切分测试中的预期段落 D 文本
    static let mdBoundaryBulletText: String = "Bullet" // 边界切分测试中的预期无序列表项文本
    static let mdBoundaryParaEText: String = "Para E" // 边界切分测试中的预期段落 E 文本
    static let mdBoundaryStepText: String = "Step" // 边界切分测试中的预期有序列表项文本
    static let mdBoundaryParaFText: String = "Para F" // 边界切分测试中的预期段落 F 文本
    static let mdBoundaryParaGText: String = "Para G" // 边界切分测试中的预期段落 G 文本
    static let mdBoundaryCodeText: String = "code" // 边界切分测试中的预期代码块正文
    static let mdBlockquoteMultiLineInput: String = "> First quote\n> **Strong** and `inline`\n>Compact" // 连续多行含富文本与无空格前缀的引用块输入
    static let mdBlockquoteFirstLine: String = "First quote\n" // 引用块首行加换行预期文本
    static let mdBlockquoteStrong: String = "Strong" // 引用块内粗体预期文本
    static let mdBlockquoteConnector: String = " and " // 引用块内连接词预期文本
    static let mdBlockquoteInlineCode: String = "inline" // 引用块内行内代码预期文本
    static let mdBlockquoteTail: String = "\nCompact" // 引用块无空格尾行预期文本
    static let mdUnorderedListIndentInput: String = "- root\n  * two spaces\n    + four spaces\n\t- one tab\n            - clamped deep" // 覆盖三种符号、空格/Tab 嵌套及最大深度钳制的无序列表输入
    static let mdUnorderedExpectedItems: [(indent: Int, text: String)] = [
        (0, "root"),
        (1, "two spaces"),
        (2, "four spaces"),
        (1, "one tab"),
        (4, "clamped deep"),
    ] // 无序列表解析后的预期缩进层级与正文数组
    static let mdOrderedDefaultInput: String = "1. First\n2. Second" // 默认起始编号为 1 的有序列表输入
    static let mdOrderedCustomStartInput: String = "3. Third\n  4. Nested\n5. Fifth" // 自定义起始编号为 3 且含缩进的有序列表输入
    static let mdOrderedDefaultStart: Int = 1 // 默认有序列表预期起始编号
    static let mdOrderedCustomStart: Int = 3 // 自定义有序列表预期起始编号
    static let mdOrderedFirstText: String = "First" // 默认有序列表第一项正文
    static let mdOrderedSecondText: String = "Second" // 默认有序列表第二项正文
    static let mdOrderedThirdText: String = "Third" // 自定义有序列表首项正文
    static let mdOrderedNestedText: String = "Nested" // 自定义有序列表嵌套项正文
    static let mdOrderedFifthText: String = "Fifth" // 自定义有序列表末项正文
    static let mdFenceBashInput: String = "```bash\necho hello\nshasum -a 256\n```" // 带 bash 语言标识的反引号围栏代码块输入
    static let mdFenceBashLang: String = "bash" // bash 围栏代码块预期语言标识
    static let mdFenceBashCode: String = "echo hello\nshasum -a 256" // bash 围栏代码块预期代码内容
    static let mdFenceTildeSwiftInput: String = "~~~swift\nlet value = 1\n~~~" // 带 swift 语言标识的波浪号围栏代码块输入
    static let mdFenceSwiftLang: String = "swift" // swift 波浪号代码块预期语言标识
    static let mdFenceSwiftCode: String = "let value = 1" // swift 波浪号代码块预期代码内容
    static let mdFenceNoLangInput: String = "```\nplain block\n```" // 无语言标识的围栏代码块输入
    static let mdFenceNoLangCode: String = "plain block" // 无语言围栏代码块预期代码内容
    static let mdFenceUnclosedInput: String = "```json\n{\"ok\": true}\nline2" // 截断未闭合的反引号围栏代码块输入
    static let mdFenceUnclosedLang: String = "json" // 未闭合围栏代码块预期语言标识
    static let mdFenceUnclosedCode: String = "{\"ok\": true}\nline2" // 未闭合围栏代码块优雅消费至末尾的预期内容
    static let mdSingleLineTripleBacktickInput: String = "```inline```" // 单行三反引号应识别为行内代码而非代码块的输入
    static let mdSingleLineInlineCodeExpected: String = "inline" // 单行三反引号行内代码预期正文
    static let mdEscapesInput: String = #"\*\`\[\]\_\~\\"# // 覆盖全部七种可转义 Markdown 符号的反斜杠转义输入
    static let mdEscapesExpected: String = "*`[]_~\\" // 全部七种转义符号还原后的预期纯文本
    static let mdInlineCodeDoubleTicksInput: String = "``a `b` c`` and `` ` `` and `**not bold**`" // 双反引号包裹反引号、对称空格剥离及内部标记字面保留输入
    static let mdInlineCodeFirst: String = "a `b` c" // 双反引号包含内嵌反引号的预期代码文本
    static let mdInlineCodeSecond: String = "`" // 双反引号包裹单反引号并剥离对称填充空格后的预期文本
    static let mdInlineCodeLiteralBold: String = "**not bold**" // 行内代码内部原样保留的粗体标记字面文本
    static let mdInlineStylesInput: String = "**bold** __strong__ *ital* _emph_ ~~del~~ ***both***" // 覆盖粗体、斜体、删除线与粗斜体全行内样式输入
    static let mdStyleBold: String = "bold" // 星号粗体预期正文
    static let mdStyleStrong: String = "strong" // 下划线粗体预期正文
    static let mdStyleItal: String = "ital" // 星号斜体预期正文
    static let mdStyleEmph: String = "emph" // 下划线斜体预期正文
    static let mdStyleDel: String = "del" // 删除线预期正文
    static let mdStyleBoth: String = "both" // 粗斜体嵌套预期正文
    static let mdNestedInBoldInput: String = "**run `cmd` with *ital* and [docs](https://example.com/docs)**" // 粗体内部嵌套行内代码、斜体与安全链接的输入
    static let mdNestedPrefix: String = "run " // 粗体嵌套场景预期前缀文本
    static let mdNestedCode: String = "cmd" // 粗体嵌套场景预期代码文本
    static let mdNestedMiddle: String = " with " // 粗体嵌套场景预期中间连接文本
    static let mdNestedAnd: String = " and " // 粗体嵌套场景预期尾部连接文本
    static let mdNestedLinkLabel: String = "docs" // 粗体嵌套场景预期链接标签
    static let mdNestedLinkURL: String = "https://example.com/docs" // 粗体嵌套场景预期链接地址
    static let mdWordBoundaryLiterals: [String] = ["sd_plugin_sdk", "state_db", "foo__bar__baz"] // 应受词边界保护而保持纯文本的蛇形标识符输入集合
    static let mdWordBoundaryItalicInput: String = "use _state_db_ here" // 外侧带空格包裹含下划线标识符的斜体输入
    static let mdWordBoundaryPrefix: String = "use " // 词边界斜体测试预期前缀
    static let mdWordBoundaryInner: String = "state_db" // 词边界斜体测试预期斜体内容
    static let mdWordBoundarySuffix: String = " here" // 词边界斜体测试预期后缀
    static let mdUnclosedMarkers: [String] = ["**unclosed", "`unclosed", "[unclosed(url"] // 未闭合语法标记应安全降级为纯文本的输入集合
    static let mdOverDeepNestingInput: String = "**a ~~b *c _d __e__ d_ c* b~~ a**" // 超过最大行内递归深度的五层嵌套输入
    static let mdOverDeepLiteralInner: String = "__e__" // 达到最大深度上限后按字面降级保留的最内层文本
    static let mdOverDeepAOpen: String = "a " // 五层嵌套最外层前缀文本
    static let mdOverDeepAClose: String = " a" // 五层嵌套最外层后缀文本
    static let mdOverDeepBOpen: String = "b " // 五层嵌套第二层前缀文本
    static let mdOverDeepBClose: String = " b" // 五层嵌套第二层后缀文本
    static let mdOverDeepCOpen: String = "c " // 五层嵌套第三层前缀文本
    static let mdOverDeepCClose: String = " c" // 五层嵌套第三层后缀文本
    static let mdOverDeepDOpen: String = "d " // 五层嵌套第四层前缀文本
    static let mdOverDeepDClose: String = " d" // 五层嵌套第四层后缀文本
    static let mdAllowedHTTPSLinkInput: String = "[ok](https://github.com/ryanhe919/mac-smart-desktop)" // 允许放行的 HTTPS 链接输入
    static let mdAllowedHTTPSLinkLabel: String = "ok" // 允许放行的 HTTPS 链接预期标签
    static let mdAllowedHTTPSLinkURL: String = "https://github.com/ryanhe919/mac-smart-desktop" // 允许放行的 HTTPS 链接预期地址
    static let mdAllowedHTTPLinkInput: String = "[http](http://example.com/update)" // 允许放行的 HTTP 链接输入
    static let mdAllowedHTTPLinkLabel: String = "http" // 允许放行的 HTTP 链接预期标签
    static let mdAllowedHTTPLinkURL: String = "http://example.com/update" // 允许放行的 HTTP 链接预期地址
    static let mdBlockedLinkInputs: [String] = [
        "[x](javascript:alert(1))",
        "[x](file:///etc/passwd)",
        "[x](data:text/html,1)",
        "[x](not a url)",
    ] // 必须经单一信任边界拦截并降级为纯文本的危险或非法链接输入集合
    static let mdBlockedLinkFallbackText: String = "x" // 危险或非法链接降级后的预期纯文本标签
    static let mdEscapedBracketLinkInput: String = #"[v0.2 \[beta\]](https://example.com/beta)"# // 标签含转义方括号的合法链接输入
    static let mdEscapedBracketLinkLabel: String = "v0.2 [beta]" // 转义方括号链接标签还原后的预期文本
    static let mdEscapedBracketLinkURL: String = "https://example.com/beta" // 转义方括号链接预期目标地址
    static let mdGitHubReleaseRealSample: String = """
    ### 安装方式（macOS 15.0+ Universal：Apple Silicon & Intel）

    - **拖拽安装（推荐）**：下载 `SmartDesktop-0.2.0-macos-universal.dmg`，双击挂载后将 `SmartDesktop.app` 拖入 **Applications** 目录。
    - **完整性校验**：下载 `SHA256SUMS.txt` 后在同目录执行 `shasum -a 256 -c SHA256SUMS.txt` 验证产物未被篡改。

    ### 应用内自动更新说明

    本地 `state.db` 与钥匙串配置均完整保留。

    ## What's Changed
    * feat: render release notes markdown by @ryanhe919 in https://github.com/ryanhe919/mac-smart-desktop/pull/42

    **Full Changelog**: https://github.com/ryanhe919/mac-smart-desktop/compare/v0.1.0...v0.2.0
    """ // 结合 release.yml 安装说明与 --generate-notes 的真实 GitHub Releases 样例
    static let mdReleaseSampleBlockCount: Int = 7 // 真实 GitHub Releases 样例解析产出的预期块节点总数
    static let mdReleaseSampleInstallHeading: String = "安装方式（macOS 15.0+ Universal：Apple Silicon & Intel）" // 真实样例首节安装标题预期文本
    static let mdReleaseSamplePRURL: String = "https://github.com/ryanhe919/mac-smart-desktop/pull/42" // 真实样例自动生成的裸 PR 链接地址
    static let mdReleaseSampleChangelogURL: String = "https://github.com/ryanhe919/mac-smart-desktop/compare/v0.1.0...v0.2.0" // 真实样例 Full Changelog 裸链接地址
    static let mdReleaseSampleStateDBCode: String = "state.db" // 真实样例内保留的 state.db 行内代码文本
    static let mdAutolinkPunctuationInput: String = "请参考 https://github.com/ryanhe919/mac-smart-desktop。See https://example.com/notes, ok." // 含中英文尾随标点的裸链接剥离测试输入
    static let mdAutolinkChinesePrefix: String = "请参考 " // 中文裸链接前缀预期文本
    static let mdAutolinkMiddleText: String = "。See " // 中英文裸链接中间剥离标点后的预期文本
    static let mdAutolinkSecondURL: String = "https://example.com/notes" // 英文逗号前的裸链接预期地址
    static let mdAutolinkTrailingText: String = ", ok." // 英文裸链接尾随剥离逗号后的预期正文
    static let mdAutolinkWikipediaInput: String = "Read https://en.wikipedia.org/wiki/Markdown_(markup_language) and https://en.wikipedia.org/wiki/Markdown_(markup_language)." // 平衡括号 Wikipedia 裸链接与尾随句点测试输入
    static let mdAutolinkWikipediaURL: String = "https://en.wikipedia.org/wiki/Markdown_(markup_language)" // 平衡括号 Wikipedia 裸链接预期完整地址
    static let mdAutolinkReadPrefix: String = "Read " // Wikipedia 裸链接测试预期前缀文本
    static let mdAutolinkPeriodSuffix: String = "." // Wikipedia 裸链接后剥离出的句点预期文本
    static let mdSecurityBlockedLinkInputs: [String] = [
        "[x](https://example.com\\@evil.com)",
        "[x](https://user:pass@example.com)",
        "[x](https://@example.com)",
        "[x](https://example.com/\u{0000}a)",
        "[x](https://example.com/\na)",
        "[x](https://example.com/\ta)",
        "[x](JAVASCRIPT:alert(1))",
        "[x](FILE:///etc/passwd)",
        "[x](vbscript:msgbox(1))",
    ] // 含反斜杠、凭证、控制字符与大小写危险协议的非法 Markdown 链接回归集合
    static let mdBareAutolinkBlockedInputs: [String] = [
        "https://user:pass@example.com/path",
        "https://@example.com/path",
        "https://example.com\\@evil.com",
    ] // 含凭证或反斜杠须被裸链接校验拒绝并保持纯文本的输入集合
    static let mdBareAutolinkNulInput: String = "https://example.com/ok\u{0000}evil" // 含空字符控制符边界以校验立即终止的裸链接输入
    static let mdBareAutolinkNulURL: String = "https://example.com/ok" // 空字符之前截断产出的合法裸链接目标地址
    static let mdBareAutolinkNulSuffix: String = "\u{0000}evil" // 空字符起作为普通文本保留的尾随后缀
    static let mdTitleDoubleQuotedLinkInput: String = "[Docs](https://example.com/docs \"v0.2\")" // 附带双引号可选标题的合法 Markdown 链接输入
    static let mdTitleSingleQuotedLinkInput: String = "[Docs](https://example.com/docs 'v0.2')" // 附带单引号可选标题的合法 Markdown 链接输入
    static let mdTitleLinkLabel: String = "Docs" // 带可选标题链接剥离标题后的预期显示标签
    static let mdTitleLinkURL: String = "https://example.com/docs" // 带可选标题链接剥离标题后的预期目标地址
    static let mdPathAtSignLinkInput: String = "[Author](https://medium.com/@author/post)" // 路径包含 @ 字符的合法 Markdown 链接输入
    static let mdPathAtSignLinkLabel: String = "Author" // 路径含 @ 字符链接的预期显示标签
    static let mdPathAtSignURL: String = "https://medium.com/@author/post" // 路径包含 @ 字符的合法链接与裸链接地址
    static let mdOrderedIntMaxParagraphInput: String = "9223372036854775807. x" // 超出九位上限的 Int.max 有序编号降级段落输入
    static let mdOrderedTenDigitParagraphInput: String = "1000000000. x" // 十位超限的有序编号降级段落输入
    static let mdOrderedNineDigitValidInput: String = "999999999. x" // 恰好九位上限的合法有序列表输入
    static let mdOrderedNineDigitStart: Int = 999_999_999 // 九位上限有序列表的预期起始编号
    static let mdOrderedBoundaryItemText: String = "x" // 边界有序列表测试单项的预期正文文本
    static let mdOrderedNestedResolveInput: String = "1. A\n  1. B\n  2. C\n2. D" // 验证多级嵌套与退回外层编号计算的有序列表输入
    static let mdOrderedNestedExpectedNumbers: [Int] = [1, 1, 2, 2] // 嵌套有序列表按缩进层级解析后的预期编号数组
    static let mdOrderedOutdentResetInput: String = "1. A\n  1. B\n  2. C\n2. D\n  1. E" // 退回外层后再次缩进以校验深层计数器重置的输入
    static let mdOrderedOutdentResetExpectedNumbers: [Int] = [1, 1, 2, 2, 1] // 退回外层再缩进后的预期编号重置数组
    static let mdOrderedSaturationLabels: [String] = ["first", "second", "third"] // Int.max 饱和编号校验使用的三项列表正文
    static let mdOrderedSaturationExpectedNumbers: [Int] = [Int.max, Int.max, Int.max] // 起始编号为 Int.max 时饱和防溢出的预期序号数组
    static let mdNestedTripleStarInput: String = "***bold italic***" // 三星号嵌套粗斜体回归输入
    static let mdNestedTripleUnderscoreInput: String = "___bold italic___" // 三下划线嵌套粗斜体回归输入
    static let mdNestedBoldItalicText: String = "bold italic" // 三连符粗斜体预期正文文本
    static let mdNestedBoldInnerStarInput: String = "**fixed *critical***" // 星号粗体内嵌末尾对齐星号斜体的回归输入
    static let mdNestedBoldInnerUnderscoreInput: String = "__fixed _critical___" // 下划线粗体内嵌末尾对齐下划线斜体的回归输入
    static let mdNestedFixedPrefix: String = "fixed " // 混合粗斜体回归测试预期前缀文本
    static let mdNestedCriticalText: String = "critical" // 混合粗斜体回归测试预期内层斜体文本
    static let mdNestedItalicInnerBoldInput: String = "*a **b***" // 星号斜体内嵌末尾对齐粗体的回归输入
    static let mdNestedItalicPrefix: String = "a " // 斜体内嵌粗体回归测试预期前缀文本
    static let mdNestedItalicInnerBoldText: String = "b" // 斜体内嵌粗体回归测试预期内层粗体文本
    static let mdAdversarialStarToken: String = "*a " // 线性复杂度压测使用的未闭合星号重复片段
    static let mdAdversarialUnderscoreToken: String = "_b " // 线性复杂度压测使用的未闭合下划线重复片段
    static let mdAdversarialBracketToken: String = "[c(" // 线性复杂度压测使用的未闭合链接括号重复片段
    static let mdAdversarialRepeatCount: Int = 2000 // 恶意未闭合模式重复构造次数
    static let mdAdversarialMaxBacktickRun: Int = 80 // 恶意互异长度未闭合反引号序列最大长度
    static let mdAdversarialBacktickSeparator: String = " " // 恶意不同长度反引号序列之间的分隔空格
    static let mdAdversarialMaxElapsedSeconds: Double = 2.0 // 线性时间解析器处理恶意输入允许的最大耗时秒数
}
