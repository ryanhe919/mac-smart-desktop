// 提供 ADR-0014 统一小组件前端沙箱挂载器与标准契约测试套件 describeSandboxWidgetContract。
import { resolveLiquidGlassTokens } from "@design-system/themeTokens";
import { SANDBOX_MESSAGE_TYPES } from "@widgets/sandbox/constants";
import {
  type AssembleSandboxDocumentParams,
  assembleSandboxDocument,
} from "@widgets/sandbox/sandboxDocument";
import { buildSandboxScaffoldStyles } from "@widgets/sandbox/sandboxScaffoldStyles";
import { describe, expect, it } from "vitest";
import {
  SANDBOX_CONTRACT_HELPER_CONSTANTS as C,
  CANONICAL_WIDGET_SCAFFOLD_SLOTS,
} from "./constants";
import type {
  MountSandboxWidgetOptions,
  MountedSandboxWidget,
  SandboxFrameWindow,
  SandboxWidgetActionCase,
  SandboxWidgetCommandCase,
  SandboxWidgetContractOptions,
} from "./sandboxWidgetContractTypes";

export type {
  MockPluginResultPayload,
  MountSandboxWidgetOptions,
  MountedSandboxWidget,
  SandboxFrameWindow,
  SandboxSmartDesktopApi,
  SandboxStorageEnvelope,
  SandboxWidgetActionCase,
  SandboxWidgetCommandCase,
  SandboxWidgetContractOptions,
  SandboxWidgetRuntimeCtx,
  SandboxWidgetUiApi,
} from "./sandboxWidgetContractTypes";

/** 判断未知消息是否为携带目标信道令牌的普通对象。 */
function isChannelMessage(value: unknown, channelToken: string): value is Record<string, unknown> {
  if (typeof value !== "object" || value === null || Array.isArray(value)) {
    return false;
  }
  return (value as Record<string, unknown>).channelToken === channelToken;
}

/** 向沙箱子窗口同步派发伪装来源为宿主父窗口的受控消息事件。 */
function dispatchInboundMessage(
  frameWin: SandboxFrameWindow,
  channelToken: string,
  payload: Record<string, unknown>,
): void {
  const event = new frameWin.Event(C.MESSAGE_EVENT);
  Object.defineProperties(event, {
    data: { value: { channelToken, ...payload }, enumerable: true },
    source: { value: frameWin.parent, enumerable: true },
  });
  frameWin.dispatchEvent(event);
}

/** 等待多轮微任务队列刷新以收敛沙箱内 Promise 回调与 DOM 更新。 */
export async function flushSandboxMicrotasks(): Promise<void> {
  for (let i = 0; i < C.MICROTASK_FLUSH_ROUNDS; i += 1) {
    await Promise.resolve();
  }
}

/** 在沙箱 iframe 内执行尚未自动运行的内联脚本并收集任何运行期异常。 */
function executeFrameScriptsIfNeeded(
  frameWin: SandboxFrameWindow,
  frameDoc: Document,
  errors: string[],
): void {
  if (Object.prototype.hasOwnProperty.call(frameWin, "SmartDesktop")) {
    return;
  }
  const scripts = frameDoc.querySelectorAll(C.SCRIPT_TAG);
  for (const script of Array.from(scripts)) {
    const code = script.textContent ?? "";
    if (code.trim().length === 0) {
      continue;
    }
    try {
      frameWin.eval(code);
    } catch (err) {
      errors.push(err instanceof Error ? err.message : String(err));
    }
  }
}

/** 构造与 exactOptionalPropertyTypes 兼容的沙箱文档组装参数对象。 */
function buildAssembleParams(
  options: MountSandboxWidgetOptions,
  channelToken: string,
): AssembleSandboxDocumentParams {
  const params: AssembleSandboxDocumentParams = {
    html: options.html,
    channelToken,
    theme: options.theme ?? C.DEFAULT_DARK_THEME,
  };
  if (options.initialState !== undefined) {
    params.initialState = options.initialState;
  }
  if (options.initialPluginConfig !== undefined) {
    params.initialPluginConfig = options.initialPluginConfig;
  }
  return params;
}

