// 验证对话助手实时进度事件与三项 RPC 响应校验器在合法边界与畸形负例下的准确性。
import {
  ASSISTANT_LOCKED_OPERATIONS,
  ASSISTANT_PROGRESS_PHASES,
  ASSISTANT_TOOL_NAMES,
} from "@bridge/constants";
import {
  BRIDGE_EVENT_TOPICS,
  BRIDGE_METHODS,
  isAssistantLockedConfirmation,
  isAssistantProgressPayload,
  isAssistantProgressPhase,
  isAssistantResetSessionResult,
  isAssistantSuggestedAction,
  isAssistantToolCallSummary,
  isAssistantToolName,
  parseBridgeEvent,
  validateMethodResult,
} from "@bridge/index";
import type {
  AssistantLockedConfirmation,
  AssistantProgressPayload,
  AssistantSendMessageResult,
  AssistantToolCallSummary,
  AssistantUndoTurnResult,
  StateSnapshot,
} from "@bridge/types";
import { isRustPluginForgeTool } from "@features/prompt-bar/assistantTraceModel";
import { describe, expect, it } from "vitest";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";
import { ASSISTANT_VALIDATOR_TEST_CONSTANTS as C } from "./constants";
import { CREATIVE_VALIDATOR_TEST_CONSTANTS as CC } from "./creativeConstants";
import { TRACE_UNIT_TEST_CONSTANTS as TC } from "./traceConstants";

/** 构造一份合法的基础 assistant.progress 载荷对象。 */
function makeValidProgress(
  overrides: Partial<AssistantProgressPayload> = {},
): AssistantProgressPayload {
  return {
    sessionId: C.SESSION_ID,
    turnId: C.TURN_ID,
    phase: "tool_running",
    stepIndex: C.VALID_STEP_INDEX,
    tool: "archive_widgets",
    callId: C.CALL_ID,
    message: C.PROGRESS_MSG,
    errorCode: null,
    ...overrides,
  };
}

