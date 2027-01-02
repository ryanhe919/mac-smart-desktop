// 渲染 HUD 背景背板、桌面审校状态浮标与右键上下文菜单悬浮覆盖层。
import type {
  GridRect,
  PlannerStatusPayload,
  SafeAction,
  SizeHint,
  StateSnapshot,
  WidgetInstance,
} from "@bridge/types";
import { CloseIcon, LockIcon } from "@design-system/Icons";
import { WidgetContextMenu } from "@features/context-menu/WidgetContextMenu";
import {
  PromptStatusPill,
  resolveAssistantStatusPayload,
  usePromptStatusVisible,
} from "@features/prompt-bar/PromptStatusPill";
import { PROMPT_BAR_CONSTANTS } from "@features/prompt-bar/constants";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import { areGridRectsEqual, computeSizePresetGrid } from "@layout/gridGeometry";
import { useAnimatedPresence, useAnimatedSnapshot } from "@layout/useAnimatedPresence";
import type { DesktopStateHandle } from "@store/useDesktopState";
import { type WidgetMenuItem, resolveActiveSizeTier } from "@widgets/core/BaseWidgetTemplate";
import type { ContextMenuAnchor } from "@widgets/core/WidgetHost";
import { SIZE_PRESET_GRID, SUPPORTED_SIZES_ALL } from "@widgets/core/constants";
import { defaultWidgetRegistry } from "@widgets/schema/index";
import { useMemo, useState } from "react";
import { CANVAS_CONSTANTS } from "./constants";

export { BottomFloatingDock } from "./BottomFloatingDock";
export { EditModeOverlay, type EditModeOverlayProps } from "./EditModeOverlay";

/** 当前打开的右键上下文菜单目标状态。 */
export interface OpenMenuState {
  widgetId: string;
  anchor: ContextMenuAnchor;
}

