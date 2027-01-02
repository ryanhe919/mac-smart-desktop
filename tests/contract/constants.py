# 定义跨端契约校验与规范巡检测试使用的统一常量。

from __future__ import annotations

from pathlib import Path

CONTRACT_DIR: Path = Path(__file__).resolve().parent  # 契约测试套件所在目录路径
REPO_ROOT: Path = CONTRACT_DIR.parents[1]  # 仓库根目录路径
SCRIPTS_LIB_DIR: Path = REPO_ROOT / "scripts" / "lib"  # 仓库规范巡检模块目录路径

EXPECTED_SCHEMA_DRAFT: str = "https://json-schema.org/draft/2020-12/schema"  # 统一约定的 JSON Schema Draft 版本标识
EXPECTED_ID_PREFIX: str = "https://smartdesktop.local/schemas/"  # 共享契约 Schema 的统一命名空间前缀

BRIDGE_ENVELOPE_SCHEMA: str = "shared/protocol/bridge-envelope.schema.json"  # 桥接消息统一封包 Schema 相对路径
METHODS_SCHEMA: str = "shared/protocol/methods.schema.json"  # Web 到 Native RPC 方法契约 Schema 相对路径
EVENTS_SCHEMA: str = "shared/protocol/events.schema.json"  # Native 到 Web 事件推送契约 Schema 相对路径
WIDGET_SPEC_SCHEMA: str = "shared/widget-schema/widget-spec.schema.json"  # 小组件实例与规格 Schema 相对路径
CAPABILITIES_SCHEMA: str = "shared/widget-schema/capabilities.schema.json"  # 能力订阅与安全动作白名单 Schema 相对路径
THEME_TOKENS_SCHEMA: str = "shared/widget-schema/theme-tokens.schema.json"  # 主题状态与液态玻璃 Token Schema 相对路径
WIDGET_SCAFFOLD_SCHEMA: str = "shared/widget-schema/widget-scaffold.schema.json"  # 统一小组件与 Rust 插件脚手架 Schema 相对路径
PRESET_BUNDLE_SCHEMA: str = "shared/preset-schema/preset-bundle.schema.json"  # 桌面方案包 preset.json 契约 Schema 相对路径
SNAPSHOT_FIXTURE: str = "shared/fixtures/desktop-snapshot.fixture.json"  # 桌面权威状态快照确定性夹具路径
PRESET_BUNDLE_FIXTURE: str = "shared/fixtures/preset-bundle.fixture.json"  # 桌面方案包确定性夹具路径
WIDGET_SCAFFOLD_FIXTURE: str = "shared/fixtures/widget-scaffold.fixture.json"  # 统一小组件脚手架确定性夹具路径
ALL_SCHEMA_PATHS: tuple[str, ...] = (
    BRIDGE_ENVELOPE_SCHEMA, METHODS_SCHEMA, EVENTS_SCHEMA,
    WIDGET_SPEC_SCHEMA, CAPABILITIES_SCHEMA, THEME_TOKENS_SCHEMA, WIDGET_SCAFFOLD_SCHEMA, PRESET_BUNDLE_SCHEMA,
)  # 纳入全量合法性与引用解析校验的 8 个共享 Schema 路径列表
EXPECTED_SCHEMA_IDS: dict[str, str] = {
    BRIDGE_ENVELOPE_SCHEMA: "https://smartdesktop.local/schemas/protocol/bridge-envelope.schema.json",
    METHODS_SCHEMA: "https://smartdesktop.local/schemas/protocol/methods.schema.json",
    EVENTS_SCHEMA: "https://smartdesktop.local/schemas/protocol/events.schema.json",
    WIDGET_SPEC_SCHEMA: "https://smartdesktop.local/schemas/widget-schema/widget-spec.schema.json",
    CAPABILITIES_SCHEMA: "https://smartdesktop.local/schemas/widget-schema/capabilities.schema.json",
    THEME_TOKENS_SCHEMA: "https://smartdesktop.local/schemas/widget-schema/theme-tokens.schema.json",
    WIDGET_SCAFFOLD_SCHEMA: "https://smartdesktop.local/schemas/widget-schema/widget-scaffold.schema.json",
    PRESET_BUNDLE_SCHEMA: "https://smartdesktop.local/schemas/preset-schema/preset-bundle.schema.json",
}  # 每个共享 Schema 文件期望声明的唯一 $id 映射

EXPECTED_GRID_COLUMNS: int = 12  # 标准测试夹具桌面横向网格列数
EXPECTED_GRID_ROWS: int = 8  # 标准测试夹具桌面纵向网格行数
MAX_COVERAGE_RATIO: float = 0.38  # 桌面活跃组件允许的最大屏幕面积覆盖率
SHA256_HEX_PATTERN: str = r"^[a-f0-9]{64}$"  # 沙箱微组件内容 SHA-256 小写十六进制正则
EXPECTED_CSP_PROFILE: str = "strict_no_network"  # 沙箱微组件唯一允许的零外联 CSP 策略标识

