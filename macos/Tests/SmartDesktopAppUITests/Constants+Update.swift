// 扩展 AppUITestConstants 定义应用更新服务、安装包校验、菜单栏与设置联动测试常量。
import Foundation

/// 扩展原生外壳测试常量以收口应用更新状态机、安装器与界面联动测试夹具常量。
extension AppUITestConstants {
    static let updateCurrentVersion: String = "0.1.0" // 更新服务测试使用的当前运行版本号
    static let updateNewVersion: String = "0.2.0" // 更新服务测试使用的目标新版本号
    static let updateWrongBundleVersion: String = "0.1.9" // 安装包版本不匹配负例使用的错误版本号
    static let updateNewTag: String = "v0.2.0" // 新版本 GitHub Release 标签
    static let updateSameTag: String = "v0.1.0" // 同版本 GitHub Release 标签
    static let updateReleaseTitle: String = "SmartDesktop v0.2.0" // 新版本发布标题夹具
    static let updateReleaseNotes: String = "自动更新与液态玻璃体验升级" // 新版本发布说明夹具
    static let updateReleaseHTMLURL: String = "https://github.com/ryanhe919/mac-smart-desktop/releases/tag/v0.2.0" // 新版本详情页受信任地址
    static let updateAssetName: String = "SmartDesktop-0.2.0-arm64.zip" // 更新服务测试使用的安装包资产名称
    static let updateAssetDownloadURL: String = "https://github.com/ryanhe919/mac-smart-desktop/releases/download/v0.2.0/SmartDesktop-0.2.0-arm64.zip" // 安装包受信任下载地址
    static let updateChecksumDownloadURL: String = "https://github.com/ryanhe919/mac-smart-desktop/releases/download/v0.2.0/SHA256SUMS.txt" // 校验和文件受信任下载地址
    static let updateAssetSizeBytes: Int64 = 12_582_912 // 模拟安装包体积字节数（12 MB）
    static let updateClockFixedMs: Int64 = 1_798_516_950_000 // 更新服务注入固定时钟返回的毫秒时间戳
    static let updateFakeBundlePath: String = "/Applications/SmartDesktop.app" // 更新服务单测使用的模拟可写应用包路径
    static let updateStagedAppPath: String = "/tmp/SmartDesktopUpdate-Mock/extracted/SmartDesktop.app" // 模拟安装器返回的暂存应用包路径
    static let updateWrongSHA256Hex: String = "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff" // 用于触发校验失败的不匹配 64 位摘要
    static let updatePayloadBytesText: String = "smartdesktop-deterministic-update-archive-payload" // 临时模拟压缩包写入的确定性字节内容
    static let updateOtherAssetName: String = "SmartDesktop-0.2.0-x86_64.zip" // 校验清单缺目标条目负例中写入的其他资产名称
    static let updateHTTPStatusOK: Int = 200 // HTTP 请求成功状态码
    static let updateHTTPStatusNotFound: Int = 404 // HTTP 资源不存在状态码
    static let updateHTTPStatusForbidden: Int = 403 // HTTP 拒绝访问或限流状态码
    static let updateHTTPStatusTooManyRequests: Int = 429 // HTTP 触发频率上限状态码
    static let updateHTTPStatusServerError: Int = 500 // HTTP 服务端内部错误状态码
    static let updateHalfProgress: Double = 0.5 // 模拟流式下载中途上报的进度比例
    static let updateFullProgress: Double = 1.0 // 模拟流式下载完成上报的进度比例
    static let updateNetworkErrorDomain: String = "SmartDesktopUpdateTestNetwork" // 模拟底层网络异常错误域
    static let updateNetworkErrorCode: Int = -1009 // 模拟离线网络异常错误码
    static let updateNetworkErrorMessage: String = "offline" // 模拟离线网络异常描述
    static let updateTempDirPrefix: String = "sd-update-installer-test-" // 安装器真实临时目录测试前缀
    static let updateNonAppDirName: String = "SmartDesktop-Folder" // 非 .app 后缀的普通目录名称负例
    static let updateNonExistentAppName: String = "MissingSmartDesktop.app" // 不存在的应用包路径负例名称
    static let updateValidAppName: String = "SmartDesktop.app" // 临时构造的合法应用包目录名称
    static let updateWrongBundleId: String = "com.evil.smartdesktop" // 安装包校验负例使用的非法 Bundle ID
    static let updateExecutableStubScript: String = "#!/bin/sh\nexit 0\n" // 临时应用包内可执行桩脚本内容
    static let updateExecutablePermissions: Int = 0o755 // 临时应用包主可执行文件 POSIX 权限位
    static let updateDittoCreateFlag: String = "-c" // ditto 创建归档参数标志
    static let updateDittoPKZipFlag: String = "-k" // ditto 生成 zip 格式参数标志
    static let updateDittoKeepParentFlag: String = "--keepParent" // ditto 保留顶层目录名参数标志
    static let updateZipArchiveFileName: String = "SmartDesktop-0.2.0-arm64.zip" // 真实临时目录测试打包出的压缩包名称
    static let updateExpectedMenuAvailableTitle: String = "发现新版本 v0.2.0…" // 菜单栏发现新版本后的预期条目文案
    static let updateTempZipPrefix: String = "sd-mock-download-" // 模拟下载生成的临时压缩包文件名前缀
    static let updateBundleContentsDir: String = "Contents" // 临时应用包 Contents 子目录名
    static let updateBundleMacOSDir: String = "MacOS" // 临时应用包 MacOS 可执行目录名
    static let updateBundleInfoPlistFile: String = "Info.plist" // 临时应用包 Info.plist 文件名
    static let updateInstallerValidDirName: String = "valid" // 安装器合法应用包测试子目录名
    static let updateInstallerWrongIdDirName: String = "wrong-id" // 安装器错误 Bundle ID 测试子目录名
    static let updateInstallerWrongVerDirName: String = "wrong-ver" // 安装器错误版本号测试子目录名

