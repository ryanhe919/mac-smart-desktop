// 验证 Bridge 入站契约校验失败时的字段级诊断精确路径与原生通道结构化告警行为。
import { BRIDGE_ENVELOPE_KINDS } from "@bridge/constants";
import {
  BRIDGE_CONSTANTS,
  BRIDGE_ERROR_MESSAGES,
  BRIDGE_EVENT_TOPICS,
  BRIDGE_METHODS,
  type BridgeMethodName,
  canvasLogger,
  createNativeBridge,
  diagnoseBridgeEnvelopeFailure,
  diagnoseMethodResultFailure,
  parseBridgeEvent,
  validateMethodResult,
} from "@bridge/index";
import { afterEach, describe, expect, it, vi } from "vitest";
import { BRIDGE_DIAGNOSTICS_TEST_CONSTANTS as C } from "./bridgeValidationDiagnosticsConstants";
import {
  cleanupNativeGlobals,
  cloneSnapshot,
  expectBridgeErrorContaining,
  installMockWebKit,
  pushFromNative,
} from "./nativeBridgeTestSupport";

/** 构造可覆盖单个字段的合法 Rust 插件元数据摘要测试对象。 */
function makePluginSummary(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    id: C.PLUGIN_ID,
    name: C.PLUGIN_NAME,
    description: C.PLUGIN_DESC_VALID,
    version: C.PLUGIN_VERSION,
    buildKind: "rustc_single",
    source: "ai_generated",
    topics: [C.PLUGIN_TOPIC],
    permissions: {
      readSystemMetrics: true,
      readFilesystemPaths: [],
      networkLocalhost: false,
      spawnSubprocess: false,
    },
    intervalMs: C.VALID_PLUGIN_INTERVAL_MS,
    approvalState: "approved",
    enabled: true,
    status: "running",
    sourceHash: C.VALID_SHA256,
    sourcePreview: C.VALID_SOURCE_PREVIEW,
    lastError: null,
    lastSignalAt: C.VALID_TS_MS,
    createdAt: C.VALID_TS_MS,
    updatedAt: C.VALID_TS_MS,
    ...overrides,
  };
}

/** 构造附带单条可定制插件摘要的桌面全量状态快照对象。 */
function makeSnapshotWithPlugin(
  pluginOverrides: Record<string, unknown> = {},
): Record<string, unknown> {
  const snapshot = cloneSnapshot() as unknown as Record<string, unknown>;
  snapshot.plugins = [makePluginSummary(pluginOverrides)];
  return snapshot;
}

/** 构造首个小组件网格矩形不合法的桌面全量状态快照对象。 */
function makeSnapshotWithBadWidgetGrid(): Record<string, unknown> {
  const snapshot = cloneSnapshot();
  const [firstWidget, ...restWidgets] = snapshot.widgets;
  if (firstWidget === undefined) {
    throw new Error(C.MISSING_WIDGET_FIXTURE_ERROR);
  }
  return {
    ...snapshot,
    widgets: [
      {
        ...firstWidget,
        grid: {
          x: C.INVALID_GRID_NEGATIVE_X,
          y: C.VALID_GRID_Y,
          w: C.INVALID_GRID_ZERO_W,
          h: C.VALID_GRID_H,
        },
      },
      ...restWidgets,
    ],
  };
}

/** 构造可覆盖局部字段的 assistant.sendMessage RPC 响应测试对象。 */
function makeAssistantResult(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    sessionId: C.SESSION_ID,
    turnId: C.TURN_ID,
    reply: C.VALID_REPLY,
    toolCalls: [],
    canUndo: false,
    visualScore: null,
    pendingConfirmation: null,
    snapshot: cloneSnapshot(),
    ...overrides,
  };
}

/** 构造原生入站事件封包测试对象。 */
function makeEventEnvelope(
  topic: string,
  payload: unknown,
  ts: number = C.VALID_TS_MS,
): Record<string, unknown> {
  return {
    kind: BRIDGE_ENVELOPE_KINDS.EVENT,
    topic,
    payload,
    ts,
  };
}

