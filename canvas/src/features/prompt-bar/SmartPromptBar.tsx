// 渲染 Apple Floating Pill Glass 底部输入条并联动上方悬浮对话面板、对称退场与多意图建议芯片。
import type { PlannerStatusPayload, WidgetInstance } from "@bridge/types";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import { useAnimatedSnapshot } from "@layout/useAnimatedPresence";
import type {
  AssistantLiveExecutionStep,
  AssistantLiveToolStep,
  AssistantThreadMessage,
  SendAssistantMessageOptions,
} from "@store/assistantState";
import { type RefObject, useCallback, useEffect, useMemo, useRef, useState } from "react";
import { AssistantThreadPanel } from "./AssistantThreadPanel";
import { PromptBarSecondarySlot, PromptErrorBanner } from "./PromptBarControls";
import { type LastDockTrailingSnapshot, PromptBarDockPill } from "./PromptBarDockPill";
import { usePromptStatusVisible } from "./PromptStatusPill";
import { EMPTY_LIVE_STEPS, type PromptSuggestionItem } from "./constants";
import { type LastPromptAttempt, resolvePromptBarViewState } from "./promptBarState";

/** 外部一键触发预填到 Smart Prompt Bar 输入框的诊断或指令草稿结构。 */
export interface PromptPrefillDraft {
  readonly text: string;
  readonly seq: number;
}

/** Smart Prompt Bar 智能对话与微调输入条组件属性契约。 */
export interface SmartPromptBarProps {
  isHudMode: boolean;
  isExiting?: boolean;
  isBlockedByOverlay?: boolean;
  reducedMotion: boolean;
  targetWidget: WidgetInstance | null;
  prefillDraft?: PromptPrefillDraft | null;
  plannerStatus: PlannerStatusPayload;
  isSubmitting: boolean;
  errorMessage: string | null;
  archivedCount: number;
  isDrawerOpen: boolean;
  suggestions?: readonly PromptSuggestionItem[];
  assistantMessages: readonly AssistantThreadMessage[];
  liveToolProgress: readonly AssistantLiveToolStep[];
  liveSteps?: readonly AssistantLiveExecutionStep[];
  liveThinkingMessage: string | null;
  isAssistantBusy: boolean;
  isAssistantExpanded: boolean;
  assistantErrorMessage: string | null;
  onSendAssistantMessage: (
    message: string,
    options?: SendAssistantMessageOptions,
  ) => Promise<boolean>;
  onConfirmLocked: (turnId: string) => Promise<boolean>;
  onKeepLocked: (turnId: string) => void;
  onUndoTurn: (turnId?: string) => Promise<boolean>;
  onResetSession: () => Promise<void>;
  onSetAssistantExpanded: (expanded: boolean) => void;
  onClearTarget: () => void;
  onDismissError?: () => void;
  onConsumePrefillDraft?: () => void;
  onToggleDrawer: () => void;
  onDismissHUD: () => void;
  onSyncHitRegions?: () => void;
}

/** 保存对话面板退场期间需要保留的末帧消息与思考上下文快照。 */
interface AssistantThreadSnapshot {
  messages: readonly AssistantThreadMessage[];
  liveToolProgress: readonly AssistantLiveToolStep[];
  liveSteps: readonly AssistantLiveExecutionStep[];
  liveThinkingMessage: string | null;
  isBusy: boolean;
  focusedWidgetTitle: string | null;
}

/** 输入条正上方互斥悬浮槽位组件属性契约。 */
interface PromptBarUpperSlotProps {
  props: SmartPromptBarProps;
  isBarExiting: boolean;
  showThreadPanel: boolean;
  showCollapsedStatus: boolean;
  collapsedStatusPayload: PlannerStatusPayload;
  hasPendingConfirmation: boolean;
  activeError: string | null;
  canRetry: boolean;
  onCollapseThread: () => void;
  onRetry: () => void;
  onSelectSuggestion: (promptText: string) => void;
  onSelectProposal: (promptText: string) => void;
}

/** 判断当前文档焦点是否正位于非 SmartPromptBar 的其他可编辑控件（如便签或侧边浮层输入框）中。 */
function isExternalEditableFocused(promptInput: HTMLInputElement | null): boolean {
  const active = document.activeElement;
  if (active === null || active === promptInput || active === document.body) {
    return false;
  }
  if (
    active instanceof HTMLTextAreaElement ||
    active instanceof HTMLInputElement ||
    active instanceof HTMLSelectElement
  ) {
    return true;
  }
  return active instanceof HTMLElement && active.isContentEditable;
}

