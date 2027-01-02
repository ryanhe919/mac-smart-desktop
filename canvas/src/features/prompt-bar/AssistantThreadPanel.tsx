// 渲染锚定于 SmartPromptBar 上方的 Liquid Glass 悬浮对话助手面板、工具轨迹、涉锁确认卡与对称退场态。
import { SparklesIcon } from "@design-system/Icons";
import { InertOrButton } from "@design-system/InertOrButton";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import type {
  AssistantLiveExecutionStep,
  AssistantLiveToolStep,
  AssistantThreadMessage,
} from "@store/assistantState";
import { AssistantExecutionTrace } from "./AssistantExecutionTrace";
import { LockedConfirmationCard } from "./AssistantLockedConfirmCard";
import { AssistantMarkdown } from "./AssistantMarkdown";
import { AssistantProposalChips } from "./AssistantProposalChips";
import { AssistantToolChips } from "./AssistantToolChips";
import { ASSISTANT_THREAD_CONSTANTS, EMPTY_LIVE_STEPS, PROMPT_BAR_CONSTANTS } from "./constants";
import { useStreamingAutoScroll } from "./useStreamingAutoScroll";

/** 悬浮对话助手面板组件属性契约。 */
export interface AssistantThreadPanelProps {
  messages: readonly AssistantThreadMessage[];
  liveToolProgress: readonly AssistantLiveToolStep[];
  liveSteps?: readonly AssistantLiveExecutionStep[];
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
  isLatestAssistant: boolean;
  reducedMotion: boolean;
  isBusy: boolean;
  isExiting: boolean;
  onConfirmLocked: (turnId: string) => void;
  onKeepLocked: (turnId: string) => void;
  onUndoTurn: (turnId: string) => void;
  onSelectProposal?: (prompt: string) => void;
}

/** 渲染单条助手回复气泡顶部的持久化轨迹时间轴或兼容历史工具胶囊行。 */
function AssistantMessageTraceSection({
  message,
  isLatestAssistant,
  reducedMotion,
  isExiting,
}: {
  message: AssistantThreadMessage;
  isLatestAssistant: boolean;
  reducedMotion: boolean;
  isExiting: boolean;
}) {
  if (message.steps !== undefined && message.steps.length > 0) {
    return (
      <AssistantExecutionTrace
        steps={message.steps}
        defaultExpanded={isLatestAssistant}
        reducedMotion={reducedMotion}
        isExiting={isExiting}
      />
    );
  }
  if (message.toolCalls !== undefined && message.toolCalls.length > 0) {
    return <AssistantToolChips steps={message.toolCalls} reducedMotion={reducedMotion} />;
  }
  return null;
}

/** 渲染单条助手气泡内的可选创意提案胶囊组与涉锁二次确认卡片。 */
function AssistantMessageInteractiveBlocks({
  message,
  turnId,
  isBusy,
  isExiting,
  onConfirmLocked,
  onKeepLocked,
  onSelectProposal,
}: {
  message: AssistantThreadMessage;
  turnId: string;
  isBusy: boolean;
  isExiting: boolean;
  onConfirmLocked: (turnId: string) => void;
  onKeepLocked: (turnId: string) => void;
  onSelectProposal?: (prompt: string) => void;
}) {
  const confirmation = turnId.length > 0 ? (message.pendingConfirmation ?? null) : null;
  return (
    <>
      {message.suggestions !== undefined && message.suggestions.length > 0 ? (
        <AssistantProposalChips
          suggestions={message.suggestions}
          isBusy={isBusy}
          isExiting={isExiting}
          {...(onSelectProposal === undefined ? {} : { onSelectProposal })}
        />
      ) : null}
      {confirmation !== null ? (
        <LockedConfirmationCard
          confirmation={confirmation}
          resolution={message.confirmationResolution ?? "pending"}
          isBusy={isBusy}
          isExiting={isExiting}
          onConfirm={() => onConfirmLocked(turnId)}
          onKeep={() => onKeepLocked(turnId)}
        />
      ) : null}
    </>
  );
}

