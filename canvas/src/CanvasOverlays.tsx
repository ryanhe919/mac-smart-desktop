// 渲染 HUD 背景背板、桌面审校状态浮标与右键上下文菜单悬浮覆盖层聚合导出。
import type { PlannerStatusPayload } from "@bridge/types";
import { CloseIcon, LockIcon } from "@design-system/Icons";
import {
  PromptStatusPill,
  resolveAssistantStatusPayload,
  usePromptStatusVisible,
} from "@features/prompt-bar/PromptStatusPill";
import { PROMPT_BAR_CONSTANTS } from "@features/prompt-bar/constants";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import { useAnimatedPresence } from "@layout/useAnimatedPresence";
import { resolvePlannerStatusError } from "@store/storeHelpers";
import type { DesktopStateHandle } from "@store/useDesktopState";
import { useState } from "react";
import { CANVAS_CONSTANTS } from "./constants";

export {
  ActiveWidgetContextMenu,
  type ActiveWidgetContextMenuProps,
  type OpenMenuState,
} from "./ActiveWidgetContextMenu";
export { BottomFloatingDock } from "./BottomFloatingDock";
export { EditModeOverlay, type EditModeOverlayProps } from "./EditModeOverlay";

/** 桌面常态轻量 AI 审校与后台助手状态浮标属性契约。 */
export interface DesktopPlannerStatusOverlayProps {
  isActive: boolean;
  plannerStatus: PlannerStatusPayload;
  isSubmittingPrompt: boolean;
  promptErrorMessage: string | null;
  state: DesktopStateHandle;
  onDismissError: () => void;
}

/** 桌面顶部单行状态浮标内容分发属性契约。 */
interface DesktopStatusPillBodyProps {
  effectiveStatus: PlannerStatusPayload;
  effectiveSubmitting: boolean;
  isStatusVisible: boolean;
  showBusyStatus: boolean;
  pendingConfirmId: string | null;
  activeError: string | null;
  reducedMotion: boolean;
  statusClickProps: { onClick?: () => void; actionHint?: string };
  onOpenAssistant: () => void;
  onDismissConfirm: (id: string) => void;
  onDismissError: () => void;
}

/** 渲染 HUD 全屏轻虚化背板并在退出 HUD 时平滑淡出且即时释放交互热区。 */
export function HudBackdropOverlay({
  isHudMode,
  reducedMotion,
  onDismissHUD,
  onSyncHitRegions,
}: {
  isHudMode: boolean;
  reducedMotion: boolean;
  onDismissHUD: () => void;
  onSyncHitRegions: () => void;
}) {
  const { isMounted, isExiting } = useAnimatedPresence(
    isHudMode,
    LAYOUT_CONSTANTS.OVERLAY_EXIT_HUD_MS,
    reducedMotion,
    onSyncHitRegions,
  );
  if (!isMounted) {
    return null;
  }
  if (isExiting) {
    return (
      <div
        aria-hidden="true"
        data-overlay-exiting={LAYOUT_CONSTANTS.OVERLAY_EXIT_KIND_HUD_BACKDROP}
        className="sd-hud-backdrop sd-hud-backdrop--exiting pointer-events-none fixed inset-0 z-10"
      />
    );
  }
  return (
    <button
      type="button"
      aria-label={CANVAS_CONSTANTS.HUD_BACKDROP_ARIA_LABEL}
      className="sd-hud-backdrop fixed inset-0 z-10 cursor-default border-0 p-0"
      onClick={onDismissHUD}
    />
  );
}

/** 解析桌面常态下需展示的规划器、助手或 RPC 错误文案，缺失 Rust 工具链时提示安装 rustup。 */
function resolveDesktopPromptError(
  plannerStatus: PlannerStatusPayload,
  promptErrorMessage: string | null,
  assistantErrorMessage: string | null,
): string | null {
  return (
    assistantErrorMessage ??
    promptErrorMessage ??
    resolvePlannerStatusError(plannerStatus, PROMPT_BAR_CONSTANTS.STATUS_ERROR_FALLBACK)
  );
}