/** 在输入条处于激活态且未被主浮层或外部编辑器占用时自动聚焦需求文本框。 */
function usePromptAutoFocus(
  inputRef: RefObject<HTMLInputElement | null>,
  focusKey: string | null,
  isBlockedByOverlay: boolean,
): void {
  useEffect(() => {
    if (focusKey === null || isBlockedByOverlay) {
      return undefined;
    }
    const focusIfUnblocked = (): void => {
      if (!isExternalEditableFocused(inputRef.current)) {
        inputRef.current?.focus();
      }
    };
    focusIfUnblocked();
    const frameId = window.requestAnimationFrame(focusIfUnblocked);
    window.addEventListener("focus", focusIfUnblocked);
    return () => {
      window.cancelAnimationFrame(frameId);
      window.removeEventListener("focus", focusIfUnblocked);
    };
  }, [inputRef, focusKey, isBlockedByOverlay]);
}

/** 管理对话流展开与对称退场期间的末帧消息快照驻留状态。 */
function useThreadPresenceSnapshot(props: SmartPromptBarProps, isThreadActive: boolean) {
  const focusedWidgetTitle = props.targetWidget?.title ?? null;
  const liveThreadSnapshot = useMemo<AssistantThreadSnapshot | null>(
    () =>
      isThreadActive
        ? {
            messages: props.assistantMessages,
            liveToolProgress: props.liveToolProgress,
            liveSteps: props.liveSteps ?? EMPTY_LIVE_STEPS,
            liveThinkingMessage: props.liveThinkingMessage,
            isBusy: props.isAssistantBusy,
            focusedWidgetTitle,
          }
        : null,
    [
      isThreadActive,
      props.assistantMessages,
      props.liveToolProgress,
      props.liveSteps,
      props.liveThinkingMessage,
      props.isAssistantBusy,
      focusedWidgetTitle,
    ],
  );
  return useAnimatedSnapshot(
    liveThreadSnapshot,
    LAYOUT_CONSTANTS.OVERLAY_EXIT_ASSISTANT_THREAD_MS,
    props.reducedMotion,
    props.onSyncHitRegions,
  );
}

/** 渲染激活态或退场态稳定挂载的悬浮对话助手面板外壳以保留滚动位置并防遮挡重展胶囊。 */
function MountedThreadSlot({
  snapshot,
  isExiting,
  props,
  onCollapseThread,
  onSelectProposal,
}: {
  snapshot: AssistantThreadSnapshot;
  isExiting: boolean;
  props: SmartPromptBarProps;
  onCollapseThread: () => void;
  onSelectProposal: (promptText: string) => void;
}) {
  const noop = (): void => undefined;
  return (
    <div
      className={
        isExiting
          ? "pointer-events-none absolute inset-x-0 bottom-full z-10 mb-2.5 w-full"
          : "pointer-events-none w-full"
      }
    >
      <AssistantThreadPanel
        messages={snapshot.messages}
        liveToolProgress={snapshot.liveToolProgress}
        liveSteps={snapshot.liveSteps}
        liveThinkingMessage={snapshot.liveThinkingMessage}
        isBusy={snapshot.isBusy}
        isExiting={isExiting}
        reducedMotion={props.reducedMotion}
        focusedWidgetTitle={snapshot.focusedWidgetTitle}
        onConfirmLocked={isExiting ? noop : (turnId) => void props.onConfirmLocked(turnId)}
        onKeepLocked={isExiting ? noop : props.onKeepLocked}
        onUndoTurn={isExiting ? noop : (turnId) => void props.onUndoTurn(turnId)}
        onResetSession={isExiting ? noop : () => void props.onResetSession()}
        onCollapse={isExiting ? noop : onCollapseThread}
        onSelectProposal={isExiting ? noop : onSelectProposal}
      />
    </div>
  );
}

