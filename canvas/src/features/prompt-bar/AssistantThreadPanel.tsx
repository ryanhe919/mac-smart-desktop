// 渲染锚定于 SmartPromptBar 上方的 Liquid Glass 悬浮对话助手面板、工具轨迹、涉锁确认卡与对称退场态。
import type { AssistantLockedConfirmation } from "@bridge/types";
import { LockIcon, SparklesIcon } from "@design-system/Icons";
import { InertOrButton } from "@design-system/InertOrButton";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import type {
  AssistantLiveToolStep,
  AssistantThreadMessage,
  LockedConfirmationResolution,
} from "@store/assistantState";
import { type RefObject, useEffect, useRef } from "react";
import { AssistantMarkdown } from "./AssistantMarkdown";
import { AssistantProposalChips } from "./AssistantProposalChips";
import { AssistantToolChips } from "./AssistantToolChips";
import { ASSISTANT_THREAD_CONSTANTS, PROMPT_BAR_CONSTANTS } from "./constants";

/** 悬浮对话助手面板组件属性契约。 */
export interface AssistantThreadPanelProps {
  messages: readonly AssistantThreadMessage[];
  liveToolProgress: readonly AssistantLiveToolStep[];
  liveThinkingMessage: string | null;
  isBusy: boolean;
  isExiting?: boolean;
  reducedMotion: boolean;
  focusedWidgetTitle: string | null;
  onConfirmLocked: (turnId: string) => void;
  onKeepLocked: (turnId: string) => void;
  onUndoTurn: (turnId: string) => void;
  onResetSession: () => void;
  onCollapse: () => void;
  onSelectProposal?: (prompt: string) => void;
}

/** 悬浮对话流顶栏组件属性契约。 */
interface AssistantThreadHeaderProps {
  focusedWidgetTitle: string | null;
  isBusy: boolean;
  isExiting: boolean;
  onResetSession: () => void;
  onCollapse: () => void;
}

/** 渲染 38px 高紧凑顶栏，含 AI 助手标识、可选焦点组件微标与新对话/收起控制胶囊。 */
function AssistantThreadHeader({
  focusedWidgetTitle,
  isBusy,
  isExiting,
  onResetSession,
  onCollapse,
}: AssistantThreadHeaderProps) {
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
        <InertOrButton
          isExiting={isExiting}
          disabled={isBusy}
          ariaLabel={ASSISTANT_THREAD_CONSTANTS.NEW_CHAT_ARIA_LABEL}
          className="sd-assistant-header-btn sd-focus-ring"
          inertClassName="sd-assistant-header-btn"
          onClick={onResetSession}
        >
          {ASSISTANT_THREAD_CONSTANTS.NEW_CHAT_LABEL}
        </InertOrButton>
        <InertOrButton
          isExiting={isExiting}
          ariaLabel={ASSISTANT_THREAD_CONSTANTS.COLLAPSE_ARIA_LABEL}
          className="sd-assistant-header-btn sd-focus-ring"
          inertClassName="sd-assistant-header-btn"
          onClick={onCollapse}
        >
          {ASSISTANT_THREAD_CONSTANTS.COLLAPSE_LABEL}
        </InertOrButton>
      </div>
    </header>
  );
}

/** 渲染涉锁二次确认卡底部的待确认双按钮或已收敛状态标签。 */
function LockedConfirmationActions({
  resolution,
  isBusy,
  isExiting,
  onConfirm,
  onKeep,
}: {
  resolution: LockedConfirmationResolution;
  isBusy: boolean;
  isExiting: boolean;
  onConfirm: () => void;
  onKeep: () => void;
}) {
  if (resolution !== "pending") {
    return (
      <span className="sd-locked-confirm-resolved">
        {resolution === "confirmed"
          ? ASSISTANT_THREAD_CONSTANTS.LOCKED_CONFIRMED_STATUS
          : ASSISTANT_THREAD_CONSTANTS.LOCKED_KEPT_STATUS}
      </span>
    );
  }
  return (
    <div className="sd-locked-confirm-actions">
      <InertOrButton
        isExiting={isExiting}
        disabled={isBusy}
        className="sd-locked-confirm-primary sd-focus-ring"
        inertClassName="sd-locked-confirm-primary"
        onClick={onConfirm}
      >
        {ASSISTANT_THREAD_CONSTANTS.CONFIRM_LOCKED_LABEL}
      </InertOrButton>
      <InertOrButton
        isExiting={isExiting}
        disabled={isBusy}
        className="sd-locked-confirm-secondary sd-focus-ring"
        inertClassName="sd-locked-confirm-secondary"
        onClick={onKeep}
      >
        {ASSISTANT_THREAD_CONSTANTS.KEEP_LOCKED_LABEL}
      </InertOrButton>
    </div>
  );
}