EXPECTED_THEME_STATE_REF: str = "../widget-schema/theme-tokens.schema.json#/$defs/ThemeState"  # 事件 Schema 引用唯一主题状态定义的相对指针
LOCAL_THEME_STATE_REF: str = "#/$defs/ThemeState"  # 事件 Schema 内部复用主题状态定义的本地指针
EXPECTED_TIMESTAMP_REF: str = "./bridge-envelope.schema.json#/$defs/TimestampMs"  # 协议层统一毫秒时间戳定义的相对指针
EXPECTED_SIGNAL_TOPIC_REF: str = "../widget-schema/capabilities.schema.json#/$defs/SignalTopic"  # 协议层引用只读信号主题白名单的相对指针
EXPECTED_SAFE_ACTION_REF: str = "../widget-schema/capabilities.schema.json#/$defs/SafeAction"  # 协议层引用安全动作白名单的相对指针
EXPECTED_ERROR_CODE_REF: str = "./bridge-envelope.schema.json#/$defs/BridgeErrorCode"  # 协议层引用统一错误码定义的相对指针
EXPECTED_ASSISTANT_TOOL_REF: str = "./events.schema.json#/$defs/AssistantToolName"  # 方法契约跨文件引用对话助手工具枚举的相对指针
EXPECTED_STATE_SNAPSHOT_REF: str = "./events.schema.json#/$defs/StateSnapshot"  # 方法契约跨文件引用桌面权威状态快照的相对指针
EXPECTED_PLUGIN_ID_REF: str = "../widget-schema/capabilities.schema.json#/$defs/PluginId"  # 跨文件引用插件标识定义的相对指针
EXPECTED_PLUGIN_TOPIC_REF: str = "../widget-schema/capabilities.schema.json#/$defs/PluginSignalTopic"  # 跨文件引用插件信号主题定义的相对指针
EXPECTED_PLUGIN_COMMAND_REF: str = "../widget-schema/capabilities.schema.json#/$defs/PluginCommandName"  # 跨文件引用插件双向指令名定义的相对指针
EXPECTED_PLUGIN_PERMISSIONS_REF: str = "../widget-schema/capabilities.schema.json#/$defs/PluginPermissions"  # 跨文件引用插件权限清单定义的相对指针
EXPECTED_PLUGIN_SUMMARY_REF: str = "./events.schema.json#/$defs/RustPluginSummary"  # 方法契约跨文件引用插件摘要定义的相对指针
EXPECTED_RUST_TOOLCHAIN_REF: str = "./events.schema.json#/$defs/RustToolchainStatus"  # 方法契约跨文件引用工具链状态定义的相对指针
LOCAL_PLUGIN_SUMMARY_REF: str = "#/$defs/RustPluginSummary"  # 事件 Schema 内部复用插件摘要定义的本地指针
LOCAL_RUST_TOOLCHAIN_REF: str = "#/$defs/RustToolchainStatus"  # 事件 Schema 内部复用工具链状态定义的本地指针
LOCAL_PLUGIN_SIGNAL_DATA_REF: str = "#/$defs/PluginSignalData"  # 事件 Schema 内部复用插件信号帧定义的本地指针
LOCAL_PLUGIN_STATE_CHANGED_REF: str = "#/$defs/PluginStateChangedPayload"  # 事件 Schema 内部复用插件状态变更载荷的本地指针
LOCAL_PLUGIN_SIGNALS_MAP_REF: str = "#/$defs/PluginSignalsMap"  # 事件 Schema 内部复用插件信号映射表的本地指针

EXPECTED_RPC_METHODS: frozenset[str] = frozenset({
    "canvas.ready", "canvas.updateHitRegions", "canvas.enterHUD",
    "canvas.dismissHUD", "canvas.clearPlannerStatus", "canvas.reportLog",
    "widget.submitPrompt",
    "widget.updatePlacement",
    "widget.setLocked",
    "widget.updateState",
    "widget.updateAppearance",
    "widget.pickBackdropAsset",
    "widget.archive",
    "widget.restore",
    "widget.delete",
    "signal.refresh",
    "action.invoke",
    "assistant.sendMessage",
    "assistant.undoTurn",
    "assistant.resetSession",
    "plugin.list",
    "plugin.approve",
    "plugin.setEnabled",
    "plugin.remove",
    "plugin.scanLocal",
    "plugin.invokeCommand",
    "plugin.updateConfig",
    "plugin.getLogs",
    "plugin.rollback",
    "preset.exportWidgets",
})  # Web 到 Native 契约必须闭合的全部 30 个 RPC 方法名称集合

EXPECTED_EVENT_TOPICS: frozenset[str] = frozenset({
    "state.snapshot",
    "signal.updated",
    "planner.status",
    "window.modeChanged",
    "theme.updated",
    "assistant.progress",
    "canvas.command",
    "plugin.signalUpdated",
    "plugin.stateChanged",
})  # Native 到 Web 契约必须闭合的全部 9 个事件主题名称集合

EXPECTED_CANVAS_COMMANDS: frozenset[str] = frozenset({
    "open_drawer",
    "enter_edit_mode",
})  # Native 菜单栏下发至画布必须闭合的全部 2 个受控 UI 指令枚举集合

EXPECTED_ASSISTANT_TOOLS: frozenset[str] = frozenset({
    "list_widgets",
    "get_widget_detail",
    "capture_widget_snapshot",
    "capture_desktop_snapshot",
    "archive_widgets",
    "restore_widgets",
    "delete_widgets",
    "set_widget_lock",
    "move_resize_widgets",
    "arrange_desktop_layout",
    "design_widget",
    "beautify_or_edit_widget",
    "generate_and_apply_wallpaper",
    "design_rust_plugin_widget",
    "edit_rust_plugin_widget",
    "save_user_preference",
    "style_widget",
})  # 对话式桌面 Agent 必须闭合的全部 17 个正交原子工具枚举集合

EXPECTED_ASSISTANT_PROGRESS_PHASES: frozenset[str] = frozenset({
    "thinking",
    "thinking_delta",
    "tool_running",
    "tool_done",
    "tool_skipped",
    "tool_error",
    "ready",
    "error",
})  # 对话助手实时进度事件必须闭合的全部 8 个阶段枚举集合

EXPECTED_BRIDGE_ERROR_CODES: frozenset[str] = frozenset({
    "INVALID_PARAMS",
    "UNKNOWN_METHOD",
    "WIDGET_NOT_FOUND",
    "WIDGET_LOCKED",
    "LAYOUT_NO_SPACE",
    "CAPABILITY_DENIED",
    "ACTION_FORBIDDEN",
    "ACTION_FAILED",
    "LLM_UNAVAILABLE",
    "LLM_INVALID_OUTPUT",
    "RUST_TOOLCHAIN_MISSING",
    "PLUGIN_COMPILE_FAILED",
    "PLUGIN_AUDIT_FAILED",
    "PLUGIN_NOT_FOUND",
    "PLUGIN_NOT_RUNNING",
    "PLUGIN_COMMAND_TIMEOUT",
    "PLUGIN_COMMAND_FAILED",
    "PLUGIN_ROLLBACK_FAILED",
    "PRESET_INVALID_ARCHIVE",
    "PRESET_AUDIT_FAILED",
    "INTERNAL_ERROR",
})  # 跨端桥接协议必须闭合的全部 21 个机器可读错误码集合

