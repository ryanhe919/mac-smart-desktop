// 渲染锚定于 SmartPromptBar 上方的 Liquid Glass 悬浮对话助手面板、工具轨迹、涉锁确认卡与一键撤销栏。
import type { AssistantLockedConfirmation } from "@bridge/types";
import { LockIcon, SparklesIcon } from "@design-system/Icons";
import type {
  AssistantLiveToolStep,
  AssistantThreadMessage,
  LockedConfirmationResolution,
} from "@store/assistantState";
import { useEffect, useRef } from "react";
import { AssistantToolChips } from "./AssistantToolChips";
import { ASSISTANT_THREAD_CONSTANTS, PROMPT_BAR_CONSTANTS } from "./constants";

/** 悬浮对话助手面板组件属性契约。 */
export interface AssistantThreadPanelProps {
  messages: readonly AssistantThreadMessage[];
  liveToolProgress: readonly AssistantLiveToolStep[];
  liveThinkingMessage: string | null;
  isBusy: boolean;
  reducedMotion: boolean;
  focusedWidgetTitle: string | null;
  onConfirmLocked: (turnId: string) => void;
  onKeepLocked: (turnId: string) => void;
  onUndoTurn: (turnId: string) => void;
  onResetSession: () => void;
  onCollapse: () => void;
}

/** 渲染 38px 高紧凑顶栏，含 AI 助手标识、可选焦点组件微标与新对话/收起控制胶囊。 */
function AssistantThreadHeader({
  focusedWidgetTitle,
  isBusy,
  onResetSession,
  onCollapse,
}: {
  focusedWidgetTitle: string | null;
  isBusy: boolean;
  onResetSession: () => void;
  onCollapse: () => void;
}) {
  return (
    <header className="sd-assistant-header">
      <div className="flex min-w-0 items-center gap-1.5">
        <SparklesIcon size={13} className="shrink-0 text-[var(--sd-accent)]" />
        <span className="shrink-0 text-[12px] leading-[16px] font-semibold sd-text-primary">
          {ASSISTANT_THREAD_CONSTANTS.HEADER_TITLE}
        </span>
        {focusedWidgetTitle !== null ? (
          <span className="sd-assistant-focus-badge sd-truncate">
            {PROMPT_BAR_CONSTANTS.TWEAK_CHIP_PREFIX}
            {focusedWidgetTitle}
          </span>
        ) : null}
      </div>
      <div className="flex shrink-0 items-center gap-1.5">
        <button
          type="button"
          disabled={isBusy}
          aria-label={ASSISTANT_THREAD_CONSTANTS.NEW_CHAT_ARIA_LABEL}
          className="sd-assistant-header-btn sd-focus-ring"
          onClick={onResetSession}
        >
          {ASSISTANT_THREAD_CONSTANTS.NEW_CHAT_LABEL}
        </button>
        <button
          type="button"
          aria-label={ASSISTANT_THREAD_CONSTANTS.COLLAPSE_ARIA_LABEL}
          className="sd-assistant-header-btn sd-focus-ring"
          onClick={onCollapse}
        >
          {ASSISTANT_THREAD_CONSTANTS.COLLAPSE_LABEL}
        </button>
      </div>
    </header>
  );
}

