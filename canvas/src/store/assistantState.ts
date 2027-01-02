// 管理桌面对话助手会话、多轮消息流、实时工具步骤轨迹、涉锁确认、一键撤销与重置状态 Hook。
import {
  BRIDGE_EVENT_TOPICS,
  BRIDGE_METHODS,
  type BridgeClient,
  type StateSnapshot,
  canvasLogger,
} from "@bridge/index";
import {
  type Dispatch,
  type RefObject,
  type SetStateAction,
  useCallback,
  useEffect,
  useRef,
  useState,
} from "react";
import {
  type AssistantLiveExecutionStep,
  type AssistantLiveToolStep,
  type AssistantThreadMessage,
  type SendAssistantMessageOptions,
  applyResolvedConfirmations,
  applyUndoToMessages,
  buildSendParams,
  createAssistantMessageFromResult,
  mergeLiveExecutionStep,
  mergeLiveToolStep,
} from "./assistantReducers";
import { STORE_CONSTANTS } from "./constants";
import { deduplicateSnapshot } from "./snapshotEquality";
import { formatToolchainMissingMessage, resolveErrorMessage } from "./storeHelpers";

export type {
  AssistantLiveExecutionStep,
  AssistantLiveToolStep,
  AssistantThreadMessage,
  LockedConfirmationResolution,
  SendAssistantMessageOptions,
} from "./assistantReducers";

/** 桌面对话助手会话状态与全部交互操作返回契约。 */
export interface AssistantSessionHandle {
  assistantSessionId: string;
  assistantMessages: readonly AssistantThreadMessage[];
  liveToolProgress: readonly AssistantLiveToolStep[];
  liveSteps: readonly AssistantLiveExecutionStep[];
  liveThinkingMessage: string | null;
  isAssistantBusy: boolean;
  isAssistantExpanded: boolean;
  assistantErrorMessage: string | null;
  sendAssistantMessage(message: string, options?: SendAssistantMessageOptions): Promise<boolean>;
  confirmPendingLocked(turnId: string): Promise<boolean>;
  keepPendingLocked(turnId: string): void;
  undoAssistantTurn(turnId?: string): Promise<boolean>;
  resetAssistantSession(): Promise<void>;
  setAssistantExpanded(expanded: boolean): void;
  clearAssistantError(): void;
}

/** 对话助手动作执行器共享的可变引用与状态写入上下文。 */
interface AssistantRuntimeRef {
  client: BridgeClient;
  sessionId: string;
  busy: boolean;
  messages: readonly AssistantThreadMessage[];
  nextMessageId: () => string;
  setSnapshot: Dispatch<SetStateAction<StateSnapshot | null>>;
  setMessages: Dispatch<SetStateAction<readonly AssistantThreadMessage[]>>;
  setLiveToolProgress: Dispatch<SetStateAction<readonly AssistantLiveToolStep[]>>;
  setLiveSteps: Dispatch<SetStateAction<readonly AssistantLiveExecutionStep[]>>;
  setLiveThinkingMessage: Dispatch<SetStateAction<string | null>>;
  setIsBusy: Dispatch<SetStateAction<boolean>>;
  setIsExpanded: Dispatch<SetStateAction<boolean>>;
  setErrorMessage: Dispatch<SetStateAction<string | null>>;
}

/** 订阅 assistant.progress 实时推送并维护运行期工具步骤、流式思考轨迹与工具链缺失错误提示。 */
function useAssistantProgressSubscription(
  client: BridgeClient,
  sessionId: string,
  setLiveToolProgress: Dispatch<SetStateAction<readonly AssistantLiveToolStep[]>>,
  setLiveSteps: Dispatch<SetStateAction<readonly AssistantLiveExecutionStep[]>>,
  setLiveThinkingMessage: Dispatch<SetStateAction<string | null>>,
  setErrorMessage: Dispatch<SetStateAction<string | null>>,
): void {
  useEffect(() => {
    return client.subscribe(BRIDGE_EVENT_TOPICS.ASSISTANT_PROGRESS, (payload) => {
      if (payload.sessionId !== sessionId) {
        return;
      }
      setLiveSteps((prev) => mergeLiveExecutionStep(prev, payload));
      if (payload.phase === "thinking" || payload.phase === "thinking_delta") {
        setLiveThinkingMessage(payload.message);
        return;
      }
      if (payload.phase === "ready" || payload.phase === "error") {
        setLiveThinkingMessage(null);
        if (
          payload.phase === "error" &&
          payload.errorCode === STORE_CONSTANTS.RUST_TOOLCHAIN_MISSING_CODE
        ) {
          setErrorMessage(formatToolchainMissingMessage(payload.message));
        }
        return;
      }
      setLiveToolProgress((prev) => mergeLiveToolStep(prev, payload));
    });
  }, [
    client,
    sessionId,
    setLiveToolProgress,
    setLiveSteps,
    setLiveThinkingMessage,
    setErrorMessage,
  ]);
}

