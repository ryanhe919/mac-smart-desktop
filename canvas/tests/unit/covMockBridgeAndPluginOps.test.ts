// 覆盖 Mock Bridge 路由控制、事件派发、Rust 插件全生命周期与 v2 双向命令异常边界。
import { SIGNAL_TOPICS } from "@bridge/constants";
import {
  BRIDGE_CONSTANTS,
  BRIDGE_ERROR_MESSAGES,
  BRIDGE_EVENT_TOPICS,
  BRIDGE_METHODS,
  CANVAS_COMMANDS,
  type StateSnapshot,
  createMockBridge,
} from "@bridge/index";
import {
  getMockPluginLogs,
  invokeMockPluginCommand,
  rollbackMockPlugin,
  updateMockPluginConfig,
} from "@bridge/mockPluginCommandOps";
import {
  approveMockPlugin,
  createMockRustPluginBundle,
  isMockRustPluginPrompt,
  listMockPlugins,
  removeMockPlugin,
  scanLocalMockPlugins,
  setMockPluginEnabled,
} from "@bridge/mockPluginOps";
import { afterEach, describe, expect, it, vi } from "vitest";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";

const ACTIVE_WIDGET_ID = "w-project-pods"; // 夹具中存在的活跃小组件标识
const MISSING_WIDGET_ID = "w-does-not-exist"; // 不存在的组件标识
const MISSING_PLUGIN_ID = "missing-plugin-id"; // 不存在的插件标识
const TEST_TS = 1_760_000_000_000; // 确定性测试时间戳
const ACTION_OVERFLOW_COUNT = BRIDGE_CONSTANTS.MAX_MOCK_ACTION_HISTORY + 3; // 超过动作历史上限的调用次数

/** 克隆标准桌面状态快照夹具对象。 */
function cloneFixtureSnapshot(): StateSnapshot {
  return structuredClone(desktopSnapshotFixture) as StateSnapshot;
}