/** 构造一份合法的基础工具调用摘要对象。 */
function makeValidToolSummary(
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

/** 构造一份合法的基础涉锁二次确认对象。 */
function makeValidConfirmation(
  overrides: Partial<AssistantLockedConfirmation> = {},
): AssistantLockedConfirmation {
  return {
    operation: "archive",
    widgetIds: [C.LOCKED_ID_A, C.LOCKED_ID_B],
    widgetTitles: [C.LOCKED_TITLE_A, C.LOCKED_TITLE_B],
    promptText: C.CONFIRM_PROMPT,
    ...overrides,
  };
}

/** 返回共享夹具深拷贝快照用于 RPC 响应校验测试。 */
function cloneSnapshot(): StateSnapshot {
  return structuredClone(desktopSnapshotFixture as StateSnapshot);
}

describe("assistantValidators trust-boundary checks", () => {
  it("accepts all 17 tool names and 8 progress phases including thinking_delta while rejecting unknown values", () => {
    expect(ASSISTANT_TOOL_NAMES).toHaveLength(C.EXPECTED_TOOL_COUNT);
    expect(ASSISTANT_TOOL_NAMES).toHaveLength(CC.EXPECTED_TOOL_COUNT);
    expect(ASSISTANT_PROGRESS_PHASES).toHaveLength(C.EXPECTED_PHASE_COUNT);
    expect(ASSISTANT_PROGRESS_PHASES).toContain(TC.THINKING_DELTA_PHASE);
    for (const tool of ASSISTANT_TOOL_NAMES) {
      expect(isAssistantToolName(tool)).toBe(true);
    }
    expect(isAssistantToolName(C.WALLPAPER_TOOL_NAME)).toBe(true);
    expect(isAssistantToolName(C.RUST_PLUGIN_TOOL_NAME)).toBe(true);
    expect(isAssistantToolName(C.RUST_PLUGIN_EDIT_TOOL_NAME)).toBe(true);
    expect(isAssistantToolName(CC.MEMORY_TOOL_NAME)).toBe(true);
    expect(isAssistantToolName(CC.STYLE_TOOL_NAME)).toBe(true);
    expect(isRustPluginForgeTool(C.RUST_PLUGIN_TOOL_NAME)).toBe(true);
    expect(isRustPluginForgeTool(C.RUST_PLUGIN_EDIT_TOOL_NAME)).toBe(true);
    expect(isRustPluginForgeTool("beautify_or_edit_widget")).toBe(false);
    expect(isRustPluginForgeTool("list_widgets")).toBe(false);
    for (const phase of ASSISTANT_PROGRESS_PHASES) {
      expect(isAssistantProgressPhase(phase)).toBe(true);
    }
    expect(isAssistantToolName(C.FORBIDDEN_TOOL_NAME)).toBe(false);
    expect(isAssistantToolName("")).toBe(false);
    expect(isAssistantToolName(42)).toBe(false);
    expect(isAssistantProgressPhase(C.INVALID_PHASE)).toBe(false);
  });

  it("accepts edit_rust_plugin_widget in progress events, tool call summaries, and RPC results", () => {
    const editProgress = makeValidProgress({
      phase: "tool_running",
      tool: C.RUST_PLUGIN_EDIT_TOOL_NAME,
      message: C.RUST_PLUGIN_EDIT_PROGRESS_MSG,
    });
    const editSummary = makeValidToolSummary({
      tool: C.RUST_PLUGIN_EDIT_TOOL_NAME,
      summary: C.RUST_PLUGIN_EDIT_TOOL_SUMMARY,
      affectedWidgetIds: [C.LOCKED_ID_A],
    });
    expect(isAssistantProgressPayload(editProgress)).toBe(true);
    expect(
      parseBridgeEvent({
        kind: "event",
        topic: BRIDGE_EVENT_TOPICS.ASSISTANT_PROGRESS,
        payload: editProgress,
        ts: C.VALID_TS_MS,
      }),
    ).not.toBeNull();
    expect(isAssistantToolCallSummary(editSummary)).toBe(true);
    const sendResult: AssistantSendMessageResult = {
      sessionId: C.SESSION_ID,
      turnId: C.TURN_ID,
      reply: C.REPLY_TEXT,
      toolCalls: [editSummary],
      canUndo: true,
      visualScore: null,
      pendingConfirmation: null,
      snapshot: cloneSnapshot(),
    };
    expect(validateMethodResult(BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE, sendResult)).not.toBeNull();
  });

  it("accepts save_user_preference and validates AssistantSuggestedAction and suggestions bounds", () => {
    const memoryProgress = makeValidProgress({
      phase: "tool_done",
      tool: CC.MEMORY_TOOL_NAME,
      message: CC.MEMORY_PROGRESS_MSG,
    });
    const memorySummary = makeValidToolSummary({
      tool: CC.MEMORY_TOOL_NAME,
      summary: CC.MEMORY_TOOL_SUMMARY,
      affectedWidgetIds: [],
    });
    expect(isAssistantProgressPayload(memoryProgress)).toBe(true);
    expect(isAssistantToolCallSummary(memorySummary)).toBe(true);

    expect(
      isAssistantSuggestedAction({
        label: "L".repeat(CC.SUGGESTION_LABEL_MAX),
        prompt: "P".repeat(CC.SUGGESTION_PROMPT_MAX),
      }),
    ).toBe(true);
    for (const badAction of [
      null,
      [],
      { label: "", prompt: "ok" },
      { label: "ok", prompt: "" },
      { label: "L".repeat(CC.SUGGESTION_LABEL_OVER), prompt: "ok" },
      { label: "ok", prompt: "P".repeat(CC.SUGGESTION_PROMPT_OVER) },
      { label: "ok", prompt: "ok", extra: true },
      { label: "only-label" },
    ]) {
      expect(isAssistantSuggestedAction(badAction)).toBe(false);
    }

    const baseSend: AssistantSendMessageResult = {
      sessionId: C.SESSION_ID,
      turnId: C.TURN_ID,
      reply: C.REPLY_TEXT,
      toolCalls: [memorySummary],
      canUndo: false,
      visualScore: null,
      pendingConfirmation: null,
      snapshot: cloneSnapshot(),
    };
    expect(validateMethodResult(BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE, baseSend)).not.toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE, {
        ...baseSend,
        suggestions: [],
      }),
    ).not.toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE, {
        ...baseSend,
        suggestions: [...CC.SAMPLE_SUGGESTIONS],
      }),
    ).not.toBeNull();

    for (const badSuggestions of [
      [...CC.SAMPLE_SUGGESTIONS, CC.FOURTH_SUGGESTION],
      [{ label: "ok", prompt: "ok", extraField: 1 }],
      [{ label: "L".repeat(CC.SUGGESTION_LABEL_OVER), prompt: "ok" }],
      [{ label: "ok", prompt: "P".repeat(CC.SUGGESTION_PROMPT_OVER) }],
      "not-an-array",
    ]) {
      expect(
        validateMethodResult(BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE, {
          ...baseSend,
          suggestions: badSuggestions,
        }),
      ).toBeNull();
    }
  });

  it("accepts generate_and_apply_wallpaper in progress events and tool call summaries", () => {
    const wallpaperProgress = makeValidProgress({
      phase: "tool_running",
      tool: C.WALLPAPER_TOOL_NAME,
      message: C.WALLPAPER_PROGRESS_MSG,
    });
    const wallpaperSummary = makeValidToolSummary({
      tool: C.WALLPAPER_TOOL_NAME,
      summary: C.WALLPAPER_TOOL_SUMMARY,
      affectedWidgetIds: [],
    });
    expect(isAssistantProgressPayload(wallpaperProgress)).toBe(true);
    expect(
      parseBridgeEvent({
        kind: "event",
        topic: BRIDGE_EVENT_TOPICS.ASSISTANT_PROGRESS,
        payload: wallpaperProgress,
        ts: C.VALID_TS_MS,
      }),
    ).not.toBeNull();
    expect(isAssistantToolCallSummary(wallpaperSummary)).toBe(true);
  });

  it("validates assistant.progress payloads and rejects step, tool, length, and errorCode violations", () => {
    const validThinking = makeValidProgress({
      phase: "thinking",
      stepIndex: 0,
      tool: null,
      callId: null,
    });
    const validMaxStep = makeValidProgress({
      phase: "error",
      stepIndex: C.MAX_STEP_INDEX,
      errorCode: "LLM_UNAVAILABLE",
    });
    expect(isAssistantProgressPayload(validThinking)).toBe(true);
    expect(isAssistantProgressPayload(validMaxStep)).toBe(true);
    expect(
      parseBridgeEvent({
        kind: "event",
        topic: BRIDGE_EVENT_TOPICS.ASSISTANT_PROGRESS,
        payload: validThinking,
        ts: C.VALID_TS_MS,
      }),
    ).not.toBeNull();

    const invalidCases: unknown[] = [
      null,
      [],
      { ...validThinking, sessionId: "" },
      { ...validThinking, sessionId: "s".repeat(C.OVERLONG_ID_LEN) },
      { ...validThinking, turnId: "" },
      { ...validThinking, phase: C.INVALID_PHASE },
      { ...validThinking, stepIndex: C.NEGATIVE_STEP_INDEX },
      { ...validThinking, stepIndex: C.OVER_MAX_STEP_INDEX },
      { ...validThinking, stepIndex: C.FLOAT_STEP_INDEX },
      { ...validThinking, tool: C.FORBIDDEN_TOOL_NAME },
      { ...validThinking, callId: "" },
      { ...validThinking, callId: "c".repeat(C.OVERLONG_CALL_ID_LEN) },
      { ...validThinking, message: "" },
      { ...validThinking, message: "m".repeat(C.OVERLONG_SUMMARY_LEN) },
      { ...validThinking, errorCode: C.INVALID_ERROR_CODE },
    ];
    for (const bad of invalidCases) {
      expect(isAssistantProgressPayload(bad)).toBe(false);
      expect(
        parseBridgeEvent({
          kind: "event",
          topic: BRIDGE_EVENT_TOPICS.ASSISTANT_PROGRESS,
          payload: bad,
          ts: C.VALID_TS_MS,
        }),
      ).toBeNull();
    }
  });

  it("validates tool call summaries and locked confirmation objects with uniqueness and bounds", () => {
    expect(isAssistantToolCallSummary(makeValidToolSummary())).toBe(true);
    expect(isAssistantToolCallSummary(makeValidToolSummary({ affectedWidgetIds: [] }))).toBe(true);
    for (const badTool of [
      null,
      { ...makeValidToolSummary(), tool: C.FORBIDDEN_TOOL_NAME },
      { ...makeValidToolSummary(), status: C.INVALID_STATUS },
      {
        ...makeValidToolSummary(),
        affectedWidgetIds: [C.LOCKED_ID_A, C.LOCKED_ID_A],
      },
      {
        ...makeValidToolSummary(),
        summary: "x".repeat(C.OVERLONG_SUMMARY_LEN),
      },
    ]) {
      expect(isAssistantToolCallSummary(badTool)).toBe(false);
    }

    for (const op of ASSISTANT_LOCKED_OPERATIONS) {
      expect(isAssistantLockedConfirmation(makeValidConfirmation({ operation: op }))).toBe(true);
    }
    for (const badConfirm of [
      null,
      { ...makeValidConfirmation(), operation: C.INVALID_OPERATION },
      { ...makeValidConfirmation(), widgetIds: [] },
      { ...makeValidConfirmation(), widgetIds: [C.LOCKED_ID_A, C.LOCKED_ID_A] },
      { ...makeValidConfirmation(), widgetTitles: [] },
      {
        ...makeValidConfirmation(),
        widgetTitles: ["t".repeat(C.OVERLONG_TITLE_LEN)],
      },
      {
        ...makeValidConfirmation(),
        promptText: "p".repeat(C.OVERLONG_UNDO_REPLY_LEN),
      },
    ]) {
      expect(isAssistantLockedConfirmation(badConfirm)).toBe(false);
    }
  });

  it("validates assistant.sendMessage, assistant.undoTurn, and assistant.resetSession RPC results", () => {
    const validSend: AssistantSendMessageResult = {
      sessionId: C.SESSION_ID,
      turnId: C.TURN_ID,
      reply: C.REPLY_TEXT,
      toolCalls: [makeValidToolSummary()],
      canUndo: true,
      visualScore: C.VALID_VISUAL_SCORE,
      pendingConfirmation: makeValidConfirmation(),
      snapshot: cloneSnapshot(),
    };
    expect(validateMethodResult(BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE, validSend)).toEqual(
      validSend,
    );
    expect(
      validateMethodResult(BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE, {
        ...validSend,
        visualScore: null,
        pendingConfirmation: null,
      }),
    ).not.toBeNull();

    for (const badSend of [
      { ...validSend, visualScore: C.OVER_MAX_VISUAL_SCORE },
      { ...validSend, visualScore: C.NEGATIVE_VISUAL_SCORE },
      { ...validSend, visualScore: C.FLOAT_VISUAL_SCORE },
      { ...validSend, reply: "r".repeat(C.OVERLONG_REPLY_LEN) },
      { ...validSend, canUndo: "true" },
      { ...validSend, snapshot: {} },
    ]) {
      expect(validateMethodResult(BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE, badSend)).toBeNull();
    }

    const validUndo: AssistantUndoTurnResult = {
      sessionId: C.SESSION_ID,
      undoneTurnId: C.TURN_ID,
      reply: C.UNDO_REPLY_TEXT,
      canUndo: false,
      snapshot: cloneSnapshot(),
    };
    expect(validateMethodResult(BRIDGE_METHODS.ASSISTANT_UNDO_TURN, validUndo)).toEqual(validUndo);
    expect(
      validateMethodResult(BRIDGE_METHODS.ASSISTANT_UNDO_TURN, {
        ...validUndo,
        reply: "u".repeat(C.OVERLONG_UNDO_REPLY_LEN),
      }),
    ).toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.ASSISTANT_UNDO_TURN, {
        ...validUndo,
        snapshot: null,
      }),
    ).toBeNull();

    const validReset = { sessionId: C.SESSION_ID, cleared: true };
    expect(isAssistantResetSessionResult(validReset)).toBe(true);
    expect(validateMethodResult(BRIDGE_METHODS.ASSISTANT_RESET_SESSION, validReset)).toEqual(
      validReset,
    );
    expect(
      validateMethodResult(BRIDGE_METHODS.ASSISTANT_RESET_SESSION, {
        sessionId: C.SESSION_ID,
        cleared: false,
      }),
    ).toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.ASSISTANT_RESET_SESSION, {
        sessionId: "",
        cleared: true,
      }),
    ).toBeNull();
  });
});
