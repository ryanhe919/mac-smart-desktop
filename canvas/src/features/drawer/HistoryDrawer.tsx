// 渲染从右侧滑入与对称滑出的 Apple Liquid Glass 历史收纳抽屉及恢复删除交互。
import type { WidgetInstance } from "@bridge/types";
import { ArchiveIcon, CloseIcon, LockIcon, RestoreIcon, TrashIcon } from "@design-system/Icons";
import { InertOrButton } from "@design-system/InertOrButton";
import { OverlayHitShell } from "@layout/OverlayHitShell";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import { useAnimatedPresence } from "@layout/useAnimatedPresence";
import { defaultWidgetRegistry } from "@widgets/schema/index";
import type { CSSProperties } from "react";
import { DRAWER_CONSTANTS } from "./constants";

/** 历史收纳抽屉组件输入属性定义。 */
export interface HistoryDrawerProps {
  isOpen: boolean;
  reducedMotion?: boolean;
  archivedWidgets: readonly WidgetInstance[];
  pendingWidgetIds: ReadonlySet<string>;
  errorMessage: string | null;
  onRestore: (widgetId: string, locked: boolean) => void;
  onDelete: (widgetId: string) => void;
  onClose: () => void;
  onSyncHitRegions?: () => void;
}

/** 单个已收纳小组件卡片属性定义。 */
interface ArchivedWidgetCardProps {
  widget: WidgetInstance;
  disabled: boolean;
  isExiting: boolean;
  onRestore: (widgetId: string, locked: boolean) => void;
  onDelete: (widgetId: string) => void;
}

/** 按模板注册表解析已收纳小组件对应的模块彩色圆点色值。 */
function resolveWidgetDotColor(widget: WidgetInstance): string {
  if (widget.renderMode === "schema") {
    const tintHex = defaultWidgetRegistry.resolve(widget.spec.template)?.getGlassTintHex();
    if (tintHex !== undefined && tintHex !== null) {
      return tintHex;
    }
  }
  return DRAWER_CONSTANTS.DEFAULT_DOT_COLOR;
}

/** 渲染历史收纳抽屉头部标题、数量微标与关闭按钮。 */
function DrawerHeader({
  count,
  isExiting,
  onClose,
}: {
  count: number;
  isExiting: boolean;
  onClose: () => void;
}) {
  return (
    <header className="sd-drawer-header">
      <div className="flex min-w-0 items-center gap-2">
        <ArchiveIcon size={14} className="shrink-0 sd-text-secondary" />
        <h2 className="m-0 text-[14px] leading-[20px] font-semibold tracking-[-0.012em] sd-text-primary">
          {DRAWER_CONSTANTS.TITLE}
        </h2>
        <span className="sd-drawer-tag sd-mono-tabular">{count}</span>
      </div>
      <InertOrButton
        isExiting={isExiting}
        className="sd-drawer-close-btn sd-focus-ring"
        inertClassName="sd-drawer-close-btn"
        ariaLabel={DRAWER_CONSTANTS.CLOSE_ARIA_LABEL}
        onClick={onClose}
      >
        <CloseIcon size={14} />
      </InertOrButton>
    </header>
  );
}

/** 渲染历史收纳列表为空时的克制极简占位提示视图。 */
function EmptyDrawerState() {
  return (
    <div className="flex h-full flex-col items-center justify-center gap-2 px-4 text-center">
      <ArchiveIcon size={24} className="sd-text-secondary opacity-55" />
      <p className="m-0 text-[13px] leading-[18px] font-medium sd-text-primary">
        {DRAWER_CONSTANTS.EMPTY_TITLE}
      </p>
      <p className="m-0 text-[12px] leading-[16px] sd-text-secondary">
        {DRAWER_CONSTANTS.EMPTY_HINT}
      </p>
    </div>
  );
}

