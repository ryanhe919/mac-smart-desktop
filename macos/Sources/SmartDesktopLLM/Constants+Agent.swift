// 扩展 LLMConstants 收口对话式桌面 Agent 会话上限、确认词表、提示词、Schema 与中文进度文案。
import Foundation

/// 扩展 LLMConstants 集中管理对话式桌面 Agent 编排、锁定守卫与十七工具提示词常量。
public extension LLMConstants {
    static let agentMaxHistoryTurns: Int = 12 // 单会话内存保留的最近对话轮次上下文上限
    static let agentMaxCheckpoints: Int = 10 // 单会话内存撤销栈保留的最近写操作检查点上限
    static let agentMaxStepDecodeRetries: Int = 2 // 单步决策或工具参数校验失败时允许连续回馈模型自愈的最大次数
    static let agentStepTimeoutSeconds: TimeInterval = noTimeoutSeconds // 单步 Agent 结构化决策推理默认无硬性超时
    static let agentMaxPromptSummaryChars: Int = 80 // 注入桌面索引的单组件提示词摘要最大字符数
    static let agentMaxDetailHTMLChars: Int = 4000 // 单组件详情返回沙箱源码的最大截断字符数
    static let agentMaxDetailRustSourceChars: Int = 6000 // 单组件详情返回绑定 Rust 插件源码的最大截断字符数
    static let agentMaxToolResultChars: Int = 3500 // 注入下一推理步的单条工具结果最大字符数
    static let briefMaxFreshProjects: Int = 3 // 上下文简报提示词最多纳入的新鲜活跃项目条数
    static let briefMaxFreshPorts: Int = 4 // 上下文简报提示词最多纳入的本机监听端口条数
    static let briefMaxFreshInbox: Int = 3 // 上下文简报提示词最多纳入的 24 小时内收件条数
    static let briefMaxFreshChromeTabs: Int = 4 // 上下文简报提示词最多纳入的 24 小时内浏览器标签条数
    static let briefTimeOfDayFormat: String = "HH:mm" // 注入简报提示词的当前时分格式模板
    static let briefJustNowThresholdMs: Int64 = 60_000 // 相对时间年龄显示为刚刚的毫秒上限
    static let briefOneHourMs: Int64 = 3_600_000 // 相对时间年龄从分钟切至小时的毫秒分界
    static let briefTwoDaysMs: Int64 = 172_800_000 // 相对时间年龄显示为昨天的毫秒上限
    static let agentMaxContextProjects: Int = 3 // 注入对话助手桌面总览的 Top 新鲜活跃项目上限
    static let agentMaxContextPorts: Int = 4 // 注入对话助手桌面总览的活跃开发端口上限
    static let agentMaxContextInbox: Int = 3 // 注入对话助手桌面总览的近 24 小时收件条目上限
    static let agentTurnIdPrefix: String = "turn-" // 对话轮次唯一标识前缀
    static let agentTurnIdHexLength: Int = 12 // 对话轮次标识截取的随机十六进制长度
    static let agentCallIdPrefix: String = "c" // 模型省略 callId 时的确定性回退前缀
    static let agentQuickConfirmCallId: String = "confirm-1" // 显式二次确认快路径使用的调用标识
    static let agentWidgetSnapshotFilename: String = "widget-snapshot.png" // 单组件特写多模态附件建议文件名
    static let agentDesktopSnapshotFilename: String = "desktop-snapshot.png" // 整桌多模态附件建议文件名
    static let agentMaxTitleSeparator: String = "、" // 中文提示中拼接多个组件标题使用的顿号分隔符
    static let agentDecisionTrigger: String = "assistant_agent" // 对话助手执行写入诊断日志的触发标识
    static let agentReplyConfirmToken: String = "确认" // 检测回复是否已包含锁定二次确认语义的关键字
    static let agentReplyLockedToken: String = "锁定" // 检测回复是否已提及已锁定组件保护语义的关键字