/** 拦截宿主 postMessage、挂载隔离沙箱 iframe 并组装双向消息操控句柄。 */
export function mountSandboxWidget(options: MountSandboxWidgetOptions): MountedSandboxWidget {
  const channelToken = options.channelToken ?? C.DEFAULT_CHANNEL_TOKEN;
  const documentHtml = assembleSandboxDocument(buildAssembleParams(options, channelToken));
  const postedMessages: Array<Record<string, unknown>> = [];
  const errors: string[] = [];
  const originalPostMessage = window.postMessage.bind(window);
  window.postMessage = ((message: unknown, targetOrigin?: string) => {
    if (isChannelMessage(message, channelToken)) {
      postedMessages.push(message);
      if (
        message.type === SANDBOX_MESSAGE_TYPES.HEALTH &&
        typeof message.runtimeError === "string"
      ) {
        errors.push(message.runtimeError);
      }
      return;
    }
    originalPostMessage(message, targetOrigin ?? "*");
  }) as typeof window.postMessage;
  const iframe = document.createElement(C.IFRAME_TAG);
  document.body.appendChild(iframe);
  const frameWin = iframe.contentWindow as SandboxFrameWindow | null;
  const frameDoc = iframe.contentDocument;
  if (frameWin === null || frameDoc === null) {
    window.postMessage = originalPostMessage;
    iframe.remove();
    throw new Error("Failed to initialize sandbox iframe environment");
  }
  frameDoc.open();
  frameDoc.write(documentHtml);
  frameDoc.close();
  frameWin.addEventListener(C.ERROR_EVENT, (ev: ErrorEvent) => {
    errors.push(ev.message || String(ev.error ?? "Script error"));
  });
  frameWin.addEventListener(C.UNHANDLED_REJECTION_EVENT, (ev: PromiseRejectionEvent) => {
    errors.push(String(ev.reason ?? "Unhandled rejection"));
  });
  executeFrameScriptsIfNeeded(frameWin, frameDoc, errors);
  const root =
    (frameDoc.querySelector(C.ROOT_SLOT_SELECTOR) as HTMLElement | null) ?? frameDoc.body;
  return createMountedHandle({
    documentHtml,
    channelToken,
    frameWin,
    frameDoc,
    root,
    postedMessages,
    errors,
    cleanup: () => {
      window.postMessage = originalPostMessage;
      iframe.remove();
    },
  });
}

/** 构造对外暴露的已挂载沙箱句柄对象并绑定全部入站消息推送方法。 */
function createMountedHandle(params: {
  documentHtml: string;
  channelToken: string;
  frameWin: SandboxFrameWindow;
  frameDoc: Document;
  root: HTMLElement;
  postedMessages: Array<Record<string, unknown>>;
  errors: string[];
  cleanup: () => void;
}): MountedSandboxWidget {
  const { documentHtml, channelToken, frameWin, frameDoc, root, postedMessages, errors, cleanup } =
    params;
  return {
    documentHtml,
    channelToken,
    window: frameWin,
    document: frameDoc,
    root,
    postedMessages,
    errors,
    pushSignal: (topic, data) => {
      dispatchInboundMessage(frameWin, channelToken, {
        type: SANDBOX_MESSAGE_TYPES.SIGNAL,
        topic,
        data,
      });
    },
    pushTheme: (nextTheme, nextTokens) => {
      const tokens = nextTokens ?? resolveLiquidGlassTokens(nextTheme);
      dispatchInboundMessage(frameWin, channelToken, {
        type: SANDBOX_MESSAGE_TYPES.THEME,
        theme: nextTheme,
        tokens,
      });
    },
    pushStorageSync: (state) => {
      dispatchInboundMessage(frameWin, channelToken, {
        type: SANDBOX_MESSAGE_TYPES.STORAGE_SYNC,
        state,
      });
    },
    pushPluginConfig: (config) => {
      dispatchInboundMessage(frameWin, channelToken, {
        type: SANDBOX_MESSAGE_TYPES.PLUGIN_CONFIG,
        config,
      });
    },
    pushPluginResult: (callId, result) => {
      dispatchInboundMessage(frameWin, channelToken, {
        type: SANDBOX_MESSAGE_TYPES.PLUGIN_RESULT,
        callId,
        ...result,
      });
    },
    findMessages: (type) => postedMessages.filter((msg) => msg.type === type),
    clearMessages: () => {
      postedMessages.splice(0, postedMessages.length);
    },
    unmount: cleanup,
  };
}

