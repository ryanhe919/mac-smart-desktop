// 验证阶段三共享校验原语、统一四向防遮挡 Popover 定位算法及 Store 异步任务辅助工具回归。
import { BridgeRpcError, type PlannerStatusPayload, canvasLogger } from "@bridge/index";
import {
  hasExactKeys,
  hasOnlyAllowedKeys,
  isBoundedInt,
  isBoundedString,
  isFiniteNumber,
  isHexColor,
  isNonEmptyString,
  isNonNegativeInt,
  isNumberInRange,
  isOneOf,
  isRecord,
} from "@bridge/validatorPrimitives";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import { computePopoverPosition } from "@layout/popoverPosition";
import { STORE_CONSTANTS } from "@store/constants";
import {
  formatToolchainMissingMessage,
  resolvePlannerStatusError,
  runPendingTask,
} from "@store/storeHelpers";
import type { Dispatch, SetStateAction } from "react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { PHASE3_REGRESSION_CONSTANTS as C } from "./phase3RegressionConstants";

/** 构造用于定位算法单元测试的模拟 DOMRect。 */
function makeRect(left: number, top: number, width: number, height: number): DOMRect {
  return {
    x: left,
    y: top,
    left,
    top,
    width,
    height,
    right: left + width,
    bottom: top + height,
    toJSON: () => ({}),
  };
}

/** 临时替换浏览器视口宽高并返回恢复回调。 */
function mockViewport(width: number, height: number): () => void {
  const prevW = window.innerWidth;
  const prevH = window.innerHeight;
  Object.defineProperty(window, "innerWidth", { configurable: true, value: width });
  Object.defineProperty(window, "innerHeight", { configurable: true, value: height });
  return () => {
    Object.defineProperty(window, "innerWidth", { configurable: true, value: prevW });
    Object.defineProperty(window, "innerHeight", { configurable: true, value: prevH });
  };
}

/** 构造满足强类型契约的规划器状态测试载荷。 */
function makePlannerStatus(
  state: PlannerStatusPayload["state"],
  message: string | null = null,
  errorCode: PlannerStatusPayload["errorCode"] = null,
): PlannerStatusPayload {
  return { state, requestId: null, targetWidgetId: null, message, errorCode };
}

afterEach(() => {
  vi.restoreAllMocks();
});

describe("validatorPrimitives 共享基础守卫原语单元测试", () => {
  it("准确校验对象、字符串边界、数值区间、整数边界、枚举与六位十六进制色值", () => {
    expect(isRecord({ a: 1 })).toBe(true);
    expect(isRecord(null)).toBe(false);
    expect(isRecord([])).toBe(false);
    expect(isNonEmptyString("x")).toBe(true);
    expect(isNonEmptyString("")).toBe(false);
    expect(isBoundedString("abcd", C.BOUNDED_STRING_MAX)).toBe(true);
    expect(isBoundedString("abcde", C.BOUNDED_STRING_MAX)).toBe(false);
    expect(isBoundedString("", C.BOUNDED_STRING_MAX)).toBe(false);

    expect(isFiniteNumber(3.5)).toBe(true);
    expect(isFiniteNumber(Number.NaN)).toBe(false);
    expect(isFiniteNumber(Number.POSITIVE_INFINITY)).toBe(false);
    expect(isNumberInRange(C.RANGE_MIN, C.RANGE_MIN, C.RANGE_MAX)).toBe(true);
    expect(isNumberInRange(C.RANGE_MAX + 0.1, C.RANGE_MIN, C.RANGE_MAX)).toBe(false);
    expect(isNonNegativeInt(0)).toBe(true);
    expect(isNonNegativeInt(-1)).toBe(false);
    expect(isNonNegativeInt(1.5)).toBe(false);
    expect(isBoundedInt(5, C.RANGE_MIN, C.RANGE_MAX)).toBe(true);
    expect(isBoundedInt(11, C.RANGE_MIN, C.RANGE_MAX)).toBe(false);
    expect(isOneOf("alpha", C.ALLOWED_ENUMS)).toBe(true);
    expect(isOneOf("gamma", C.ALLOWED_ENUMS)).toBe(false);
    expect(isHexColor(C.VALID_HEX_COLOR)).toBe(true);
    expect(isHexColor(C.INVALID_HEX_SHORT)).toBe(false);
    expect(isHexColor(C.INVALID_HEX_CHARS)).toBe(false);
  });

  it("严格区分 hasOnlyAllowedKeys 与 hasExactKeys 的缺键与多键场景", () => {
    expect(hasOnlyAllowedKeys({ id: "1" }, C.ALLOWED_KEYS)).toBe(true);
    expect(hasOnlyAllowedKeys({ id: "1", title: "t" }, C.ALLOWED_KEYS)).toBe(true);
    expect(hasOnlyAllowedKeys({ id: "1", extra: true }, C.ALLOWED_KEYS)).toBe(false);

    expect(hasExactKeys({ id: "1", title: "t" }, C.ALLOWED_KEYS)).toBe(true);
    expect(hasExactKeys({ id: "1" }, C.ALLOWED_KEYS)).toBe(false);
    expect(hasExactKeys({ id: "1", title: "t", extra: true }, C.ALLOWED_KEYS)).toBe(false);
  });
});

