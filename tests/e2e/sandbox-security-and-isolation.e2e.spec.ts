// 验证隔离沙箱的越权动作拦截、伪造令牌丢弃、存储回滚、双向插件指令与运行期脚本异常隔离边界。
import fs from "node:fs";
import path from "node:path";
import { expect, test } from "@playwright/test";
import { SANDBOX_SECURITY_E2E as SEC } from "./businessE2eConstants";
import { E2E_CONSTANTS } from "./constants";
import {
  emitMockCanvasCommand,
  openLightWarmDesktop,
  pushMockEvent,
  readLastMockAction,
  setMockWindowMode,
  submitPromptInBar,
} from "./helpers";

/** 沙箱内捕获到的宿主错误响应条目结构。 */
interface SandboxErrorEnvelope {
  type: string;
  code?: string;
  requestType?: string;
  state?: Record<string, unknown>;
}

/** 沙箱内声明的受控 window.SmartDesktop 运行时接口子集。 */
interface SandboxRuntimeWindow extends Window {
  SmartDesktop: {
    action: (action: unknown, payload?: Record<string, unknown>) => void;
    subscribe: (topic: string, cb: (data: unknown) => void) => () => void;
    storage: {
      get: () => Record<string, unknown>;
      set: (patch: Record<string, unknown>) => void;
    };
    plugin: {
      invoke: (
        command: string,
        params?: Record<string, unknown>,
      ) => Promise<Record<string, unknown>>;
    };
  };
}

/** 读取共享夹具并追加一个运行期抛错的沙箱微组件快照用于故障隔离验证。 */
function buildSnapshotWithCrashingSandbox(): Record<string, unknown> {
  const fixturePath = path.resolve(
    process.cwd(),
    "../shared/fixtures/desktop-snapshot.fixture.json",
  );
  const raw = JSON.parse(fs.readFileSync(fixturePath, "utf-8")) as {
    widgets: Record<string, unknown>[];
  } & Record<string, unknown>;
  const crashWidget = {
    id: SEC.CRASH_WIDGET_ID,
    title: "故障隔离探测卡",
    renderMode: "sandbox",
    source: "user_prompt",
    status: "active",
    locked: false,
    sizeHint: "S",
    grid: { x: 4, y: 0, w: 2, h: 2 },
    priorityScore: 0.6,
    userPrompt: "测试沙箱脚本异常隔离",
    capabilities: { subscriptions: [], actions: [], storage: false },
    state: {},
    version: 1,
    createdAt: 1798516800000,
    updatedAt: 1798516800000,
    lastInteractedAt: 1798516800000,
    sandbox: {
      bundleVersion: 1,
      html: `<div id="crash-root">Crash Probe</div><script>throw new Error(${JSON.stringify(SEC.CRASH_ERROR_TEXT)});</script>`,
      cspProfile: "strict_no_network",
      auditedAt: 1798516800000,
      contentHash: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    },
  };
  return {
    ...raw,
    widgets: [...raw.widgets, crashWidget],
  };
}

