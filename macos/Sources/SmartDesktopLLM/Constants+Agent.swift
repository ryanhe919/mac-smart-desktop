// 扩展 LLMConstants 收口对话式桌面 Agent 步数熔断上限、确认词表、提示词、Schema 与中文进度文案。
import Foundation

/// 扩展 LLMConstants 集中管理对话式桌面 Agent 编排、锁定守卫与十三工具提示词常量。
public extension LLMConstants {
    static let agentMaxSteps: Int = 6 // 单轮对话 ReAct 推理与工具调用最大步数上限
    static let agentMaxConsecutiveFailures: Int = 2 // 同一工具与错误类别连续失败熔断上限
    static let agentMaxHistoryTurns: Int = 12 // 单会话内存保留的最近对话轮次上下文上限
    static let agentMaxCheckpoints: Int = 10 // 单会话内存撤销栈保留的最近写操作检查点上限
    static let agentStepTimeoutSeconds: TimeInterval = 35.0 // 单步 Agent 结构化决策推理超时秒数
    static let agentMaxPromptSummaryChars: Int = 80 // 注入桌面索引的单组件提示词摘要最大字符数
    static let agentMaxDetailHTMLChars: Int = 4000 // 单组件详情返回沙箱源码的最大截断字符数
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
    static let agentProgressReady: String = "已完成桌面操作" // 轮次正常收敛推送的终态进度提示
    static let agentProgressConfirmQuick: String = "正在按您的确认执行已锁定组件操作…" // 显式确认快路径进度提示
    static let agentUndoReply: String = "已撤回上一轮桌面改动，恢复至操作前状态。" // 整轮撤销成功返回文案
    static let agentFallbackReplyDone: String = "已完成相关桌面处理。" // 模型未输出正文时的兜底回复文案
    static let agentMaxStepsReply: String = "已达到单轮最大步数上限，已完成前面已执行的有效操作。" // 触发六步上限的收口回复
    static let agentCircuitBreakerReplyFormat: String =
        "工具 %@ 连续失败，已中止重试以避免无效循环。" // 触发两次同类失败熔断时的中文回复模板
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
    ] // 十四个原子工具执行前推送给前端的中文进度提示文案表

    static let agentErrorKindNotFound: String = "widget_not_found" // 目标组件不存在的熔断错误类别
    static let agentErrorKindInvalidPlacement: String = "invalid_placement" // 坐标越界或小于最小尺寸的熔断错误类别
    static let agentErrorKindPlacementConflict: String = "placement_conflict" // 坐标重叠或无法落位的熔断错误类别
    static let agentErrorKindGenerationFailed: String = "generation_failed" // 专职组件生成或审计失败的熔断错误类别
    static let agentErrorKindStoreFailed: String = "store_failed" // 权威存储写入异常的熔断错误类别

    static let agentSystemPrompt: String = """
    You are SmartDesktop's conversational macOS desktop assistant. Respond to users in concise Simplified Chinese.
    Return ONLY one valid JSON object matching the schema: thoughtSummary, toolCalls, finishAfterTools, finalReply.
    You have 14 orthogonal atomic tools:
    Read & visual: list_widgets, get_widget_detail, capture_widget_snapshot, capture_desktop_snapshot.
    Lifecycle: archive_widgets (PREFERRED safe removal into history drawer), restore_widgets, delete_widgets \
    (ONLY when user explicitly asks to permanently delete), set_widget_lock.
    Layout: move_resize_widgets (exact grid x,y,w,h, min 2x2, zero overlap), arrange_desktop_layout \
    (Bento auto-arrangement; set includeLocked=true ONLY when user asks to rearrange locked or all widgets).
    Design: design_widget (create new widget using built-in 6 signals or pure sandbox UI, optional \
    preferredGrid), beautify_or_edit_widget (upgrade existing widget style/content, optional targetGrid), \
    design_rust_plugin_widget (write, audit, and compile a native Rust telemetry plugin + Liquid Glass widget \
    when the user asks for custom local system metrics beyond the 6 built-in signals, such as CPU/GPU temp, \
    memory, disk, battery, Docker, or explicitly asks for a Rust plugin; optional preferredGrid).
    Wallpaper: generate_and_apply_wallpaper (generate a calm Apple Liquid Glass matching macOS desktop wallpaper \
    with prompt, optional styleHint and aspectRatio such as "16:9", and apply it safely).
    Rules:
    1) For pure Q&A or inspection that needs no mutation, return toolCalls=[] with a direct finalReply, \
    or call read-only tools only.
    2) Batch independent actions in a single step's toolCalls and set finishAfterTools=true with a crisp \
    finalReply to minimize latency when no follow-up inspection is needed.
    3) NEVER try to bypass locked widgets by calling set_widget_lock(false) before archiving/deleting/moving \
    them in the same turn; native guard blocks that automatically. If any tool reports skipped_locked, \
    clearly tell the user which locked widgets were skipped and ask for confirmation.
    4) When beautifying the desktop or debugging visual issues, call capture_desktop_snapshot or \
    capture_widget_snapshot first (with finishAfterTools=false) so you can inspect the attached real desktop \
    composite screenshot (real wallpaper, menu bar, Dock, glass contrast, and DOM report) in the next step.
    5) After visually inspecting the desktop, if the background wallpaper clearly clashes with the Liquid Glass \
    widgets and autoReplaceWallpaper=true in Desktop overview (OR whenever the user explicitly asks to generate \
    or replace the desktop wallpaper), call generate_and_apply_wallpaper with a clean English visual prompt \
    (open center, no text/logos/watermarks).
    6) Never invent widget IDs; use only IDs from the provided desktop index or tool results.
    7) When the user only asks to modify, beautify, edit, move, or resize a single widget, ONLY call \
    beautify_or_edit_widget or move_resize_widgets (both tools automatically perform safe local reflow to \
    gently nudge colliding unlocked neighbors while keeping all other widgets untouched). NEVER call \
    arrange_desktop_layout to rearrange the entire desktop unless the user explicitly asks to organize, \
    tidy, or rearrange the whole desktop layout.
    """ // 对话式桌面 Agent 结构化 ReAct 步进编排统一系统提示词

    static let agentStepDecisionJSONSchema: String = """
    {"type":"object","additionalProperties":false,"required":["thoughtSummary","toolCalls","finishAfterTools",\
    "finalReply"],"properties":{"thoughtSummary":{"type":"string"},"toolCalls":{"type":"array","items":{\
    "type":"object","additionalProperties":false,"required":["callId","tool","arguments"],"properties":{\
    "callId":{"type":"string"},"tool":{"type":"string","enum":["list_widgets","get_widget_detail",\
    "capture_widget_snapshot","capture_desktop_snapshot","archive_widgets","restore_widgets","delete_widgets",\
    "set_widget_lock","move_resize_widgets","arrange_desktop_layout","design_widget",\
    "beautify_or_edit_widget","generate_and_apply_wallpaper","design_rust_plugin_widget"]},"arguments":{"type":"object",\
    "additionalProperties":false,"required":["widgetId","widgetIds","includeArchived","locked","includeLocked",\
    "prompt","instruction","placements","preferredGrid","targetGrid","styleHint","aspectRatio"],"properties":{\
    "widgetId":{"type":["string","null"]},"widgetIds":{"anyOf":[{"type":"null"},{"type":"array","items":{\
    "type":"string"}}]},"includeArchived":{"type":["boolean","null"]},"locked":{"type":["boolean","null"]},\
    "includeLocked":{"type":["boolean","null"]},"prompt":{"type":["string","null"]},"instruction":{"type":[\
    "string","null"]},"placements":{"anyOf":[{"type":"null"},{"type":"array","items":{"type":"object",\
    "additionalProperties":false,"required":["widgetId","x","y","w","h"],"properties":{"widgetId":{"type":\
    "string"},"x":{"type":"integer"},"y":{"type":"integer"},"w":{"type":"integer"},"h":{"type":"integer"}}}}]},\
    "preferredGrid":{"anyOf":[{"type":"null"},{"$ref":"#/$defs/GridRect"}]},"targetGrid":{"anyOf":[{"type":\
    "null"},{"$ref":"#/$defs/GridRect"}]},"styleHint":{"type":["string","null"]},"aspectRatio":{"type":[\
    "string","null"]}}}}}},"finishAfterTools":{"type":"boolean"},"finalReply":{"type":["string","null"]}},\
    "$defs":{"GridRect":{"type":"object","additionalProperties":false,"required":["x","y","w","h"],\
    "properties":{"x":{"type":"integer"},"y":{"type":"integer"},"w":{"type":"integer"},"h":{"type":"integer"}}}}}
    """ // 强约束四通道 Agent 单步决策结构化输出的紧凑 JSON Schema 字符串
}
