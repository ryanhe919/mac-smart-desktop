// 覆盖 Store 层的事件同步、外观变更回滚与插件全生命周期突变 Hook 全分支。
import {
  BRIDGE_EVENT_TOPICS,
  BRIDGE_METHODS,
  type BridgeClient,
  CANVAS_COMMANDS,
  type CanvasCommandName,
  type StateSnapshot,
  type WidgetAppearance,
  createMockBridge,
} from "@bridge/index";
import { useWidgetAppearanceMutations } from "@store/appearanceMutations";
import { mergeSignalUpdate, subscribeBridgeEvents } from "@store/bridgeEventSync";
import { STORE_CONSTANTS } from "@store/constants";
import { usePluginLifecycleMutations } from "@store/pluginMutations";
import { act, renderHook } from "@testing-library/react";
import { useState } from "react";
import { describe, expect, it } from "vitest";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";

const ACTIVE_WIDGET_ID = "w-project-pods"; // 夹具内首个活跃组件标识
const SECOND_WIDGET_ID = "w-dev-ports"; // 夹具内第二个活跃组件标识
const TEST_TS = 1_760_000_000_000; // 确定性测试时间戳
const PLUGIN_TOPIC = "plugin.sys-monitor-1.metrics"; // 示例插件主题标识

/** 克隆标准桌面快照夹具并保证深拷贝隔离。 */
function cloneFixture(): StateSnapshot {
  return structuredClone(desktopSnapshotFixture) as StateSnapshot;
}

/** 创建允许按方法自定义响应或拒绝的最小可控 Bridge 替身。 */
function createCustomMockClient(
  overrideRequest: (method: string, params: unknown) => Promise<unknown>,
): BridgeClient {
  const base = createMockBridge(cloneFixture());
  return {
    ...base,
    request: (method, params) =>
      overrideRequest(method, params) as ReturnType<BridgeClient["request"]>,
  };
}

