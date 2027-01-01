// 验证 ADR-0013 的 isPresetExportWidgetsResult、21 项错误码与 Native/Mock exportWidgetsPreset 边界行为。
import {
  BRIDGE_ERROR_CODES,
  BRIDGE_METHODS,
  BridgeRpcError,
  createMockBridge,
  createNativeBridge,
  isBridgeResponse,
  isPresetExportWidgetsResult,
  validateMethodResult,
} from "@bridge/index";
import { afterEach, describe, expect, it } from "vitest";
import { cleanupNativeGlobals, installMockWebKit, pushFromNative } from "./nativeBridgeTestSupport";
import { PRESET_BRIDGE_TEST_CONSTANTS as C } from "./presetBridgeConstants";

/** 构造长度为指定数量的唯一小组件标识数组用于上限边界测试。 */
function makeWidgetIdBatch(count: number): string[] {
  return Array.from({ length: count }, (_, idx) => `${C.GENERATED_ID_PREFIX}${idx + 1}`);
}

/** 从最近一次模拟 WebKit postMessage 调用中解析发往原生的请求封包对象。 */
function parsePostedRequest(
  postMessage: ReturnType<typeof installMockWebKit>,
  callIndex: number,
): { id: string; method: string; params: Record<string, unknown> } {
  const raw = postMessage.mock.calls[callIndex]?.[0];
  expect(typeof raw).toBe("string");
  return JSON.parse(raw ?? "{}") as {
    id: string;
    method: string;
    params: Record<string, unknown>;
  };
}

/** 断言异步调用抛出指定错误码的 BridgeRpcError。 */
async function expectBridgeRpcErrorCode(
  task: () => Promise<unknown>,
  expectedCode: string,
): Promise<void> {
  try {
    await task();
    expect.unreachable(`Expected BridgeRpcError(${expectedCode})`);
  } catch (error: unknown) {
    expect(error).toBeInstanceOf(BridgeRpcError);
    if (error instanceof BridgeRpcError) {
      expect(error.code).toBe(expectedCode);
    }
  }
}