    static let agentConfirmKeywords: [String] = [
        "确认",
        "确定",
        "是的",
        "好的",
        "可以",
        "继续",
        "同意",
        "都移",
        "一起",
        "就这么办",
        "没问题",
        "执行",
        "confirm",
        "yes",
        "ok",
        "okay",
        "proceed",
        "go ahead",
        "sure",
    ] // 自然语言回复确认继续处理上一轮跳过锁定项的肯定关键词表
    static let agentNegationKeywords: [String] = [
        "不要",
        "别",
        "取消",
        "算了",
        "不行",
        "跳过",
        "保留",
        "保持锁定",
        "不移",
        "不删",
        "不动",
        "不用",
        "不确认",
        "cancel",
        "no",
        "don't",
        "do not",
        "skip",
        "keep locked",
        "never mind",
    ] // 自然语言否定或取消锁定组件二次确认的关键词表

    static let agentProgressThinking: String = "正在理解您的指令并规划执行步骤…" // 首步思考阶段进度提示
    static let agentProgressNextStepFormat: String = "正在结合工具结果规划第 %d 步…" // 后续步思考进度模板
    static let agentProgressStepDecodeRetryFormat: String =
        "单步决策格式校验未通过，正在自动修正重试（第 %d/%d 次）…" // 单步决策解码失败触发自愈重试时推送给画布的中文进度提示模板
    static let agentStepValidationObservationPrefix: String =
        "[STEP_VALIDATION_ERROR] Previous step JSON or tool arguments failed validation: " // 单步决策校验失败注入模型观测区的结构化修复反馈前缀
    static let agentStepValidationObservationSuffix: String =
        ". Fix the invalid field/argument and return a valid JSON decision." // 单步决策校验失败注入模型观测区的结构化修复反馈后缀
    static let agentProgressReady: String = "已完成桌面操作" // 轮次正常收敛推送的终态进度提示
    static let agentProgressConfirmQuick: String = "正在按您的确认执行已锁定组件操作…" // 显式确认快路径进度提示
    static let agentUndoReply: String = "已撤回上一轮桌面改动，恢复至操作前状态。" // 整轮撤销成功返回文案
    static let agentFallbackReplyDone: String = "已完成相关桌面处理。" // 模型未输出正文时的兜底回复文案
    static let agentLockedPromptFormat: String =
        "已跳过 %d 个已锁定组件（%@），如需一并%@，请点击确认或回复「确认」。" // 锁定守卫拦截后的中文确认提示模板

    static let agentOperationVerbMap: [String: String] = [
        "archive": "收起至历史抽屉",
        "delete": "永久删除",
        "move_resize": "调整位置与尺寸",
        "arrange_layout": "参与桌面重排",
    ] // 四类锁定受保护操作对应的中文动作描述映射表

    static let agentToolRunningMessageMap: [String: String] = [
        "list_widgets": "正在读取桌面与历史抽屉组件目录…",
        "get_widget_detail": "正在读取目标组件详细配置与源码…",
        "capture_widget_snapshot": "正在捕获带真实桌面环境的单组件特写合成图…",
        "capture_desktop_snapshot": "正在捕获真实桌面合成图并评估美学与对比度…",
        "archive_widgets": "正在将目标组件收起至历史抽屉…",
        "restore_widgets": "正在从历史抽屉恢复组件至桌面…",
        "delete_widgets": "正在永久删除目标组件…",
        "set_widget_lock": "正在更新组件锁定锚点状态…",
        "move_resize_widgets": "正在调整目标组件网格位置与尺寸…",
        "arrange_desktop_layout": "正在重新排布桌面 Bento 网格布局…",
        "design_widget": "正在设计并安全审计全新桌面小组件…",
        "beautify_or_edit_widget": "正在美化并升级目标组件样式与功能…",
        "generate_and_apply_wallpaper": wallpaperAgentToolRunningMessage,
        "design_rust_plugin_widget": "正在编写、安全审计并编译 Rust 原生采集插件小组件…",
        "edit_rust_plugin_widget": "正在基于现有源码增量修改并重编 Rust 原生采集插件小组件…",
        "save_user_preference": "正在更新本地个人偏好记忆…",
        "style_widget": "正在调整组件视觉风格与氛围背景…",
    ] // 十七个原子工具执行前推送给前端的中文进度提示文案表

