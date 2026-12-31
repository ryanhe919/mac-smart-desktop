// 实现 Mock Bridge 的多轮对话助手状态管理、10 轮撤销检查点栈、意图路由与实时进度事件派发。
import {
  BRIDGE_CONSTANTS,
  BRIDGE_ERROR_MESSAGES,
  BRIDGE_EVENT_TOPICS,
  MOCK_ASSISTANT_CLEANUP_KEYWORDS,
  MOCK_ASSISTANT_CONFIRM_PHRASES,
  MOCK_ASSISTANT_CREATE_KEYWORDS,
  MOCK_ASSISTANT_INCLUDE_LOCKED_KEYWORDS,
  MOCK_ASSISTANT_INSPECT_KEYWORDS,
  MOCK_ASSISTANT_MESSAGES,
  MOCK_ASSISTANT_MOVE_RESIZE_KEYWORDS,
  MOCK_ASSISTANT_PREFERENCE_KEYWORDS,
  MOCK_ASSISTANT_RESTORE_KEYWORDS,
  MOCK_ASSISTANT_WALLPAPER_KEYWORDS,
  MOCK_ASSISTANT_WORKSPACE_KEYWORDS,
} from "./constants";
import {
  type MockAssistantOutcome,
  type MockAssistantTurnContext,
  type PendingLockedRecord,
  executeMockCleanupIntent,
  executeMockConfirmedLocked,
} from "./mockAssistantHandlers";
import {
  executeMockDesignIntent,
  executeMockInspectIntent,
  executeMockLayoutIntent,
  executeMockPreferenceIntent,
  executeMockRestoreIntent,
  executeMockSingleWidgetIntent,
  executeMockWallpaperIntent,
  executeMockWorkbenchIntent,
} from "./mockAssistantScenarios";
import { isMockLayoutBeautifyPrompt } from "./mockLayoutOps";
import { executeMockRustPluginIntent, isMockRustPluginPrompt } from "./mockPluginOps";
import { BridgeRpcError } from "./nativeBridge";
import type {
  AssistantProgressPayload,
  AssistantProgressPhase,
  AssistantResetSessionParams,
  AssistantResetSessionResult,
  AssistantSendMessageParams,
  AssistantSendMessageResult,
  AssistantToolCallStatus,
  AssistantToolCallSummary,
  AssistantUndoTurnParams,
  AssistantUndoTurnResult,
  BridgeEventMap,
  BridgeEventTopic,
  StateSnapshot,
  ThemeState,
  WidgetInstance,
} from "./types";

/** 单个可撤销轮次保存的桌面状态快照检查点。 */
interface TurnCheckpoint {
  turnId: string;
  snapshot: StateSnapshot;
}

/** 单个会话隔离维护的撤销栈、轮次序号与待确认涉锁上下文。 */
interface MockAssistantSessionState {
  turnSeq: number;
  checkpoints: TurnCheckpoint[];
  pendingConfirmation: PendingLockedRecord | null;
}

/** Mock 对话助手事件派发回调签名。 */
export type MockAssistantEventEmitter = <T extends BridgeEventTopic>(
  topic: T,
  payload: BridgeEventMap[T],
) => void;

/** Mock 对话助手控制句柄接口。 */
export interface MockAssistantController {
  sendMessage(params: AssistantSendMessageParams): AssistantSendMessageResult;
  undoTurn(params: AssistantUndoTurnParams): AssistantUndoTurnResult;
  resetSession(params: AssistantResetSessionParams): AssistantResetSessionResult;
}

/** 校验对话助手请求中的会话标识是否满足协议长度约束。 */
function assertValidSessionId(sessionId: string): void {
  if (sessionId.length === 0 || sessionId.length > BRIDGE_CONSTANTS.MAX_ID_LENGTH) {
    throw new BridgeRpcError("INVALID_PARAMS", BRIDGE_ERROR_MESSAGES.INVALID_SESSION_ID);
  }
}

