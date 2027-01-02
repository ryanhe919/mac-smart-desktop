// 全面验证 ADR-0014 脚手架样式、标题去重识别、版本化存储信封、UI 工具集与 defineWidget 运行时契约。
import { SANDBOX_MESSAGE_TYPES } from "@widgets/sandbox/constants";
import { hasEmbeddedSandboxTitle } from "@widgets/sandbox/sandboxDocument";
import { buildSandboxScaffoldStyles } from "@widgets/sandbox/sandboxScaffoldStyles";
import { describe, expect, it, vi } from "vitest";
import widgetScaffoldFixture from "../../../shared/fixtures/widget-scaffold.fixture.json";
import {
  CANONICAL_WIDGET_SCAFFOLD_SLOTS,
  SANDBOX_CONTRACT_HELPER_CONSTANTS as HC,
} from "../helpers/constants";
import {
  describeSandboxWidgetContract,
  flushSandboxMicrotasks,
  mountSandboxWidget,
} from "../helpers/sandboxWidgetContract";
import { SANDBOX_WIDGET_RUNTIME_CONSTANTS as RC } from "./sandboxWidgetRuntimeConstants";

describe("sandboxScaffoldStyles & hasEmbeddedSandboxTitle", () => {
  it("generates all 15 canonical slot rules with zero nested backdrop-filter and theme overrides", () => {
    const rules = buildSandboxScaffoldStyles();
    const css = rules.join("\n");
    const zeroBlurRule = rules[0] ?? "";
    expect(zeroBlurRule).toContain(HC.ZERO_BACKDROP_RULE);
    for (const slot of CANONICAL_WIDGET_SCAFFOLD_SLOTS) {
      expect(zeroBlurRule).toContain(`.${slot}`);
      expect(css).toContain(`.${slot}`);
    }
    for (const marker of RC.REQUIRED_THEME_STYLE_MARKERS) {
      expect(css).toContain(marker);
    }
  });

  it("detects .sd-w-header and .sd-w-title while ignoring comment and style occurrences", () => {
    expect(hasEmbeddedSandboxTitle(RC.EMBEDDED_HEADER_DIV_HTML, RC.FALLBACK_TITLE)).toBe(true);
    expect(hasEmbeddedSandboxTitle(RC.EMBEDDED_TITLE_SPAN_HTML, RC.FALLBACK_TITLE)).toBe(true);
    expect(hasEmbeddedSandboxTitle(RC.COMMENT_ONLY_TITLE_HTML, RC.FALLBACK_TITLE)).toBe(false);
    expect(hasEmbeddedSandboxTitle(RC.STYLE_ONLY_TITLE_HTML, RC.FALLBACK_TITLE)).toBe(false);
  });
});

describe("SmartDesktop.storage versioned envelopes", () => {
  it("merges matching schemaVersion envelopes and preserves updatedAt", () => {
    const mounted = mountSandboxWidget({
      html: RC.MINIMAL_SCAFFOLD_SHELL_HTML,
      initialState: {
        schemaVersion: RC.SCHEMA_VERSION_1,
        data: { paused: true },
        updatedAt: RC.SAMPLE_TIMESTAMP_MS,
      },
    });
    try {
      const env = mounted.window.SmartDesktop.storage.getEnvelope(RC.SCHEMA_VERSION_1, {
        paused: false,
        filter: "all",
      });
      expect(env).toEqual({
        schemaVersion: RC.SCHEMA_VERSION_1,
        data: { paused: true, filter: "all" },
        updatedAt: RC.SAMPLE_TIMESTAMP_MS,
      });
    } finally {
      mounted.unmount();
    }
  });

  it("migrates legacy flat objects, falls back on version mismatch, and writes versioned envelopes", () => {
    const mounted = mountSandboxWidget({
      html: RC.MINIMAL_SCAFFOLD_SHELL_HTML,
      initialState: { paused: true, legacyTag: "v0" },
    });
    try {
      const migrated = mounted.window.SmartDesktop.storage.getEnvelope(RC.SCHEMA_VERSION_1, {
        paused: false,
        filter: "all",
      });
      expect(migrated).toEqual({
        schemaVersion: RC.SCHEMA_VERSION_1,
        data: { paused: true, filter: "all", legacyTag: "v0" },
        updatedAt: 0,
      });

      const written = mounted.window.SmartDesktop.storage.setEnvelope(RC.SCHEMA_VERSION_1, {
        paused: false,
        count: 3,
      });
      expect(written.schemaVersion).toBe(RC.SCHEMA_VERSION_1);
      expect(written.data).toEqual({ paused: false, count: 3 });
      expect(written.updatedAt).toBeGreaterThan(0);

      const storageSets = mounted.findMessages(SANDBOX_MESSAGE_TYPES.STORAGE_SET);
      expect(storageSets.length).toBe(1);
      expect(storageSets[0]?.patch).toEqual({
        schemaVersion: RC.SCHEMA_VERSION_1,
        data: { paused: false, count: 3 },
        updatedAt: written.updatedAt,
      });

      const mismatch = mounted.window.SmartDesktop.storage.getEnvelope(RC.SCHEMA_VERSION_2, {
        paused: true,
      });
      expect(mismatch).toEqual({
        schemaVersion: RC.SCHEMA_VERSION_2,
        data: { paused: true },
        updatedAt: 0,
      });
    } finally {
      mounted.unmount();
    }
  });
});