test.describe("Sandbox Security Boundary, Plugin Invoke & Crash Isolation E2E", () => {
  test("blocks unauthorized actions, forbidden actions, forged tokens, unpermitted subscribe, and rolls back storage.set", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);

    await emitMockCanvasCommand(page, E2E_CONSTANTS.CANVAS_CMD_OPEN_DRAWER);
    await page.getByRole("button", { name: SEC.ARCHIVED_SANDBOX_RESTORE_ARIA }).click();
    await page.keyboard.press(E2E_CONSTANTS.ESCAPE_KEY);

    const sandboxShell = page.locator(`[data-widget-id="${SEC.ARCHIVED_SANDBOX_ID}"]`);
    await expect(sandboxShell).toBeVisible();
    const frame = sandboxShell.frameLocator("iframe");
    await expect(frame.locator("#cd")).toHaveText(SEC.ARCHIVED_SANDBOX_COUNTDOWN_TEXT);

    const report = await frame.locator("body").evaluate(async (_body, forgedToken: string) => {
      const win = window as unknown as SandboxRuntimeWindow;
      const envelopes: SandboxErrorEnvelope[] = [];
      window.addEventListener("message", (event) => {
        const data = event.data as SandboxErrorEnvelope | null;
        if (data !== null && typeof data === "object") {
          envelopes.push({
            type: String(data.type ?? ""),
            ...(typeof data.code === "string" ? { code: data.code } : {}),
            ...(typeof data.requestType === "string" ? { requestType: data.requestType } : {}),
            ...(data.state !== undefined ? { state: data.state } : {}),
          });
        }
      });

      win.SmartDesktop.action("copy_text", { text: "unauthorized-copy" });
      win.SmartDesktop.action({ type: "exec_shell", command: "whoami" });
      window.parent.postMessage(
        {
          channelToken: forgedToken,
          type: "sd:action",
          action: { type: "copy_text", text: "forged-token-copy" },
        },
        "*",
      );
      win.SmartDesktop.subscribe("projects.recent", () => undefined);
      win.SmartDesktop.storage.set({ tampered: "yes" });

      await new Promise((resolve) => window.setTimeout(resolve, 180));
      return {
        envelopes,
        storageAfterRollback: win.SmartDesktop.storage.get(),
      };
    }, SEC.FORGED_TOKEN);

    expect(
      report.envelopes.some(
        (msg) =>
          msg.type === "sd:error" &&
          msg.code === SEC.ERROR_CODE_CAPABILITY_DENIED &&
          msg.requestType === "sd:action",
      ),
    ).toBe(true);
    expect(
      report.envelopes.some(
        (msg) =>
          msg.type === "sd:error" &&
          msg.code === SEC.ERROR_CODE_ACTION_FORBIDDEN &&
          msg.requestType === "sd:action",
      ),
    ).toBe(true);
    expect(
      report.envelopes.some(
        (msg) =>
          msg.type === "sd:error" &&
          msg.code === SEC.ERROR_CODE_CAPABILITY_DENIED &&
          msg.requestType === "sd:subscribe",
      ),
    ).toBe(true);
    expect(
      report.envelopes.some(
        (msg) =>
          msg.type === "sd:error" &&
          msg.code === SEC.ERROR_CODE_CAPABILITY_DENIED &&
          msg.requestType === "sd:storage:set",
      ),
    ).toBe(true);
    expect(report.envelopes.some((msg) => msg.type === "sd:storage:sync")).toBe(true);
    expect(report.storageAfterRollback).toEqual({});
    expect(await readLastMockAction(page)).toBeNull();
  });

  test("enforces SmartDesktop.plugin.invoke whitelist, PLUGIN_NOT_RUNNING gate, and live telemetry response", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);
    await setMockWindowMode(page, "hud");
    await submitPromptInBar(page, E2E_CONSTANTS.RUST_PLUGIN_PROMPT);
    await setMockWindowMode(page, "desktop");

    const pluginWidget = page.locator(E2E_CONSTANTS.RUST_PLUGIN_WIDGET_SELECTOR);
    await expect(
      pluginWidget.locator(E2E_CONSTANTS.RUST_PLUGIN_GATE_PENDING_SELECTOR),
    ).toBeVisible();

    const previewFrame = pluginWidget.frameLocator("iframe");
    await expect(previewFrame.locator("#sd-cpu")).toBeVisible();
    const notRunningErrorCode = await previewFrame
      .locator("body")
      .evaluate(async (_body, cmd: string) => {
        const win = window as unknown as SandboxRuntimeWindow;
        try {
          await win.SmartDesktop.plugin.invoke(cmd, { source: "preview" });
          return null;
        } catch (err) {
          return (err as { code?: string }).code ?? "UNKNOWN";
        }
      }, SEC.ALLOWED_PLUGIN_CMD);
    expect(notRunningErrorCode).toBe(SEC.ERROR_CODE_PLUGIN_NOT_RUNNING);

    await pluginWidget.locator(E2E_CONSTANTS.RUST_PLUGIN_REVIEW_BTN_SELECTOR).click();
    const reviewPopover = page.locator(E2E_CONSTANTS.RUST_PLUGIN_REVIEW_POPOVER_SELECTOR);
    await expect(reviewPopover).toBeVisible();
    await reviewPopover.locator(E2E_CONSTANTS.RUST_PLUGIN_APPROVE_BTN_SELECTOR).click();
    await expect(pluginWidget.locator(E2E_CONSTANTS.RUST_PLUGIN_GATE_PENDING_SELECTOR)).toHaveCount(
      0,
    );

    const liveFrame = pluginWidget.frameLocator("iframe");
    await expect(liveFrame.locator("#sd-cpu")).toHaveText(E2E_CONSTANTS.RUST_PLUGIN_LIVE_CPU_TEXT);

    const invokeResults = await liveFrame.locator("body").evaluate(
      async (_body, cmds: { allowed: string; denied: string }) => {
        const win = window as unknown as SandboxRuntimeWindow;
        const okRes = await win.SmartDesktop.plugin.invoke(cmds.allowed, { probe: "e2e" });
        let deniedCode: string | null = null;
        try {
          await win.SmartDesktop.plugin.invoke(cmds.denied);
        } catch (err) {
          deniedCode = (err as { code?: string }).code ?? "UNKNOWN";
        }
        return { okRes, deniedCode };
      },
      { allowed: SEC.ALLOWED_PLUGIN_CMD, denied: SEC.UNDECLARED_PLUGIN_CMD },
    );

    expect(invokeResults.okRes.ok).toBe(true);
    expect(invokeResults.okRes.command).toBe(SEC.ALLOWED_PLUGIN_CMD);
    expect(invokeResults.okRes.echoParams).toEqual({ probe: "e2e" });
    expect(invokeResults.okRes.telemetry).toMatchObject({ cpuPercent: 24.6 });
    expect(invokeResults.deniedCode).toBe(SEC.ERROR_CODE_CAPABILITY_DENIED);
  });

  test("isolates sandbox runtime throw into data-sandbox-error while keeping all 5 host widgets interactive", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);

    await pushMockEvent(page, "state.snapshot", buildSnapshotWithCrashingSandbox());

    const crashShell = page.locator(`[data-widget-id="${SEC.CRASH_WIDGET_ID}"]`);
    await expect(crashShell).toBeVisible();
    await expect(crashShell.locator("[data-sandbox-host='true']")).toHaveAttribute(
      "data-sandbox-error",
      new RegExp(SEC.CRASH_ERROR_TEXT),
    );

    for (const widgetId of E2E_CONSTANTS.ALL_FIXTURE_WIDGET_IDS) {
      await expect(page.locator(`[data-widget-id="${widgetId}"]`)).toBeVisible();
    }

    await page.getByRole("button", { name: E2E_CONSTANTS.PRIMARY_EDITOR_BTN_ARIA }).click();
    await expect
      .poll(() => readLastMockAction(page))
      .toMatchObject({
        widgetId: E2E_CONSTANTS.PROJECT_WIDGET_ID,
        action: {
          type: "open_project_editor",
          projectPath: E2E_CONSTANTS.PRIMARY_PROJECT_PATH,
        },
      });

    const noteTextarea = page.getByRole("textbox", { name: E2E_CONSTANTS.QUICK_NOTE_ARIA });
    await noteTextarea.fill(E2E_CONSTANTS.UPDATED_NOTE_TEXT);
    await expect(noteTextarea).toHaveValue(E2E_CONSTANTS.UPDATED_NOTE_TEXT);
  });
});
