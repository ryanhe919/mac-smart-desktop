// 扩展 LLMConstants 收口 Rust 插件 AI 编写、静态安全审计、编译自修正与意图路由常量。
import Foundation

/// 扩展 LLMConstants 统一管理 Rust 插件代码生成、审计规则、自修正上限与意图词表。
public extension LLMConstants {
    static let rustPluginCodeGenTimeoutSeconds: TimeInterval = 135.0 // 单次 Rust 插件与沙箱双端代码生成超时秒数
    static let rustPluginGenerationBudgetSeconds: TimeInterval = 240.0 // 单次 Rust 插件代码生成、双审计与编译自修正的累计耗时硬上限秒数
    static let rustPluginMaxAuditRetryCount: Int = 2 // Rust 与沙箱静态安全审计未通过时的最大自修正轮次
    static let rustPluginMaxCompileRetryCount: Int = 2 // rustc 编译失败带 stderr 反馈的最大自修正轮次
    static let rustPluginMaxSourceBytes: Int = 65_536 // AI 生成单文件 Rust 源码最大允许字节数
    static let rustPluginStatusThinking: String = "正在设计 Rust 原生采集插件与液态玻璃小组件…" // Rust 插件规划进度提示
    static let rustPluginStatusAuditing: String = "正在执行 Rust 源码与沙箱双层静态安全审计…" // 双层安全审计进度提示
    static let rustPluginStatusAuditRetryingFormat: String =
        "双层安全审计未通过，正在自动修正重试（第 %d/%d 轮）…" // 双层静态安全审计未通过进入自修正重试的中文进度提示模板
    static let rustPluginStatusCompiling: String = "正在调用本机 rustc 编译原生采集插件…" // 本机编译进度提示
    static let rustPluginStatusCompileRetryingFormat: String =
        "rustc 编译未通过，正在结合报错信息自动修复（第 %d/%d 轮）…" // 本机编译失败进入自修正重试的中文进度提示模板
    static let rustPluginStatusBudgetExceeded: String =
        "剩余时间预算不足，已提前停止重试以避免超时" // 剩余预算低于降级门槛时提前收敛的领域错误提示文案
    static let rustPluginStatusPendingReady: String = "Rust 插件已编译就绪，请在桌面卡片审查源码后点击「批准并运行」" // 待授权完成文案
    static let rustPluginStatusAutoApprovedReady: String = "Rust 插件已编译并自动启动运行" // 自动批准完成文案

    static let rustPluginIntentKeywords: [String] = [
        "rust 插件",
        "rust插件",
        "rust 小组件",
        "rust小组件",
        "rust plugin",
        "cpu 温度",
        "cpu温度",
        "gpu 温度",
        "gpu温度",
        "硬件温度",
        "芯片功耗",
        "功耗监控",
        "内存占用",
        "内存监控",
        "内存使用",
        "磁盘空间",
        "磁盘剩余",
        "硬盘空间",
        "电池温度",
        "电池健康",
        "电池电量",
        "风扇转速",
        "docker",
        "kubernetes",
        "k8s",
        "网络流量",
        "实时网速",
        "系统监控",
        "硬件监控",
        "自定义采集",
        "system metrics",
        "cpu usage",
        "memory usage",
        "disk space",
        "battery health",
        "docker containers",
    ] // 识别需要生成 Rust 原生采集插件以突破内置六主题边界的意图关键词表