describe("SmartDesktop.ui safe rendering helpers", () => {
  it("escapes XSS vectors and updates text, view modes, empty/error boxes, and tone banners", () => {
    const mounted = mountSandboxWidget({ html: RC.MINIMAL_SCAFFOLD_SHELL_HTML });
    try {
      const ui = mounted.window.SmartDesktop.ui;
      expect(ui.escapeHtml(RC.XSS_PAYLOAD)).toBe(RC.XSS_ESCAPED);
      expect(ui.escapeAttr(RC.XSS_PAYLOAD)).toBe(RC.XSS_ESCAPED);

      const subtitle = ui.setText(mounted.root, '[data-slot="subtitle"]', RC.XSS_PAYLOAD);
      expect(subtitle?.textContent).toBe(RC.XSS_PAYLOAD);
      expect(subtitle?.querySelector("img")).toBeNull();
      expect(ui.setText(mounted.root, '[data-slot="non-existent"]', "x")).toBeNull();

      const loadingEl = mounted.root.querySelector(HC.LOADING_SLOT_SELECTOR) as HTMLElement;
      const contentEl = mounted.root.querySelector(HC.CONTENT_SLOT_SELECTOR) as HTMLElement;
      const errorEl = mounted.root.querySelector(HC.ERROR_SLOT_SELECTOR) as HTMLElement;
      errorEl.setAttribute("data-sd-cmd-error", "true");
      ui.setViewMode(mounted.root, "error", "Plugin offline");
      expect(loadingEl.hidden).toBe(true);
      expect(contentEl.hidden).toBe(true);
      expect(errorEl.hidden).toBe(false);
      expect(errorEl.textContent).toBe("Plugin offline");

      ui.setViewMode(mounted.root, "content");
      expect(contentEl.hidden).toBe(false);
      expect(errorEl.hidden).toBe(true);
      expect(errorEl.getAttribute("data-sd-cmd-error")).toBeNull();

      const listEl = mounted.root.querySelector('[data-slot="list"]');
      const emptyBox = ui.renderEmpty(listEl, RC.XSS_PAYLOAD);
      expect(emptyBox?.className).toBe("sd-empty");
      expect(emptyBox?.textContent).toBe(RC.XSS_PAYLOAD);
      expect(listEl?.querySelector("img")).toBeNull();

      const errBox = ui.renderError(listEl, "Recoverable failure");
      expect(errBox?.className).toBe("sd-w-error");
      expect(errBox?.textContent).toBe("Recoverable failure");

      const banner = ui.showBanner(mounted.root, "Updated", "success") as HTMLElement;
      expect(banner.hidden).toBe(false);
      expect(banner.classList.contains("sd-w-banner--success")).toBe(true);
      ui.showBanner(mounted.root, "Warning", "warning");
      expect(banner.classList.contains("sd-w-banner--success")).toBe(false);
      expect(banner.classList.contains("sd-w-banner--warning")).toBe(true);
      ui.showBanner(mounted.root, "   ");
      expect(banner.hidden).toBe(true);
    } finally {
      mounted.unmount();
    }
  });
});

