// 渲染编辑模式完成胶囊、右键上下文菜单、HUD 控制胶囊与轻提示悬浮覆盖层。
import type {
  GridRect,
  PlannerStatusPayload,
  SafeAction,
  SizeHint,
  StateSnapshot,
  WidgetInstance,
} from "@bridge/types";
import { GlassPill } from "@design-system/GlassPill";
import { ArchiveIcon, CheckIcon, CloseIcon, SparklesIcon } from "@design-system/Icons";
import { WidgetContextMenu } from "@features/context-menu/WidgetContextMenu";
import {
  PromptStatusPill,
  resolveAssistantStatusPayload,
  usePromptStatusVisible,
} from "@features/prompt-bar/PromptStatusPill";
import { SmartPromptBar } from "@features/prompt-bar/SmartPromptBar";
import { PROMPT_BAR_CONSTANTS } from "@features/prompt-bar/constants";
import { computeSizePresetGrid } from "@layout/gridGeometry";
import type { DesktopStateHandle } from "@store/useDesktopState";
import { resolveActiveSizeTier } from "@widgets/core/BaseWidgetTemplate";
import type { ContextMenuAnchor } from "@widgets/core/WidgetHost";
import { SIZE_PRESET_GRID, SUPPORTED_SIZES_ALL } from "@widgets/core/constants";
import { defaultWidgetRegistry } from "@widgets/schema/index";
import { MockPreviewBar } from "./MockPreviewBar";
import { CANVAS_CONSTANTS } from "./constants";

/** 当前打开的右键上下文菜单目标状态。 */
export interface OpenMenuState {
  widgetId: string;
  anchor: ContextMenuAnchor;
}

/** 右键菜单容器所需回调与状态属性集合。 */
export interface ActiveWidgetContextMenuProps {
  menuState: OpenMenuState;
  snapshot: StateSnapshot;
  isEditMode: boolean;
  onSetEditMode: (editing: boolean) => void;
  onToggleLock: (widgetId: string) => void;
  onCommitPlacement: (widgetId: string, grid: GridRect, locked: boolean) => void;
  onTweakPrompt: (widgetId: string) => void;
  onArchiveWidget: (widgetId: string) => void;
  onOpenDrawer: () => void;
  onInvokeAction: (widgetId: string, action: SafeAction) => Promise<void>;
  onUpdateState: (widgetId: string, statePatch: Record<string, unknown>) => Promise<void>;
  onRefreshSignals: () => Promise<void>;
  onClose: () => void;
}

/** 桌面常态轻量 AI 审校与后台助手状态浮标属性契约。 */
export interface DesktopPlannerStatusOverlayProps {
  isActive: boolean;
  plannerStatus: PlannerStatusPayload;
  isSubmittingPrompt: boolean;
  promptErrorMessage: string | null;
  state: DesktopStateHandle;
  onDismissError: () => void;
}