/** 校验小组件声明槽位合法性、15 项标准槽位注入与全员零嵌套模糊红线。 */
function assertSlotStylesAndZeroBlur(options: SandboxWidgetContractOptions): void {
  const scaffoldCss = buildSandboxScaffoldStyles().join("\n");
  const docHtml = assembleSandboxDocument({
    html: options.html,
    channelToken: C.DEFAULT_CHANNEL_TOKEN,
    theme: options.theme ?? C.DEFAULT_DARK_THEME,
  });
  for (const slot of CANONICAL_WIDGET_SCAFFOLD_SLOTS) {
    expect(scaffoldCss).toContain(`.${slot}`);
    expect(docHtml).toContain(`.${slot}`);
  }
  expect(scaffoldCss).toContain(C.ZERO_BACKDROP_RULE);
  expect(docHtml).toContain(C.ZERO_BACKDROP_RULE);
  const declaredSlots = options.scaffold.layoutSlots;
  expect(Array.isArray(declaredSlots)).toBe(true);
  for (const slot of declaredSlots as unknown[]) {
    expect(CANONICAL_WIDGET_SCAFFOLD_SLOTS).toContain(slot);
    expect(options.html).toContain(String(slot));
  }
  const backdropRegex = new RegExp(C.BACKDROP_DECL_PATTERN.source, C.BACKDROP_DECL_PATTERN.flags);
  for (const match of options.html.matchAll(backdropRegex)) {
    const normalized = (match[1] ?? "").replace(C.CSS_IMPORTANT_PATTERN, "").trim().toLowerCase();
    expect(normalized).toBe(C.ALLOWED_BACKDROP_VALUE);
  }
}

/** 校验暗色、亮色与降低透明度主题在沙箱文档根属性与核心 CSS 变量上正确热同步。 */
function assertThemeSyncContract(mounted: MountedSandboxWidget): void {
  const htmlEl = mounted.document.documentElement;
  for (const nextTheme of [C.LIGHT_THEME, C.REDUCED_TRANSPARENCY_THEME, C.DEFAULT_DARK_THEME]) {
    const expectedTokens = resolveLiquidGlassTokens(nextTheme);
    mounted.pushTheme(nextTheme, expectedTokens);
    expect(htmlEl.dataset.appearance).toBe(nextTheme.appearance);
    expect(htmlEl.dataset.reducedTransparency).toBe(String(nextTheme.reducedTransparency));
    expect(htmlEl.dataset.reducedMotion).toBe(String(nextTheme.reducedMotion));
    for (const tokenKey of C.SYNCED_THEME_TOKEN_KEYS) {
      expect(htmlEl.style.getPropertyValue(tokenKey)).toBe(expectedTokens[tokenKey]);
    }
  }
}

/** 校验单条声明式插件指令用例的请求派发、回传收敛、忙态释放与可选存储信封断言。 */
async function runSingleCommandCase(
  mounted: MountedSandboxWidget,
  cmdCase: SandboxWidgetCommandCase,
): Promise<void> {
  mounted.clearMessages();
  const trigger = mounted.root.querySelector(cmdCase.selector) as HTMLElement | null;
  expect(trigger).not.toBeNull();
  trigger?.click();
  const invokes = mounted.findMessages(SANDBOX_MESSAGE_TYPES.PLUGIN_INVOKE);
  expect(invokes.length).toBe(1);
  const invokeMsg = invokes[0];
  expect(invokeMsg?.command).toBe(cmdCase.expectedCommand);
  if (cmdCase.expectedParams !== undefined) {
    expect(invokeMsg?.params).toEqual(cmdCase.expectedParams);
  }
  const callId = String(invokeMsg?.callId ?? "");
  expect(callId.length).toBeGreaterThan(0);
  if (cmdCase.mockError !== undefined) {
    mounted.pushPluginResult(callId, { ok: false, error: cmdCase.mockError });
  } else {
    mounted.pushPluginResult(callId, { ok: true, data: cmdCase.mockResponse });
  }
  await flushSandboxMicrotasks();
  expect(trigger?.getAttribute(C.BUSY_ATTR)).toBeNull();
  if (cmdCase.assertStorageEnvelope !== undefined) {
    const storageSets = mounted.findMessages(SANDBOX_MESSAGE_TYPES.STORAGE_SET);
    expect(storageSets.length).toBeGreaterThanOrEqual(1);
    const latestPatch = storageSets[storageSets.length - 1]?.patch as Record<string, unknown>;
    expect(latestPatch?.schemaVersion).toBe(cmdCase.assertStorageEnvelope.schemaVersion);
    expect(latestPatch?.data).toMatchObject(cmdCase.assertStorageEnvelope.data);
    expect(typeof latestPatch?.updatedAt).toBe("number");
    const env = mounted.window.SmartDesktop.storage.getEnvelope(
      cmdCase.assertStorageEnvelope.schemaVersion,
      {},
    );
    expect(env.data).toMatchObject(cmdCase.assertStorageEnvelope.data);
  }
  cmdCase.assertAfter?.(mounted);
}

