// 渲染 Apple Floating Pill Glass 底部输入条并联动上方 Liquid Glass 悬浮对话助手面板与多意图建议芯片。
import type { PlannerStatusPayload, WidgetInstance } from "@bridge/types";
import { GlassPill } from "@design-system/GlassPill";
import type {
  AssistantLiveToolStep,
  AssistantThreadMessage,
  SendAssistantMessageOptions,
} from "@store/assistantState";
import { useCallback, useEffect, useRef, useState } from "react";
import { AssistantThreadPanel } from "./AssistantThreadPanel";
import {
  ExpandAssistantPill,
  PromptBarTrailingControls,
  PromptErrorBanner,
  PromptInputForm,
  PromptSuggestionRow,
} from "./PromptBarControls";
import {
  PromptStatusPill,
  resolveAssistantStatusPayload,
  usePromptStatusVisible,
} from "./PromptStatusPill";
import { PROMPT_BAR_CONSTANTS } from "./constants";

/** Smart Prompt Bar 智能对话与微调输入条组件属性契约。 */
export interface SmartPromptBarProps {
  isHudMode: boolean;
  reducedMotion: boolean;
  targetWidget: WidgetInstance | null;
  plannerStatus: PlannerStatusPayload;
  isSubmitting: boolean;
  errorMessage: string | null;
  archivedCount: number;
  isDrawerOpen: boolean;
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
}

/** 记录最近一次提交的指令与目标组件编号，供错误重试按钮复用。 */
interface LastPromptAttempt {
  prompt: string;
  targetWidgetId: string | null;
}

/** 渲染输入条正上方的互斥浮层：对话流面板、折叠态状态胶囊、重展胶囊、错误条或建议芯片行。 */
function PromptBarUpperSlot({
  props,
  showThreadPanel,
  showCollapsedStatus,
  collapsedStatusPayload,
  activeError,
  canRetry,
  onRetry,
  onSelectSuggestion,
}: {
  props: SmartPromptBarProps;
  showThreadPanel: boolean;
  showCollapsedStatus: boolean;
  collapsedStatusPayload: PlannerStatusPayload;
  activeError: string | null;
  canRetry: boolean;
  onRetry: () => void;
  onSelectSuggestion: (promptText: string) => void;
}) {
  if (showThreadPanel) {
    return (
      <>
        <AssistantThreadPanel
          messages={props.assistantMessages}
          liveToolProgress={props.liveToolProgress}
          liveThinkingMessage={props.liveThinkingMessage}
          isBusy={props.isAssistantBusy}
          reducedMotion={props.reducedMotion}
          focusedWidgetTitle={props.targetWidget?.title ?? null}
          onConfirmLocked={(turnId) => void props.onConfirmLocked(turnId)}
          onKeepLocked={props.onKeepLocked}
          onUndoTurn={(turnId) => void props.onUndoTurn(turnId)}
          onResetSession={() => void props.onResetSession()}
          onCollapse={() => props.onSetAssistantExpanded(false)}
        />
        {activeError !== null && !props.isAssistantBusy ? (
          <PromptErrorBanner errorText={activeError} canRetry={canRetry} onRetry={onRetry} />
        ) : null}
      </>
    );
  }
  if (showCollapsedStatus) {
    return (
      <PromptStatusPill
        plannerStatus={collapsedStatusPayload}
        isSubmitting={props.isSubmitting || props.isAssistantBusy}
      />
    );
  }
  if (activeError !== null) {
    return <PromptErrorBanner errorText={activeError} canRetry={canRetry} onRetry={onRetry} />;
  }
  if (props.assistantMessages.length > 0) {
    return (
      <ExpandAssistantPill
        count={props.assistantMessages.length}
        onExpand={() => props.onSetAssistantExpanded(true)}
      />
    );
  }
  if (props.isHudMode && props.targetWidget === null) {
    return <PromptSuggestionRow onSelect={onSelectSuggestion} />;
  }
  return null;
}