/** 重置当前轮次的实时工具步骤与流式思考进度缓冲状态。 */
function clearAssistantLiveProgress(rt: AssistantRuntimeRef): void {
  rt.setLiveToolProgress([]);
  rt.setLiveSteps([]);
  rt.setLiveThinkingMessage(null);
}

/** 发送一条用户消息至原生助手并回写快照、确认状态与回复消息。 */
async function dispatchAssistantSendRequest(
  rt: AssistantRuntimeRef,
  trimmed: string,
  options?: SendAssistantMessageOptions,
): Promise<boolean> {
  const userMsg: AssistantThreadMessage = {
    id: rt.nextMessageId(),
    role: "user",
    content: trimmed,
    ts: Date.now(),
  };
  rt.setMessages((prev) => [...prev, userMsg]);
  rt.setIsExpanded(true);
  rt.setIsBusy(true);
  rt.setErrorMessage(null);
  clearAssistantLiveProgress(rt);
  try {
    const params = buildSendParams(rt.sessionId, trimmed, options);
    const result = await rt.client.request(BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE, params);
    rt.setSnapshot((prev) => deduplicateSnapshot(prev, result.snapshot));
    const replyMsg = createAssistantMessageFromResult(rt.nextMessageId(), result);
    rt.setMessages((prev) => [
      ...applyResolvedConfirmations(prev, result, options?.confirmLockedIds),
      replyMsg,
    ]);
    return true;
  } catch (error: unknown) {
    const errText = resolveErrorMessage(error, STORE_CONSTANTS.ASSISTANT_SEND_FAILED_MESSAGE);
    canvasLogger.error(STORE_CONSTANTS.ASSISTANT_LOG_SCOPE, errText);
    rt.setErrorMessage(errText);
    return false;
  } finally {
    clearAssistantLiveProgress(rt);
    rt.setIsBusy(false);
  }
}

/** 构造发送消息与处理涉锁确认卡的交互回调集合。 */
function useAssistantSendActions(runtimeRef: RefObject<AssistantRuntimeRef>) {
  const sendAssistantMessage = useCallback(
    async (message: string, options?: SendAssistantMessageOptions): Promise<boolean> => {
      const rt = runtimeRef.current;
      const trimmed = message.trim();
      if (trimmed.length === 0 || rt.busy) {
        return false;
      }
      return dispatchAssistantSendRequest(rt, trimmed, options);
    },
    [runtimeRef],
  );
  const confirmPendingLocked = useCallback(
    async (turnId: string): Promise<boolean> => {
      const target = runtimeRef.current.messages.find(
        (msg) =>
          msg.turnId === turnId &&
          msg.confirmationResolution === "pending" &&
          msg.pendingConfirmation !== null &&
          msg.pendingConfirmation !== undefined,
      );
      if (target?.pendingConfirmation === undefined || target.pendingConfirmation === null) {
        return false;
      }
      return sendAssistantMessage(STORE_CONSTANTS.ASSISTANT_CONFIRM_MESSAGE, {
        confirmLockedIds: target.pendingConfirmation.widgetIds,
      });
    },
    [runtimeRef, sendAssistantMessage],
  );
  const keepPendingLocked = useCallback(
    (turnId: string): void => {
      runtimeRef.current.setMessages((prev) =>
        prev.map((msg) =>
          msg.turnId === turnId && msg.confirmationResolution === "pending"
            ? { ...msg, confirmationResolution: "kept_locked" }
            : msg,
        ),
      );
    },
    [runtimeRef],
  );
  return { sendAssistantMessage, confirmPendingLocked, keepPendingLocked };
}

/** 执行单轮助手变更撤销 RPC 请求并回写快照与撤销提示消息。 */
async function dispatchAssistantUndoRequest(
  rt: AssistantRuntimeRef,
  turnId?: string,
): Promise<boolean> {
  rt.setIsBusy(true);
  rt.setErrorMessage(null);
  try {
    const params =
      turnId === undefined ? { sessionId: rt.sessionId } : { sessionId: rt.sessionId, turnId };
    const result = await rt.client.request(BRIDGE_METHODS.ASSISTANT_UNDO_TURN, params);
    rt.setSnapshot((prev) => deduplicateSnapshot(prev, result.snapshot));
    const undoNotice: AssistantThreadMessage = {
      id: rt.nextMessageId(),
      role: "assistant",
      content: result.reply,
      ts: Date.now(),
      canUndo: false,
      visualScore: null,
      pendingConfirmation: null,
    };
    rt.setMessages((prev) => [
      ...applyUndoToMessages(prev, result.undoneTurnId, result.canUndo),
      undoNotice,
    ]);
    return true;
  } catch (error: unknown) {
    const errText = resolveErrorMessage(error, STORE_CONSTANTS.ASSISTANT_UNDO_FAILED_MESSAGE);
    canvasLogger.error(STORE_CONSTANTS.ASSISTANT_LOG_SCOPE, errText);
    rt.setErrorMessage(errText);
    return false;
  } finally {
    rt.setIsBusy(false);
  }
}

