// 定义 L1-L4 创造型升级相关的画布单元测试常量（15 工具、提案校验、11 项沙箱原语与动态创意建议）。
import type { RustPluginSummary, SandboxWidgetInstance, StateSnapshot } from "@bridge/types";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";

/** 对话助手第 15/16 号工具与一键创意提案校验器单元测试常量集合。 */
export const CREATIVE_VALIDATOR_TEST_CONSTANTS = {
  EXPECTED_TOOL_COUNT: 17, // 对话助手契约闭合的全部 17 项正交原子工具总数
  MEMORY_TOOL_NAME: "save_user_preference", // 第 15 项本地偏好记忆原子工具名称
  STYLE_TOOL_NAME: "style_widget", // 第 16 项轻量组件视觉换肤原子工具名称
  MEMORY_PROGRESS_MSG: "正在更新本地个人偏好记忆…", // 偏好记忆工具合法实时进度提示文案
  MEMORY_TOOL_SUMMARY: "已记住偏好：深色高信息密度布局", // 偏好记忆工具合法摘要文本
  SUGGESTION_LABEL_MAX: 40, // 合法提案短标签最大字符长度
  SUGGESTION_PROMPT_MAX: 300, // 合法提案指令最大字符长度
  SUGGESTION_LABEL_OVER: 41, // 超出上限的非法提案短标签长度
  SUGGESTION_PROMPT_OVER: 301, // 超出上限的非法提案指令长度
  SAMPLE_SUGGESTIONS: [
    {
      label: "添加番茄钟",
      prompt: "帮我设计一个 Apple Liquid Glass 专注番茄钟小组件",
    },
    {
      label: "补齐端口看板",
      prompt: "基于本地监听端口创建一个服务健康监控卡片",
    },
    { label: "美化桌面布局", prompt: "按 4-4-4 Bento 规则整理并美化桌面布局" },
  ] as const, // 三条合法的一键创意提案测试正例
  FOURTH_SUGGESTION: {
    label: "第四条超限提案",
    prompt: "超出 3 条上限应被入站校验拒绝的提案",
  } as const, // 构造超过 3 条上限负例使用的第四条提案
} as const;

/** 沙箱 11 项 Liquid Glass 交互原语、强调色墨色与健康上报单元测试常量集合。 */
export const CREATIVE_SANDBOX_DOC_TEST_CONSTANTS = {
  INTERACTIVE_PRIMITIVE_CLASSES: [
    ".sd-btn",
    ".sd-btn-primary",
    ".sd-icon-btn",
    ".sd-input",
    ".sd-segmented",
    ".sd-segmented-btn",
    ".sd-segmented-btn--active",
    ".sd-row",
    ".sd-badge",
    ".sd-divider",
    ".sd-empty",
  ] as const, // 沙箱必须自动注入的全部 11 项 Liquid Glass 交互与排版原语类名
  ZERO_BACKDROP_RULE_FRAGMENT: "backdrop-filter: none; -webkit-backdrop-filter: none;", // 11 项原语共同强制关闭二次模糊的样式片段
  DARK_ACCENT_HEX: "#409CFF", // 暗色外观高亮度系统强调色样本
  LIGHT_ACCENT_HEX: "#0062CC", // 亮色外观深饱和系统强调色样本
  EXPECTED_DARK_ACCENT_INK: "#0F172A", // 亮强调色按钮前景深墨色预期值
  EXPECTED_LIGHT_ACCENT_INK: "#FFFFFF", // 深强调色按钮前景纯白色预期值
  INVALID_ACCENT_HEX: "not-a-hex", // 非法颜色输入回退纯白前景墨色样本
  HEALTH_MESSAGE_MARKER: '"sd:sandbox:health"', // 沙箱注入脚本包含运行期健康上报消息类型标记
  ERROR_LISTENER_MARKER: 'window.addEventListener("error"', // 沙箱脚本挂载全局脚本异常监听标记
  REJECTION_LISTENER_MARKER: 'window.addEventListener("unhandledrejection"', // 沙箱脚本挂载未捕获 Promise 拒绝监听标记
  THEME_INK_HOT_UPDATE_MARKER: "root.style.setProperty(CFG.inkVar,calcInk(accentHex))", // 沙箱 sd:theme 热更新实时重算前景墨色语句标记
  TYPOGRAPHY_MARGIN_RESET_RULE: "h1, h2, h3, h4, p, ul, ol { margin: 0; }", // 防止沙箱标题段落与列表默认外边距触发误报溢出的重置规则
  LIST_PADDING_RESET_RULE: "ul, ol { padding: 0; list-style: none; }", // 清除沙箱列表默认左缩进与项标的重置规则
  WIDGET_ROOT_RULE_PATTERN: /\.sd-widget-root\s*\{[^}]+\}/, // 匹配沙箱弹性全高根容器辅助类完整规则块的正则
  SCROLL_AREA_RULE_PATTERN: /\.sd-scroll\s*\{[^}]+\}/, // 匹配沙箱内部纵向滚动容器辅助类完整规则块的正则
  HEALTH_PROBE_ROOT_CFG_MARKER: '"rootSel":".sd-widget-root"', // 沙箱健康探针配置中注入 .sd-widget-root 选择器的序列化标记
  HEALTH_PROBE_OVERFLOW_FN_MARKER:
    "function isBoxOver(el){return !!el&&(el.scrollHeight>el.clientHeight+CFG.overflowTol||el.scrollWidth>el.clientWidth+CFG.overflowTol);}", // 沙箱健康探针通用容器纵向与横向溢出判定函数片段
  HEALTH_PROBE_ROOT_QUERY_MARKER: "var r=b&&b.querySelector(CFG.rootSel);", // 沙箱健康探针查询 .sd-widget-root 根容器节点的逻辑片段
  HEALTH_PROBE_OVERFLOW_EXPR_MARKER:
    "var isOverflowing=isBoxOver(b)||isBoxOver(document.documentElement)||isBoxOver(r);", // 沙箱健康探针联动检测 body、documentElement 与 .sd-widget-root 溢出的核心表达式
} as const;