/** 渲染桌面常态下 AI 规划失败或超时时的顶部居中轻量错误浮标。 */
function DesktopPromptErrorPill({
  errorText,
  onDismiss,
}: {
  errorText: string;
  onDismiss: () => void;
}) {
  return (
    <div
      role="alert"
      data-hit-region={LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE}
      data-hit-untransformed={LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE}
      data-hit-id={PROMPT_BAR_CONSTANTS.ERROR_HIT_REGION_ID}
      data-corner-radius={String(CANVAS_CONSTANTS.PILL_CORNER_RADIUS_PX)}
      data-glass-style={PROMPT_BAR_CONSTANTS.GLASS_STYLE}
      className="sd-glass-pill sd-prompt-status-pill pointer-events-auto"
    >
      <span className="sd-review-dot sd-review-dot--error shrink-0" aria-hidden="true" />
      <span
        className="sd-truncate text-[12px] leading-[16px] font-medium sd-text-primary"
        title={errorText}
      >
        {errorText}
      </span>
      <button
        type="button"
        aria-label={CANVAS_CONSTANTS.DESKTOP_ERROR_DISMISS_ARIA}
        className="sd-prompt-tweak-clear sd-prompt-status-dismiss sd-focus-ring shrink-0"
        onClick={onDismiss}
      >
        <CloseIcon size={10} />
      </button>
    </div>
  );
}

/** 渲染桌面常态下 AI 完成并等待用户确认锁定组件操作时的可点击琥珀提醒胶囊。 */
function DesktopLockedConfirmPill({
  onOpenAssistant,
  onDismiss,
}: {
  onOpenAssistant: () => void;
  onDismiss: () => void;
}) {
  return (
    <div
      data-pending-locked-reminder="true"
      data-hit-region={LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE}
      data-hit-untransformed={LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE}
      data-hit-id={CANVAS_CONSTANTS.DESKTOP_STATUS_HIT_ID}
      data-corner-radius={String(CANVAS_CONSTANTS.PILL_CORNER_RADIUS_PX)}
      data-glass-style={PROMPT_BAR_CONSTANTS.GLASS_STYLE}
      className="sd-glass-pill sd-prompt-status-pill sd-desktop-confirm-pill pointer-events-auto"
    >
      <button
        type="button"
        className="sd-desktop-confirm-trigger sd-focus-ring"
        onClick={onOpenAssistant}
      >
        <span className="sd-expand-pending-dot" aria-hidden="true" />
        <LockIcon locked={true} size={11} className="shrink-0" />
        <span className="sd-truncate text-[12px] leading-[16px] font-medium">
          {CANVAS_CONSTANTS.DESKTOP_LOCKED_CONFIRM_LABEL}
        </span>
      </button>
      <button
        type="button"
        aria-label={CANVAS_CONSTANTS.DESKTOP_LOCKED_CONFIRM_DISMISS_ARIA}
        className="sd-prompt-tweak-clear sd-prompt-status-dismiss sd-focus-ring shrink-0"
        onClick={onDismiss}
      >
        <CloseIcon size={10} />
      </button>
    </div>
  );
}

/** 查找当前对话流中最新一条尚未处理的涉锁二次确认消息。 */
function findPendingConfirmationMessage(state: DesktopStateHandle) {
  return state.assistantMessages.find(
    (msg) =>
      msg.confirmationResolution === "pending" &&
      msg.pendingConfirmation !== null &&
      msg.pendingConfirmation !== undefined,
  );
}

