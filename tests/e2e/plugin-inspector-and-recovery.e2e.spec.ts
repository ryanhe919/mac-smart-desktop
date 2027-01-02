// 验证 Stage 4 插件安全矩阵、WASM 护栏、正反面 3D 翻转与侧边调参、异常门禁恢复与 AI 一键诊断 E2E 闭环。
import { type Page, expect, test } from "@playwright/test";
import { PLUGIN_INSPECTOR_E2E as P } from "./businessE2eConstants";
import { E2E_CONSTANTS } from "./constants";
import {
  openLightWarmDesktop,
  openWidgetContextMenu,
  pushMockEvent,
  readLastHitRegions,
  requireBoundingBox,
  setMockWindowMode,
  submitPromptInBar,
} from "./helpers";

/** 构造可供 plugin.stateChanged 注入测试使用的 Rust 插件元数据载荷。 */
function buildMockPluginStatePayload(overrides: Record<string, unknown>): Record<string, unknown> {
  const now = 1798516900000;
  return {
    plugins: [
      {
        id: P.PLUGIN_ID_FIRST,
        name: "Rust 系统监控",
        description: E2E_CONSTANTS.RUST_PLUGIN_PROMPT,
        version: "0.1.0",
        buildKind: "rustc_single",
        source: "ai_generated",
        topics: [P.PLUGIN_TOPIC_FIRST],
        permissions: {
          readSystemMetrics: true,
          readFilesystemPaths: ["/System/Library/CoreServices/SystemVersion.plist"],
          networkLocalhost: false,
          spawnSubprocess: true,
        },
        intervalMs: 2000,
        approvalState: "pending",
        enabled: false,
        status: "pending_approval",
        sourceHash: "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
        sourcePreview:
          'use std::time::SystemTime;\nfn main() {\n    let cpu = 24.6;\n    println!("cpu={}", cpu);\n}',
        lastError: null,
        lastSignalAt: null,
        createdAt: now,
        updatedAt: now,
        protocolVersion: 2,
        commands: [
          {
            name: "refresh",
            label: "立即采样",
            description: "立即刷新本机指标",
            mutating: false,
            timeoutMs: 3000,
          },
        ],
        configSchema: [
          {
            key: "unit",
            label: P.UNIT_FIELD_ARIA,
            type: "enum",
            defaultValue: "celsius",
            options: ["celsius", "fahrenheit"],
          },
          {
            key: "alertThreshold",
            label: P.THRESHOLD_FIELD_ARIA,
            type: "integer",
            defaultValue: 80,
            min: 30,
            max: 100,
          },
          {
            key: "showBattery",
            label: P.BATTERY_SWITCH_ARIA,
            type: "boolean",
            defaultValue: true,
          },
        ],
        config: { unit: "celsius", alertThreshold: 80, showBattery: true },
        snapshotCount: 1,
        samplePayloads: {
          [P.PLUGIN_TOPIC_FIRST]: {
            cpuPercent: 24.6,
            memoryUsedGb: 18.4,
            memoryTotalGb: 32,
            batteryPercent: 86,
            tempC: 48.2,
            diskFreeGb: 246,
          },
        },
        ...overrides,
      },
    ],
    rustToolchain: {
      available: true,
      rustcPath: "/Users/developer/.cargo/bin/rustc",
      rustcVersion: "rustc 1.84.0 (mock)",
      cargoPath: "/Users/developer/.cargo/bin/cargo",
      cargoVersion: "cargo 1.84.0 (mock)",
      installHint: "curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh",
      checkedAt: now,
      source: "system",
      diagnostic: null,
      wasmTargetAvailable: true,
    },
  };
}

/** 通过对话助手创建首个待授权 Rust 插件并返回其桌面卡片定位器。 */
async function createPendingRustPlugin(page: Page): Promise<void> {
  await openLightWarmDesktop(page);
  await setMockWindowMode(page, "hud");
  await submitPromptInBar(page, E2E_CONSTANTS.RUST_PLUGIN_PROMPT);
  await setMockWindowMode(page, "desktop");
  await expect(page.locator(E2E_CONSTANTS.RUST_PLUGIN_GATE_PENDING_SELECTOR)).toBeVisible();
}

