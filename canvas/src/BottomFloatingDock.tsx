// 渲染视口底部居中悬浮的自动锁定轻提示、Smart Prompt Bar 退场托管与浏览器 Mock 预览条。
import type { StateSnapshot, WidgetInstance } from "@bridge/types";
import { GlassPill } from "@design-system/GlassPill";
import { SmartPromptBar } from "@features/prompt-bar/SmartPromptBar";
import { deriveContextualSuggestions } from "@features/prompt-bar/contextualSuggestions";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import { useAnimatedPresence, useAnimatedSnapshot } from "@layout/useAnimatedPresence";
import type { DesktopStateHandle } from "@store/useDesktopState";
import { useMemo } from "react";
import { MockPreviewBar } from "./MockPreviewBar";
import { CANVAS_CONSTANTS } from "./constants";

/** 底部悬浮浮层组合容器属性定义。 */
export interface BottomFloatingDockProps {
  snapshot: StateSnapshot;
  state: DesktopStateHandle;
  hideMockBar: boolean;
  toastMessage: string | null;
  tweakTargetWidget: WidgetInstance | null;
  onToggleDrawer: () => void;
  onDismissHUD: () => void;
  onSyncHitRegions: () => void;
}

/** 渲染带对称淡出退场动效的底部自动锁定轻提示胶囊。 */
function FloatingToastOverlay({
  toastMessage,
  reducedMotion,
  onSyncHitRegions,
}: {
  toastMessage: string | null;
  reducedMotion: boolean;
  onSyncHitRegions: () => void;
}) {
  const { snapshot, isExiting } = useAnimatedSnapshot(
    toastMessage,
    LAYOUT_CONSTANTS.OVERLAY_EXIT_TOAST_MS,
    reducedMotion,
    onSyncHitRegions,
  );
  if (snapshot === null) {
    return null;
  }
  return (
    <GlassPill
      size="md"
      hitRegion={false}
      ariaHidden={isExiting}
      {...(isExiting ? { overlayExiting: LAYOUT_CONSTANTS.OVERLAY_EXIT_KIND_TOAST } : {})}
      className={
        isExiting
          ? "sd-floating-toast sd-floating-toast--exiting pointer-events-none"
          : "sd-floating-toast"
      }
    >
      <span className="text-[12px] leading-[16px] font-medium sd-text-primary">{snapshot}</span>
    </GlassPill>
  );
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
    <SmartPromptBar
      isHudMode={isHudMode}
      isExiting={isExiting}
      reducedMotion={snapshot.theme.reducedMotion}
      targetWidget={props.tweakTargetWidget}
      plannerStatus={snapshot.plannerStatus}
      isSubmitting={state.isSubmittingPrompt}
      errorMessage={state.promptErrorMessage}
      archivedCount={snapshot.archivedWidgets.length}
      isDrawerOpen={state.isDrawerOpen}
      suggestions={contextualSuggestions}
      assistantMessages={state.assistantMessages}
      liveToolProgress={state.liveToolProgress}
      liveThinkingMessage={state.liveThinkingMessage}
      isAssistantBusy={state.isAssistantBusy}
      isAssistantExpanded={state.isAssistantExpanded}
      assistantErrorMessage={state.assistantErrorMessage}
      onSendAssistantMessage={state.sendAssistantMessage}
      onConfirmLocked={state.confirmPendingLocked}
      onKeepLocked={state.keepPendingLocked}
      onUndoTurn={state.undoAssistantTurn}
      onResetSession={state.resetAssistantSession}
      onSetAssistantExpanded={state.setAssistantExpanded}
      onClearTarget={state.closePromptTweak}
      onToggleDrawer={props.onToggleDrawer}
      onDismissHUD={props.onDismissHUD}
      onSyncHitRegions={props.onSyncHitRegions}
    />
  );
}

/** 渲染视口底部居中悬浮的自动锁定轻提示、Smart Prompt Bar 与浏览器 Mock 预览条。 */
export function BottomFloatingDock(props: BottomFloatingDockProps) {
  const { snapshot, state, hideMockBar, toastMessage, tweakTargetWidget, onSyncHitRegions } = props;
  const isHudMode = snapshot.windowMode === "hud";
  const showPromptBar = isHudMode || tweakTargetWidget !== null;
  const reducedMotion = snapshot.theme.reducedMotion;
  const promptPresence = useAnimatedPresence(
    showPromptBar,
    LAYOUT_CONSTANTS.OVERLAY_EXIT_HUD_MS,
    reducedMotion,
    onSyncHitRegions,
  );

  return (
    <div
      className="pointer-events-none fixed inset-x-0 z-30 flex flex-col items-center px-6"
      style={{
        bottom: `${CANVAS_CONSTANTS.PREVIEW_BOTTOM_OFFSET_PX}px`,
        gap: `${CANVAS_CONSTANTS.PREVIEW_STACK_GAP_PX}px`,
      }}
    >
      <FloatingToastOverlay
        toastMessage={toastMessage}
        reducedMotion={reducedMotion}
        onSyncHitRegions={onSyncHitRegions}
      />
      {promptPresence.isMounted ? (
        <PromptBarDockSlot
          props={props}
          isHudMode={isHudMode}
          isExiting={promptPresence.isExiting}
        />
      ) : null}
      {!hideMockBar && state.mockControls !== undefined ? (
        <MockPreviewBar
          theme={snapshot.theme}
          windowMode={snapshot.windowMode}
          controls={state.mockControls}
        />
      ) : null}
    </div>
  );
}