/** 断言指定 RPC 方法的原始响应结果未通过契约校验并产出精确字段级诊断文案。 */
function expectInvalidMethodDiagnosis(
  method: BridgeMethodName,
  rawResult: unknown,
  expectedReason: string,
): void {
  expect(validateMethodResult(method, rawResult)).toBeNull();
  expect(diagnoseMethodResultFailure(method, rawResult)).toBe(expectedReason);
}

/** 向原生桥接接收器推入指定请求编号的成功 RPC 响应封包。 */
function pushSuccessResponse(id: string, result: unknown): void {
  pushFromNative({ kind: BRIDGE_ENVELOPE_KINDS.RESPONSE, id, ok: true, result });
}

describe("diagnoseMethodResultFailure field-level precision", () => {
  it("pinpoints snapshot.plugins[0](agent-office).description length 244 exceeding max 240 in assistant.sendMessage", () => {
    const overlongDescription = C.FILL_CHAR.repeat(C.PLUGIN_DESC_OVERFLOW_LEN);
    const rawResult = makeAssistantResult({
      snapshot: makeSnapshotWithPlugin({ description: overlongDescription }),
    });

    expect(validateMethodResult(BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE, rawResult)).toBeNull();
    const reason = diagnoseMethodResultFailure(BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE, rawResult);
    expect(reason).toBe(C.EXPECTED_PLUGIN_DESC_REASON);
    expect(reason).toContain(C.EXPECTED_PLUGIN_DESC_PATH);
    expect(reason).toContain(String(C.PLUGIN_DESC_OVERFLOW_LEN));
    expect(reason).toContain(String(C.PLUGIN_DESC_MAX_LEN));
  });

  it("diagnoses unexpected keys, overlong reply and invalid steps[0].durationMs in assistant.sendMessage", () => {
    expectInvalidMethodDiagnosis(
      BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE,
      makeAssistantResult({ [C.UNEXPECTED_TOP_KEY]: true }),
      C.EXPECTED_UNEXPECTED_KEYS_REASON,
    );
    expectInvalidMethodDiagnosis(
      BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE,
      makeAssistantResult({ reply: C.FILL_CHAR.repeat(C.REPLY_OVERFLOW_LEN) }),
      C.EXPECTED_REPLY_OVERFLOW_REASON,
    );
    expectInvalidMethodDiagnosis(
      BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE,
      makeAssistantResult({
        steps: [
          {
            stepIndex: C.STEP_INDEX_ZERO,
            status: "completed",
            durationMs: C.STEP_DURATION_OVERFLOW_MS,
            toolCalls: [],
          },
        ],
      }),
      C.EXPECTED_STEP_DURATION_REASON,
    );
  });

  it("diagnoses widgets[i](id).grid, rustToolchain.diagnostic in snapshot and signal.refresh topics", () => {
    expectInvalidMethodDiagnosis(
      BRIDGE_METHODS.CANVAS_READY,
      makeSnapshotWithBadWidgetGrid(),
      C.EXPECTED_WIDGET_GRID_REASON,
    );

    const badToolchainSnapshot = cloneSnapshot();
    badToolchainSnapshot.rustToolchain.diagnostic = C.FILL_CHAR.repeat(
      C.TOOLCHAIN_DIAG_OVERFLOW_LEN,
    );
    expectInvalidMethodDiagnosis(
      BRIDGE_METHODS.CANVAS_READY,
      badToolchainSnapshot,
      C.EXPECTED_TOOLCHAIN_DIAG_REASON,
    );

    expectInvalidMethodDiagnosis(
      BRIDGE_METHODS.SIGNAL_REFRESH,
      { refreshedTopics: [C.INVALID_SIGNAL_TOPIC] },
      C.EXPECTED_REFRESH_TOPIC_REASON,
    );
  });

  it("diagnoses plugin.list and widget.updateAppearance invalid field paths", () => {
    const baseSnapshot = cloneSnapshot();
    expectInvalidMethodDiagnosis(
      BRIDGE_METHODS.PLUGIN_LIST,
      {
        plugins: [makePluginSummary({ intervalMs: C.PLUGIN_INTERVAL_TOO_SMALL_MS })],
        rustToolchain: baseSnapshot.rustToolchain,
      },
      C.EXPECTED_PLUGIN_INTERVAL_REASON,
    );
    expectInvalidMethodDiagnosis(
      BRIDGE_METHODS.PLUGIN_LIST,
      {
        plugins: [makePluginSummary()],
        rustToolchain: {
          ...baseSnapshot.rustToolchain,
          diagnostic: C.FILL_CHAR.repeat(C.TOOLCHAIN_DIAG_OVERFLOW_LEN),
        },
      },
      C.EXPECTED_TOOLCHAIN_DIAG_REASON,
    );
    expectInvalidMethodDiagnosis(
      BRIDGE_METHODS.WIDGET_UPDATE_APPEARANCE,
      {
        widget: {
          ...baseSnapshot.widgets[0],
          appearance: { surfaceOpacity: C.INVALID_SURFACE_OPACITY },
        },
        snapshot: baseSnapshot,
      },
      C.EXPECTED_APPEARANCE_OPACITY_REASON,
    );
    expectInvalidMethodDiagnosis(
      BRIDGE_METHODS.WIDGET_UPDATE_APPEARANCE,
      {
        widget: baseSnapshot.widgets[0],
        snapshot: baseSnapshot,
        [C.UNEXPECTED_APPEARANCE_KEY]: true,
      },
      C.EXPECTED_APPEARANCE_EXTRA_KEY_REASON,
    );
  });
});

