// 渲染 Apple Floating Pill Glass 底部输入条并联动上方悬浮对话面板、对称退场与多意图建议芯片。
import type { PlannerStatusPayload, WidgetInstance } from "@bridge/types";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import { useAnimatedSnapshot } from "@layout/useAnimatedPresence";
import type {
  AssistantLiveToolStep,
  AssistantThreadMessage,
  SendAssistantMessageOptions,
} from "@store/assistantState";
import { type RefObject, useCallback, useEffect, useMemo, useRef, useState } from "react";
import { AssistantThreadPanel } from "./AssistantThreadPanel";
import { PromptBarSecondarySlot, PromptErrorBanner } from "./PromptBarControls";
import { type LastDockTrailingSnapshot, PromptBarDockPill } from "./PromptBarDockPill";
import { resolveAssistantStatusPayload, usePromptStatusVisible } from "./PromptStatusPill";
import { PROMPT_BAR_CONSTANTS, type PromptSuggestionItem } from "./constants";

/** 外部一键触发预填到 Smart Prompt Bar 输入框的诊断或指令草稿结构。 */
export interface PromptPrefillDraft {
  readonly text: string;
  readonly seq: number;
}

/** Smart Prompt Bar 智能对话与微调输入条组件属性契约。 */
export interface SmartPromptBarProps {
  isHudMode: boolean;
  isExiting?: boolean;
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
  onToggleDrawer: () => void;
  onDismissHUD: () => void;
  onSyncHitRegions?: () => void;
}

/** 记录最近一次提交的指令、目标组件编号与草稿清理策略，供错误重试按钮复用。 */
interface LastPromptAttempt {
  prompt: string;
  targetWidgetId: string | null;
  clearDraftOnSuccess: boolean;
}

/** 保存对话面板退场期间需要保留的末帧消息与思考上下文快照。 */
interface AssistantThreadSnapshot {
  messages: readonly AssistantThreadMessage[];
  liveToolProgress: readonly AssistantLiveToolStep[];
  liveThinkingMessage: string | null;
  isBusy: boolean;
  focusedWidgetTitle: string | null;
}

/** 汇总输入条与上方悬浮槽位所需的派生展示状态集合。 */
interface PromptBarViewState {
  isBusy: boolean;
  showThreadPanel: boolean;
  collapsedStatusPayload: PlannerStatusPayload;
  activeError: string | null;
  currentTargetId: string | null;
  focusKey: string | null;
  canRetry: boolean;
}

/** 输入条正上方互斥悬浮槽位组件属性契约。 */
interface PromptBarUpperSlotProps {
  props: SmartPromptBarProps;
  isBarExiting: boolean;
  showThreadPanel: boolean;
  showCollapsedStatus: boolean;
  collapsedStatusPayload: PlannerStatusPayload;
  activeError: string | null;
  canRetry: boolean;
  onRetry: () => void;
  onSelectSuggestion: (promptText: string) => void;
  onSelectProposal: (promptText: string) => void;
}

/** 将规划器错误态载荷格式化为用户可读提示，缺失 Rust 工具链时补全 rustup 安装指引。 */
function resolvePlannerErrorMessage(plannerStatus: PlannerStatusPayload): string | null {
  if (plannerStatus.state !== "error") {
    return null;
  }
  if (plannerStatus.errorCode === PROMPT_BAR_CONSTANTS.RUST_TOOLCHAIN_MISSING_CODE) {
    const raw = plannerStatus.message ?? "";
    return raw.toLowerCase().includes(PROMPT_BAR_CONSTANTS.RUSTUP_KEYWORD)
      ? raw
      : PROMPT_BAR_CONSTANTS.RUST_TOOLCHAIN_MISSING_GUIDE;
  }
  return plannerStatus.message ?? PROMPT_BAR_CONSTANTS.STATUS_ERROR_FALLBACK;
}

/** 根据输入条属性与最近提交记录推导繁忙态、错误文案、聚焦键与重试资格。 */
function resolvePromptBarViewState(
  props: SmartPromptBarProps,
  lastAttempt: LastPromptAttempt | null,
): PromptBarViewState {
  const { isHudMode, targetWidget, plannerStatus, isSubmitting, errorMessage } = props;
  const isBusy =
    props.isAssistantBusy ||
    isSubmitting ||
    plannerStatus.state === "thinking" ||
    plannerStatus.state === "generating";
  const hasThreadContent = props.assistantMessages.length > 0 || props.isAssistantBusy;
  const showThreadPanel = props.isAssistantExpanded && hasThreadContent;
  const collapsedStatusPayload = resolveAssistantStatusPayload(
    plannerStatus,
    props.isAssistantBusy,
    props.liveToolProgress,
    props.liveThinkingMessage,
  );
  const activeError =
    props.assistantErrorMessage ?? errorMessage ?? resolvePlannerErrorMessage(plannerStatus);
  const currentTargetId = targetWidget?.id ?? null;
  const focusKey =
    props.isExiting === true || (!isHudMode && currentTargetId === null)
      ? null
      : `${String(isHudMode)}:${currentTargetId ?? ""}`;
  const canRetry =
    lastAttempt !== null &&
    lastAttempt.prompt.length > 0 &&
    lastAttempt.targetWidgetId === currentTargetId;
  return {
    isBusy,
    showThreadPanel,
    collapsedStatusPayload,
    activeError,
    currentTargetId,
    focusKey,
    canRetry,
  };
}

