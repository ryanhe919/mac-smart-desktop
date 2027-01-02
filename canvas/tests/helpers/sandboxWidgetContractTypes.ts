// 定义 ADR-0014 统一沙箱小组件挂载句柄、窗口运行时接口与契约测试套件选项类型。
import type { LiquidGlassTokenMap, ThemeState } from "@bridge/types";

/** 沙箱内 window.SmartDesktop.storage.getEnvelope 返回的版本化存储信封结构。 */
export interface SandboxStorageEnvelope {
  schemaVersion: number;
  data: Record<string, unknown>;
  updatedAt: number;
}

/** 沙箱内 window.SmartDesktop.ui 公开的安全视图辅助工具集合类型。 */
export interface SandboxWidgetUiApi {
  escapeHtml: (text: unknown) => string;
  escapeAttr: (text: unknown) => string;
  setText: (root: ParentNode | null, selector: string, text: unknown) => Element | null;
  setViewMode: (
    root: ParentNode | null,
    mode: "loading" | "content" | "error",
    errorMessage?: string | null,
  ) => void;
  renderEmpty: (container: Element | null, message: unknown) => HTMLDivElement | null;
  renderError: (container: Element | null, message: unknown) => HTMLDivElement | null;
  showBanner: (
    root: ParentNode | null,
    message: unknown,
    tone?: "accent" | "success" | "warning",
  ) => Element | null;
}

/** 沙箱内 defineWidget 回调接收的运行时上下文接口类型。 */
export interface SandboxWidgetRuntimeCtx {
  id: string;
  root: HTMLElement | null;
  defaultState: Record<string, unknown>;
  storageSchemaVersion: number;
  signals: Record<string, unknown>;
  getState: () => Record<string, unknown>;
  setState: (nextState: Record<string, unknown>) => Record<string, unknown>;
  getViewData: (key: string) => unknown;
  setViewData: (key: string, value: unknown) => void;
  getConfig: () => Record<string, unknown>;
  action: (type: string, payload?: Record<string, unknown>) => void;
  render: () => void;
  invoke: (
    command: string,
    params?: Record<string, unknown>,
    opts?: { timeoutMs?: number },
  ) => Promise<unknown>;
}

/** 沙箱内挂载的受控 window.SmartDesktop SDK 对象接口类型。 */
export interface SandboxSmartDesktopApi {
  subscribe: (topic: string, cb: (payload: unknown) => void) => () => void;
  storage: {
    get: () => Record<string, unknown>;
    set: (patch: Record<string, unknown>) => void;
    getEnvelope: (
      schemaVersion: number,
      defaultData?: Record<string, unknown>,
    ) => SandboxStorageEnvelope;
    setEnvelope: (schemaVersion: number, data: Record<string, unknown>) => SandboxStorageEnvelope;
  };
  action: (
    actionOrType: string | Record<string, unknown>,
    payload?: Record<string, unknown>,
  ) => void;
  plugin: {
    invoke: (
      command: string,
      params?: Record<string, unknown>,
      opts?: { timeoutMs?: number },
    ) => Promise<unknown>;
    getConfig: () => Record<string, unknown>;
    onConfigChange: (cb: (cfg: Record<string, unknown>) => void) => () => void;
  };
  ui: SandboxWidgetUiApi;
  defineWidget: (spec: Record<string, unknown>) => {
    ctx: SandboxWidgetRuntimeCtx;
    destroy: () => void;
  };
}

/** 隔离沙箱 iframe 的扩展窗口接口类型。 */
export interface SandboxFrameWindow extends Window {
  SmartDesktop: SandboxSmartDesktopApi;
  Event: typeof Event;
  eval: (code: string) => unknown;
}

/** 挂载隔离沙箱小组件时的可选初始化参数定义。 */
export interface MountSandboxWidgetOptions {
  html: string;
  channelToken?: string | undefined;
  theme?: ThemeState | undefined;
  initialState?: Record<string, unknown> | undefined;
  initialPluginConfig?: Record<string, unknown> | undefined;
}

/** 宿主回传给沙箱插件命令调用的模拟结果载荷类型。 */
export type MockPluginResultPayload =
  | { ok: true; data?: unknown }
  | { ok: false; error: { code: string; message: string } };

/** 已挂载沙箱小组件实例的测试操控句柄接口。 */
export interface MountedSandboxWidget {
  documentHtml: string;
  channelToken: string;
  window: SandboxFrameWindow;
  document: Document;
  root: HTMLElement;
  postedMessages: ReadonlyArray<Record<string, unknown>>;
  errors: ReadonlyArray<string>;
  pushSignal: (topic: string, data: unknown) => void;
  pushTheme: (theme: ThemeState, tokens?: LiquidGlassTokenMap) => void;
  pushStorageSync: (state: Record<string, unknown>) => void;
  pushPluginConfig: (config: Record<string, unknown>) => void;
  pushPluginResult: (callId: string, result: MockPluginResultPayload) => void;
  findMessages: (type: string) => Array<Record<string, unknown>>;
  clearMessages: () => void;
  unmount: () => void;
}

/** 单条声明式插件指令交互契约校验用例定义。 */
export interface SandboxWidgetCommandCase {
  selector: string;
  expectedCommand: string;
  expectedParams?: Record<string, unknown> | undefined;
  mockResponse?: { ok: true; data?: Record<string, unknown>; updatedAt: number } | undefined;
  mockError?: { code: string; message: string } | undefined;
  assertStorageEnvelope?: { schemaVersion: number; data: Record<string, unknown> } | undefined;
  assertAfter?: ((mounted: MountedSandboxWidget) => void) | undefined;
}

/** 单条声明式原生安全动作契约校验用例定义。 */
export interface SandboxWidgetActionCase {
  selector: string;
  expectedAction: string;
  expectedParams?: Record<string, unknown> | undefined;
}

/** describeSandboxWidgetContract 统一沙箱契约测试套件的输入配置接口。 */
export interface SandboxWidgetContractOptions {
  name: string;
  scaffold: Record<string, unknown>;
  html: string;
  initialState?: Record<string, unknown> | undefined;
  initialPluginConfig?: Record<string, unknown> | undefined;
  sampleSignals?: Record<string, unknown> | undefined;
  commandCases?: readonly SandboxWidgetCommandCase[] | undefined;
  actionCases?: readonly SandboxWidgetActionCase[] | undefined;
  theme?: ThemeState | undefined;
}