/** 渲染嵌入助手气泡内的暖琥珀锁定组件二次确认卡与操作双按钮。 */
function LockedConfirmationCard({
  confirmation,
  resolution,
  isBusy,
  isExiting,
  onConfirm,
  onKeep,
}: {
  confirmation: AssistantLockedConfirmation;
  resolution: LockedConfirmationResolution;
  isBusy: boolean;
  isExiting: boolean;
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
      <LockedConfirmationActions
        resolution={resolution}
        isBusy={isBusy}
        isExiting={isExiting}
        onConfirm={onConfirm}
        onKeep={onKeep}
      />
    </div>
  );
}

/** 助手气泡底栏属性契约。 */
interface AssistantMessageFooterProps {
  visualScore: number | null;
  canUndo: boolean;
  isUndone: boolean;
  isBusy: boolean;
  isExiting: boolean;
  onUndo: () => void;
}

/** 渲染助手气泡底部的视觉美学评分徽章与一键撤销胶囊按钮。 */
function AssistantMessageFooter({
  visualScore,
  canUndo,
  isUndone,
  isBusy,
  isExiting,
  onUndo,
}: AssistantMessageFooterProps) {
  if (visualScore === null && !canUndo) {
    return null;
  }
  const scoreClass =
    visualScore !== null && visualScore >= PROMPT_BAR_CONSTANTS.REVIEW_PASS_SCORE_THRESHOLD
      ? "sd-review-score-badge sd-review-score-badge--pass sd-mono-tabular"
      : "sd-review-score-badge sd-review-score-badge--neutral sd-mono-tabular";
  const undoClass = isUndone
    ? "sd-assistant-undo-btn sd-assistant-undo-btn--undone sd-focus-ring"
    : "sd-assistant-undo-btn sd-focus-ring";
  return (
    <div className="sd-assistant-msg-footer">
      {canUndo ? (
        <InertOrButton
          isExiting={isExiting}
          disabled={isUndone || isBusy}
          ariaLabel={ASSISTANT_THREAD_CONSTANTS.UNDO_ARIA_LABEL}
          className={undoClass}
          onClick={onUndo}
        >
          {isUndone
            ? ASSISTANT_THREAD_CONSTANTS.UNDONE_LABEL
            : ASSISTANT_THREAD_CONSTANTS.UNDO_LABEL}
        </InertOrButton>
      ) : null}
      {visualScore !== null ? (
        <span className={`${scoreClass} sd-assistant-msg-score`}>
          {visualScore}
          {PROMPT_BAR_CONSTANTS.REVIEW_SCORE_DENOMINATOR}
        </span>
      ) : null}
    </div>
  );
}

/** 单条对话消息气泡组件属性契约。 */
interface AssistantMessageBubbleProps {
  message: AssistantThreadMessage;
  isBusy: boolean;
  isExiting: boolean;
  onConfirmLocked: (turnId: string) => void;
  onKeepLocked: (turnId: string) => void;
  onUndoTurn: (turnId: string) => void;
  onSelectProposal?: (prompt: string) => void;
}

/** 渲染单条用户或助手消息气泡及其工具步骤、创意提案胶囊、确认卡与操作栏。 */
function AssistantMessageBubble(props: AssistantMessageBubbleProps) {
  const { message, isBusy, isExiting } = props;
  if (message.role === "user") {
    return (
      <div className="sd-assistant-msg sd-assistant-msg--user">
        <p className="sd-assistant-msg-body">{message.content}</p>
      </div>
    );
  }
  const turnId = message.turnId ?? "";
  const confirmation = turnId.length > 0 ? (message.pendingConfirmation ?? null) : null;
  return (
    <div className="sd-assistant-msg sd-assistant-msg--assistant">
      {message.toolCalls !== undefined && message.toolCalls.length > 0 ? (
        <AssistantToolChips steps={message.toolCalls} />
      ) : null}
      <AssistantMarkdown content={message.content} />
      {message.suggestions !== undefined && message.suggestions.length > 0 ? (
        <AssistantProposalChips
          suggestions={message.suggestions}
          isBusy={isBusy}
          isExiting={isExiting}
          {...(props.onSelectProposal === undefined
            ? {}
            : { onSelectProposal: props.onSelectProposal })}
        />
      ) : null}
      {confirmation !== null ? (
        <LockedConfirmationCard
          confirmation={confirmation}
          resolution={message.confirmationResolution ?? "pending"}
          isBusy={isBusy}
          isExiting={isExiting}
          onConfirm={() => props.onConfirmLocked(turnId)}
          onKeep={() => props.onKeepLocked(turnId)}
        />
      ) : null}
      <AssistantMessageFooter
        visualScore={message.visualScore ?? null}
        canUndo={message.canUndo === true && turnId.length > 0}
        isUndone={message.isUndone === true}
        isBusy={isBusy}
        isExiting={isExiting}
        onUndo={() => props.onUndoTurn(turnId)}
      />
    </div>
  );
}

