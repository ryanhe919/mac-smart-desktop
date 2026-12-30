// 定义 SmartDesktopLLM 网关、四通道提供者、脱敏脱密、提示词与沙箱安全审计常量。
import Foundation

/// 统一收口大模型网关与生成式组件管线的端点、参数、正则与文案常量集合。
public enum LLMConstants {
    public static let geminiBaseURL: String = "https://generativelanguage.googleapis.com/v1beta/models" // Gemini 接口根地址
    public static let defaultGeminiFastModel: String = "gemini-2.5-flash" // 默认轻量规划与摘要云端模型
    public static let defaultGeminiProModel: String = "gemini-2.5-pro" // 默认高质量生成式组件云端模型
    public static let defaultOllamaBaseURL: String = "http://127.0.0.1:11434" // 默认本机 Ollama 服务根地址
    public static let keychainServiceName: String = "com.smartdesktop.app.llm" // 存储模型凭据的 Keychain 服务名
    public static let geminiAPIKeyAccount: String = "google_ai_studio_api_key" // Google AI Studio API Key 的 Keychain 账户名
    public static let defaultRequestTimeoutSeconds: TimeInterval = 75.0 // 单次模型推理默认超时秒数
    public static let sandboxWidgetTimeoutSeconds: TimeInterval = 90.0 // 沙箱小组件新建或微调单次推理超时秒数
    public static let widgetVisualRefineBudgetSeconds: TimeInterval = 120.0 // 单组件触发可选二轮视觉精修的累计耗时硬预算秒数
    public static let maxTargetSandboxHTMLPromptChars: Int = 12_000 // 微调沙箱小组件注入提示词的现有 HTML 最大字符数
    public static let cliProcessGraceSeconds: TimeInterval = 10.0 // CLI 子进程相对打印超时的额外宽限秒数
    public static let healthCheckTimeoutSeconds: TimeInterval = 5.0 // 通道连通性健康检查超时秒数
    public static let minPrintTimeoutSeconds: Int = 5 // Antigravity CLI 打印超时允许的最小整数秒数
    public static let maxSchemaRetryCount: Int = 1 // Schema 结构化解析失败后的最大自修正次数
    public static let maxSandboxAuditRetryCount: Int = 2 // 沙箱静态安全审计未通过时的最大自修正轮次
    public static let maxWidgetTitleLength: Int = 80 // 生成小组件标题最大允许字符长度
    public static let maxSandboxHTMLBytes: Int = 65_536 // 沙箱微组件自包含 HTML 最大允许字节数
    public static let maxContextProjectsInPrompt: Int = 5 // 注入提示词的近期活跃项目数量上限
    public static let maxContextPortsInPrompt: Int = 6 // 注入提示词的本地监听端口数量上限
    public static let maxContextInboxInPrompt: Int = 5 // 注入提示词的近期收件文件数量上限
    public static let generatedWidgetIdHexLength: Int = 12 // 新生成组件标识截取的随机十六进制后缀长度

