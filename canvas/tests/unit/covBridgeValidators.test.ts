// 覆盖 bridge/validators 的响应封包互斥、事件主题边界与全部 RPC 方法结果校验分支。
import { BRIDGE_ENVELOPE_KINDS } from "@bridge/constants";
import {
  BRIDGE_CONSTANTS,
  BRIDGE_EVENT_TOPICS,
  BRIDGE_METHODS,
  CANVAS_COMMANDS,
  isBridgeResponse,
  isCanvasCommandName,
  isCanvasCommandPayload,
  isPresetExportWidgetsResult,
  parseBridgeEvent,
  validateCanvasReportLogResult,
  validateMethodResult,
} from "@bridge/index";
import { isBridgeError } from "@bridge/validators";
import { describe, expect, it } from "vitest";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";

const VALID_SHA256 = "a".repeat(64); // 合法 64 位小写十六进制哈希值
const TEST_TS = 1_760_000_000_000; // 合法非负整数时间戳
const TEST_WIDGET_ID = "w-project-pods"; // 示例活跃组件标识
const TEST_PLUGIN_ID = "sys-monitor-1"; // 示例插件标识
const TEST_PLUGIN_TOPIC = "plugin.sys-monitor-1.metrics"; // 示例插件主题
const OVERLONG_ID = "a".repeat(BRIDGE_CONSTANTS.MAX_ID_LENGTH + 1); // 超长协议标识符

/** 构造合法单条 Rust 插件元数据摘要对象。 */
function makePluginSummary(): Record<string, unknown> {
  return {
    id: TEST_PLUGIN_ID,
    name: "系统监控",
    description: "采集本机指标",
    version: "0.1.0",
    buildKind: "rustc_single",
    source: "ai_generated",
    topics: [TEST_PLUGIN_TOPIC],
    permissions: {
      readSystemMetrics: true,
      readFilesystemPaths: [],
      networkLocalhost: false,
      spawnSubprocess: false,
    },
    intervalMs: 2000,
    approvalState: "approved",
    enabled: true,
    status: "running",
    sourceHash: VALID_SHA256,
    sourcePreview: "fn main() {}",
    lastError: null,
    lastSignalAt: TEST_TS,
    createdAt: TEST_TS,
    updatedAt: TEST_TS,
  };
}