TEMPLATE_ACTION_SPEC_DEFS: tuple[str, ...] = (
    "ProjectPodsSpec",
    "DevPortsSpec",
    "InboxDockSpec",
)  # 声明内置模板动作列表的 Schema 定义名称

FORBIDDEN_SHELL_ACTIONS: frozenset[str] = frozenset({
    "run_shell",
    "exec_shell",
    "execute_shell",
    "shell",
    "run_command",
    "bash",
    "zsh",
    "sh",
})  # 白名单动作契约严禁包含的任意 Shell 执行动作名称集合

DEF_STATE_SNAPSHOT: str = "StateSnapshot"  # 全量桌面快照定义名称
DEF_WIDGET_INSTANCE: str = "WidgetInstance"  # 小组件实例联合定义名称
DEF_SAFE_ACTION: str = "SafeAction"  # 安全动作联合定义名称
DEF_THEME_STATE: str = "ThemeState"  # 系统主题状态定义名称
DEF_TOKEN_MAP: str = "LiquidGlassTokenMap"  # 液态玻璃变量映射定义名称
DEF_SIGNAL_TOPIC: str = "SignalTopic"  # 只读信号主题枚举定义名称
DEF_ACTION_TYPE: str = "ActionType"  # 白名单安全动作枚举定义名称
DEF_SIGNALS_MAP: str = "SignalsMap"  # 快照信号字典定义名称
DEF_SIGNAL_UPDATED_PAYLOAD: str = "SignalUpdatedPayload"  # 增量信号推送载荷定义名称
DEF_PLANNER_STATUS_PAYLOAD: str = "PlannerStatusPayload"  # 规划器状态推送载荷定义名称
DEF_THEME_UPDATED_EVENT: str = "ThemeUpdatedEvent"  # 主题更新事件定义名称
DEF_BRIDGE_REQUEST: str = "BridgeRequest"  # 桥接请求封包定义名称
DEF_BRIDGE_EVENT: str = "BridgeEvent"  # 桥接事件封包定义名称
DEF_WIDGET_UPDATE_STATE_RESULT: str = "WidgetUpdateStateResult"  # 更新组件私有状态响应定义名称
DEF_SIGNAL_REFRESH_PARAMS: str = "SignalRefreshParams"  # 手动刷新信号请求参数定义名称
DEF_SIGNAL_REFRESH_RESULT: str = "SignalRefreshResult"  # 手动刷新信号响应定义名称
DEF_ACTION_INVOKE_PARAMS: str = "ActionInvokeParams"  # 触发安全动作请求参数定义名称
DEF_ASSISTANT_TOOL_NAME: str = "AssistantToolName"  # 对话助手十七个原子工具单一真源枚举定义名称
DEF_ASSISTANT_PROGRESS_PHASE: str = "AssistantProgressPhase"  # 对话助手八个实时进度阶段枚举定义名称
DEF_ASSISTANT_TOOL_CALL_SUMMARY: str = "AssistantToolCallSummary"  # 对话助手工具调用摘要定义名称
DEF_ASSISTANT_EXECUTION_STEP: str = "AssistantExecutionStep"  # 对话助手单步思考与执行轨迹定义名称
LOCAL_ASSISTANT_TOOL_CALL_SUMMARY_REF: str = "#/$defs/AssistantToolCallSummary"  # 步骤工具调用数组引用摘要结构的本地指针
LOCAL_ASSISTANT_EXECUTION_STEP_REF: str = "#/$defs/AssistantExecutionStep"  # 对话结果 steps 数组引用步进轨迹结构的本地指针
DEF_ASSISTANT_SUGGESTED_ACTION: str = "AssistantSuggestedAction"  # 对话助手气泡内一键创意提案动作定义名称
LOCAL_ASSISTANT_SUGGESTED_ACTION_REF: str = "#/$defs/AssistantSuggestedAction"  # AssistantSendMessageResult.suggestions 引用提案结构的本地指针
ASSISTANT_THINKING_DELTA_PHASE: str = "thinking_delta"  # 对话助手流式思考增量阶段枚举值
ASSISTANT_THINKING_MAX_LEN: int = 4000  # 思考过程片段与单步思考文本最大字符数
ASSISTANT_STEPS_MAX_ITEMS: int = 20  # 单轮对话结果允许返回的最大步进轨迹条数
ASSISTANT_STEP_MAX_INDEX: int = 20  # 步进轨迹与进度负载允许的最大步骤序号
ASSISTANT_STEP_MAX_LOGS: int = 20  # 单步长耗时工具允许记录的最大子步骤日志条数
ASSISTANT_STEP_MAX_DURATION_MS: int = 600_000  # 单步执行耗时允许的最大毫秒数
ASSISTANT_THINKING_MIN_SAMPLE: str = "思"  # 单字符合法思考文本正例样本
ASSISTANT_THINKING_MAX_SAMPLE: str = "想" * 4000  # 4000 字符边界合法思考文本正例样本
NEGATIVE_THINKING_OVER_MAX: str = "超" * 4001  # 4001 字符越界非法思考文本负例样本
ASSISTANT_STEP_TITLE_SAMPLE: str = "审视桌面并生成时间胶囊小组件"  # 合法执行步骤标题样本
ASSISTANT_STEP_THINKING_SAMPLE: str = "先检查现有网格空位，再按 Liquid Glass 规范构建沙箱。"  # 合法执行步骤思考文本样本
ASSISTANT_STEP_LOG_SAMPLE: str = "第 1 轮离屏审校 89 分，达标准入"  # 合法工具子步骤日志样本
ASSISTANT_STEP_DURATION_SAMPLE_MS: int = 1_450  # 合法单步执行耗时毫秒数样本
NEGATIVE_STEP_OVER_MAX_INDEX: int = 21  # 超出 0..20 上界的非法步骤序号负例
NEGATIVE_STEP_OVER_MAX_DURATION_MS: int = 600_001  # 超出 0..600000 上界的非法单步耗时毫秒负例
NEGATIVE_STEP_OVER_MAX_ITEMS: int = 21  # 超出 20 步上限的非法 steps 数组长度负例
NEGATIVE_STEP_OVER_MAX_LOGS: int = 21  # 超出 20 条上限的非法 logs 数组长度负例
ASSISTANT_MEMORY_TOOL_NAME: str = "save_user_preference"  # 对话助手第十五号脱敏偏好记忆工具名称
ASSISTANT_EDIT_RUST_PLUGIN_TOOL_NAME: str = "edit_rust_plugin_widget"  # 对话助手第十七号原地增量编辑 Rust 插件原子工具名称
ASSISTANT_EDIT_RUST_PLUGIN_SAMPLE_SUMMARY: str = "已基于现有源码增量重编 Rust 插件并更新绑定组件"  # 第十七号增量编辑插件工具正例摘要文本
SUGGESTION_MAX_ITEMS: int = 3  # 对话回复气泡允许返回的最大一键创意提案数量
SUGGESTION_LABEL_MAX_LEN: int = 40  # 单条创意提案胶囊标题最大字符数
SUGGESTION_PROMPT_MAX_LEN: int = 300  # 单条创意提案点击提交指令最大字符数
SUGGESTION_SAMPLE_LABEL: str = "添加番茄钟组件"  # 创意提案契约正例胶囊标题样本
SUGGESTION_SAMPLE_PROMPT: str = "帮我在桌面添加一个极简番茄钟交互组件"  # 创意提案契约正例点击指令样本
SUGGESTION_SAMPLE_SECOND_LABEL: str = "补齐构建监视器"  # 创意提案契约多条正例第二项标题
SUGGESTION_SAMPLE_SECOND_PROMPT: str = "创建一个监控本地开发端口与构建状态的小组件"  # 创意提案契约多条正例第二项指令
SUGGESTION_SAMPLE_THIRD_LABEL: str = "优化桌面布局"  # 创意提案契约多条正例第三项标题
SUGGESTION_SAMPLE_THIRD_PROMPT: str = "将现有未锁定组件按 4-4-4 Bento 布局整理整齐"  # 创意提案契约多条正例第三项指令
SUGGESTION_OVER_LIMIT_LABEL: str = "第四条超限提案"  # 创意提案超过三条上限安全负例标题
SUGGESTION_OVER_LIMIT_PROMPT: str = "尝试添加第四条超出契约限制的建议项"  # 创意提案超过三条上限安全负例指令
NEGATIVE_SUGGESTION_LONG_LABEL: str = "标" * 41  # 超过 40 字符上界的非法提案标题负例
NEGATIVE_SUGGESTION_LONG_PROMPT: str = "令" * 301  # 超过 300 字符上界的非法提案指令负例
ASSISTANT_MEMORY_SAMPLE_SUMMARY: str = "已记住用户偏好：极简深色高密度布局"  # 第十五号记忆工具正例摘要文本
DEF_ASSISTANT_PROGRESS_PAYLOAD: str = "AssistantProgressPayload"  # 对话助手实时进度事件载荷定义名称
DEF_ASSISTANT_SEND_MESSAGE_PARAMS: str = "AssistantSendMessageParams"  # 对话助手发送消息请求参数定义名称
DEF_ASSISTANT_SEND_MESSAGE_RESULT: str = "AssistantSendMessageResult"  # 对话助手发送消息响应结果定义名称
DEF_ASSISTANT_UNDO_TURN_RESULT: str = "AssistantUndoTurnResult"  # 对话助手整轮撤销响应结果定义名称
DEF_ASSISTANT_RESET_SESSION_RESULT: str = "AssistantResetSessionResult"  # 对话助手重置会话响应结果定义名称
DEF_CANVAS_COMMAND_NAME: str = "CanvasCommandName"  # 原生画布界面指令白名单枚举定义名称
DEF_CANVAS_COMMAND_PAYLOAD: str = "CanvasCommandPayload"  # 原生画布界面指令事件载荷定义名称
DEF_CANVAS_COMMAND_EVENT: str = "CanvasCommandEvent"  # 原生画布界面指令完整事件封包定义名称
EXPECTED_CANVAS_COMMAND_NAME_REF: str = "#/$defs/CanvasCommandName"  # CanvasCommandPayload 引用指令枚举的本地指针
EXPECTED_CANVAS_COMMAND_PAYLOAD_REF: str = "#/$defs/CanvasCommandPayload"  # CanvasCommandEvent 引用载荷的本地指针
CANVAS_COMMAND_TOPIC: str = "canvas.command"  # 原生向画布下发 UI 指令的事件主题名称
CANVAS_COMMAND_SAMPLE_TS_MS: int = 1_798_516_900_000  # 校验 canvas.command 正负例使用的固定毫秒时间戳
NEGATIVE_INVALID_CANVAS_COMMAND: str = "toggle_stealth"  # 应被 CanvasCommandName 拒绝的非法画布指令枚举负例
NEGATIVE_EXTRA_FIELD_KEY: str = "unexpectedField"  # 用于验证 additionalProperties:false 的非法额外字段键名
SWIFT_BRIDGE_RPC_MODELS_PATH: str = "macos/Sources/SmartDesktopCore/Domain/BridgeRPCModels.swift"  # Swift 桥接事件与画布指令枚举定义文件路径
SWIFT_BRIDGE_ROUTER_PATH: str = "macos/Sources/SmartDesktopApp/Bridge/BridgeRouter.swift"  # Swift 桥接事件生产者路由文件路径
CANVAS_BRIDGE_CONSTANTS_PATH: str = "canvas/src/bridge/constants.ts"  # 画布桥接事件与指令常量定义文件路径
CANVAS_VALIDATORS_PATH: str = "canvas/src/bridge/validators.ts"  # 画布唯一入站信任边界校验文件路径
CANVAS_DESKTOP_STATE_PATH: str = "canvas/src/store/useDesktopState.ts"  # 画布状态订阅与命令分发消费者文件路径
CANVAS_BRIDGE_EVENT_SYNC_PATH: str = "canvas/src/store/bridgeEventSync.ts"  # 画布桥接事件订阅同步模块文件路径
SWIFT_CANVAS_COMMAND_TOPIC_PATTERN: str = r'case\s+canvasCommand\s*=\s*"canvas\.command"'  # 匹配 Swift BridgeEventTopic 声明 canvas.command 的正则
SWIFT_CANVAS_COMMAND_ENUM_PATTERN: str = r"enum\s+CanvasCommandName\b[^{]*\{([^}]*)\}"  # 提取 Swift CanvasCommandName 枚举体源码的正则
SWIFT_ENUM_CASE_VALUE_PATTERN: str = r'case\s+\w+\s*=\s*"([^"]+)"'  # 提取 Swift 字符串枚举分支原始值的正则
SWIFT_PUSH_CANVAS_COMMAND_PATTERN: str = r"func\s+pushCanvasCommand\s*\([^)]*CanvasCommandName\)[^{]*\{[^}]*\.canvasCommand[^}]*CanvasCommandPayload\s*\(\s*command\s*:"  # 校验 Swift BridgeRouter.pushCanvasCommand 生产者闭环的正则
TS_CANVAS_COMMAND_TOPIC_PATTERN: str = r'CANVAS_COMMAND\s*:\s*"canvas\.command"'  # 校验画布常量声明 canvas.command 主题的正则
TS_CANVAS_COMMANDS_BLOCK_PATTERN: str = r"export\s+const\s+CANVAS_COMMANDS\s*=\s*\{([^}]*)\}"  # 提取画布 CANVAS_COMMANDS 常量体源码的正则
TS_OBJECT_STRING_ENTRY_PATTERN: str = r'([A-Z0-9_]+)\s*:\s*"([^"]+)"'  # 提取画布常量对象键名与字符串值的正则
TS_VALIDATOR_DISPATCH_PATTERN: str = r"case\s+BRIDGE_EVENT_TOPICS\.CANVAS_COMMAND\s*:\s*return\s+isCanvasCommandPayload\s*\("  # 校验画布入站边界拦截分发 canvas.command 的正则
TS_STATE_SUBSCRIBE_PATTERN: str = r"subscribe\s*\(\s*BRIDGE_EVENT_TOPICS\.CANVAS_COMMAND\s*,"  # 校验画布状态层订阅 canvas.command 事件的正则
TS_STATE_CASE_PREFIX: str = "case CANVAS_COMMANDS."  # 画布状态层 switch 消费 CANVAS_COMMANDS 分支的标准前缀