describe("ADR-0013 preset.exportWidgets validators and bridges", () => {
  afterEach(() => {
    cleanupNativeGlobals();
  });

  it("validates isPresetExportWidgetsResult positive and negative payloads strictly", () => {
    expect(isPresetExportWidgetsResult({ opened: true })).toBe(true);
    expect(validateMethodResult(BRIDGE_METHODS.PRESET_EXPORT_WIDGETS, { opened: true })).toEqual({
      opened: true,
    });

    const invalidPayloads: unknown[] = [
      { opened: false },
      {},
      { opened: "true" },
      { opened: true, extra: 1 },
      null,
      undefined,
      true,
      [],
    ];
    for (const payload of invalidPayloads) {
      expect(isPresetExportWidgetsResult(payload)).toBe(false);
      expect(validateMethodResult(BRIDGE_METHODS.PRESET_EXPORT_WIDGETS, payload)).toBeNull();
    }
  });

  it("exposes all 21 BRIDGE_ERROR_CODES including preset codes and 28 RPC methods", () => {
    expect(BRIDGE_ERROR_CODES).toHaveLength(C.EXPECTED_ERROR_CODE_COUNT);
    expect(Object.values(BRIDGE_METHODS)).toHaveLength(C.EXPECTED_RPC_METHOD_COUNT);
    expect(BRIDGE_ERROR_CODES).toContain(C.PRESET_INVALID_ARCHIVE_CODE);
    expect(BRIDGE_ERROR_CODES).toContain(C.PRESET_AUDIT_FAILED_CODE);
    expect(BRIDGE_METHODS.PRESET_EXPORT_WIDGETS).toBe("preset.exportWidgets");

    for (const code of BRIDGE_ERROR_CODES) {
      expect(
        isBridgeResponse({
          kind: "response",
          id: `req-${code}`,
          ok: false,
          error: { code, message: C.DIAGNOSTIC_ERROR_MESSAGE },
        }),
      ).toBe(true);
    }
    expect(
      isBridgeResponse({
        kind: "response",
        id: "req-unknown",
        ok: false,
        error: { code: C.UNKNOWN_ERROR_CODE, message: C.DIAGNOSTIC_ERROR_MESSAGE },
      }),
    ).toBe(false);
  });

  it("routes createNativeBridge.exportWidgetsPreset for full desktop, single widget, invalid response, and preset error codes", async () => {
    const postMessage = installMockWebKit();
    const bridge = createNativeBridge(C.SHORT_TIMEOUT_MS);
    try {
      const fullPromise = bridge.exportWidgetsPreset?.();
      expect(fullPromise).toBeDefined();
      const firstReq = parsePostedRequest(postMessage, 0);
      expect(firstReq.method).toBe(BRIDGE_METHODS.PRESET_EXPORT_WIDGETS);
      expect(firstReq.params).toEqual({});
      pushFromNative({ kind: "response", id: firstReq.id, ok: true, result: { opened: true } });
      await expect(fullPromise).resolves.toEqual({ opened: true });

      const singlePromise = bridge.exportWidgetsPreset?.({ widgetIds: [C.PRIMARY_WIDGET_ID] });
      const secondReq = parsePostedRequest(postMessage, 1);
      expect(secondReq.params).toEqual({ widgetIds: [C.PRIMARY_WIDGET_ID] });
      pushFromNative({ kind: "response", id: secondReq.id, ok: true, result: { opened: true } });
      await expect(singlePromise).resolves.toEqual({ opened: true });

      const malformedPromise = bridge.exportWidgetsPreset?.({ widgetIds: [C.PRIMARY_WIDGET_ID] });
      const thirdReq = parsePostedRequest(postMessage, 2);
      pushFromNative({ kind: "response", id: thirdReq.id, ok: true, result: { opened: false } });
      await expectBridgeRpcErrorCode(
        () => malformedPromise ?? Promise.resolve(),
        C.INTERNAL_ERROR_CODE,
      );

      const archiveErrPromise = bridge.exportWidgetsPreset?.();
      const fourthReq = parsePostedRequest(postMessage, 3);
      pushFromNative({
        kind: "response",
        id: fourthReq.id,
        ok: false,
        error: { code: C.PRESET_INVALID_ARCHIVE_CODE, message: C.ARCHIVE_ERROR_MESSAGE },
      });
      await expectBridgeRpcErrorCode(
        () => archiveErrPromise ?? Promise.resolve(),
        C.PRESET_INVALID_ARCHIVE_CODE,
      );

      const auditErrPromise = bridge.exportWidgetsPreset?.();
      const fifthReq = parsePostedRequest(postMessage, 4);
      pushFromNative({
        kind: "response",
        id: fifthReq.id,
        ok: false,
        error: { code: C.PRESET_AUDIT_FAILED_CODE, message: C.AUDIT_ERROR_MESSAGE },
      });
      await expectBridgeRpcErrorCode(
        () => auditErrPromise ?? Promise.resolve(),
        C.PRESET_AUDIT_FAILED_CODE,
      );
    } finally {
      bridge.dispose();
    }
  });

  it("validates createMockBridge.exportWidgetsPreset full, single, invalid params, and missing widget boundaries", async () => {
    const bridge = createMockBridge();
    try {
      await expect(bridge.exportWidgetsPreset?.()).resolves.toEqual({ opened: true });
      await expect(bridge.exportWidgetsPreset?.({})).resolves.toEqual({ opened: true });
      await expect(
        bridge.exportWidgetsPreset?.({ widgetIds: [C.PRIMARY_WIDGET_ID] }),
      ).resolves.toEqual({ opened: true });
      await expect(
        bridge.exportWidgetsPreset?.({
          widgetIds: [C.PRIMARY_WIDGET_ID, C.SECONDARY_WIDGET_ID],
        }),
      ).resolves.toEqual({ opened: true });

      await expectBridgeRpcErrorCode(
        () => bridge.request(BRIDGE_METHODS.PRESET_EXPORT_WIDGETS, { widgetIds: [] }),
        C.INVALID_PARAMS_CODE,
      );
      await expectBridgeRpcErrorCode(
        () =>
          bridge.request(BRIDGE_METHODS.PRESET_EXPORT_WIDGETS, {
            widgetIds: [C.PRIMARY_WIDGET_ID, C.PRIMARY_WIDGET_ID],
          }),
        C.INVALID_PARAMS_CODE,
      );
      await expectBridgeRpcErrorCode(
        () =>
          bridge.request(BRIDGE_METHODS.PRESET_EXPORT_WIDGETS, {
            widgetIds: makeWidgetIdBatch(C.OVER_MAX_WIDGET_COUNT),
          }),
        C.INVALID_PARAMS_CODE,
      );
      await expectBridgeRpcErrorCode(
        () =>
          bridge.request(BRIDGE_METHODS.PRESET_EXPORT_WIDGETS, {
            widgetIds: [C.MISSING_WIDGET_ID],
          }),
        C.WIDGET_NOT_FOUND_CODE,
      );
    } finally {
      bridge.dispose();
    }
  });
});