    public static let providerIdAntigravity: String = "antigravity_cli" // Antigravity CLI 通道唯一标识
    public static let providerIdCodex: String = "codex_cli" // Codex CLI 通道唯一标识
    public static let providerIdLocal: String = "local_llm" // 本地离线模型通道唯一标识
    public static let providerIdGemini: String = "gemini_api" // Google AI Studio 云端 API 通道唯一标识
    public static let providerNameAntigravity: String = "Antigravity CLI (agy)" // Antigravity 通道展示名称
    public static let providerNameCodex: String = "Codex CLI (codex)" // Codex 通道展示名称
    public static let providerNameLocalOllama: String = "本地模型 (Ollama)" // 本地 Ollama 通道展示名称
    public static let providerNameLocalOpenAI: String = "本地模型 (OpenAI 兼容)" // 本地 OpenAI 兼容通道展示名称
    public static let providerNameGemini: String = "Google AI Studio (Gemini)" // 云端 Gemini 通道展示名称
    public static let antigravityBinaryName: String = "agy" // Antigravity 订阅 CLI 可执行文件名
    public static let codexBinaryName: String = "codex" // Codex 订阅 CLI 可执行文件名
    public static let antigravityDefaultModelLabel: String = "agy-default" // 未覆盖模型时 Antigravity 响应记录名
    public static let codexDefaultModelLabel: String = "codex-default" // 未覆盖模型时 Codex 响应记录名
    public static let cliSearchRelativeLocalBin: String = ".local/bin" // 用户主目录下优先探测的 CLI 相对目录
    public static let cliSearchAbsoluteDirs: [String] = [
        "/opt/homebrew/bin",
        "/usr/local/bin",
        "/usr/bin",
    ] // macOS .app 环境下独立探测 CLI 二进制的标准系统目录列表
    public static let pathEnvironmentKey: String = "PATH" // 子进程可执行文件搜索路径环境变量键名
    public static let pathSeparator: String = ":" // POSIX PATH 环境变量分隔符
    public static let homeTildePrefix: String = "~" // 脱敏与路径展开使用的用户主目录波浪号前缀
    public static let cliVersionFlag: String = "--version" // CLI 健康检查使用的版本探测参数
    public static let agyFlagOutputFormat: String = "--output-format" // Antigravity CLI 输出格式参数名
    public static let agyFormatJSON: String = "json" // Antigravity CLI 结构化 JSON 输出格式值
    public static let agyFlagJSONSchema: String = "--json-schema" // Antigravity CLI 结构化 Schema 约束参数名
    public static let agyFlagDisableSlashCommands: String = "--disable-slash-commands" // 禁用斜杠指令副作用参数
    public static let agyFlagSandbox: String = "--sandbox" // Antigravity CLI 沙箱只读隔离参数
    public static let agyFlagEffort: String = "--effort" // Antigravity CLI 推理力度参数名
    public static let agyEffortLow: String = "low" // 摘要、布局、Schema 与视觉审校使用的低推理力度档位
    public static let agyEffortMedium: String = "medium" // 沙箱微组件代码生成使用的中等推理力度档位
    public static let agyFlagPrintTimeout: String = "--print-timeout" // Antigravity CLI 打印超时参数名
    public static let agyFlagModel: String = "--model" // Antigravity CLI 指定模型覆盖参数名
    public static let agyFlagAddDir: String = "--add-dir" // Antigravity CLI 授权读取临时截图目录参数名
    public static let agyFlagPrint: String = "--print" // Antigravity CLI 非交互打印模式参数名
    public static let agySuccessStatus: String = "SUCCESS" // Antigravity CLI 响应封包成功状态值
    public static let agyTempDirPrefix: String = "sd-agy-" // Antigravity CLI 独立空临时工作目录前缀
    public static let codexSubcommandExec: String = "exec" // Codex CLI 非交互执行子命令名
    public static let codexFlagWorkdir: String = "-C" // Codex CLI 独立空工作目录参数名
    public static let codexFlagEphemeral: String = "--ephemeral" // Codex CLI 禁止写入会话历史参数
    public static let codexFlagSkipGitCheck: String = "--skip-git-repo-check" // Codex CLI 跳过 Git 仓库检查参数
    public static let codexFlagSandbox: String = "-s" // Codex CLI 沙箱权限策略参数名
    public static let codexSandboxReadOnly: String = "read-only" // Codex CLI 严格只读沙箱策略值
    public static let codexFlagIgnoreUserConfig: String = "--ignore-user-config" // Codex CLI 隔离用户全局配置文件参数名
    public static let codexFlagIgnoreRules: String = "--ignore-rules" // Codex CLI 忽略用户全局规则文件参数名
    public static let codexFlagNoSubagents: String = "--no-subagents" // Codex CLI 禁用子代理与插件扩展参数名
    public static let codexFlagEffort: String = "--effort" // Codex CLI 推理力度档位参数名
    public static let codexEffortLow: String = "low" // Codex CLI 交互式桌面组件任务使用的低推理档位值
    public static let codexUnsupportedFlagNeedle: String = "unexpected argument" // 旧版 Codex CLI 拒绝新隔离参数的错误特征片段
    public static let codexFlagOutputSchema: String = "--output-schema" // Codex CLI 输出 Schema 文件参数名
    public static let codexFlagOutputFile: String = "-o" // Codex CLI 结构化输出文件路径参数名
    public static let codexFlagImage: String = "-i" // Codex CLI 传入多模态图像附件路径参数名
    public static let codexFlagModel: String = "--model" // Codex CLI 指定模型覆盖参数名
    public static let codexTempDirPrefix: String = "sd-codex-" // Codex CLI 独立空临时工作目录前缀
    public static let codexSchemaFileName: String = "schema.json" // Codex CLI 临时 Schema 文件名
    public static let codexOutputFileName: String = "output.json" // Codex CLI 临时结构化结果文件名
    public static let imageMimeTypePNG: String = "image/png" // 离屏可视化审校截图使用的 PNG 媒体类型
    public static let visualPreviewFilePrefix: String = "visual-preview-" // 临时目录保存多模态截图的文件名前缀
    public static let visualPreviewFileExtension: String = "png" // 临时目录保存多模态截图的文件扩展名
    public static let defaultVisualAttachmentFilename: String = "visual-preview-0.png" // 单张可视化审校附件默认文件名
    public static let openAIContentTypeText: String = "text" // OpenAI 兼容多模态文本内容块类型标识
    public static let openAIContentTypeImageURL: String = "image_url" // OpenAI 兼容多模态图片链接内容块类型标识