NEGATIVE_ASSISTANT_SESSION_ID: str = "sess-neg-01"  # 构造对话助手契约安全负例使用的会话标识
NEGATIVE_ASSISTANT_TURN_ID: str = "turn-neg-01"  # 构造对话助手契约安全负例使用的轮次标识
NEGATIVE_ASSISTANT_CALL_ID: str = "call-neg-01"  # 构造对话助手契约安全负例使用的工具调用标识
NEGATIVE_ASSISTANT_MESSAGE: str = "清理桌面多余组件"  # 构造对话助手契约安全负例使用的用户消息样本
NEGATIVE_ASSISTANT_REPLY: str = "已完成处理"  # 构造对话助手契约安全负例使用的回复文本样本
NEGATIVE_FORBIDDEN_TOOL_NAME: str = "run_shell"  # 应被 AssistantToolName 拒绝的非法 Shell 工具名负例
NEGATIVE_LOCKED_WIDGET_ID: str = "w-quick-note"  # 构造重复 confirmLockedIds 负例使用的锁定组件标识
NEGATIVE_OVER_MAX_VISUAL_SCORE: int = 101  # 超出 0..100 上界的非法视觉评分负例
NEGATIVE_OVER_MAX_STEP_INDEX: int = 99  # 超出 0..20 上界的非法进度步骤索引负例

