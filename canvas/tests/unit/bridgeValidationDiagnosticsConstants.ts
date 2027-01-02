// 定义 Bridge 契约校验失败字段级诊断回归单元测试使用的常量夹具与预期诊断文案。
import { BRIDGE_CONSTANTS } from "@bridge/constants";

/** Bridge 字段级诊断单元测试使用的样本标识、越界数值与预期诊断片段常量集合。 */
export const BRIDGE_DIAGNOSTICS_TEST_CONSTANTS = {
  REQUEST_ID_1: "sd-req-1", // 首个原生 RPC 请求关联编号
  REQUEST_ID_2: "sd-req-2", // 第二个原生 RPC 请求关联编号
  SESSION_ID: "sess-diag-01", // 对话助手诊断测试会话标识
  TURN_ID: "turn-diag-01", // 对话助手诊断测试轮次标识
  PROMPT_TEXT: "帮我检查桌面组件", // 对话助手端到端诊断测试用户消息
  VALID_REPLY: "已完成桌面状态检查。", // 合法对话助手回复正文
  PLUGIN_ID: "agent-office", // 复现超长描述诊断的 Rust 插件标识符
  PLUGIN_NAME: "Agent Office", // 复现用插件展示名称
  PLUGIN_VERSION: "0.1.0", // 复现用插件语义化版本号
  PLUGIN_TOPIC: "plugin.agent-office.status", // 复现用插件合法信号主题
  PLUGIN_DESC_VALID: "展示本地 Agent 工作站实时状态", // 合法长度插件功能描述
  PLUGIN_DESC_OVERFLOW_LEN: 244, // 触发 240 字符上限诊断的插件描述超长长度
  PLUGIN_DESC_MAX_LEN: BRIDGE_CONSTANTS.MAX_ASSISTANT_UNDO_REPLY_LENGTH, // 插件描述字段允许的最大字符上限（240）
  REPLY_OVERFLOW_LEN: BRIDGE_CONSTANTS.MAX_ASSISTANT_REPLY_LENGTH + 1, // 触发回复长度上限诊断的超长字符数（2001）
  TOOLCHAIN_DIAG_OVERFLOW_LEN: BRIDGE_CONSTANTS.MAX_TOOLCHAIN_DIAGNOSTIC_LENGTH + 1, // 触发工具链诊断文本上限的超长字符数（501）
  STEP_DURATION_OVERFLOW_MS: BRIDGE_CONSTANTS.MAX_ASSISTANT_STEP_DURATION_MS + 1, // 触发单步耗时上限诊断的越界毫秒数（600001）
  PLUGIN_INTERVAL_TOO_SMALL_MS: 100, // 低于最小采样周期下限 500ms 的越界测试值
  VALID_PLUGIN_INTERVAL_MS: 2_000, // 合法插件采样周期毫秒数
  VALID_SHA256: "b2c3d4e5f60718293a4b5c6d7e8f901234567890abcdef1234567890abcdef12", // 合法 64 位小写十六进制源码哈希
  VALID_SOURCE_PREVIEW: "fn main() {}", // 合法插件源码预览片段
  VALID_TS_MS: 1_798_800_000_000, // 合法毫秒时间戳样本
  NEGATIVE_TS_MS: -1, // 触发非负整数越界诊断的负时间戳值
  NEGATIVE_EVENT_TS_MS: -5, // 触发事件顶层 ts 越界诊断的负时间戳值
  STEP_INDEX_ZERO: 0, // 单步执行轨迹首条步骤索引
  INVALID_GRID_NEGATIVE_X: -1, // 触发网格矩形非法诊断的负横坐标
  INVALID_GRID_ZERO_W: 0, // 触发网格矩形非法诊断的零宽度
  VALID_GRID_Y: 0, // 网格纵坐标测试值
  VALID_GRID_H: 2, // 网格高度跨度测试值
  INVALID_SURFACE_OPACITY: 2.5, // 超出 0.6..1.4 上限的表面透明度乘数
  FILL_CHAR: "a", // 构造定长超限测试字符串的填充字符
  UNEXPECTED_TOP_KEY: "debugTrace", // 触发 unexpected keys 诊断的未知顶层键名
  UNEXPECTED_APPEARANCE_KEY: "extraMeta", // 触发 widget.updateAppearance 未知键诊断的键名
  INVALID_PHASE: "streaming", // 触发 assistant.progress 阶段枚举非法诊断的值
  INVALID_ACCENT_COLOR: "blue", // 触发 theme.updated 十六进制色值非法诊断的值
  INVALID_SIGNAL_TOPIC: "unknown.topic", // 触发 signal.refresh 主题枚举非法诊断的值
  INVALID_ENVELOPE_KIND: "invalid-kind", // 触发顶层封包 kind 非法诊断的值
  UNKNOWN_EVENT_TOPIC: "custom.unknown", // 触发未知事件主题诊断的主题名
  SYSTEM_TIME_TZ: "Asia/Shanghai", // 合法 system.time 信号时区
  SYSTEM_TIME_ISO_DATE: "2026-12-29", // 合法 system.time 信号日期
  PROGRESS_MSG: "正在分析状态", // 合法 assistant.progress 提示文案
  CONFLICT_ERROR_MSG: "mutually exclusive error", // 构造 ok=true 且携带 error 的冲突封包错误文案
  MISSING_WIDGET_FIXTURE_ERROR: "Expected at least one widget in snapshot fixture", // 快照夹具缺失首个组件时的测试前置断言文案
  EXPECTED_PLUGIN_DESC_PATH: "snapshot.plugins[0](agent-office).description", // 复现插件超长描述的预期精确字段路径
  EXPECTED_PLUGIN_DESC_REASON:
    "snapshot.plugins[0](agent-office).description: length 244 > max 240", // 复现插件超长描述的预期完整诊断文案
  EXPECTED_EVENT_PLUGIN_DESC_REASON:
    "payload.plugins[0](agent-office).description: length 244 > max 240", // plugin.stateChanged 事件超长描述的预期完整诊断文案
  EXPECTED_UNEXPECTED_KEYS_REASON: "unexpected keys: [debugTrace]", // assistant.sendMessage 多余键的预期诊断文案
  EXPECTED_REPLY_OVERFLOW_REASON: "reply: length 2001 > max 2000", // assistant.sendMessage 回复超长的预期诊断文案
  EXPECTED_STEP_DURATION_REASON: "steps[0].durationMs: out of range (600001, expected 0..600000)", // assistant.sendMessage 单步耗时越界的预期诊断文案
  EXPECTED_WIDGET_GRID_REASON: "widgets[0](w-project-pods).grid: invalid rect", // StateSnapshot 首个组件网格非法的预期诊断文案
  EXPECTED_EVENT_WIDGET_GRID_REASON: "payload.widgets[0](w-project-pods).grid: invalid rect", // state.snapshot 事件首个组件网格非法的预期诊断文案
  EXPECTED_TOOLCHAIN_DIAG_REASON: "rustToolchain.diagnostic: length 501 > max 500", // 工具链诊断字段超长的预期诊断文案
  EXPECTED_REFRESH_TOPIC_REASON: 'refreshedTopics[0]: invalid value "unknown.topic"', // signal.refresh 非法主题的预期诊断文案
  EXPECTED_PLUGIN_INTERVAL_REASON:
    "plugins[0](agent-office).intervalMs: out of range (100, expected 500..3600000)", // plugin.list 插件采样间隔越界的预期诊断文案
  EXPECTED_APPEARANCE_OPACITY_REASON:
    "widget.appearance.surfaceOpacity: out of range (2.5, expected 0.6..1.4)", // widget.updateAppearance 透明度越界的预期诊断文案
  EXPECTED_APPEARANCE_EXTRA_KEY_REASON: "unexpected keys: [extraMeta]", // widget.updateAppearance 多余顶层键的预期诊断文案
  EXPECTED_PROGRESS_PHASE_REASON: 'payload.phase: invalid value "streaming"', // assistant.progress 阶段非法的预期诊断文案
  EXPECTED_SIGNAL_NOW_REASON: "payload.data.now: out of range (-1, expected >= 0)", // signal.updated 时间戳为负的预期诊断文案
  EXPECTED_THEME_ACCENT_REASON: "payload.accentColor: invalid hex color", // theme.updated 强调色格式非法的预期诊断文案
  EXPECTED_NULL_ENVELOPE_REASON: "expected object, got null", // 顶层非对象封包的预期诊断文案
  EXPECTED_INVALID_KIND_REASON: 'kind: invalid value "invalid-kind"', // 顶层非法 kind 封包的预期诊断文案
  EXPECTED_MUTUAL_EXCLUSIVE_REASON: "unexpected error field when ok=true", // 响应封包 ok 与 error 互斥冲突的预期诊断文案
  EXPECTED_UNKNOWN_TOPIC_REASON: 'topic: unknown topic "custom.unknown"', // 未知事件主题封包的预期诊断文案
  EXPECTED_NEGATIVE_EVENT_TS_REASON: "ts: out of range (-5, expected >= 0)", // 事件封包负时间戳的预期诊断文案
} as const;