describe("store/bridgeEventSync signal merging and full topic subscription", () => {
  it("merges all 6 builtin signal topics cleanly", () => {
    const snap = cloneFixture();
    const s1 = mergeSignalUpdate(snap.signals, {
      signal: "projects.recent",
      data: { items: [], updatedAt: TEST_TS },
    });
    expect(s1["projects.recent"].updatedAt).toBe(TEST_TS);

    const s2 = mergeSignalUpdate(s1, {
      signal: "ports.listening",
      data: { items: [], updatedAt: TEST_TS + 1 },
    });
    expect(s2["ports.listening"].updatedAt).toBe(TEST_TS + 1);

    const s3 = mergeSignalUpdate(s2, {
      signal: "context.brief",
      data: { summary: "updated", workstreams: [], sourceMode: "rule", generatedAt: TEST_TS + 2 },
    });
    expect(s3["context.brief"].summary).toBe("updated");

    const s4 = mergeSignalUpdate(s3, {
      signal: "inbox.recent",
      data: { items: [], updatedAt: TEST_TS + 3 },
    });
    expect(s4["inbox.recent"].updatedAt).toBe(TEST_TS + 3);

    const s5 = mergeSignalUpdate(s4, {
      signal: "chrome.recent",
      data: { items: [], updatedAt: TEST_TS + 4 },
    });
    expect(s5["chrome.recent"].updatedAt).toBe(TEST_TS + 4);

    const s6 = mergeSignalUpdate(s5, {
      signal: "system.time",
      data: { now: TEST_TS + 5, timezone: "UTC", isoDate: "2026-01-01" },
    });
    expect(s6["system.time"].now).toBe(TEST_TS + 5);
  });

  it("handles null-safe updates and merges all 8 subscribed event topics until unsubscribed", () => {
    const client = createMockBridge(cloneFixture());
    let current: StateSnapshot | null = null;
    let error: string | null = "stale error";
    const commands: CanvasCommandName[] = [];

    const setSnapshot = (
      updater: StateSnapshot | null | ((prev: StateSnapshot | null) => StateSnapshot | null),
    ): void => {
      current = typeof updater === "function" ? updater(current) : updater;
    };
    const setError = (updater: string | null | ((prev: string | null) => string | null)): void => {
      error = typeof updater === "function" ? updater(error) : updater;
    };

    const unsub = subscribeBridgeEvents(client, setSnapshot, setError, (cmd) => commands.push(cmd));

    client.mockControls?.pushEvent(BRIDGE_EVENT_TOPICS.WINDOW_MODE_CHANGED, { mode: "hud" });
    client.mockControls?.pushEvent(BRIDGE_EVENT_TOPICS.THEME_UPDATED, cloneFixture().theme);
    client.mockControls?.pushEvent(BRIDGE_EVENT_TOPICS.SIGNAL_UPDATED, {
      signal: "system.time",
      data: { now: TEST_TS, timezone: "UTC", isoDate: "2026-01-01" },
    });
    client.mockControls?.pushEvent(
      BRIDGE_EVENT_TOPICS.PLANNER_STATUS,
      cloneFixture().plannerStatus,
    );
    client.mockControls?.pushEvent(BRIDGE_EVENT_TOPICS.PLUGIN_SIGNAL_UPDATED, {
      topic: PLUGIN_TOPIC,
      data: { cpu: 10 },
      ts: TEST_TS,
    });
    client.mockControls?.pushEvent(BRIDGE_EVENT_TOPICS.PLUGIN_STATE_CHANGED, {
      plugins: [],
      rustToolchain: cloneFixture().rustToolchain,
    });
    expect(current).toBeNull();

    const snap = cloneFixture();
    client.mockControls?.pushEvent(BRIDGE_EVENT_TOPICS.STATE_SNAPSHOT, snap);
    expect(current).not.toBeNull();
    expect(error).toBeNull();

    client.mockControls?.pushEvent(BRIDGE_EVENT_TOPICS.WINDOW_MODE_CHANGED, { mode: "hud" });
    client.mockControls?.pushEvent(BRIDGE_EVENT_TOPICS.THEME_UPDATED, {
      ...snap.theme,
      appearance: "light",
    });
    client.mockControls?.pushEvent(BRIDGE_EVENT_TOPICS.SIGNAL_UPDATED, {
      signal: "system.time",
      data: { now: TEST_TS, timezone: "UTC", isoDate: "2026-01-01" },
    });
    client.mockControls?.pushEvent(BRIDGE_EVENT_TOPICS.PLANNER_STATUS, {
      ...snap.plannerStatus,
      state: "thinking",
    });
    client.mockControls?.pushEvent(BRIDGE_EVENT_TOPICS.CANVAS_COMMAND, {
      command: CANVAS_COMMANDS.OPEN_DRAWER,
    });
    client.mockControls?.pushEvent(BRIDGE_EVENT_TOPICS.PLUGIN_SIGNAL_UPDATED, {
      topic: PLUGIN_TOPIC,
      data: { cpu: 42 },
      ts: TEST_TS,
    });
    client.mockControls?.pushEvent(BRIDGE_EVENT_TOPICS.PLUGIN_STATE_CHANGED, {
      plugins: [],
      rustToolchain: { ...snap.rustToolchain, checkedAt: TEST_TS },
    });

    const snapshotAfter = current as StateSnapshot | null;
    expect(snapshotAfter?.windowMode).toBe("hud");
    expect(snapshotAfter?.theme.appearance).toBe("light");
    expect(snapshotAfter?.signals["system.time"].now).toBe(TEST_TS);
    expect(snapshotAfter?.plannerStatus.state).toBe("thinking");
    expect(snapshotAfter?.pluginSignals[PLUGIN_TOPIC]?.data).toEqual({ cpu: 42 });
    expect(snapshotAfter?.rustToolchain.checkedAt).toBe(TEST_TS);
    expect(commands).toEqual([CANVAS_COMMANDS.OPEN_DRAWER]);

    unsub();
    client.mockControls?.pushEvent(BRIDGE_EVENT_TOPICS.CANVAS_COMMAND, {
      command: CANVAS_COMMANDS.ENTER_EDIT_MODE,
    });
    expect(commands).toEqual([CANVAS_COMMANDS.OPEN_DRAWER]);
    client.dispose();
  });
});