/** 在输入条处于激活态期间持续确保输入光标稳定落入需求文本框。 */
function usePromptAutoFocus(
  inputRef: RefObject<HTMLInputElement | null>,
  focusKey: string | null,
): void {
  useEffect(() => {
    if (focusKey === null) {
      return;
    }
    const focusInput = (): void => {
      inputRef.current?.focus();
    };
    focusInput();
    const frameId = window.requestAnimationFrame(focusInput);
    window.addEventListener("focus", focusInput);
    return () => {
      window.cancelAnimationFrame(frameId);
      window.removeEventListener("focus", focusInput);
    };
  }, [inputRef, focusKey]);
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
            liveThinkingMessage: props.liveThinkingMessage,
            isBusy: props.isAssistantBusy,
            focusedWidgetTitle,
          }
        : null,
    [
      isThreadActive,
      props.assistantMessages,
      props.liveToolProgress,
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

/** 渲染激活态或退场态稳定挂载的悬浮对话助手面板外壳以保留滚动位置。 */
function MountedThreadSlot({
  snapshot,
  isExiting,
  props,
  onSelectProposal,
}: {
  snapshot: AssistantThreadSnapshot;
  isExiting: boolean;
  props: SmartPromptBarProps;
  onSelectProposal: (promptText: string) => void;
}) {
  const noop = (): void => undefined;
  return (
    <div
      className={
        isExiting
          ? "pointer-events-none absolute inset-x-0 bottom-0 z-10 w-full"
          : "pointer-events-none w-full"
      }
    >
      <AssistantThreadPanel
        messages={snapshot.messages}
        liveToolProgress={snapshot.liveToolProgress}
        liveThinkingMessage={snapshot.liveThinkingMessage}
        isBusy={snapshot.isBusy}
        isExiting={isExiting}
        reducedMotion={props.reducedMotion}
        focusedWidgetTitle={snapshot.focusedWidgetTitle}
        onConfirmLocked={isExiting ? noop : (turnId) => void props.onConfirmLocked(turnId)}
        onKeepLocked={isExiting ? noop : props.onKeepLocked}
        onUndoTurn={isExiting ? noop : (turnId) => void props.onUndoTurn(turnId)}
        onResetSession={isExiting ? noop : () => void props.onResetSession()}
        onCollapse={isExiting ? noop : () => props.onSetAssistantExpanded(false)}
        onSelectProposal={isExiting ? noop : onSelectProposal}
      />
    </div>
  );
}

/** 渲染输入条正上方的互斥浮层及支持对称滑出退场的悬浮对话助手面板。 */
function PromptBarUpperSlot(slotProps: PromptBarUpperSlotProps) {
  const { props, isBarExiting, showThreadPanel, activeError, canRetry, onRetry } = slotProps;
  const { snapshot, isExiting } = useThreadPresenceSnapshot(
    props,
    !isBarExiting && showThreadPanel,
  );
  const isThreadActive = snapshot !== null && !isExiting;

  return (
    <div className="pointer-events-none relative flex w-full flex-col items-center gap-2.5">
      {snapshot !== null ? (
        <MountedThreadSlot
          snapshot={snapshot}
          isExiting={isExiting}
          props={props}
          onSelectProposal={slotProps.onSelectProposal}
        />
      ) : null}
      {isThreadActive ? (
        activeError !== null && !props.isAssistantBusy ? (
          <PromptErrorBanner errorText={activeError} canRetry={canRetry} onRetry={onRetry} />
        ) : null
      ) : (
        <PromptBarSecondarySlot
          isBarExiting={isBarExiting}
          showCollapsedStatus={slotProps.showCollapsedStatus}
          collapsedStatusPayload={slotProps.collapsedStatusPayload}
          isStatusSubmitting={props.isSubmitting || props.isAssistantBusy}
          activeError={activeError}
          canRetry={canRetry}
          assistantMessageCount={props.assistantMessages.length}
          isHudMode={props.isHudMode}
          hasTargetWidget={props.targetWidget !== null}
          {...(props.suggestions === undefined ? {} : { suggestions: props.suggestions })}
          onExpandAssistant={() => props.onSetAssistantExpanded(true)}
          onRetry={onRetry}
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
  );
  usePromptAutoFocus(inputRef, view.focusKey);
  const lastAppliedPrefillRef = useRef<number>(0);
  useEffect(() => {
    const draft = props.prefillDraft;
    if (draft !== undefined && draft !== null && draft.seq !== lastAppliedPrefillRef.current) {
      lastAppliedPrefillRef.current = draft.seq;
      setValue(draft.text);
      inputRef.current?.focus();
    }
  }, [props.prefillDraft]);
  const executeSubmit = usePromptSubmitHandler(
    props,
    view.isBusy,
    view.currentTargetId,
    setValue,
    setLastAttempt,
  );
  return {
    inputRef,
    value,
    setValue,
    lastAttempt,
    trailingSnapshot,
    view,
    statusPillVisible,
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
        activeError={ctrl.view.activeError}
        canRetry={ctrl.view.canRetry}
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
