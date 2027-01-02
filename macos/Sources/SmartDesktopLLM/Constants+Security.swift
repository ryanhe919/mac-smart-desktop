// 扩展 LLMConstants 收口隐私脱敏规则、沙箱禁令、Rust 深度审计规则与 HTTP 流式安全上限常量。
import Foundation
import SmartDesktopCore

/// 扩展 LLMConstants 集中管理隐私黑名单、密钥脱敏、沙箱与 Rust 安全审计规则及传输安全阈值。
public extension LLMConstants {
    static let redactionPlaceholderTokens: [String] = [
        redactedAPIKeyToken,
        redactedSecretToken,
        redactedValueToken,
        redactedPrivateURLToken,
        redactedDomainToken,
    ] // 隐私脱敏替换后可能出现在文本末尾的占位符标记表

    static let redactionAPIKeyPatternMarkers: [String] = [
        "AIza",
        "sk-ant-",
        "sk-",
        "AKIA",
    ] // 将共享脱敏规则归类为 API Key 占位符的模式特征片段表
    static let redactionKVPatternMarker: String = "password|passwd|pwd" // 识别共享键值赋值脱敏规则的特征片段
    static let redactionKVOriginalKeyPrefix: String = "(api[_-]?key|" // 共享键值规则中待扩充额外密钥前缀的锚点片段
    static let redactionKVExpandedKeyPrefix: String =
        "(client[_-]?secret|private[_-]?key|refresh[_-]?token|api[_-]?key|" // 扩充客户端密钥、私钥与刷新令牌后的键名匹配片段
    static let redactionKVValueWildcard: String = #"[^\s'\",;}{]+"# // 共享键值规则中待注入防覆盖前瞻的值匹配片段
    static let redactionKVProtectedValueWildcard: String = #"(?!\[REDACTED)[^\s'\",;}{]+"# // 防止二次覆盖已脱敏占位符的值匹配片段

    static let redactionPatterns: [(pattern: String, replacement: String)] = buildRedactionPatterns() // 基于 CoreConstants 共享规则派生的外发上下文脱敏规则表

    static let privacyBlockedDomains: [String] = CoreConstants.privacyBlockedDomains // 复用 CoreConstants 共享的隐私黑名单域名唯一真源列表

    static let privacyBlockedHostLabels: Set<String> = CoreConstants.privacyHostLabels // 复用 CoreConstants 共享的隐私主机标签唯一真源集合

    static let privacyBlockedHostLabelFQDNPrefix: String = #"(?i)(?<![A-Za-z0-9_.-])(?:[A-Za-z0-9-]+\.)*(?:"# // 脱敏裸文本隐私主机标签完整域名正则前缀
    static let privacyBlockedHostLabelFQDNSuffix: String =
        #")\.[A-Za-z0-9-]+\.(?:com|net|org|io|cn|co|app|dev|cloud|ai|gov|edu|bank|internal|local)(?![A-Za-z0-9-])"# // 脱敏裸文本隐私主机标签完整域名正则后缀
    static let privacyBlockedHostLabelFQDNPattern: String =
        privacyBlockedHostLabelFQDNPrefix
            + CoreConstants.privacyHostLabels.sorted().joined(separator: "|")
            + privacyBlockedHostLabelFQDNSuffix // 基于共享隐私主机标签集合动态拼装的完整域名脱敏正则

    /// 基于 CoreConstants 共享密钥脱敏规则映射出带精细占位符与防覆盖前瞻的上下文脱敏规则表。
    private static func buildRedactionPatterns() -> [(pattern: String, replacement: String)] {
        CoreConstants.appLogSecretPatterns.map { entry in
            if entry.pattern.contains(redactionKVPatternMarker) {
                let expandedPattern = entry.pattern
                    .replacingOccurrences(of: redactionKVOriginalKeyPrefix, with: redactionKVExpandedKeyPrefix)
                    .replacingOccurrences(of: redactionKVValueWildcard, with: redactionKVProtectedValueWildcard)
                let replacement = entry.replacement.replacingOccurrences(
                    of: CoreConstants.appLogRedactedPlaceholder,
                    with: redactedValueToken
                )
                return (expandedPattern, replacement)
            }
            let targetToken = redactionAPIKeyPatternMarkers.contains { entry.pattern.contains($0) }
                ? redactedAPIKeyToken
                : redactedSecretToken
            let replacement = entry.replacement.replacingOccurrences(
                of: CoreConstants.appLogRedactedPlaceholder,
                with: targetToken
            )
            return (entry.pattern, replacement)
        }
    }