/** 渲染嵌入助手气泡内的暖琥珀锁定组件二次确认卡与操作双按钮。 */
function LockedConfirmationCard({
  confirmation,
  resolution,
  isBusy,
  onConfirm,
  onKeep,
}: {
  confirmation: AssistantLockedConfirmation;
  resolution: LockedConfirmationResolution;
  isBusy: boolean;
  onConfirm: () => void;
  onKeep: () => void;
}) {
  return (
    <div
      data-locked-operation={confirmation.operation}
      data-confirmation-state={resolution}
      className="sd-locked-confirm-card"
    >
      <div className="sd-locked-confirm-head">
        <LockIcon locked={true} size={12} className="sd-locked-confirm-icon shrink-0" />
        <span className="sd-locked-confirm-title">{confirmation.promptText}</span>
      </div>
      <div className="sd-locked-confirm-titles">
        {confirmation.widgetTitles.map((title, index) => (
          <span
            key={`${confirmation.widgetIds[index] ?? title}-${index}`}
            className="sd-locked-confirm-widget-chip sd-truncate"
          >
            {title}
          </span>
        ))}
      </div>
      {resolution === "pending" ? (
        <div className="sd-locked-confirm-actions">
          <button
            type="button"
            disabled={isBusy}
            className="sd-locked-confirm-primary sd-focus-ring"
            onClick={onConfirm}
          >
            {ASSISTANT_THREAD_CONSTANTS.CONFIRM_LOCKED_LABEL}
          </button>
          <button
            type="button"
            disabled={isBusy}
            className="sd-locked-confirm-secondary sd-focus-ring"
            onClick={onKeep}
          >
            {ASSISTANT_THREAD_CONSTANTS.KEEP_LOCKED_LABEL}
          </button>
        </div>
      ) : (
        <span className="sd-locked-confirm-resolved">
          {resolution === "confirmed"
            ? ASSISTANT_THREAD_CONSTANTS.LOCKED_CONFIRMED_STATUS
            : ASSISTANT_THREAD_CONSTANTS.LOCKED_KEPT_STATUS}
        </span>
      )}
    </div>
  );
}

/** 渲染助手气泡底部的视觉美学评分徽章与一键撤销胶囊按钮。 */
function AssistantMessageFooter({
  visualScore,
  canUndo,
  isUndone,
  isBusy,
  onUndo,
}: {
  visualScore: number | null;
  canUndo: boolean;
  isUndone: boolean;
  isBusy: boolean;
  onUndo: () => void;
}) {
  if (visualScore === null && !canUndo) {
    return null;
  }
  const scoreBadgeClass =
    visualScore !== null && visualScore >= PROMPT_BAR_CONSTANTS.REVIEW_PASS_SCORE_THRESHOLD
      ? "sd-review-score-badge sd-review-score-badge--pass sd-mono-tabular"
      : "sd-review-score-badge sd-review-score-badge--neutral sd-mono-tabular";
  const undoClass = isUndone
    ? "sd-assistant-undo-btn sd-assistant-undo-btn--undone sd-focus-ring"
    : "sd-assistant-undo-btn sd-focus-ring";

  return (
    <div className="sd-assistant-msg-footer">
      {canUndo ? (
        <button
          type="button"
          disabled={isUndone || isBusy}
          aria-label={ASSISTANT_THREAD_CONSTANTS.UNDO_ARIA_LABEL}
          className={undoClass}
          onClick={onUndo}
        >
          {isUndone
            ? ASSISTANT_THREAD_CONSTANTS.UNDONE_LABEL
            : ASSISTANT_THREAD_CONSTANTS.UNDO_LABEL}
        </button>
      ) : null}
      {visualScore !== null ? (
        <span className={`${scoreBadgeClass} sd-assistant-msg-score`}>
          {visualScore}
          {PROMPT_BAR_CONSTANTS.REVIEW_SCORE_DENOMINATOR}
        </span>
      ) : null}
    </div>
  );
}

/** 渲染单条用户或助手消息气泡及其工具步骤、确认卡与操作栏。 */
function AssistantMessageBubble({
  message,
  isBusy,
  onConfirmLocked,
  onKeepLocked,
  onUndoTurn,
}: {
  message: AssistantThreadMessage;
  isBusy: boolean;
  onConfirmLocked: (turnId: string) => void;
  onKeepLocked: (turnId: string) => void;
  onUndoTurn: (turnId: string) => void;
}) {
  if (message.role === "user") {
    return (
      <div className="sd-assistant-msg sd-assistant-msg--user">
        <p className="sd-assistant-msg-body">{message.content}</p>
      </div>
    );
  }
  const turnId = message.turnId ?? "";
  const hasConfirm =
    message.pendingConfirmation !== null &&
    message.pendingConfirmation !== undefined &&
    turnId.length > 0;

  return (
    <div className="sd-assistant-msg sd-assistant-msg--assistant">
      {message.toolCalls !== undefined && message.toolCalls.length > 0 ? (
        <AssistantToolChips steps={message.toolCalls} />
      ) : null}
      <p className="sd-assistant-msg-body">{message.content}</p>
      {hasConfirm && message.pendingConfirmation ? (
        <LockedConfirmationCard
          confirmation={message.pendingConfirmation}
          resolution={message.confirmationResolution ?? "pending"}
          isBusy={isBusy}
          onConfirm={() => onConfirmLocked(turnId)}
          onKeep={() => onKeepLocked(turnId)}
        />
      ) : null}
      <AssistantMessageFooter
        visualScore={message.visualScore ?? null}
        canUndo={message.canUndo === true && turnId.length > 0}
        isUndone={message.isUndone === true}
        isBusy={isBusy}
        onUndo={() => onUndoTurn(turnId)}
      />
    </div>
  );
}

