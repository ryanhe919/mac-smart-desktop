// 派生 Smart Prompt Bar 的繁忙态、错误文案、聚焦键与重试资格等纯展示状态。
import type { PlannerStatusPayload } from "@bridge/types";
import { resolveAssistantStatusPayload } from "./PromptStatusPill";
import type { SmartPromptBarProps } from "./SmartPromptBar";
import { PROMPT_BAR_CONSTANTS } from "./constants";

/** 记录最近一次提交的指令、目标组件编号与草稿清理策略，供错误重试按钮复用。 */
export interface LastPromptAttempt {
  prompt: string;
  targetWidgetId: string | null;
  clearDraftOnSuccess: boolean;
}

/** 汇总输入条与上方悬浮槽位所需的派生展示状态集合。 */
export interface PromptBarViewState {
  isBusy: boolean;
  showThreadPanel: boolean;
  collapsedStatusPayload: PlannerStatusPayload;
  activeError: string | null;
  currentTargetId: string | null;
  focusKey: string | null;
  canRetry: boolean;
}

/** 将规划器错误态载荷格式化为用户可读提示，缺失 Rust 工具链时补全 rustup 安装指引。 */
export function resolvePlannerErrorMessage(plannerStatus: PlannerStatusPayload): string | null {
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
export function resolvePromptBarViewState(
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