describe("store/appearanceMutations preview, persistence, backdrop pick and error handling", () => {
  it("manages preview entries, updates single/all appearance, restores batch and handles errors", async () => {
    const client = createMockBridge(cloneFixture());
    const { result } = renderHook(() => {
      const [snapshot, setSnapshot] = useState<StateSnapshot | null>(cloneFixture());
      const [errorMessage, setErrorMessage] = useState<string | null>(null);
      const actions = useWidgetAppearanceMutations(client, setSnapshot, setErrorMessage);
      return { snapshot, errorMessage, ...actions };
    });

    const preset: WidgetAppearance = { preset: "aurora_mesh", inkMode: "auto" };
    act(() => {
      result.current.setWidgetAppearancePreview(ACTIVE_WIDGET_ID, preset, true);
      result.current.setWidgetAppearancePreview(SECOND_WIDGET_ID, null);
    });
    expect(result.current.previewAppearances[ACTIVE_WIDGET_ID]?.isBlurPreviewing).toBe(true);

    act(() => {
      result.current.clearWidgetAppearancePreview("nonexistent-widget");
    });
    expect(Object.keys(result.current.previewAppearances)).toHaveLength(2);

    await act(async () => {
      await result.current.updateWidgetAppearance({
        widgetId: ACTIVE_WIDGET_ID,
        appearance: preset,
      });
    });
    expect(result.current.previewAppearances[ACTIVE_WIDGET_ID]).toBeUndefined();
    expect(result.current.previewAppearances[SECOND_WIDGET_ID]).toBeDefined();

    await act(async () => {
      await result.current.updateWidgetAppearance({
        widgetId: ACTIVE_WIDGET_ID,
        appearance: null,
        applyToAll: true,
      });
    });
    expect(Object.keys(result.current.previewAppearances)).toHaveLength(0);

    await act(async () => {
      await result.current.restoreBatchAppearances({
        [ACTIVE_WIDGET_ID]: preset,
        [SECOND_WIDGET_ID]: null,
      });
    });
    expect(
      result.current.snapshot?.widgets.find((w) => w.id === ACTIVE_WIDGET_ID)?.appearance,
    ).toEqual(preset);

    await act(async () => {
      const picked = await result.current.pickBackdropAsset({
        widgetId: ACTIVE_WIDGET_ID,
        mode: "file_picker",
      });
      expect(picked?.cancelled).toBe(false);
    });

    await act(async () => {
      const failed = await result.current.updateWidgetAppearance({
        widgetId: "w-missing",
        appearance: null,
      });
      expect(failed).toBeNull();
    });
    expect(result.current.errorMessage).not.toBeNull();

    await act(async () => {
      const failedPick = await result.current.pickBackdropAsset({
        widgetId: "w-missing",
        mode: "file_picker",
      });
      expect(failedPick).toBeNull();
    });
    expect(result.current.errorMessage).not.toBeNull();
    client.dispose();
  });

  it("preserves snapshot and preview when pickBackdropAsset returns cancelled: true", async () => {
    const client = createCustomMockClient(async (method) => {
      if (method === BRIDGE_METHODS.WIDGET_PICK_BACKDROP_ASSET) {
        return { cancelled: true };
      }
      throw new Error("unexpected");
    });
    const { result } = renderHook(() => {
      const [snapshot, setSnapshot] = useState<StateSnapshot | null>(cloneFixture());
      const [errorMessage, setErrorMessage] = useState<string | null>("old");
      const actions = useWidgetAppearanceMutations(client, setSnapshot, setErrorMessage);
      return { snapshot, errorMessage, ...actions };
    });

    act(() => {
      result.current.setWidgetAppearancePreview(ACTIVE_WIDGET_ID, { preset: "warm_paper" });
    });
    await act(async () => {
      const res = await result.current.pickBackdropAsset({
        widgetId: ACTIVE_WIDGET_ID,
        mode: "file_picker",
      });
      expect(res).toEqual({ cancelled: true });
    });
    expect(result.current.previewAppearances[ACTIVE_WIDGET_ID]).toBeDefined();
    expect(result.current.errorMessage).toBeNull();
    client.dispose();
  });
});