    public static let httpMethodGET: String = "GET" // HTTP GET 请求方法
    public static let httpMethodPOST: String = "POST" // HTTP POST 请求方法
    public static let headerContentType: String = "Content-Type" // HTTP 内容类型请求头键名
    public static let contentTypeJSON: String = "application/json" // JSON 内容类型值
    public static let headerGeminiAPIKey: String = "x-goog-api-key" // Google AI Studio API Key 请求头键名
    public static let httpSuccessMinStatus: Int = 200 // HTTP 成功状态码闭区间下界
    public static let httpSuccessMaxStatus: Int = 299 // HTTP 成功状态码闭区间上界
    public static let httpStatusUnauthorized: Int = 401 // HTTP 未授权状态码
    public static let httpStatusForbidden: Int = 403 // HTTP 禁止访问状态码
    public static let httpStatusRateLimited: Int = 429 // HTTP 触发限流状态码
    public static let ollamaChatPath: String = "/api/chat" // Ollama 原生对话补全接口路径
    public static let ollamaTagsPath: String = "/api/tags" // Ollama 已安装模型列表接口路径
    public static let openAIChatPath: String = "/v1/chat/completions" // OpenAI 兼容对话补全接口路径
    public static let openAIModelsPath: String = "/v1/models" // OpenAI 兼容模型列表接口路径
    public static let openAIV1Suffix: String = "/v1" // OpenAI 兼容地址尾部的版本路径后缀
    public static let openAIChatSubpath: String = "/chat/completions" // 已含版本后缀时的对话接口子路径
    public static let openAIModelsSubpath: String = "/models" // 已含版本后缀时的模型列表子路径
    public static let geminiGenerateSuffix: String = ":generateContent" // Gemini 生成内容端点动作后缀
    public static let defaultLLMTemperature: Double = 0.2 // 结构化组件生成使用的低随机性采样温度
    public static let localRoleSystem: String = "system" // 对话消息系统角色标识
    public static let localRoleUser: String = "user" // 对话消息用户角色标识
    public static let ollamaFormatJSON: String = "json" // Ollama 强制输出 JSON 格式标识
    public static let openAIResponseFormatJSON: String = "json_object" // OpenAI 兼容强制 JSON 响应格式值