    static let thinkingStreamLongSecretTokenPrefixes: [String] = [
        "password=",
        "password:",
        "passwd=",
        "passwd:",
        "pwd=",
        "pwd:",
        "secret=",
        "secret:",
        "token=",
        "token:",
        "api_key=",
        "api_key:",
        "api-key=",
        "api-key:",
        "apikey=",
        "apikey:",
        "access_token=",
        "access_token:",
        "access-token=",
        "access-token:",
        "auth_token=",
        "auth_token:",
        "auth-token=",
        "auth-token:",
        "refresh_token=",
        "refresh_token:",
        "client_secret=",
        "client_secret:",
        "private_key=",
        "private_key:",
        "bearer ",
        "ghp_",
        "gho_",
        "ghu_",
        "ghs_",
        "ghr_",
        "github_pat_",
        "sk-",
        "aiza",
        "akia",
        "asia",
        "xoxb-",
        "xoxp-",
        "xoxa-",
        "xoxr-",
        "xoxs-",
        "http://",
        "https://",
    ] // 流式思考强制冲刷超长连续令牌时触发后续分片持续脱敏的敏感前缀小写表

    static let sandboxForbiddenRules: [(rule: String, pattern: String, message: String)] = [
        ("external_script", #"(?i)<\s*script\b[^>]*\bsrc\s*="#, "Forbidden external <script src=...> tag"),
        ("external_link", #"(?i)<\s*link\b[^>]*\bhref\s*="#, "Forbidden external <link href=...> tag"),
        ("forbidden_meta", #"(?i)<\s*meta\b"#, "Forbidden <meta> tag"),
        ("forbidden_base", #"(?i)<\s*base\b"#, "Forbidden <base> tag"),
        ("forbidden_iframe", #"(?i)<\s*iframe\b"#, "Forbidden nested <iframe> tag"),
        ("forbidden_object", #"(?i)<\s*object\b"#, "Forbidden <object> tag"),
        ("forbidden_embed", #"(?i)<\s*embed\b"#, "Forbidden <embed> tag"),
        ("forbidden_form", #"(?i)<\s*form\b"#, "Forbidden <form> tag"),
        ("network_fetch", #"\bfetch\s*\("#, "Forbidden network API fetch()"),
        ("network_xhr", #"\bXMLHttpRequest\b"#, "Forbidden network API XMLHttpRequest"),
        ("network_websocket", #"\bWebSocket\b"#, "Forbidden network API WebSocket"),
        ("network_eventsource", #"\bEventSource\b"#, "Forbidden network API EventSource"),
        ("network_beacon", #"\bsendBeacon\b"#, "Forbidden network API sendBeacon"),
        ("dynamic_eval", #"\beval\s*\("#, "Forbidden dynamic code execution eval()"),
        ("dynamic_function", #"\bnew\s+Function\b"#, "Forbidden dynamic code execution new Function"),
        ("dynamic_function_call", #"(?<![.\w])Function\s*\("#, "Forbidden dynamic code execution Function()"),
        ("escape_window_top", #"\bwindow\s*\.\s*top\b"#, "Forbidden host escape window.top"),
        ("escape_window_parent", #"\bwindow\s*\.\s*parent\b"#, "Forbidden host escape window.parent"),
        ("escape_window_webkit", #"\bwindow\s*\.\s*webkit\b"#, "Forbidden native bridge access window.webkit"),
        (
            "forbidden_location_navigation",
            #"(?<![.\w$])(?:(?:window|self|globalThis|document)\s*\.\s*)?location\s*(?:=|\.\s*(?:href|assign|replace)\b)"#,
            "Forbidden location navigation assignment or method call"
        ),
        ("escape_cookie", #"\bdocument\s*\.\s*cookie\b"#, "Forbidden document.cookie access"),
        ("escape_local_storage", #"\blocalStorage\b"#, "Forbidden localStorage access; use SmartDesktop.storage"),
        ("escape_session_storage", #"\bsessionStorage\b"#, "Forbidden sessionStorage access; use SmartDesktop.storage"),
        ("escape_indexed_db", #"\bindexedDB\b"#, "Forbidden indexedDB access; use SmartDesktop.storage"),
        ("forbidden_run_shell", #"\brun_shell\b"#, "Forbidden arbitrary shell execution action run_shell"),
    ] // 沙箱微组件静态安全审计拦截的危险标签、导航跳转、外网与越权规则表

    static let rustLexHexByteEscapeDigits: Int = 2 // Rust 普通字符串 \xNN 十六进制字节转义的固定位数
    static let rustLexMaxUnicodeEscapeScanLength: Int = 16 // Rust \u{...} 扫描右花括号的最大字符跨度上限
    static let rustLexMaxUnicodeEscapeHexDigits: Int = 6 // Rust \u{...} 允许的最大十六进制有效数字个数

    static let rustAuditForbiddenImportSuffixes: [String] = [
        "fs::write",
        "fs::copy",
        "fs::rename",
        "fs::set_permissions",
        "fs::create_dir",
        "fs::create_dir_all",
        "fs::hard_link",
        "fs::symlink",
        "fs::symlink_file",
        "fs::symlink_dir",
        "fs::soft_link",
        "fs::remove_file",
        "fs::remove_dir",
        "fs::remove_dir_all",
        "fs::OpenOptionsExt",
        "fs::PermissionsExt",
        "fs::*",
        "process::CommandExt",
        "process::*",
        "net::ToSocketAddrs",
        "net::*",
    ] // 禁止直接或通配符 use 导入的危险文件系统、进程扩展与网络路径后缀表

    static let rustAuditForbiddenTypeAliasTargets: Set<String> = [
        "Command",
        "TcpStream",
        "TcpListener",
        "UdpSocket",
        "OpenOptions",
        "File",
    ] // 禁止通过 Rust type 别名重命名绕过安全审计的核心敏感类型名称集合

    static let rustAuditTypeAliasPattern: String =
        #"\btype\s+[A-Za-z_][A-Za-z0-9_]*[^;{}]*=\s*([^;{}]+);"# // 提取 Rust 源码中所有 type 类型别名右值表达式的正则
    static let rustAuditIdentifierPattern: String =
        #"\b[A-Za-z_][A-Za-z0-9_]*\b"# // 提取类型表达式中全部独立 Rust 标识符的正则
    static let rustAuditOpenOptionsContextPattern: String =
        #"\b(?:OpenOptions|File\s*::\s*options\s*\()"# // 检测源码是否引用 OpenOptions 或 File::options 的正则
    static let rustAuditOpenOptionsAnyMethodPattern: String =
        #"\.\s*(?:write|create|create_new|truncate|append)\s*\("# // 检测 OpenOptions 写/建/截断/追加模式方法调用的正则
    static let rustAuditOpenOptionsStrictMethodPattern: String =
        #"\.\s*(?:write|create|create_new|append)\s*\("# // 无 OpenOptions 上下文时仍须核查非常量假值的写建追加方法正则
    static let rustAuditOpenOptionsFalseLiteral: String = "false" // OpenOptions 写类选项唯一放行的静态布尔字面量值
    static let rustAuditSendToCallPattern: String =
        #"\.\s*send_to\s*\("# // 检测 UdpSocket::send_to 数据报发送调用点的正则
    static let rustAuditUdpSocketMarkerPattern: String =
        #"\bUdpSocket\b"# // 检测源码是否使用 UdpSocket 的正则
    static let rustAuditMethodConnectCallPattern: String =
        #"\.\s*connect\s*\("# // 检测套接字实例方法 .connect(...) 调用点的正则
    static let rustAuditStaticStringArrayPattern: String =
        #"^&?\s*\[\s*(?:\"__SD_STR_\d+__\"(?:\s*,\s*\"__SD_STR_\d+__\")*\s*,?\s*)?\]$"# // 判断表达式是否严格由静态字符串字面量数组构成的正则
    static let rustAuditOsascriptShellNeedle: String = "do shell script" // 存在 osascript 调用时全文件高危禁用的 Shell 桥接特征片段
    static let rustAuditURLTrimCharacters = CharacterSet(charactersIn: "),;].") // 清洗提取出的 HTTP URL 尾部标点字符集合
    static let rustAuditIPv6LoopbackPortPrefix: String = "[::1]:" // IPv6 本机回环带端口套接字地址的固定前缀
    static let rustAuditMaxPortNumber: Int = 65_535 // 合法 TCP/UDP 端口号最大值

    static let httpScheme: String = "http" // 明文 HTTP URL 协议名
    static let httpsScheme: String = "https" // 加密 HTTPS URL 协议名
    static let cliEndOfOptionsFlag: String = "--" // 隔离 CLI 位置参数防止选项注入的双短横分隔符
    static let maxHTTPStreamResponseBytes: Int = 16 * 1024 * 1024 // 流式 HTTP 响应体最大允许缓冲字节上限（16 MiB）
    static let maxHTTPStreamLineBytes: Int = 4 * 1024 * 1024 // 流式 HTTP 单行最大允许缓冲字节上限（4 MiB）
    static let maxHTTPErrorResponseBytes: Int = 1024 * 1024 // 非 2xx 流式错误响应体最大允许缓冲字节上限（1 MiB）
}
