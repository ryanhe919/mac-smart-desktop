// 渲染 HUD 与编辑态复用的四阶段可视化审校进度胶囊、阶段点阵、GPU 进度条与评分徽标。
import type { PlannerStatusPayload } from "@bridge/types";
import { resolveRustForgeStep, useForgeStopwatch } from "@layout/GhostForgeCard";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import type { AssistantLiveToolStep } from "@store/assistantState";
import { useEffect, useRef, useState } from "react";
import {
  ASSISTANT_THREAD_CONSTANTS,
  ASSISTANT_TOOL_LABELS,
  PROMPT_BAR_CONSTANTS,
  REVIEW_REFINE_KEYWORDS,
  REVIEW_STEP_INDICES,
  RUST_FORGE_STAGES,
} from "./constants";

/** 当对话面板不可见且助手后台执行中时合成单行进度胶囊所需的状态载荷。 */
export function resolveAssistantStatusPayload(
  plannerStatus: PlannerStatusPayload,
  isAssistantBusy: boolean,
  liveToolProgress: readonly AssistantLiveToolStep[],
  liveThinkingMessage: string | null,
): PlannerStatusPayload {
  if (!isAssistantBusy) {
    return plannerStatus;
  }
  const latestStep = liveToolProgress[liveToolProgress.length - 1];
  const message =
    latestStep !== undefined
      ? `${ASSISTANT_TOOL_LABELS[latestStep.tool]}：${latestStep.summary}`
      : (liveThinkingMessage ?? ASSISTANT_THREAD_CONSTANTS.THINKING_FALLBACK_LABEL);
  return {
    state: latestStep !== undefined ? "generating" : "thinking",
    requestId: ASSISTANT_THREAD_CONSTANTS.COLLAPSED_BUSY_REQUEST_ID,
    targetWidgetId: null,
    message,
    errorCode: null,
  };
}

/** 解析后的单帧可视化审校阶段展示模型。 */
interface VisualReviewStageModel {
  step: number;
  progress: number;
  isRefining: boolean;
  isDone: boolean;
  message: string;
  score: number | null;
}

/** 从规划器状态消息中提取百分制美学评分数值。 */
export function extractVisualReviewScore(message: string | null): number | null {
  if (message === null || message.length === 0) {
    return null;
  }
  const matched = PROMPT_BAR_CONSTANTS.REVIEW_SCORE_PATTERN.exec(message);
  if (matched?.[1] === undefined) {
    return null;
  }
  const parsed = Number.parseInt(matched[1], 10);
  return Number.isNaN(parsed) ? null : parsed;
}

/** 判断当前规划器状态是否属于可展示停留评分反馈的完成态。 */
function isReadyReviewFeedback(plannerStatus: PlannerStatusPayload): boolean {
  if (plannerStatus.state !== "ready") {
    return false;
  }
  const hasMessage = plannerStatus.message !== null && plannerStatus.message.trim().length > 0;
  if (!hasMessage) {
    return false;
  }
  return (
    extractVisualReviewScore(plannerStatus.message) !== null ||
    plannerStatus.targetWidgetId === PROMPT_BAR_CONSTANTS.LAYOUT_PLAN_WIDGET_ID
  );
}

/** 将规划器状态与提交标记映射为四阶段可视化审校展示模型。 */
function resolveVisualReviewStage(
  plannerStatus: PlannerStatusPayload,
  isSubmitting: boolean,
): VisualReviewStageModel {
  const rawMessage = plannerStatus.message?.trim() ?? "";
  const score = extractVisualReviewScore(rawMessage);
  if (plannerStatus.state === "ready" && !isSubmitting) {
    return {
      step: PROMPT_BAR_CONSTANTS.REVIEW_STAGE_READY,
      progress: PROMPT_BAR_CONSTANTS.REVIEW_PROGRESS_READY,
      isRefining: false,
      isDone: true,
      message: rawMessage.length > 0 ? rawMessage : PROMPT_BAR_CONSTANTS.STATUS_READY_FALLBACK,
      score,
    };
  }
  if (plannerStatus.state === "generating") {
    const isRefining = REVIEW_REFINE_KEYWORDS.some((keyword) => rawMessage.includes(keyword));
    return {
      step: isRefining
        ? PROMPT_BAR_CONSTANTS.REVIEW_STAGE_REFINING
        : PROMPT_BAR_CONSTANTS.REVIEW_STAGE_VERIFYING,
      progress: isRefining
        ? PROMPT_BAR_CONSTANTS.REVIEW_PROGRESS_REFINING
        : PROMPT_BAR_CONSTANTS.REVIEW_PROGRESS_VERIFYING,
      isRefining,
      isDone: false,
      message: rawMessage.length > 0 ? rawMessage : PROMPT_BAR_CONSTANTS.STATUS_GENERATING_FALLBACK,
      score,
    };
  }
  return {
    step: PROMPT_BAR_CONSTANTS.REVIEW_STAGE_THINKING,
    progress: PROMPT_BAR_CONSTANTS.REVIEW_PROGRESS_THINKING,
    isRefining: false,
    isDone: false,
    message: rawMessage.length > 0 ? rawMessage : PROMPT_BAR_CONSTANTS.STATUS_THINKING_FALLBACK,
    score,
  };
}

