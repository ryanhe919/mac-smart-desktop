// 验证 thinking_delta、思考文本长度边界、AssistantExecutionStep 与 steps 数组信任边界校验器。
import {
  BRIDGE_EVENT_TOPICS,
  BRIDGE_METHODS,
  isAssistantExecutionStep,
  isAssistantProgressPayload,
  parseBridgeEvent,
  validateMethodResult,
} from "@bridge/index";
import type {
  AssistantExecutionStep,
  AssistantProgressPayload,
  AssistantSendMessageResult,
  AssistantToolCallSummary,
  StateSnapshot,
} from "@bridge/types";
import { describe, expect, it } from "vitest";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";
import { ASSISTANT_VALIDATOR_TEST_CONSTANTS as C } from "./constants";
import { TRACE_UNIT_TEST_CONSTANTS as TC } from "./traceConstants";

/** 构造一份合法的 thinking_delta 进度事件基础载荷。 */
function makeThinkingDeltaProgress(
  overrides: Partial<AssistantProgressPayload> = {},
): AssistantProgressPayload {
  return {
    sessionId: C.SESSION_ID,
    turnId: C.TURN_ID,
    phase: "thinking_delta",
    stepIndex: C.VALID_STEP_INDEX,
    tool: null,
    callId: null,
    message: C.PROGRESS_MSG,
    errorCode: null,
    ...overrides,
  };
}

/** 构造一份合法的单条工具调用摘要样本用于步骤轨迹嵌套校验。 */
function makeValidStepToolSummary(
  overrides: Partial<AssistantToolCallSummary> = {},
): AssistantToolCallSummary {
  return {
    callId: C.CALL_ID,
    tool: "archive_widgets",
    status: "completed",
    summary: C.TOOL_SUMMARY,
    affectedWidgetIds: [C.LOCKED_ID_A],
    ...overrides,
  };
}

/** 构造一份合法的单步思考与执行轨迹对象样本。 */
function makeValidExecutionStep(
  overrides: Partial<AssistantExecutionStep> = {},
): AssistantExecutionStep {
  return {
    stepIndex: 1,
    title: TC.STEP_TITLE,
    thinking: TC.STEP_THINKING,
    status: "completed",
    durationMs: TC.SAMPLE_DURATION_MS,
    toolCalls: [makeValidStepToolSummary()],
    logs: [TC.STEP_LOG_A, TC.STEP_LOG_B],
    ...overrides,
  };
}

/** 返回共享桌面快照夹具深拷贝用于构造合法对话响应。 */
function cloneSnapshot(): StateSnapshot {
  return structuredClone(desktopSnapshotFixture as StateSnapshot);
}

describe("assistantTraceValidators thinking_delta and execution steps boundary checks", () => {
  it("validates thinking_delta payloads and thinking length bounds in bridge events", () => {
    const baseDelta = makeThinkingDeltaProgress();
    const minThinking = makeThinkingDeltaProgress({ thinking: TC.THINKING_MIN_SAMPLE });
    const maxThinking = makeThinkingDeltaProgress({ thinking: "思".repeat(TC.THINKING_MAX_LEN) });
    expect(isAssistantProgressPayload(baseDelta)).toBe(true);
    expect(isAssistantProgressPayload(minThinking)).toBe(true);
    expect(isAssistantProgressPayload(maxThinking)).toBe(true);
    expect(
      parseBridgeEvent({
        kind: "event",
        topic: BRIDGE_EVENT_TOPICS.ASSISTANT_PROGRESS,
        payload: maxThinking,
        ts: C.VALID_TS_MS,
      }),
    ).not.toBeNull();

    for (const badProgress of [
      { ...baseDelta, thinking: "" },
      { ...baseDelta, thinking: "超".repeat(TC.THINKING_OVER_MAX_LEN) },
      { ...baseDelta, thinking: 123 },
      { ...baseDelta, unexpectedKey: true },
    ]) {
      expect(isAssistantProgressPayload(badProgress)).toBe(false);
      expect(
        parseBridgeEvent({
          kind: "event",
          topic: BRIDGE_EVENT_TOPICS.ASSISTANT_PROGRESS,
          payload: badProgress,
          ts: C.VALID_TS_MS,
        }),
      ).toBeNull();
    }
  });

  it("validates AssistantExecutionStep optional fields, logs bounds, duration bounds, and strict keys", () => {
    const validStep = makeValidExecutionStep();
    expect(isAssistantExecutionStep(validStep)).toBe(true);
    expect(isAssistantExecutionStep({ stepIndex: 0, status: "completed", toolCalls: [] })).toBe(
      true,
    );
    const maxLogs = Array.from({ length: TC.MAX_STEP_LOGS_COUNT }, (_, idx) => `log-${idx}`);
    expect(
      isAssistantExecutionStep(
        makeValidExecutionStep({ durationMs: TC.MAX_STEP_DURATION_MS, logs: maxLogs }),
      ),
    ).toBe(true);

    const overMaxLogs = Array.from(
      { length: TC.OVER_MAX_STEP_LOGS_COUNT },
      (_, idx) => `log-${idx}`,
    );
    for (const badStep of [
      null,
      { ...validStep, stepIndex: C.NEGATIVE_STEP_INDEX },
      { ...validStep, stepIndex: C.OVER_MAX_STEP_INDEX },
      { ...validStep, durationMs: TC.OVER_MAX_STEP_DURATION_MS },
      { ...validStep, durationMs: TC.NEGATIVE_DURATION_MS },
      { ...validStep, thinking: "" },
      { ...validStep, thinking: "超".repeat(TC.THINKING_OVER_MAX_LEN) },
      { ...validStep, logs: overMaxLogs },
      { ...validStep, extraField: "forbidden" },
      {
        ...validStep,
        toolCalls: [makeValidStepToolSummary({ tool: C.FORBIDDEN_TOOL_NAME as never })],
      },
    ]) {
      expect(isAssistantExecutionStep(badStep)).toBe(false);
    }
  });

  it("validates AssistantSendMessageResult.steps compatibility, max length, and unknown field rejection", () => {
    const validStep = makeValidExecutionStep();
    const baseSend: AssistantSendMessageResult = {
      sessionId: C.SESSION_ID,
      turnId: C.TURN_ID,
      reply: C.REPLY_TEXT,
      toolCalls: [makeValidStepToolSummary()],
      canUndo: true,
      visualScore: C.VALID_VISUAL_SCORE,
      pendingConfirmation: null,
      snapshot: cloneSnapshot(),
    };
    expect(validateMethodResult(BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE, baseSend)).not.toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE, { ...baseSend, steps: [] }),
    ).not.toBeNull();
    const maxSteps = Array.from({ length: TC.MAX_STEPS_COUNT }, (_, idx) =>
      makeValidExecutionStep({ stepIndex: idx }),
    );
    expect(
      validateMethodResult(BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE, { ...baseSend, steps: maxSteps }),
    ).not.toBeNull();

    const overMaxSteps = Array.from({ length: TC.OVER_MAX_STEPS_COUNT }, (_, idx) =>
      makeValidExecutionStep({ stepIndex: idx % C.MAX_STEP_INDEX }),
    );
    for (const badResult of [
      { ...baseSend, steps: overMaxSteps },
      { ...baseSend, steps: [{ ...validStep, unknownKey: 1 }] },
      { ...baseSend, steps: "invalid-steps" },
      { ...baseSend, unknownTopKey: true },
    ]) {
      expect(validateMethodResult(BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE, badResult)).toBeNull();
    }
  });
});
