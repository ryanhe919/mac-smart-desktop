// 定义与 shared/widget-schema 及信号快照契约对齐的组件、能力、主题与信号类型。
import type { WidgetAppearance } from "./appearanceTypes";
import type {
  APPEARANCES,
  BRIDGE_ERROR_CODES,
  PLANNER_STATES,
  SIGNAL_TOPICS,
  WALLPAPER_TONES,
  WINDOW_MODES,
} from "./constants";
import type { PluginSignalsMap, RustPluginSummary, RustToolchainStatus } from "./pluginTypes";

export type * from "./appearanceTypes";
export type * from "./pluginTypes";

/** Unix Epoch 毫秒整型时间戳。 */
export type TimestampMs = number;

/** 跨端共享的机器可读错误码联合类型。 */
export type BridgeErrorCode = (typeof BRIDGE_ERROR_CODES)[number];

/** 可订阅只读本地信号主题联合类型。 */
export type SignalTopic = (typeof SIGNAL_TOPICS)[number];

/** 桌面窗口双态模式联合类型。 */
export type WindowMode = (typeof WINDOW_MODES)[number];

/** macOS 系统深浅外观联合类型。 */
export type Appearance = (typeof APPEARANCES)[number];

/** 桌面壁纸感知色调联合类型。 */
export type WallpaperTone = (typeof WALLPAPER_TONES)[number];

/** 自动规划器执行状态联合类型。 */
export type PlannerState = (typeof PLANNER_STATES)[number];

/** 原生外观、壁纸感知与无障碍主题状态载荷。 */
export interface ThemeState {
  appearance: Appearance;
  accentColor: string;
  wallpaperTone: WallpaperTone;
  wallpaperLuminance: number;
  reducedTransparency: boolean;
  reducedMotion: boolean;
}

/** Apple Liquid Glass 契约规定的 19 个 CSS 变量名称联合类型。 */
export type LiquidGlassTokenName =
  | "--sd-glass-bg"
  | "--sd-glass-bg-subtle"
  | "--sd-glass-bg-elevated"
  | "--sd-glass-blur"
  | "--sd-glass-saturate"
  | "--sd-glass-specular-border"
  | "--sd-glass-inner-glow"
  | "--sd-glass-shadow"
  | "--sd-text-primary"
  | "--sd-text-secondary"
  | "--sd-accent"
  | "--sd-success"
  | "--sd-warning"
  | "--sd-danger"
  | "--sd-radius-outer"
  | "--sd-radius-inner"
  | "--sd-radius-pill"
  | "--sd-font-sans"
  | "--sd-font-mono";

/** Apple Liquid Glass 19 项标准 CSS 变量键值映射表。 */
export type LiquidGlassTokenMap = Record<LiquidGlassTokenName, string>;

/** 桌面画布网格行列与安全留白配置。 */
export interface GridConfig {
  columns: number;
  rows: number;
  cellGapPx: number;
  safePaddingPx: number;
  maxCoverageRatio: number;
}

/** 组件在桌面网格中的 0-based 矩形坐标。 */
export interface GridRect {
  x: number;
  y: number;
  w: number;
  h: number;
}

/** 规划器与 AI 生成进度事件载荷。 */
export interface PlannerStatusPayload {
  state: PlannerState;
  requestId: string | null;
  targetWidgetId: string | null;
  message: string | null;
  errorCode: BridgeErrorCode | null;
}

/** 白名单允许的 6 种安全原生动作名称联合类型。 */
export type ActionType =
  | "open_project_editor"
  | "open_in_iterm2"
  | "open_in_chrome"
  | "reveal_in_finder"
  | "quick_look_file"
  | "copy_text";

/** 单个小组件声明的只读订阅、插件订阅、双向命令、动作与私有存储能力清单。 */
export interface WidgetCapabilities {
  subscriptions: SignalTopic[];
  pluginSubscriptions?: string[];
  pluginCommands?: string[];
  actions: ActionType[];
  storage: boolean;
}

/** 强类型白名单安全原生动作联合体。 */
export type SafeAction =
  | { type: "open_project_editor"; projectPath: string; editorId?: string }
  | { type: "open_in_iterm2"; directoryPath: string }
  | { type: "open_in_chrome"; url: string }
  | { type: "reveal_in_finder"; filePath: string }
  | { type: "quick_look_file"; filePath: string }
  | { type: "copy_text"; text: string };