describe("SmartDesktop.defineWidget lifecycle and declarative dispatch", () => {
  it("deduplicates topic subscriptions, hot-updates plugin config, and cleans up on destroy", () => {
    const mounted = mountSandboxWidget({
      html: RC.MINIMAL_SCAFFOLD_SHELL_HTML,
      initialPluginConfig: { limit: 5 },
    });
    try {
      const onSignal = vi.fn();
      const onConfigChange = vi.fn();
      const handle = mounted.window.SmartDesktop.defineWidget({
        id: "dedup-test",
        storageSchemaVersion: RC.SCHEMA_VERSION_1,
        defaultState: { count: 0 },
        topics: [RC.TOPIC_TIME, RC.TOPIC_TIME, RC.TOPIC_METRICS],
        onSignal,
        onConfigChange,
        render: vi.fn(),
      });
      const subTopics = mounted.findMessages(SANDBOX_MESSAGE_TYPES.SUBSCRIBE).map((m) => m.topic);
      expect(subTopics).toEqual([RC.TOPIC_TIME, RC.TOPIC_METRICS]);
      expect(handle.ctx.getConfig()).toEqual({ limit: 5 });

      mounted.pushPluginConfig({ limit: 12 });
      expect(onConfigChange).toHaveBeenCalledTimes(1);
      expect(handle.ctx.getConfig()).toEqual({ limit: 12 });

      mounted.pushSignal(RC.TOPIC_TIME, { now: RC.SAMPLE_TIMESTAMP_MS });
      expect(onSignal).toHaveBeenCalledTimes(1);

      mounted.clearMessages();
      handle.destroy();
      const unsubTopics = mounted
        .findMessages(SANDBOX_MESSAGE_TYPES.UNSUBSCRIBE)
        .map((m) => m.topic);
      expect(unsubTopics).toEqual([RC.TOPIC_TIME, RC.TOPIC_METRICS]);

      mounted.pushSignal(RC.TOPIC_TIME, { now: RC.SAMPLE_TIMESTAMP_MS + 1000 });
      mounted.pushPluginConfig({ limit: 20 });
      (mounted.root.querySelector('[data-sd-action="copy_text"]') as HTMLButtonElement).click();
      expect(onSignal).toHaveBeenCalledTimes(1);
      expect(onConfigChange).toHaveBeenCalledTimes(1);
      expect(mounted.findMessages(SANDBOX_MESSAGE_TYPES.ACTION)).toEqual([]);
    } finally {
      mounted.unmount();
    }
  });

  it("prevents re-entrant data-sd-command clicks, displays errors, and dispatches data-sd-action", async () => {
    const mounted = mountSandboxWidget({ html: RC.MINIMAL_SCAFFOLD_SHELL_HTML });
    try {
      const onCommandSuccess = vi.fn();
      const onCommandError = vi.fn();
      mounted.window.SmartDesktop.defineWidget({
        id: "cmd-test",
        storageSchemaVersion: RC.SCHEMA_VERSION_1,
        defaultState: {},
        onCommandSuccess,
        onCommandError,
        render: vi.fn(),
      });
      const refreshBtn = mounted.root.querySelector(
        '[data-sd-command="refresh"]',
      ) as HTMLButtonElement;
      refreshBtn.click();
      refreshBtn.click();
      expect(refreshBtn.disabled).toBe(true);
      expect(refreshBtn.getAttribute(HC.BUSY_ATTR)).toBe("true");
      const invokes = mounted.findMessages(SANDBOX_MESSAGE_TYPES.PLUGIN_INVOKE);
      expect(invokes.length).toBe(1);

      mounted.pushPluginResult(String(invokes[0]?.callId), {
        ok: false,
        error: { code: "PLUGIN_COMMAND_FAILED", message: "Sensor busy" },
      });
      await flushSandboxMicrotasks();
      expect(refreshBtn.disabled).toBe(false);
      expect(refreshBtn.getAttribute(HC.BUSY_ATTR)).toBeNull();
      expect(onCommandError).toHaveBeenCalledTimes(1);
      const errorEl = mounted.root.querySelector(HC.ERROR_SLOT_SELECTOR) as HTMLElement;
      expect(errorEl.hidden).toBe(false);
      expect(errorEl.textContent).toBe("Sensor busy");

      mounted.clearMessages();
      refreshBtn.click();
      const secondInvokes = mounted.findMessages(SANDBOX_MESSAGE_TYPES.PLUGIN_INVOKE);
      mounted.pushPluginResult(String(secondInvokes[0]?.callId), {
        ok: true,
        data: { ok: true, updatedAt: RC.SAMPLE_TIMESTAMP_MS },
      });
      await flushSandboxMicrotasks();
      expect(onCommandSuccess).toHaveBeenCalledTimes(1);
      expect(errorEl.hidden).toBe(true);

      const badBtn = mounted.root.querySelector(
        '[data-sd-command="bad_json"]',
      ) as HTMLButtonElement;
      badBtn.click();
      expect(errorEl.hidden).toBe(false);

      const copyBtn = mounted.root.querySelector(
        '[data-sd-action="copy_text"]',
      ) as HTMLButtonElement;
      copyBtn.click();
      const actions = mounted.findMessages(SANDBOX_MESSAGE_TYPES.ACTION);
      expect(actions.length).toBe(1);
      expect(actions[0]?.action).toEqual({ type: RC.ACTION_COPY, text: "Hello" });
    } finally {
      mounted.unmount();
    }
  });

  it("catches render exceptions gracefully and surfaces the error in [data-slot=error]", () => {
    const mounted = mountSandboxWidget({ html: RC.MINIMAL_SCAFFOLD_SHELL_HTML });
    try {
      mounted.window.SmartDesktop.defineWidget({
        id: "render-crash",
        storageSchemaVersion: RC.SCHEMA_VERSION_1,
        defaultState: {},
        render() {
          throw new Error("Simulated render boom");
        },
      });
      const errorEl = mounted.root.querySelector(HC.ERROR_SLOT_SELECTOR) as HTMLElement;
      expect(errorEl.hidden).toBe(false);
      expect(errorEl.textContent).toBe("Simulated render boom");
    } finally {
      mounted.unmount();
    }
  });
});