    static let sigVerifierTempDirPrefix: String = "sd-sig-verifier-test-" // 签名核验器实机临时包测试目录前缀
    static let sigVerifierKeychainFileName: String = "ephemeral-signing.keychain-db" // 隔离临时钥匙串文件名
    static let sigVerifierKeychainPassword: String = "sd-ephemeral-kc-pass-2026" // 隔离临时钥匙串与测试 p12 导入密码
    static let sigVerifierOpenSSLPath: String = "/usr/bin/openssl" // macOS 系统自带 OpenSSL 可执行文件路径
    static let sigVerifierSecurityPath: String = "/usr/bin/security" // macOS 系统钥匙串管理 CLI 路径
    static let sigVerifierCertPrimaryCN: String = "SmartDesktop Ephemeral Cert A" // 主固定自签名测试证书 CN 名称
    static let sigVerifierCertSecondaryCN: String = "SmartDesktop Ephemeral Cert B" // 异源固定自签名测试证书 CN 名称
    static let sigVerifierCertPrimaryPrefix: String = "cert-a" // 主测试证书临时文件名前缀
    static let sigVerifierCertSecondaryPrefix: String = "cert-b" // 异源测试证书临时文件名前缀
    static let sigVerifierCurrentV1DirName: String = "v0.1.0-current" // 当前运行版 v0.1.0 临时包目录名
    static let sigVerifierCandidateV2DirName: String = "v0.2.0-candidate" // 同证书候选版 v0.2.0 临时包目录名
    static let sigVerifierCandidateAdHocDirName: String = "v0.2.0-adhoc" // 降级 ad-hoc 候选版临时包目录名
    static let sigVerifierCandidateForeignDirName: String = "v0.2.0-foreign" // 异源证书候选版临时包目录名
    static let sigVerifierV1ScriptBody: String = "#!/bin/sh\necho smartdesktop-v0.1.0\n" // v0.1.0 临时应用包可执行内容
    static let sigVerifierV2ScriptBody: String = "#!/bin/sh\necho smartdesktop-v0.2.0-updated\n" // v0.2.0 差异化临时应用包可执行内容
    static let sigVerifierInfoPlistExecutableKey: String = "CFBundleExecutable" // Info.plist 主可执行文件名键
    static let sigVerifierOpenSSLConfigTemplate: String = """
    [req]
    default_bits = 2048
    prompt = no
    default_md = sha256
    distinguished_name = dn
    x509_extensions = v3_codesign

    [dn]
    CN = %@

    [v3_codesign]
    basicConstraints = critical, CA:FALSE
    keyUsage = critical, digitalSignature
    extendedKeyUsage = critical, codeSigning
    subjectKeyIdentifier = hash
    """ // 生成临时自签名代码签名证书的 OpenSSL 配置模板
    static let sigVerifierDesignatedReqFormat: String =
        "=designated => identifier \"%@\" and certificate leaf = H\"%@\"" // 固定叶证书指定代码需求构造格式
    static let sigVerifierCDHashKeyword: String = "cdhash" // 需防止退化出现的代码目录哈希关键词
    static let sigVerifierCertLeafToken: String = "certificate leaf" // 固定叶证书需求表达式预期包含标识
    static let sigVerifierKeychainPartitionList: String = "apple-tool:,apple:,codesign:" // 免交互授权 codesign 访问私钥的分区列表
    static let sigVerifierAdHocSignTarget: String = "-" // codesign 临时 ad-hoc 签名身份占位符
    static let sigVerifierCodesignForceFlag: String = "--force" // codesign 强制覆盖已有签名参数
    static let sigVerifierCodesignKeychainFlag: String = "--keychain" // codesign 指定独立钥匙串路径参数
    static let sigVerifierCodesignRequirementsFlag: String = "--requirements" // codesign 嵌入自定义指定代码需求参数
    static let sigVerifierCodesignSignFlag: String = "--sign" // codesign 指定签名身份参数
    static let sigVerifierSHA1LinePrefix: String = "SHA-1 hash:" // security find-certificate 输出的 SHA-1 行前缀
    static let sigVerifierConfigExt: String = ".cnf" // 临时 OpenSSL 配置文件后缀
    static let sigVerifierKeyExt: String = ".key" // 临时私钥文件后缀
    static let sigVerifierPemExt: String = ".pem" // 临时 PEM 证书文件后缀
    static let sigVerifierP12Ext: String = ".p12" // 临时 PKCS#12 证书包后缀
    static let sigVerifierOpenSSLReqCmd: String = "req" // openssl 证书请求与自签子命令
    static let sigVerifierOpenSSLX509Flag: String = "-x509" // openssl 生成自签名 X.509 证书标志
    static let sigVerifierOpenSSLNewKeyFlag: String = "-newkey" // openssl 生成新密钥对参数标志
    static let sigVerifierOpenSSLRSA2048Spec: String = "rsa:2048" // 测试证书快速生成的 2048 位 RSA 规格
    static let sigVerifierOpenSSLNodesFlag: String = "-nodes" // openssl 临时私钥无口令标志
    static let sigVerifierOpenSSLConfigFlag: String = "-config" // openssl 指定配置文件参数标志
    static let sigVerifierOpenSSLKeyOutFlag: String = "-keyout" // openssl 私钥输出路径参数标志
    static let sigVerifierOpenSSLOutFlag: String = "-out" // openssl 产物输出路径参数标志
    static let sigVerifierOpenSSLDaysFlag: String = "-days" // openssl 证书有效天数参数标志
    static let sigVerifierOpenSSLDaysValue: String = "1" // 测试证书短期有效天数
    static let sigVerifierOpenSSLPkcs12Cmd: String = "pkcs12" // openssl PKCS#12 打包子命令
    static let sigVerifierOpenSSLExportFlag: String = "-export" // openssl 导出 PKCS#12 标志
    static let sigVerifierOpenSSLInKeyFlag: String = "-inkey" // openssl PKCS#12 输入私钥参数标志
    static let sigVerifierOpenSSLInFlag: String = "-in" // openssl 输入证书路径参数标志
    static let sigVerifierOpenSSLNameFlag: String = "-name" // openssl PKCS#12 别名参数标志
    static let sigVerifierOpenSSLPassOutFlag: String = "-passout" // openssl 导出密码参数标志
    static let sigVerifierOpenSSLPassPrefix: String = "pass:" // openssl 行内密码参数前缀
    static let sigVerifierSecurityCreateCmd: String = "create-keychain" // security 创建独立钥匙串子命令
    static let sigVerifierSecuritySetSettingsCmd: String = "set-keychain-settings" // security 配置钥匙串锁定策略子命令
    static let sigVerifierSecurityUnlockCmd: String = "unlock-keychain" // security 解锁临时钥匙串子命令
    static let sigVerifierSecurityListCmd: String = "list-keychains" // security 查询与设置钥匙串搜索列表子命令
    static let sigVerifierSecurityImportCmd: String = "import" // security 导入 p12 身份子命令
    static let sigVerifierSecurityPartitionCmd: String = "set-key-partition-list" // security 设置无弹窗分区列表子命令
    static let sigVerifierSecurityFindCertCmd: String = "find-certificate" // security 查询证书指纹子命令
    static let sigVerifierSecurityDeleteCmd: String = "delete-keychain" // security 删除临时钥匙串子命令
    static let sigVerifierSecurityDomainFlag: String = "-d" // security 指定钥匙串作用域参数标志
    static let sigVerifierSecurityUserDomain: String = "user" // security 当前用户级钥匙串作用域名称
    static let sigVerifierSecuritySetListFlag: String = "-s" // security 覆盖写入钥匙串搜索列表参数标志
    static let sigVerifierSecuritySettingsLockTimeoutFlag: String = "-lut" // security 设置休眠锁定与超时参数标志
    static let sigVerifierKeychainLockTimeoutSeconds: String = "21600" // 临时钥匙串防中途自动锁定的超时秒数
    static let sigVerifierSecurityPassFlag: String = "-p" // security 钥匙串密码参数标志
    static let sigVerifierSecurityImportPassFlag: String = "-P" // security p12 导入密码参数标志
    static let sigVerifierSecurityKeychainFlag: String = "-k" // security 目标钥匙串参数标志
    static let sigVerifierSecurityAllowAppFlag: String = "-T" // security 授权可执行工具访问私钥参数标志
    static let sigVerifierSecurityPartitionListFlag: String = "-S" // security 指定分区列表参数标志
    static let sigVerifierSecuritySilentFlag: String = "-s" // security 静默执行分区配置参数标志
    static let sigVerifierSecurityCertNameFlag: String = "-c" // security 按 CN 查找证书参数标志
    static let sigVerifierSecurityPrintSHA1Flag: String = "-Z" // security 输出证书 SHA-1 指纹参数标志
    static let sigVerifierQuoteCharacterSet: String = "\"" // 解析钥匙串路径输出时需剥离的双引号字符集
    static let sigVerifierStderrDiagnosticLimit: Int = 512 // 子进程失败时附加标准错误诊断文本的最大字符长度
    static let sigVerifierDiagnosticEllipsis: String = "..." // 诊断错误文本截断时追加的省略号后缀
    static let sigVerifierTamperAppendText: String = "\n# tampered\n" // 签名后篡改可执行文件用于触发深度校验拦截的字节