describe("mockBridge RPC routing, mockControls, events and error handling", () => {
  afterEach(() => {
    delete window[BRIDGE_CONSTANTS.GLOBAL_MOCK_CONTROLS_KEY];
  });

  it("handles dismissHUD, signal.refresh, action.invoke history cap and mockControls lifecycle", async () => {
    const bridge = createMockBridge();
    expect(bridge.mode).toBe("mock");
    expect(bridge.mockControls).toBeDefined();
    expect(window[BRIDGE_CONSTANTS.GLOBAL_MOCK_CONTROLS_KEY]).toBe(bridge.mockControls);

    const modeEvents: string[] = [];
    const signalTopics: string[] = [];
    const themeEvents: string[] = [];
    const commandEvents: string[] = [];
    const unsubMode = bridge.subscribe(BRIDGE_EVENT_TOPICS.WINDOW_MODE_CHANGED, ({ mode }) => {
      modeEvents.push(mode);
    });
    bridge.subscribe(BRIDGE_EVENT_TOPICS.SIGNAL_UPDATED, ({ signal }) => {
      signalTopics.push(signal);
    });
    bridge.subscribe(BRIDGE_EVENT_TOPICS.THEME_UPDATED, (theme) => {
      themeEvents.push(theme.appearance);
    });
    bridge.subscribe(BRIDGE_EVENT_TOPICS.CANVAS_COMMAND, ({ command }) => {
      commandEvents.push(command);
    });

    await bridge.request(BRIDGE_METHODS.CANVAS_DISMISS_HUD, {});
    expect(modeEvents).toEqual([]);

    bridge.mockControls?.setWindowMode("hud");
    await bridge.request(BRIDGE_METHODS.CANVAS_DISMISS_HUD, {});
    expect(modeEvents).toEqual(["hud", "desktop"]);
    unsubMode();
    bridge.mockControls?.setWindowMode("hud");
    expect(modeEvents).toEqual(["hud", "desktop"]);

    const allRefresh = await bridge.request(BRIDGE_METHODS.SIGNAL_REFRESH, {});
    expect(allRefresh.refreshedTopics).toEqual([...SIGNAL_TOPICS]);
    expect(signalTopics).toEqual([...SIGNAL_TOPICS]);

    const singleRefresh = await bridge.request(BRIDGE_METHODS.SIGNAL_REFRESH, {
      topics: ["system.time"],
    });
    expect(singleRefresh.refreshedTopics).toEqual(["system.time"]);

    bridge.mockControls?.setTheme({ appearance: "light" });
    bridge.mockControls?.emitCanvasCommand(CANVAS_COMMANDS.OPEN_DRAWER);
    bridge.mockControls?.pushEvent(BRIDGE_EVENT_TOPICS.CANVAS_COMMAND, {
      command: CANVAS_COMMANDS.ENTER_EDIT_MODE,
    });
    expect(themeEvents).toEqual(["light"]);
    expect(commandEvents).toEqual([CANVAS_COMMANDS.OPEN_DRAWER, CANVAS_COMMANDS.ENTER_EDIT_MODE]);

    await bridge.request(BRIDGE_METHODS.CANVAS_UPDATE_HIT_REGIONS, {
      regions: [{ x: 1, y: 2, width: 30, height: 40 }],
      isDragging: true,
    });
    expect(bridge.mockControls?.getLastHitRegions().isDragging).toBe(true);
    expect(bridge.mockControls?.getLastAction()).toBeNull();

    for (let idx = 0; idx < ACTION_OVERFLOW_COUNT; idx += 1) {
      await bridge.request(BRIDGE_METHODS.ACTION_INVOKE, {
        widgetId: ACTIVE_WIDGET_ID,
        action: { type: "copy_text", text: `copy-${idx}` },
      });
    }
    expect(bridge.mockControls?.getExecutedActions()).toHaveLength(
      BRIDGE_CONSTANTS.MAX_MOCK_ACTION_HISTORY,
    );
    expect(bridge.mockControls?.getLastAction()?.action).toEqual({
      type: "copy_text",
      text: `copy-${ACTION_OVERFLOW_COUNT - 1}`,
    });

    await expect(
      bridge.request(BRIDGE_METHODS.ACTION_INVOKE, {
        widgetId: MISSING_WIDGET_ID,
        action: { type: "copy_text", text: "x" },
      }),
    ).rejects.toMatchObject({ code: "WIDGET_NOT_FOUND" });

    await expect(
      bridge.request(BRIDGE_METHODS.ACTION_INVOKE, {
        widgetId: ACTIVE_WIDGET_ID,
        action: { type: "copy_text", text: "" },
      }),
    ).rejects.toMatchObject({
      code: "INVALID_PARAMS",
      message: BRIDGE_ERROR_MESSAGES.INVALID_ACTION,
    });

    const reportRes = await bridge.reportLog?.({ level: "warn", scope: "s", message: "m" });
    expect(reportRes).toEqual({ recorded: true });

    await bridge.request(BRIDGE_METHODS.WIDGET_SET_LOCKED, {
      widgetId: ACTIVE_WIDGET_ID,
      locked: false,
    });
    await bridge.request(BRIDGE_METHODS.WIDGET_UPDATE_PLACEMENT, {
      widgetId: ACTIVE_WIDGET_ID,
      grid: { x: 0, y: 0, w: 4, h: 3 },
      locked: false,
    });
    await bridge.request(BRIDGE_METHODS.WIDGET_UPDATE_STATE, {
      widgetId: ACTIVE_WIDGET_ID,
      state: { k: 1 },
    });
    await bridge.request(BRIDGE_METHODS.WIDGET_ARCHIVE, { widgetId: ACTIVE_WIDGET_ID });
    await bridge.request(BRIDGE_METHODS.WIDGET_RESTORE, {
      widgetId: ACTIVE_WIDGET_ID,
      locked: false,
    });
    await bridge.request(BRIDGE_METHODS.WIDGET_DELETE, { widgetId: ACTIVE_WIDGET_ID });

    const exportRes = await bridge.exportWidgetsPreset?.();
    expect(exportRes).toEqual({ opened: true });

    bridge.dispose();
    expect(window[BRIDGE_CONSTANTS.GLOBAL_MOCK_CONTROLS_KEY]).toBeUndefined();
  });

  it("wraps unknown RPC method invocation into INTERNAL_ERROR and wires plugin convenience methods", async () => {
    const bridge = createMockBridge();
    const unknownCall = (bridge.request as (m: string, p: unknown) => Promise<unknown>)(
      "nonexistent.method",
      {},
    );
    await expect(unknownCall).rejects.toMatchObject({
      code: "INTERNAL_ERROR",
      message: BRIDGE_ERROR_MESSAGES.INVALID_RESPONSE,
    });

    const promptRes = await bridge.request(BRIDGE_METHODS.WIDGET_SUBMIT_PROMPT, {
      prompt: "帮我做一个 Rust CPU 温度监控插件",
    });
    const listRes = await bridge.listPlugins?.();
    const pluginId = listRes?.plugins[0]?.id ?? "";
    expect(pluginId).not.toBe("");

    await bridge.approvePlugin?.(pluginId);
    const cmdRes = await bridge.invokePluginCommand?.({
      widgetId: promptRes.widgetId,
      command: "refresh",
      params: { fast: true },
    });
    expect(cmdRes?.command).toBe("refresh");

    const cfgRes = await bridge.updatePluginConfig?.({
      pluginId,
      config: { unit: "fahrenheit" },
      intervalMs: 1500,
    });
    expect(cfgRes?.plugin.intervalMs).toBe(1500);

    const logsRes = await bridge.getPluginLogs?.({ pluginId, limit: 2 });
    expect(logsRes?.lines).toHaveLength(2);
    expect(logsRes?.truncated).toBe(true);

    const rollbackRes = await bridge.rollbackPlugin?.({ pluginId });
    expect(rollbackRes?.plugin.snapshotCount).toBe(0);

    await bridge.setPluginEnabled?.(pluginId, false);
    const scanRes = await bridge.scanLocalPlugins?.();
    expect(scanRes?.plugins).toHaveLength(1);

    await bridge.updateWidgetAppearance?.({ widgetId: ACTIVE_WIDGET_ID, appearance: null });
    const pickRes = await bridge.pickBackdropAsset?.({
      widgetId: ACTIVE_WIDGET_ID,
      mode: "file_picker",
    });
    expect(pickRes?.cancelled).toBe(false);

    await bridge.removePlugin?.(pluginId);
    expect((await bridge.listPlugins?.())?.plugins).toHaveLength(0);
    bridge.dispose();
  });
});