/** 审阅并批准待授权 Rust 插件使其进入运行态并加载实时指标沙箱。 */
async function approvePendingRustPlugin(page: Page): Promise<void> {
  const gate = page.locator(E2E_CONSTANTS.RUST_PLUGIN_GATE_PENDING_SELECTOR);
  await gate.locator(E2E_CONSTANTS.RUST_PLUGIN_REVIEW_BTN_SELECTOR).click();
  const reviewPopover = page.locator(E2E_CONSTANTS.RUST_PLUGIN_REVIEW_POPOVER_SELECTOR);
  await expect(reviewPopover).toBeVisible();
  await reviewPopover.locator(E2E_CONSTANTS.RUST_PLUGIN_APPROVE_BTN_SELECTOR).click();
  await expect(gate).toHaveCount(0);
  await expect(
    page
      .locator(E2E_CONSTANTS.RUST_PLUGIN_WIDGET_SELECTOR)
      .frameLocator("iframe")
      .locator("#sd-cpu"),
  ).toHaveText(E2E_CONSTANTS.RUST_PLUGIN_LIVE_CPU_TEXT);
}

test.describe("Stage 4 Plugin Inspector, Security Matrix & Recovery E2E", () => {
  test("links permission pill clicks to highlighted Rust source lines, differentiates Native vs WASM guardrails, and keeps preview", async ({
    page,
  }) => {
    await createPendingRustPlugin(page);

    await pushMockEvent(
      page,
      "plugin.stateChanged",
      buildMockPluginStatePayload({ snapshotCount: 0, executionEngine: "native" }),
    );

    const gate = page.locator(E2E_CONSTANTS.RUST_PLUGIN_GATE_PENDING_SELECTOR);
    await gate.locator(E2E_CONSTANTS.RUST_PLUGIN_REVIEW_BTN_SELECTOR).click();
    const reviewPopover = page.locator(E2E_CONSTANTS.RUST_PLUGIN_REVIEW_POPOVER_SELECTOR);
    await expect(reviewPopover).toBeVisible();
    await expect
      .poll(async () =>
        (await readLastHitRegions(page)).some((item) => item.id === P.REVIEW_HIT_ID),
      )
      .toBe(true);

    await expect(reviewPopover.locator('[data-plugin-engine="native"]')).toHaveText(
      P.ENGINE_NATIVE_LABEL,
    );
    const nativeGuardrails = reviewPopover.locator('[data-guardrail-engine="native"]');
    for (const label of P.NATIVE_GUARDRAILS) {
      await expect(nativeGuardrails).toContainText(label);
    }

    await expect(reviewPopover.locator(E2E_CONSTANTS.RUST_PLUGIN_SOURCE_CODE_SELECTOR)).toHaveCount(
      0,
    );
    const metricsPill = reviewPopover.locator('[data-perm-key="metrics"]');
    await metricsPill.click();
    await expect(metricsPill).toHaveAttribute("aria-pressed", "true");
    await expect(
      reviewPopover.locator(E2E_CONSTANTS.RUST_PLUGIN_SOURCE_CODE_SELECTOR),
    ).toBeVisible();
    const highlightedCount = await reviewPopover
      .locator('[data-source-highlighted="true"]')
      .count();
    expect(highlightedCount).toBeGreaterThan(0);

    await pushMockEvent(
      page,
      "plugin.stateChanged",
      buildMockPluginStatePayload({ snapshotCount: 0, executionEngine: "wasm" }),
    );
    await expect(reviewPopover.locator('[data-plugin-engine="wasm"]')).toHaveText(
      P.ENGINE_WASM_LABEL,
    );
    const wasmGuardrails = reviewPopover.locator('[data-guardrail-engine="wasm"]');
    for (const label of P.WASM_GUARDRAILS) {
      await expect(wasmGuardrails).toContainText(label);
    }

    await reviewPopover.getByRole("button", { name: P.KEEP_PREVIEW_LABEL }).click();
    await expect(reviewPopover).toHaveCount(0);
    await expect(page.locator(`[data-plugin-mock-preview="${P.PLUGIN_ID_FIRST}"]`)).toBeVisible();
  });

  test("flips M card to back inspector, hot-updates config, reads logs, rolls back to defaults, and opens 280px popover on S card", async ({
    page,
  }) => {
    await createPendingRustPlugin(page);
    await approvePendingRustPlugin(page);

    const pluginWidget = page.locator(E2E_CONSTANTS.RUST_PLUGIN_WIDGET_SELECTOR);
    const widgetId = (await pluginWidget.getAttribute("data-widget-id")) ?? P.PLUGIN_WIDGET_FIRST;

    const menu = await openWidgetContextMenu(page, widgetId, true);
    await menu.getByRole("menuitem", { name: P.MENU_SETTINGS_LABEL }).click();

    const cardBack = pluginWidget.locator(`[data-plugin-inspector-back="${P.PLUGIN_ID_FIRST}"]`);
    await expect(cardBack).toBeVisible();

    await cardBack.getByRole("button", { name: P.INTERVAL_5S_LABEL, exact: true }).click();
    await cardBack.getByLabel(P.UNIT_FIELD_ARIA).selectOption("fahrenheit");
    await cardBack.getByLabel(P.THRESHOLD_FIELD_ARIA).fill("90");
    const batterySwitch = cardBack.getByRole("switch", { name: P.BATTERY_SWITCH_ARIA });
    await batterySwitch.click();
    await expect(batterySwitch).toHaveAttribute("aria-checked", "false");
    await expect(cardBack.locator(".sd-plugin-sync-hint")).toHaveText(P.SAVED_HINT_TEXT);

    await cardBack.locator('[data-plugin-logs-toggle="true"]').click();
    const logsBox = cardBack.locator('[data-plugin-logs-box="true"]');
    await expect(logsBox).toBeVisible();
    await expect(logsBox).toContainText(P.LOGS_INTERVAL_SNIPPET);

    const rollbackBtn = cardBack.locator('[data-plugin-action="rollback"]');
    await expect(rollbackBtn).toBeVisible();
    await rollbackBtn.click();
    await expect(cardBack.getByLabel(P.UNIT_FIELD_ARIA)).toHaveValue("celsius");
    await expect(cardBack.getByLabel(P.THRESHOLD_FIELD_ARIA)).toHaveValue("80");
    await expect(batterySwitch).toHaveAttribute("aria-checked", "true");
    await expect(rollbackBtn).toHaveCount(0);

    await cardBack.locator('[data-plugin-flip-back="true"]').click();
    await expect(cardBack).toHaveCount(0);
    await expect(pluginWidget.locator("iframe")).toBeVisible();

    const resizeMenu = await openWidgetContextMenu(page, widgetId, true);
    await resizeMenu.getByRole("menuitemradio", { name: E2E_CONSTANTS.SIZE_SMALL_LABEL }).click();

    const popoverMenu = await openWidgetContextMenu(page, widgetId, true);
    await popoverMenu.getByRole("menuitem", { name: P.MENU_SETTINGS_LABEL }).click();

    const sidePopover = page.locator(`[data-plugin-inspector-popover="${P.PLUGIN_ID_FIRST}"]`);
    await expect(sidePopover).toBeVisible();
    await expect
      .poll(async () =>
        Math.abs((await requireBoundingBox(sidePopover)).width - P.INSPECTOR_WIDTH_PX),
      )
      .toBeLessThanOrEqual(P.WIDTH_TOLERANCE_PX);
    await expect
      .poll(async () =>
        (await readLastHitRegions(page)).some((item) => item.id === P.INSPECTOR_HIT_ID),
      )
      .toBe(true);
  });

  test("handles compile_error rollback, runtime_error AI diagnosis prefill, and stopped restart recovery", async ({
    page,
  }) => {
    await createPendingRustPlugin(page);
    await approvePendingRustPlugin(page);

    const pluginWidget = page.locator(E2E_CONSTANTS.RUST_PLUGIN_WIDGET_SELECTOR);

    await pushMockEvent(
      page,
      "plugin.stateChanged",
      buildMockPluginStatePayload({
        approvalState: "approved",
        enabled: false,
        status: "compile_error",
        lastError: P.COMPILE_ERROR_MSG,
        snapshotCount: 1,
      }),
    );

    const compileGate = pluginWidget.locator('[data-plugin-gate-status="compile_error"]');
    await expect(compileGate).toBeVisible();
    await expect(compileGate.locator('[data-plugin-root-cause="true"]')).toContainText(
      P.ROOT_CAUSE_COMPILE_PREFIX,
    );
    await expect(compileGate.locator(".sd-plugin-error-box")).toContainText(P.COMPILE_ERROR_MSG);

    const logsToggle = compileGate.locator('[data-plugin-error-logs-toggle="true"]');
    await expect(logsToggle).toHaveText(P.ERROR_LOGS_HIDE_LABEL);
    await logsToggle.click();
    await expect(compileGate.locator(".sd-plugin-error-box")).toHaveCount(0);
    await expect(logsToggle).toHaveText(P.ERROR_LOGS_SHOW_LABEL);
    await logsToggle.click();
    await expect(compileGate.locator(".sd-plugin-error-box")).toBeVisible();

    await compileGate.locator('[data-plugin-action="rollback"]').click();
    await expect(compileGate).toHaveCount(0);
    await expect(pluginWidget.frameLocator("iframe").locator("#sd-cpu")).toHaveText(
      E2E_CONSTANTS.RUST_PLUGIN_LIVE_CPU_TEXT,
    );

    await pushMockEvent(
      page,
      "plugin.stateChanged",
      buildMockPluginStatePayload({
        approvalState: "approved",
        enabled: false,
        status: "runtime_error",
        lastError: P.RUNTIME_ERROR_MSG,
        snapshotCount: 0,
      }),
    );

    const runtimeGate = pluginWidget.locator('[data-plugin-gate-status="runtime_error"]');
    await expect(runtimeGate).toBeVisible();
    await expect(runtimeGate.locator('[data-plugin-root-cause="true"]')).toContainText(
      P.ROOT_CAUSE_RUNTIME_PREFIX,
    );
    await runtimeGate.locator('[data-plugin-action="ai-fix"]').click();

    const promptInput = page.getByLabel(E2E_CONSTANTS.PROMPT_INPUT_ARIA);
    await expect(promptInput).toBeVisible();
    await expect(promptInput).toHaveValue(new RegExp(P.PLUGIN_ID_FIRST));
    await expect(promptInput).toHaveValue(/runtime_error/);
    await expect(promptInput).toHaveValue(/sensor channel closed/);
    await page.keyboard.press(E2E_CONSTANTS.ESCAPE_KEY);

    await pushMockEvent(
      page,
      "plugin.stateChanged",
      buildMockPluginStatePayload({
        approvalState: "approved",
        enabled: false,
        status: "stopped",
        lastError: null,
        snapshotCount: 0,
      }),
    );

    const stoppedGate = pluginWidget.locator('[data-plugin-gate-status="stopped"]');
    await expect(stoppedGate).toBeVisible();
    await stoppedGate.locator('[data-plugin-action="enable"]').click();
    await expect(stoppedGate).toHaveCount(0);
    await expect(pluginWidget.frameLocator("iframe").locator("#sd-cpu")).toHaveText(
      E2E_CONSTANTS.RUST_PLUGIN_LIVE_CPU_TEXT,
    );
  });
});