/** 右键菜单容器所需回调与状态属性集合。 */
export interface ActiveWidgetContextMenuProps {
  menuState: OpenMenuState | null;
  snapshot: StateSnapshot;
  isEditMode: boolean;
  collapsedWidgetIds?: ReadonlySet<string>;
  onSetEditMode: (editing: boolean) => void;
  onToggleLock: (widgetId: string) => void;
  onToggleCollapse?: (widgetId: string) => void;
  onCommitPlacement: (widgetId: string, grid: GridRect, locked: boolean) => void;
  onOpenStyleStudio: (widgetId: string) => void;
  onOpenPluginInspector?: (widgetId: string) => void;
  onTweakPrompt: (widgetId: string) => void;
  onExportWidget?: (widgetId: string) => void;
  onArchiveWidget: (widgetId: string) => void;
  onOpenDrawer: () => void;
  onInvokeAction: (widgetId: string, action: SafeAction) => Promise<unknown>;
  onUpdateState: (widgetId: string, statePatch: Record<string, unknown>) => Promise<unknown>;
  onNotifyToast?: (message: string) => void;
  onRefreshSignals: () => Promise<void>;
  onSyncHitRegions: () => void;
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
  if (assistantErrorMessage !== null) {
    return assistantErrorMessage;
  }
  if (promptErrorMessage !== null) {
    return promptErrorMessage;
  }
  if (plannerStatus.state === "error") {
    if (plannerStatus.errorCode === PROMPT_BAR_CONSTANTS.RUST_TOOLCHAIN_MISSING_CODE) {
      const raw = plannerStatus.message ?? "";
      return raw.toLowerCase().includes(PROMPT_BAR_CONSTANTS.RUSTUP_KEYWORD)
        ? raw
        : PROMPT_BAR_CONSTANTS.RUST_TOOLCHAIN_MISSING_GUIDE;
    }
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

/** 渲染桌面常态下仅在 AI 审校、后台助手执行、涉锁待确认或报错时浮现的顶部可点击闭环浮标。 */
export function DesktopPlannerStatusOverlay({
  isActive,
  plannerStatus,
  isSubmittingPrompt,
  promptErrorMessage,
  state,
  onDismissError,
}: DesktopPlannerStatusOverlayProps) {
  const [dismissedConfirmId, setDismissedConfirmId] = useState<string | null>(null);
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
  const pendingConfirmMsg = findPendingConfirmationMessage(state);
  const showPendingConfirm =
    pendingConfirmMsg !== undefined && dismissedConfirmId !== pendingConfirmMsg.id;
  if (!isActive || (!isStatusVisible && !showPendingConfirm && activeError === null)) {
    return null;
  }
  const reducedMotion = state.snapshot?.theme.reducedMotion ?? false;
  const canOpenAssistant = state.isAssistantBusy || state.assistantMessages.length > 0;
  const openAssistant = (): void => {
    void state.enterHUD({ expandAssistant: true });
  };
  const showBusyStatus = effectiveSubmitting && isStatusVisible;
  const statusClickProps = canOpenAssistant
    ? {
        onClick: openAssistant,
        actionHint: showBusyStatus
          ? CANVAS_CONSTANTS.DESKTOP_STATUS_ACTION_HINT
          : CANVAS_CONSTANTS.DESKTOP_STATUS_VIEW_HINT,
      }
    : {};

  return (
    <div
      className="pointer-events-none fixed inset-x-0 z-30 flex flex-col items-center px-6"
      style={{ top: `${CANVAS_CONSTANTS.DESKTOP_STATUS_TOP_OFFSET_PX}px` }}
    >
      {showBusyStatus ? (
        <PromptStatusPill
          plannerStatus={effectiveStatus}
          isSubmitting={effectiveSubmitting}
          reducedMotion={reducedMotion}
          {...statusClickProps}
        />
      ) : showPendingConfirm && pendingConfirmMsg !== undefined ? (
        <DesktopLockedConfirmPill
          onOpenAssistant={openAssistant}
          onDismiss={() => setDismissedConfirmId(pendingConfirmMsg.id)}
        />
      ) : isStatusVisible ? (
        <PromptStatusPill
          plannerStatus={effectiveStatus}
          isSubmitting={false}
          reducedMotion={reducedMotion}
          {...statusClickProps}
        />
      ) : activeError !== null ? (
        <DesktopPromptErrorPill errorText={activeError} onDismiss={onDismissError} />
      ) : null}
    </div>
  );
}

/** 根据已解析小组件模板与行级右键目标标识组装专属业务菜单项列表。 */
function resolveContextMenuExtraItems(
  widget: WidgetInstance,
  activeMenuState: OpenMenuState,
  props: ActiveWidgetContextMenuProps,
): { supportedSizes: readonly SizeHint[]; extraItems: readonly WidgetMenuItem[] } {
  const template =
    widget.renderMode === "schema"
      ? defaultWidgetRegistry.resolve(widget.spec.template)
      : undefined;
  const { targetItemId } = activeMenuState.anchor;
  const extraItems =
    template === undefined
      ? []
      : template.getExtraMenuItems({
          widget,
          signals: props.snapshot.signals,
          ...(targetItemId === undefined ? {} : { targetItemId }),
          invokeAction: (action) => props.onInvokeAction(widget.id, action),
          updateState: (statePatch) => props.onUpdateState(widget.id, statePatch),
          ...(props.onNotifyToast === undefined ? {} : { onNotifyToast: props.onNotifyToast }),
          refreshSignals: props.onRefreshSignals,
        });
  return { supportedSizes: template?.supportedSizes ?? SUPPORTED_SIZES_ALL, extraItems };
}

/** 追踪当前展开及 90ms 对称退场期保留末帧快照的右键菜单目标项 Hook。 */
function useActiveMenuSnapshot(
  menuState: OpenMenuState | null,
  snapshot: StateSnapshot,
  onSyncHitRegions: () => void,
) {
  const liveWidget: WidgetInstance | undefined =
    menuState === null
      ? undefined
      : snapshot.widgets.find((item) => item.id === menuState.widgetId);
  const liveEntry = useMemo(
    () =>
      menuState !== null && liveWidget !== undefined ? { menuState, widget: liveWidget } : null,
    [menuState, liveWidget],
  );
  return useAnimatedSnapshot(
    liveEntry,
    LAYOUT_CONSTANTS.OVERLAY_EXIT_CONTEXT_MENU_MS,
    snapshot.theme.reducedMotion,
    onSyncHitRegions,
  );
}

/** 渲染针对指定小组件解析好模板菜单项、尺寸回调与对称退场快照的右键上下文菜单。 */
export function ActiveWidgetContextMenu(props: ActiveWidgetContextMenuProps) {
  const { snapshot, isEditMode } = props;
  const { snapshot: activeEntry, isExiting } = useActiveMenuSnapshot(
    props.menuState,
    snapshot,
    props.onSyncHitRegions,
  );
  if (activeEntry === null) {
    return null;
  }
  const { widget, menuState: activeMenuState } = activeEntry;
  const { supportedSizes, extraItems } = resolveContextMenuExtraItems(
    widget,
    activeMenuState,
    props,
  );
  const handleSelectSize = (size: SizeHint): void => {
    const others = snapshot.widgets.filter((item) => item.id !== widget.id);
    const nextGrid = computeSizePresetGrid(widget, SIZE_PRESET_GRID[size], snapshot.grid, others);
    if (areGridRectsEqual(nextGrid, widget.grid)) {
      return;
    }
    props.onCommitPlacement(widget.id, nextGrid, widget.locked);
  };

  const hasBoundPlugin =
    widget.pluginId !== undefined &&
    widget.pluginId !== null &&
    snapshot.plugins.some((item) => item.id === widget.pluginId);
  const isCollapsed = props.collapsedWidgetIds?.has(widget.id) === true;

  return (
    <WidgetContextMenu
      widget={widget}
      anchor={activeMenuState.anchor}
      isEditing={isEditMode}
      isExiting={isExiting}
      isCollapsed={isCollapsed}
      activeSize={resolveActiveSizeTier(widget)}
      supportedSizes={supportedSizes}
      extraItems={extraItems}
      archivedCount={snapshot.archivedWidgets.length}
      onToggleEditMode={() => props.onSetEditMode(!isEditMode)}
      onToggleLock={() => props.onToggleLock(widget.id)}
      {...(props.onToggleCollapse === undefined
        ? {}
        : { onToggleCollapse: () => props.onToggleCollapse?.(widget.id) })}
      onSelectSize={handleSelectSize}
      onOpenStyleStudio={() => props.onOpenStyleStudio(widget.id)}
      {...(hasBoundPlugin && props.onOpenPluginInspector !== undefined
        ? { onOpenPluginInspector: () => props.onOpenPluginInspector?.(widget.id) }
        : {})}
      onTweakPrompt={() => props.onTweakPrompt(widget.id)}
      {...(props.onExportWidget === undefined
        ? {}
        : { onExportWidget: () => props.onExportWidget?.(widget.id) })}
      onArchive={() => props.onArchiveWidget(widget.id)}
      onOpenDrawer={props.onOpenDrawer}
      onSyncHitRegions={props.onSyncHitRegions}
      onClose={props.onClose}
    />
  );
}
