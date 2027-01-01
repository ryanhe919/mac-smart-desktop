// 验证 validateCanvasReportLogResult 契约守卫与 installCanvasErrorReporting 全局异常桥接上报行为。
import {
  BRIDGE_CONSTANTS,
  BRIDGE_METHODS,
  type CanvasReportLogParams,
  canvasLogger,
  installCanvasErrorReporting,
  validateCanvasReportLogResult,
  validateMethodResult,
} from "@bridge/index";
import { afterEach, describe, expect, it, vi } from "vitest";
import { CANVAS_ERROR_REPORTING_CONSTANTS as C } from "./canvasErrorReportingConstants";

/** 构造携带强类型 reason 属性的浏览器未处理 Promise 拒绝事件。 */
function createUnhandledRejectionEvent(reason: unknown): Event {
  const event = new Event(BRIDGE_CONSTANTS.WINDOW_UNHANDLED_REJECTION_EVENT);
  Object.defineProperty(event, "reason", {
    value: reason,
    configurable: true,
    enumerable: true,
  });
  return event;
}

/** 推进微任务队列以确保异步 Promise 拒绝捕获路径完成结算。 */
async function flushMicrotasks(): Promise<void> {
  await Promise.resolve();
  await Promise.resolve();
}

describe("canvas.reportLog validator and error reporting bridge", () => {
  afterEach(() => {
    canvasLogger.setSink(null);
    canvasLogger.clear();
  });

  it("validates CanvasReportLogResult strictly and rejects missing, non-boolean, or extra keys", () => {
    expect(validateCanvasReportLogResult({ recorded: true })).toBe(true);
    expect(validateCanvasReportLogResult({ recorded: false })).toBe(true);
    expect(validateMethodResult(BRIDGE_METHODS.CANVAS_REPORT_LOG, { recorded: true })).toEqual({
      recorded: true,
    });
    for (const invalid of C.INVALID_REPORT_RESULTS) {
      expect(validateCanvasReportLogResult(invalid)).toBe(false);
      expect(validateMethodResult(BRIDGE_METHODS.CANVAS_REPORT_LOG, invalid)).toBeNull();
    }
  });

  it("forwards warn and error entries while ignoring info, debug, and self reportLog logs", () => {
    const calls: CanvasReportLogParams[] = [];
    const reportLog = vi.fn((params: CanvasReportLogParams) => {
      calls.push(params);
      return Promise.resolve({ recorded: true });
    });
    const dispose = installCanvasErrorReporting({ reportLog });

    canvasLogger.debug(C.SAMPLE_SCOPE, C.SAMPLE_DEBUG_MSG);
    canvasLogger.info(C.SAMPLE_SCOPE, C.SAMPLE_INFO_MSG);
    canvasLogger.warn(C.SAMPLE_SCOPE, C.SAMPLE_WARN_MSG, {
      widgetId: C.SAMPLE_DETAIL_WIDGET,
      attempt: C.SAMPLE_DETAIL_ATTEMPT,
    });
    canvasLogger.error(C.SAMPLE_SCOPE, C.SAMPLE_ERROR_MSG);
    canvasLogger.error(C.SAMPLE_SCOPE, C.REJECTED_REPORT_ERR, {
      method: BRIDGE_METHODS.CANVAS_REPORT_LOG,
    });
    dispose();

    expect(calls).toHaveLength(2);
    expect(calls[0]).toEqual({
      level: "warn",
      scope: C.SAMPLE_SCOPE,
      message: C.SAMPLE_WARN_MSG,
      detail: JSON.stringify({
        widgetId: C.SAMPLE_DETAIL_WIDGET,
        attempt: C.SAMPLE_DETAIL_ATTEMPT,
      }),
    });
    expect(calls[1]).toEqual({
      level: "error",
      scope: C.SAMPLE_SCOPE,
      message: C.SAMPLE_ERROR_MSG,
    });
  });

  it("truncates oversized scope, message, and detail and falls back on blank text", () => {
    const calls: CanvasReportLogParams[] = [];
    const dispose = installCanvasErrorReporting({
      reportLog: (params) => {
        calls.push(params);
        return Promise.resolve({ recorded: true });
      },
    });

    canvasLogger.error(
      C.OVERLONG_CHAR_SCOPE.repeat(C.OVERLONG_SCOPE_LEN),
      C.OVERLONG_CHAR_MESSAGE.repeat(C.OVERLONG_MESSAGE_LEN),
      { payload: C.OVERLONG_CHAR_DETAIL.repeat(C.OVERLONG_DETAIL_VAL_LEN) },
    );
    canvasLogger.warn(C.BLANK_SCOPE, C.BLANK_MESSAGE);
    dispose();

    expect(calls).toHaveLength(2);
    expect(calls[0]?.scope).toHaveLength(BRIDGE_CONSTANTS.CANVAS_LOG_MAX_SCOPE_LENGTH);
    expect(calls[0]?.message).toHaveLength(BRIDGE_CONSTANTS.CANVAS_LOG_MAX_MESSAGE_LENGTH);
    expect(calls[0]?.detail?.length).toBe(BRIDGE_CONSTANTS.CANVAS_LOG_MAX_DETAIL_LENGTH);
    expect(calls[1]).toEqual({
      level: "warn",
      scope: BRIDGE_CONSTANTS.FALLBACK_LOG_SCOPE,
      message: BRIDGE_CONSTANTS.FALLBACK_LOG_MESSAGE,
    });
  });

  it("catches rejected reportLog promises without throwing or causing infinite recursion", async () => {
    let invocationCount = 0;
    const dispose = installCanvasErrorReporting({
      reportLog: () => {
        invocationCount += 1;
        canvasLogger.error(C.SAMPLE_SCOPE, C.REJECTED_REPORT_ERR);
        return Promise.reject(new Error(C.REJECTED_REPORT_ERR));
      },
    });

    canvasLogger.error(C.SAMPLE_SCOPE, C.SAMPLE_ERROR_MSG);
    await flushMicrotasks();
    dispose();

    expect(invocationCount).toBe(1);
  });

  it("forwards window error and unhandledrejection events and removes listeners on teardown", () => {
    const calls: CanvasReportLogParams[] = [];
    const dispose = installCanvasErrorReporting({
      reportLog: (params) => {
        calls.push(params);
        return Promise.resolve({ recorded: true });
      },
    });

    const errEvent = new ErrorEvent(BRIDGE_CONSTANTS.WINDOW_ERROR_EVENT, {
      message: C.WINDOW_ERROR_MSG,
      filename: C.WINDOW_ERROR_FILE,
      lineno: C.WINDOW_ERROR_LINE,
      colno: C.WINDOW_ERROR_COL,
      error: new Error(C.WINDOW_ERROR_MSG),
    });
    window.dispatchEvent(errEvent);
    window.dispatchEvent(createUnhandledRejectionEvent(new Error(C.REJECTION_ERROR_MSG)));
    window.dispatchEvent(createUnhandledRejectionEvent(C.REJECTION_STRING_MSG));

    expect(calls).toHaveLength(3);
    expect(calls[0]?.level).toBe("error");
    expect(calls[0]?.scope).toBe(BRIDGE_CONSTANTS.LOGGER_SCOPE_WINDOW);
    expect(calls[0]?.message).toBe(C.WINDOW_ERROR_MSG);
    expect(calls[0]?.detail).toContain(C.WINDOW_ERROR_FILE);
    expect(calls[1]?.scope).toBe(BRIDGE_CONSTANTS.LOGGER_SCOPE_WINDOW);
    expect(calls[1]?.message).toBe(C.REJECTION_ERROR_MSG);
    expect(calls[2]?.message).toBe(C.REJECTION_STRING_MSG);

    dispose();
    canvasLogger.error(C.SAMPLE_SCOPE, C.TEARDOWN_ERROR_MSG);
    window.dispatchEvent(
      new ErrorEvent(BRIDGE_CONSTANTS.WINDOW_ERROR_EVENT, { message: C.TEARDOWN_ERROR_MSG }),
    );
    window.dispatchEvent(createUnhandledRejectionEvent(C.TEARDOWN_REJECTION_MSG));

    expect(calls).toHaveLength(3);
  });
});
