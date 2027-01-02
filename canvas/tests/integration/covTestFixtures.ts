// 提供 cov 系列 Canvas UI 集成测试共享的强类型主题、网格、信号、小组件与插件夹具工厂。
import type {
  DevPortSignalItem,
  GridConfig,
  GridRect,
  InboxSignalItem,
  PlannerStatusPayload,
  ProjectSignalItem,
  RustPluginSummary,
  SandboxWidgetInstance,
  SchemaSpec,
  SchemaWidgetInstance,
  SignalsMap,
  SizeHint,
  ThemeState,
  WidgetAppearance,
} from "@bridge/types";

export const TEST_NOW_MS = 1_700_000_000_000; // 统一测试基准 Unix 毫秒时间戳
export const TEST_HASH = "a".repeat(64); // 符合 SHA-256 契约的 64 位小写十六进制测试哈希

/** 构造用于 UI 与样式测试的暗色常规动效系统主题夹具。 */
export function makeTestTheme(overrides?: Partial<ThemeState>): ThemeState {
  return {
    appearance: "dark",
    accentColor: "#0A84FF",
    wallpaperTone: "dark",
    wallpaperLuminance: 0.2,
    reducedTransparency: false,
    reducedMotion: false,
    ...overrides,
  };
}

/** 构造符合 GridConfig 契约的桌面标准 12x8 网格配置夹具。 */
export function makeTestGridConfig(overrides?: Partial<GridConfig>): GridConfig {
  return {
    columns: 12,
    rows: 8,
    cellGapPx: 16,
    safePaddingPx: 24,
    maxCoverageRatio: 0.5,
    ...overrides,
  };
}

/** 构造符合 DOMRect 结构的几何矩形测试桩。 */
export function makeTestRect(left: number, top: number, width: number, height: number): DOMRect {
  return {
    x: left,
    y: top,
    left,
    top,
    width,
    height,
    right: left + width,
    bottom: top + height,
    toJSON: () => ({}),
  };
}

/** 构造空全量 SignalsMap 并按需覆盖端口、收件或项目信号。 */
export function makeTestSignals(overrides?: {
  projects?: ProjectSignalItem[];
  ports?: DevPortSignalItem[];
  inbox?: InboxSignalItem[];
}): SignalsMap {
  return {
    "projects.recent": {
      items: overrides?.projects ?? [],
      updatedAt: TEST_NOW_MS,
    },
    "ports.listening": {
      items: overrides?.ports ?? [],
      updatedAt: TEST_NOW_MS,
    },
    "context.brief": {
      summary: "",
      workstreams: [],
      sourceMode: "rule",
      generatedAt: TEST_NOW_MS,
    },
    "inbox.recent": { items: overrides?.inbox ?? [], updatedAt: TEST_NOW_MS },
    "chrome.recent": { items: [], updatedAt: TEST_NOW_MS },
    "system.time": {
      now: TEST_NOW_MS,
      timezone: "Asia/Shanghai",
      isoDate: "2027-01-01",
    },
  };
}

/** 构造符合 SchemaWidgetInstance 契约的内置小组件测试夹具。 */
export function makeTestSchemaWidget(options: {
  id: string;
  title: string;
  spec: SchemaSpec;
  sizeHint?: SizeHint;
  grid?: GridRect;
  locked?: boolean;
  appearance?: WidgetAppearance | null;
  state?: Record<string, unknown>;
  pluginId?: string | null;
}): SchemaWidgetInstance {
  return {
    id: options.id,
    title: options.title,
    renderMode: "schema",
    source: "auto",
    status: "active",
    locked: options.locked ?? false,
    sizeHint: options.sizeHint ?? "M",
    grid: options.grid ?? { x: 0, y: 0, w: 4, h: 2 },
    priorityScore: 0.8,
    userPrompt: null,
    pluginId: options.pluginId ?? null,
    capabilities: { subscriptions: [], actions: [], storage: true },
    state: options.state ?? {},
    appearance: options.appearance,
    spec: options.spec,
    version: 1,
    createdAt: TEST_NOW_MS,
    updatedAt: TEST_NOW_MS,
    lastInteractedAt: TEST_NOW_MS,
  };
}

/** 构造符合 SandboxWidgetInstance 契约的沙箱微组件测试夹具。 */
export function makeTestSandboxWidget(id: string, title = "沙箱组件"): SandboxWidgetInstance {
  return {
    id,
    title,
    renderMode: "sandbox",
    source: "user_prompt",
    status: "active",
    locked: false,
    sizeHint: "M",
    grid: { x: 0, y: 0, w: 4, h: 2 },
    priorityScore: 0.8,
    userPrompt: "test",
    pluginId: null,
    capabilities: { subscriptions: [], actions: [], storage: false },
    state: {},
    sandbox: {
      bundleVersion: 1,
      html: "<div>sandbox</div>",
      cspProfile: "strict_no_network",
      auditedAt: TEST_NOW_MS,
      contentHash: TEST_HASH,
    },
    version: 1,
    createdAt: TEST_NOW_MS,
    updatedAt: TEST_NOW_MS,
    lastInteractedAt: TEST_NOW_MS,
  };
}

/** 构造符合 RustPluginSummary 契约的插件摘要测试夹具。 */
export function makeTestPlugin(
  id: string,
  overrides?: Partial<RustPluginSummary>,
): RustPluginSummary {
  return {
    id,
    name: "系统监控器",
    description: "采集本机指标",
    version: "1.0.0",
    buildKind: "rustc_single",
    source: "ai_generated",
    topics: ["plugin.sys.metrics"],
    permissions: {
      readSystemMetrics: true,
      readFilesystemPaths: [],
      networkLocalhost: false,
      spawnSubprocess: false,
    },
    intervalMs: 5000,
    approvalState: "approved",
    enabled: true,
    status: "running",
    executionEngine: "wasm",
    sourceHash: TEST_HASH,
    sourcePreview: null,
    lastError: null,
    lastSignalAt: null,
    createdAt: TEST_NOW_MS,
    updatedAt: TEST_NOW_MS,
    ...overrides,
  };
}

/** 构造符合 PlannerStatusPayload 契约的规划器状态载荷夹具。 */
export function makeTestPlannerStatus(
  overrides?: Partial<PlannerStatusPayload>,
): PlannerStatusPayload {
  return {
    state: "idle",
    requestId: null,
    targetWidgetId: null,
    message: null,
    errorCode: null,
    ...overrides,
  };
}

/** 构造符合 ProjectSignalItem 契约的活跃项目信号测试夹具。 */
export function makeTestProject(overrides?: Partial<ProjectSignalItem>): ProjectSignalItem {
  return {
    id: "proj-1",
    name: "SmartDesktop",
    rootPath: "/Users/dev/SmartDesktop",
    gitBranch: "main",
    dirtyCount: 3,
    aheadCount: 2,
    lastCommitMsg: "feat: init",
    lastCommitAt: TEST_NOW_MS,
    lastActiveAt: TEST_NOW_MS,
    heatScore: 0.85,
    activePorts: [3000, 5173, 8080],
    hasITermSession: true,
    linkedUrls: ["http://localhost:3000", "https://www.github.com/acme/repo"],
    preferredIde: null,
    ...overrides,
  };
}
