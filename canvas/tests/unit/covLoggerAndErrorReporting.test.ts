// 覆盖画布结构化日志器环形缓冲与全局错误上报的所有格式化、兜底和防递归分支。
import {
  BRIDGE_CONSTANTS,
  BRIDGE_METHODS,
  type CanvasLogReporter,
  createCanvasLogger,
  installCanvasErrorReporting,
} from "@bridge/index";
import { type CanvasLogEntry, canvasLogger } from "@bridge/logger";
import { afterEach, describe, expect, it, vi } from "vitest";

const TEST_SCOPE = "cov.logger"; // 测试日志作用域标识
const TEST_LONG_CHAR = "x"; // 构造超长截断文本的重复字符
const TEST_OVERFLOW_EXTRA = 5; // 超出日志环形上限的额外写入条数

/** 构造可触发 window 未处理 Promise 拒绝监听的兼容事件对象。 */
function createRejectionEvent(reason: unknown): Event {
  const event = new Event(BRIDGE_CONSTANTS.WINDOW_UNHANDLED_REJECTION_EVENT);
  Object.defineProperty(event, "reason", { value: reason, enumerable: true });
  return event;
}

/** 构造 JSON 序列化时必然抛错的不可序列化对象。 */
function createUnserializableObject(): Record<string, unknown> {
  return {
    toJSON() {
      throw new Error("cannot serialize");
    },
  };
}