/** 渲染当前正在执行中的实时工具轨迹与思考占位助手气泡。 */
function LiveAssistantProgressBubble({
  liveToolProgress,
  liveThinkingMessage,
  isExiting,
}: {
  liveToolProgress: readonly AssistantLiveToolStep[];
  liveThinkingMessage: string | null;
  isExiting: boolean;
}) {
  const statusText = liveThinkingMessage ?? ASSISTANT_THREAD_CONSTANTS.THINKING_FALLBACK_LABEL;
  return (
    <div
      aria-live={isExiting ? undefined : "polite"}
      className="sd-assistant-msg sd-assistant-msg--assistant sd-assistant-msg--live"
    >
      {liveToolProgress.length > 0 ? (
        <AssistantToolChips steps={liveToolProgress} isLive={true} />
      ) : null}
      <p className="sd-assistant-live-text">{statusText}</p>
    </div>
  );
}

/** 在新消息或工具轨迹更新时自动滚动至对话流底部的辅助 Hook。 */
function useAssistantAutoScroll(
  scrollRef: RefObject<HTMLDivElement | null>,
  scrollTrigger: string,
  reducedMotion: boolean,
  isExiting: boolean,
): void {
  useEffect(() => {
    const container = scrollRef.current;
    if (isExiting || container === null || scrollTrigger.length === 0) {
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
  }, [scrollRef, scrollTrigger, reducedMotion, isExiting]);
}

/** 组装对话流面板根容器在激活态与退场态下的无障碍及逆变换热区属性。 */
function buildThreadPanelRootProps(isExiting: boolean) {
  return {
    role: isExiting ? undefined : "region",
    "aria-label": isExiting ? undefined : ASSISTANT_THREAD_CONSTANTS.PANEL_ARIA_LABEL,
    "aria-hidden": isExiting ? true : undefined,
    "data-overlay-exiting": isExiting
      ? LAYOUT_CONSTANTS.OVERLAY_EXIT_KIND_ASSISTANT_THREAD
      : undefined,
    "data-hit-region": isExiting ? undefined : LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
    "data-hit-untransformed": isExiting ? undefined : LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
    "data-hit-id": isExiting ? undefined : ASSISTANT_THREAD_CONSTANTS.HIT_REGION_ID,
    "data-corner-radius": isExiting
      ? undefined
      : String(ASSISTANT_THREAD_CONSTANTS.CORNER_RADIUS_PX),
    "data-glass-style": isExiting ? undefined : ASSISTANT_THREAD_CONSTANTS.GLASS_STYLE,
    className: isExiting
      ? "sd-glass-card sd-glass-regular sd-assistant-thread sd-assistant-thread--exiting pointer-events-none"
      : "sd-glass-card sd-glass-regular sd-assistant-thread pointer-events-auto",
  };
}

/** 渲染带 Web Frosted Occlusion Shield 与对称退场规范的悬浮对话助手流面板。 */
export function AssistantThreadPanel(props: AssistantThreadPanelProps) {
  const { messages, liveToolProgress, liveThinkingMessage, isBusy, reducedMotion } = props;
  const isExiting = props.isExiting === true;
  const scrollRef = useRef<HTMLDivElement | null>(null);
  const scrollTrigger = `${messages.length}|${liveToolProgress.length}|${liveThinkingMessage ?? ""}|${isBusy}`;
  useAssistantAutoScroll(scrollRef, scrollTrigger, reducedMotion, isExiting);

  return (
    <div {...buildThreadPanelRootProps(isExiting)}>
      <AssistantThreadHeader
        focusedWidgetTitle={props.focusedWidgetTitle}
        isBusy={isBusy}
        isExiting={isExiting}
        onResetSession={props.onResetSession}
        onCollapse={props.onCollapse}
      />
      <div ref={scrollRef} className="sd-assistant-messages sd-widget-scroll">
        {messages.map((message) => (
          <AssistantMessageBubble
            key={message.id}
            message={message}
            isBusy={isBusy}
            isExiting={isExiting}
            onConfirmLocked={props.onConfirmLocked}
            onKeepLocked={props.onKeepLocked}
            onUndoTurn={props.onUndoTurn}
            {...(props.onSelectProposal === undefined
              ? {}
              : { onSelectProposal: props.onSelectProposal })}
          />
        ))}
        {isBusy ? (
          <LiveAssistantProgressBubble
            liveToolProgress={liveToolProgress}
            liveThinkingMessage={liveThinkingMessage}
            isExiting={isExiting}
          />
        ) : null}
      </div>
    </div>
  );
}