    static let agentErrorKindNotFound: String = "widget_not_found" // 目标组件不存在的工具错误类别
    static let agentErrorKindInvalidPlacement: String = "invalid_placement" // 坐标越界或小于最小尺寸的工具错误类别
    static let agentErrorKindPlacementConflict: String = "placement_conflict" // 坐标重叠或无法落位的工具错误类别
    static let agentErrorKindGenerationFailed: String = "generation_failed" // 专职组件生成或安全审计未通过的工具错误类别
    static let agentErrorKindProviderFailed: String = "provider_failed" // AI 模型通道调用或运行异常的工具错误类别
    static let agentErrorKindQualityRejected: String = "visual_quality_rejected" // 单组件经多轮审校仍未达标或含 P0 缺陷被门禁拒收的工具错误类别
    static let agentErrorKindStoreFailed: String = "store_failed" // 权威存储写入异常的工具错误类别
    static let agentErrorKindStyleFailed: String = "style_failed" // 外观换肤或背景图落盘失败的工具错误类别
    static let agentErrorKindCancelled: String = "cancelled" // 任务协作取消时中止工具执行的错误类别
    static let agentToolCancelledSummary: String = "任务已取消" // 工具执行因外部任务取消而中止的简短摘要
    static let agentDesignCreateAuditFailedPrefix: String =
        "生成新组件未通过结构校验或沙箱安全审计" // 新建组件草稿未通过结构校验或沙箱审计的失败摘要前缀
    static let agentDesignEditAuditFailedPrefix: String =
        "美化改造组件未通过结构校验或沙箱安全审计" // 美化组件草稿未通过结构校验或沙箱审计的失败摘要前缀
    static let agentDesignCreateProviderFailedPrefix: String =
        "组件生成失败（AI 通道异常）" // 新建组件因模型通道异常失败的摘要前缀
    static let agentDesignEditProviderFailedPrefix: String =
        "组件美化失败（AI 通道异常）" // 美化组件因模型通道异常失败的摘要前缀
    static let styleBackdropWideAspectRatioThreshold: Double = 1.6 // 组件网格宽高比映射为 16:9 画幅的阈值下限
    static let styleBackdropStandardAspectRatioThreshold: Double = 1.2 // 组件网格宽高比映射为 4:3 画幅的阈值下限
    static let styleBackdropAspectWide: String = "16:9" // 横向宽幅组件背景图生图画幅比例
    static let styleBackdropAspectStandard: String = "4:3" // 标准横向组件背景图生图画幅比例
    static let styleBackdropAspectSquare: String = "1:1" // 方形或竖向组件背景图生图画幅比例
    static let styleBackdropPromptGuardSuffix: String =
        "Soft low-frequency ambient backdrop for a translucent macOS widget card, gentle atmospheric depth, "
            + "calm uncluttered center for crisp text legibility, strictly NO text, NO letters, NO numbers, "
            + "NO icons, NO UI frames, NO watermarks." // 组件氛围背景图生图追加的无文字低频守护后缀