describe("validators response, event envelope and method result guards", () => {
  it("enforces BridgeError, BridgeResponse mutual exclusivity and strict command/result keys", () => {
    expect(isBridgeError(null)).toBe(false);
    expect(isBridgeError({ code: "INTERNAL_ERROR", message: "ok" })).toBe(true);
    expect(isBridgeError({ code: "UNKNOWN_XYZ", message: "ok" })).toBe(false);

    expect(
      isBridgeResponse({ kind: BRIDGE_ENVELOPE_KINDS.RESPONSE, id: "r1", ok: true, result: {} }),
    ).toBe(true);
    expect(
      isBridgeResponse({
        kind: BRIDGE_ENVELOPE_KINDS.RESPONSE,
        id: "r1",
        ok: true,
        result: {},
        error: { code: "INTERNAL_ERROR", message: "x" },
      }),
    ).toBe(false);
    expect(
      isBridgeResponse({
        kind: BRIDGE_ENVELOPE_KINDS.RESPONSE,
        id: "r1",
        ok: false,
        error: { code: "INTERNAL_ERROR", message: "x" },
        result: {},
      }),
    ).toBe(false);
    expect(isBridgeResponse({ kind: BRIDGE_ENVELOPE_KINDS.RESPONSE, id: "r1", ok: "true" })).toBe(
      false,
    );
    expect(
      isBridgeResponse({
        kind: BRIDGE_ENVELOPE_KINDS.RESPONSE,
        id: OVERLONG_ID,
        ok: true,
        result: {},
      }),
    ).toBe(false);

    expect(isCanvasCommandName(CANVAS_COMMANDS.ENTER_EDIT_MODE)).toBe(true);
    expect(isCanvasCommandName("bad_cmd")).toBe(false);
    expect(isCanvasCommandPayload({ command: CANVAS_COMMANDS.OPEN_DRAWER })).toBe(true);
    expect(isCanvasCommandPayload({ command: CANVAS_COMMANDS.OPEN_DRAWER, extra: 1 })).toBe(false);
    expect(validateCanvasReportLogResult({ recorded: true })).toBe(true);
    expect(validateCanvasReportLogResult({ recorded: true, extra: 1 })).toBe(false);
    expect(isPresetExportWidgetsResult({ opened: true })).toBe(true);
    expect(isPresetExportWidgetsResult({ opened: false })).toBe(false);
    expect(isPresetExportWidgetsResult({ opened: true, extra: 1 })).toBe(false);
  });

  it("rejects malformed event envelopes and invalid payloads for every bridge event topic", () => {
    expect(parseBridgeEvent(null)).toBeNull();
    expect(
      parseBridgeEvent({
        kind: BRIDGE_ENVELOPE_KINDS.EVENT,
        topic: BRIDGE_EVENT_TOPICS.WINDOW_MODE_CHANGED,
        payload: { mode: "hud" },
        ts: TEST_TS,
        extra: 1,
      }),
    ).toBeNull();
    expect(
      parseBridgeEvent({
        kind: BRIDGE_ENVELOPE_KINDS.EVENT,
        topic: "unknown.topic",
        payload: {},
        ts: TEST_TS,
      }),
    ).toBeNull();

    for (const topic of Object.values(BRIDGE_EVENT_TOPICS)) {
      expect(
        parseBridgeEvent({
          kind: BRIDGE_ENVELOPE_KINDS.EVENT,
          topic,
          payload: { invalid: true },
          ts: TEST_TS,
        }),
      ).toBeNull();
    }
  });

  it("validates positive and negative results across all RPC methods", () => {
    const snap = structuredClone(desktopSnapshotFixture);
    const firstWidget = desktopSnapshotFixture.widgets[0];
    const plugin = makePluginSummary();

    expect(validateMethodResult(BRIDGE_METHODS.CANVAS_READY, snap)).not.toBeNull();
    expect(validateMethodResult(BRIDGE_METHODS.CANVAS_UPDATE_HIT_REGIONS, {})).toEqual({});
    expect(validateMethodResult(BRIDGE_METHODS.CANVAS_UPDATE_HIT_REGIONS, null)).toBeNull();
    expect(validateMethodResult(BRIDGE_METHODS.CANVAS_DISMISS_HUD, {})).toEqual({});
    expect(
      validateMethodResult(BRIDGE_METHODS.WIDGET_UPDATE_PLACEMENT, { widget: firstWidget }),
    ).not.toBeNull();
    expect(validateMethodResult(BRIDGE_METHODS.WIDGET_SET_LOCKED, { widget: null })).toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.WIDGET_UPDATE_STATE, {
        widgetId: TEST_WIDGET_ID,
        updatedAt: TEST_TS,
      }),
    ).not.toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.WIDGET_UPDATE_STATE, {
        widgetId: OVERLONG_ID,
        updatedAt: TEST_TS,
      }),
    ).toBeNull();
    expect(validateMethodResult(BRIDGE_METHODS.WIDGET_ARCHIVE, { snapshot: snap })).not.toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.WIDGET_RESTORE, {
        widgetId: TEST_WIDGET_ID,
        snapshot: snap,
      }),
    ).not.toBeNull();
    expect(validateMethodResult(BRIDGE_METHODS.WIDGET_DELETE, { snapshot: null })).toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.SIGNAL_REFRESH, { refreshedTopics: ["system.time"] }),
    ).not.toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.SIGNAL_REFRESH, { refreshedTopics: ["bad"] }),
    ).toBeNull();
    expect(validateMethodResult(BRIDGE_METHODS.ACTION_INVOKE, { executed: true })).not.toBeNull();
    expect(validateMethodResult(BRIDGE_METHODS.ACTION_INVOKE, { executed: false })).toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.PLUGIN_LIST, {
        plugins: [plugin],
        rustToolchain: desktopSnapshotFixture.rustToolchain,
      }),
    ).not.toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.PLUGIN_UPDATE_CONFIG, { plugin, snapshot: snap }),
    ).not.toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.PLUGIN_ROLLBACK, { plugin, snapshot: snap }),
    ).not.toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.WIDGET_UPDATE_APPEARANCE, {
        widget: firstWidget,
        snapshot: snap,
      }),
    ).not.toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.WIDGET_PICK_BACKDROP_ASSET, { cancelled: true }),
    ).not.toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.ASSISTANT_UNDO_TURN, {
        sessionId: "s1",
        undoneTurnId: "t1",
        reply: "ok",
        canUndo: false,
        snapshot: snap,
      }),
    ).not.toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE, {
        sessionId: "s1",
        turnId: "t1",
        reply: "done",
        toolCalls: [],
        canUndo: false,
        visualScore: null,
        pendingConfirmation: null,
        snapshot: snap,
      }),
    ).not.toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.ASSISTANT_RESET_SESSION, {
        sessionId: "s1",
        cleared: true,
      }),
    ).not.toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.PLUGIN_APPROVE, { plugin, snapshot: snap }),
    ).not.toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.PLUGIN_SET_ENABLED, { plugin, snapshot: snap }),
    ).not.toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.PLUGIN_SCAN_LOCAL, {
        plugins: [plugin],
        rustToolchain: desktopSnapshotFixture.rustToolchain,
        snapshot: snap,
      }),
    ).not.toBeNull();
    expect(validateMethodResult(BRIDGE_METHODS.PLUGIN_REMOVE, { snapshot: snap })).not.toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.PLUGIN_INVOKE_COMMAND, {
        pluginId: TEST_PLUGIN_ID,
        command: "refresh",
        data: { ok: true },
        durationMs: 10,
      }),
    ).not.toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.PLUGIN_GET_LOGS, {
        pluginId: TEST_PLUGIN_ID,
        lines: ["ok"],
        truncated: false,
      }),
    ).not.toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.PRESET_EXPORT_WIDGETS, { opened: true }),
    ).not.toBeNull();
  });
});