/** 判断文本是否命中给定关键词数组中的任意一项。 */
function matchesAny(text: string, keywords: readonly string[]): boolean {
  const lowered = text.toLowerCase();
  return keywords.some((keyword) => lowered.includes(keyword.toLowerCase()));
}

/** 判断用户输入是否表达了对上一轮涉锁操作提示的确认意图。 */
function isConfirmReply(message: string): boolean {
  const normalized = message.trim().replace(/[。！!？?，,]+$/g, "");
  return MOCK_ASSISTANT_CONFIRM_PHRASES.some(
    (phrase) => normalized === phrase || normalized.startsWith(phrase),
  );
}

/** 在当前活跃组件中定位被显式聚焦或文本提及的目标组件。 */
function resolveTargetWidget(
  snapshot: StateSnapshot,
  message: string,
  focusedWidgetId?: string,
): WidgetInstance | null {
  if (focusedWidgetId !== undefined) {
    return snapshot.widgets.find((item) => item.id === focusedWidgetId) ?? null;
  }
  const byTitleOrId = snapshot.widgets.find(
    (item) => message.includes(item.title) || message.includes(item.id),
  );
  if (byTitleOrId !== undefined) {
    return byTitleOrId;
  }
  return (
    snapshot.widgets.find((item) => {
      if (item.renderMode !== "schema") {
        return false;
      }
      if (item.spec.template === "project_pods" && message.includes("项目")) {
        return true;
      }
      if (item.spec.template === "dev_ports" && message.includes("端口")) {
        return true;
      }
      if (item.spec.template === "context_brief" && message.includes("简报")) {
        return true;
      }
      if (item.spec.template === "inbox_dock" && message.includes("文件")) {
        return true;
      }
      return item.spec.template === "quick_note" && message.includes("便签");
    }) ?? null
  );
}

/** 比较两份主题状态是否在外观、强调色、壁纸参数或无障碍设置上发生变化。 */
function hasThemeChanged(prev: ThemeState, next: ThemeState): boolean {
  return (
    prev.appearance !== next.appearance ||
    prev.accentColor !== next.accentColor ||
    prev.wallpaperTone !== next.wallpaperTone ||
    prev.wallpaperLuminance !== next.wallpaperLuminance ||
    prev.reducedTransparency !== next.reducedTransparency ||
    prev.reducedMotion !== next.reducedMotion
  );
}

/** 将源快照字段整体回写至共享活跃快照实例并刷新生成时间戳。 */
function replaceSnapshotInPlace(target: StateSnapshot, source: StateSnapshot): void {
  const cloned = structuredClone(source);
  target.grid = cloned.grid;
  target.windowMode = cloned.windowMode;
  target.theme = cloned.theme;
  target.plannerStatus = cloned.plannerStatus;
  target.widgets = cloned.widgets;
  target.archivedWidgets = cloned.archivedWidgets;
  target.signals = cloned.signals;
  target.plugins = cloned.plugins;
  target.pluginSignals = cloned.pluginSignals;
  target.rustToolchain = cloned.rustToolchain;
  target.generatedAt = Date.now();
}

/** 将工具终态映射为对应的 assistant.progress 阶段枚举。 */
function mapToolStatusToPhase(status: AssistantToolCallStatus): AssistantProgressPhase {
  switch (status) {
    case "completed":
      return "tool_done";
    case "skipped_locked":
      return "tool_skipped";
    case "failed":
      return "tool_error";
  }
}