/** 渲染单条已收纳小组件底部的恢复、锁定恢复与永久删除操作按钮行。 */
function ArchivedWidgetActions({
  widget,
  disabled,
  isExiting,
  onRestore,
  onDelete,
}: ArchivedWidgetCardProps) {
  return (
    <div className="flex items-center gap-1.5">
      <InertOrButton
        isExiting={isExiting}
        disabled={disabled}
        className="sd-drawer-btn sd-drawer-btn--restore sd-focus-ring"
        inertClassName="sd-drawer-btn sd-drawer-btn--restore"
        ariaLabel={`${DRAWER_CONSTANTS.RESTORE_ARIA_PREFIX}${widget.title}`}
        onClick={() => onRestore(widget.id, false)}
      >
        <RestoreIcon size={12} className="shrink-0" />
        <span>{DRAWER_CONSTANTS.RESTORE_LABEL}</span>
      </InertOrButton>
      <InertOrButton
        isExiting={isExiting}
        disabled={disabled}
        className="sd-drawer-btn sd-drawer-btn--lock sd-focus-ring"
        inertClassName="sd-drawer-btn sd-drawer-btn--lock"
        ariaLabel={`${DRAWER_CONSTANTS.RESTORE_LOCKED_ARIA_PREFIX}${widget.title}`}
        onClick={() => onRestore(widget.id, true)}
      >
        <LockIcon locked={true} size={11} className="shrink-0" />
        <span>{DRAWER_CONSTANTS.RESTORE_LOCKED_LABEL}</span>
      </InertOrButton>
      <InertOrButton
        isExiting={isExiting}
        disabled={disabled}
        className="sd-drawer-btn sd-drawer-btn--delete sd-focus-ring"
        inertClassName="sd-drawer-btn sd-drawer-btn--delete"
        ariaLabel={`${DRAWER_CONSTANTS.DELETE_ARIA_PREFIX}${widget.title}`}
        onClick={() => onDelete(widget.id)}
      >
        <TrashIcon size={12} className="shrink-0" />
        <span>{DRAWER_CONSTANTS.DELETE_LABEL}</span>
      </InertOrButton>
    </div>
  );
}

/** 渲染单条已收纳小组件卡片的模块圆点、元信息标签与操作栏。 */
function ArchivedWidgetCard(props: ArchivedWidgetCardProps) {
  const { widget } = props;
  const dotColor = resolveWidgetDotColor(widget);
  const sourceLabel =
    widget.source === "auto"
      ? DRAWER_CONSTANTS.SOURCE_AUTO_LABEL
      : DRAWER_CONSTANTS.SOURCE_CUSTOM_LABEL;

  return (
    <li data-archived-widget-id={widget.id} className="sd-glass-inset sd-drawer-card">
      <div className="flex min-w-0 items-center justify-between gap-2">
        <div className="flex min-w-0 flex-1 items-center gap-2">
          <span
            aria-hidden="true"
            className="sd-drawer-dot"
            style={{ backgroundColor: dotColor }}
          />
          <span className="sd-truncate text-[13px] leading-[18px] font-medium sd-text-primary">
            {widget.title}
          </span>
        </div>
        <div className="flex shrink-0 items-center gap-1">
          <span className="sd-drawer-tag sd-mono-tabular">{widget.sizeHint}</span>
          <span className="sd-drawer-tag">{sourceLabel}</span>
        </div>
      </div>
      <ArchivedWidgetActions {...props} />
    </li>
  );
}

/** 渲染抽屉可滚动主体区域的空态或已收纳小组件列表。 */
function DrawerContentBody({
  archivedWidgets,
  pendingWidgetIds,
  isExiting,
  onRestore,
  onDelete,
}: {
  archivedWidgets: readonly WidgetInstance[];
  pendingWidgetIds: ReadonlySet<string>;
  isExiting: boolean;
  onRestore: (widgetId: string, locked: boolean) => void;
  onDelete: (widgetId: string) => void;
}) {
  return (
    <div className="sd-widget-scroll min-h-0 flex-1 overflow-y-auto p-[14px]">
      {archivedWidgets.length === 0 ? (
        <EmptyDrawerState />
      ) : (
        <ul className="m-0 flex list-none flex-col gap-2.5 p-0">
          {archivedWidgets.map((widget) => (
            <ArchivedWidgetCard
              key={widget.id}
              widget={widget}
              disabled={pendingWidgetIds.has(widget.id)}
              isExiting={isExiting}
              onRestore={onRestore}
              onDelete={onDelete}
            />
          ))}
        </ul>
      )}
    </div>
  );
}