/** 渲染单条用户或助手消息气泡及其思考执行轨迹、创意提案胶囊、确认卡与操作栏。 */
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
  return (
    <div className="sd-assistant-msg sd-assistant-msg--assistant">
      <AssistantMessageTraceSection
        message={message}
        isLatestAssistant={props.isLatestAssistant}
        reducedMotion={props.reducedMotion}
        isExiting={isExiting}
      />
      <AssistantMarkdown content={message.content} />
      <AssistantMessageInteractiveBlocks
        message={message}
        turnId={turnId}
        isBusy={isBusy}
        isExiting={isExiting}
        onConfirmLocked={props.onConfirmLocked}
        onKeepLocked={props.onKeepLocked}
        {...(props.onSelectProposal === undefined
          ? {}
          : { onSelectProposal: props.onSelectProposal })}
      />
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

/** 渲染当前正在执行中的实时思考过程、工具轨迹或兜底思考占位助手气泡。 */
function LiveAssistantProgressBubble({
  liveSteps,
  liveToolProgress,
  liveThinkingMessage,
  reducedMotion,
  isExiting,
}: {
  liveSteps: readonly AssistantLiveExecutionStep[];
  liveToolProgress: readonly AssistantLiveToolStep[];
  liveThinkingMessage: string | null;
  reducedMotion: boolean;
  isExiting: boolean;
}) {
  const statusText = liveThinkingMessage ?? ASSISTANT_THREAD_CONSTANTS.THINKING_FALLBACK_LABEL;
  return (
    <div
      aria-live={isExiting ? undefined : "polite"}
      className="sd-assistant-msg sd-assistant-msg--assistant sd-assistant-msg--live"
    >
      {liveSteps.length > 0 ? (
        <AssistantExecutionTrace
          isLive={true}
          liveSteps={liveSteps}
          liveThinkingMessage={liveThinkingMessage}
          reducedMotion={reducedMotion}
          isExiting={isExiting}
        />
      ) : (
        <>
          {liveToolProgress.length > 0 ? (
            <AssistantToolChips
              steps={liveToolProgress}
              isLive={true}
              reducedMotion={reducedMotion}
            />
          ) : null}
          <p className="sd-assistant-live-text">{statusText}</p>
        </>
      )}
    </div>
  );
}

/** 查找对话消息列表中最新一条助手回复消息的编号以确定默认展开轨迹项。 */
function findLatestAssistantMessageId(messages: readonly AssistantThreadMessage[]): string | null {
  for (let idx = messages.length - 1; idx >= 0; idx -= 1) {
    const candidate = messages[idx];
    if (candidate?.role === "assistant") {
      return candidate.id;
    }
  }
  return null;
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

/** 构造驱动消息流近底自动滚底的高频流式进度签名字符串。 */
function buildThreadStreamTrigger(
  liveSteps: readonly AssistantLiveExecutionStep[],
  liveToolProgress: readonly AssistantLiveToolStep[],
  liveThinkingMessage: string | null,
  isBusy: boolean,
): string {
  const lastLive = liveSteps[liveSteps.length - 1];
  const traceSig = `${liveSteps.length}:${lastLive?.thinking.length ?? 0}:${lastLive?.logs.length ?? 0}:${lastLive?.toolCalls.length ?? 0}`;
  return `${liveToolProgress.length}|${traceSig}|${liveThinkingMessage ?? ""}|${isBusy}`;
}

/** 渲染消息滚动区内的全部历史消息气泡与当前运行中实时轨迹气泡。 */
function AssistantThreadMessagesList({
  props,
  liveSteps,
  latestAssistantId,
  isExiting,
}: {
  props: AssistantThreadPanelProps;
  liveSteps: readonly AssistantLiveExecutionStep[];
  latestAssistantId: string | null;
  isExiting: boolean;
}) {
  const proposalProp =
    props.onSelectProposal === undefined ? {} : { onSelectProposal: props.onSelectProposal };
  return (
    <>
      {props.messages.map((message) => (
        <AssistantMessageBubble
          key={message.id}
          message={message}
          isLatestAssistant={message.id === latestAssistantId}
          reducedMotion={props.reducedMotion}
          isBusy={props.isBusy}
          isExiting={isExiting}
          onConfirmLocked={props.onConfirmLocked}
          onKeepLocked={props.onKeepLocked}
          onUndoTurn={props.onUndoTurn}
          {...proposalProp}
        />
      ))}
      {props.isBusy ? (
        <LiveAssistantProgressBubble
          liveSteps={liveSteps}
          liveToolProgress={props.liveToolProgress}
          liveThinkingMessage={props.liveThinkingMessage}
          reducedMotion={props.reducedMotion}
          isExiting={isExiting}
        />
      ) : null}
    </>
  );
}

/** 渲染带 Web Frosted Occlusion Shield 与对称退场规范的悬浮对话助手流面板。 */
export function AssistantThreadPanel(props: AssistantThreadPanelProps) {
  const { messages, liveToolProgress, liveThinkingMessage, isBusy, reducedMotion } = props;
  const liveSteps = props.liveSteps ?? EMPTY_LIVE_STEPS;
  const isExiting = props.isExiting === true;
  const latestAssistantId = findLatestAssistantMessageId(messages);
  const threadScroll = useStreamingAutoScroll({
    streamTrigger: buildThreadStreamTrigger(
      liveSteps,
      liveToolProgress,
      liveThinkingMessage,
      isBusy,
    ),
    forceTrigger: String(messages.length),
    enabled: !isExiting,
    forceBehavior: reducedMotion ? "auto" : "smooth",
  });

  return (
    <div {...buildThreadPanelRootProps(isExiting)}>
      <AssistantThreadHeader
        focusedWidgetTitle={props.focusedWidgetTitle}
        isBusy={isBusy}
        isExiting={isExiting}
        onResetSession={props.onResetSession}
        onCollapse={props.onCollapse}
      />
      <div
        ref={threadScroll.containerRef}
        onScroll={threadScroll.onScroll}
        className="sd-assistant-messages sd-widget-scroll"
      >
        <AssistantThreadMessagesList
          props={props}
          liveSteps={liveSteps}
          latestAssistantId={latestAssistantId}
          isExiting={isExiting}
        />
      </div>
    </div>
  );
}
