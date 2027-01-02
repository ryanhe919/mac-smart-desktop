// 渲染视口底部居中悬浮的自动锁定轻提示、Smart Prompt Bar 退场托管与浏览器 Mock 预览条。
import type { StateSnapshot, WidgetInstance } from "@bridge/types";
import { GlassPill } from "@design-system/GlassPill";
import { ArchiveIcon, SparklesIcon } from "@design-system/Icons";
import { type PromptPrefillDraft, SmartPromptBar } from "@features/prompt-bar/SmartPromptBar";
import { deriveContextualSuggestions } from "@features/prompt-bar/contextualSuggestions";
import { STYLE_STUDIO_CONSTANTS } from "@features/style-studio/constants";
import { OverlayHitShell } from "@layout/OverlayHitShell";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import { useAnimatedPresence, useAnimatedSnapshot } from "@layout/useAnimatedPresence";
import type { DesktopStateHandle } from "@store/useDesktopState";
import { useMemo } from "react";
import { MockPreviewBar } from "./MockPreviewBar";
import { CANVAS_CONSTANTS } from "./constants";
import type { FloatingToastPayload } from "./useCanvasLifecycle";

/** 底部悬浮浮层组合容器属性定义。 */
export interface BottomFloatingDockProps {
  snapshot: StateSnapshot;
  state: DesktopStateHandle;
  hideMockBar: boolean;
  isOverlayBlockingPrompt?: boolean;
  toastPayload: FloatingToastPayload | null;
  tweakTargetWidget: WidgetInstance | null;
  prefillDraft?: PromptPrefillDraft | null;
  onConsumePrefillDraft?: () => void;
  onDismissToast: () => void;
  onToggleDrawer: () => void;
  onDismissHUD: () => void;
  onSyncHitRegions: () => void;
}

/** 渲染零活跃组件桌面常态下的轻量化液态玻璃恢复入口胶囊。 */
function EmptyDesktopRecoveryPill({
  archivedCount,
  onOpenDrawer,
  onEnterHUD,
}: {
  archivedCount: number;
  onOpenDrawer: () => void;
  onEnterHUD: () => void;
}) {
  const hasArchived = archivedCount > 0;
  const label = hasArchived
    ? `${CANVAS_CONSTANTS.EMPTY_DESKTOP_OPEN_DRAWER_PREFIX}${archivedCount}${CANVAS_CONSTANTS.EMPTY_DESKTOP_OPEN_DRAWER_SUFFIX}`
    : CANVAS_CONSTANTS.EMPTY_DESKTOP_OPEN_ASSISTANT_LABEL;
  return (
    <GlassPill
      size="md"
      tone="default"
      hitRegion={true}
      hitId={CANVAS_CONSTANTS.EMPTY_DESKTOP_PILL_HIT_ID}
      cornerRadius={CANVAS_CONSTANTS.PILL_CORNER_RADIUS_PX}
      glassStyle="regular"
      ariaLabel={label}
      className="sd-empty-desktop-pill pointer-events-auto relative z-30 min-h-[34px] px-3.5 text-[12.5px] leading-[17px]"
      onClick={hasArchived ? onOpenDrawer : onEnterHUD}
    >
      {hasArchived ? (
        <ArchiveIcon size={13} className="shrink-0 text-[var(--sd-accent)]" />
      ) : (
        <SparklesIcon size={13} className="shrink-0 text-[var(--sd-accent)]" />
      )}
      <span className="sd-tabular">{label}</span>
    </GlassPill>
  );
}

/** 渲染轻提示胶囊内部的文案与可选内联撤销按钮。 */
function FloatingToastPillBody({
  snapshot,
  isExiting,
  hasAction,
  onDismissToast,
}: {
  snapshot: FloatingToastPayload;
  isExiting: boolean;
  hasAction: boolean;
  onDismissToast: () => void;
}) {
  const pillClass = isExiting
    ? "sd-floating-toast sd-floating-toast--exiting pointer-events-none"
    : hasAction
      ? "sd-floating-toast pointer-events-auto"
      : "sd-floating-toast";
  const action = snapshot.action;
  return (
    <GlassPill size="md" hitRegion={false} ariaHidden={isExiting} className={pillClass}>
      <span className="text-[12px] leading-[16px] font-medium sd-text-primary">
        {snapshot.message}
      </span>
      {hasAction && action !== undefined ? (
        <button
          type="button"
          className="sd-undo-toast-btn sd-focus-ring"
          onClick={() => {
            action.onAction();
            onDismissToast();
          }}
        >
          {action.label}
        </button>
      ) : null}
    </GlassPill>
  );
}

/** 渲染带无变换热区外框、对称淡出动效与可选内联撤销按钮的底部轻提示胶囊。 */
function FloatingToastOverlay({
  toastPayload,
  reducedMotion,
  onDismissToast,
  onSyncHitRegions,
}: {
  toastPayload: FloatingToastPayload | null;
  reducedMotion: boolean;
  onDismissToast: () => void;
  onSyncHitRegions: () => void;
}) {
  const { snapshot, isExiting } = useAnimatedSnapshot(
    toastPayload,
    LAYOUT_CONSTANTS.OVERLAY_EXIT_TOAST_MS,
    reducedMotion,
    onSyncHitRegions,
  );
  if (snapshot === null) {
    return null;
  }
  const hasAction = snapshot.action !== undefined && !isExiting;
  return (
    <OverlayHitShell
      active={hasAction}
      hitId={STYLE_STUDIO_CONSTANTS.UNDO_TOAST_HIT_ID}
      cornerRadius={CANVAS_CONSTANTS.PILL_CORNER_RADIUS_PX}
      glassStyle="regular"
      ariaHidden={isExiting}
      {...(isExiting ? { overlayExiting: LAYOUT_CONSTANTS.OVERLAY_EXIT_KIND_TOAST } : {})}
      className="pointer-events-none relative z-[60] inline-flex"
    >
      <FloatingToastPillBody
        snapshot={snapshot}
        isExiting={isExiting}
        hasAction={hasAction}
        onDismissToast={onDismissToast}
      />
    </OverlayHitShell>
  );
}