/** 小组件语义色调联合类型。 */
export type SemanticTone = "neutral" | "accent" | "success" | "warning" | "danger";

/** 小组件来源分类联合类型。 */
export type WidgetSource = "auto" | "user_prompt";

/** 小组件生命周期状态联合类型。 */
export type WidgetStatus = "active" | "archived";

/** 供自动排版引擎使用的组件尺寸档位联合类型。 */
export type SizeHint = "S" | "M" | "L" | "XL";

/** 活跃项目舱模板配置。 */
export interface ProjectPodsSpec {
  schemaVersion: 1;
  template: "project_pods";
  config: {
    maxItems: number;
    showGitDiff: boolean;
    showPorts: boolean;
    showITermBadge: boolean;
    actions: Array<"open_project_editor" | "open_in_iterm2" | "open_in_chrome">;
  };
}

/** 本地服务端口雷达模板配置。 */
export interface DevPortsSpec {
  schemaVersion: 1;
  template: "dev_ports";
  config: {
    maxItems: number;
    showFramework: boolean;
    showProjectLink: boolean;
    actions: Array<"open_in_chrome" | "copy_text" | "open_in_iterm2">;
  };
}

/** 上下文工作流简报模板配置。 */
export interface ContextBriefSpec {
  schemaVersion: 1;
  template: "context_brief";
  config: {
    maxWorkstreams: number;
    showRefreshButton: boolean;
  };
}

/** 临时下载与截图收件浮岛模板配置。 */
export interface InboxDockSpec {
  schemaVersion: 1;
  template: "inbox_dock";
  config: {
    maxItems: number;
    kinds: Array<"download" | "screenshot">;
    showThumbnails: boolean;
    actions: Array<"quick_look_file" | "reveal_in_finder" | "copy_text">;
  };
}

/** 轻量速记便签模板配置。 */
export interface QuickNoteSpec {
  schemaVersion: 1;
  template: "quick_note";
  config: {
    placeholder: string;
    monospace: boolean;
    copyable: boolean;
  };
}

/** 通用声明式积木节点联合类型。 */
export type BlockNode =
  | {
      type: "stack";
      direction: "vertical" | "horizontal";
      gap?: "xs" | "sm" | "md";
      children: BlockNode[];
    }
  | { type: "header"; title: string; subtitle?: string; icon?: string }
  | { type: "metric"; label: string; value: string; unit?: string; tone?: SemanticTone }
  | {
      type: "list";
      emptyText?: string;
      maxItems?: number;
      items: Array<{
        id: string;
        title: string;
        subtitle?: string;
        badge?: string;
        badgeTone?: SemanticTone;
        action?: SafeAction;
      }>;
    }
  | { type: "badge"; text: string; tone?: SemanticTone }
  | { type: "progress"; label?: string; value: number; max?: number; tone?: SemanticTone }
  | {
      type: "button_row";
      buttons: Array<{
        label: string;
        icon?: string;
        variant?: "primary" | "secondary" | "ghost";
        action: SafeAction;
      }>;
    }
  | { type: "markdown"; content: string };

/** 通用积木树声明式模板配置。 */
export interface BlocksSpec {
  schemaVersion: 1;
  template: "blocks";
  root: BlockNode;
}

/** Schema 模式支持的全部组件规格联合类型。 */
export type SchemaSpec =
  | ProjectPodsSpec
  | DevPortsSpec
  | ContextBriefSpec
  | InboxDockSpec
  | QuickNoteSpec
  | BlocksSpec;

/** 隔离沙箱微组件包元数据契约。 */
export interface SandboxMetadata {
  bundleVersion: 1;
  html: string;
  cspProfile: "strict_no_network";
  auditedAt: TimestampMs;
  contentHash: string;
}

/** 所有小组件共享的基础属性字段定义。 */
export interface WidgetBaseProperties {
  id: string;
  title: string;
  source: WidgetSource;
  status: WidgetStatus;
  locked: boolean;
  sizeHint: SizeHint;
  grid: GridRect;
  priorityScore: number;
  userPrompt: string | null;
  pluginId?: string | null;
  capabilities: WidgetCapabilities;
  state: Record<string, unknown>;
  appearance?: WidgetAppearance | null | undefined;
  version: number;
  createdAt: TimestampMs;
  updatedAt: TimestampMs;
  lastInteractedAt: TimestampMs;
}

