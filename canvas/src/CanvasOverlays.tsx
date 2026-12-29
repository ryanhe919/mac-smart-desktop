// 渲染编辑模式完成胶囊、右键上下文菜单、HUD 控制胶囊与轻提示悬浮覆盖层。
import type {
  GridRect,
  MockBridgeControls,
  SafeAction,
  SizeHint,
  StateSnapshot,
  WidgetInstance,
} from "@bridge/types";
import { GlassPill } from "@design-system/GlassPill";
import { ArchiveIcon, CheckIcon, SparklesIcon } from "@design-system/Icons";
import { WidgetContextMenu } from "@features/context-menu/WidgetContextMenu";
import { computeSizePresetGrid } from "@layout/gridGeometry";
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
  onArchiveWidget: (widgetId: string) => void;
  onOpenDrawer: () => void;
  onInvokeAction: (widgetId: string, action: SafeAction) => Promise<void>;
  onUpdateState: (widgetId: string, statePatch: Record<string, unknown>) => Promise<void>;
  onRefreshSignals: () => Promise<void>;
  onClose: () => void;
}

/** 渲染桌面编辑模式顶部居中极简完成与抽屉胶囊及透明空白退出背板。 */
export function EditModeOverlay({
  archivedCount,
  isDrawerOpen,
  onToggleDrawer,
  onExit,
}: {
  archivedCount: number;
  isDrawerOpen: boolean;
  onToggleDrawer: () => void;
  onExit: () => void;
}) {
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
        className="pointer-events-none fixed inset-x-0 z-30 flex items-center justify-center gap-2"
        style={{ top: `${CANVAS_CONSTANTS.EDIT_DONE_TOP_OFFSET_PX}px` }}
      >
        <GlassPill
          size="md"
          hitRegion={true}
          hitId={CANVAS_CONSTANTS.EDIT_DONE_HIT_ID}
          cornerRadius={CANVAS_CONSTANTS.PILL_CORNER_RADIUS_PX}
          glassStyle="regular"
          ariaLabel={CANVAS_CONSTANTS.EDIT_DONE_ARIA_LABEL}
          className="sd-edit-done-pill pointer-events-auto text-[13px] leading-[18px] font-semibold"
          onClick={onExit}
        >
          <CheckIcon size={13} />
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
          className="sd-edit-done-pill pointer-events-auto text-[13px] leading-[18px] font-medium"
          onClick={onToggleDrawer}
        >
          <ArchiveIcon size={13} />
          <span>{CANVAS_CONSTANTS.EDIT_DRAWER_LABEL}</span>
          <span className="sd-mono-tabular text-[11px] opacity-80">({archivedCount})</span>
        </GlassPill>
      </div>
    </>
  );
}

/** 渲染 HUD 态底部 Floating Pill Glass 控制条、抽屉按钮与快捷退出按钮。 */
function HudFloatingBar({
  visible,
  archivedCount,
  isDrawerOpen,
  onToggleDrawer,
  onDismiss,
}: {
  visible: boolean;
  archivedCount: number;
  isDrawerOpen: boolean;
  onToggleDrawer: () => void;
  onDismiss: () => void;
}) {
  const visibilityClass = visible
    ? "sd-hud-bar sd-hud-bar--visible"
    : "sd-hud-bar sd-hud-bar--hidden";
  return (
    <GlassPill
      size="lg"
      hitRegion={visible}
      hitId={CANVAS_CONSTANTS.HUD_BAR_HIT_ID}
      cornerRadius={CANVAS_CONSTANTS.PILL_CORNER_RADIUS_PX}
      glassStyle="regular"
      ariaLabel={CANVAS_CONSTANTS.HUD_PROMPT_HINT}
      className={`pointer-events-auto w-full max-w-[560px] justify-between gap-3 ${visibilityClass}`}
    >
      <div className="flex min-w-0 items-center gap-2">
        <SparklesIcon size={16} className="shrink-0 text-[var(--sd-accent)]" />
        <span className="sd-truncate text-[13px] leading-[18px] sd-text-primary">
          {CANVAS_CONSTANTS.HUD_PROMPT_HINT}
        </span>
      </div>
      <div className="flex shrink-0 items-center gap-2">
        <GlassPill
          size="md"
          tone={isDrawerOpen ? "accent" : "default"}
          ariaLabel={CANVAS_CONSTANTS.HUD_DRAWER_ARIA_LABEL}
          ariaPressed={isDrawerOpen}
          className="min-h-[32px] shrink-0 px-3"
          onClick={onToggleDrawer}
        >
          <ArchiveIcon size={13} />
          <span>{CANVAS_CONSTANTS.HUD_DRAWER_LABEL}</span>
          {archivedCount > 0 ? (
            <span className="sd-mono-tabular text-[11px] opacity-80">({archivedCount})</span>
          ) : null}
        </GlassPill>
        <GlassPill
          size="md"
          tone="accent-solid"
          ariaLabel={CANVAS_CONSTANTS.HUD_DISMISS_LABEL}
          className="min-h-[32px] shrink-0 px-3.5"
          onClick={onDismiss}
        >
          <span>{CANVAS_CONSTANTS.HUD_DISMISS_LABEL}</span>
          <span className="sd-mono-tabular text-[11px] opacity-85">Esc</span>
        </GlassPill>
      </div>
    </GlassPill>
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
  const extraItems =
    template === undefined
      ? []
      : template.getExtraMenuItems({
          widget,
          signals: snapshot.signals,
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
      onArchive={() => props.onArchiveWidget(widget.id)}
      onOpenDrawer={props.onOpenDrawer}
      onClose={props.onClose}
    />
  );
}

/** 渲染视口底部居中悬浮的自动锁定轻提示、HUD 控制胶囊与浏览器 Mock 预览条。 */
export function BottomFloatingDock({
  snapshot,
  mockControls,
  hideMockBar,
  toastMessage,
  isDrawerOpen,
  onToggleDrawer,
  onDismissHUD,
}: {
  snapshot: StateSnapshot;
  mockControls?: MockBridgeControls;
  hideMockBar: boolean;
  toastMessage: string | null;
  isDrawerOpen: boolean;
  onToggleDrawer: () => void;
  onDismissHUD: () => void;
}) {
  const isHudMode = snapshot.windowMode === "hud";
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
      {isHudMode ? (
        <HudFloatingBar
          visible={isHudMode}
          archivedCount={snapshot.archivedWidgets.length}
          isDrawerOpen={isDrawerOpen}
          onToggleDrawer={onToggleDrawer}
          onDismiss={onDismissHUD}
        />
      ) : null}
      {!hideMockBar && mockControls !== undefined ? (
        <MockPreviewBar
          theme={snapshot.theme}
          windowMode={snapshot.windowMode}
          controls={mockControls}
        />
      ) : null}
    </div>
  );
}