describeSandboxWidgetContract({
  name: "reference-focus-monitor-15-slots",
  scaffold: widgetScaffoldFixture as Record<string, unknown>,
  html: RC.REFERENCE_WIDGET_HTML,
  sampleSignals: {
    [RC.TOPIC_METRICS]: {
      paused: false,
      activeMinutes: 25,
      items: [{ label: "Deep Work", value: "25m" }],
      updatedAt: RC.SAMPLE_TIMESTAMP_MS,
    },
  },
  commandCases: [
    {
      selector: '[data-sd-command="refresh"]',
      expectedCommand: RC.CMD_REFRESH,
      mockResponse: { ok: true, updatedAt: RC.SAMPLE_TIMESTAMP_MS },
    },
    {
      selector: '[data-sd-command="toggle"]',
      expectedCommand: RC.CMD_TOGGLE,
      expectedParams: { paused: true },
      mockResponse: { ok: true, data: { paused: true }, updatedAt: RC.SAMPLE_TIMESTAMP_MS },
      assertStorageEnvelope: {
        schemaVersion: RC.SCHEMA_VERSION_1,
        data: { paused: true },
      },
      assertAfter: (mounted) => {
        const badge = mounted.root.querySelector('[data-slot="status-badge"]');
        expect(badge?.textContent).toBe("已暂停");
      },
    },
  ],
  actionCases: [
    {
      selector: '[data-sd-action="copy_text"]',
      expectedAction: RC.ACTION_COPY,
      expectedParams: { text: "Focus summary" },
    },
  ],
});
