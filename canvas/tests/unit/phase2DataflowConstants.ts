// 定义 Phase 2 前端渲染性能、热区变更过滤、快照去重与沙箱首载去重单测常量。
import type {
  HitRegion,
  PluginExecutionEngine,
  RustPluginSummary,
  SandboxWidgetInstance,
  ThemeState,
} from "@bridge/types";
import type { SandboxAppearanceSyncPayload } from "@design-system/widgetAppearance";

/** Phase 2 前端渲染与数据流单测共享夹具常量集合。 */
export const PHASE2_DATAFLOW_CONSTANTS = {
  STYLE_VOLATILE_OLD: "opacity: 1; --sd-ptr-x: 12px; --sd-tilt-x: 1deg", // 仅高频追光与微倾变量变更前的内联样式文本
  STYLE_VOLATILE_NEW: "opacity: 1; --sd-ptr-x: 84px; --sd-ptr-y: 42px; --sd-tilt-y: -2deg", // 仅高频追光与微倾变量变更后的内联样式文本
  STYLE_NON_VOLATILE_NEW: "opacity: 0.65; --sd-ptr-x: 84px", // 含非易变样式变更后的内联样式文本
  CLASS_ATTR_NAME: "class", // 触发调度但不重绑 ResizeObserver 的类名属性名
  STYLE_ATTR_NAME: "style", // 样式属性名
  HIT_REGION_RECT: { x: 20, y: 30, width: 240, height: 140 } as HitRegion, // 热区与玻璃卡片共享测试几何矩形
  CARD_RECT_LEFT: 100, // 玻璃卡片测试视口横坐标
  CARD_RECT_TOP: 80, // 玻璃卡片测试视口纵坐标
  CARD_RECT_WIDTH: 300, // 玻璃卡片测试宽度像素值
  CARD_RECT_HEIGHT: 200, // 玻璃卡片测试高度像素值
  POINTER_FRAMES: [
    { x: 140, y: 120 },
    { x: 190, y: 150 },
    { x: 250, y: 190 },
  ] as readonly { readonly x: number; readonly y: number }[], // 连续多帧 pointermove 视口坐标序列
  POINTER_POST_RESIZE: { x: 220, y: 160 }, // 窗口 resize 后触发重新测量的指针视口坐标
  SANDBOX_WIDGET_ID: "w-p2-sandbox-01", // 沙箱宿主与零重渲染测试组件标识
  SANDBOX_WIDGET_TITLE: "Phase 2 Sandbox", // 沙箱宿主测试组件标题
  SANDBOX_CONTENT_HASH: "abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789", // 沙箱测试固定 64 位摘要
  SANDBOX_HTML: '<div class="sd-widget-root"><span>P2</span></div>', // 沙箱测试最小合规片段
  TOKEN_EXTRACT_REGEX: /var TOKEN="([^"]+)"/, // 从 srcDoc 提取信道令牌的正则表达式
  SANDBOX_POINTER_WARMUP_FRAMES: 1, // 激活 M2 合成层单次建层的预热 sd:pointer 帧数
  SANDBOX_POINTER_FRAME_COUNT: 5, // 验证 WidgetHost 稳态零重渲染的连续 sd:pointer 帧数
  SANDBOX_POINTER_STEP_PX: 15, // 连续 sd:pointer 帧横纵坐标递进步长像素
  SYSTEM_TIME_NEXT_MS: 1_798_516_860_000, // 模拟每秒推送的下一个 system.time 毫秒时间戳
  SYSTEM_TIME_NEXT_ISO: "2026-12-30", // 模拟下一个 system.time ISO 日期
  SYSTEM_TIME_ZONE: "Asia/Shanghai", // 模拟 system.time 时区标识
  BATCH_WIDGET_IDS: ["w-project-pods", "w-dev-ports", "w-quick-note"] as readonly string[], // 批量外观撤销测试目标组件标识列表
  SNAPSHOT_TIMESTAMP_BASE: 1_798_520_000_000, // 批量外观撤销模拟返回快照递增基准时间戳
  SNAPSHOT_TIMESTAMP_STEP: 100, // 批量外观撤销模拟快照时间戳步长
  MOCK_AI_BACKDROP_PROMPT: "warm sunset glow", // Mock 背景图 AI 生成提示词
  INITIAL_WIDGET_STATE: { counter: 1 } as Record<string, unknown>, // 沙箱首载去重初始组件状态
  UPDATED_WIDGET_STATE: { counter: 2 } as Record<string, unknown>, // 沙箱状态实质变更后的状态对象
  INITIAL_PLUGIN_CONFIG: { refreshSec: 5 } as Record<string, unknown>, // 沙箱首载去重初始插件配置
  TEST_TIMESTAMP_MS: 1_798_516_800_000, // 沙箱夹具固定创建与审计时间戳
  PLUGIN_ID: "p2-thermal", // 插件结构等价回归测试插件标识
  PLUGIN_NAME_V1: "Thermal Monitor", // 插件初始展示名称
  PLUGIN_NAME_V2: "Thermal Monitor Pro", // 插件变更后展示名称
  PLUGIN_TOPIC: "plugin.p2-thermal.metrics", // 插件结构等价回归测试信号主题
  PLUGIN_HASH: "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef", // 插件测试 64 位源码哈希
  TOOLCHAIN_RUSTC_V1: "rustc 1.84.0", // 工具链初始版本字符串
  TOOLCHAIN_RUSTC_V2: "rustc 1.85.0", // 工具链变更后版本字符串
  TOOLCHAIN_DIAGNOSTIC_NEW: "wasm32-wasip1 target installed", // 工具链变更后诊断信息文本
} as const;

