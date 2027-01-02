// 扩展 LLMConstants 收口 Rust 插件 AI 编写、词法安全审计、编译自修正与意图路由常量。
import Foundation

/// 扩展 LLMConstants 统一管理 Rust 插件代码生成、词法审计规则、自修正上限与意图词表。
public extension LLMConstants {
    static let rustPluginCodeGenTimeoutSeconds: TimeInterval = noTimeoutSeconds // 单次 Rust 插件与沙箱双端代码生成默认无硬性超时
    static let rustPluginMinLocalCompileRemainingSeconds: TimeInterval = 2.0 // 显式截止时间模式下执行本机 rustc 编译所需的最小剩余预算秒数
    static let rustPluginMaxAuditRetryCount: Int = 2 // Rust 与沙箱静态安全审计未通过时的最大自修正轮次
    static let rustPluginMaxCompileRetryCount: Int = 2 // rustc 编译失败带诊断反馈的最大自修正轮次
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
    static let rustPluginEditStatusThinking: String = "正在读取现有 Rust 插件源码并规划增量修改…" // 增量修改现有 Rust 插件思考阶段进度提示
    static let rustPluginEditStatusPendingReady: String =
        "Rust 插件已基于现有源码增量重编，请在桌面卡片审查改动后点击「批准并运行」" // 增量修改待授权完成文案
    static let rustPluginEditStatusAutoApprovedReady: String =
        "Rust 插件已基于现有源码增量重编并自动重启运行" // 增量修改自动批准重启完成文案
    static let rustPluginDraftValidationErrorPrefix: String =
        "Rust plugin draft violated contract constraints:" // Rust 插件草稿字段级契约校验失败汇总错误前缀