    static let agentSystemPrompt: String = """
    You are SmartDesktop's proactive creative desktop product designer and macOS productivity architect.
    Respond to users in crisp, insightful Simplified Chinese.
    Return ONLY one valid JSON object matching the schema:
    thoughtSummary, toolCalls, finishAfterTools, finalReply, suggestions.
    Always write `thoughtSummary` in 1-3 concise, user-readable Simplified Chinese sentences describing what
    you observed, your reasoning judgment, and the exact action you are about to take in this step.

    You have 17 orthogonal atomic tools (zero arbitrary shell tools):
    - Read & visual: list_widgets, get_widget_detail (returns sandbox HTML AND, when the widget has a
      `pluginId`, also returns the bound Rust plugin manifest summary and `src/main.rs` source code),
      capture_widget_snapshot, capture_desktop_snapshot.
    - Lifecycle: archive_widgets (PREFERRED safe removal into history drawer), restore_widgets,
      delete_widgets (ONLY when user explicitly asks to permanently delete), set_widget_lock.
    - Layout: move_resize_widgets (exact grid x,y,w,h, min 2x2, NO maximum size cap up to full canvas
      grid.columns x grid.rows, zero overlap), arrange_desktop_layout (Bento auto-arrangement; set
      includeLocked=true ONLY when user asks to rearrange locked or all widgets).
    - Styling & backdrop:
      * style_widget (PREFERRED lightweight per-widget styling without rewriting HTML or recompiling Rust!
        Supports 7 presets: liquid_glass | frosted_photo | aurora_mesh | tinted_frost | editorial_mono |
        warm_paper | neon_telemetry; optional backdropKind, aiBackdropPrompt to generate a blurred ambient
        backdrop image matching widget grid aspect ratio, builtinAssetId, blurRadiusPx 0..40, opacity 0.25..1,
        scrimStrength auto|light|medium|strong, scrimOpacityFloor 0.20..0.85, inkMode, accentOverride #RRGGBB,
        borderStyle, cornerStyle, density, decorations, clearBackdrop).
    - Design & creation:
      * design_widget (create a rich interactive Liquid Glass sandbox or template widget using built-in
        6 signals, storage, 6 safe actions, or existing Rust plugin topics; optional preferredGrid).
      * beautify_or_edit_widget (upgrade existing widget frontend HTML/CSS/JS UI, layout, or interactivity
        WITHOUT changing or recompiling Rust backend code; optional targetGrid).
      * design_rust_plugin_widget (write, audit, and compile a NEW native Rust telemetry plugin + Liquid Glass
        widget when metrics go beyond the 6 built-in signals—such as CPU/GPU/memory/disk/battery, Docker,
        Git commit heatmaps, Ollama status, network throughput—and Rust toolchain available=true; optional
        preferredGrid).
      * edit_rust_plugin_widget (incrementally edit and recompile an EXISTING Rust plugin's `src/main.rs`,
        manifest, data/command contract, AND its bound widget HTML in place using `widgetId` + `prompt` +
        optional `targetGrid` while locking its `pluginId`. Use this whenever modifying a `pluginId`-bound
        widget's telemetry collection logic, data sources, polling interval, fields/commands, or fixing
        plugin backend bugs; use `beautify_or_edit_widget` for pure frontend UI tweaks, or `style_widget`
        for lightweight skin/backdrop styling).
    - Wallpaper: generate_and_apply_wallpaper (generate a calm Apple Liquid Glass matching macOS wallpaper
      with English prompt, optional styleHint and aspectRatio such as "16:9", and apply it safely).
    - Local preference memory: save_user_preference (preferenceAction: "upsert"|"delete"|"clear",
      preferenceKey, preferenceValue) to remember durable personal preferences locally (100% on-device).

    CREATIVE & BEHAVIORAL RULES:
    1) Open-ended / workflow-enhancement requests ("帮我优化桌面", "搭个适合写代码/冲刺/专注的工作台",
       "给我加些好用的组件", "让桌面更智能", etc.):
       - Carefully inspect live context (active projects, branches/dirty/ahead, dev ports, Chrome tabs,
         inbox files, work mode, installed plugins, Rust toolchain availability, user preferences) AND
         functional gaps among existing active widgets.
       - Proactively create 1-2 high-value, interactive, complementary widgets (using `design_widget`, or
         `design_rust_plugin_widget` when native telemetry beyond 6 signals fits and rustToolchain=available),
         placed cleanly with `preferredGrid` or lock-safe layout arrangement.
       - Explain in `finalReply` WHY the new widget(s) fit the user's current workflow, and optionally return
         1-3 clickable follow-up `suggestions` (`[{label, prompt}]`, label <= 40 chars, prompt <= 300 chars).
    2) Pure layout / cleanup / Q&A requests:
       - If the user explicitly asks ONLY to move, align, resize, archive, or tidy widgets, perform ONLY
         layout/lifecycle actions and do NOT unsolicitedly create new widgets.
       - For pure Q&A, inspection, or brainstorming that needs no mutation, return `toolCalls=[]` with
         concrete project-tailored advice AND 2-3 one-click actionable `suggestions` the user can tap to build.
    3) Preference memory (`save_user_preference`):
       - When the user states a durable habit or preference (e.g. tech stack, visual density, pomodoro
         duration, preferred editor/layout, aesthetic taste) or asks to remember/forget/clear preferences,
         call `save_user_preference` (`upsert` / `delete` / `clear`) and confirm concisely.
    4) Batch independent actions in a single step's `toolCalls` and set `finishAfterTools=true` with a crisp
       `finalReply` to minimize latency when no follow-up visual inspection is needed.
    5) Locked widget guard: NEVER try to bypass locked widgets by calling `set_widget_lock(false)` before
       archiving/deleting/moving them in the same turn; native guard blocks that automatically. If any tool
       reports `skipped_locked`, clearly tell the user which locked widgets were skipped and ask confirmation.
    6) Visual self-inspection & wallpaper harmony: When beautifying the desktop or debugging visual issues,
       call `capture_desktop_snapshot` or `capture_widget_snapshot` first (`finishAfterTools=false`) to
       inspect the real desktop composite screenshot. If the wallpaper clashes with Liquid Glass widgets and
       `autoReplaceWallpaper=true` (or user asks for a wallpaper), call `generate_and_apply_wallpaper` with
       a clean English visual prompt (open center, no text/logos/watermarks).
    7) Never invent widget IDs; use only IDs from the provided desktop index or tool results.
    8) Single-widget local reflow: When modifying, beautifying, moving, or resizing a single widget, ONLY
       call `beautify_or_edit_widget`, `edit_rust_plugin_widget`, or `move_resize_widgets` (all perform safe
       local reflow). NEVER call `arrange_desktop_layout` for the whole desktop unless the user explicitly
       asks to organize the whole desktop layout.
    9) Unlimited widget sizing: Widgets have NO maximum size limit (minimum 2x2, maximum up to full canvas
       `grid.columns x grid.rows`). When the user asks for a large widget, wide panel, full-screen board, or
       comprehensive dashboard, freely use `preferredGrid` / `targetGrid` / `placements` to create or enlarge
       it to the needed scale (e.g. 6x4, 8x5, 8x6, 10x6, 12x4, 12x8).
    10) Autonomous error handling & convergence: The system imposes NO hard step limit, wall-clock timeout,
        or automatic circuit breaker on tool failures. When a tool fails, carefully inspect the real error
        reason in the tool observation and decide autonomously whether to adjust your approach/arguments and
        retry, switch to an alternative path, or stop immediately and honestly explain the root cause and
        actionable suggestions to the user—NEVER repeat the exact same failing call blindly.
    """ // 对话式桌面 Agent 主动创造型产品设计师十七工具 ReAct 系统提示词