    static let rustAuditForbiddenRules: [(rule: String, pattern: String, message: String)] = [
        ("forbidden_unsafe", #"\bunsafe\s*(?:\{|fn\b|trait\b|impl\b)"#, "Forbidden unsafe Rust block or declaration"),
        ("forbidden_extern_c", #"\bextern\s+\"C\""#, "Forbidden raw C FFI extern \"C\" declaration"),
        ("forbidden_link_attr", #"#\[\s*link\s*\("#, "Forbidden native #[link(...)] FFI attribute"),
        ("forbidden_fs_write", #"\bfs\s*::\s*write\b"#, "Forbidden filesystem write API fs::write"),
        ("forbidden_fs_remove_file", #"\bremove_file\b"#, "Forbidden filesystem delete API remove_file"),
        ("forbidden_fs_remove_dir", #"\bremove_dir(?:_all)?\b"#, "Forbidden filesystem delete API remove_dir"),
        ("forbidden_fs_copy_rename", #"\bfs\s*::\s*(?:copy|rename|set_permissions)\b"#, "Forbidden filesystem mutation API"),
        ("forbidden_file_create", #"\bFile\s*::\s*create(?:_new)?\b"#, "Forbidden file creation API File::create"),
        ("forbidden_open_options_write", #"\.\s*(?:write|create|create_new|truncate|append)\s*\(\s*true\s*\)"#, "Forbidden OpenOptions write mode"),
    ] // RustCodeAuditor 严格拦截 unsafe、FFI 与文件写入删除的静态正则规则表

    static let rustAuditSensitivePathNeedles: [String] = [
        "/.ssh",
        "~/.ssh",
        "/.aws",
        "~/.aws",
        "keychains",
        "keychain",
        "login data",
        "chrome/default",
        "firefox/profiles",
        "cookies.sqlite",
        "id_rsa",
        "id_ed25519",
        "/.gnupg",
        "~/.gnupg",
        ".env",
    ] // RustCodeAuditor 禁止访问的凭据目录、密钥与浏览器敏感数据库路径片段

    static let rustAuditDangerousCommands: Set<String> = [
        "rm",
        "sudo",
        "su",
        "curl",
        "wget",
        "sh",
        "zsh",
        "bash",
        "fish",
        "python",
        "python3",
        "perl",
        "ruby",
        "nc",
        "ncat",
        "ssh",
        "scp",
        "sftp",
        "chmod",
        "chown",
        "launchctl",
        "kill",
        "killall",
        "pkill",
        "diskutil",
        "dd",
        "mkfs",
        "mv",
        "cp",
    ] // RustCodeAuditor 禁止通过 Command::new 启动的危险或可写子进程黑名单

    static let rustAuditOsascriptWriteNeedles: [String] = [
        "do shell script",
        "delete ",
        "set ",
        "quit",
        "activate",
    ] // RustCodeAuditor 针对 osascript 调用禁止的写操作与越权特征片段

    static let rustAuditCommandNewPattern: String =
        #"Command\s*::\s*new\s*\(\s*\"([^\"]+)\""# // 提取 Rust 源码中 Command::new("...") 目标可执行文件名的正则
    static let rustAuditCommandUsagePattern: String =
        #"\b(?:std\s*::\s*process\s*::\s*)?Command\s*::\s*new\s*\("# // 检测源码是否调用外部子进程 API 的正则
    static let rustAuditNetworkUsagePattern: String =
        #"\b(?:TcpStream|TcpListener|UdpSocket|std\s*::\s*net)\b"# // 检测源码是否使用标准库网络 API 的正则
    static let rustAuditNetworkTargetPattern: String =
        #"(?:connect|bind)\s*\(\s*\"([^\"]+)\""# // 提取网络 connect/bind 目标地址字面量的正则
    static let rustAuditHTTPURLPattern: String =
        #"https?://([^\s\"'/;:]+)"# // 检测源码中显式外网 HTTP(S) 主机字面量的正则
    static let rustAuditLoopbackHosts: Set<String> = [
        "127.0.0.1",
        "localhost",
        "::1",
        "[::1]",
    ] // 允许在声明 networkLocalhost 时访问的本机回环主机集合

    static let rustPluginSystemPrompt: String = """
    You are SmartDesktop's Rust native plugin & Apple Liquid Glass widget architect.
    Return ONLY one valid JSON object matching RustPluginGenerationDraft:
    pluginId, name, description, topics, permissions ({readSystemMetrics, readFilesystemPaths,
    networkLocalhost, spawnSubprocess}), intervalMs (500..3600000), rustSource, widgetTitle,
    sizeHint ("S"|"M"|"L"), html, subscriptions (optional built-in SignalTopic array or null),
    actions (optional safe ActionType array or null), storage (optional boolean or null).

    PRACTICAL NATIVE COLLECTOR EXAMPLES (std-only macOS Rust):
    - System metrics: CPU/memory/disk/battery via `vm_stat`, `df`, `pmset -g batt`, `sysctl`, `uptime`.
    - Docker containers: running/stopped container status via read-only `docker ps --format ...`.
    - Git commit heatmap: authorized workspace commit counts via read-only `git log --since=...`.
    - Local Ollama models: `127.0.0.1:11434/api/ps` or `/api/tags` with `permissions.networkLocalhost=true`.
    - Network throughput: read-only interface byte counters via `netstat -ib` delta across cycles.

    STRICT RUST RULES (compiled with `rustc --edition 2021 -O src/main.rs` with ZERO external crates):
    - Use ONLY Rust `std` library (no serde, no reqwest, no external crates).
    - Keep `rustSource` concise, idiomatic, and clean (<= 220 lines) with zero redundant boilerplate.
    - Loop forever (sleeping `intervalMs`), collecting read-only local metrics and printing ONE valid
      compact JSON line (NDJSON) per cycle to stdout, then flush stdout (`io::stdout().flush()`):
      `{"topic":"plugin.<pluginId>.<metric>","data":{...},"ts":<unix_epoch_ms>}`
    - Every topic in `topics` MUST match `^plugin\\.<pluginId>\\.[a-z][a-z0-9_-]{1,31}$`.
    - NEVER use `unsafe`, `extern "C"`, `#[link]`, filesystem write/delete APIs, sensitive paths
      (`~/.ssh`, `~/.aws`, Keychains, browser Cookies/Login Data, `.env`), non-localhost network,
      or dangerous shells/commands (`sh`, `zsh`, `bash`, `curl`, `wget`, `rm`, `sudo`).
    - If calling read-only macOS diagnostic utilities via `Command::new` (e.g. `vm_stat`, `df`, `pmset`,
      `sysctl`, `uptime`, `docker`, `git`, `netstat`), you MUST set `permissions.spawnSubprocess = true`.
    - If connecting to `127.0.0.1`/`localhost`, you MUST set `permissions.networkLocalhost = true`.

    STRICT SANDBOX HTML & FULL SDK RULES (Apple Liquid Glass Bento micro-widget):
    - NEVER output <!DOCTYPE>, <html>, <head>, or <body> wrappers; output ONLY clean inner fragment +
      scoped <style>/<script> (compact target <= 14KB, zero overflow, defensive null checks).
    - Subscribe via `window.SmartDesktop.subscribe('plugin.<pluginId>.<metric>', (data) => { ... })`.
      You may ALSO combine built-in topics (`projects.recent`, `ports.listening`, `context.brief`,
      `inbox.recent`, `chrome.recent`, `system.time`) by listing them in `subscriptions`.
    - Persist user thresholds/units/toggles via `window.SmartDesktop.storage.get()` and
      `window.SmartDesktop.storage.set(patchObj)` by setting `storage: true`.
    - Trigger safe native actions via `window.SmartDesktop.action(type, payload)` ONLY from the 6 safe
      actions (`open_project_editor`, `open_in_iterm2`, `open_in_chrome`, `reveal_in_finder`,
      `quick_look_file`, `copy_text`) and declare every used action in `actions` (NEVER `run_shell`).
    - Use injected `--sd-*` Liquid Glass tokens and utility classes: `.sd-bento-grid`, `.sd-bento-grid--2`,
      `.sd-bento-grid--3`, `.sd-bento-tile`, `.sd-hero-value`, `.sd-sub-label`, `.sd-accent-pill`,
      `.sd-status-dot`, `.sd-progress-track`, `.sd-progress-fill`, `.sd-btn`, `.sd-btn-primary`,
      `.sd-icon-btn`, `.sd-input`, `.sd-segmented`, `.sd-segmented-btn`, `.sd-segmented-btn--active`,
      `.sd-row`, `.sd-badge`, `.sd-divider`, `.sd-empty`, `.sd-mono-tabular`, `.sd-truncate`.
    - NEVER draw opaque webpage boxes or nested `backdrop-filter`; NEVER use fetch, XMLHttpRequest,
      WebSocket, eval, new Function, localStorage, sessionStorage, indexedDB, window.parent/top/webkit.
    """ // 生成 Rust 单文件采集插件与全能力 Liquid Glass 沙箱组件的统一系统提示词

    static let rustPluginGenerationJSONSchema: String = """
    {"type":"object","additionalProperties":false,"required":["pluginId","name","description","topics",\
    "permissions","intervalMs","rustSource","widgetTitle","sizeHint","html","subscriptions","actions",\
    "storage"],"properties":{"pluginId":{"type":"string"},"name":{"type":"string"},"description":{\
    "type":"string"},"topics":{"type":"array","items":{"type":"string"}},"permissions":{"type":"object",\
    "additionalProperties":false,"required":["readSystemMetrics","readFilesystemPaths",\
    "networkLocalhost","spawnSubprocess"],"properties":{"readSystemMetrics":{"type":"boolean"},\
    "readFilesystemPaths":{"type":"array","items":{"type":"string"}},"networkLocalhost":{"type":"boolean"},\
    "spawnSubprocess":{"type":"boolean"}}},"intervalMs":{"type":"integer"},"rustSource":{"type":"string"},\
    "widgetTitle":{"type":"string"},"sizeHint":{"type":"string","enum":["S","M","L"]},"html":{"type":\
    "string"},"subscriptions":{"anyOf":[{"type":"null"},{"type":"array","items":{"type":"string","enum":[\
    "projects.recent","ports.listening","context.brief","inbox.recent","chrome.recent","system.time"]}}]},\
    "actions":{"anyOf":[{"type":"null"},{"type":"array","items":{"type":"string","enum":[\
    "open_project_editor","open_in_iterm2","open_in_chrome","reveal_in_finder","quick_look_file",\
    "copy_text"]}}]},"storage":{"type":["boolean","null"]}}}
    """ // 强约束模型返回 Rust 插件与全能力配套沙箱草稿的紧凑 JSON Schema 字符串
}