/** 上下文感知动态 4 枚创意建议纯函数单元测试常量集合。 */
export const CONTEXTUAL_SUGGESTIONS_TEST_CONSTANTS = {
  EXPECTED_CHIP_COUNT: 4, // 任意桌面快照下稳定输出的不重复建议芯片总数
  FIXTURE_EXPECTED_LABELS: ["定制工作台", "Git 冲刺看板", "番茄钟与待办", "美化桌面布局"] as const, // 共享夹具默认状态（rustToolchain.available=false）推导出的 4 枚建议标签
  RUST_READY_EXPECTED_LABELS: [
    "定制工作台",
    "Git 冲刺看板",
    "Rust 硬件监控",
    "美化桌面布局",
  ] as const, // 本机 Rust 工具链就绪且无运行中硬件插件时推导出的 4 枚建议标签
  CLEAN_GIT_NO_RUST_LABELS: ["定制工作台", "服务健康看板", "番茄钟与待办", "美化桌面布局"] as const, // 无脏改分支且无 Rust 工具链时推导出的 4 枚建议标签
  CHROME_AND_TOOLBOX_LABELS: [
    "定制工作台",
    "Chrome 调研架",
    "开发者工具箱",
    "美化桌面布局",
  ] as const, // 已有服务看板与番茄钟且存在运行中硬件插件时推导出的 4 枚建议标签
  EMPTY_DESKTOP_LABELS: ["打造高效桌面", "专注番茄钟", "开发者工具箱", "美化桌面布局"] as const, // 全空实时信号且无 Rust 工具链时无重复槽位推导出的 4 枚建议标签
  SAMPLE_TS_MS: 1_798_516_900_000, // 构造自定义快照夹具使用的固定毫秒时间戳
  SAMPLE_HASH: "b".repeat(64), // 构造沙箱组件夹具使用的 64 位十六进制哈希
} as const;

/** 克隆共享桌面权威快照夹具用于上下文建议纯函数变体测试。 */
export function cloneBaseSnapshot(): StateSnapshot {
  return structuredClone(desktopSnapshotFixture as StateSnapshot);
}

/** 构造指定标题与标识的沙箱小组件用于验证动态建议去重避让逻辑。 */
export function makeCustomSandboxWidget(id: string, title: string): SandboxWidgetInstance {
  return {
    id,
    title,
    renderMode: "sandbox",
    source: "user_prompt",
    status: "active",
    locked: false,
    sizeHint: "S",
    grid: { x: 4, y: 0, w: 2, h: 2 },
    priorityScore: 0.8,
    userPrompt: title,
    capabilities: {
      subscriptions: ["system.time"],
      actions: [],
      storage: false,
    },
    state: {},
    version: 1,
    createdAt: CONTEXTUAL_SUGGESTIONS_TEST_CONSTANTS.SAMPLE_TS_MS,
    updatedAt: CONTEXTUAL_SUGGESTIONS_TEST_CONSTANTS.SAMPLE_TS_MS,
    lastInteractedAt: CONTEXTUAL_SUGGESTIONS_TEST_CONSTANTS.SAMPLE_TS_MS,
    sandbox: {
      bundleVersion: 1,
      html: "<div>ok</div>",
      cspProfile: "strict_no_network",
      auditedAt: CONTEXTUAL_SUGGESTIONS_TEST_CONSTANTS.SAMPLE_TS_MS,
      contentHash: CONTEXTUAL_SUGGESTIONS_TEST_CONSTANTS.SAMPLE_HASH,
    },
  };
}

/** 构造指定运行状态的硬件监控 Rust 插件摘要样本。 */
export function makeHardwarePluginSummary(status: RustPluginSummary["status"]): RustPluginSummary {
  return {
    id: "sys-cpu-temp",
    name: "CPU 温度监控",
    description: "采集本机 CPU 与内存硬件温度指标",
    version: "1.0.0",
    buildKind: "rustc_single",
    source: "ai_generated",
    topics: ["plugin.sys-cpu-temp.metrics"],
    permissions: {
      readSystemMetrics: true,
      readFilesystemPaths: [],
      networkLocalhost: false,
      spawnSubprocess: false,
    },
    intervalMs: 2000,
    approvalState: status === "running" ? "approved" : "pending",
    enabled: status === "running",
    status,
    sourceHash: CONTEXTUAL_SUGGESTIONS_TEST_CONSTANTS.SAMPLE_HASH,
    sourcePreview: "fn main() {}",
    lastError: null,
    lastSignalAt: null,
    createdAt: CONTEXTUAL_SUGGESTIONS_TEST_CONSTANTS.SAMPLE_TS_MS,
    updatedAt: CONTEXTUAL_SUGGESTIONS_TEST_CONSTANTS.SAMPLE_TS_MS,
  };
}
