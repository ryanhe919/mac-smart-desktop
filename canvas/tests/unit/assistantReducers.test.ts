// 验证对话助手 Store Reducer 中 mergeLiveExecutionStep 的流式思考拼接、日志去重与步骤状态收敛逻辑。
import type { AssistantProgressPayload } from "@bridge/types";
import { type AssistantLiveExecutionStep, mergeLiveExecutionStep } from "@store/assistantReducers";
import { describe, expect, it } from "vitest";
import { TRACE_UNIT_TEST_CONSTANTS as TC } from "./traceConstants";

/** 构造一条测试用的 assistant.progress 实时进度事件载荷。 */
function makeProgress(overrides: Partial<AssistantProgressPayload>): AssistantProgressPayload {
  return {
    sessionId: TC.SESSION_ID,
    turnId: TC.TURN_ID,
    phase: "thinking",
    stepIndex: 0,
    tool: null,
    callId: null,
    message: TC.INITIAL_THINKING_MSG,
    errorCode: null,
    ...overrides,
  };
}

describe("mergeLiveExecutionStep reducer unit checks", () => {
  it("concatenates thinking_delta chunks incrementally and clamps total thinking at 4000 characters", () => {
    let steps: AssistantLiveExecutionStep[] = [];
    steps = mergeLiveExecutionStep(steps, makeProgress({ phase: "thinking", stepIndex: 0 }));
    steps = mergeLiveExecutionStep(
      steps,
      makeProgress({ phase: "thinking_delta", stepIndex: 0, thinking: TC.THINKING_CHUNK_A }),
    );
    steps = mergeLiveExecutionStep(
      steps,
      makeProgress({ phase: "thinking_delta", stepIndex: 0, thinking: TC.THINKING_CHUNK_B }),
    );

    expect(steps).toHaveLength(1);
    expect(steps[0]?.thinking).toBe(`${TC.THINKING_CHUNK_A}${TC.THINKING_CHUNK_B}`);
    expect(steps[0]?.status).toBe("running");

    steps = mergeLiveExecutionStep(
      steps,
      makeProgress({
        phase: "thinking_delta",
        stepIndex: 0,
        thinking: "思".repeat(TC.THINKING_MAX_LEN),
      }),
    );
    expect(steps[0]?.thinking).toHaveLength(TC.THINKING_MAX_LEN);
  });

  it("deduplicates repeated tool_running sub-step logs for the same callId and enforces the 20-log cap", () => {
    let steps: AssistantLiveExecutionStep[] = [];
    steps = mergeLiveExecutionStep(
      steps,
      makeProgress({
        phase: "tool_running",
        stepIndex: 0,
        tool: "design_widget",
        callId: TC.CALL_ID_A,
        message: TC.TOOL_START_MSG,
      }),
    );
    expect(steps[0]?.logs).toEqual([]);

    steps = mergeLiveExecutionStep(
      steps,
      makeProgress({
        phase: "tool_running",
        stepIndex: 0,
        tool: "design_widget",
        callId: TC.CALL_ID_A,
        message: TC.STEP_LOG_A,
      }),
    );
    steps = mergeLiveExecutionStep(
      steps,
      makeProgress({
        phase: "tool_running",
        stepIndex: 0,
        tool: "design_widget",
        callId: TC.CALL_ID_A,
        message: TC.STEP_LOG_A,
      }),
    );
    expect(steps[0]?.logs).toEqual([TC.STEP_LOG_A]);

    for (let idx = 0; idx < TC.OVER_MAX_STEP_LOGS_COUNT; idx += 1) {
      steps = mergeLiveExecutionStep(
        steps,
        makeProgress({
          phase: "tool_running",
          stepIndex: 0,
          tool: "design_widget",
          callId: TC.CALL_ID_A,
          message: `第 ${idx + 1} 轮子步骤进度`,
        }),
      );
    }
    expect(steps[0]?.logs).toHaveLength(TC.MAX_STEP_LOGS_COUNT);
  });

  it("settles earlier running steps when a larger stepIndex arrives and enforces failed > skipped_locked > completed priority", () => {
    let steps: AssistantLiveExecutionStep[] = [];
    steps = mergeLiveExecutionStep(
      steps,
      makeProgress({
        phase: "tool_done",
        stepIndex: 0,
        tool: "list_widgets",
        callId: TC.CALL_ID_A,
        message: TC.TOOL_DONE_MSG,
      }),
    );
    expect(steps[0]?.status).toBe("running");

    steps = mergeLiveExecutionStep(
      steps,
      makeProgress({
        phase: "thinking",
        stepIndex: 1,
        message: TC.SECOND_STEP_MSG,
      }),
    );
    expect(steps[0]?.status).toBe("completed");
    expect(steps[1]?.status).toBe("running");

    steps = mergeLiveExecutionStep(
      steps,
      makeProgress({
        phase: "tool_skipped",
        stepIndex: 1,
        tool: "archive_widgets",
        callId: TC.CALL_ID_B,
        message: TC.TOOL_SKIPPED_MSG,
      }),
    );
    expect(steps[1]?.status).toBe("skipped_locked");

    steps = mergeLiveExecutionStep(
      steps,
      makeProgress({
        phase: "tool_error",
        stepIndex: 1,
        tool: "design_widget",
        callId: TC.CALL_ID_C,
        message: TC.TOOL_ERROR_MSG,
      }),
    );
    expect(steps[1]?.status).toBe("failed");

    steps = mergeLiveExecutionStep(
      steps,
      makeProgress({
        phase: "tool_done",
        stepIndex: 1,
        tool: "list_widgets",
        callId: TC.CALL_ID_A,
        message: TC.TOOL_DONE_MSG,
      }),
    );
    expect(steps[1]?.status).toBe("failed");
  });

  it("settles running steps on ready and marks the latest running step failed on error", () => {
    let steps: AssistantLiveExecutionStep[] = [];
    steps = mergeLiveExecutionStep(steps, makeProgress({ phase: "thinking", stepIndex: 0 }));
    const readySteps = mergeLiveExecutionStep(
      steps,
      makeProgress({ phase: "ready", stepIndex: 0, message: TC.READY_MSG }),
    );
    expect(readySteps[0]?.status).toBe("completed");

    const errorSteps = mergeLiveExecutionStep(
      steps,
      makeProgress({
        phase: "error",
        stepIndex: 0,
        message: TC.ERROR_MSG,
        errorCode: "LLM_UNAVAILABLE",
      }),
    );
    expect(errorSteps[0]?.status).toBe("failed");
  });
});