/** 渲染当前正在执行中的实时工具轨迹与思考占位助手气泡。 */
function LiveAssistantProgressBubble({
  liveToolProgress,
  liveThinkingMessage,
}: {
  liveToolProgress: readonly AssistantLiveToolStep[];
  liveThinkingMessage: string | null;
}) {
  const statusText = liveThinkingMessage ?? ASSISTANT_THREAD_CONSTANTS.THINKING_FALLBACK_LABEL;
  return (
    <div
      aria-live="polite"
      className="sd-assistant-msg sd-assistant-msg--assistant sd-assistant-msg--live"
    >
      {liveToolProgress.length > 0 ? (
        <AssistantToolChips steps={liveToolProgress} isLive={true} />
      ) : null}
      <p className="sd-assistant-live-text">{statusText}</p>
    </div>
  );
}

/** 渲染带 Web Frosted Occlusion Shield 与原生热区同步的悬浮对话助手流面板。 */
export function AssistantThreadPanel(props: AssistantThreadPanelProps) {
  const { messages, liveToolProgress, liveThinkingMessage, isBusy, reducedMotion } = props;
  const scrollRef = useRef<HTMLDivElement | null>(null);
  const scrollTrigger = `${messages.length}|${liveToolProgress.length}|${liveThinkingMessage ?? ""}|${isBusy}`;

  useEffect(() => {
    const container = scrollRef.current;
    if (container === null || scrollTrigger.length === 0) {
      return;
    }
    if (typeof container.scrollTo === "function") {
      container.scrollTo({
        top: container.scrollHeight,
        behavior: reducedMotion ? "auto" : "smooth",
      });
    } else {
      container.scrollTop = container.scrollHeight;
    }
  }, [scrollTrigger, reducedMotion]);

  return (
    <section
      aria-label={ASSISTANT_THREAD_CONSTANTS.PANEL_ARIA_LABEL}
      data-hit-region="true"
      data-hit-id={ASSISTANT_THREAD_CONSTANTS.HIT_REGION_ID}
      data-corner-radius={String(ASSISTANT_THREAD_CONSTANTS.CORNER_RADIUS_PX)}
      data-glass-style={ASSISTANT_THREAD_CONSTANTS.GLASS_STYLE}
      className="sd-glass-card sd-glass-regular sd-assistant-thread pointer-events-auto"
    >
      <AssistantThreadHeader
        focusedWidgetTitle={props.focusedWidgetTitle}
        isBusy={isBusy}
        onResetSession={props.onResetSession}
        onCollapse={props.onCollapse}
      />
      <div ref={scrollRef} className="sd-assistant-messages sd-widget-scroll">
        {messages.map((message) => (
          <AssistantMessageBubble
            key={message.id}
            message={message}
            isBusy={isBusy}
            onConfirmLocked={props.onConfirmLocked}
            onKeepLocked={props.onKeepLocked}
            onUndoTurn={props.onUndoTurn}
          />
        ))}
        {isBusy ? (
          <LiveAssistantProgressBubble
            liveToolProgress={liveToolProgress}
            liveThinkingMessage={liveThinkingMessage}
          />
        ) : null}
      </div>
    </section>
  );
}