describe("bridge/logger and bridge/errorReporting complete coverage", () => {
  afterEach(() => {
    canvasLogger.setSink(null);
    canvasLogger.clear();
  });

  it("caps ring buffer at LOGGER_MAX_ENTRIES, notifies sink and dispatches browser log event", () => {
    const logger = createCanvasLogger();
    const sinkEntries: CanvasLogEntry[] = [];
    const windowEntries: CanvasLogEntry[] = [];
    const listener = (event: Event): void => {
      windowEntries.push((event as CustomEvent<CanvasLogEntry>).detail);
    };
    window.addEventListener(BRIDGE_CONSTANTS.LOGGER_EVENT_NAME, listener);
    logger.setSink((entry) => sinkEntries.push(entry));

    logger.debug(TEST_SCOPE, "d");
    logger.info(TEST_SCOPE, "i", { ok: true });
    logger.warn(TEST_SCOPE, "w", { count: 1 });
    logger.error(TEST_SCOPE, "e");
    for (let idx = 0; idx < BRIDGE_CONSTANTS.LOGGER_MAX_ENTRIES + TEST_OVERFLOW_EXTRA; idx += 1) {
      logger.debug(TEST_SCOPE, `fill-${idx}`);
    }

    expect(logger.getEntries()).toHaveLength(BRIDGE_CONSTANTS.LOGGER_MAX_ENTRIES);
    expect(sinkEntries.length).toBeGreaterThan(BRIDGE_CONSTANTS.LOGGER_MAX_ENTRIES);
    expect(windowEntries.length).toBe(sinkEntries.length);

    logger.clear();
    expect(logger.getEntries()).toHaveLength(0);
    window.removeEventListener(BRIDGE_CONSTANTS.LOGGER_EVENT_NAME, listener);

    const originalCustomEvent = globalThis.CustomEvent;
    vi.stubGlobal("CustomEvent", undefined);
    try {
      expect(() => logger.info(TEST_SCOPE, "without CustomEvent")).not.toThrow();
    } finally {
      vi.stubGlobal("CustomEvent", originalCustomEvent);
    }
  });

  it("handles reportLog fallback via request, truncation, unserializable detail and window events", () => {
    const reportedParams: Array<{ scope: string; message: string; detail?: string }> = [];
    const requestOnlyBridge = {
      request: vi.fn(
        (_method: string, params: { scope: string; message: string; detail?: string }) => {
          reportedParams.push(params);
          return Promise.resolve({ recorded: true });
        },
      ),
    } as unknown as CanvasLogReporter;

    const uninstallReq = installCanvasErrorReporting(requestOnlyBridge);
    canvasLogger.debug(TEST_SCOPE, "ignored debug");
    canvasLogger.info(TEST_SCOPE, "ignored info");
    canvasLogger.warn(TEST_SCOPE, "ignored self loop", {
      method: BRIDGE_METHODS.CANVAS_REPORT_LOG,
    });
    canvasLogger.warn("   ", "   ");
    canvasLogger.error(
      TEST_LONG_CHAR.repeat(BRIDGE_CONSTANTS.CANVAS_LOG_MAX_SCOPE_LENGTH + 20),
      TEST_LONG_CHAR.repeat(BRIDGE_CONSTANTS.CANVAS_LOG_MAX_MESSAGE_LENGTH + 20),
      { payload: TEST_LONG_CHAR.repeat(BRIDGE_CONSTANTS.CANVAS_LOG_MAX_DETAIL_LENGTH + 20) },
    );
    const badDetail = createUnserializableObject() as unknown as Record<string, string>;
    canvasLogger.error(TEST_SCOPE, "unserializable detail", badDetail);

    const errWithStack = new Error("boom error");
    window.dispatchEvent(
      new ErrorEvent(BRIDGE_CONSTANTS.WINDOW_ERROR_EVENT, {
        message: "   ",
        filename: "app.js",
        lineno: 12,
        colno: 4,
        error: errWithStack,
      }),
    );
    window.dispatchEvent(
      new ErrorEvent(BRIDGE_CONSTANTS.WINDOW_ERROR_EVENT, {
        message: "",
        lineno: 0,
        colno: 0,
      }),
    );

    const errNoStack = new Error("");
    Object.defineProperty(errNoStack, "stack", { value: undefined });
    Object.defineProperty(errNoStack, "name", { value: "" });
    window.dispatchEvent(
      new ErrorEvent(BRIDGE_CONSTANTS.WINDOW_ERROR_EVENT, {
        message: "explicit window message",
        lineno: 0,
        colno: 0,
      }),
    );
    window.dispatchEvent(createRejectionEvent(new Error("rejected error")));
    window.dispatchEvent(createRejectionEvent(errNoStack));
    window.dispatchEvent(createRejectionEvent("string rejection"));
    window.dispatchEvent(createRejectionEvent(""));
    window.dispatchEvent(createRejectionEvent(undefined));
    window.dispatchEvent(createRejectionEvent({ code: 500 }));
    window.dispatchEvent(createRejectionEvent(createUnserializableObject()));

    expect(reportedParams[0]).toEqual({
      level: "warn",
      scope: BRIDGE_CONSTANTS.FALLBACK_LOG_SCOPE,
      message: BRIDGE_CONSTANTS.FALLBACK_LOG_MESSAGE,
    });
    expect(reportedParams[1]?.scope.length).toBe(BRIDGE_CONSTANTS.CANVAS_LOG_MAX_SCOPE_LENGTH);
    expect(reportedParams[1]?.message.length).toBe(BRIDGE_CONSTANTS.CANVAS_LOG_MAX_MESSAGE_LENGTH);
    expect(reportedParams[1]?.detail?.length).toBe(BRIDGE_CONSTANTS.CANVAS_LOG_MAX_DETAIL_LENGTH);
    expect(reportedParams[2]?.detail).toBeUndefined();
    expect(reportedParams.some((p) => p.message === "boom error")).toBe(true);
    expect(reportedParams.some((p) => p.message === "string rejection")).toBe(true);
    expect(reportedParams.some((p) => p.message === '{"code":500}')).toBe(true);
    uninstallReq();
  });

  it("swallows synchronous throws, rejected promises and re-entrant logging during forwarding", async () => {
    const throwingReporter: CanvasLogReporter = {
      reportLog: () => {
        throw new Error("sync failure");
      },
    };
    const uninstallThrow = installCanvasErrorReporting(throwingReporter);
    expect(() => canvasLogger.error(TEST_SCOPE, "triggers sync throw")).not.toThrow();
    uninstallThrow();

    let callCount = 0;
    const reentrantReporter: CanvasLogReporter = {
      reportLog: () => {
        callCount += 1;
        canvasLogger.warn(TEST_SCOPE, "re-entrant log ignored");
        return Promise.reject(new Error("async reject"));
      },
    };
    const uninstallReentrant = installCanvasErrorReporting(reentrantReporter);
    canvasLogger.warn(TEST_SCOPE, "outer warn");
    await Promise.resolve();
    expect(callCount).toBe(1);
    uninstallReentrant();

    const emptyReporter = {} as unknown as CanvasLogReporter;
    const uninstallEmpty = installCanvasErrorReporting(emptyReporter);
    expect(() => canvasLogger.warn(TEST_SCOPE, "fallback no-op reporter")).not.toThrow();
    uninstallEmpty();
  });
});