/** 在排除显式新建与只读检查后按单组件微调、整桌布局整理或默认新建顺序分派执行。 */
function dispatchDesktopMutationIntent(
  ctx: MockAssistantTurnContext,
  trimmedMessage: string,
): MockAssistantOutcome {
  const isWholeDesktopLayout =
    isMockLayoutBeautifyPrompt(trimmedMessage) || trimmedMessage.includes("整理桌面");
  const isMoveResize = matchesAny(trimmedMessage, MOCK_ASSISTANT_MOVE_RESIZE_KEYWORDS);
  const targetWidget = resolveTargetWidget(ctx.snapshot, trimmedMessage);
  const mentionsLock = trimmedMessage.includes("锁定") || trimmedMessage.includes("解锁");
  const mentionsWidgetEdit =
    isMoveResize ||
    mentionsLock ||
    trimmedMessage.includes("美化") ||
    trimmedMessage.includes("微调");
  if (
    targetWidget !== null &&
    mentionsWidgetEdit &&
    (isMoveResize || mentionsLock || !isWholeDesktopLayout)
  ) {
    return executeMockSingleWidgetIntent(ctx, targetWidget, trimmedMessage, isMoveResize);
  }
  if (isWholeDesktopLayout) {
    const includeLocked = matchesAny(trimmedMessage, MOCK_ASSISTANT_INCLUDE_LOCKED_KEYWORDS);
    return executeMockLayoutIntent(ctx, trimmedMessage, includeLocked);
  }
  return executeMockDesignIntent(ctx, trimmedMessage);
}

/** 优先尝试分发确认涉锁、壁纸、清理、单组件聚焦与记忆/工作台等高优先级意图。 */
function dispatchPriorityIntent(
  ctx: MockAssistantTurnContext,
  session: MockAssistantSessionState,
  params: AssistantSendMessageParams,
  trimmedMessage: string,
): MockAssistantOutcome | null {
  const explicitIds = params.confirmLockedIds;
  if (explicitIds !== undefined && explicitIds.length > 0) {
    return executeMockConfirmedLocked(ctx, session.pendingConfirmation, explicitIds);
  }
  if (session.pendingConfirmation !== null && isConfirmReply(trimmedMessage)) {
    return executeMockConfirmedLocked(
      ctx,
      session.pendingConfirmation,
      session.pendingConfirmation.widgetIds,
    );
  }
  if (matchesAny(trimmedMessage, MOCK_ASSISTANT_WALLPAPER_KEYWORDS)) {
    return executeMockWallpaperIntent(ctx, trimmedMessage);
  }
  if (matchesAny(trimmedMessage, MOCK_ASSISTANT_CLEANUP_KEYWORDS)) {
    return executeMockCleanupIntent(ctx, trimmedMessage, params.focusedWidgetId);
  }
  if (params.focusedWidgetId !== undefined) {
    const focused = resolveTargetWidget(ctx.snapshot, trimmedMessage, params.focusedWidgetId);
    if (focused !== null) {
      const isMoveResize = matchesAny(trimmedMessage, MOCK_ASSISTANT_MOVE_RESIZE_KEYWORDS);
      return executeMockSingleWidgetIntent(ctx, focused, trimmedMessage, isMoveResize);
    }
  }
  if (matchesAny(trimmedMessage, MOCK_ASSISTANT_PREFERENCE_KEYWORDS)) {
    return executeMockPreferenceIntent(ctx, trimmedMessage);
  }
  if (matchesAny(trimmedMessage, MOCK_ASSISTANT_WORKSPACE_KEYWORDS)) {
    return executeMockWorkbenchIntent(ctx, trimmedMessage);
  }
  return null;
}