describe("popoverPosition 统一四向防遮挡定位与安全钳制降级单元测试", () => {
  it("按空目标居中、右、左、下、上与左右较宽侧钳制降级顺序计算坐标与缩放原点", () => {
    const restore = mockViewport(C.VIEWPORT_W, C.VIEWPORT_H);
    try {
      const centered = computePopoverPosition(null, C.POPOVER_H, C.GEOMETRY);
      expect(centered.transformOrigin).toBe(LAYOUT_CONSTANTS.POPOVER_ORIGIN_CENTER);

      const rightPos = computePopoverPosition(makeRect(80, 100, 300, 200), C.POPOVER_H, C.GEOMETRY);
      expect(rightPos.transformOrigin).toBe(LAYOUT_CONSTANTS.POPOVER_ORIGIN_LEFT_TOP);
      expect(rightPos.left).toBe(380 + C.GEOMETRY.gapPx);

      const leftPos = computePopoverPosition(
        makeRect(1060, 100, 320, 200),
        C.POPOVER_H,
        C.GEOMETRY,
      );
      expect(leftPos.transformOrigin).toBe(LAYOUT_CONSTANTS.POPOVER_ORIGIN_RIGHT_TOP);
      expect(leftPos.left).toBe(1060 - C.GEOMETRY.gapPx - C.GEOMETRY.widthPx);

      const belowPos = computePopoverPosition(
        makeRect(160, 40, 1120, 200),
        C.POPOVER_H,
        C.GEOMETRY,
      );
      expect(belowPos.transformOrigin).toBe(LAYOUT_CONSTANTS.POPOVER_ORIGIN_CENTER_TOP);
      expect(belowPos.top).toBe(240 + C.GEOMETRY.gapPx);

      const abovePos = computePopoverPosition(
        makeRect(160, 500, 1120, 320),
        C.POPOVER_H,
        C.GEOMETRY,
      );
      expect(abovePos.transformOrigin).toBe(LAYOUT_CONSTANTS.POPOVER_ORIGIN_CENTER_BOTTOM);
      expect(abovePos.top).toBe(500 - C.GEOMETRY.gapPx - C.POPOVER_H);

      const fallbackRight = computePopoverPosition(
        makeRect(120, 200, 1120, 620),
        C.POPOVER_H,
        C.GEOMETRY,
      );
      expect(fallbackRight.transformOrigin).toBe(LAYOUT_CONSTANTS.POPOVER_ORIGIN_LEFT_TOP);
      expect(fallbackRight.left).toBe(C.VIEWPORT_W - C.GEOMETRY.widthPx - C.GEOMETRY.marginPx);
      expect(fallbackRight.top).toBe(200);

      const fallbackLeft = computePopoverPosition(
        makeRect(220, 200, 1120, 620),
        C.POPOVER_H,
        C.GEOMETRY,
      );
      expect(fallbackLeft.transformOrigin).toBe(LAYOUT_CONSTANTS.POPOVER_ORIGIN_RIGHT_TOP);
      expect(fallbackLeft.left).toBe(C.GEOMETRY.marginPx);
      expect(fallbackLeft.top).toBe(200);
    } finally {
      restore();
    }
  });
});

