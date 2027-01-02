// 扩展 CoreConstants 收口统一持久化轮转运行日志目录、容量阈值、脱敏正则与截断常量。
import Foundation

/// 扩展 CoreConstants 定义持久化运行日志路径、轮转容量、隐私脱敏规则与画布日志边界常量。
public extension CoreConstants {
    static let logsLibraryRelativePath: String = "Library/Logs" // 用户主目录下存放系统应用日志的相对目录
    static let logsDirectoryName: String = "SmartDesktop" // 应用持久化运行日志子目录名
    static let appLogFileName: String = "smartdesktop.log" // 当前活跃运行日志文件名
    static let appLogSingleFileMaxBytes: Int = 2_097_152 // 单个运行日志文件触发轮转的字节上限（2 MiB）
    static let appLogMaxRotatedFiles: Int = 2 // 轮转归档保留的历史运行日志文件个数上限
    static let appLogMaxMemoryEntries: Int = 300 // 内存环形缓冲保留的近期运行日志条数上限
    static let appLogMaxMessageChars: Int = 1_024 // 单条运行日志主消息允许保留的最大字符数
    static let appLogMaxDetailChars: Int = 1_536 // 单条运行日志附加详情允许保留的最大字符数
    static let appLogDefaultExportLimit: Int = 80 // 导出尾部运行日志文本默认保留的条数上限
    static let appLogQueueLabel: String = "com.smartdesktop.applog.writer" // 持久化运行日志串行落盘队列标签
    static let appLogRedactedPlaceholder: String = "[REDACTED]" // 日志脱敏替换敏感密钥与令牌的统一占位符
    static let appLogHomePlaceholder: String = "~" // 日志脱敏替换当前用户主目录前缀的波浪号占位符
    static let appLogTruncationEllipsis: String = "…" // 超长运行日志字段截断后追加的省略号后缀
    static let appLogHomeTildePath: String = "~/Library/Logs/SmartDesktop/smartdesktop.log" // 脱敏诊断摘要展示的日志路径
    static let appLogMaxCanvasScopeLength: Int = 64 // 画布上报运行日志作用域标识允许的最大字符长度
    static let appLogMaxCanvasMessageLength: Int = 1_024 // 画布上报运行日志主消息允许的最大字符长度
    static let appLogMaxCanvasDetailLength: Int = 2_048 // 画布上报运行日志详情允许的最大字符长度
    static let appLogXCTestEnvKey: String = "XCTestConfigurationFilePath" // 识别单元测试运行环境的环境变量键名
    static let appLogTestProcessNeedles: [String] = [
        "xctest",
        "swiftpm-testing-helper",
    ] // 识别单元测试宿主进程以默认关闭磁盘落盘的进程名特征表
    static let privacyBlockedDomains: [String] = [
        "1password.com",
        "bitwarden.com",
        "lastpass.com",
        "dashlane.com",
        "keepass.info",
        "icloud.com",
        "accounts.google.com",
        "mail.google.com",
        "login.microsoftonline.com",
        "login.live.com",
        "appleid.apple.com",
        "id.apple.com",
        "okta.com",
        "auth0.com",
        "chase.com",
        "bankofamerica.com",
        "wellsfargo.com",
        "citibank.com",
        "hsbc.com",
        "paypal.com",
        "stripe.com",
        "alipay.com",
        "pay.weixin.qq.com",
        "icbc.com.cn",
        "cmbchina.com",
        "ccb.com",
        "abchina.com",
        "boc.cn",
    ] // 全仓库共享的银行、支付、密码管理器与隐私认证黑名单域名唯一真源列表
    static let privacyHostLabels: Set<String> = [
        "login",
        "signin",
        "auth",
        "oauth",
        "sso",
        "bank",
        "ebank",
        "pay",
        "payment",
        "payments",
        "checkout",
        "wallet",
        "vault",
        "passwords",
    ] // 全仓库共享的银行支付与登录鉴权隐私子域名标签唯一真源集合
    static let appLogSecretPatterns: [(pattern: String, replacement: String)] = [
        (#"AIza[0-9A-Za-z_\-]{20,}"#, appLogRedactedPlaceholder),
        (#"\bsk-ant-[A-Za-z0-9_\-]{16,}"#, appLogRedactedPlaceholder),
        (#"\bsk-[A-Za-z0-9_\-]{16,}"#, appLogRedactedPlaceholder),
        (#"\b(?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{20,}"#, appLogRedactedPlaceholder),
        (#"\bgithub_pat_[A-Za-z0-9_]{20,}"#, appLogRedactedPlaceholder),
        (#"\b(?:AKIA|ASIA)[0-9A-Z]{16}\b"#, appLogRedactedPlaceholder),
        (#"\bxox[baprs]-[0-9A-Za-z\-]{10,}"#, appLogRedactedPlaceholder),
        (
            #"-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----[\s\S]*?-----END [A-Z0-9 ]*PRIVATE KEY-----"#,
            appLogRedactedPlaceholder
        ),
        (#"-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----"#, appLogRedactedPlaceholder),
        (#"(?i)(bearer\s+)[A-Za-z0-9._~+/=-]{8,}"#, "$1\(appLogRedactedPlaceholder)"),
        (
            #"(?i)\b(api[_-]?key|access[_-]?token|auth[_-]?token|token|secret|password|passwd|pwd)"#
                + #"\s*([:=])\s*['\"]?[^\s'\",;}{]+['\"]?"#,
            "$1$2\(appLogRedactedPlaceholder)"
        ),
    ] // 运行日志与全仓库脱敏器共享的 API Key、PAT、AWS、Slack、PEM 私钥、Bearer 令牌与敏感键值正则规则表
}
