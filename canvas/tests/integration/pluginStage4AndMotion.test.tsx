// 验证 Stage 4 沙箱插件双向 API、Mock 预览安全审查、AI 诊断修复、3D 翻转、Inspector、迷你胶囊与微动效。
import type {
  PluginInvokeCommandParams,
  PluginInvokeCommandResult,
  SafeAction,
  StateSnapshot,
} from "@bridge/index";
import {
  applyCircadianSpecularAngle,
  computeCircadianSpecularAngle,
} from "@design-system/themeTokens";
import { CONTEXT_MENU_CONSTANTS } from "@features/context-menu/constants";
import { PluginInspectorFooter } from "@features/plugin-inspector/PluginInspectorFooter";
import { PluginSecurityReviewPopover } from "@features/plugin-inspector/PluginSecurityReviewPopover";
import {
  PLUGIN_INSPECTOR_CONSTANTS as INSP_C,
  PLUGIN_WASM_SECURITY_GUARDRAILS,
} from "@features/plugin-inspector/constants";
import { PROMPT_BAR_CONSTANTS } from "@features/prompt-bar/constants";
import { SnapPreviewGhost } from "@layout/SnapPreviewGhost";
import { act, cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { SandboxWidgetHost } from "@widgets/sandbox/SandboxWidgetHost";
import {
  DEFAULT_SANDBOX_THEME,
  SANDBOX_CONSTANTS,
  SANDBOX_MESSAGE_TYPES,
} from "@widgets/sandbox/constants";
import { assembleSandboxDocument } from "@widgets/sandbox/sandboxDocument";
import { afterEach, describe, expect, it, vi } from "vitest";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";
import { App } from "../../src/App";
import { STAGE4_MOTION_TEST_CONSTANTS as C } from "./pluginStage4MotionConstants";
import {
  type FakeFrameWindow,
  dispatchSandboxMessage,
  makeStage4AppBridge,
  makeStage4Plugin,
  makeStage4SandboxWidget,
  makeStage4WasmPlugin,
} from "./pluginStage4TestSupport";

afterEach(() => {
  vi.useRealTimers();
  cleanup();
});

describe("Stage 4 plugin sandbox, approval review, inspector, zen pill, and motion", () => {
  it("keeps STRICT_CSP intact and exposes frozen plugin.{invoke,getConfig,onConfigChange} API", () => {
    const doc = assembleSandboxDocument({
      html: C.SANDBOX_HTML,
      channelToken: "sd-sb-stage4",
      theme: DEFAULT_SANDBOX_THEME,
      initialPluginConfig: { threshold: C.INITIAL_THRESHOLD },
    });
    expect(doc).toContain(`content="${C.EXPECTED_CSP}"`);
    expect(doc).toContain("getConfig:function()");
    expect(doc).toContain("onConfigChange:function(cb)");
    expect(doc).toContain("invoke:function(command,params,opts)");
    expect(doc).toContain(`{"threshold":${C.INITIAL_THRESHOLD}}`);
  });

  it("enforces sandbox plugin.invoke allowlist, CAPABILITY_DENIED, and pushes hot pluginConfig", async () => {
    const widget = makeStage4SandboxWidget();
    const signals = structuredClone((desktopSnapshotFixture as StateSnapshot).signals);
    const onInvokeAction = vi.fn<(id: string, action: SafeAction) => Promise<void>>(() =>
      Promise.resolve(),
    );
    const onUpdateState = vi.fn<(id: string, patch: Record<string, unknown>) => Promise<void>>(() =>
      Promise.resolve(),
    );
    const onInvokePluginCommand = vi.fn<
      (params: PluginInvokeCommandParams) => Promise<PluginInvokeCommandResult>
    >(async (params) => ({
      pluginId: C.PLUGIN_ID,
      command: params.command,
      data: { tempC: 50.1 },
      durationMs: C.COMMAND_DURATION_MS,
    }));

    const view = render(
      <SandboxWidgetHost
        widget={widget}
        signals={signals}
        pluginConfig={{ threshold: C.INITIAL_THRESHOLD }}
        theme={DEFAULT_SANDBOX_THEME}
        isEditing={false}
        isInteracting={false}
        onInvokeAction={onInvokeAction}
        onUpdateState={onUpdateState}
        onInvokePluginCommand={onInvokePluginCommand}
      />,
    );
    const iframe = view.container.querySelector("iframe");
    expect(iframe?.getAttribute("sandbox")).toBe(SANDBOX_CONSTANTS.SANDBOX_ATTR);
    const channelToken =
      C.TOKEN_EXTRACT_REGEX.exec(iframe?.getAttribute("srcdoc") ?? "")?.[1] ?? "";
    const frameWindow: FakeFrameWindow = { postMessage: vi.fn() };
    Object.defineProperty(iframe, "contentWindow", { value: frameWindow, configurable: true });

    dispatchSandboxMessage(frameWindow, channelToken, {
      type: SANDBOX_MESSAGE_TYPES.PLUGIN_INVOKE,
      callId: C.CALL_ID_ALLOWED,
      command: C.ALLOWED_COMMAND,
      params: { force: true },
    });
    await waitFor(() => {
      expect(frameWindow.postMessage).toHaveBeenCalledWith(
        {
          channelToken,
          type: SANDBOX_MESSAGE_TYPES.PLUGIN_RESULT,
          callId: C.CALL_ID_ALLOWED,
          ok: true,
          data: { tempC: 50.1 },
          durationMs: C.COMMAND_DURATION_MS,
        },
        SANDBOX_CONSTANTS.POST_MESSAGE_TARGET_ORIGIN,
      );
    });

    frameWindow.postMessage.mockClear();
    dispatchSandboxMessage(frameWindow, channelToken, {
      type: SANDBOX_MESSAGE_TYPES.PLUGIN_INVOKE,
      callId: C.CALL_ID_DENIED,
      command: C.DENIED_COMMAND,
    });
    expect(frameWindow.postMessage).toHaveBeenCalledWith(
      expect.objectContaining({
        channelToken,
        type: SANDBOX_MESSAGE_TYPES.PLUGIN_RESULT,
        callId: C.CALL_ID_DENIED,
        ok: false,
        error: expect.objectContaining({ code: SANDBOX_CONSTANTS.ERROR_CODE_CAPABILITY_DENIED }),
      }),
      SANDBOX_CONSTANTS.POST_MESSAGE_TARGET_ORIGIN,
    );

    frameWindow.postMessage.mockClear();
    view.rerender(
      <SandboxWidgetHost
        widget={widget}
        signals={signals}
        pluginConfig={{ threshold: C.UPDATED_THRESHOLD }}
        theme={DEFAULT_SANDBOX_THEME}
        isEditing={false}
        isInteracting={false}
        onInvokeAction={onInvokeAction}
        onUpdateState={onUpdateState}
        onInvokePluginCommand={onInvokePluginCommand}
      />,
    );
    expect(frameWindow.postMessage).toHaveBeenCalledWith(
      {
        channelToken,
        type: SANDBOX_MESSAGE_TYPES.PLUGIN_CONFIG,
        config: { threshold: C.UPDATED_THRESHOLD },
      },
      SANDBOX_CONSTANTS.POST_MESSAGE_TARGET_ORIGIN,
    );
  });

  it("renders pending_approval samplePayloads Mock preview, 340px dual-column review, and M7 spotlight", async () => {
    const widget = makeStage4SandboxWidget();
    const pendingPlugin = makeStage4Plugin({
      approvalState: "pending",
      enabled: false,
      status: "pending_approval",
    });
    const { client, spyApprove } = makeStage4AppBridge(widget, pendingPlugin);
    const view = render(<App bridgeClient={client} />);

    const mockShell = await waitFor(() => {
      const el = view.container.querySelector(`[data-plugin-mock-preview="${C.PLUGIN_ID}"]`);
      expect(el).not.toBeNull();
      return el as HTMLElement;
    });
    expect(mockShell.textContent).toContain(INSP_C.PREVIEW_BANNER_TEXT);
    expect(mockShell.querySelector("iframe")).not.toBeNull();

    fireEvent.click(screen.getByRole("button", { name: INSP_C.REVIEW_AND_ENABLE_LABEL }));
    const reviewPopover = await waitFor(() => {
      const el = view.container.querySelector(`[data-plugin-review-popover="${C.PLUGIN_ID}"]`);
      expect(el).not.toBeNull();
      return el as HTMLElement;
    });
    expect(reviewPopover.style.width).toBe(C.EXPECTED_REVIEW_WIDTH);
    expect(reviewPopover.getAttribute("data-hit-untransformed")).toBe("true");
    expect(reviewPopover.textContent).toContain(INSP_C.ALLOW_COLUMN_TITLE);
    expect(reviewPopover.textContent).toContain(INSP_C.GUARDRAIL_COLUMN_TITLE);

    const focusedCard = view.container.querySelector(`[data-widget-id="${C.WIDGET_MEDIUM_ID}"]`);
    const dimmedCard = view.container.querySelector(`[data-widget-id="${C.WIDGET_OTHER_ID}"]`);
    expect(focusedCard?.getAttribute("data-spotlight")).toBe("focused");
    expect(dimmedCard?.getAttribute("data-spotlight")).toBe("dimmed");

    fireEvent.click(screen.getByRole("button", { name: INSP_C.APPROVE_RUN_LABEL }));
    await waitFor(() => {
      expect(spyApprove).toHaveBeenCalledWith(C.PLUGIN_ID);
    });
  });

  it("prefills SmartPromptBar when clicking AI one-click diagnose fix on error plugin card", async () => {
    const widget = makeStage4SandboxWidget();
    const brokenPlugin = makeStage4Plugin({
      status: "compile_error",
      lastError: C.COMPILE_ERROR_DETAIL,
    });
    const { client } = makeStage4AppBridge(widget, brokenPlugin);
    const view = render(<App bridgeClient={client} />);

    await waitFor(() => {
      expect(view.container.querySelector('[data-plugin-root-cause="true"]')).not.toBeNull();
    });
    fireEvent.click(screen.getByRole("button", { name: INSP_C.AI_FIX_BUTTON_LABEL }));
    const input = (await screen.findByLabelText(
      PROMPT_BAR_CONSTANTS.INPUT_ARIA_LABEL,
    )) as HTMLInputElement;
    await waitFor(() => {
      expect(input.value).toContain(C.PLUGIN_ID);
      expect(input.value).toContain("E0425");
    });
  });

  it("executes M6 3D flip with data-hit-untransformed and collapses/expands 42px zen pill", async () => {
    const mediumWidget = makeStage4SandboxWidget({ id: C.WIDGET_MEDIUM_ID });
    const mediumBridge = makeStage4AppBridge(mediumWidget, makeStage4Plugin(), {
      reducedMotion: false,
    });
    const view = render(<App bridgeClient={mediumBridge.client} />);

    const card = await waitFor(() => {
      const el = view.container.querySelector(`[data-widget-id="${C.WIDGET_MEDIUM_ID}"]`);
      expect(el).not.toBeNull();
      return el as HTMLElement;
    });

    vi.useFakeTimers();
    fireEvent.contextMenu(screen.getByLabelText(C.WIDGET_TITLE), {
      clientX: 120,
      clientY: 120,
    });
    fireEvent.click(
      screen.getByRole("menuitem", { name: CONTEXT_MENU_CONSTANTS.PLUGIN_INSPECTOR_LABEL }),
    );
    expect(card.getAttribute("data-flipping")).toBe("true");
    expect(card.getAttribute("data-hit-untransformed")).toBe("true");
    act(() => {
      vi.advanceTimersByTime(C.FLIP_HALF_WAIT_MS);
    });
    expect(
      view.container.querySelector(`[data-plugin-inspector-back="${C.PLUGIN_ID}"]`),
    ).not.toBeNull();
    act(() => {
      vi.advanceTimersByTime(C.FLIP_COMPLETE_WAIT_MS);
    });
    expect(card.getAttribute("data-flipping")).toBeNull();

    fireEvent.click(screen.getByRole("button", { name: INSP_C.BACK_TO_FRONT_LABEL }));
    act(() => {
      vi.advanceTimersByTime(C.FLIP_HALF_WAIT_MS + C.FLIP_COMPLETE_WAIT_MS);
    });
    expect(
      view.container.querySelector(`[data-plugin-inspector-back="${C.PLUGIN_ID}"]`),
    ).toBeNull();

    fireEvent.contextMenu(screen.getByLabelText(C.WIDGET_TITLE), {
      clientX: 120,
      clientY: 120,
    });
    fireEvent.click(
      screen.getByRole("menuitem", { name: CONTEXT_MENU_CONSTANTS.COLLAPSE_PILL_LABEL }),
    );
    expect(card.getAttribute("data-collapsed")).toBe("true");
    const zenBtn = view.container.querySelector(
      `[data-zen-pill-expand="${C.WIDGET_MEDIUM_ID}"]`,
    ) as HTMLElement;
    expect(zenBtn).not.toBeNull();
    fireEvent.click(zenBtn);
    expect(card.getAttribute("data-collapsed")).toBeNull();
  });

  it("opens 280px Inspector popover for S card and drives hot updateConfig, getLogs, and rollback", async () => {
    const smallWidget = makeStage4SandboxWidget({
      id: C.WIDGET_SMALL_ID,
      sizeHint: "S",
      grid: { x: 4, y: 0, w: 2, h: 2 },
    });
    const smallBridge = makeStage4AppBridge(smallWidget, makeStage4Plugin(), {
      reducedMotion: true,
    });
    const view = render(<App bridgeClient={smallBridge.client} />);

    await waitFor(() => {
      const el = view.container.querySelector(`[data-widget-id="${C.WIDGET_SMALL_ID}"]`);
      expect(el).not.toBeNull();
    });
    fireEvent.contextMenu(screen.getByLabelText(C.WIDGET_TITLE), {
      clientX: 100,
      clientY: 100,
    });
    fireEvent.click(
      screen.getByRole("menuitem", { name: CONTEXT_MENU_CONSTANTS.PLUGIN_INSPECTOR_LABEL }),
    );
    const inspector = await waitFor(() => {
      const el = view.container.querySelector(`[data-plugin-inspector-popover="${C.PLUGIN_ID}"]`);
      expect(el).not.toBeNull();
      return el as HTMLElement;
    });
    expect(inspector.style.width).toBe(C.EXPECTED_INSPECTOR_WIDTH);
    expect(inspector.getAttribute("data-hit-untransformed")).toBe("true");

    vi.useFakeTimers();
    fireEvent.change(screen.getByLabelText("告警阈值"), {
      target: { value: String(C.UPDATED_THRESHOLD) },
    });
    act(() => {
      vi.advanceTimersByTime(C.CONFIG_DEBOUNCE_WAIT_MS);
    });
    vi.useRealTimers();
    await waitFor(() => {
      expect(smallBridge.spyUpdateConfig).toHaveBeenCalledWith(
        expect.objectContaining({
          pluginId: C.PLUGIN_ID,
          config: expect.objectContaining({ threshold: C.UPDATED_THRESHOLD }),
        }),
      );
    });

    fireEvent.click(screen.getByRole("button", { name: INSP_C.LOGS_TOGGLE_SHOW }));
    await waitFor(() => {
      expect(smallBridge.spyGetLogs).toHaveBeenCalled();
      expect(view.container.textContent).toContain(C.SAMPLE_LOG_LINE);
    });

    fireEvent.click(screen.getByRole("button", { name: INSP_C.ROLLBACK_BUTTON_LABEL }));
    await waitFor(() => {
      expect(smallBridge.spyRollback).toHaveBeenCalledWith({ pluginId: C.PLUGIN_ID });
    });
  });

  it("computes circadian --sd-specular-angle, renders M4 snap size badge, and degrades under reducedMotion", () => {
    const root = document.createElement("div");
    const morningTs = new Date(2026, 11, 30, C.MORNING_HOUR, 0, 0).getTime();
    const earlyMorningTs = new Date(2026, 11, 30, C.MORNING_HOUR, 30, 0).getTime();
    const noonTs = new Date(2026, 11, 30, C.NOON_HOUR, 0, 0).getTime();
    const eveningTs = new Date(2026, 11, 30, C.EVENING_HOUR, 0, 0).getTime();

    expect(computeCircadianSpecularAngle(morningTs)).toBe(C.EVENING_ANGLE_DEG);
    expect(computeCircadianSpecularAngle(earlyMorningTs)).toBeGreaterThanOrEqual(
      C.MORNING_ANGLE_DEG,
    );
    expect(computeCircadianSpecularAngle(earlyMorningTs)).toBeLessThan(C.NOON_ANGLE_DEG);
    expect(computeCircadianSpecularAngle(noonTs)).toBe(C.NOON_ANGLE_DEG);
    expect(computeCircadianSpecularAngle(eveningTs)).toBe(C.EVENING_ANGLE_DEG);

    applyCircadianSpecularAngle(noonTs, root);
    expect(root.style.getPropertyValue("--sd-specular-angle")).toBe(`${C.NOON_ANGLE_DEG}deg`);

    const ghostView = render(
      <SnapPreviewGhost preview={{ x: 0, y: 0, w: 4, h: 2 }} reducedMotion={false} />,
    );
    const ghostEl = ghostView.container.querySelector(".sd-snap-ghost") as HTMLElement;
    expect(ghostEl.getAttribute("data-snap-size")).toBe(C.SNAP_SIZE_FIRST);
    expect(ghostEl.textContent).toBe(C.SNAP_SIZE_FIRST);
    ghostView.rerender(
      <SnapPreviewGhost preview={{ x: 2, y: 1, w: 2, h: 2 }} reducedMotion={false} />,
    );
    expect(ghostEl.getAttribute("data-snap-size")).toBe(C.SNAP_SIZE_SECOND);
    expect(ghostEl.className).toContain("sd-snap-ghost--pulse");
    ghostView.unmount();

    const reducedView = render(
      <SnapPreviewGhost preview={{ x: 0, y: 0, w: 4, h: 2 }} reducedMotion={true} />,
    );
    reducedView.rerender(
      <SnapPreviewGhost preview={{ x: 2, y: 1, w: 2, h: 2 }} reducedMotion={true} />,
    );
    const reducedGhost = reducedView.container.querySelector(".sd-snap-ghost") as HTMLElement;
    expect(reducedGhost.getAttribute("data-snap-size")).toBe(C.SNAP_SIZE_SECOND);
    expect(reducedGhost.className).not.toContain("sd-snap-ghost--pulse");
  });

  it("renders emerald WASM badge and 4 WASI guardrails in PluginSecurityReviewPopover", () => {
    const wasmPlugin = makeStage4WasmPlugin();
    const view = render(
      <PluginSecurityReviewPopover
        reviewState={{ widgetId: C.WIDGET_MEDIUM_ID, pluginId: wasmPlugin.id }}
        plugins={[wasmPlugin]}
        pendingPluginIds={new Set()}
        onApprovePlugin={vi.fn(async () => {})}
        onRemovePlugin={vi.fn(async () => {})}
        onRollbackPlugin={vi.fn(async () => true)}
        onClose={vi.fn()}
      />,
    );
    const badge = view.container.querySelector(`[data-plugin-engine="${C.WASM_ENGINE_ATTR}"]`);
    expect(badge?.className).toContain(C.WASM_BADGE_CLASS);
    expect(badge?.textContent).toBe(INSP_C.ENGINE_WASM_LABEL);
    expect(badge?.querySelector("svg")).not.toBeNull();
    const col = view.container.querySelector(`[data-guardrail-engine="${C.WASM_ENGINE_ATTR}"]`);
    expect(col?.querySelectorAll("[data-guardrail-key]")).toHaveLength(C.WASM_GUARDRAIL_COUNT);
    for (const item of PLUGIN_WASM_SECURITY_GUARDRAILS) {
      const pill = col?.querySelector(`[data-guardrail-key="${item.key}"]`);
      expect(pill?.textContent).toBe(item.label);
      expect(pill?.className).toContain(C.WASM_GUARDRAIL_PILL_CLASS);
    }
  });

  it("distinguishes WASM sandbox and native process badges inside PluginInspectorFooter", () => {
    const noopLogs = vi.fn(async () => null);
    const noopRollback = vi.fn(async () => true);
    const view = render(
      <PluginInspectorFooter
        plugin={makeStage4WasmPlugin({
          approvalState: "approved",
          enabled: true,
          status: "running",
        })}
        isBusy={false}
        onGetPluginLogs={noopLogs}
        onRollbackPlugin={noopRollback}
      />,
    );
    const wasmBadge = view.container.querySelector(`[data-plugin-engine="${C.WASM_ENGINE_ATTR}"]`);
    expect(wasmBadge?.className).toContain(C.WASM_BADGE_CLASS);
    expect(wasmBadge?.textContent).toBe(INSP_C.ENGINE_WASM_LABEL);
    expect(wasmBadge?.querySelector("svg")).not.toBeNull();

    view.rerender(
      <PluginInspectorFooter
        plugin={makeStage4Plugin({ executionEngine: "native" })}
        isBusy={false}
        onGetPluginLogs={noopLogs}
        onRollbackPlugin={noopRollback}
      />,
    );
    const nativeBadge = view.container.querySelector(
      `[data-plugin-engine="${C.NATIVE_ENGINE_ATTR}"]`,
    );
    expect(nativeBadge?.className).toContain(C.NATIVE_BADGE_CLASS);
    expect(nativeBadge?.textContent).toBe(INSP_C.ENGINE_NATIVE_LABEL);
    expect(nativeBadge?.querySelector("svg")).toBeNull();
  });
});