/** 按意图优先级路由当前消息至对应确定性工具链执行器。 */
function dispatchAssistantIntent(
  ctx: MockAssistantTurnContext,
  session: MockAssistantSessionState,
  params: AssistantSendMessageParams,
  trimmedMessage: string,
): MockAssistantOutcome {
  const priorityOutcome = dispatchPriorityIntent(ctx, session, params, trimmedMessage);
  if (priorityOutcome !== null) {
    return priorityOutcome;
  }
  const isExplicitCreate = matchesAny(trimmedMessage, MOCK_ASSISTANT_CREATE_KEYWORDS);
  if (!isExplicitCreate && matchesAny(trimmedMessage, MOCK_ASSISTANT_INSPECT_KEYWORDS)) {
    return executeMockInspectIntent(ctx);
  }
  if (!isExplicitCreate && matchesAny(trimmedMessage, MOCK_ASSISTANT_RESTORE_KEYWORDS)) {
    return executeMockRestoreIntent(ctx, trimmedMessage);
  }
  if (isExplicitCreate) {
    return isMockRustPluginPrompt(trimmedMessage)
      ? executeMockRustPluginIntent(ctx, trimmedMessage)
      : executeMockDesignIntent(ctx, trimmedMessage);
  }
  if (isMockRustPluginPrompt(trimmedMessage)) {
    return executeMockRustPluginIntent(ctx, trimmedMessage);
  }
  return dispatchDesktopMutationIntent(ctx, trimmedMessage);
}

/** 获取或初始化指定 sessionId 对应的隔离会话状态。 */
function getOrCreateSession(
  sessions: Map<string, MockAssistantSessionState>,
  sessionId: string,
): MockAssistantSessionState {
  const existing = sessions.get(sessionId);
  if (existing !== undefined) {
    return existing;
  }
  const created: MockAssistantSessionState = {
    turnSeq: 0,
    checkpoints: [],
    pendingConfirmation: null,
  };
  sessions.set(sessionId, created);
  return created;
}

/** 为单轮助手调用构建事件发射、工具记录与单次检查点保存上下文。 */
function createTurnExecutionContext(
  snapshot: StateSnapshot,
  session: MockAssistantSessionState,
  sessionId: string,
  turnId: string,
  emit: MockAssistantEventEmitter,
  nextWidgetSeq: () => number,
  toolCalls: AssistantToolCallSummary[],
): MockAssistantTurnContext {
  let stepIndex = 0;
  let callSeq = 0;
  let checkpointSaved = false;
  const emitProgress: MockAssistantTurnContext["emitProgress"] = (phase, tool, callId, message) => {
    const payload: AssistantProgressPayload = {
      sessionId,
      turnId,
      phase,
      stepIndex: Math.min(stepIndex, BRIDGE_CONSTANTS.MAX_ASSISTANT_STEP_INDEX),
      tool,
      callId,
      message: message.slice(0, BRIDGE_CONSTANTS.MAX_ASSISTANT_SUMMARY_LENGTH),
      errorCode: null,
    };
    emit(BRIDGE_EVENT_TOPICS.ASSISTANT_PROGRESS, payload);
  };
  return {
    snapshot,
    now: Date.now(),
    nextWidgetSeq,
    saveCheckpoint: () => {
      if (checkpointSaved) {
        return;
      }
      checkpointSaved = true;
      session.checkpoints.push({ turnId, snapshot: structuredClone(snapshot) });
      if (session.checkpoints.length > BRIDGE_CONSTANTS.MOCK_ASSISTANT_MAX_CHECKPOINTS) {
        session.checkpoints.shift();
      }
    },
    pushTheme: () => {
      emit(BRIDGE_EVENT_TOPICS.THEME_UPDATED, snapshot.theme);
    },
    pushSnapshot: () => {
      emit(BRIDGE_EVENT_TOPICS.STATE_SNAPSHOT, snapshot);
    },
    beginTool: (tool, runningMessage) => {
      stepIndex += 1;
      callSeq += 1;
      const callId = `${BRIDGE_CONSTANTS.MOCK_ASSISTANT_CALL_ID_PREFIX}${session.turnSeq}-${callSeq}`;
      emitProgress("tool_running", tool, callId, runningMessage);
      return callId;
    },
    finishTool: (callId, tool, status, summary, affectedWidgetIds) => {
      const uniqueAffected = [...new Set(affectedWidgetIds)];
      toolCalls.push({ callId, tool, status, summary, affectedWidgetIds: uniqueAffected });
      emitProgress(mapToolStatusToPhase(status), tool, callId, summary);
    },
    setPendingConfirmation: (record) => {
      session.pendingConfirmation = record;
    },
    emitProgress,
  };
}