describe("storeHelpers 工具链文案归一化、规划状态错误解析与异步任务包装单元测试", () => {
  it("formatToolchainMissingMessage 与 resolvePlannerStatusError 正确归一化工具链指引与常规文案", () => {
    expect(formatToolchainMissingMessage(C.CUSTOM_RUSTUP_MESSAGE)).toBe(C.CUSTOM_RUSTUP_MESSAGE);
    expect(formatToolchainMissingMessage(C.PLAIN_MISSING_MESSAGE)).toBe(
      STORE_CONSTANTS.RUST_TOOLCHAIN_MISSING_GUIDE,
    );
    expect(formatToolchainMissingMessage(null)).toBe(STORE_CONSTANTS.RUST_TOOLCHAIN_MISSING_GUIDE);

    expect(resolvePlannerStatusError(makePlannerStatus("idle"), C.TASK_FALLBACK_ERROR)).toBeNull();
    expect(
      resolvePlannerStatusError(
        makePlannerStatus(
          "error",
          C.PLAIN_MISSING_MESSAGE,
          STORE_CONSTANTS.RUST_TOOLCHAIN_MISSING_CODE,
        ),
        C.TASK_FALLBACK_ERROR,
      ),
    ).toBe(STORE_CONSTANTS.RUST_TOOLCHAIN_MISSING_GUIDE);
    expect(
      resolvePlannerStatusError(
        makePlannerStatus("error", C.PLANNER_GENERIC_ERROR),
        C.TASK_FALLBACK_ERROR,
      ),
    ).toBe(C.PLANNER_GENERIC_ERROR);
    expect(resolvePlannerStatusError(makePlannerStatus("error"), C.TASK_FALLBACK_ERROR)).toBe(
      C.TASK_FALLBACK_ERROR,
    );
  });

  it("runPendingTask 准确维护加载态集合并在成功、工具链 RPC 错与普通异常下更新错误提示", async () => {
    let pending: ReadonlySet<string> = new Set();
    let lastError: string | null = "stale";
    const setPendingIds: Dispatch<SetStateAction<ReadonlySet<string>>> = (updater) => {
      pending = typeof updater === "function" ? updater(pending) : updater;
    };
    const setErrorMessage: Dispatch<SetStateAction<string | null>> = (updater) => {
      lastError = typeof updater === "function" ? updater(lastError) : updater;
    };
    const errorSpy = vi.spyOn(canvasLogger, "error").mockImplementation(() => {});
    const options = {
      id: C.TASK_ENTITY_ID,
      idLogKey: C.TASK_ID_LOG_KEY,
      logScope: C.TASK_LOG_SCOPE,
      fallbackError: C.TASK_FALLBACK_ERROR,
      setPendingIds,
      setErrorMessage,
    };

    let sawPendingInside = false;
    await runPendingTask(options, async () => {
      sawPendingInside = pending.has(C.TASK_ENTITY_ID);
    });
    expect(sawPendingInside).toBe(true);
    expect(pending.has(C.TASK_ENTITY_ID)).toBe(false);
    expect(lastError).toBeNull();

    await runPendingTask(options, async () => {
      throw new BridgeRpcError(
        STORE_CONSTANTS.RUST_TOOLCHAIN_MISSING_CODE,
        C.PLAIN_MISSING_MESSAGE,
      );
    });
    expect(lastError).toBe(STORE_CONSTANTS.RUST_TOOLCHAIN_MISSING_GUIDE);
    expect(pending.has(C.TASK_ENTITY_ID)).toBe(false);
    expect(errorSpy).toHaveBeenCalledWith(
      C.TASK_LOG_SCOPE,
      STORE_CONSTANTS.RUST_TOOLCHAIN_MISSING_GUIDE,
      { [C.TASK_ID_LOG_KEY]: C.TASK_ENTITY_ID },
    );

    await runPendingTask(options, async () => {
      throw new Error(C.TASK_RUNTIME_ERROR);
    });
    expect(lastError).toBe(C.TASK_RUNTIME_ERROR);
    expect(pending.has(C.TASK_ENTITY_ID)).toBe(false);

    await runPendingTask(options, async () => {
      throw "non-error";
    });
    expect(lastError).toBe(C.TASK_FALLBACK_ERROR);
    expect(pending.has(C.TASK_ENTITY_ID)).toBe(false);
  });
});