/** 管理审校完成态在展示 2400ms 评分反馈后自动淡出的显隐状态 Hook。 */
export function usePromptStatusVisible(
  plannerStatus: PlannerStatusPayload,
  isSubmitting: boolean,
  enabled = true,
): boolean {
  const isBusy =
    isSubmitting || plannerStatus.state === "thinking" || plannerStatus.state === "generating";
  const hasReadyFeedback = !isBusy && isReadyReviewFeedback(plannerStatus);
  const feedbackKey = hasReadyFeedback
    ? `${plannerStatus.requestId ?? ""}|${plannerStatus.targetWidgetId ?? ""}|${plannerStatus.message ?? ""}`
    : null;
  const [dismissedKey, setDismissedKey] = useState<string | null>(null);
  const timerRef = useRef<number | null>(null);

  useEffect(() => {
    if (timerRef.current !== null) {
      window.clearTimeout(timerRef.current);
      timerRef.current = null;
    }
    if (!enabled || feedbackKey === null || dismissedKey === feedbackKey) {
      return undefined;
    }
    timerRef.current = window.setTimeout(() => {
      timerRef.current = null;
      setDismissedKey(feedbackKey);
    }, PROMPT_BAR_CONSTANTS.REVIEW_READY_DISPLAY_MS);
    return () => {
      if (timerRef.current !== null) {
        window.clearTimeout(timerRef.current);
        timerRef.current = null;
      }
    };
  }, [enabled, feedbackKey, dismissedKey]);

  if (!enabled) {
    return false;
  }
  return isBusy || (feedbackKey !== null && dismissedKey !== feedbackKey);
}

/** 根据单个节点序号与当前审校阶段解析节点圆点样式类名。 */
function resolveDotClassName(dotStep: number, stage: VisualReviewStageModel): string {
  if (stage.isDone || dotStep < stage.step) {
    return "sd-review-dot sd-review-dot--done";
  }
  if (dotStep === stage.step) {
    return stage.isRefining
      ? "sd-review-dot sd-review-dot--refine"
      : "sd-review-dot sd-review-dot--active";
  }
  return "sd-review-dot";
}

/** 根据审校阶段与评分数值解析评分微胶囊样式类名。 */
function resolveScoreBadgeClass(score: number, stage: VisualReviewStageModel): string {
  if (stage.isDone) {
    return score >= PROMPT_BAR_CONSTANTS.REVIEW_PASS_SCORE_THRESHOLD
      ? "sd-review-score-badge sd-review-score-badge--pass sd-mono-tabular"
      : "sd-review-score-badge sd-review-score-badge--neutral sd-mono-tabular";
  }
  return "sd-review-score-badge sd-review-score-badge--refine sd-mono-tabular";
}

/** 判断当前状态文案是否处于 Rust 插件锻造编译流水线阶段。 */
function isRustForgeMessage(message: string): boolean {
  const lowered = message.toLowerCase();
  return PROMPT_BAR_CONSTANTS.RUST_FORGE_DETECT_KEYWORDS.some((kw) => lowered.includes(kw));
}

/** 进度与评分胶囊组件属性契约，支持可选点击直达对话流与右侧微标提示。 */
export interface PromptStatusPillProps {
  plannerStatus: PlannerStatusPayload;
  isSubmitting: boolean;
  visible?: boolean;
  reducedMotion?: boolean;
  onClick?: () => void;
  actionHint?: string;
  ariaLabel?: string;
}