/** 拼装传入 SmartPromptBar 的对话会话状态与交互动作属性映射。 */
function buildPromptBarAssistantProps(state: DesktopStateHandle) {
  return {
    assistantMessages: state.assistantMessages,
    liveToolProgress: state.liveToolProgress,
    liveSteps: state.liveSteps,
    liveThinkingMessage: state.liveThinkingMessage,
    isAssistantBusy: state.isAssistantBusy,
    isAssistantExpanded: state.isAssistantExpanded,
    assistantErrorMessage: state.assistantErrorMessage,
    onSendAssistantMessage: state.sendAssistantMessage,
    onConfirmLocked: state.confirmPendingLocked,
    onKeepLocked: state.keepPendingLocked,
    onUndoTurn: state.undoAssistantTurn,
    onResetSession: state.resetAssistantSession,
    onSetAssistantExpanded: state.setAssistantExpanded,
  };
}

/** 渲染托管 SmartPromptBar 对称退场状态的底部输入条子视图。 */
function PromptBarDockSlot({
  props,
  isHudMode,
  isExiting,
}: {
  props: BottomFloatingDockProps;
  isHudMode: boolean;
  isExiting: boolean;
}) {
  const { snapshot, state } = props;
  const contextualSuggestions = useMemo(() => deriveContextualSuggestions(snapshot), [snapshot]);
  return (
    <div className="pointer-events-none relative z-30 flex w-full justify-center">
      <SmartPromptBar
        isHudMode={isHudMode}
        isExiting={isExiting}
        isBlockedByOverlay={props.isOverlayBlockingPrompt === true}
        reducedMotion={snapshot.theme.reducedMotion}
        targetWidget={props.tweakTargetWidget}
        {...(props.prefillDraft === undefined ? {} : { prefillDraft: props.prefillDraft })}
        plannerStatus={snapshot.plannerStatus}
        isSubmitting={state.isSubmittingPrompt}
        errorMessage={state.promptErrorMessage}
        archivedCount={snapshot.archivedWidgets.length}
        isDrawerOpen={state.isDrawerOpen}
        suggestions={contextualSuggestions}
        {...buildPromptBarAssistantProps(state)}
        onClearTarget={state.closePromptTweak}
        onDismissError={state.clearPromptError}
        {...(props.onConsumePrefillDraft === undefined
          ? {}
          : { onConsumePrefillDraft: props.onConsumePrefillDraft })}
        onToggleDrawer={props.onToggleDrawer}
        onDismissHUD={props.onDismissHUD}
        onSyncHitRegions={props.onSyncHitRegions}
      />
    </div>
  );
}

/** 渲染视口底部居中悬浮的自动锁定轻提示、Smart Prompt Bar 与浏览器 Mock 预览条。 */
export function BottomFloatingDock(props: BottomFloatingDockProps) {
  const { snapshot, state, hideMockBar, toastPayload, tweakTargetWidget, onSyncHitRegions } = props;
  const isHudMode = snapshot.windowMode === "hud";
  const reducedMotion = snapshot.theme.reducedMotion;
  const promptPresence = useAnimatedPresence(
    isHudMode || tweakTargetWidget !== null,
    LAYOUT_CONSTANTS.OVERLAY_EXIT_HUD_MS,
    reducedMotion,
    onSyncHitRegions,
  );
  const showEmptyRecovery =
    snapshot.widgets.length === 0 &&
    !isHudMode &&
    !state.isEditMode &&
    !state.isDrawerOpen &&
    tweakTargetWidget === null;
  const dockStyle = {
    bottom: `${CANVAS_CONSTANTS.PREVIEW_BOTTOM_OFFSET_PX}px`,
    gap: `${CANVAS_CONSTANTS.PREVIEW_STACK_GAP_PX}px`,
  };
  return (
    <div
      className="pointer-events-none absolute inset-x-0 flex flex-col items-center px-6"
      style={dockStyle}
    >
      <FloatingToastOverlay
        toastPayload={toastPayload}
        reducedMotion={reducedMotion}
        onDismissToast={props.onDismissToast}
        onSyncHitRegions={onSyncHitRegions}
      />
      {showEmptyRecovery ? (
        <EmptyDesktopRecoveryPill
          archivedCount={snapshot.archivedWidgets.length}
          onOpenDrawer={props.onToggleDrawer}
          onEnterHUD={() => void state.enterHUD()}
        />
      ) : null}
      {promptPresence.isMounted ? (
        <PromptBarDockSlot
          props={props}
          isHudMode={isHudMode}
          isExiting={promptPresence.isExiting}
        />
      ) : null}
      {!hideMockBar && state.mockControls !== undefined ? (
        <div className="pointer-events-none relative z-30 inline-flex">
          <MockPreviewBar
            theme={snapshot.theme}
            windowMode={snapshot.windowMode}
            controls={state.mockControls}
          />
        </div>
      ) : null}
    </div>
  );
}