/** 创建挂载于 Mock Bridge 上的多轮对话式桌面助手控制器实例。 */
export function createMockAssistantController(
  snapshot: StateSnapshot,
  emit: MockAssistantEventEmitter,
): MockAssistantController {
  const sessions = new Map<string, MockAssistantSessionState>();
  let widgetSeq = 0;

  const sendMessage = (params: AssistantSendMessageParams): AssistantSendMessageResult => {
    assertValidSessionId(params.sessionId);
    const trimmed = params.message.trim();
    if (trimmed.length === 0 || trimmed.length > BRIDGE_CONSTANTS.MAX_PROMPT_LENGTH) {
      throw new BridgeRpcError("INVALID_PARAMS", BRIDGE_ERROR_MESSAGES.INVALID_PROMPT);
    }
    const session = getOrCreateSession(sessions, params.sessionId);
    session.turnSeq += 1;
    const turnId = `${BRIDGE_CONSTANTS.MOCK_ASSISTANT_TURN_ID_PREFIX}${session.turnSeq}`;
    const toolCalls: AssistantToolCallSummary[] = [];
    const ctx = createTurnExecutionContext(
      snapshot,
      session,
      params.sessionId,
      turnId,
      emit,
      () => {
        widgetSeq += 1;
        return widgetSeq;
      },
      toolCalls,
    );
    ctx.emitProgress("thinking", null, null, MOCK_ASSISTANT_MESSAGES.THINKING);
    const outcome = dispatchAssistantIntent(ctx, session, params, trimmed);
    ctx.emitProgress("ready", null, null, outcome.reply);
    const result: AssistantSendMessageResult = {
      sessionId: params.sessionId,
      turnId,
      reply: outcome.reply,
      toolCalls,
      canUndo: outcome.canUndo,
      visualScore: outcome.visualScore,
      pendingConfirmation: outcome.pendingConfirmation,
      snapshot: structuredClone(snapshot),
    };
    if (outcome.suggestions !== undefined && outcome.suggestions.length > 0) {
      result.suggestions = outcome.suggestions;
    }
    return result;
  };

  const undoTurn = (params: AssistantUndoTurnParams): AssistantUndoTurnResult => {
    assertValidSessionId(params.sessionId);
    const session = getOrCreateSession(sessions, params.sessionId);
    const targetIndex =
      params.turnId === undefined
        ? session.checkpoints.length - 1
        : session.checkpoints.findIndex((item) => item.turnId === params.turnId);
    const checkpoint = targetIndex >= 0 ? session.checkpoints[targetIndex] : undefined;
    if (checkpoint === undefined) {
      throw new BridgeRpcError("INVALID_PARAMS", BRIDGE_ERROR_MESSAGES.NO_UNDO_CHECKPOINT);
    }
    session.checkpoints.splice(targetIndex);
    session.pendingConfirmation = null;
    const themeChanged = hasThemeChanged(snapshot.theme, checkpoint.snapshot.theme);
    replaceSnapshotInPlace(snapshot, checkpoint.snapshot);
    if (themeChanged) {
      emit(BRIDGE_EVENT_TOPICS.THEME_UPDATED, snapshot.theme);
    }
    emit(BRIDGE_EVENT_TOPICS.STATE_SNAPSHOT, snapshot);
    return {
      sessionId: params.sessionId,
      undoneTurnId: checkpoint.turnId,
      reply: MOCK_ASSISTANT_MESSAGES.UNDO_REPLY,
      canUndo: session.checkpoints.length > 0,
      snapshot: structuredClone(snapshot),
    };
  };

  const resetSession = (params: AssistantResetSessionParams): AssistantResetSessionResult => {
    assertValidSessionId(params.sessionId);
    sessions.delete(params.sessionId);
    return { sessionId: params.sessionId, cleared: true };
  };

  return { sendMessage, undoTurn, resetSession };
}