describe("diagnoseBridgeEnvelopeFailure topic and field diagnostics", () => {
  it("diagnoses malformed state.snapshot and plugin.stateChanged envelopes with topic and reason", () => {
    const snapshotEnvelope = makeEventEnvelope(
      BRIDGE_EVENT_TOPICS.STATE_SNAPSHOT,
      makeSnapshotWithBadWidgetGrid(),
    );
    expect(parseBridgeEvent(snapshotEnvelope)).toBeNull();
    expect(diagnoseBridgeEnvelopeFailure(snapshotEnvelope)).toEqual({
      topic: BRIDGE_EVENT_TOPICS.STATE_SNAPSHOT,
      reason: C.EXPECTED_EVENT_WIDGET_GRID_REASON,
    });

    const pluginEnvelope = makeEventEnvelope(BRIDGE_EVENT_TOPICS.PLUGIN_STATE_CHANGED, {
      plugins: [makePluginSummary({ description: C.FILL_CHAR.repeat(C.PLUGIN_DESC_OVERFLOW_LEN) })],
      rustToolchain: cloneSnapshot().rustToolchain,
    });
    expect(parseBridgeEvent(pluginEnvelope)).toBeNull();
    expect(diagnoseBridgeEnvelopeFailure(pluginEnvelope)).toEqual({
      topic: BRIDGE_EVENT_TOPICS.PLUGIN_STATE_CHANGED,
      reason: C.EXPECTED_EVENT_PLUGIN_DESC_REASON,
    });
  });

  it("diagnoses malformed assistant.progress, signal.updated and theme.updated envelopes", () => {
    const progressEnvelope = makeEventEnvelope(BRIDGE_EVENT_TOPICS.ASSISTANT_PROGRESS, {
      sessionId: C.SESSION_ID,
      turnId: C.TURN_ID,
      phase: C.INVALID_PHASE,
      stepIndex: C.STEP_INDEX_ZERO,
      tool: null,
      callId: null,
      message: C.PROGRESS_MSG,
      errorCode: null,
    });
    expect(parseBridgeEvent(progressEnvelope)).toBeNull();
    expect(diagnoseBridgeEnvelopeFailure(progressEnvelope)).toEqual({
      topic: BRIDGE_EVENT_TOPICS.ASSISTANT_PROGRESS,
      reason: C.EXPECTED_PROGRESS_PHASE_REASON,
    });

    const signalEnvelope = makeEventEnvelope(BRIDGE_EVENT_TOPICS.SIGNAL_UPDATED, {
      signal: "system.time",
      data: { now: C.NEGATIVE_TS_MS, timezone: C.SYSTEM_TIME_TZ, isoDate: C.SYSTEM_TIME_ISO_DATE },
    });
    expect(parseBridgeEvent(signalEnvelope)).toBeNull();
    expect(diagnoseBridgeEnvelopeFailure(signalEnvelope)).toEqual({
      topic: BRIDGE_EVENT_TOPICS.SIGNAL_UPDATED,
      reason: C.EXPECTED_SIGNAL_NOW_REASON,
    });

    const themeEnvelope = makeEventEnvelope(BRIDGE_EVENT_TOPICS.THEME_UPDATED, {
      ...cloneSnapshot().theme,
      accentColor: C.INVALID_ACCENT_COLOR,
    });
    expect(parseBridgeEvent(themeEnvelope)).toBeNull();
    expect(diagnoseBridgeEnvelopeFailure(themeEnvelope)).toEqual({
      topic: BRIDGE_EVENT_TOPICS.THEME_UPDATED,
      reason: C.EXPECTED_THEME_ACCENT_REASON,
    });
  });

  it("diagnoses top-level malformed envelopes, mutually exclusive responses and unknown topics", () => {
    expect(diagnoseBridgeEnvelopeFailure(null)).toEqual({
      reason: C.EXPECTED_NULL_ENVELOPE_REASON,
    });
    expect(diagnoseBridgeEnvelopeFailure({ kind: C.INVALID_ENVELOPE_KIND })).toEqual({
      reason: C.EXPECTED_INVALID_KIND_REASON,
    });
    expect(
      diagnoseBridgeEnvelopeFailure({
        kind: BRIDGE_ENVELOPE_KINDS.RESPONSE,
        id: C.REQUEST_ID_1,
        ok: true,
        result: {},
        error: { code: "INTERNAL_ERROR", message: C.CONFLICT_ERROR_MSG },
      }),
    ).toEqual({
      reason: C.EXPECTED_MUTUAL_EXCLUSIVE_REASON,
    });
    expect(diagnoseBridgeEnvelopeFailure(makeEventEnvelope(C.UNKNOWN_EVENT_TOPIC, {}))).toEqual({
      topic: C.UNKNOWN_EVENT_TOPIC,
      reason: C.EXPECTED_UNKNOWN_TOPIC_REASON,
    });
    expect(
      diagnoseBridgeEnvelopeFailure(
        makeEventEnvelope(
          BRIDGE_EVENT_TOPICS.THEME_UPDATED,
          cloneSnapshot().theme,
          C.NEGATIVE_EVENT_TS_MS,
        ),
      ),
    ).toEqual({
      topic: BRIDGE_EVENT_TOPICS.THEME_UPDATED,
      reason: C.EXPECTED_NEGATIVE_EVENT_TS_REASON,
    });
  });
});