JSON_POINTER_PREFIX: str = "#/"  # JSON Pointer 锚点前缀
DEFS_KEY: str = "$defs"  # JSON Schema Draft 2020-12 定义区键名
REF_KEY: str = "$ref"  # JSON Schema 引用键名

STANDARDS_MAX_FILE_LINES: int = 450  # 规范巡检单文件硬上限行数
STANDARDS_OVERFLOW_LINES: int = 451  # 用于触发文件长度违规测试的最小行数
CHECK_STANDARDS_PY: Path = SCRIPTS_LIB_DIR / "check_standards.py"  # 被测 Python 规范巡检脚本入口路径
SUBPROCESS_TIMEOUT_SECONDS: int = 15  # 规范巡检子进程单次执行超时秒数
RULE_HEADER_COMMENT: str = "HEADER_COMMENT"  # 规范巡检缺少文件头注释规则编码
RULE_BODY_COMMENT: str = "BODY_COMMENT"  # 规范巡检函数体注释规则编码
RULE_FILE_LENGTH: str = "FILE_LENGTH"  # 规范巡检单文件超长规则编码
RULE_LAYER_DEPENDENCY: str = "LAYER_DEPENDENCY"  # 规范巡检跨层依赖规则编码
RULE_FORBIDDEN_LOG: str = "FORBIDDEN_LOG"  # 规范巡检生产裸打印规则编码
RULE_STRESS_ISOLATION: str = "STRESS_ISOLATION"  # 规范巡检压测隔离规则编码