/** 构造一键撤销指定轮次与清空会话两个生命周期控制回调。 */
function useAssistantTurnControls(runtimeRef: RefObject<AssistantRuntimeRef>) {
  const undoAssistantTurn = useCallback(
    async (turnId?: string): Promise<boolean> => {
      const rt = runtimeRef.current;
      return rt.busy ? false : dispatchAssistantUndoRequest(rt, turnId);
    },
    [runtimeRef],
  );
  const resetAssistantSession = useCallback(async (): Promise<void> => {
    const rt = runtimeRef.current;
    if (rt.busy) {
      return;
    }
    rt.setErrorMessage(null);
    try {
      await rt.client.request(BRIDGE_METHODS.ASSISTANT_RESET_SESSION, { sessionId: rt.sessionId });
      rt.setMessages([]);
      clearAssistantLiveProgress(rt);
      rt.setIsExpanded(false);
    } catch (error: unknown) {
      const errText = resolveErrorMessage(error, STORE_CONSTANTS.ASSISTANT_RESET_FAILED_MESSAGE);
      canvasLogger.error(STORE_CONSTANTS.ASSISTANT_LOG_SCOPE, errText);
      rt.setErrorMessage(errText);
    }
  }, [runtimeRef]);
  return { undoAssistantTurn, resetAssistantSession };
}

/** 初始化对话助手会话状态、实时流式缓冲区与同步运行时引用的内部 Hook。 */
function useAssistantCoreRuntime(
  client: BridgeClient,
  setSnapshot: Dispatch<SetStateAction<StateSnapshot | null>>,
) {
  const [assistantSessionId] = useState<string>(
    () => `${STORE_CONSTANTS.ASSISTANT_SESSION_PREFIX}${Date.now()}`,
  );
  const [assistantMessages, setMessages] = useState<readonly AssistantThreadMessage[]>([]);
  const [liveToolProgress, setLiveToolProgress] = useState<readonly AssistantLiveToolStep[]>([]);
  const [liveSteps, setLiveSteps] = useState<readonly AssistantLiveExecutionStep[]>([]);
  const [liveThinkingMessage, setLiveThinkingMessage] = useState<string | null>(null);
  const [isAssistantBusy, setIsBusy] = useState<boolean>(false);
  const [isAssistantExpanded, setIsExpanded] = useState<boolean>(false);
  const [assistantErrorMessage, setErrorMessage] = useState<string | null>(null);
  const msgSeqRef = useRef<number>(0);
  const nextMessageId = useCallback((): string => {
    msgSeqRef.current += 1;
    return `${STORE_CONSTANTS.ASSISTANT_MSG_ID_PREFIX}${msgSeqRef.current}`;
  }, []);
  const runtimeRef = useRef<AssistantRuntimeRef>({
    client,
    sessionId: assistantSessionId,
    busy: isAssistantBusy,
    messages: assistantMessages,
    nextMessageId,
    setSnapshot,
    setMessages,
    setLiveToolProgress,
    setLiveSteps,
    setLiveThinkingMessage,
    setIsBusy,
    setIsExpanded,
    setErrorMessage,
  });
  runtimeRef.current.client = client;
  runtimeRef.current.busy = isAssistantBusy;
  runtimeRef.current.messages = assistantMessages;
  runtimeRef.current.setSnapshot = setSnapshot;
  return {
    assistantSessionId,
    assistantMessages,
    liveToolProgress,
    liveSteps,
    liveThinkingMessage,
    isAssistantBusy,
    isAssistantExpanded,
    assistantErrorMessage,
    setLiveToolProgress,
    setLiveSteps,
    setLiveThinkingMessage,
    setIsExpanded,
    setErrorMessage,
    runtimeRef,
  };
}

/** 管理桌面对话助手完整多轮会话、实时轨迹、涉锁确认、撤销与重置的 Hook。 */
export function useAssistantSession(
  client: BridgeClient,
  setSnapshot: Dispatch<SetStateAction<StateSnapshot | null>>,
): AssistantSessionHandle {
  const core = useAssistantCoreRuntime(client, setSnapshot);
  useAssistantProgressSubscription(
    client,
    core.assistantSessionId,
    core.setLiveToolProgress,
    core.setLiveSteps,
    core.setLiveThinkingMessage,
    core.setErrorMessage,
  );
  const sendActions = useAssistantSendActions(core.runtimeRef);
  const turnControls = useAssistantTurnControls(core.runtimeRef);
  const clearAssistantError = useCallback(
    (): void => core.setErrorMessage(null),
    [core.setErrorMessage],
  );
  return {
    assistantSessionId: core.assistantSessionId,
    assistantMessages: core.assistantMessages,
    liveToolProgress: core.liveToolProgress,
    liveSteps: core.liveSteps,
    liveThinkingMessage: core.liveThinkingMessage,
    isAssistantBusy: core.isAssistantBusy,
    isAssistantExpanded: core.isAssistantExpanded,
    assistantErrorMessage: core.assistantErrorMessage,
    ...sendActions,
    ...turnControls,
    setAssistantExpanded: core.setIsExpanded,
    clearAssistantError,
  };
}