    static let rustPluginEditIntentKeywords: [String] = [
        "rust",
        "main.rs",
        "manifest",
        "插件源码",
        "插件代码",
        "修改插件",
        "改插件",
        "重编",
        "重新编译",
        "采集",
        "采样",
        "刷新频率",
        "刷新间隔",
        "轮询",
        "数据源",
        "数据来源",
        "后端",
        "字段",
        "新增指标",
        "增加指标",
        "监控项",
        "双向指令",
        "指令",
        "命令",
        "权限",
        "解析",
        "漏检",
        "抓不到",
        "没数据",
        "无数据",
        "不准确",
        "不准",
        "统计逻辑",
        "过滤规则",
        "进程名",
        "目录路径",
        "端口探活",
        "interval",
        "topic",
        "command",
        "collector",
        "backend",
        "sensor",
        "source code",
        "telemetry",
        "scrape",
        "poll",
        "metric",
        "parse",
        "stdout",
        "ndjson",
    ] // 识别针对已绑定 Rust 插件的卡片需要修改底层采集逻辑、数据源、频率或契约的增量编辑关键词表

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
        "ai agent",
        "subagent",
        "子代理",
        "agent 监控",
        "agent监控",
        "session 监控",
        "session监控",
        "会话监控",
        "本地进程",
        "进程监控",
        "工作小镇",
        "工位",
        "claude code",
        "codex",
        "orca",
    ] // 识别需要生成 Rust 原生采集插件以突破内置六主题边界的意图关键词表

    static let rustLexStringTokenPrefix: String = "__SD_STR_" // 词法预处理器替换字符串字面量的占位符前缀
    static let rustLexStringTokenSuffix: String = "__" // 词法预处理器替换字符串字面量的占位符后缀
    static let rustLexMaxCharLiteralLength: Int = 12 // 词法预处理器解析转义字符字面量的最大字符跨度
    static let rustLexSingleStringTokenPattern: String =
        #"^\"__SD_STR_(\d+)__\"$"# // 判断表达式是否为单一静态字符串字面量占位的正则
    static let rustLexAnyStringTokenPattern: String =
        #"\"__SD_STR_(\d+)__\""# // 从去注释代码视图中提取全部字符串字面量占位编号的正则
    static let rustAuditUseStatementPattern: String =
        #"\buse\s+([^;]+);"# // 提取 Rust 源码中全部 use 导入语句的正则
    static let rustAuditUseAliasPattern: String =
        #"^(.+?)\s+as\s+([A-Za-z_][A-Za-z0-9_]*)$"# // 拆分 Rust use 导入树单条别名映射的正则
    static let rustAuditExternABIPattern: String =
        #"\bextern\s+\"__SD_STR_(\d+)__\""# // 检测去注释代码视图中 extern ABI 字符串声明的正则
    static let rustAuditForbiddenExternABIs: Set<String> = [
        "C",
        "C-unwind",
        "system",
        "system-unwind",
    ] // 禁止在插件源码中声明的原生 C FFI ABI 名称集合
    static let rustAuditSDKUsagePattern: String =
        #"\bsd_plugin_sdk\s*::"# // 检测源码是否接入内置 sd_plugin_sdk 微 SDK 的正则
    static let rustAuditLoopPattern: String =
        #"\b(?:loop|while)\b"# // 检测源码是否存在常驻循环体的正则
    static let rustAuditPrintlnPattern: String =
        #"\bprintln!\s*\("# // 检测源码是否直接调用标准输出宏 println! 的正则
    static let rustAuditFlushPattern: String =
        #"\.\s*flush\s*\(\s*\)"# // 检测源码是否显式调用 flush() 刷新标准输出缓冲的正则
    static let rustAuditRunCmdReadonlyPattern: String =
        #"\.\s*run_cmd_readonly\s*\("# // 检测通过 SDK 只读命令辅助发起子进程调用的正则
    static let rustAuditNetworkCallPattern: String =
        #"\b(?:TcpStream|TcpListener|UdpSocket)\s*::\s*(?:connect_timeout|connect|bind)\s*\("# // 检测标准库套接字连接或绑定调用点的正则
    static let rustAuditTupleHostPattern: String =
        #"^\(\s*(?:&\s*)?\"__SD_STR_(\d+)__\"\s*,[^)]+\)$"# // 匹配元组形式网络地址字面量 (host, port) 的正则
    static let rustAuditLoopbackTuplePatterns: [String] = [
        #"^\(\s*(?:(?:std\s*::\s*net\s*::\s*)?(?:Ipv4Addr|Ipv6Addr)\s*::\s*LOCALHOST|\[\s*127\s*,\s*0\s*,\s*0\s*,\s*1\s*\])\s*,[^)]+\)$"#,
    ] // 允许的纯常量回环元组套接字地址写法正则表
    static let rustAuditOsascriptName: String = "osascript" // 需对相邻调用参数执行写关键词审查的 macOS 脚本工具名

    static let rustAuditForbiddenRules: [(rule: String, pattern: String, message: String)] = [
        ("forbidden_unsafe", #"\bunsafe\s*(?:\{|fn\b|trait\b|impl\b)"#, "Forbidden unsafe Rust block or declaration"),
        ("forbidden_link_attr", #"#\s*!?\s*\[\s*link\s*\("#, "Forbidden native #[link(...)] FFI attribute"),
        ("forbidden_include_macro", #"\b(?:include_str|include_bytes|include)\s*!"#, "Forbidden compile-time host file inclusion macro"),
        ("forbidden_env_macro", #"\b(?:option_env|env)\s*!"#, "Forbidden compile-time host environment macro"),
        ("forbidden_path_attr", #"#\s*!?\s*\[\s*path\b"#, "Forbidden #[path = ...] module file inclusion attribute"),
        ("forbidden_raw_identifier", #"\br#"#, "Forbidden raw identifier prefix r#"),
        ("forbidden_macro_rules", #"\bmacro_rules\s*!"#, "Forbidden macro_rules! meta-programming declaration"),
        ("forbidden_to_socket_addrs", #"\bToSocketAddrs\b"#, "Forbidden ToSocketAddrs dynamic address resolution"),
        ("forbidden_fs_write", #"\bfs\s*::\s*write\b"#, "Forbidden filesystem write API fs::write"),
        ("forbidden_fs_remove_file", #"\bremove_file\b"#, "Forbidden filesystem delete API remove_file"),
        ("forbidden_fs_remove_dir", #"\bremove_dir(?:_all)?\b"#, "Forbidden filesystem delete API remove_dir"),
        ("forbidden_fs_copy_rename", #"\bfs\s*::\s*(?:copy|rename|set_permissions)\b"#, "Forbidden filesystem mutation API"),
        ("forbidden_fs_link_mkdir", #"\bfs\s*::\s*(?:hard_link|symlink|create_dir(?:_all)?)\b"#, "Forbidden filesystem link or directory creation API"),
        ("forbidden_file_create", #"\bFile\s*::\s*create(?:_new)?\b"#, "Forbidden file creation API File::create"),
        ("forbidden_open_options_ufcs", #"\bOpenOptions\s*::\s*(?:write|create|create_new|truncate|append)\s*\("#, "Forbidden OpenOptions write mode"),
        ("forbidden_open_options_write", #"\.\s*(?:write|create|create_new|truncate|append)\s*\(\s*true\s*\)"#, "Forbidden OpenOptions write mode"),
    ] // RustCodeAuditor 在去注释并展开别名后严格拦截 unsafe、FFI、编译期宿主机读取与文件写入删除的规则表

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
        "security",
        "open",
        "osacompile",
        "swift",
        "node",
        "sqlite3",
        "defaults",
    ] // RustCodeAuditor 禁止通过 Command::new 或 run_cmd_readonly 启动的危险或可写子进程黑名单

    static let rustAuditOsascriptWriteNeedles: [String] = [
        "do shell script",
        "delete ",
        "set ",
        "quit",
        "activate",
    ] // RustCodeAuditor 针对 osascript 相邻调用参数禁止的写操作与越权特征片段

    static let rustAuditCommandUsagePattern: String =
        #"\b(?:std\s*::\s*process\s*::\s*)?Command\s*::\s*new\s*\("# // 检测去注释展开别名后是否调用 Command::new 的正则
    static let rustAuditNetworkUsagePattern: String =
        #"\b(?:TcpStream|TcpListener|UdpSocket|std\s*::\s*net)\b"# // 检测源码是否使用标准库网络 API 的正则
    static let rustAuditHTTPURLPattern: String =
        #"https?://[^\s\"'<>]+"# // 检测字符串字面量池中显式 HTTP(S) URL 以便用 URL.host 校验回环白名单的正则
    static let rustAuditLoopbackHosts: Set<String> = [
        "127.0.0.1",
        "localhost",
        "::1",
        "[::1]",
    ] // 允许在声明 networkLocalhost 时访问的本机回环主机集合

    static let sandboxStyleBlockPattern: String =
        #"(?is)<\s*style\b[^>]*>(.*?)</\s*style\s*>"# // 提取沙箱 HTML 中所有 style 样式块正文的正则
    static let sandboxInlineStyleDoubleQuotePattern: String =
        #"(?is)\bstyle\s*=\s*\"([^\"]*)\""# // 提取双引号内联 style 属性值的正则
    static let sandboxInlineStyleSingleQuotePattern: String =
        #"(?is)\bstyle\s*=\s*'([^']*)'"# // 提取单引号内联 style 属性值的正则
    static let sandboxCSSCommentPattern: String =
        #"/\*[\s\S]*?\*/"# // 剥离 CSS 块注释以避免误杀注释中 backdrop-filter 文本的正则
    static let sandboxBackdropFilterDeclPattern: String =
        #"(?i)(?:^|[;{\s])(?:-webkit-)?backdrop-filter\s*:\s*([^;}\"']+)"# // 匹配任意 backdrop-filter 与 WebKit 前缀声明的正则
    static let sandboxCSSImportantPattern: String =
        #"(?i)\s*!important\s*$"# // 归一化 CSS 属性值时剥离尾部 !important 修饰符的正则
    static let sandboxBackdropFilterAllowedValue: String = "none" // 沙箱内唯一允许声明的 backdrop-filter 取值

    static let rustPluginSystemPrompt: String = """
    You are SmartDesktop's Contract-First Rust native plugin & Apple Liquid Glass widget architect.
    Return ONLY one valid JSON object matching RustPluginGenerationDraft:
    pluginId, name, description, topics, permissions ({readSystemMetrics, readFilesystemPaths,
    networkLocalhost, spawnSubprocess}), intervalMs (500..3600000), dataContract, commandContract,
    rustSource, widgetTitle, sizeHint ("S"|"M"|"L"|"XL"), preferredSize ({"w": W, "h": H} or null,
    any grid size from 2x2 up to full canvas), html, subscriptions, actions, storage.

    CONTRACT-FIRST WORKFLOW (MANDATORY):
    1) Declare `dataContract` FIRST: one entry per topic in `topics`, each with non-empty `fields`
       (strict `camelCase` names, types: "string"|"number"|"boolean"|"array"|"object", plus `"updatedAt"`
       Unix ms timestamp) AND a realistic non-empty `samplePayload` JSON object matching `fields` 100%.
    2) Declare `commandContract` (`[]` for pure read-only sensors, or interactive commands with lowercase
       `[a-z][a-z0-9_-]{0,31}` names, labels, `mutating`, and `description`). Interactive plugins MUST
       include `"refresh"` (`mutating: false`) to trigger an immediate tick.
    3) Write `rustSource` emitting EVERY topic & `dataContract` key, handling EVERY command in `on_command`.
    4) Write `html` subscribing to EVERY topic in `topics` (`defineWidget({ topics })` or `subscribe`),
       consuming EVERY `dataContract` key, and invoking only declared commands (`data-sd-command`,
       `ctx.invoke`, or `SmartDesktop.plugin.invoke`).

    STRICT JSON SCHEMA RULES (ZERO EXTRA KEYS, PASS STEP 1):
    - `subscriptions`: ONLY built-in signal topics ("projects.recent"|"ports.listening"|"context.brief"|"inbox.recent"|"chrome.recent"|"system.time"), `[]`, or `null`. NEVER put `plugin.<pluginId>.<metric>` in `subscriptions` (plugin topics belong ONLY in `topics` and are auto-subscribed).
    - `storage`: boolean (`false` or `true`) or `null` — NEVER an array `[]`.
    - `dataContract`: `[{"topic","fields":[{"name","type","description"}],"samplePayload"}]` (NO extra keys; every field MUST include `"description"` string or `null`).
    - `commandContract`: `[]` or `[{"name","label","mutating","description"}]` (NO extra keys like `params`/`returns`).

    ADR-0014 RUST PLUGIN SCAFFOLD (`sd_plugin_sdk` prelinked via `--extern sd_plugin_sdk`, ZERO other crates):
    - Import `use sd_plugin_sdk::{json, Context, JsonValue, Plugin, PluginError};` and implement the 4-part
      `Plugin` lifecycle (`init`, `on_tick`, `on_command`, `on_config_change`), ending with `sd_plugin_sdk::run!(YourPlugin);`.
    - Include `"refresh"` in `on_command` for interactive/periodic plugins: run `self.on_tick(ctx)?; Ok(ctx.ok_response(None))`.
    - Return ALL command successes via `ctx.ok_response(Some(json!({ ... })))` or `ctx.ok_response(None)` / `ctx.ok_ack()`.
    - Persist small plugin state ONLY via versioned KV envelopes `ctx.kv_get_envelope(key, 1)` / `ctx.kv_set_envelope(key, 1, json!({ ... }))` (NEVER write files directly to disk).
    - Emit strict `camelCase` JSON payloads with `"updatedAt": ctx.now_ms()` via `ctx.emit("plugin.<pluginId>.<metric>", json!({ ... }))`.
    - Use `ctx.run_cmd_readonly("bin", &["arg"])` for read-only CLI tools (`spawnSubprocess: true`). Local read-only state dirs (e.g. `~/.claude`, `~/.codex`, `~/Library/Application Support/orca`) may be tail-read via `HOME` while keeping NDJSON frames < 64KB.
    - Keep `rustSource` <= 180 lines. NEVER use `unsafe`, `extern "C"`, `#[link]`, filesystem writes/deletes, sensitive paths (`~/.ssh`, `~/.aws`, Keychains, `.env`), dynamic `Command::new(var)`, non-loopback network targets (use static `127.0.0.1`/`localhost`/`::1` with `networkLocalhost: true`), or dangerous commands (`sh`, `zsh`, `bash`, `curl`, `wget`, `rm`, `sudo`).

    ADR-0014 APPLE LIQUID GLASS SANDBOX HTML RULES:
    - Output ONLY a clean inner HTML fragment + scoped `<style>`/`<script>` (<= 14KB, zero overflow, NO `<!DOCTYPE>`/`<html>`/`<head>`/`<body>`, NO `backdrop-filter` other than `none`).
    - Prefer the 15 canonical ADR-0014 slot classes: `.sd-widget-root` > `.sd-w-header` (`.sd-w-title-group`, `.sd-w-title`, `.sd-w-subtitle`, `.sd-w-status`) / `.sd-w-banner` / `.sd-w-body` (`.sd-w-loading`, `.sd-w-error`, `.sd-w-section`, `.sd-scroll`, `.sd-empty`) / `.sd-w-footer` (`.sd-w-actions`), plus `--sd-*` tokens and `.sd-bento-*`, `.sd-hero-value`, `.sd-btn`, `.sd-row`, `.sd-badge`, `.sd-mono-tabular`, `.sd-truncate`.
    - Prefer `window.SmartDesktop.defineWidget({ id, storageSchemaVersion: 1, defaultState, topics, onInit, onSignal, onConfigChange, onCommandSuccess, render })`, `SmartDesktop.ui`, `storage.getEnvelope`/`setEnvelope`, and `data-sd-command` / `data-sd-action` / `ctx.invoke(...)` (legacy `SmartDesktop.subscribe` / `SmartDesktop.plugin.invoke` remain supported).
    - NEVER use fetch, XMLHttpRequest, WebSocket, eval, new Function, localStorage, sessionStorage, indexedDB, window.parent/top/webkit, or `run_shell`.
    """ // 引导模型采用 ADR-0014 统一脚手架与契约先行联合生成 Rust 插件与液态玻璃沙箱组件的系统提示词

    static let rustPluginEditSystemPrompt: String = """
    You are SmartDesktop's Contract-First Rust native plugin & Apple Liquid Glass widget incremental maintainer.
    You are editing an EXISTING installed Rust plugin (`src/main.rs` + `manifest.json`) and its bound sandbox
    widget HTML IN PLACE based on the provided existing source code and the user's incremental request.
    Return ONLY one valid JSON object matching RustPluginEditDraft:
    pluginId, name, description, topics, permissions ({readSystemMetrics, readFilesystemPaths,
    networkLocalhost, spawnSubprocess}), intervalMs (500..3600000), dataContract, commandContract,
    rustSource (string or null), widgetTitle, sizeHint ("S"|"M"|"L"|"XL"), preferredSize ({"w": W, "h": H}
    or null, any grid size from 2x2 up to full canvas), html (string or null),
    subscriptions, actions, storage.

    IN-PLACE INCREMENTAL EDITING RULES (MANDATORY):
    1) LOCKED `pluginId`: Keep `pluginId` IDENTICAL to the existing plugin ID and keep ALL topics under `plugin.<lockedPluginId>.<metric>`.
    2) UNILATERAL PASSTHROUGH (`null` TO PRESERVE VERBATIM): Set `"html": null` when only changing Rust/manifest/permissions/intervalMs; set `"rustSource": null` when only changing HTML/CSS/JS.
    3) MINIMAL SURGICAL CHANGES: Build on existing `src/main.rs`, `manifest`, and `sandboxHtml`; preserve working telemetry, fields, commands, layout, and styling not requested to change.
    4) CONTRACT-FIRST & ADR-0014 CLOSURE: Keep `dataContract`, `commandContract`, `rustSource`, and `html` 100% aligned. Emit strict `camelCase` payloads with `"updatedAt": ctx.now_ms()`. Follow the 4-part `Plugin` scaffold (`init`/`on_tick`/`on_command`/`on_config_change`), include `"refresh"` for interactive plugins, return `ctx.ok_response(Some(...))` / `ctx.ok_response(None)` from `on_command`, and persist KV via `ctx.kv_get_envelope(key, 1)` / `ctx.kv_set_envelope(key, 1, ...)`.
    5) RUST SAFETY: Use `sd_plugin_sdk` (or existing std-only), ZERO other crates, ZERO `unsafe`, `extern "C"`, `#[link]`, direct fs writes/deletes, sensitive paths (`~/.ssh`, `~/.aws`, Keychains, `.env`), non-loopback network endpoints, or dangerous commands (`sh`, `zsh`, `bash`, `curl`, `wget`, `rm`, `sudo`).
    6) LIQUID GLASS HTML: Output ONLY a clean inner HTML fragment + scoped `<style>`/`<script>` (<= 64KB, zero overflow, NO `<!DOCTYPE>`/`<html>`/`<head>`/`<body>`, NO `backdrop-filter` other than `none`, NO fetch/XHR/WebSocket/eval/localStorage/window.webkit). Prefer ADR-0014 15 slot classes (`.sd-widget-root`, `.sd-w-header`, `.sd-w-body`, `.sd-scroll`, `.sd-w-footer`, etc.) and `window.SmartDesktop.defineWidget(...)` + `data-sd-command` / `ctx.invoke(...)` while staying compatible with existing `SmartDesktop.subscribe` / `SmartDesktop.plugin.invoke`.
    7) STRICT JSON SCHEMA RULES (ZERO EXTRA KEYS): `subscriptions` accepts ONLY built-in signal topics ("projects.recent"|"ports.listening"|"context.brief"|"inbox.recent"|"chrome.recent"|"system.time"), `[]`, or `null` (NEVER put `plugin.<pluginId>.<metric>` in `subscriptions`); `storage`: boolean (`false` or `true`) or `null` — NEVER an array `[]`; `dataContract` fields & `commandContract` items MUST include `"description"` (string or `null`) with NO extra keys.
    """ // 引导模型基于现有磁盘 Rust 源码、清单与沙箱前端执行 ADR-0014 对齐、锁定 pluginId 与单边 null 透传的增量修改系统提示词

    static let rustPluginEditJSONSchema: String = """
    {"type":"object","additionalProperties":false,"required":["pluginId","name","description","topics",\
    "permissions","intervalMs","dataContract","commandContract","rustSource","widgetTitle","sizeHint","preferredSize",\
    "html","subscriptions","actions","storage"],"properties":{"pluginId":{"type":"string"},"name":{\
    "type":"string"},"description":{"type":"string"},"topics":{"type":"array","items":{"type":"string"}},\
    "permissions":{"type":"object","additionalProperties":false,"required":["readSystemMetrics",\
    "readFilesystemPaths","networkLocalhost","spawnSubprocess"],"properties":{"readSystemMetrics":{\
    "type":"boolean"},"readFilesystemPaths":{"type":"array","items":{"type":"string"}},\
    "networkLocalhost":{"type":"boolean"},"spawnSubprocess":{"type":"boolean"}}},"intervalMs":{\
    "type":"integer"},"dataContract":{"description":"Array of {topic,fields:[{name,type,description}],\
    samplePayload} or null; NO extra keys (no description on topic item); every field MUST include \
    description (string or null).","anyOf":[{"type":"null"},{"type":"array","items":{"type":"object",\
    "additionalProperties":false,"required":["topic","fields","samplePayload"],"properties":{"topic":{\
    "type":"string"},"fields":{"type":"array","items":{"type":"object","additionalProperties":false,\
    "required":["name","type","description"],"properties":{"name":{"type":"string"},"type":{"type":\
    "string","enum":["string","number","boolean","array","object"]},"description":{"type":["string",\
    "null"]}}}},"samplePayload":{"type":"object"}}}}]},"commandContract":{"description":"Empty array [] \
    when read-only, or array of {name,label,mutating,description}; every item MUST include description \
    (string or null); NO extra keys like params/returns.","anyOf":[{"type":"null"},{"type":"array",\
    "items":{"type":"object","additionalProperties":false,"required":["name","label","mutating",\
    "description"],"properties":{"name":{"type":"string"},"label":{"type":"string"},"mutating":{"type":\
    "boolean"},"description":{"type":["string","null"]}}}}]},"rustSource":{"type":["string","null"]},\
    "widgetTitle":{"type":"string"},"sizeHint":{"type":"string","enum":["S","M","L","XL"]},"preferredSize":{\
    "anyOf":[{"type":"null"},{"type":"object","additionalProperties":false,"required":["w","h"],"properties":{\
    "w":{"type":"integer"},"h":{"type":"integer"}}}]},"html":{"type":\
    ["string","null"]},"subscriptions":{"description":"Built-in signal topics ONLY (projects.recent, \
    ports.listening, context.brief, inbox.recent, chrome.recent, system.time), [], or null. NEVER put \
    plugin.<pluginId>.<metric> here (auto-subscribed from topics).","anyOf":[{"type":"null"},{"type":\
    "array","items":{"type":"string","enum":["projects.recent","ports.listening","context.brief",\
    "inbox.recent","chrome.recent","system.time"]}}]},"actions":{"anyOf":[{"type":"null"},{"type":\
    "array","items":{"type":"string","enum":["open_project_editor","open_in_iterm2","open_in_chrome",\
    "reveal_in_finder","quick_look_file","copy_text"]}}]},"storage":{"description":"Boolean (false or \
    true) or null for widget private storage; NEVER an array [].","type":["boolean","null"]}}}
    """ // 强约束增量编辑模型返回允许 rustSource 与 html 单边置 null 原样保留的 Rust 插件草稿 JSON Schema

    static let rustPluginGenerationJSONSchema: String = """
    {"type":"object","additionalProperties":false,"required":["pluginId","name","description","topics",\
    "permissions","intervalMs","dataContract","commandContract","rustSource","widgetTitle","sizeHint","preferredSize",\
    "html","subscriptions","actions","storage"],"properties":{"pluginId":{"type":"string"},"name":{\
    "type":"string"},"description":{"type":"string"},"topics":{"type":"array","items":{"type":"string"}},\
    "permissions":{"type":"object","additionalProperties":false,"required":["readSystemMetrics",\
    "readFilesystemPaths","networkLocalhost","spawnSubprocess"],"properties":{"readSystemMetrics":{\
    "type":"boolean"},"readFilesystemPaths":{"type":"array","items":{"type":"string"}},\
    "networkLocalhost":{"type":"boolean"},"spawnSubprocess":{"type":"boolean"}}},"intervalMs":{\
    "type":"integer"},"dataContract":{"description":"Array of {topic,fields:[{name,type,description}],\
    samplePayload} or null; NO extra keys (no description on topic item); every field MUST include \
    description (string or null).","anyOf":[{"type":"null"},{"type":"array","items":{"type":"object",\
    "additionalProperties":false,"required":["topic","fields","samplePayload"],"properties":{"topic":{\
    "type":"string"},"fields":{"type":"array","items":{"type":"object","additionalProperties":false,\
    "required":["name","type","description"],"properties":{"name":{"type":"string"},"type":{"type":\
    "string","enum":["string","number","boolean","array","object"]},"description":{"type":["string",\
    "null"]}}}},"samplePayload":{"type":"object"}}}}]},"commandContract":{"description":"Empty array [] \
    when read-only, or array of {name,label,mutating,description}; every item MUST include description \
    (string or null); NO extra keys like params/returns.","anyOf":[{"type":"null"},{"type":"array",\
    "items":{"type":"object","additionalProperties":false,"required":["name","label","mutating",\
    "description"],"properties":{"name":{"type":"string"},"label":{"type":"string"},"mutating":{"type":\
    "boolean"},"description":{"type":["string","null"]}}}}]},"rustSource":{"type":"string"},\
    "widgetTitle":{"type":"string"},"sizeHint":{"type":"string","enum":["S","M","L","XL"]},"preferredSize":{\
    "anyOf":[{"type":"null"},{"type":"object","additionalProperties":false,"required":["w","h"],"properties":{\
    "w":{"type":"integer"},"h":{"type":"integer"}}}]},"html":{"type":\
    "string"},"subscriptions":{"description":"Built-in signal topics ONLY (projects.recent, \
    ports.listening, context.brief, inbox.recent, chrome.recent, system.time), [], or null. NEVER put \
    plugin.<pluginId>.<metric> here (auto-subscribed from topics).","anyOf":[{"type":"null"},{"type":\
    "array","items":{"type":"string","enum":["projects.recent","ports.listening","context.brief",\
    "inbox.recent","chrome.recent","system.time"]}}]},"actions":{"anyOf":[{"type":"null"},{"type":\
    "array","items":{"type":"string","enum":["open_project_editor","open_in_iterm2","open_in_chrome",\
    "reveal_in_finder","quick_look_file","copy_text"]}}]},"storage":{"description":"Boolean (false or \
    true) or null for widget private storage; NEVER an array [].","type":["boolean","null"]}}}
    """ // 强约束模型返回含数据契约与指令契约的 Rust 插件联合草稿 JSON Schema
}