SAMPLE_SWIFT_CORE: str = "macos/Sources/SmartDesktopCore/Sample.swift"  # Swift 核心层测试样本相对路径
SAMPLE_SWIFT_APP: str = "macos/Sources/SmartDesktopApp/Sample.swift"  # Swift 应用壳测试样本相对路径
SAMPLE_SWIFT_TEST: str = "macos/Tests/SmartDesktopCoreTests/SampleTests.swift"  # Swift 测试目录样本相对路径
SAMPLE_TS_LAYOUT: str = "canvas/src/layout/sample.ts"  # 画布非桥接层 TS 测试样本相对路径
SAMPLE_TS_BRIDGE: str = "canvas/src/bridge/sample.ts"  # 画布桥接层 TS 测试样本相对路径
SAMPLE_TSX_WIDGET: str = "canvas/src/widgets/SampleCard.tsx"  # 画布 TSX 组件测试样本相对路径
SAMPLE_PY_TEST: str = "tests/contract/sample_case.py"  # Python 测试样本相对路径
SAMPLE_TEST_FAST_SH: str = "scripts/test-fast.sh"  # 日常快速测试脚本样本相对路径
SAMPLE_TEST_E2E_SH: str = "scripts/test-e2e-visual.sh"  # E2E 与视觉回归测试脚本样本相对路径
SAMPLE_CI_YML: str = ".github/workflows/ci.yml"  # 默认 CI 流水线样本相对路径
SAMPLE_STRESS_YML: str = ".github/workflows/stress-manual.yml"  # 手动压力测试工作流样本相对路径

ICON_DEFAULT_MODEL: str = "gemini-nano-banana-3"  # Nano Banana 3 默认应用图标生成模型标识
ICON_ENV_MODEL_VALUE: str = "gemini-nano-banana-env"  # 环境变量覆写模型名测试夹具
ICON_CLI_MODEL_VALUE: str = "gemini-nano-banana-cli"  # 命令行参数覆写模型名测试夹具
ICON_SAMPLE_PROMPT: str = "SmartDesktop Liquid Glass macOS App Icon"  # 图标生成请求体测试提示词
ICON_EXPECTED_MODALITIES: list[str] = ["IMAGE", "TEXT"]  # 图标生成接口预期响应模态列表
ICON_EXPECTED_ASPECT_RATIO: str = "1:1"  # 图标生成接口预期正方形宽高比
ICON_SAMPLE_RAW_BYTES: bytes = b"smartdesktop-icon-inline-bytes-fixture"  # 响应内联图像 Base64 解码预期字节流
ICON_VALID_PADDING_SIZE: int = 2048  # 构造合法图像魔数样本使用的填充字节长度
ICON_TOO_SMALL_PADDING_SIZE: int = 64  # 构造过小体积非法图像样本的字节长度
ICON_PNG_HEADER: bytes = b"\x89PNG\r\n\x1a\n"  # PNG 图像魔数前缀测试夹具
ICON_JPEG_HEADER: bytes = b"\xff\xd8\xff\xe0"  # JPEG 图像魔数前缀测试夹具
ICON_WEBP_HEADER: bytes = b"RIFF\x00\x00\x00\x00WEBP"  # WebP 图像魔数前缀测试夹具
ICON_INVALID_MAGIC_HEADER: bytes = b"GIF89a\x00\x00\x00\x00\x00\x00"  # 不受支持的非法图像魔数前缀夹具
ICON_DRY_RUN_FLAG: str = "--dry-run"  # 图标工具链仅打印配置不发起请求的演练参数

DEF_BRIDGE_ERROR_CODE: str = "BridgeErrorCode"  # 跨端共享机器可读错误码枚举定义名称
DEF_BRIDGE_ERROR_RESPONSE: str = "BridgeErrorResponse"  # 桥接错误响应封包定义名称
DEF_PLUGIN_ID: str = "PluginId"  # Rust 插件唯一标识符定义名称
DEF_PLUGIN_SIGNAL_TOPIC: str = "PluginSignalTopic"  # Rust 插件动态信号主题定义名称
DEF_PLUGIN_PERMISSIONS: str = "PluginPermissions"  # Rust 插件能力权限清单定义名称
DEF_RUST_TOOLCHAIN_STATUS: str = "RustToolchainStatus"  # 本机 Rust 工具链探测状态定义名称
DEF_RUST_PLUGIN_SUMMARY: str = "RustPluginSummary"  # Rust 插件权威元数据与运行摘要定义名称
DEF_PLUGIN_SIGNAL_DATA: str = "PluginSignalData"  # Rust 插件单帧遥测信号定义名称
DEF_PLUGIN_STATE_CHANGED_PAYLOAD: str = "PluginStateChangedPayload"  # 插件状态变更事件载荷定义名称
DEF_PLUGIN_SIGNAL_UPDATED_EVENT: str = "PluginSignalUpdatedEvent"  # 插件实时信号推送事件定义名称
DEF_PLUGIN_STATE_CHANGED_EVENT: str = "PluginStateChangedEvent"  # 插件状态变更推送事件定义名称
DEF_PLUGIN_LIST_RESULT: str = "PluginListResult"  # plugin.list 响应结果定义名称
DEF_PLUGIN_APPROVE_PARAMS: str = "PluginApproveParams"  # plugin.approve 请求参数定义名称
DEF_PLUGIN_APPROVE_RESULT: str = "PluginApproveResult"  # plugin.approve 响应结果定义名称
DEF_PLUGIN_SET_ENABLED_PARAMS: str = "PluginSetEnabledParams"  # plugin.setEnabled 请求参数定义名称
DEF_PLUGIN_SET_ENABLED_RESULT: str = "PluginSetEnabledResult"  # plugin.setEnabled 响应结果定义名称
DEF_PLUGIN_REMOVE_PARAMS: str = "PluginRemoveParams"  # plugin.remove 请求参数定义名称
DEF_PLUGIN_REMOVE_RESULT: str = "PluginRemoveResult"  # plugin.remove 响应结果定义名称
DEF_PLUGIN_SCAN_LOCAL_RESULT: str = "PluginScanLocalResult"  # plugin.scanLocal 响应结果定义名称
DEF_PLUGIN_COMMAND_NAME: str = "PluginCommandName"  # Rust 插件双向指令名定义名称
DEF_PLUGIN_INVOKE_COMMAND_PARAMS: str = "PluginInvokeCommandParams"  # plugin.invokeCommand 请求参数定义名称
DEF_PLUGIN_INVOKE_COMMAND_RESULT: str = "PluginInvokeCommandResult"  # plugin.invokeCommand 响应结果定义名称
DEF_PLUGIN_UPDATE_CONFIG_PARAMS: str = "PluginUpdateConfigParams"  # plugin.updateConfig 请求参数定义名称
DEF_PLUGIN_UPDATE_CONFIG_RESULT: str = "PluginUpdateConfigResult"  # plugin.updateConfig 响应结果定义名称
DEF_PLUGIN_GET_LOGS_PARAMS: str = "PluginGetLogsParams"  # plugin.getLogs 请求参数定义名称
DEF_PLUGIN_GET_LOGS_RESULT: str = "PluginGetLogsResult"  # plugin.getLogs 响应结果定义名称
DEF_PLUGIN_ROLLBACK_PARAMS: str = "PluginRollbackParams"  # plugin.rollback 请求参数定义名称
DEF_PLUGIN_ROLLBACK_RESULT: str = "PluginRollbackResult"  # plugin.rollback 响应结果定义名称
DEF_PLUGIN_EXECUTION_ENGINE: str = "PluginExecutionEngine"  # 插件双模执行引擎枚举定义名称
LOCAL_PLUGIN_EXECUTION_ENGINE_REF: str = "#/$defs/PluginExecutionEngine"  # RustPluginSummary.executionEngine 引用执行引擎枚举的本地指针
PLUGIN_EXECUTION_ENGINES: tuple[str, ...] = ("native", "wasm")  # ADR-0010 Phase 2 声明的合法插件执行引擎枚举值
NEGATIVE_PLUGIN_EXECUTION_ENGINE: str = "docker"  # 未声明的非法插件执行引擎枚举负例
NEGATIVE_WASM_TARGET_STRING: str = "true"  # 非布尔类型的非法 wasmTargetAvailable 负例