    static let updateMarkdownRichNotes: String = """
    ### 安装方式（macOS 15.0+）

    - **拖拽安装**：下载 `SmartDesktop-0.2.0.dmg` 并移入 **Applications**。
      - 嵌套项：支持 *斜体*、~~删除线~~ 与 [发布页](https://github.com/ryanhe919/mac-smart-desktop)。

    1. 校验 `SHA256SUMS.txt`
    2. 重启完成更新

    > 本地 `state.db` 与钥匙串配置均完整保留。

    ---

    ```bash
    shasum -a 256 -c SHA256SUMS.txt
    ```

    ```
    plain code block
    ```
    """ // 覆盖全部块级与行内 Markdown 语法的原生视图渲染夹具
    static let updateMarkdownEmptyNotes: String = "" // 空发布说明渲染夹具
    static let updateMarkdownWhitespaceNotes: String = "   \t\r\n  " // 纯空白发布说明渲染夹具
    static let updateMarkdownRenderWidth: CGFloat = 560 // 独立发布说明视图离屏托管布局宽度
    static let updateMarkdownRenderHeight: CGFloat = 420 // 独立发布说明视图离屏托管布局高度
    static let updateSectionRenderWidth: CGFloat = 640 // 软件更新设置分组离屏托管布局宽度
    static let updateSectionRenderHeight: CGFloat = 480 // 软件更新设置分组离屏托管布局高度
    static let updateMarkdownMinRichBlockCount: Int = 7 // 丰富 Markdown 渲染夹具解析后的最低预期块数量
    static let updateMarkdownNestedAndLargeOrderedNotes: String = """
    1. First top item
      1. Nested first
      2. Nested second
    2. Second top item

    999999999. Nine digit boundary

    1000000000. Ten digit paragraph fallback
    """ // 覆盖多级嵌套、九位合法大编号与十位段落降级的有序列表渲染夹具
    static let updateMarkdownAlternateNotes: String = "### Hotfix\n\n- Fixed `cache` invalidation" // 用于校验 SettingsViewModel 发布说明缓存切换刷新的替代输入
    static let updateMarkdownNestedOrderedExpectedBlockCount: Int = 3 // 嵌套与大编号有序列表渲染夹具解析后的预期块数
    static let updateMarkdownSaturatedItemLabels: [String] = ["saturated-first", "saturated-second"] // 验证 Int.max 饱和有序列表安全插值渲染的两项测试文案
}