/** 校验单条声明式原生安全动作按钮点击后正确派发 sd:action 消息。 */
function runSingleActionCase(
  mounted: MountedSandboxWidget,
  actionCase: SandboxWidgetActionCase,
): void {
  mounted.clearMessages();
  const trigger = mounted.root.querySelector(actionCase.selector) as HTMLElement | null;
  expect(trigger).not.toBeNull();
  trigger?.click();
  const actions = mounted.findMessages(SANDBOX_MESSAGE_TYPES.ACTION);
  expect(actions.length).toBe(1);
  const actionObj = actions[0]?.action as Record<string, unknown>;
  expect(actionObj?.type).toBe(actionCase.expectedAction);
  if (actionCase.expectedParams !== undefined) {
    expect(actionObj).toMatchObject({
      type: actionCase.expectedAction,
      ...actionCase.expectedParams,
    });
  }
}

/** 推送全部示例信号样本并校验视图离开 loading 态且渲染出可见内容。 */
function pushSampleSignalsAndAssertContent(
  mounted: MountedSandboxWidget,
  sampleSignals: Record<string, unknown>,
): void {
  for (const [topic, payload] of Object.entries(sampleSignals)) {
    mounted.pushSignal(topic, payload);
  }
  const loadingEl = mounted.root.querySelector(C.LOADING_SLOT_SELECTOR) as HTMLElement | null;
  const contentEl = mounted.root.querySelector(C.CONTENT_SLOT_SELECTOR) as HTMLElement | null;
  if (loadingEl !== null) {
    expect(loadingEl.hidden).toBe(true);
  }
  if (contentEl !== null) {
    expect(contentEl.hidden).toBe(false);
  }
  expect((mounted.root.textContent ?? "").trim().length).toBeGreaterThan(0);
}

/** 声明并执行 ADR-0014 统一沙箱小组件标准契约测试套件。 */
export function describeSandboxWidgetContract(options: SandboxWidgetContractOptions): void {
  describe(`SandboxWidgetContract:${options.name}`, () => {
    it("injects all 15 canonical slot styles with zero nested backdrop-filter", () => {
      assertSlotStylesAndZeroBlur(options);
    });

    it("initializes SmartDesktop.defineWidget cleanly and syncs dark/light/reducedTransparency themes", () => {
      const mounted = mountSandboxWidget({
        html: options.html,
        theme: options.theme,
        initialState: options.initialState,
        initialPluginConfig: options.initialPluginConfig,
      });
      try {
        expect(mounted.errors).toEqual([]);
        expect(Object.isFrozen(mounted.window.SmartDesktop)).toBe(true);
        expect(typeof mounted.window.SmartDesktop.defineWidget).toBe("function");
        expect(typeof mounted.window.SmartDesktop.storage.getEnvelope).toBe("function");
        expect(typeof mounted.window.SmartDesktop.storage.setEnvelope).toBe("function");
        assertThemeSyncContract(mounted);
        expect(mounted.errors).toEqual([]);
      } finally {
        mounted.unmount();
      }
    });

    it("transitions out of loading state upon sample signals and fulfills command and action cases", async () => {
      const mounted = mountSandboxWidget({
        html: options.html,
        theme: options.theme,
        initialState: options.initialState,
        initialPluginConfig: options.initialPluginConfig,
      });
      try {
        if (options.sampleSignals !== undefined) {
          pushSampleSignalsAndAssertContent(mounted, options.sampleSignals);
        }
        for (const cmdCase of options.commandCases ?? []) {
          await runSingleCommandCase(mounted, cmdCase);
        }
        for (const actionCase of options.actionCases ?? []) {
          runSingleActionCase(mounted, actionCase);
        }
        expect(mounted.errors).toEqual([]);
      } finally {
        mounted.unmount();
      }
    });
  });
}