/** 渲染 HUD 模式底部或右键微调呼出的 Floating Pill Glass 对话助手与智能需求输入条。 */
export function SmartPromptBar(props: SmartPromptBarProps) {
  const { isHudMode, targetWidget, plannerStatus, isSubmitting, errorMessage } = props;
  const inputRef = useRef<HTMLInputElement | null>(null);
  const [value, setValue] = useState<string>("");
  const [lastAttempt, setLastAttempt] = useState<LastPromptAttempt | null>(null);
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
  const statusPillVisible = usePromptStatusVisible(
    collapsedStatusPayload,
    isSubmitting || props.isAssistantBusy,
  );
  const showCollapsedStatus = !showThreadPanel && statusPillVisible;
  const activeError =
    props.assistantErrorMessage ??
    errorMessage ??
    (plannerStatus.state === "error"
      ? (plannerStatus.message ?? PROMPT_BAR_CONSTANTS.STATUS_ERROR_FALLBACK)
      : null);
  const currentTargetId = targetWidget?.id ?? null;
  const canRetry =
    lastAttempt !== null &&
    lastAttempt.prompt.length > 0 &&
    lastAttempt.targetWidgetId === currentTargetId;

  useEffect(() => {
    if (isHudMode || targetWidget !== null) {
      inputRef.current?.focus();
    }
  }, [isHudMode, targetWidget]);

  const executeSubmit = useCallback(
    async (promptText: string): Promise<void> => {
      const normalized = promptText.trim();
      if (normalized.length === 0 || isBusy) {
        return;
      }
      setLastAttempt({ prompt: normalized, targetWidgetId: currentTargetId });
      const options = targetWidget === null ? undefined : { focusedWidgetId: targetWidget.id };
      const ok = await props.onSendAssistantMessage(normalized, options);
      if (ok) {
        setValue("");
      }
    },
    [isBusy, props.onSendAssistantMessage, targetWidget, currentTargetId],
  );

  const barClassName = isBusy
    ? "sd-hud-bar sd-hud-bar--visible sd-prompt-bar sd-prompt-bar--busy pointer-events-auto w-full justify-between gap-2.5"
    : "sd-hud-bar sd-hud-bar--visible sd-prompt-bar pointer-events-auto w-full justify-between gap-2.5";

  return (
    <div className="pointer-events-none flex w-full max-w-[680px] flex-col items-center gap-2.5">
      <PromptBarUpperSlot
        props={props}
        showThreadPanel={showThreadPanel}
        showCollapsedStatus={showCollapsedStatus}
        collapsedStatusPayload={collapsedStatusPayload}
        activeError={activeError}
        canRetry={canRetry}
        onRetry={() => {
          if (lastAttempt !== null) {
            void executeSubmit(lastAttempt.prompt);
          }
        }}
        onSelectSuggestion={(promptText) => {
          setValue(promptText);
          inputRef.current?.focus();
        }}
      />
      <GlassPill
        size="lg"
        hitRegion={true}
        hitId={PROMPT_BAR_CONSTANTS.HIT_REGION_ID}
        cornerRadius={PROMPT_BAR_CONSTANTS.CORNER_RADIUS_PX}
        glassStyle={PROMPT_BAR_CONSTANTS.GLASS_STYLE}
        ariaLabel={PROMPT_BAR_CONSTANTS.BAR_ARIA_LABEL}
        className={barClassName}
      >
        <PromptInputForm
          inputRef={inputRef}
          value={value}
          isBusy={isBusy}
          targetWidget={targetWidget}
          onChange={setValue}
          onClearTarget={props.onClearTarget}
          onSubmit={(event) => {
            event.preventDefault();
            void executeSubmit(value);
          }}
        />
        <PromptBarTrailingControls
          isHudMode={isHudMode}
          archivedCount={props.archivedCount}
          isDrawerOpen={props.isDrawerOpen}
          onToggleDrawer={props.onToggleDrawer}
          onDismissHUD={props.onDismissHUD}
          onClearTarget={props.onClearTarget}
        />
        {isBusy ? (
          <div className="sd-prompt-progress-track" aria-hidden="true">
            <div className="sd-prompt-progress-fill" />
          </div>
        ) : null}
      </GlassPill>
    </div>
  );
}