/** 渲染抽屉内部头部、错误条与已收纳小组件列表内容结构。 */
function DrawerInnerContent({
  archivedWidgets,
  pendingWidgetIds,
  errorMessage,
  isExiting,
  onRestore,
  onDelete,
  onClose,
}: {
  archivedWidgets: readonly WidgetInstance[];
  pendingWidgetIds: ReadonlySet<string>;
  errorMessage: string | null;
  isExiting: boolean;
  onRestore: (widgetId: string, locked: boolean) => void;
  onDelete: (widgetId: string) => void;
  onClose: () => void;
}) {
  return (
    <>
      <DrawerHeader count={archivedWidgets.length} isExiting={isExiting} onClose={onClose} />
      {errorMessage !== null ? (
        <div role={isExiting ? undefined : "alert"} className="sd-drawer-error">
          {errorMessage}
        </div>
      ) : null}
      <DrawerContentBody
        archivedWidgets={archivedWidgets}
        pendingWidgetIds={pendingWidgetIds}
        isExiting={isExiting}
        onRestore={onRestore}
        onDelete={onDelete}
      />
    </>
  );
}

/** 渲染历史收纳抽屉展开态用于点击或右键空白关闭的透明全屏背板层。 */
function DrawerBackdropScrim({ onClose }: { onClose: () => void }) {
  return (
    <button
      type="button"
      aria-label={DRAWER_CONSTANTS.CLOSE_ARIA_LABEL}
      data-hit-region={LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE}
      data-hit-id={DRAWER_CONSTANTS.SCRIM_HIT_REGION_ID}
      data-corner-radius={String(DRAWER_CONSTANTS.SCRIM_CORNER_RADIUS_PX)}
      data-glass-style={DRAWER_CONSTANTS.SCRIM_GLASS_STYLE}
      className="fixed inset-0 z-[40] cursor-default border-0 bg-transparent p-0"
      onClick={onClose}
      onContextMenu={(event) => {
        event.preventDefault();
        onClose();
      }}
    />
  );
}

/** 计算历史收纳抽屉在右侧固定锚定的内联几何定位样式。 */
function buildDrawerPanelStyle(): CSSProperties {
  const edgeOffset = `${DRAWER_CONSTANTS.EDGE_OFFSET_PX}px`;
  return {
    top: edgeOffset,
    right: edgeOffset,
    bottom: edgeOffset,
    width: `${DRAWER_CONSTANTS.WIDTH_PX}px`,
  };
}

/** 渲染抽屉外层无变换热区壳体与恒定 dialog 容器，确保退场期间列表滚动位置不回跳。 */
function DrawerPanelShell({
  props,
  isExiting,
}: {
  props: HistoryDrawerProps;
  isExiting: boolean;
}) {
  return (
    <OverlayHitShell
      active={!isExiting}
      hitId={DRAWER_CONSTANTS.HIT_REGION_ID}
      cornerRadius={DRAWER_CONSTANTS.CORNER_RADIUS_PX}
      glassStyle={DRAWER_CONSTANTS.GLASS_STYLE}
      ariaHidden={isExiting}
      {...(isExiting ? { overlayExiting: LAYOUT_CONSTANTS.OVERLAY_EXIT_KIND_DRAWER } : {})}
      className="pointer-events-none fixed z-[42]"
      style={buildDrawerPanelStyle()}
    >
      <dialog
        open={true}
        aria-label={isExiting ? undefined : DRAWER_CONSTANTS.DRAWER_ARIA_LABEL}
        aria-hidden={isExiting ? true : undefined}
        inert={isExiting ? true : undefined}
        className={
          isExiting
            ? "sd-glass-card sd-glass-regular sd-history-drawer sd-history-drawer--exiting pointer-events-none overflow-hidden"
            : "sd-glass-card sd-glass-regular sd-history-drawer pointer-events-auto overflow-hidden"
        }
      >
        <DrawerInnerContent
          archivedWidgets={props.archivedWidgets}
          pendingWidgetIds={props.pendingWidgetIds}
          errorMessage={props.errorMessage}
          isExiting={isExiting}
          onRestore={props.onRestore}
          onDelete={props.onDelete}
          onClose={props.onClose}
        />
      </dialog>
    </OverlayHitShell>
  );
}

/** 渲染遵循 Apple Liquid Glass Regular 材质与对称退场规范的右侧历史收纳抽屉。 */
export function HistoryDrawer(props: HistoryDrawerProps) {
  const { isMounted, isExiting } = useAnimatedPresence(
    props.isOpen,
    LAYOUT_CONSTANTS.OVERLAY_EXIT_DRAWER_MS,
    props.reducedMotion ?? false,
    props.onSyncHitRegions,
  );
  if (!isMounted) {
    return null;
  }
  return (
    <>
      {!isExiting ? <DrawerBackdropScrim onClose={props.onClose} /> : null}
      <DrawerPanelShell props={props} isExiting={isExiting} />
    </>
  );
}