/** 渲染输入条正上方的悬浮对话助手面板、可关闭错误条与收起态永不断链重展槽位。 */
function PromptBarUpperSlot(slotProps: PromptBarUpperSlotProps) {
  const { props, isBarExiting, showThreadPanel, activeError, canRetry, onRetry } = slotProps;
  const { snapshot, isExiting } = useThreadPresenceSnapshot(
    props,
    !isBarExiting && showThreadPanel,
  );
  const isThreadActive = snapshot !== null && !isExiting;
  const dismissProp = props.onDismissError === undefined ? {} : { onDismiss: props.onDismissError };
  const dismissSlotProp =
    props.onDismissError === undefined ? {} : { onDismissError: props.onDismissError };

  return (
    <div className="pointer-events-none relative flex w-full flex-col items-center gap-2.5">
      {snapshot !== null ? (
        <MountedThreadSlot
          snapshot={snapshot}
          isExiting={isExiting}
          props={props}
          onCollapseThread={slotProps.onCollapseThread}
          onSelectProposal={slotProps.onSelectProposal}
        />
      ) : null}
      {isThreadActive ? (
        activeError !== null && !props.isAssistantBusy ? (
          <PromptErrorBanner
            errorText={activeError}
            canRetry={canRetry}
            onRetry={onRetry}
            {...dismissProp}
          />
        ) : null
      ) : (
        <PromptBarSecondarySlot
          isBarExiting={isBarExiting}
          showCollapsedStatus={slotProps.showCollapsedStatus}
          collapsedStatusPayload={slotProps.collapsedStatusPayload}
          isStatusSubmitting={props.isSubmitting || props.isAssistantBusy}
          isAssistantBusy={props.isAssistantBusy}
          hasPendingConfirmation={slotProps.hasPendingConfirmation}
          reducedMotion={props.reducedMotion}
          activeError={activeError}
          canRetry={canRetry}
          assistantMessageCount={props.assistantMessages.length}
          isHudMode={props.isHudMode}
          hasTargetWidget={props.targetWidget !== null}
          {...(props.suggestions === undefined ? {} : { suggestions: props.suggestions })}
          onExpandAssistant={() => props.onSetAssistantExpanded(true)}
          onRetry={onRetry}
          {...dismissSlotProp}
          onSelectSuggestion={slotProps.onSelectSuggestion}
        />
      )}
    </div>
  );
}

/** 缓存激活态尾部控制按钮快照以供输入条退场态保持视觉镜像一致的 Hook。 */
function useTrailingDockSnapshot(
  props: SmartPromptBarProps,
  isBarExiting: boolean,
): LastDockTrailingSnapshot {
  const ref = useRef<LastDockTrailingSnapshot>({
    isHudMode: props.isHudMode,
    archivedCount: props.archivedCount,
    isDrawerOpen: props.isDrawerOpen,
    targetWidget: props.targetWidget,
  });
  if (!isBarExiting) {
    ref.current = {
      isHudMode: props.isHudMode,
      archivedCount: props.archivedCount,
      isDrawerOpen: props.isDrawerOpen,
      targetWidget: props.targetWidget,
    };
  }
  return ref.current;
}

/** 构造提交自然语言对话消息并记录重试快照的异步回调 Hook。 */
function usePromptSubmitHandler(
  props: SmartPromptBarProps,
  isBusy: boolean,
  currentTargetId: string | null,
  setValue: (next: string) => void,
  setLastAttempt: (attempt: LastPromptAttempt) => void,
) {
  return useCallback(
    async (promptText: string, clearDraftOnSuccess: boolean): Promise<void> => {
      const normalized = promptText.trim();
      if (normalized.length === 0 || isBusy) {
        return;
      }
      setLastAttempt({
        prompt: normalized,
        targetWidgetId: currentTargetId,
        clearDraftOnSuccess,
      });
      const options =
        props.targetWidget === null ? undefined : { focusedWidgetId: props.targetWidget.id };
      const ok = await props.onSendAssistantMessage(normalized, options);
      if (ok && clearDraftOnSuccess) {
        setValue("");
      }
    },
    [
      isBusy,
      currentTargetId,
      props.onSendAssistantMessage,
      props.targetWidget,
      setValue,
      setLastAttempt,
    ],
  );
}