/** 解析桌面常态下需展示的规划器、助手或 RPC 错误文案，无报错时返回空值。 */
function resolveDesktopPromptError(
  plannerStatus: PlannerStatusPayload,
  promptErrorMessage: string | null,
  assistantErrorMessage: string | null,
): string | null {
  if (assistantErrorMessage !== null) {
    return assistantErrorMessage;
  }
  if (promptErrorMessage !== null) {
    return promptErrorMessage;
  }
  if (plannerStatus.state === "error") {
    return plannerStatus.message ?? PROMPT_BAR_CONSTANTS.STATUS_ERROR_FALLBACK;
  }
  return null;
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
      data-hit-region="true"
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

/** 渲染桌面常态下仅在 AI 审校或助手进行中、评分就绪或报错时浮现的顶部居中轻量状态浮标。 */
export function DesktopPlannerStatusOverlay({
  isActive,
  plannerStatus,
  isSubmittingPrompt,
  promptErrorMessage,
  state,
  onDismissError,
}: DesktopPlannerStatusOverlayProps) {
  const effectiveStatus = resolveAssistantStatusPayload(
    plannerStatus,
    state.isAssistantBusy,
    state.liveToolProgress,
    state.liveThinkingMessage,
  );
  const effectiveSubmitting = isSubmittingPrompt || state.isAssistantBusy;
  const isStatusVisible = usePromptStatusVisible(effectiveStatus, effectiveSubmitting);
  const activeError = resolveDesktopPromptError(
    plannerStatus,
    promptErrorMessage,
    state.assistantErrorMessage,
  );
  if (!isActive || (!isStatusVisible && activeError === null)) {
    return null;
  }
  return (
    <div
      className="pointer-events-none fixed inset-x-0 z-30 flex flex-col items-center px-6"
      style={{ top: `${CANVAS_CONSTANTS.DESKTOP_STATUS_TOP_OFFSET_PX}px` }}
    >
      {isStatusVisible ? (
        <PromptStatusPill plannerStatus={effectiveStatus} isSubmitting={effectiveSubmitting} />
      ) : activeError !== null ? (
        <DesktopPromptErrorPill errorText={activeError} onDismiss={onDismissError} />
      ) : null}
    </div>
  );
}

/** 渲染桌面编辑模式顶部居中 AI 美化布局、完成与抽屉胶囊、审校反馈及透明退出背板。 */
export function EditModeOverlay({
  archivedCount,
  isDrawerOpen,
  plannerStatus,
  isSubmittingPrompt,
  onBeautifyLayout,
  onToggleDrawer,
  onExit,
}: {
  archivedCount: number;
  isDrawerOpen: boolean;
  plannerStatus: PlannerStatusPayload;
  isSubmittingPrompt: boolean;
  onBeautifyLayout: () => void;
  onToggleDrawer: () => void;
  onExit: () => void;
}) {
  const isBeautifyBusy =
    isSubmittingPrompt ||
    plannerStatus.state === "thinking" ||
    plannerStatus.state === "generating";

  return (
    <>
      <button
        type="button"
        aria-label={CANVAS_CONSTANTS.EDIT_EXIT_BACKDROP_ARIA}
        data-hit-region="true"
        data-hit-id={CANVAS_CONSTANTS.EDIT_SCRIM_HIT_ID}
        data-corner-radius={String(CANVAS_CONSTANTS.ZERO_CORNER_RADIUS_PX)}
        data-glass-style="none"
        className="fixed inset-0 z-10 cursor-default border-0 bg-transparent p-0"
        onClick={onExit}
      />
      <div
        className="pointer-events-none fixed inset-x-0 z-30 flex flex-col items-center gap-2.5"
        style={{ top: `${CANVAS_CONSTANTS.EDIT_DONE_TOP_OFFSET_PX}px` }}
      >
        <div className="flex items-center justify-center gap-2">
          <GlassPill
            size="md"
            hitRegion={true}
            hitId={CANVAS_CONSTANTS.EDIT_BEAUTIFY_HIT_ID}
            cornerRadius={CANVAS_CONSTANTS.PILL_CORNER_RADIUS_PX}
            glassStyle="regular"
            disabled={isBeautifyBusy}
            ariaLabel={CANVAS_CONSTANTS.EDIT_BEAUTIFY_ARIA_LABEL}
            className="sd-edit-beautify-pill pointer-events-auto text-[13px] leading-[18px] font-medium"
            onClick={onBeautifyLayout}
          >
            <SparklesIcon size={13} className="sd-edit-beautify-icon shrink-0" />
            <span>
              {isBeautifyBusy
                ? CANVAS_CONSTANTS.EDIT_BEAUTIFY_BUSY_LABEL
                : CANVAS_CONSTANTS.EDIT_BEAUTIFY_LABEL}
            </span>
          </GlassPill>
          <GlassPill
            size="md"
            hitRegion={true}
            hitId={CANVAS_CONSTANTS.EDIT_DONE_HIT_ID}
            cornerRadius={CANVAS_CONSTANTS.PILL_CORNER_RADIUS_PX}
            glassStyle="regular"
            ariaLabel={CANVAS_CONSTANTS.EDIT_DONE_ARIA_LABEL}
            className="sd-edit-done-pill sd-edit-done-pill--primary pointer-events-auto text-[13px] leading-[18px] font-semibold"
            onClick={onExit}
          >
            <CheckIcon size={13} className="sd-edit-done-icon shrink-0" />
            <span>{CANVAS_CONSTANTS.EDIT_DONE_LABEL}</span>
          </GlassPill>
          <GlassPill
            size="md"
            tone={isDrawerOpen ? "accent" : "default"}
            hitRegion={true}
            hitId={CANVAS_CONSTANTS.EDIT_DRAWER_HIT_ID}
            cornerRadius={CANVAS_CONSTANTS.PILL_CORNER_RADIUS_PX}
            glassStyle="regular"
            ariaLabel={CANVAS_CONSTANTS.EDIT_DRAWER_ARIA_LABEL}
            ariaPressed={isDrawerOpen}
            className="sd-edit-drawer-pill pointer-events-auto text-[13px] leading-[18px] font-medium"
            onClick={onToggleDrawer}
          >
            <ArchiveIcon size={13} />
            <span>{CANVAS_CONSTANTS.EDIT_DRAWER_LABEL}</span>
            <span className="sd-mono-tabular text-[11px] opacity-80">({archivedCount})</span>
          </GlassPill>
        </div>
        <PromptStatusPill plannerStatus={plannerStatus} isSubmitting={isSubmittingPrompt} />
      </div>
    </>
  );
}

/** 渲染针对指定小组件解析好模板菜单项与尺寸回调的右键上下文菜单。 */
export function ActiveWidgetContextMenu(props: ActiveWidgetContextMenuProps) {
  const { menuState, snapshot, isEditMode } = props;
  const widget: WidgetInstance | undefined = snapshot.widgets.find(
    (item) => item.id === menuState.widgetId,
  );
  if (widget === undefined) {
    return null;
  }
  const template =
    widget.renderMode === "schema"
      ? defaultWidgetRegistry.resolve(widget.spec.template)
      : undefined;
  const { targetItemId } = menuState.anchor;
  const extraItems =
    template === undefined
      ? []
      : template.getExtraMenuItems({
          widget,
          signals: snapshot.signals,
          ...(targetItemId === undefined ? {} : { targetItemId }),
          invokeAction: (action) => props.onInvokeAction(widget.id, action),
          updateState: (statePatch) => props.onUpdateState(widget.id, statePatch),
          refreshSignals: props.onRefreshSignals,
        });

  const handleSelectSize = (size: SizeHint): void => {
    const others = snapshot.widgets.filter((item) => item.id !== widget.id);
    const nextGrid = computeSizePresetGrid(widget, SIZE_PRESET_GRID[size], snapshot.grid, others);
    props.onCommitPlacement(widget.id, nextGrid, true);
  };

  return (
    <WidgetContextMenu
      widget={widget}
      anchor={menuState.anchor}
      isEditing={isEditMode}
      activeSize={resolveActiveSizeTier(widget)}
      supportedSizes={template?.supportedSizes ?? SUPPORTED_SIZES_ALL}
      extraItems={extraItems}
      archivedCount={snapshot.archivedWidgets.length}
      onToggleEditMode={() => props.onSetEditMode(!isEditMode)}
      onToggleLock={() => props.onToggleLock(widget.id)}
      onSelectSize={handleSelectSize}
      onTweakPrompt={() => props.onTweakPrompt(widget.id)}
      onArchive={() => props.onArchiveWidget(widget.id)}
      onOpenDrawer={props.onOpenDrawer}
      onClose={props.onClose}
    />
  );
}

/** 渲染视口底部居中悬浮的自动锁定轻提示、Smart Prompt Bar 与浏览器 Mock 预览条。 */
export function BottomFloatingDock({
  snapshot,
  state,
  hideMockBar,
  toastMessage,
  tweakTargetWidget,
  onToggleDrawer,
  onDismissHUD,
}: {
  snapshot: StateSnapshot;
  state: DesktopStateHandle;
  hideMockBar: boolean;
  toastMessage: string | null;
  tweakTargetWidget: WidgetInstance | null;
  onToggleDrawer: () => void;
  onDismissHUD: () => void;
}) {
  const isHudMode = snapshot.windowMode === "hud";
  const showPromptBar = isHudMode || tweakTargetWidget !== null;
  return (
    <div
      className="pointer-events-none fixed inset-x-0 z-30 flex flex-col items-center px-6"
      style={{
        bottom: `${CANVAS_CONSTANTS.PREVIEW_BOTTOM_OFFSET_PX}px`,
        gap: `${CANVAS_CONSTANTS.PREVIEW_STACK_GAP_PX}px`,
      }}
    >
      {toastMessage !== null ? (
        <GlassPill size="md" className="sd-floating-toast">
          <span className="text-[12px] leading-[16px] font-medium sd-text-primary">
            {toastMessage}
          </span>
        </GlassPill>
      ) : null}
      {showPromptBar ? (
        <SmartPromptBar
          isHudMode={isHudMode}
          reducedMotion={snapshot.theme.reducedMotion}
          targetWidget={tweakTargetWidget}
          plannerStatus={snapshot.plannerStatus}
          isSubmitting={state.isSubmittingPrompt}
          errorMessage={state.promptErrorMessage}
          archivedCount={snapshot.archivedWidgets.length}
          isDrawerOpen={state.isDrawerOpen}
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
          onToggleDrawer={onToggleDrawer}
          onDismissHUD={onDismissHUD}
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