describe("createNativeBridge end-to-end diagnostic logging and BridgeRpcError", () => {
  afterEach(() => {
    vi.restoreAllMocks();
    cleanupNativeGlobals();
    canvasLogger.clear();
  });

  it("logs structured { topic, reason } and suppresses dispatch on inbound event validation failure", () => {
    installMockWebKit();
    const warnSpy = vi.spyOn(canvasLogger, "warn");
    const listener = vi.fn();
    const bridge = createNativeBridge();
    bridge.subscribe(BRIDGE_EVENT_TOPICS.PLUGIN_STATE_CHANGED, listener);

    pushFromNative(
      makeEventEnvelope(BRIDGE_EVENT_TOPICS.PLUGIN_STATE_CHANGED, {
        plugins: [
          makePluginSummary({ description: C.FILL_CHAR.repeat(C.PLUGIN_DESC_OVERFLOW_LEN) }),
        ],
        rustToolchain: cloneSnapshot().rustToolchain,
      }),
    );
    pushFromNative({ kind: C.INVALID_ENVELOPE_KIND });

    expect(listener).not.toHaveBeenCalled();
    expect(warnSpy).toHaveBeenCalledWith(
      BRIDGE_CONSTANTS.LOGGER_SCOPE_NATIVE,
      BRIDGE_ERROR_MESSAGES.INVALID_RESPONSE,
      {
        topic: BRIDGE_EVENT_TOPICS.PLUGIN_STATE_CHANGED,
        reason: C.EXPECTED_EVENT_PLUGIN_DESC_REASON,
      },
    );
    expect(warnSpy).toHaveBeenCalledWith(
      BRIDGE_CONSTANTS.LOGGER_SCOPE_NATIVE,
      BRIDGE_ERROR_MESSAGES.INVALID_RESPONSE,
      { reason: C.EXPECTED_INVALID_KIND_REASON },
    );
    expect(
      canvasLogger
        .getEntries()
        .some(
          (entry) =>
            entry.scope === BRIDGE_CONSTANTS.LOGGER_SCOPE_NATIVE &&
            entry.detail?.topic === BRIDGE_EVENT_TOPICS.PLUGIN_STATE_CHANGED &&
            entry.detail?.reason === C.EXPECTED_EVENT_PLUGIN_DESC_REASON,
        ),
    ).toBe(true);
    bridge.dispose();
  });

  it("logs structured { method, reason } and rejects with field-level BridgeRpcError on RPC validation failure", async () => {
    installMockWebKit();
    const warnSpy = vi.spyOn(canvasLogger, "warn");
    const bridge = createNativeBridge();
    const assistantPending = bridge.request(BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE, {
      sessionId: C.SESSION_ID,
      message: C.PROMPT_TEXT,
    });
    const refreshPending = bridge.request(BRIDGE_METHODS.SIGNAL_REFRESH, {});

    pushSuccessResponse(
      C.REQUEST_ID_1,
      makeAssistantResult({
        snapshot: makeSnapshotWithPlugin({
          description: C.FILL_CHAR.repeat(C.PLUGIN_DESC_OVERFLOW_LEN),
        }),
      }),
    );
    pushSuccessResponse(C.REQUEST_ID_2, { refreshedTopics: [C.INVALID_SIGNAL_TOPIC] });

    const assistantError = await assistantPending.catch((error: unknown) => error);
    expectBridgeErrorContaining(assistantError, "INTERNAL_ERROR", [
      BRIDGE_ERROR_MESSAGES.INVALID_RESPONSE,
      C.EXPECTED_PLUGIN_DESC_REASON,
    ]);
    expect(warnSpy).toHaveBeenCalledWith(
      BRIDGE_CONSTANTS.LOGGER_SCOPE_VALIDATOR,
      BRIDGE_ERROR_MESSAGES.INVALID_RESPONSE,
      { method: BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE, reason: C.EXPECTED_PLUGIN_DESC_REASON },
    );

    const refreshError = await refreshPending.catch((error: unknown) => error);
    expectBridgeErrorContaining(refreshError, "INTERNAL_ERROR", [
      BRIDGE_ERROR_MESSAGES.INVALID_RESPONSE,
      C.EXPECTED_REFRESH_TOPIC_REASON,
    ]);
    expect(warnSpy).toHaveBeenCalledWith(
      BRIDGE_CONSTANTS.LOGGER_SCOPE_VALIDATOR,
      BRIDGE_ERROR_MESSAGES.INVALID_RESPONSE,
      { method: BRIDGE_METHODS.SIGNAL_REFRESH, reason: C.EXPECTED_REFRESH_TOPIC_REASON },
    );
    bridge.dispose();
  });
});