/** Phase 2 沙箱主题与外观同步测试夹具。 */
export const PHASE2_THEME_FIXTURES: {
  readonly DARK: ThemeState;
  readonly LIGHT: ThemeState;
  readonly APPEARANCE_SYNC: SandboxAppearanceSyncPayload;
} = {
  DARK: {
    appearance: "dark",
    accentColor: "#0A84FF",
    wallpaperTone: "dark",
    wallpaperLuminance: 0.22,
    reducedTransparency: false,
    reducedMotion: false,
  },
  LIGHT: {
    appearance: "light",
    accentColor: "#007AFF",
    wallpaperTone: "light",
    wallpaperLuminance: 0.82,
    reducedTransparency: false,
    reducedMotion: false,
  },
  APPEARANCE_SYNC: {
    preset: "liquid_glass",
    cardInk: "light",
    hasBackdrop: false,
    density: "comfortable",
    cssVars: { "--sd-widget-accent": "#0A84FF" },
  },
};

/** 构造用于 Phase 2 零重渲染与首载去重单测的沙箱小组件实例。 */
export function makePhase2SandboxWidget(
  state: Record<string, unknown> = PHASE2_DATAFLOW_CONSTANTS.INITIAL_WIDGET_STATE,
): SandboxWidgetInstance {
  return {
    id: PHASE2_DATAFLOW_CONSTANTS.SANDBOX_WIDGET_ID,
    title: PHASE2_DATAFLOW_CONSTANTS.SANDBOX_WIDGET_TITLE,
    renderMode: "sandbox",
    source: "user_prompt",
    status: "active",
    locked: false,
    sizeHint: "M",
    grid: { x: 4, y: 0, w: 4, h: 2 },
    priorityScore: 0.9,
    userPrompt: "phase 2 perf test",
    capabilities: {
      subscriptions: ["system.time"],
      actions: ["copy_text"],
      storage: true,
    },
    state,
    version: 1,
    createdAt: PHASE2_DATAFLOW_CONSTANTS.TEST_TIMESTAMP_MS,
    updatedAt: PHASE2_DATAFLOW_CONSTANTS.TEST_TIMESTAMP_MS,
    lastInteractedAt: PHASE2_DATAFLOW_CONSTANTS.TEST_TIMESTAMP_MS,
    sandbox: {
      bundleVersion: 1,
      html: PHASE2_DATAFLOW_CONSTANTS.SANDBOX_HTML,
      cspProfile: "strict_no_network",
      auditedAt: PHASE2_DATAFLOW_CONSTANTS.TEST_TIMESTAMP_MS,
      contentHash: PHASE2_DATAFLOW_CONSTANTS.SANDBOX_CONTENT_HASH,
    },
  };
}

/** 构造用于验证插件引擎与元数据全量结构等价检测的 RustPluginSummary 夹具。 */
export function makePhase2PluginSummary(
  executionEngine: PluginExecutionEngine,
  name: string = PHASE2_DATAFLOW_CONSTANTS.PLUGIN_NAME_V1,
): RustPluginSummary {
  return {
    id: PHASE2_DATAFLOW_CONSTANTS.PLUGIN_ID,
    name,
    description: "Monitors system thermals",
    version: "1.0.0",
    buildKind: "rustc_single",
    source: "ai_generated",
    topics: [PHASE2_DATAFLOW_CONSTANTS.PLUGIN_TOPIC],
    permissions: {
      readSystemMetrics: true,
      readFilesystemPaths: [],
      networkLocalhost: false,
      spawnSubprocess: false,
    },
    intervalMs: 2_000,
    approvalState: "pending",
    enabled: false,
    status: "pending_approval",
    sourceHash: PHASE2_DATAFLOW_CONSTANTS.PLUGIN_HASH,
    sourcePreview: "fn main() {}",
    lastError: null,
    lastSignalAt: null,
    createdAt: PHASE2_DATAFLOW_CONSTANTS.TEST_TIMESTAMP_MS,
    updatedAt: PHASE2_DATAFLOW_CONSTANTS.TEST_TIMESTAMP_MS,
    snapshotCount: 0,
    executionEngine,
  };
}