/** 按优先级分发桌面顶部单行状态浮标、涉锁待确认胶囊或轻量错误浮标。 */
function DesktopStatusPillBody(props: DesktopStatusPillBodyProps) {
  const { pendingConfirmId } = props;
  if (props.showBusyStatus) {
    return (
      <PromptStatusPill
        plannerStatus={props.effectiveStatus}
        isSubmitting={props.effectiveSubmitting}
        visible={true}
        reducedMotion={props.reducedMotion}
        {...props.statusClickProps}
      />
    );
  }
  if (pendingConfirmId !== null) {
    return (
      <DesktopLockedConfirmPill
        onOpenAssistant={props.onOpenAssistant}
        onDismiss={() => props.onDismissConfirm(pendingConfirmId)}
      />
    );
  }
  if (props.isStatusVisible) {
    return (
      <PromptStatusPill
        plannerStatus={props.effectiveStatus}
        isSubmitting={false}
        visible={true}
        reducedMotion={props.reducedMotion}
        {...props.statusClickProps}
      />
    );
  }
  return props.activeError !== null ? (
    <DesktopPromptErrorPill errorText={props.activeError} onDismiss={props.onDismissError} />
  ) : null;
}

/** 解析桌面状态浮标所需的可见性、点击直达配置与待确认消息标识。 */
function useDesktopStatusOverlayModel(
  props: DesktopPlannerStatusOverlayProps,
  dismissedConfirmId: string | null,
) {
  const { isActive, plannerStatus, isSubmittingPrompt, promptErrorMessage, state } = props;
  const effectiveStatus = resolveAssistantStatusPayload(
    plannerStatus,
    state.isAssistantBusy,
    state.liveToolProgress,
    state.liveThinkingMessage,
  );
  const effectiveSubmitting = isSubmittingPrompt || state.isAssistantBusy;
  const isStatusVisible = usePromptStatusVisible(effectiveStatus, effectiveSubmitting, isActive);
  const activeError = resolveDesktopPromptError(
    plannerStatus,
    promptErrorMessage,
    state.assistantErrorMessage,
  );
  const pendingConfirmMsg = findPendingConfirmationMessage(state);
  const pendingConfirmId =
    pendingConfirmMsg !== undefined && dismissedConfirmId !== pendingConfirmMsg.id
      ? pendingConfirmMsg.id
      : null;
  const showBusyStatus = effectiveSubmitting && isStatusVisible;
  const openAssistant = (): void => {
    void state.enterHUD({ expandAssistant: true });
  };
  const canOpenAssistant = state.isAssistantBusy || state.assistantMessages.length > 0;
  const statusClickProps = canOpenAssistant
    ? {
        onClick: openAssistant,
        actionHint: showBusyStatus
          ? CANVAS_CONSTANTS.DESKTOP_STATUS_ACTION_HINT
          : CANVAS_CONSTANTS.DESKTOP_STATUS_VIEW_HINT,
      }
    : {};
  return {
    visible: isActive && (isStatusVisible || pendingConfirmId !== null || activeError !== null),
    effectiveStatus,
    effectiveSubmitting,
    isStatusVisible,
    showBusyStatus,
    pendingConfirmId,
    activeError,
    statusClickProps,
    openAssistant,
  };
}

/** 渲染桌面常态下仅在 AI 审校、后台助手执行、涉锁待确认或报错时浮现的顶部可点击闭环浮标。 */
export function DesktopPlannerStatusOverlay(props: DesktopPlannerStatusOverlayProps) {
  const [dismissedConfirmId, setDismissedConfirmId] = useState<string | null>(null);
  const model = useDesktopStatusOverlayModel(props, dismissedConfirmId);
  if (!model.visible) {
    return null;
  }
  return (
    <div
      className="pointer-events-none fixed inset-x-0 z-30 flex flex-col items-center px-6"
      style={{ top: `${CANVAS_CONSTANTS.DESKTOP_STATUS_TOP_OFFSET_PX}px` }}
    >
      <DesktopStatusPillBody
        effectiveStatus={model.effectiveStatus}
        effectiveSubmitting={model.effectiveSubmitting}
        isStatusVisible={model.isStatusVisible}
        showBusyStatus={model.showBusyStatus}
        pendingConfirmId={model.pendingConfirmId}
        activeError={model.activeError}
        reducedMotion={props.state.snapshot?.theme.reducedMotion ?? false}
        statusClickProps={model.statusClickProps}
        onOpenAssistant={model.openAssistant}
        onDismissConfirm={setDismissedConfirmId}
        onDismissError={props.onDismissError}
      />
    </div>
  );
}
