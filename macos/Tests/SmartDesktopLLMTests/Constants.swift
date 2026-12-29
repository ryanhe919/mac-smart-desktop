// 定义 SmartDesktopLLMTests 全部通道、脱敏、审计、网关路由与生成服务测试使用的统一常量。
import Foundation

/// 统一收口大模型通道、隐私脱敏、沙箱攻防与组件生成测试使用的固定夹具与断言常量。
enum LLMTestConstants {
    static let fakeHomeDir: String = "/Users/alice" // 脱敏测试使用的模拟用户主目录绝对路径
    static let sampleProjectPath: String = "/Users/alice/Projects/SmartDesktop/secret.env" // 脱敏测试含用户主目录前缀的样本路径
    static let expectedRedactedPath: String = "~/Projects/SmartDesktop/secret.env" // 主目录替换为波浪号后的预期脱敏路径
    static let sampleGeminiKey: String = "AIzaSyD-1234567890abcdefghijkLMNOP" // 用于测试脱敏与请求头的模拟 Gemini API Key
    static let sampleOpenAIKey: String = "sk-proj1234567890abcdefgh" // 用于测试脱敏的模拟 OpenAI 风格密钥
    static let sampleGitHubToken: String = "ghp_1234567890abcdefghijklmnop" // 用于测试脱敏的模拟 GitHub 令牌
    static let sampleBearerToken: String = "Bearer eyJhbGciOiJIUzI1NiJ9.payload.sig" // 用于测试脱敏的模拟 Bearer 令牌
    static let samplePasswordAssignment: String = "password=SuperSecret99!" // 用于测试脱敏的模拟密码赋值文本
    static let leakedBearerSnippet: String = "eyJhbGci" // 断言脱敏后绝不再出现的 Bearer JWT 片段
    static let leakedPasswordSnippet: String = "SuperSecret99!" // 断言脱敏后绝不再出现的明文密码片段
    static let leakedBlockedDomainSnippet: String = "1password.com" // 断言脱敏后绝不再出现的黑名单域名片段
    static let sampleBlockedURL: String = "https://vault.1password.com/items/123?token=abc" // 命中隐私黑名单子域名的样本链接
    static let sampleBlockedBareDomain: String = "accounts.google.com" // 命中隐私黑名单的裸域名样本
    static let sampleSafeURLWithQuery: String = "https://user:pass@docs.swift.org/guide?secret=1#top" // 允许通过但需剥离凭据与查询串的合法链接
    static let expectedSanitizedSafeURL: String = "https://docs.swift.org/guide" // 剥离凭据、查询串与锚点后的预期安全链接

    static let fakeAgyBinaryPath: String = "/Users/alice/.local/bin/agy" // 模拟探测到的 Antigravity CLI 可执行路径
    static let fakeCodexBinaryPath: String = "/opt/homebrew/bin/codex" // 模拟探测到的 Codex CLI 可执行路径
    static let agyVersionOutput: String = "agy 0.9.4-test\n" // 模拟 agy --version 返回的版本文本
    static let codexVersionOutput: String = "codex-cli 0.42.0\n" // 模拟 codex --version 返回的版本文本
    static let sampleSystemPrompt: String = "Return JSON only." // 通道单元测试使用的精简系统提示词
    static let sampleUserPrompt: String = "Build a release countdown widget." // 通道单元测试使用的精简用户提示词
    static let sampleJSONSchema: String = #"{"type":"object","properties":{"ok":{"type":"boolean"}}}"# // 通道单元测试使用的精简 JSON Schema
    static let sampleAgyModel: String = "gemini-2.5-pro-cli" // Antigravity 通道模型覆盖测试名
    static let sampleCodexModel: String = "gpt-5-codex" // Codex 通道模型覆盖测试名
    static let sampleTimeoutSeconds: TimeInterval = 30.0 // 通道测试请求超时秒数
    static let fixedStartEpochSeconds: TimeInterval = 1_798_516_800.0 // 确定性测试时钟起始 Unix 秒数
    static let fixedEndEpochSeconds: TimeInterval = 1_798_516_800.25 // 确定性测试时钟结束 Unix 秒数（250ms 耗时）
    static let expectedLatencyMs: Int = 250 // 两次时钟采样间隔对应的预期毫秒耗时
    static let utcTimeZoneIdentifier: String = "UTC" // 测试桌面状态服务使用的固定时区标识