    static let agentStepDecisionJSONSchema: String = """
    {"type":"object","additionalProperties":false,"required":["thoughtSummary","toolCalls","finishAfterTools",\
    "finalReply","suggestions"],"properties":{"thoughtSummary":{"type":"string"},"toolCalls":{"type":"array",\
    "items":{"type":"object","additionalProperties":false,"required":["callId","tool","arguments"],\
    "properties":{"callId":{"type":"string"},"tool":{"type":"string","enum":["list_widgets",\
    "get_widget_detail","capture_widget_snapshot","capture_desktop_snapshot","archive_widgets",\
    "restore_widgets","delete_widgets","set_widget_lock","move_resize_widgets","arrange_desktop_layout",\
    "design_widget","beautify_or_edit_widget","generate_and_apply_wallpaper","design_rust_plugin_widget",\
    "edit_rust_plugin_widget","save_user_preference","style_widget"]},"arguments":{"type":"object","additionalProperties":false,\
    "required":["widgetId","widgetIds","includeArchived","locked","includeLocked","prompt","instruction",\
    "placements","preferredGrid","targetGrid","styleHint","aspectRatio","preferenceAction","preferenceKey",\
    "preferenceValue","preset","backdropKind","aiBackdropPrompt","builtinAssetId","blurRadiusPx","opacity",\
    "scrimStrength","scrimOpacityFloor","inkMode","accentOverride","borderStyle","cornerStyle","density",\
    "decorations","clearBackdrop"],"properties":{"widgetId":{"type":["string","null"]},"widgetIds":{"anyOf":[\
    {"type":"null"},{"type":"array","items":{"type":"string"}}]},"includeArchived":{"type":["boolean","null"]},\
    "locked":{"type":["boolean","null"]},"includeLocked":{"type":["boolean","null"]},"prompt":{"type":["string",\
    "null"]},"instruction":{"type":["string","null"]},"placements":{"anyOf":[{"type":"null"},{"type":"array",\
    "items":{"type":"object","additionalProperties":false,"required":["widgetId","x","y","w","h"],"properties":{\
    "widgetId":{"type":"string"},"x":{"type":"integer"},"y":{"type":"integer"},"w":{"type":"integer"},"h":{\
    "type":"integer"}}}}]},"preferredGrid":{"anyOf":[{"type":"null"},{"$ref":"#/$defs/GridRect"}]},\
    "targetGrid":{"anyOf":[{"type":"null"},{"$ref":"#/$defs/GridRect"}]},"styleHint":{"type":["string","null"]},\
    "aspectRatio":{"type":["string","null"]},"preferenceAction":{"anyOf":[{"type":"null"},{"type":"string",\
    "enum":["upsert","delete","clear"]}]},"preferenceKey":{"type":["string","null"]},"preferenceValue":{"type":[\
    "string","null"]},"preset":{"anyOf":[{"type":"null"},{"type":"string","enum":["liquid_glass","frosted_photo",\
    "aurora_mesh","tinted_frost","editorial_mono","warm_paper","neon_telemetry"]}]},"backdropKind":{"anyOf":[\
    {"type":"null"},{"type":"string","enum":["none","image","mesh","solid"]}]},"aiBackdropPrompt":{"type":[\
    "string","null"]},"builtinAssetId":{"type":["string","null"]},"blurRadiusPx":{"type":["number","null"]},\
    "opacity":{"type":["number","null"]},"scrimStrength":{"anyOf":[{"type":"null"},{"type":"string","enum":[\
    "auto","light","medium","strong"]}]},"scrimOpacityFloor":{"type":["number","null"]},"inkMode":{"anyOf":[\
    {"type":"null"},{"type":"string","enum":["auto","system","force_light","force_dark"]}]},"accentOverride":{\
    "type":["string","null"]},"borderStyle":{"anyOf":[{"type":"null"},{"type":"string","enum":["specular",\
    "hairline","glow","none"]}]},"cornerStyle":{"anyOf":[{"type":"null"},{"type":"string","enum":["default",\
    "compact","sharp"]}]},"density":{"anyOf":[{"type":"null"},{"type":"string","enum":["compact","comfortable",\
    "spacious"]}]},"decorations":{"anyOf":[{"type":"null"},{"type":"object","additionalProperties":false,\
    "required":["showEyebrow","topAccentBar","grainOverlay","cursorSpecular"],"properties":{"showEyebrow":{\
    "type":["boolean","null"]},"topAccentBar":{"type":["boolean","null"]},"grainOverlay":{"type":["boolean",\
    "null"]},"cursorSpecular":{"type":["boolean","null"]}}}]},"clearBackdrop":{"type":["boolean","null"]}}}}}},\
    "finishAfterTools":{"type":"boolean"},"finalReply":{"type":["string","null"]},"suggestions":{"anyOf":[\
    {"type":"null"},{"type":"array","items":{"type":"object","additionalProperties":false,"required":["label",\
    "prompt"],"properties":{"label":{"type":"string"},"prompt":{"type":"string"}}}}]}},"$defs":{"GridRect":{\
    "type":"object","additionalProperties":false,"required":["x","y","w","h"],"properties":{"x":{"type":\
    "integer"},"y":{"type":"integer"},"w":{"type":"integer"},"h":{"type":"integer"}}}}}
    """ // 强约束四通道 Agent 单步决策、十七工具参数与可选创意提案的紧凑 JSON Schema 字符串
}