PLUGIN_SAMPLE_ID: str = "gpu-thermal"  # Rust 插件契约正例使用的合法插件标识
PLUGIN_SAMPLE_TOPIC: str = "plugin.gpu-thermal.metrics"  # Rust 插件契约正例使用的合法信号主题
PLUGIN_SAMPLE_COMMAND: str = "refresh_now"  # Stage 4 双向插件指令正例名称
PLUGIN_SAMPLE_COMMAND_SECOND: str = "set_threshold"  # Stage 4 第二条双向插件指令正例名称
PLUGIN_SAMPLE_SNAPSHOT_ID: str = "1798516905000-abcdef01"  # Stage 4 回滚快照标识正例
PLUGIN_SAMPLE_TIMEOUT_MS: int = 5_000  # Stage 4 双向指令超时毫秒正例
PLUGIN_SAMPLE_LOGS_LIMIT: int = 50  # Stage 4 日志拉取行数上限正例
PLUGIN_SAMPLE_DURATION_MS: int = 18  # Stage 4 双向指令响应耗时毫秒正例
PLUGIN_STAGE4_ERROR_CODES: tuple[str, ...] = (
    "PLUGIN_NOT_RUNNING",
    "PLUGIN_COMMAND_TIMEOUT",
    "PLUGIN_COMMAND_FAILED",
    "PLUGIN_ROLLBACK_FAILED",
)  # Stage 4 增量引入的 4 个双向插件运行与回滚错误码
NEGATIVE_PLUGIN_COMMAND_UPPERCASE: str = "RefreshNow"  # 含大写字母应被 PluginCommandName 拒绝的负例
NEGATIVE_PLUGIN_COMMAND_TOO_LONG: str = "a" + "b" * 32  # 超过 32 字符上限应被 PluginCommandName 拒绝的负例
NEGATIVE_PLUGIN_TIMEOUT_TOO_SMALL: int = 499  # 低于 500ms 下限的非法指令超时负例
NEGATIVE_PLUGIN_TIMEOUT_TOO_LARGE: int = 30_001  # 高于 30000ms 上限的非法指令超时负例
NEGATIVE_PLUGIN_LOGS_LIMIT_OVER_MAX: int = 201  # 超过 200 行上限的非法日志拉取条数负例
NEGATIVE_PLUGIN_PROTOCOL_VERSION: int = 3  # 未声明的非法协议版本号负例
NEGATIVE_PLUGIN_SNAPSHOT_COUNT_OVER_MAX: int = 11  # 超过 10 份上限的非法快照数量负例
PLUGIN_SAMPLE_SHA256: str = "a" * 64  # Rust 插件契约正例使用的 64 位小写 SHA-256 哈希
PLUGIN_SAMPLE_TS_MS: int = 1_798_516_905_000  # Rust 插件契约正负例使用的固定毫秒时间戳
PLUGIN_SAMPLE_INTERVAL_MS: int = 2_000  # Rust 插件契约正例使用的合法采样间隔毫秒数
PLUGIN_SAMPLE_INSTALL_HINT: str = "curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh"  # Rust 工具链缺失时的标准安装指引
PLUGIN_NEW_ERROR_CODES: tuple[str, ...] = (
    "RUST_TOOLCHAIN_MISSING",
    "PLUGIN_COMPILE_FAILED",
    "PLUGIN_AUDIT_FAILED",
    "PLUGIN_NOT_FOUND",
)  # ADR-0007 增量引入的 4 个 Rust 插件领域错误码
NEGATIVE_PLUGIN_ID_UPPERCASE: str = "GpuThermal"  # 含大写字母应被 PluginId 拒绝的负例
NEGATIVE_PLUGIN_ID_TRAVERSAL: str = "../escape"  # 含路径穿越应被 PluginId 拒绝的负例
NEGATIVE_PLUGIN_TOPIC_BAD_PREFIX: str = "system.gpu-thermal.metrics"  # 非 plugin 前缀应被 PluginSignalTopic 拒绝的负例
NEGATIVE_PLUGIN_TOPIC_UPPERCASE: str = "plugin.gpu-thermal.Metrics"  # 含大写字母应被 PluginSignalTopic 拒绝的负例
NEGATIVE_BRIDGE_ERROR_CODE: str = "PLUGIN_RUN_SHELL"  # 未声明错误码应被 BridgeErrorCode 拒绝的负例
RUST_TOOLCHAIN_VALID_SOURCES: tuple[str, ...] = (
    "bundled",
    "managed",
    "custom",
    "system",
    "none",
)  # ADR-0010 定义的本机 Rust 工具链全部 5 个合法来源层级
RUST_TOOLCHAIN_SAMPLE_DIAGNOSTIC: str = "检测到系统 rustc，但缺少 Xcode 命令行链接器（clang/SDK）。"  # 工具链不可用时合法诊断提示样例
NEGATIVE_TOOLCHAIN_SOURCE: str = "local"  # 非法工具链来源层级枚举负例
NEGATIVE_TOOLCHAIN_DIAGNOSTIC_OVERLONG: str = "d" * 501  # 超过 500 字符上限的工具链诊断文本负例