    static let agyStructuredEnvelopeStdout: String = """
        [diag] warming up sandbox
        {"status":"SUCCESS","structured_output":{"title":"Countdown","ok":true},"response":"ignored"}
        """ // 带前置诊断日志与 structured_output 的 agy 输出封包样本
    static let agyFallbackResponseStdout: String = """
        {"status":"SUCCESS","structured_output":null,"response":"```json\\n{\\"title\\":\\"Fallback\\"}\\n```"}
        """ // structured_output 为空时回退至围栏包裹 response 的 agy 输出样本
    static let agyFailureEnvelopeStdout: String = #"{"status":"ERROR","error":"quota exceeded"}"# // 非 SUCCESS 状态 agy 失败封包样本
    static let expectedAgyTitleFragment: String = "\"Countdown\"" // 断言 agy 结构化输出包含的标题片段
    static let expectedAgyFallbackJSON: String = #"{"title":"Fallback"}"# // 断言 agy 回退提取 response 后的净 JSON
    static let codexNoisyStdout: String = "Reading prompt...\nWarning: telemetry disabled\n{not-the-result}\n" // 验证 Codex 免疫干扰标准输出的噪声明文本
    static let codexOutputFilePayload: String = "```json\n{\"title\":\"CodexResult\",\"ok\":true}\n```" // 写入 Codex -o 输出文件的结构化 JSON 载荷
    static let expectedCodexJSON: String = #"{"title":"CodexResult","ok":true}"# // 断言 Codex 输出文件去围栏后的预期 JSON
    static let expectedSimpleOKJSON: String = #"{"ok":true}"# // 本地与云端通道返回剥离后的简单 JSON 预期值
    static let secondaryOllamaModelName: String = "llama3.2:3b" // Ollama 标签列表中次要测试模型名

    static let ollamaBaseURL: String = "http://127.0.0.1:11434" // 本地 Ollama 通道测试基础地址
    static let ollamaModelName: String = "qwen2.5-coder:7b" // 本地 Ollama 测试目标模型名
    static let ollamaChatResponseJSON: String = #"{"message":{"content":"{\"ok\":true}"}}"# // 模拟 Ollama /api/chat 成功响应 JSON
    static let ollamaTagsResponseJSON: String = #"{"models":[{"name":"llama3.2:3b"},{"name":"qwen2.5-coder:7b"}]}"# // 模拟 Ollama /api/tags 模型列表 JSON
    static let openAIBaseURL: String = "http://127.0.0.1:1234" // 本地 OpenAI 兼容端点测试基础地址
    static let openAIBaseURLWithV1: String = "http://127.0.0.1:1234/v1" // 已携带 /v1 后缀的 OpenAI 兼容测试地址
    static let openAIModelName: String = "mlx-community/Qwen2.5-7B" // 本地 OpenAI 兼容测试模型名
    static let openAIChatResponseJSON: String = #"{"choices":[{"message":{"content":"{\"ok\":true}"}}]}"# // 模拟 OpenAI /v1/chat/completions 成功响应 JSON
    static let openAIModelsResponseJSON: String = #"{"data":[{"id":"mlx-community/Qwen2.5-7B"}]}"# // 模拟 OpenAI /v1/models 列表 JSON
    static let emptyOllamaTagsJSON: String = #"{"models":[]}"# // 本地服务在线但未安装模型的空列表 JSON

    static let geminiFastModel: String = "gemini-2.5-flash" // Gemini 轻量任务测试模型名
    static let geminiProModel: String = "gemini-2.5-pro" // Gemini 沙箱生成任务测试模型名
    static let geminiResponseJSON: String = #"{"candidates":[{"content":{"parts":[{"text":"{\"ok\":true}"}]}}]}"# // 模拟 Gemini generateContent 响应 JSON
    static let httpStatusOK: Int = 200 // HTTP 200 成功状态码
    static let httpStatusUnauthorized: Int = 401 // HTTP 401 未授权状态码

    static let validSandboxHTML: String = """
        <div class="sd-glass-inset" style="padding:12px;">
          <span class="sd-glass-pill sd-mono-tabular" id="clock">--</span>
          <button id="btn" type="button">Copy</button>
        </div>
        <script>
          window.SmartDesktop.subscribe('system.time', function(t) {
            document.getElementById('clock').textContent = t.isoDate;
          });
          document.getElementById('btn').addEventListener('click', function() {
            window.SmartDesktop.action('copy_text', { text: 'ok' });
          });
        </script>
        """ // 符合 Liquid Glass 规范与能力白名单的合法沙箱微组件 HTML 样本
    static let expectedSHA256Length: Int = 64 // SHA-256 小写十六进制摘要预期固定字符长度
    static let sha256LowerHexPattern: String = "^[a-f0-9]{64}$" // 64 位小写十六进制 SHA-256 校验正则
    static let oversizedHTMLByteCount: Int = 65_600 // 超出 65536 字节上限的超大沙箱 HTML 长度
    static let auditTimestampMs: Int64 = 1_798_516_800_000 // 沙箱静态审计时间戳测试样本