describe("store/pluginMutations full lifecycle and v2 error handling", () => {
  it("executes approve, setEnabled, updateConfig, invokeCommand, getLogs, rollback and remove", async () => {
    const client = createMockBridge(cloneFixture());
    const created = await client.request(BRIDGE_METHODS.WIDGET_SUBMIT_PROMPT, {
      prompt: "帮我做一个 Rust CPU 温度监控插件",
    });
    const pluginId = created.snapshot.plugins[0]?.id ?? "";

    const { result } = renderHook(() => {
      const [snapshot, setSnapshot] = useState<StateSnapshot | null>(created.snapshot);
      const [errorMessage, setErrorMessage] = useState<string | null>(null);
      const actions = usePluginLifecycleMutations(client, setSnapshot, setErrorMessage);
      return { snapshot, errorMessage, ...actions };
    });

    await act(async () => {
      await result.current.approvePlugin(pluginId);
    });
    expect(result.current.pendingPluginIds.size).toBe(0);
    expect(result.current.snapshot?.plugins[0]?.status).toBe("running");

    await act(async () => {
      const cmdRes = await result.current.invokePluginCommand({
        widgetId: created.widgetId,
        command: "refresh",
      });
      expect(cmdRes.command).toBe("refresh");
    });

    await act(async () => {
      const ok = await result.current.updatePluginConfig({
        pluginId,
        config: { unit: "fahrenheit" },
      });
      expect(ok).toBe(true);
    });

    await act(async () => {
      const logs = await result.current.getPluginLogs({ pluginId });
      expect(logs?.pluginId).toBe(pluginId);
    });

    await act(async () => {
      const rolled = await result.current.rollbackPlugin({ pluginId });
      expect(rolled).toBe(true);
    });

    await act(async () => {
      const rolledAgain = await result.current.rollbackPlugin({ pluginId });
      expect(rolledAgain).toBe(false);
    });
    expect(result.current.errorMessage).not.toBeNull();

    await act(async () => {
      await result.current.setPluginEnabled(pluginId, false);
    });
    expect(result.current.snapshot?.plugins[0]?.status).toBe("stopped");

    await act(async () => {
      await result.current.removePlugin(pluginId);
    });
    expect(result.current.snapshot?.plugins).toHaveLength(0);

    await act(async () => {
      const badLogs = await result.current.getPluginLogs({ pluginId: "missing" });
      expect(badLogs).toBeNull();
      const badCfg = await result.current.updatePluginConfig({
        pluginId: "missing",
        config: {},
      });
      expect(badCfg).toBe(false);
      await result.current.approvePlugin("missing");
    });
    expect(result.current.errorMessage).not.toBeNull();
    client.dispose();
  });

  it("sets fallback plugin error message on non-Error rejection", async () => {
    const client = createCustomMockClient(() => Promise.reject("raw plugin error"));
    const { result } = renderHook(() => {
      const [snapshot, setSnapshot] = useState<StateSnapshot | null>(cloneFixture());
      const [errorMessage, setErrorMessage] = useState<string | null>(null);
      const actions = usePluginLifecycleMutations(client, setSnapshot, setErrorMessage);
      return { snapshot, errorMessage, ...actions };
    });

    await act(async () => {
      await result.current.removePlugin("any-id");
    });
    expect(result.current.errorMessage).toBe(STORE_CONSTANTS.PLUGIN_ACTION_FAILED_MESSAGE);
    client.dispose();
  });
});