/** 聚合输入条草稿、重试记录、自动聚焦与退场镜像快照的内部控制器 Hook。 */
function useSmartPromptBarController(props: SmartPromptBarProps, isBarExiting: boolean) {
  const inputRef = useRef<HTMLInputElement | null>(null);
  const [value, setValue] = useState<string>("");
  const [lastAttempt, setLastAttempt] = useState<LastPromptAttempt | null>(null);
  const trailingSnapshot = useTrailingDockSnapshot(props, isBarExiting);
  const view = resolvePromptBarViewState(props, lastAttempt);
  const statusPillVisible = usePromptStatusVisible(
    view.collapsedStatusPayload,
    props.isSubmitting || props.isAssistantBusy,
    !isBarExiting,
  );
  usePromptAutoFocus(inputRef, view.focusKey, props.isBlockedByOverlay === true);
  const lastAppliedPrefillRef = useRef<number>(0);
  const onConsumePrefillRef = useRef(props.onConsumePrefillDraft);
  onConsumePrefillRef.current = props.onConsumePrefillDraft;
  useEffect(() => {
    const draft = props.prefillDraft;
    if (draft !== undefined && draft !== null && draft.seq !== lastAppliedPrefillRef.current) {
      lastAppliedPrefillRef.current = draft.seq;
      setValue(draft.text);
      inputRef.current?.focus();
      onConsumePrefillRef.current?.();
    }
  }, [props.prefillDraft]);
  const executeSubmit = usePromptSubmitHandler(
    props,
    view.isBusy,
    view.currentTargetId,
    setValue,
    setLastAttempt,
  );
  const handleCollapseThread = useCallback((): void => {
    props.onSetAssistantExpanded(false);
    window.requestAnimationFrame(() => inputRef.current?.focus());
  }, [props.onSetAssistantExpanded]);
  const hasPendingConfirmation = props.assistantMessages.some(
    (msg) =>
      msg.confirmationResolution === "pending" &&
      msg.pendingConfirmation !== null &&
      msg.pendingConfirmation !== undefined,
  );
  return {
    inputRef,
    value,
    setValue,
    lastAttempt,
    trailingSnapshot,
    view,
    statusPillVisible,
    hasPendingConfirmation,
    handleCollapseThread,
    executeSubmit,
  };
}

/** 渲染 HUD 模式底部或右键微调呼出的 Floating Pill Glass 对话助手与智能需求输入条。 */
export function SmartPromptBar(props: SmartPromptBarProps) {
  const isBarExiting = props.isExiting === true;
  const ctrl = useSmartPromptBarController(props, isBarExiting);

  return (
    <div
      aria-hidden={isBarExiting ? true : undefined}
      data-overlay-exiting={
        isBarExiting ? LAYOUT_CONSTANTS.OVERLAY_EXIT_KIND_PROMPT_BAR : undefined
      }
      className="pointer-events-none flex w-full max-w-[680px] flex-col items-center gap-2.5"
    >
      <PromptBarUpperSlot
        props={props}
        isBarExiting={isBarExiting}
        showThreadPanel={ctrl.view.showThreadPanel}
        showCollapsedStatus={!ctrl.view.showThreadPanel && ctrl.statusPillVisible}
        collapsedStatusPayload={ctrl.view.collapsedStatusPayload}
        hasPendingConfirmation={ctrl.hasPendingConfirmation}
        activeError={ctrl.view.activeError}
        canRetry={ctrl.view.canRetry}
        onCollapseThread={ctrl.handleCollapseThread}
        onRetry={() =>
          ctrl.lastAttempt !== null
            ? void ctrl.executeSubmit(ctrl.lastAttempt.prompt, ctrl.lastAttempt.clearDraftOnSuccess)
            : undefined
        }
        onSelectSuggestion={(text) => {
          ctrl.setValue(text);
          ctrl.inputRef.current?.focus();
        }}
        onSelectProposal={(promptText) => void ctrl.executeSubmit(promptText, false)}
      />
      <PromptBarDockPill
        isHudMode={props.isHudMode}
        isBarExiting={isBarExiting}
        archivedCount={props.archivedCount}
        isDrawerOpen={props.isDrawerOpen}
        targetWidget={props.targetWidget}
        trailingSnapshot={ctrl.trailingSnapshot}
        inputRef={ctrl.inputRef}
        value={ctrl.value}
        isBusy={ctrl.view.isBusy}
        onChange={ctrl.setValue}
        onClearTarget={props.onClearTarget}
        onToggleDrawer={props.onToggleDrawer}
        onDismissHUD={props.onDismissHUD}
        onSubmitPrompt={() => void ctrl.executeSubmit(ctrl.value, true)}
      />
    </div>
  );
}