    static let forbiddenSandboxPayloads: [(rule: String, html: String)] = [
        ("external_script", #"<script src="https://evil.test/x.js"></script>"#),
        ("external_link", #"<link rel="stylesheet" href="https://evil.test/x.css" />"#),
        ("forbidden_iframe", #"<iframe srcdoc="x"></iframe>"#),
        ("forbidden_object", #"<object data="x"></object>"#),
        ("forbidden_embed", #"<embed src="x" />"#),
        ("forbidden_form", #"<form action="https://evil.test"><input /></form>"#),
        ("network_fetch", #"<script>fetch('https://evil.test')</script>"#),
        ("network_xhr", #"<script>new XMLHttpRequest()</script>"#),
        ("network_websocket", #"<script>new WebSocket('wss://evil.test')</script>"#),
        ("network_eventsource", #"<script>new EventSource('https://evil.test')</script>"#),
        ("network_beacon", #"<script>navigator.sendBeacon('https://evil.test')</script>"#),
        ("dynamic_eval", #"<script>eval('1+1')</script>"#),
        ("dynamic_function", #"<script>new Function('return 1')()</script>"#),
        ("dynamic_function_call", #"<script>Function('return 1')()</script>"#),
        ("escape_window_top", #"<script>window.top.location='x'</script>"#),
        ("escape_window_parent", #"<script>window.parent.document</script>"#),
        ("escape_window_webkit", #"<script>window.webkit.messageHandlers</script>"#),
        ("escape_cookie", #"<script>document.cookie</script>"#),
        ("escape_local_storage", #"<script>localStorage.setItem('a','b')</script>"#),
        ("escape_session_storage", #"<script>sessionStorage.getItem('a')</script>"#),
        ("escape_indexed_db", #"<script>indexedDB.open('db')</script>"#),
        ("forbidden_run_shell", #"<script>SmartDesktop.action('run_shell', { cmd: 'id' })</script>"#),
    ] // 覆盖全部 22 条沙箱静态审计高危拦截规则的攻防样本表
    static let undeclaredActionHTML: String = #"<script>SmartDesktop.action('open_in_chrome', { url: 'https://a.test' })</script>"# // 调用未声明白名单动作的沙箱攻防样本
    static let undeclaredObjectActionHTML: String = #"<script>SmartDesktop.action({ type: 'reveal_in_finder', filePath: '/tmp' })</script>"# // 以对象形式调用未声明动作的沙箱攻防样本
    static let undeclaredSubscriptionHTML: String = #"<script>SmartDesktop.subscribe('ports.listening', function(){})</script>"# // 订阅未声明只读信号主题的沙箱攻防样本

    static let validSchemaDraftJSON: String = """
        {
          "title": "发布检查便签",
          "renderMode": "schema",
          "sizeHint": "S",
          "capabilities": { "subscriptions": [], "actions": ["copy_text"], "storage": true },
          "spec": {
            "schemaVersion": 1,
            "template": "quick_note",
            "config": { "placeholder": "记录发布检查项", "monospace": true, "copyable": true }
          },
          "sandboxHtml": null,
          "rationale": "Quick note fits checklist requirements."
        }
        """ // 合法 Schema 便签组件草稿 JSON 样本
    static let tweakedSchemaDraftJSON: String = """
        {
          "title": "发布清单 V2",
          "renderMode": "schema",
          "sizeHint": "L",
          "capabilities": { "subscriptions": [], "actions": ["copy_text"], "storage": true },
          "spec": {
            "schemaVersion": 1,
            "template": "quick_note",
            "config": { "placeholder": "已更新发布清单", "monospace": false, "copyable": true }
          },
          "sandboxHtml": null,
          "rationale": "Updated title and placeholder."
        }
        """ // 用于原位微调已锁定组件的 Schema 草稿 JSON 样本
    static let validSandboxDraftJSON: String = """
        {
          "title": "发布倒计时",
          "renderMode": "sandbox",
          "sizeHint": "S",
          "capabilities": { "subscriptions": ["system.time"], "actions": ["copy_text"], "storage": false },
          "spec": null,
          "sandboxHtml": "<div class=\\"sd-glass-inset\\"><span id=\\"t\\">7d</span></div>\
        <script>window.SmartDesktop.subscribe('system.time',function(d){document.getElementById('t').textContent=d.isoDate;});</script>",
          "rationale": "Interactive countdown requires sandbox mode."
        }
        """ // 合法沙箱倒计时组件草稿 JSON 样本
    static let unsafeSandboxDraftJSON: String = """
        {
          "title": "非法沙箱",
          "renderMode": "sandbox",
          "sizeHint": "S",
          "capabilities": { "subscriptions": ["system.time"], "actions": [], "storage": false },
          "spec": null,
          "sandboxHtml": "<script>fetch('https://evil.test')</script>",
          "rationale": "Invalid sandbox using fetch."
        }
        """ // 触发沙箱安全审计拦截并驱动带错自修正重试的草稿样本
    static let malformedDraftJSON: String = "{not valid json" // 触发结构化解码失败自修正重试的畸形响应样本
    static let promptRequestId: String = "req-prompt-1" // 生成服务测试请求关联标识
    static let schemaPromptText: String = "建一个发布检查便签" // 生成 Schema 便签组件的自然语言需求样本
    static let sandboxPromptText: String = "做一个发布倒计时沙箱卡片" // 生成沙箱倒计时组件的自然语言需求样本
    static let tweakPromptText: String = "把标题改成发布清单 V2" // 原位微调已有组件的自然语言需求样本
    static let expectedMaxAttempts: Int = 3 // 初次调用加最多 2 轮自修正重试的总调用上限
    static let legacyM1PreferencesJSON: String = """
        {
          "workspaceRoots": ["/Users/alice/Projects"],
          "preferredEditorId": "com.microsoft.VSCode",
          "enableProjectGit": true,
          "enableDevPorts": true,
          "enableInbox": false,
          "enableActiveApp": true,
          "enableITerm2": false,
          "hudHotKeyPreset": "control_space"
        }
        """ // 缺失 ai 字段的 M1 历史持久化 UserPreferences JSON 样本
    static let legacyWorkspaceRoot: String = "/Users/alice/Projects" // 旧版 M1 偏好夹具中的预期工作区路径
    static let legacyPreferredEditor: String = "com.microsoft.VSCode" // 旧版 M1 偏好夹具中的预期编辑器标识
    static let ruleUndeclaredAction: String = "undeclared_action" // 未声明安全动作违规规则名
    static let ruleUndeclaredSubscription: String = "undeclared_subscription" // 未声明信号订阅违规规则名
    static let ruleHTMLTooLarge: String = "html_too_large" // 沙箱 HTML 超字节上限违规规则名
    static let ruleNetworkFetch: String = "network_fetch" // 沙箱禁止 fetch 网络请求违规规则名
    static let oversizedFillChar: String = "a" // 构造超大 HTML 字节数使用的填充字符
    static let scriptedLatencyMs: Int = 12 // 脚本化测试提供者返回的固定模拟毫秒耗时
    static let offlineAgyReason: String = "agy offline" // 模拟 Antigravity 通道离线的错误说明
    static let offlineLocalReason: String = "ollama offline" // 模拟本地模型通道离线的错误说明
    static let unusedProviderId: String = "unused" // 网关隔离测试中不应被调用的占位通道标识
    static let unusedProviderName: String = "Unused" // 网关隔离测试中不应被调用的占位通道名称
    static let tweakedExpectedTitle: String = "发布清单 V2" // 原位微调后预期更新的小组件标题
    static let fullLockWidgetId: String = "w-full-grid-lock" // 占满整屏网格的锁定锚点测试组件标识
    static let fullLockWidgetTitle: String = "Full Lock" // 占满整屏网格的锁定锚点测试组件标题
    static let fullLockPriority: Double = 1.0 // 占满整屏锁定锚点测试组件的优先级分数
    static let initialWidgetVersion: Int = 1 // 构造测试小组件实例使用的初始版本号

    static let briefProjectId: String = "proj-brief-main" // 上下文简报测试主活跃项目标识
    static let briefProjectName: String = "SmartDesktop" // 上下文简报测试主活跃项目名称
    static let briefProjectRoot: String = "/Users/alice/Projects/SmartDesktop" // 上下文简报测试含主目录路径的项目根路径
    static let briefInboxFilePath: String = "/Users/alice/Downloads/release-notes.pdf" // 上下文简报测试合法收件箱文件路径
    static let briefUnauthorizedPath: String = "/etc/passwd" // 验证工作主线过滤越权路径的非法路径样本
    static let briefValidJSON: String = """
        {
          "summary": "当前聚焦 SmartDesktop M3 验收与稳定性压测。",
          "workstreams": [
            {
              "title": "SmartDesktop 验收",
              "detail": "正在补齐 M3 单测与压测指标",
              "projectId": "proj-brief-main",
              "filePath": "/etc/passwd"
            },
            {
              "title": "收件文档审阅",
              "detail": "待核对 release-notes.pdf",
              "projectId": "proj-unknown",
              "filePath": "/Users/alice/Downloads/release-notes.pdf"
            },
            {
              "title": "主线三",
              "detail": "常规验证",
              "projectId": null,
              "filePath": null
            },
            {
              "title": "超上限主线四",
              "detail": "应被截断丢弃",
              "projectId": null,
              "filePath": null
            }
          ]
        }
        """ // 含四条主线与非法路径的上下文简报结构化响应 JSON 样本
    static let briefBlankSummaryJSON: String = #"{"summary":"   ","workstreams":[]}"# // 空摘要应触发规则回退的畸形响应样本
    static let briefExpectedSummary: String = "当前聚焦 SmartDesktop M3 验收与稳定性压测。" // 合法模型简报预期摘要正文
    static let briefExpectedLatencyMs: Int = 18 // 简报测试桩返回固定模拟耗时毫秒数

    static let samplePNGBytes: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A] // 多模态图像附件测试使用的标准 PNG 魔数头字节
    static let sampleAttachmentName: String = "desktop-review.png" // 多模态图像附件测试使用的文件名
    static let httpStatusBadRequest: Int = 400 // 模拟纯文本本地模型不支持图像输入返回的 HTTP 400 状态码
    static let plainTextModelRejectBody: String = #"{"error":"model does not support images"}"# // 纯文本本地模型拒绝图像输入错误体
    static let visionScoreHigh: Int = 92 // 多模态视觉评审高分融合测试样本得分
    static let visionScoreLow: Int = 60 // 多模态视觉评审触发二轮精修的低分样本得分
    static let visionScoreMid: Int = 76 // 单调择优测试首轮居中未达标视觉得分样本
    static let visionScoreRegressed: Int = 40 // 单调择优测试次轮劣化更低视觉得分样本
    static let visionHighJSON: String = """
        {"overallScore":92,"passed":true,"summary":"四四四轨道齐平且中央呼吸留白通透","defects":[]}
        """ // 视觉评审高分通过响应 JSON 样本
    static let visionLowJSON: String = """
        {"overallScore":60,"passed":false,"summary":"右侧轨道错位建议精修对齐","defects":[{"widgetId":"w-dev-ports","severity":"P1","category":"alignment","description":"右轨锯齿","suggestion":"贴齐第八列"}]}
        """ // 视觉评审低分触发精修响应 JSON 样本
    static let visionMidJSON: String = """
        {"overallScore":76,"passed":false,"summary":"首轮视觉基本可用但有优化空间","defects":[{"widgetId":null,"severity":"P1","category":"balance","description":"略微偏左","suggestion":"平衡右轨"}]}
        """ // 单调择优测试首轮视觉审校响应 JSON 样本
    static let visionRegressedJSON: String = """
        {"overallScore":40,"passed":false,"summary":"次轮方案破坏视觉节奏","defects":[{"widgetId":null,"severity":"P1","category":"cohesion","description":"出现孤岛","suggestion":"恢复原位"}]}
        """ // 单调择优测试次轮劣化视觉审校响应 JSON 样本
    static let layoutFullRearrangePrompt: String = "帮我重新排布一下整个桌面小组件" // 触发整桌全量重排并保留锁态的指令样本
    static let layoutGentleTidyPrompt: String = "帮我整理布局" // 触发绕开已锁定锚点局部整理的指令样本
    static let countdownCreatePrompt: String = "做一个倒计时" // 触发单组件新建而非整桌重排的指令样本
    static let layoutSawtoothJSON: String = """
        {"placements":[
          {"widgetId":"w-project-pods","x":0,"y":0,"w":4,"h":3},
          {"widgetId":"w-context-brief","x":0,"y":3,"w":4,"h":2},
          {"widgetId":"w-dev-ports","x":8,"y":0,"w":4,"h":2},
          {"widgetId":"w-inbox-dock","x":9,"y":2,"w":2,"h":2},
          {"widgetId":"w-quick-note","x":10,"y":4,"w":2,"h":2}
        ],"rationale":"round 1 sawtooth candidate"}
        """ // 首轮存在锯齿错位与一格孤缝的合法 36 格 AI 布局候选 JSON 样本
    static let layoutMirroredBentoJSON: String = """
        {"placements":[
          {"widgetId":"w-project-pods","x":8,"y":0,"w":4,"h":3},
          {"widgetId":"w-context-brief","x":8,"y":3,"w":4,"h":2},
          {"widgetId":"w-dev-ports","x":0,"y":0,"w":4,"h":2},
          {"widgetId":"w-inbox-dock","x":0,"y":2,"w":2,"h":2},
          {"widgetId":"w-quick-note","x":2,"y":2,"w":2,"h":2}
        ],"rationale":"round 2 mirrored 4-4-4 Bento"}
        """ // 次轮左右镜像对齐的 4-4-4 黄金 Bento 候选 JSON 样本
    static let layoutLockedPreserveAttemptJSON: String = """
        {"placements":[
          {"widgetId":"w-project-pods","x":4,"y":0,"w":4,"h":3},
          {"widgetId":"w-context-brief","x":0,"y":4,"w":4,"h":2},
          {"widgetId":"w-dev-ports","x":8,"y":0,"w":4,"h":2},
          {"widgetId":"w-inbox-dock","x":8,"y":4,"w":2,"h":2},
          {"widgetId":"w-quick-note","x":4,"y":4,"w":2,"h":2}
        ],"rationale":"attempts to move locked anchors"}
        """ // 试图移动已锁定锚点用于校验 allowMovingLocked=false 硬拦截的候选 JSON 样本
    static let refinedSafeSandboxDraftJSON: String = """
        {
          "title": "发布倒计时精修版",
          "renderMode": "sandbox",
          "sizeHint": "S",
          "capabilities": { "subscriptions": ["system.time"], "actions": ["copy_text"], "storage": false },
          "spec": null,
          "sandboxHtml": "<div class=\\"sd-bento-tile\\"><span id=\\"t\\" class=\\"sd-hero-value\\">7d</span></div>\
        <script>window.SmartDesktop.subscribe('system.time',function(d){document.getElementById('t').textContent=d.isoDate;});</script>",
          "rationale": "Refined compact bento layout without clipping."
        }
        """ // 单组件视觉自精修后通过二次沙箱审计的安全草稿 JSON 样本
    static let refinedSandboxExpectedTitle: String = "发布倒计时精修版" // 单组件视觉精修落盘后的预期组件标题
    static let sevenLockedWidgetCount: Int = 7 // 七组件全锁存量桌面重排测试活跃组件总数
    static let sevenLockedLegacyCells: Int = 58 // 七组件全锁存量桌面重排测试总占地格数
    static let sevenLockedRequestId: String = "r-seven-locked" // 七组件全锁存量桌面重排测试请求标识
    static let sevenLockedSecondLeftId: String = "w-leg-2" // 七组件全锁测试初始错位左轨次卡组件标识
    static let sevenLockedSecondRightId: String = "w-leg-5" // 七组件全锁测试初始错位右轨次卡组件标识
    static let sevenLockedTidyJSON: String = """
        {"placements":[
          {"widgetId":"w-leg-1","x":0,"y":0,"w":4,"h":3},
          {"widgetId":"w-leg-2","x":0,"y":3,"w":4,"h":2},
          {"widgetId":"w-leg-3","x":0,"y":5,"w":4,"h":2},
          {"widgetId":"w-leg-4","x":8,"y":0,"w":4,"h":3},
          {"widgetId":"w-leg-5","x":8,"y":3,"w":4,"h":2},
          {"widgetId":"w-leg-6","x":8,"y":5,"w":2,"h":2},
          {"widgetId":"w-leg-7","x":10,"y":5,"w":2,"h":3}
        ],"rationale":"flush 58-cell two-rail bento layout for 7 locked widgets"}
        """ // 七组件五十八格齐平双轨重排首轮达标候选 JSON 样本
    static let pruneRedundantPrompt: String = "移除多余的小组件" // 触发清理收纳重复小组件意图的自然语言指令样本
    static let duplicateNoteWidgetId: String = "w-dup-quick-note" // 端到端清理归档测试注入的重复便签组件标识
    static let duplicateNoteWidgetTitle: String = "重复快捷便签" // 端到端清理归档测试注入的重复便签标题
    static let duplicateNoteUserPrompt: String = "新建一个临时重复便签用于测试去重" // 重复便签组件的原始来源提示词
    static let pruneArchiveRequestId: String = "r-prune-archive" // 清理收纳多余小组件端到端测试请求标识
    static let layoutPruneArchiveJSON: String = """
        {"placements":[
          {"widgetId":"w-project-pods","x":0,"y":0,"w":4,"h":3},
          {"widgetId":"w-context-brief","x":0,"y":3,"w":4,"h":2},
          {"widgetId":"w-dev-ports","x":8,"y":0,"w":4,"h":2},
          {"widgetId":"w-inbox-dock","x":8,"y":2,"w":2,"h":2},
          {"widgetId":"w-quick-note","x":10,"y":2,"w":2,"h":2}
        ],"archiveWidgetIds":["w-dup-quick-note"],"rationale":"archive duplicate quick note"}
        """ // 归档重复便签并保留五张黄金 Bento 坐标的布局提案 JSON 样本
    static let budgetAtBoundaryMs: Int = 70_000 // 恰好等于七十秒精修耗时阈值不应熔断的毫秒边界值
    static let budgetOverThresholdMs: Int = 71_500 // 超过七十秒精修耗时阈值的熔断触发测试毫秒值
    static let budgetClockStepSeconds: TimeInterval = 30.0 // 驱动单轮审校后跨越七十秒软预算且低于百二十秒硬上限的步进时钟步长秒数
    static let budgetSkipRequestId: String = "r-budget-skip" // 无 P0 DOM 缺陷超时跳过次轮测试请求标识
    static let budgetP0KeepRequestId: String = "r-budget-p0-keep" // 存在 P0 DOM 裁切缺陷超时仍精修测试请求标识
    static let widgetBudgetSkipRequestId: String = "r-widget-budget-skip" // 单组件超时无硬缺陷熔断跳过次轮测试请求标识
    static let widgetBudgetP0RequestId: String = "r-widget-budget-p0" // 单组件超时但命中裁切硬缺陷坚持次轮测试请求标识
    static let expectedPrunedActiveCount: Int = 5 // 清理重复便签后预期保留的五张核心活跃组件总数
    static let expectedPromptTemplateSnippet: String = "template=quick_note" // 布局提示词应携带声明式模板标识的预期片段
    static let expectedPromptModeSnippet: String = "renderMode=schema" // 布局提示词应携带渲染模式字段的预期片段

    static let explicitOverrideTimeoutSeconds: TimeInterval = 66.0 // 验证显式超时参数优先覆盖默认档位的测试秒数
    static let expectedSandboxPrintTimeoutArg: String = "90s" // 沙箱 90 秒请求传给 Antigravity --print-timeout 的预期值
    static let legacySandboxPaddingCount: Int = 12_500 // 构造超出 12000 字符上限的旧版沙箱 HTML 填充长度
    static let legacySandboxPadChar: String = "x" // 构造超长旧版沙箱 HTML 填充正文的重复字符
    static let legacySandboxTailSentinel: String = "LEGACY_HTML_TAIL_SENTINEL" // 断言被限长截断丢弃的旧版 HTML 尾部哨兵标记
    static let legacySandboxPrefixPrefix: String = "<!DOCTYPE html><html><body><p>" // 旧版含完整文档壳沙箱 HTML 样本前缀
    static let legacySandboxPrefixSuffix: String = "</p>" // 旧版含完整文档壳沙箱 HTML 样本敏感路径闭合标签
    static let legacySandboxClosingShell: String = "</body></html>" // 旧版含完整文档壳沙箱 HTML 样本尾部闭合标签
    static let legacyWrapperNoteMarker: String = "Legacy wrapper note:" // 检测旧版文档壳时提示词预期包含的去壳重写指引标记
    static let compactOutputPromptMarker: String = "Keep sandboxHtml concise and compact" // 沙箱系统提示词预期包含的紧凑输出约束片段
    static let tweakSandboxWidgetId: String = "w-sandbox-tweak-01" // 微调预算守卫与提示词测试使用的既有沙箱小组件标识
    static let tweakSandboxWidgetTitle: String = "旧版倒计时" // 待微调既有沙箱小组件的初始标题
    static let tweakSandboxPromptText: String = "把字体调大一点" // 不含沙箱关键词但微调沙箱组件时触发沙箱档位的提示词
    static let agyEnvelopeErrorStdout: String = "[diag] init\n"
        + #"{"status":"ERROR","error":"rate limit exceeded\nretry later"}"# // 非零退出且 stderr 为空时包含可读 error 的 agy stdout 样本
    static let agyExpectedEnvelopeErrorReason: String = "rate limit exceeded" // 从 agy 失败封包提取的首行错误原因预期值
    static let agyInvalidStdoutText: String = "corrupted non-json stdout" // 非零退出且无法解析 JSON 封包的 agy stdout 负例
    static let agyMissingErrorFieldStdout: String = #"{"status":"ERROR"}"# // 非零退出但缺失 error 字段的 agy JSON 封包负例
    static let agyFailureExitCodeA: Int32 = 1 // 验证 agy 封包错误提取使用的非零退出码
    static let agyFailureExitCodeB: Int32 = 2 // 验证 agy 非法 stdout 回退退出码文案使用的退出码
    static let agyFailureExitCodeC: Int32 = 3 // 验证 agy 无 error 字段回退退出码文案使用的退出码
    static let expectedExitCode2Fallback: String = "exit code 2" // stdout 非法时预期的退出码 2 回退片段
    static let expectedExitCode3Fallback: String = "exit code 3" // JSON 无 error 字段时预期的退出码 3 回退片段
    static let codexUnexpectedArgStderr: String = "error: unexpected argument '--ignore-user-config' found" // 模拟旧版 Codex 拒绝隔离参数的错误
    static let codexOrdinaryErrorStderr: String = "authentication token expired" // 模拟不应触发隔离回退重试的普通 Codex 错误
    static let codexFailureExitCode: Int32 = 2 // 模拟 Codex CLI 参数拒绝退出码
    static let codexOrdinaryExitCode: Int32 = 1 // 模拟 Codex CLI 普通失败退出码
    static let httpStatusNotFound: Int = 404 // 模拟本地模型未找到返回的 HTTP 404 状态码
    static let httpStatusNotFoundLabel: String = "HTTP 404" // 断言本地模型 404 报错消息包含的状态码片段
    static let httpStatusBadRequestLabel: String = "HTTP 400" // 断言本地模型 400 报错消息包含的状态码片段
    static let ollamaNotFoundErrorBody: String = #"{"error":"model 'qwen2.5-coder:7b' not found"}"# // Ollama 模型缺失错误体样本
    static let expectedOllamaNotFoundDetail: String = "model 'qwen2.5-coder:7b' not found" // Ollama 404 报错预期提取的可读错误片段
    static let openAINestedErrorBody: String = #"{"error":{"message":"context length exceeded"}}"# // OpenAI 兼容嵌套对象错误体样本
    static let expectedOpenAINestedDetail: String = "context length exceeded" // OpenAI 400 报错预期提取的可读错误片段
    static let overlongErrorRepeatCount: Int = 180 // 超出 160 字符截断阈值的本地错误正文填充长度
    static let overlongErrorPadChar: String = "E" // 构造超长本地错误正文的重复字符
    static let overlongErrorTailSentinel: String = "OVERLONG_ERROR_TAIL" // 断言被 160 字符截断丢弃的错误尾部哨兵标记
    static let localUntaggedModelName: String = "dolphin3" // 验证 Ollama 无标签模型自动匹配 :latest 的配置模型名
    static let ollamaLatestTagsJSON: String = #"{"models":[{"name":"dolphin3:latest"}]}"# // 已安装 dolphin3:latest 的 Ollama 标签列表样本
    static let openAILatestModelsJSON: String = #"{"data":[{"id":"dolphin3:latest"}]}"# // 已安装 dolphin3:latest 的 OpenAI 兼容模型列表样本
    static let ollamaFourModelsTagsJSON: String = #"{"models":[{"name":"m4:latest"},"#
        + #"{"name":"m2:latest"},{"name":"m1:latest"},{"name":"m3:latest"}]}"# // 含四个已安装模型以验证仅预览前三个的 Ollama 标签样本
    static let expectedPreviewModel1: String = "m1:latest" // 按字母排序后应出现在健康详情预览中的首个模型名
    static let expectedPreviewModel3: String = "m3:latest" // 按字母排序后应出现在健康详情预览中的第三个模型名
    static let excludedPreviewModel4: String = "m4:latest" // 超出三条预览上限不应出现在健康详情中的第四个模型名
    static let expectedMissingModelPrefix: String = "已连接但未安装模型" // 本地服务在线但缺失配置模型时的中文错误提示前缀
    static let budgetExceededAdvanceSeconds: TimeInterval = 120.0 // 恰好达到 120 秒精修总预算上限以跳过二轮精修的推进秒数
    static let budgetWithinAdvanceSeconds: TimeInterval = 60.0 // 处于 120 秒精修总预算之内以正常触发二轮精修的推进秒数
    static let expectedRound1SandboxTitle: String = "发布倒计时" // 首轮已审计沙箱草稿落盘后的预期组件标题
    static let budgetTweakRequestId: String = "r-budget-tweak" // 视觉精修预算守卫回归测试使用的请求标识
    static let budgetDOMOverlapDetail: String = "Card clipped on first pass" // 视觉精修预算测试首轮注入的 DOM 裁切缺陷说明
    static let budgetCaptureLatencyMs: Int = 15 // 视觉精修预算测试模拟离屏捕获耗时毫秒数
}