/** 渲染进度胶囊内部的四阶段点阵、文案、秒表、美学评分微胶囊与可选展开提示。 */
function PromptStatusPillContent({
  stage,
  displayMessage,
  isForgeActive,
  elapsedLabel,
  actionHint,
}: {
  stage: VisualReviewStageModel;
  displayMessage: string;
  isForgeActive: boolean;
  elapsedLabel: string;
  actionHint?: string;
}) {
  const barFillClass = stage.isDone
    ? "sd-review-bar-fill sd-review-bar-fill--done"
    : "sd-review-bar-fill";
  return (
    <>
      <span className="sd-review-dots" aria-hidden="true">
        {REVIEW_STEP_INDICES.map((dotStep) => (
          <span key={dotStep} className={resolveDotClassName(dotStep, stage)} />
        ))}
      </span>
      <span className="sd-truncate text-[12px] leading-[16px] font-medium sd-text-primary">
        {displayMessage}
      </span>
      {isForgeActive ? (
        <span className="sd-review-score-badge sd-review-score-badge--neutral sd-mono-tabular">
          {elapsedLabel}
        </span>
      ) : null}
      {stage.score !== null ? (
        <span className={resolveScoreBadgeClass(stage.score, stage)}>
          {stage.score}
          {PROMPT_BAR_CONSTANTS.REVIEW_SCORE_DENOMINATOR}
        </span>
      ) : null}
      {actionHint !== undefined ? (
        <span className="sd-status-action-hint">{actionHint}</span>
      ) : null}
      <span className="sd-review-bar-track" aria-hidden="true">
        <span className={barFillClass} style={{ transform: `scaleX(${stage.progress})` }} />
      </span>
    </>
  );
}

/** 构造状态胶囊与原生热区上报共享的 data-* 属性集合。 */
function buildStatusPillAttrs(reviewStage: number) {
  return {
    "data-hit-region": LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
    "data-hit-untransformed": LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
    "data-hit-id": PROMPT_BAR_CONSTANTS.STATUS_HIT_REGION_ID,
    "data-corner-radius": String(PROMPT_BAR_CONSTANTS.CORNER_RADIUS_PX),
    "data-glass-style": PROMPT_BAR_CONSTANTS.GLASS_STYLE,
    "data-review-stage": String(reviewStage),
  };
}

/** 根据当前阶段与锻造状态拼接带 5 阶段前缀的胶囊展示文案与阶段序号。 */
function resolveStatusDisplayInfo(
  stage: VisualReviewStageModel,
  isForgeActive: boolean,
): { displayMessage: string; reviewStage: number } {
  const forgeStep = isForgeActive ? resolveRustForgeStep(stage.message) : null;
  const forgeStageMeta = forgeStep !== null ? RUST_FORGE_STAGES[forgeStep - 1] : undefined;
  return {
    displayMessage:
      forgeStageMeta !== undefined
        ? `[${forgeStageMeta.step}/5 ${forgeStageMeta.label}] ${stage.message}`
        : stage.message,
    reviewStage: forgeStep ?? stage.step,
  };
}

/** 渲染四阶段可视化审校与 Rust 5 阶段锻造实时进度胶囊，支持点击直达展开对话流。 */
export function PromptStatusPill({
  plannerStatus,
  isSubmitting,
  visible,
  reducedMotion = false,
  onClick,
  actionHint,
  ariaLabel,
}: PromptStatusPillProps) {
  const autoVisible = usePromptStatusVisible(plannerStatus, isSubmitting, visible === undefined);
  const isVisible = visible ?? autoVisible;
  const stage = resolveVisualReviewStage(plannerStatus, isSubmitting);
  const isForgeActive = isVisible && !stage.isDone && isRustForgeMessage(stage.message);
  const elapsedLabel = useForgeStopwatch(isForgeActive, reducedMotion);
  if (!isVisible) {
    return null;
  }
  const { displayMessage, reviewStage } = resolveStatusDisplayInfo(stage, isForgeActive);
  const sharedAttrs = buildStatusPillAttrs(reviewStage);
  const inner = (
    <PromptStatusPillContent
      stage={stage}
      displayMessage={displayMessage}
      isForgeActive={isForgeActive}
      elapsedLabel={elapsedLabel}
      {...(actionHint === undefined ? {} : { actionHint })}
    />
  );
  if (onClick !== undefined) {
    return (
      <button
        type="button"
        {...sharedAttrs}
        aria-label={ariaLabel ?? `${displayMessage}${actionHint ? `，${actionHint}` : ""}`}
        className="sd-glass-pill sd-glass-pill--interactive sd-prompt-status-pill sd-focus-ring pointer-events-auto"
        onClick={onClick}
      >
        {inner}
      </button>
    );
  }
  return (
    <output
      aria-live="polite"
      {...sharedAttrs}
      className="sd-glass-pill sd-prompt-status-pill pointer-events-auto"
    >
      {inner}
    </output>
  );
}