    public static let redactedAPIKeyToken: String = "[REDACTED_API_KEY]" // 脱敏后的 API Key 占位符
    public static let redactedSecretToken: String = "[REDACTED_TOKEN]" // 脱敏后的访问令牌占位符
    public static let redactedValueToken: String = "[REDACTED]" // 脱敏后的敏感赋值占位符
    public static let redactedPrivateURLToken: String = "[REDACTED_PRIVATE_URL]" // 脱敏后的隐私黑名单链接占位符
    public static let redactedDomainToken: String = "[REDACTED_DOMAIN]" // 脱敏后的隐私黑名单域名占位符
    public static let redactionPatterns: [(pattern: String, replacement: String)] = [
        (#"AIza[0-9A-Za-z_\-]{20,}"#, redactedAPIKeyToken),
        (#"\bsk-[A-Za-z0-9_\-]{16,}"#, redactedAPIKeyToken),
        (#"\b(?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{20,}"#, redactedSecretToken),
        (#"\bgithub_pat_[A-Za-z0-9_]{20,}"#, redactedSecretToken),
        (#"(?i)(bearer\s+)[A-Za-z0-9._~+/=-]{8,}"#, "$1\(redactedSecretToken)"),
        (
            #"(?i)\b(password|passwd|pwd|secret|api[_-]?key|access[_-]?token|auth[_-]?token)"#
                + #"\s*([:=])\s*['\"]?[^\s'\",;}{]+['\"]?"#,
            "$1$2\(redactedValueToken)"
        ),
    ] // 外发上下文敏感凭据与密钥赋值正则脱敏规则表
    public static let urlExtractionPattern: String = #"https?://[^\s<>'\"`]+"# // 提取文本中 HTTP 链接以便按黑名单域名脱敏的正则
    public static let privacyBlockedDomains: [String] = [
        "1password.com",
        "bitwarden.com",
        "lastpass.com",
        "dashlane.com",
        "icloud.com",
        "accounts.google.com",
        "mail.google.com",
        "login.microsoftonline.com",
        "chase.com",
        "bankofamerica.com",
        "wellsfargo.com",
        "citibank.com",
        "paypal.com",
        "alipay.com",
        "icbc.com.cn",
        "cmbchina.com",
    ] // 外发提示词默认屏蔽的银行、密码管理器与隐私认证黑名单域名列表

    public static let sandboxForbiddenRules: [(rule: String, pattern: String, message: String)] = [
        ("external_script", #"(?i)<\s*script\b[^>]*\bsrc\s*="#, "Forbidden external <script src=...> tag"),
        ("external_link", #"(?i)<\s*link\b[^>]*\bhref\s*="#, "Forbidden external <link href=...> tag"),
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
        ("escape_cookie", #"\bdocument\s*\.\s*cookie\b"#, "Forbidden document.cookie access"),
        ("escape_local_storage", #"\blocalStorage\b"#, "Forbidden localStorage access; use SmartDesktop.storage"),
        ("escape_session_storage", #"\bsessionStorage\b"#, "Forbidden sessionStorage access; use SmartDesktop.storage"),
        ("escape_indexed_db", #"\bindexedDB\b"#, "Forbidden indexedDB access; use SmartDesktop.storage"),
        ("forbidden_run_shell", #"\brun_shell\b"#, "Forbidden arbitrary shell execution action run_shell"),
    ] // 沙箱微组件静态安全审计拦截的危险标签、外网与越权规则表
    public static let sandboxActionCallPattern: String =
        #"SmartDesktop\s*\.\s*action\s*\(\s*['\"]([A-Za-z0-9_]+)['\"]"# // 提取沙箱脚本中通过字符串调用动作名的正则
    public static let sandboxActionObjectPattern: String =
        #"SmartDesktop\s*\.\s*action\s*\(\s*\{[^}]*\btype\s*:\s*['\"]([A-Za-z0-9_]+)['\"]"# // 提取沙箱对象参数动作名的正则
    public static let sandboxSubscribeCallPattern: String =
        #"SmartDesktop\s*\.\s*subscribe\s*\(\s*['\"]([A-Za-z0-9_.-]+)['\"]"# // 提取沙箱订阅只读信号主题名的正则

    public static let sandboxHintKeywords: [String] = [
        "倒计时",
        "番茄",
        "时钟",
        "计时",
        "图表",
        "动画",
        "可视化",
        "计算器",
        "日历",
        "进度环",
        "沙箱",
        "countdown",
        "pomodoro",
        "timer",
        "clock",
        "chart",
        "canvas",
        "svg",
        "calculator",
        "calendar",
        "interactive",
        "sandbox",
    ] // 用于将用户自然语言需求归类为沙箱微组件生成任务的意图关键词表

    public static let statusMessageThinking: String = "正在理解需求并规划组件…" // 规划器思考阶段状态提示文案
    public static let statusMessageGenerating: String = "正在生成并执行安全审计…" // 规划器生成与校验阶段状态提示文案
    public static let statusMessageReady: String = "桌面小组件已生成就绪" // 规划器完成就绪阶段状态提示文案
    public static let layoutStatusThinking: String = "正在构思 Bento 桌面布局…" // AI 布局构思阶段广播提示文案
    public static let layoutStatusVerifying: String = "正在离屏渲染并执行可视化审校…" // AI 布局离屏审校阶段广播提示文案
    public static let layoutStatusRefiningFormat: String = "视觉评分 %d/100，正在根据截图反馈自动精修…" // AI 布局精修阶段文案模板
    public static let layoutStatusReadyPassedFormat: String = "布局已通过可视化验证（评分 %d/100）" // AI 布局达标提交提示模板
    public static let layoutStatusReadyBestFormat: String = "已应用最优 Bento 布局（评分 %d/100）" // AI 布局择优兜底提交提示模板
    public static let widgetStatusVisualVerifying: String = "正在离屏渲染并审校小组件视觉效果…" // 单组件可视化审校阶段文案
    public static let widgetStatusVisualRefiningFormat: String = "组件视觉评分 %d/100，正在根据截图反馈自动精修…" // 单组件视觉精修文案模板
    public static let widgetStatusReadyWithScoreFormat: String = "桌面小组件已通过可视化验证（评分 %d/100）" // 单组件视觉验证通过文案模板
    public static let widgetStatusReadyUnpassedFormat: String = "桌面小组件已生成（视觉评分 %d/100）" // 单组件审校未达标但已择优落地文案模板
    public static let visualCritiqueGeometryWeight: Double = 0.45 // 双层视觉融合评分中确定性几何得分权重
    public static let visualCritiqueVisionWeight: Double = 0.55 // 双层视觉融合评分中多模态视觉评审权重
    public static let visualCritiqueDOMPenalty: Int = 12 // 降级纯确定性审校时每条 P0 DOM 缺陷扣除分值
    public static let visualCritiqueP0ScoreCap: Int = 65 // 命中 P0 渲染或几何硬缺陷时的视觉总分封顶值
    public static let visualCritiqueMaxSummaryLength: Int = 160 // 多模态视觉审校结论摘要最大保留字符数
    public static let visualCritiqueLogSummaryMaxLength: Int = 80 // 视觉审校结构化日志输出摘要最大截断字符数
    public static let wallpaperLuminanceFormat: String = "%.2f" // 视觉审校与代理提示词中壁纸相对亮度两位小数格式模板
    public static let layoutPromptWidgetPromptMaxLength: Int = 60 // 注入布局提示词的组件来源提示词最大截断字符数
    public static let visualDefectCategoryGeometry: String = "geometry" // 确定性几何美学问题使用的缺陷分类标识
    public static let visualCritiqueTimeoutSeconds: TimeInterval = 40.0 // 单次多模态视觉审校推理超时秒数
    public static let layoutDesignMaxRounds: Int = 2 // AI 桌面布局可视化闭环最多执行迭代轮次
    public static let layoutDesignTimeoutSeconds: TimeInterval = 45.0 // 单次 AI 桌面布局方案推理超时秒数
    public static let maxRefineElapsedBudgetSeconds: TimeInterval = 70.0 // 首轮结束后触发熔断跳过次轮精修的总耗时上限秒数
    public static let visualProviderDeterministic: String = "deterministic" // 无多模态通道时使用的确定性审校标识
    public static let visualProviderDeterministicDOM: String = "deterministic+dom" // 启用离屏 DOM 体检但无多模态视觉时的标识
    public static let layoutDecisionTriggerAI: String = "ai_layout_design" // AI 布局设计写入诊断日志的触发标识
    public static let layoutIntentStrongKeywords: [String] = [
        "重新排布", "重排", "整理布局", "美化布局", "整理桌面", "美化桌面", "重新排版", "自动排版",
        "优化布局", "调整布局", "对齐小组件", "对齐组件", "布局优化", "布局美化",
        "移除多余", "清理小组件", "清理桌面", "删除多余", "去掉多余", "去掉重复", "精简桌面",
        "精简小组件", "收纳多余", "移除小组件", "删掉多余", "清理重复", "移除重复", "删除重复",
        "rearrange", "organize layout", "beautify layout", "tidy layout", "clean up layout",
        "align widgets", "reorganize desktop", "optimize layout",
        "remove redundant", "remove extra", "clean up widgets", "dedupe widgets", "prune widgets",
    ] // 明确指示桌面重排、美化布局或清理多余组件的强意图关键词表
    public static let layoutIntentBroadKeywords: [String] = ["排版", "bento 布局", "bento布局"] // 排除新建语义后命中布局意图的宽关键词表
    public static let widgetCreationExcludeKeywords: [String] = [
        "新建", "创建一个", "做一个", "做个", "生成一个", "加一个", "添加一个",
        "create a ", "build a ", "make a ", "add a ", "new widget",
    ] // 指示新建单个功能小组件从而避免误路由到布局重排的排除词表
    public static let fullDesktopMoveLockedKeywords: [String] = [
        "整个桌面", "全部", "所有", "整体", "全部重排", "全桌",
        "all widgets", "entire desktop", "whole desktop", "rearrange all",
    ] // 用户显式要求重排全部活跃组件（含已锁定锚点）的意图关键词表
    public static let healthDetailReadyPrefix: String = "就绪" // 通道健康检查就绪状态详情前缀
    public static let healthDetailBinaryMissing: String = "未检测到可执行文件" // CLI 未安装或路径无效时的健康状态详情
    public static let healthDetailAPIKeyMissing: String = "未配置 Keychain API Key" // 未保存 Gemini 密钥时的健康状态详情
    public static let healthDetailAPIKeyInvalid: String = "API Key 无效或无访问权限" // Gemini 认证失败时的健康状态详情
    public static let healthDetailNoLocalModels: String = "本地服务在线但未安装模型" // 本地服务无可用模型时的健康状态详情
    public static let healthDetailModelMissingFormat: String = "已连接但未安装模型 %@（可用：%@）" // 本地模型在线但未安装当前所选模型时的状态模板
    public static let localHealthPreviewModelLimit: Int = 3 // 本地模型健康检查详情最多列出的可用模型条数
    public static let localModelLatestSuffix: String = ":latest" // Ollama 省略标签时默认匹配的模型版本后缀
    public static let maxLocalErrorDetailLength: Int = 160 // 本地模型非 2xx 错误正文截断保留的最大字符数
    public static let legacyHTMLDocTypeMarker: String = "<!doctype" // 检测旧版沙箱组件外层文档声明的小写标记
    public static let legacyHTMLTagMarker: String = "<html" // 检测旧版沙箱组件外层 html 文档壳的小写标记

    public static let sha256ByteHexFormat: String = "%02x" // SHA-256 摘要单字节小写两位十六进制格式化模板
    public static let codeFencePrefix: String = "```" // Markdown 代码围栏起止标记
    public static let widgetGeneratorSystemPrompt: String = """
    You are SmartDesktop's native macOS desktop widget architect. Return ONLY one valid JSON object matching
    GeneratedWidgetDraft: title, renderMode ("schema"|"sandbox"), sizeHint ("S"|"M"|"L"), capabilities
    ({subscriptions, actions, storage}), spec (schema only), sandboxHtml (sandbox only), rationale.
    Prefer renderMode="schema" (project_pods, dev_ports, context_brief, inbox_dock, quick_note, or blocks tree)
    for lists, metrics, dashboards, or notes. Use renderMode="sandbox" ONLY for interactive, timer, visual
    chart, or bespoke micro-widgets.
    Subscriptions allowlist: projects.recent, ports.listening, context.brief, inbox.recent, chrome.recent,
    system.time. Actions allowlist: open_project_editor, open_in_iterm2, open_in_chrome, reveal_in_finder,
    quick_look_file, copy_text. NEVER use run_shell. Every SmartDesktop.action(...) or schema action MUST appear
    in capabilities.actions.
    Apple WidgetKit Bento Visual Rules for sandboxHtml (inside CSP strict_no_network iframe):
    - NEVER output <!DOCTYPE>, <html>, <head>, or <body> wrappers; output ONLY clean inner fragment + scoped
      <style>/<script>.
    - Actively use injected Bento classes: .sd-bento-grid, .sd-bento-tile, .sd-hero-value, .sd-sub-label,
      .sd-accent-pill, .sd-status-dot, .sd-progress-track, .sd-progress-fill, .sd-mono-tabular, .sd-truncate,
      and --sd-* Liquid Glass tokens for bold focal metrics, clear hierarchy, subtle glow, and zero blank voids.
    - NEVER draw opaque solid card frames, nested outer borders, double outer padding, or nested backdrop-filter.
    - Output a compact single-heading Bento layout (at most one concise heading; the host auto-hides duplicate
      outer eyebrow headers) and avoid redundant outer titlebars or solid webpage card boxes.
    - NEVER overflow or clip content at compact 2x2 or 4x2 sizes; fit cleanly within 100% height/width.
    - Keep sandboxHtml concise and compact (target <= 5KB, terse CSS/SVG/JS, zero comments, no redundant
      boilerplate) so it generates and renders fast.
    - Use window.SmartDesktop.subscribe/action/storage.
    STRICTLY FORBIDDEN: <script src>, <link href>, <iframe>, <object>, <embed>, <form>, fetch, XMLHttpRequest,
    WebSocket, EventSource, sendBeacon, eval, new Function, window.top, window.parent, window.webkit,
    document.cookie, localStorage, sessionStorage, indexedDB, run_shell.
    """ // 生成或微调桌面小组件使用的统一系统提示词模板
    public static let visualCritiqueSystemPrompt: String = """
    You are SmartDesktop's Apple Liquid Glass visual design critic. The attached PNG is a full macOS desktop
    composite showing widgets over the real desktop wallpaper alongside the macOS menu bar and Dock (or a
    widget close-up with surrounding real wallpaper context). Inspect the image and DOM metrics against the
    5-dimension 100-point rubric: (1) Rail alignment & zero sawtooth (25), (2) Central wallpaper breathing
    room & visual harmony with wallpaper focal areas (20), (3) Left-right visual balance & clean spacing from
    the menu bar and Dock (20), (4) Bento cohesion & zero 1-cell slits (20), (5) Aspect ratio, text/icon
    contrast & readability on translucent Liquid Glass against the real wallpaper, zero blank voids, zero
    text clipping (15). Flag low-contrast illegible text over busy or bright wallpaper regions as concrete
    defects. Return ONLY valid JSON matching the schema with overallScore (0..100), passed (overallScore>=82
    and zero P0), concise Simplified Chinese summary (<=120 chars), and defects (severity "P0"|"P1"|"P2").
    """ // 多模态可视化美学审校使用的系统提示词模板
    public static let visualCritiqueJSONSchema: String = """
    {"type":"object","additionalProperties":false,"required":["overallScore","passed","summary","defects"],\
    "properties":{"overallScore":{"type":"integer"},"passed":{"type":"boolean"},"summary":{"type":"string"},\
    "defects":{"type":"array","items":{"type":"object","additionalProperties":false,"required":["widgetId",\
    "severity","category","description","suggestion"],"properties":{"widgetId":{"type":["string","null"]},\
    "severity":{"type":"string","enum":["P0","P1","P2"]},"category":{"type":"string"},\
    "description":{"type":"string"},"suggestion":{"type":"string"}}}}}}
    """ // 约束多模态视觉审校返回结构化评分与缺陷列表的紧凑 JSON Schema 字符串
    public static let layoutDesignSystemPrompt: String = """
    You are SmartDesktop's Apple Liquid Glass 4-4-4 Bento desktop layout designer on a 12x8 integer grid.
    Rules: (1) Keep left rail col 0..3 and right rail col 8..11 flush with zero sawtooth staggering and zero
    1-cell slits; (2) Keep central wallpaper zone col 4..7 x row 2..5 clear; (3) Balance left/right area;
    (4) Never exceed hardMaxCells and compact oversized cards toward floor(columns*rows*maxCoverageRatio)
    when feasible for 38% golden breathing room; (5) Zero overlaps, all coords inside grid, every widget min
    2x2 and aspect ratio <= 2.5; (6) When allowMovingLocked=false, locked widgets MUST keep their exact
    original (x,y,w,h) and MUST NOT appear in archiveWidgetIds; (7) Return archiveWidgetIds=[] by default;
    ONLY populate archiveWidgetIds with redundant or duplicate widgetIds when the user explicitly asks to
    remove, clean up, dedupe, or prune widgets, ALWAYS keeping at least 1 active widget. Return ONLY valid
    JSON matching the schema with placements for all remaining active widgetIds.
    """ // AI 桌面 Bento 布局设计与冗余组件收纳使用的系统提示词模板
    public static let layoutDesignJSONSchema: String = """
    {"type":"object","additionalProperties":false,"required":["placements","archiveWidgetIds","rationale"],\
    "properties":{"placements":{"type":"array","items":{"type":"object","additionalProperties":false,\
    "required":["widgetId","x","y","w","h"],"properties":{"widgetId":{"type":"string"},"x":{"type":"integer"},\
    "y":{"type":"integer"},"w":{"type":"integer"},"h":{"type":"integer"}}}},"archiveWidgetIds":{"type":"array",\
    "items":{"type":"string"}},"rationale":{"type":"string"}}}
    """ // 约束 AI 桌面布局规划返回剩余组件坐标与可选收纳列表的紧凑 JSON Schema 字符串
    public static let generatedWidgetDraftJSONSchema: String = """
    {"type":"object","additionalProperties":false,"required":["title","renderMode","sizeHint","capabilities",\
    "spec","sandboxHtml","rationale"],"properties":{"title":{"type":"string"},"renderMode":{"type":"string",\
    "enum":["schema","sandbox"]},"sizeHint":{"type":"string","enum":["S","M","L"]},"capabilities":{"type":\
    "object","additionalProperties":false,"required":["subscriptions","actions","storage"],"properties":{\
    "subscriptions":{"type":"array","items":{"type":"string","enum":["projects.recent","ports.listening",\
    "context.brief","inbox.recent","chrome.recent","system.time"]}},"actions":{"type":"array","items":{\
    "type":"string","enum":["open_project_editor","open_in_iterm2","open_in_chrome","reveal_in_finder",\
    "quick_look_file","copy_text"]}},"storage":{"type":"boolean"}}},"spec":{"anyOf":[{"type":"null"},\
    {"$ref":"#/$defs/ProjectPodsSpec"},{"$ref":"#/$defs/DevPortsSpec"},{"$ref":"#/$defs/ContextBriefSpec"},\
    {"$ref":"#/$defs/InboxDockSpec"},{"$ref":"#/$defs/QuickNoteSpec"},{"$ref":"#/$defs/BlocksSpec"}]},\
    "sandboxHtml":{"type":["string","null"]},"rationale":{"type":["string","null"]}},"$defs":{"Tone":{\
    "type":"string","enum":["neutral","accent","success","warning","danger"]},"ProjectPodsSpec":{"type":\
    "object","additionalProperties":false,"required":["schemaVersion","template","config"],"properties":{\
    "schemaVersion":{"type":"integer","enum":[1]},"template":{"type":"string","enum":["project_pods"]},\
    "config":{"type":"object","additionalProperties":false,"required":["maxItems","showGitDiff","showPorts",\
    "showITermBadge","actions"],"properties":{"maxItems":{"type":"integer"},"showGitDiff":{"type":"boolean"},\
    "showPorts":{"type":"boolean"},"showITermBadge":{"type":"boolean"},"actions":{"type":"array","items":{\
    "type":"string","enum":["open_project_editor","open_in_iterm2","open_in_chrome"]}}}}}},"DevPortsSpec":{\
    "type":"object","additionalProperties":false,"required":["schemaVersion","template","config"],\
    "properties":{"schemaVersion":{"type":"integer","enum":[1]},"template":{"type":"string","enum":[\
    "dev_ports"]},"config":{"type":"object","additionalProperties":false,"required":["maxItems",\
    "showFramework","showProjectLink","actions"],"properties":{"maxItems":{"type":"integer"},\
    "showFramework":{"type":"boolean"},"showProjectLink":{"type":"boolean"},"actions":{"type":"array",\
    "items":{"type":"string","enum":["open_in_chrome","copy_text","open_in_iterm2"]}}}}}},\
    "ContextBriefSpec":{"type":"object","additionalProperties":false,"required":["schemaVersion","template",\
    "config"],"properties":{"schemaVersion":{"type":"integer","enum":[1]},"template":{"type":"string",\
    "enum":["context_brief"]},"config":{"type":"object","additionalProperties":false,"required":[\
    "maxWorkstreams","showRefreshButton"],"properties":{"maxWorkstreams":{"type":"integer"},\
    "showRefreshButton":{"type":"boolean"}}}}},"InboxDockSpec":{"type":"object","additionalProperties":false,\
    "required":["schemaVersion","template","config"],"properties":{"schemaVersion":{"type":"integer",\
    "enum":[1]},"template":{"type":"string","enum":["inbox_dock"]},"config":{"type":"object",\
    "additionalProperties":false,"required":["maxItems","kinds","showThumbnails","actions"],"properties":{\
    "maxItems":{"type":"integer"},"kinds":{"type":"array","items":{"type":"string","enum":["download",\
    "screenshot"]}},"showThumbnails":{"type":"boolean"},"actions":{"type":"array","items":{"type":"string",\
    "enum":["quick_look_file","reveal_in_finder","copy_text"]}}}}}},"QuickNoteSpec":{"type":"object",\
    "additionalProperties":false,"required":["schemaVersion","template","config"],"properties":{\
    "schemaVersion":{"type":"integer","enum":[1]},"template":{"type":"string","enum":["quick_note"]},\
    "config":{"type":"object","additionalProperties":false,"required":["placeholder","monospace","copyable"],\
    "properties":{"placeholder":{"type":"string"},"monospace":{"type":"boolean"},"copyable":{"type":\
    "boolean"}}}}},"BlocksSpec":{"type":"object","additionalProperties":false,"required":["schemaVersion",\
    "template","root"],"properties":{"schemaVersion":{"type":"integer","enum":[1]},"template":{"type":\
    "string","enum":["blocks"]},"root":{"$ref":"#/$defs/BlockNode"}}},"SafeAction":{"anyOf":[{"type":\
    "object","additionalProperties":false,"required":["type","projectPath","editorId"],"properties":{"type":{\
    "type":"string","enum":["open_project_editor"]},"projectPath":{"type":"string"},"editorId":{"type":[\
    "string","null"]}}},{"type":"object","additionalProperties":false,"required":["type","directoryPath"],\
    "properties":{"type":{"type":"string","enum":["open_in_iterm2"]},"directoryPath":{"type":"string"}}},\
    {"type":"object","additionalProperties":false,"required":["type","url"],"properties":{"type":{"type":\
    "string","enum":["open_in_chrome"]},"url":{"type":"string"}}},{"type":"object","additionalProperties":\
    false,"required":["type","filePath"],"properties":{"type":{"type":"string","enum":["reveal_in_finder"]},\
    "filePath":{"type":"string"}}},{"type":"object","additionalProperties":false,"required":["type",\
    "filePath"],"properties":{"type":{"type":"string","enum":["quick_look_file"]},"filePath":{"type":\
    "string"}}},{"type":"object","additionalProperties":false,"required":["type","text"],"properties":{\
    "type":{"type":"string","enum":["copy_text"]},"text":{"type":"string"}}}]},"BlockNode":{"anyOf":[{\
    "type":"object","additionalProperties":false,"required":["type","direction","gap","children"],\
    "properties":{"type":{"type":"string","enum":["stack"]},"direction":{"type":"string","enum":["vertical",\
    "horizontal"]},"gap":{"anyOf":[{"type":"null"},{"type":"string","enum":["xs","sm","md"]}]},"children":{\
    "type":"array","items":{"$ref":"#/$defs/BlockNode"}}}},{"type":"object","additionalProperties":false,\
    "required":["type","title","subtitle","icon"],"properties":{"type":{"type":"string","enum":["header"]},\
    "title":{"type":"string"},"subtitle":{"type":["string","null"]},"icon":{"type":["string","null"]}}},\
    {"type":"object","additionalProperties":false,"required":["type","label","value","unit","tone"],\
    "properties":{"type":{"type":"string","enum":["metric"]},"label":{"type":"string"},"value":{"type":\
    "string"},"unit":{"type":["string","null"]},"tone":{"anyOf":[{"type":"null"},{"$ref":"#/$defs/Tone"}]}}},\
    {"type":"object","additionalProperties":false,"required":["type","emptyText","maxItems","items"],\
    "properties":{"type":{"type":"string","enum":["list"]},"emptyText":{"type":["string","null"]},\
    "maxItems":{"type":["integer","null"]},"items":{"type":"array","items":{"type":"object",\
    "additionalProperties":false,"required":["id","title","subtitle","badge","badgeTone","action"],\
    "properties":{"id":{"type":"string"},"title":{"type":"string"},"subtitle":{"type":["string","null"]},\
    "badge":{"type":["string","null"]},"badgeTone":{"anyOf":[{"type":"null"},{"$ref":"#/$defs/Tone"}]},\
    "action":{"anyOf":[{"type":"null"},{"$ref":"#/$defs/SafeAction"}]}}}}}},{"type":"object",\
    "additionalProperties":false,"required":["type","text","tone"],"properties":{"type":{"type":"string",\
    "enum":["badge"]},"text":{"type":"string"},"tone":{"anyOf":[{"type":"null"},{"$ref":"#/$defs/Tone"}]}}},\
    {"type":"object","additionalProperties":false,"required":["type","label","value","max","tone"],\
    "properties":{"type":{"type":"string","enum":["progress"]},"label":{"type":["string","null"]},"value":{\
    "type":"number"},"max":{"type":["number","null"]},"tone":{"anyOf":[{"type":"null"},\
    {"$ref":"#/$defs/Tone"}]}}},{"type":"object","additionalProperties":false,"required":["type","buttons"],\
    "properties":{"type":{"type":"string","enum":["button_row"]},"buttons":{"type":"array","items":{\
    "type":"object","additionalProperties":false,"required":["label","icon","variant","action"],\
    "properties":{"label":{"type":"string"},"icon":{"type":["string","null"]},"variant":{"anyOf":[{\
    "type":"null"},{"type":"string","enum":["primary","secondary","ghost"]}]},"action":{"$ref":\
    "#/$defs/SafeAction"}}}}}},{"type":"object","additionalProperties":false,"required":["type","content"],\
    "properties":{"type":{"type":"string","enum":["markdown"]},"content":{"type":"string"}}}]}}}
    """ // 供 agy 与 codex 强约束结构化输出的紧凑 JSON Schema 字符串
    public static let contextBriefTimeoutSeconds: TimeInterval = 20.0 // 自动上下文简报生成的宽松超时秒数
    public static let maxContextChromeTabsInPrompt: Int = 6 // 注入上下文简报提示词的近期浏览器标签上限
    public static let contextBriefSystemPrompt: String = """
    You summarize a macOS developer's CURRENT active workspace signals into crisp Simplified Chinese.
    Return ONLY one JSON object: {"summary":"...","workstreams":[{"title":"...","detail":"...",
    "projectId":null,"filePath":null}]}.
    Rules: (1) Focus STRICTLY on currently active or recent workstreams and ignore stale historical items;
    (2) Keep summary to 1-2 concise Simplified Chinese sentences (<= 80 characters total);
    (3) Return 0-3 workstreams matching only genuine fresh activity — NEVER pad with filler or old files;
    (4) Only copy projectId or filePath verbatim from the provided context when clearly matched; otherwise null.
    """ // 自动上下文简报生成使用的结构化系统提示词模板
    public static let contextBriefJSONSchema: String = """
    {"type":"object","additionalProperties":false,"required":["summary","workstreams"],"properties":{\
    "summary":{"type":"string"},"workstreams":{"type":"array","items":{"type":"object",\
    "additionalProperties":false,"required":["title","detail","projectId","filePath"],"properties":{\
    "title":{"type":"string"},"detail":{"type":"string"},"projectId":{"type":["string","null"]},\
    "filePath":{"type":["string","null"]}}}}}}
    """ // 约束大模型输出结构化上下文简报的紧凑 JSON Schema 字符串
}