describe("mockPluginOps and mockPluginCommandOps branch and error boundaries", () => {
  it("tests plugin prompt detection, toolchain init, enable/disable, scan and remove cleanup", () => {
    expect(isMockRustPluginPrompt("监控 CPU 和内存")).toBe(true);
    expect(isMockRustPluginPrompt("写个天气卡片")).toBe(false);

    const snapshot = cloneFixtureSnapshot();
    snapshot.rustToolchain = {
      ...snapshot.rustToolchain,
      available: false,
      rustcPath: null,
      cargoPath: null,
    };
    const emit = vi.fn();

    const bundle1 = createMockRustPluginBundle(snapshot, "Rust CPU 监控", 1, TEST_TS);
    expect(snapshot.rustToolchain.available).toBe(true);
    expect(snapshot.rustToolchain.wasmTargetAvailable).toBe(true);
    expect(listMockPlugins(snapshot).plugins).toHaveLength(1);

    Reflect.deleteProperty(snapshot.rustToolchain, "wasmTargetAvailable");
    const bundle2 = createMockRustPluginBundle(snapshot, "Rust 内存监控", 2, TEST_TS + 10);
    expect(snapshot.rustToolchain.wasmTargetAvailable).toBe(true);

    const pendingEnable = setMockPluginEnabled(snapshot, bundle1.plugin.id, true, emit);
    expect(pendingEnable.plugin.status).toBe("pending_approval");

    const approved = approveMockPlugin(snapshot, bundle1.plugin.id, emit);
    expect(approved.plugin.status).toBe("running");

    const stopped = setMockPluginEnabled(snapshot, bundle1.plugin.id, false, emit);
    expect(stopped.plugin.status).toBe("stopped");

    const reEnabled = setMockPluginEnabled(snapshot, bundle1.plugin.id, true, emit);
    expect(reEnabled.plugin.status).toBe("running");

    const scanned = scanLocalMockPlugins(snapshot, emit);
    expect(scanned.plugins).toHaveLength(2);

    snapshot.archivedWidgets.push(structuredClone(bundle1.widget));
    const removed = removeMockPlugin(snapshot, bundle1.plugin.id, emit);
    expect(removed.snapshot.plugins.map((p) => p.id)).toEqual([bundle2.plugin.id]);
    expect(removed.snapshot.widgets.some((w) => w.pluginId === bundle1.plugin.id)).toBe(false);
    expect(removed.snapshot.archivedWidgets.some((w) => w.pluginId === bundle1.plugin.id)).toBe(
      false,
    );

    expect(() => approveMockPlugin(snapshot, MISSING_PLUGIN_ID, emit)).toThrow(
      BRIDGE_ERROR_MESSAGES.PLUGIN_NOT_FOUND,
    );
    expect(() => setMockPluginEnabled(snapshot, MISSING_PLUGIN_ID, true, emit)).toThrow(
      BRIDGE_ERROR_MESSAGES.PLUGIN_NOT_FOUND,
    );
    expect(() => removeMockPlugin(snapshot, MISSING_PLUGIN_ID, emit)).toThrow(
      BRIDGE_ERROR_MESSAGES.PLUGIN_NOT_FOUND,
    );
  });

  it("tests invokeCommand, updateConfig, getLogs and rollback negative and edge paths", () => {
    const snapshot = cloneFixtureSnapshot();
    const emit = vi.fn();
    const bundle = createMockRustPluginBundle(snapshot, "Rust 磁盘监控", 1, TEST_TS);

    expect(() =>
      invokeMockPluginCommand(snapshot, { widgetId: ACTIVE_WIDGET_ID, command: "refresh" }, emit),
    ).toThrow(BRIDGE_ERROR_MESSAGES.PLUGIN_NOT_FOUND);

    expect(() =>
      invokeMockPluginCommand(
        snapshot,
        { widgetId: bundle.widget.id, command: "undeclared_cmd" },
        emit,
      ),
    ).toThrow(BRIDGE_ERROR_MESSAGES.PLUGIN_COMMAND_DENIED);

    expect(() =>
      invokeMockPluginCommand(snapshot, { widgetId: bundle.widget.id, command: "refresh" }, emit),
    ).toThrow(BRIDGE_ERROR_MESSAGES.PLUGIN_NOT_RUNNING);

    approveMockPlugin(snapshot, bundle.plugin.id, emit);
    const invoked = invokeMockPluginCommand(
      snapshot,
      { widgetId: bundle.widget.id, command: "refresh" },
      emit,
    );
    expect(invoked.pluginId).toBe(bundle.plugin.id);

    const targetPlugin = snapshot.plugins[0];
    if (targetPlugin !== undefined) {
      targetPlugin.topics = [];
      targetPlugin.lastError = "disk sensor timeout";
      targetPlugin.status = "runtime_error";
      targetPlugin.snapshotCount = 1;
      Reflect.deleteProperty(targetPlugin, "config");
      Reflect.deleteProperty(targetPlugin, "protocolVersion");
    }

    const logsWithErr = getMockPluginLogs(snapshot, { pluginId: bundle.plugin.id });
    expect(logsWithErr.truncated).toBe(false);
    expect(logsWithErr.lines.some((line) => line.includes("[ERROR] disk sensor timeout"))).toBe(
      true,
    );

    const updatedStopped = updateMockPluginConfig(
      snapshot,
      { pluginId: bundle.plugin.id, config: { showBattery: false }, intervalMs: 99_999_999 },
      emit,
    );
    expect(updatedStopped.plugin.intervalMs).toBe(BRIDGE_CONSTANTS.MAX_PLUGIN_INTERVAL_MS);

    const clampedMin = updateMockPluginConfig(
      snapshot,
      { pluginId: bundle.plugin.id, config: {}, intervalMs: 1 },
      emit,
    );
    expect(clampedMin.plugin.intervalMs).toBe(BRIDGE_CONSTANTS.MIN_PLUGIN_INTERVAL_MS);

    const rolled = rollbackMockPlugin(snapshot, { pluginId: bundle.plugin.id }, emit);
    expect(rolled.plugin.status).toBe("running");
    expect(rolled.plugin.lastError).toBeNull();
    expect(rolled.plugin.snapshotCount).toBe(0);

    if (targetPlugin !== undefined) {
      targetPlugin.status = "stopped";
      targetPlugin.snapshotCount = 1;
    }
    const rolledStopped = rollbackMockPlugin(snapshot, { pluginId: bundle.plugin.id }, emit);
    expect(rolledStopped.plugin.status).toBe("stopped");
    if (targetPlugin !== undefined) {
      Reflect.deleteProperty(targetPlugin, "snapshotCount");
      targetPlugin.status = "running";
    }

    const invokedNoTopic = invokeMockPluginCommand(
      snapshot,
      { widgetId: bundle.widget.id, command: "refresh" },
      emit,
    );
    expect(invokedNoTopic.data.telemetry).toEqual({});

    expect(() => rollbackMockPlugin(snapshot, { pluginId: bundle.plugin.id }, emit)).toThrow(
      BRIDGE_ERROR_MESSAGES.PLUGIN_ROLLBACK_FAILED,
    );

    expect(() => getMockPluginLogs(snapshot, { pluginId: MISSING_PLUGIN_ID })).toThrow(
      BRIDGE_ERROR_MESSAGES.PLUGIN_NOT_FOUND,
    );
  });
});