/** Schema 声明式渲染模式小组件实例。 */
export interface SchemaWidgetInstance extends WidgetBaseProperties {
  renderMode: "schema";
  spec: SchemaSpec;
}

/** 沙箱隔离渲染模式小组件实例。 */
export interface SandboxWidgetInstance extends WidgetBaseProperties {
  renderMode: "sandbox";
  sandbox: SandboxMetadata;
}

/** 桌面或历史抽屉中的完整小组件实例联合类型。 */
export type WidgetInstance = SchemaWidgetInstance | SandboxWidgetInstance;

/** 单个活跃代码项目的本地感知信号条目。 */
export interface ProjectSignalItem {
  id: string;
  name: string;
  rootPath: string;
  gitBranch: string | null;
  dirtyCount: number;
  aheadCount: number;
  lastCommitMsg: string | null;
  lastCommitAt: TimestampMs | null;
  lastActiveAt: TimestampMs;
  heatScore: number;
  activePorts: number[];
  hasITermSession: boolean;
  linkedUrls: string[];
  preferredIde: string | null;
}

/** 近期活跃项目集合信号载荷。 */
export interface ProjectsRecentData {
  items: ProjectSignalItem[];
  updatedAt: TimestampMs;
}

/** 单个本机监听开发服务端口条目。 */
export interface DevPortSignalItem {
  port: number;
  pid: number;
  processName: string;
  framework: string | null;
  url: string;
  cwd: string | null;
  projectId: string | null;
  projectName: string | null;
}

/** 本机监听端口集合信号载荷。 */
export interface PortsListeningData {
  items: DevPortSignalItem[];
  updatedAt: TimestampMs;
}

/** 上下文简报中的单条工作流线索。 */
export interface ContextWorkstreamItem {
  title: string;
  detail: string;
  projectId: string | null;
  filePath: string | null;
}

/** 工作流上下文简报信号载荷。 */
export interface ContextBriefData {
  summary: string;
  workstreams: ContextWorkstreamItem[];
  sourceMode: "rule" | "local_llm" | "cloud_llm";
  generatedAt: TimestampMs;
}

/** 下载或截图收件浮岛中的单个文件条目。 */
export interface InboxSignalItem {
  id: string;
  name: string;
  path: string;
  kind: "download" | "screenshot";
  sizeBytes: number;
  fileExtension: string;
  thumbnailUrl: string | null;
  addedAt: TimestampMs;
}

/** 近期临时收件文件集合信号载荷。 */
export interface InboxRecentData {
  items: InboxSignalItem[];
  updatedAt: TimestampMs;
}

/** Chrome 近期活跃标签页条目。 */
export interface ChromeTabSignalItem {
  id: string;
  title: string;
  url: string;
  domain: string;
  projectId: string | null;
  lastVisitedAt: TimestampMs;
}

/** Chrome 近期标签集合信号载荷。 */
export interface ChromeRecentData {
  items: ChromeTabSignalItem[];
  updatedAt: TimestampMs;
}

/** 本地系统时间与日期信号载荷。 */
export interface SystemTimeData {
  now: TimestampMs;
  timezone: string;
  isoDate: string;
}

/** 以原始 SignalTopic 为键的全量信号映射表。 */
export interface SignalsMap {
  "projects.recent": ProjectsRecentData;
  "ports.listening": PortsListeningData;
  "context.brief": ContextBriefData;
  "inbox.recent": InboxRecentData;
  "chrome.recent": ChromeRecentData;
  "system.time": SystemTimeData;
}

/** 原生侧下发的桌面完整权威状态快照。 */
export interface StateSnapshot {
  grid: GridConfig;
  windowMode: WindowMode;
  theme: ThemeState;
  plannerStatus: PlannerStatusPayload;
  widgets: WidgetInstance[];
  archivedWidgets: WidgetInstance[];
  signals: SignalsMap;
  plugins: RustPluginSummary[];
  pluginSignals: PluginSignalsMap;
  rustToolchain: RustToolchainStatus;
  generatedAt: TimestampMs;
}