DEF_WIDGET_APPEARANCE: str = "WidgetAppearance"  # 单卡组件外观契约定义名称
DEF_WIDGET_STYLE_PRESET: str = "WidgetStylePreset"  # 七套组件视觉预设枚举定义名称
DEF_WIDGET_UPDATE_APPEARANCE_RESULT: str = "WidgetUpdateAppearanceResult"  # 更新组件外观响应定义名称
DEF_WIDGET_PICK_BACKDROP_RESULT: str = "WidgetPickBackdropAssetResult"  # 背景图资产采选响应定义名称
EXPECTED_WIDGET_STYLE_PRESETS: tuple[str, ...] = (
    "liquid_glass",
    "frosted_photo",
    "aurora_mesh",
    "tinted_frost",
    "editorial_mono",
    "warm_paper",
    "neon_telemetry",
)  # ADR-0011 声明的 7 套合法小组件视觉风格预设枚举
APPEARANCE_SAMPLE_ASSET_REF: str = "a1b2c3d4e5f60708_b22.webp"  # 合法预模糊背景图受控资产文件名样例
APPEARANCE_SAMPLE_DOMINANT_HEX: str = "#1C2E4A"  # 合法 6 位主色十六进制色值样例
APPEARANCE_SAMPLE_ACCENT_HEX: str = "#0A84FF"  # 合法 6 位强调色覆盖十六进制色值样例
APPEARANCE_SAMPLE_BLUR_PX: float = 22.0  # 合法默认背景高斯模糊半径像素
APPEARANCE_SAMPLE_OPACITY: float = 0.68  # 合法默认背景图片不透明度
APPEARANCE_SAMPLE_SCRIM_FLOOR: float = 0.25  # 合法护盾最小不透明度下限样例
APPEARANCE_SAMPLE_VIGNETTE: float = 0.65  # 合法默认背景方向渐晕强度
APPEARANCE_SAMPLE_AVG_LUMINANCE: float = 0.24  # 合法平均相对亮度光学元数据样例
APPEARANCE_SAMPLE_P90_LUMINANCE: float = 0.42  # 合法九十分位高光相对亮度光学元数据样例
APPEARANCE_SAMPLE_MESH_COLORS: list[str] = ["#1D4ED8", "#7C3AED", "#06B6D4"]  # 合法三色极光网格色团样例
APPEARANCE_SAMPLE_PROMPT: str = "Calm indigo northern lights bokeh"  # 合法 AI 氛围背景图提示词样例
NEGATIVE_SCRIM_OPACITY_FLOOR_TOO_LOW: float = 0.19  # 低于 0.20 硬下限的非法护盾不透明度负例
NEGATIVE_BLUR_RADIUS_OVER_MAX: float = 41.0  # 超过 40px 上限的非法模糊半径负例
NEGATIVE_OPACITY_TOO_LOW: float = 0.24  # 低于 0.25 下限的非法背景图不透明度负例
NEGATIVE_MESH_TOO_FEW_COLORS: list[str] = ["#1D4ED8"]  # 少于 2 色的非法极光网格色团负例
NEGATIVE_MESH_TOO_MANY_COLORS: list[str] = ["#1D4ED8", "#7C3AED", "#06B6D4", "#F59E0B"]  # 超过 3 色的非法极光网格色团负例

DEF_CANVAS_REPORT_LOG_REQUEST: str = "CanvasReportLogRequest"  # 画布运行日志上报请求契约定义名称
DEF_CANVAS_REPORT_LOG_RESULT: str = "CanvasReportLogResult"  # 画布运行日志上报响应契约定义名称
CANVAS_LOG_VALID_LEVELS: tuple[str, ...] = ("debug", "info", "warn", "error")  # 画布上报日志合法严重级别枚举集合
CANVAS_LOG_SAMPLE_SCOPE: str = "bridge.native"  # 画布上报日志正例作用域标识样本
CANVAS_LOG_SAMPLE_MESSAGE: str = "Failed parsing native response payload"  # 画布上报日志正例主消息样本
CANVAS_LOG_SAMPLE_DETAIL: str = '{"method":"canvas.ready"}'  # 画布上报日志正例附加明细样本
NEGATIVE_CANVAS_LOG_LEVEL: str = "fatal"  # 不在四档日志级别内的非法级别负例
NEGATIVE_CANVAS_LOG_OVERLONG_SCOPE: str = "s" * 65  # 超过 64 字符上限的非法作用域负例
NEGATIVE_CANVAS_LOG_OVERLONG_MESSAGE: str = "m" * 1025  # 超过 1024 字符上限的非法日志消息负例
NEGATIVE_CANVAS_LOG_OVERLONG_DETAIL: str = "d" * 2049  # 超过 2048 字符上限的非法日志明细负例

EXIT_OK: int = 0  # 契约校验全部通过时的退出码
EXIT_FAILURE: int = 1  # 契约校验发现缺陷时的退出码
