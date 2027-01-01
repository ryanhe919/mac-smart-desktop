// 渲染严格对齐 Apple 原生尺寸、同心圆角、视口防裁切与对称退场动效的小组件右键上下文菜单。
import type { SizeHint, WidgetInstance } from "@bridge/types";
import {
  ArchiveIcon,
  CheckIcon,
  CollapsePillIcon,
  EditLayoutIcon,
  LockIcon,
  PaletteIcon,
  SlidersIcon,
  SparklesIcon,
} from "@design-system/Icons";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import type { WidgetMenuItem } from "@widgets/core/BaseWidgetTemplate";
import type { ContextMenuAnchor } from "@widgets/core/WidgetHost";
import { type ReactNode, useEffect, useRef } from "react";
import { CONTEXT_MENU_CONSTANTS, CONTEXT_MENU_SIZE_LABELS } from "./constants";
import {
  type ClampedMenuPosition,
  estimateMenuHeight,
  renderMenuIcon,
  useClampedMenuPosition,
} from "./menuGeometry";

/** 右键上下文菜单组件输入属性契约。 */
export interface WidgetContextMenuProps {
  widget: WidgetInstance;
  anchor: ContextMenuAnchor;
  isEditing: boolean;
  isExiting?: boolean;
  isCollapsed?: boolean;
  activeSize: SizeHint;
  supportedSizes: readonly SizeHint[];
  extraItems: readonly WidgetMenuItem[];
  archivedCount?: number;
  onToggleEditMode: () => void;
  onToggleLock: () => void;
  onToggleCollapse?: () => void;
  onSelectSize: (size: SizeHint) => void;
  onOpenStyleStudio?: () => void;
  onOpenPluginInspector?: () => void;
  onTweakPrompt?: () => void;
  onArchive: () => void;
  onOpenDrawer?: () => void;
  onSyncHitRegions?: () => void;
  onClose: () => void;
}

/** 在菜单处于激活态时监听 Escape 键与窗口失焦事件以即时关闭菜单的辅助 Hook。 */
function useMenuDismissListeners(onClose: () => void, enabled: boolean): void {
  useEffect(() => {
    if (!enabled) {
      return undefined;
    }
    const handleKeyDown = (event: KeyboardEvent): void => {
      if (event.key === CONTEXT_MENU_CONSTANTS.CLOSE_KEY) {
        event.stopImmediatePropagation();
        event.stopPropagation();
        onClose();
      }
    };
    const handleBlur = (): void => {
      onClose();
    };
    window.addEventListener("keydown", handleKeyDown, true);
    window.addEventListener("blur", handleBlur);
    return () => {
      window.removeEventListener("keydown", handleKeyDown, true);
      window.removeEventListener("blur", handleBlur);
    };
  }, [onClose, enabled]);
}

/** 按菜单激活或退场状态渲染可交互菜单按钮或无障碍惰性占位行。 */
function ContextMenuItemRow({
  isExiting,
  role,
  ariaChecked,
  onClick,
  children,
}: {
  isExiting: boolean;
  role: "menuitem" | "menuitemradio";
  ariaChecked?: boolean;
  onClick: () => void;
  children: ReactNode;
}) {
  if (isExiting) {
    return <div className="sd-context-menu-item">{children}</div>;
  }
  return (
    <button
      type="button"
      role={role}
      aria-checked={ariaChecked}
      className="sd-context-menu-item"
      onClick={onClick}
    >
      {children}
    </button>
  );
}

/** 渲染桌面编辑开关与锚点锁定状态分组项。 */
function ContextMenuPrimaryGroup({
  isEditing,
  isExiting,
  locked,
  onToggleEditMode,
  onToggleLock,
}: {
  isEditing: boolean;
  isExiting: boolean;
  locked: boolean;
  onToggleEditMode: () => void;
  onToggleLock: () => void;
}) {
  return (
    <>
      <ContextMenuItemRow isExiting={isExiting} role="menuitem" onClick={onToggleEditMode}>
        <EditLayoutIcon size={14} className="shrink-0" />
        <span className="sd-truncate">
          {isEditing
            ? CONTEXT_MENU_CONSTANTS.EXIT_EDIT_LABEL
            : CONTEXT_MENU_CONSTANTS.EDIT_DESKTOP_LABEL}
        </span>
      </ContextMenuItemRow>
      <ContextMenuItemRow isExiting={isExiting} role="menuitem" onClick={onToggleLock}>
        <LockIcon locked={locked} size={14} className="shrink-0" />
        <span className="sd-truncate">
          {locked
            ? CONTEXT_MENU_CONSTANTS.UNLOCK_POSITION_LABEL
            : CONTEXT_MENU_CONSTANTS.LOCK_POSITION_LABEL}
        </span>
      </ContextMenuItemRow>
    </>
  );
}

/** 渲染小/中/大/超大尺寸档位单选分组项并在当前匹配档位显示左侧对勾。 */
function ContextMenuSizeGroup({
  isExiting,
  activeSize,
  supportedSizes,
  onSelectSize,
}: {
  isExiting: boolean;
  activeSize: SizeHint;
  supportedSizes: readonly SizeHint[];
  onSelectSize: (size: SizeHint) => void;
}) {
  return (
    <>
      {supportedSizes.map((size) => (
        <ContextMenuItemRow
          key={size}
          isExiting={isExiting}
          role="menuitemradio"
          ariaChecked={activeSize === size}
          onClick={() => onSelectSize(size)}
        >
          <span className="flex w-[14px] shrink-0 items-center justify-center">
            {activeSize === size ? <CheckIcon size={12} /> : null}
          </span>
          <span className="sd-truncate">{CONTEXT_MENU_SIZE_LABELS[size]}</span>
        </ContextMenuItemRow>
      ))}
    </>
  );
}

/** 渲染微调需求与具体小组件子类注入的专属业务动作分组项。 */
function ContextMenuExtraGroup({
  isExiting,
  extraItems,
  onTweakPrompt,
  onExecute,
}: {
  isExiting: boolean;
  extraItems: readonly WidgetMenuItem[];
  onTweakPrompt?: () => void;
  onExecute: (action: () => void) => void;
}) {
  if (extraItems.length === 0 && onTweakPrompt === undefined) {
    return null;
  }
  return (
    <>
      <hr className="sd-context-menu-divider" />
      {onTweakPrompt !== undefined ? (
        <ContextMenuItemRow
          isExiting={isExiting}
          role="menuitem"
          onClick={() => onExecute(onTweakPrompt)}
        >
          <SparklesIcon size={14} className="shrink-0" />
          <span className="sd-truncate">{CONTEXT_MENU_CONSTANTS.TWEAK_PROMPT_LABEL}</span>
        </ContextMenuItemRow>
      ) : null}
      {extraItems.map((item) => (
        <ContextMenuItemRow
          key={item.id}
          isExiting={isExiting}
          role="menuitem"
          onClick={() => onExecute(item.onSelect)}
        >
          {renderMenuIcon(item.icon)}
          <span className="sd-truncate">{item.label}</span>
        </ContextMenuItemRow>
      ))}
    </>
  );
}

/** 渲染菜单底部的收纳组件与打开历史收纳抽屉分组项。 */
function ContextMenuFooterGroup({
  isExiting,
  archivedCount,
  hasDrawerItem,
  onArchive,
  onOpenDrawer,
}: {
  isExiting: boolean;
  archivedCount: number;
  hasDrawerItem: boolean;
  onArchive: () => void;
  onOpenDrawer?: () => void;
}) {
  return (
    <>
      <hr className="sd-context-menu-divider" />
      <ContextMenuItemRow isExiting={isExiting} role="menuitem" onClick={onArchive}>
        <ArchiveIcon size={14} className="shrink-0" />
        <span className="sd-truncate">{CONTEXT_MENU_CONSTANTS.ARCHIVE_LABEL}</span>
      </ContextMenuItemRow>
      {hasDrawerItem && onOpenDrawer !== undefined ? (
        <ContextMenuItemRow isExiting={isExiting} role="menuitem" onClick={onOpenDrawer}>
          <ArchiveIcon size={14} className="shrink-0" />
          <span className="sd-truncate sd-tabular">
            {CONTEXT_MENU_CONSTANTS.VIEW_DRAWER_LABEL_PREFIX} ({archivedCount})
          </span>
        </ContextMenuItemRow>
      ) : null}
    </>
  );
}

/** 渲染右键菜单透明全屏点击关闭背板层。 */
function ContextMenuScrim({ onClose }: { onClose: () => void }) {
  return (
    <button
      type="button"
      aria-label={CONTEXT_MENU_CONSTANTS.DISMISS_BACKDROP_ARIA}
      data-hit-region={LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE}
      data-hit-id={CONTEXT_MENU_CONSTANTS.SCRIM_HIT_REGION_ID}
      data-corner-radius={String(CONTEXT_MENU_CONSTANTS.SCRIM_CORNER_RADIUS_PX)}
      data-glass-style={CONTEXT_MENU_CONSTANTS.SCRIM_GLASS_STYLE}
      className="fixed inset-0 z-40 cursor-default border-0 bg-transparent p-0"
      onClick={onClose}
      onContextMenu={(event) => {
        event.preventDefault();
        onClose();
      }}
    />
  );
}

/** 组装右键菜单容器在激活态与退场态下的无障碍及逆变换热区属性对象。 */
function buildContextMenuContainerProps(isExiting: boolean, position: ClampedMenuPosition) {
  return {
    role: isExiting ? undefined : "menu",
    "aria-label": isExiting ? undefined : CONTEXT_MENU_CONSTANTS.MENU_ARIA_LABEL,
    "aria-hidden": isExiting ? true : undefined,
    "data-overlay-exiting": isExiting ? LAYOUT_CONSTANTS.OVERLAY_EXIT_KIND_CONTEXT_MENU : undefined,
    "data-hit-region": isExiting ? undefined : LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
    "data-hit-untransformed": isExiting ? undefined : LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
    "data-hit-id": isExiting ? undefined : CONTEXT_MENU_CONSTANTS.HIT_REGION_ID,
    "data-corner-radius": isExiting
      ? undefined
      : String(CONTEXT_MENU_CONSTANTS.MENU_CORNER_RADIUS_PX),
    "data-glass-style": isExiting ? undefined : CONTEXT_MENU_CONSTANTS.GLASS_STYLE,
    className: isExiting
      ? "sd-glass-card sd-glass-regular sd-context-menu sd-context-menu--exiting pointer-events-none fixed z-50"
      : "sd-glass-card sd-glass-regular sd-context-menu pointer-events-auto fixed z-50",
    style: {
      left: `${position.left}px`,
      top: `${position.top}px`,
      transformOrigin: position.transformOrigin,
    },
  };
}

/** 渲染菜单主体内部的全部编辑、尺寸、专属动作与收纳分组列表。 */
function ContextMenuBodySections({
  props,
  isExiting,
  archivedCount,
  hasDrawerItem,
}: {
  props: WidgetContextMenuProps;
  isExiting: boolean;
  archivedCount: number;
  hasDrawerItem: boolean;
}) {
  const {
    widget,
    isEditing,
    activeSize,
    supportedSizes,
    extraItems,
    onOpenDrawer,
    onOpenStyleStudio,
    onOpenPluginInspector,
    onToggleCollapse,
  } = props;
  const runAndClose = (action: () => void): void => {
    action();
    props.onClose();
  };
  return (
    <>
      <ContextMenuPrimaryGroup
        isEditing={isEditing}
        isExiting={isExiting}
        locked={widget.locked}
        onToggleEditMode={() => runAndClose(props.onToggleEditMode)}
        onToggleLock={() => runAndClose(props.onToggleLock)}
      />
      {onToggleCollapse !== undefined ? (
        <ContextMenuItemRow
          isExiting={isExiting}
          role="menuitem"
          onClick={() => runAndClose(onToggleCollapse)}
        >
          <CollapsePillIcon size={14} className="shrink-0" />
          <span className="sd-truncate">
            {props.isCollapsed === true
              ? CONTEXT_MENU_CONSTANTS.EXPAND_CARD_LABEL
              : CONTEXT_MENU_CONSTANTS.COLLAPSE_PILL_LABEL}
          </span>
        </ContextMenuItemRow>
      ) : null}
      <hr className="sd-context-menu-divider" />
      <ContextMenuSizeGroup
        isExiting={isExiting}
        activeSize={activeSize}
        supportedSizes={supportedSizes}
        onSelectSize={(size) => runAndClose(() => props.onSelectSize(size))}
      />
      {onOpenStyleStudio !== undefined ? (
        <ContextMenuItemRow
          isExiting={isExiting}
          role="menuitem"
          onClick={() => runAndClose(onOpenStyleStudio)}
        >
          <PaletteIcon size={13} className="shrink-0" />
          <span className="sd-truncate">{CONTEXT_MENU_CONSTANTS.APPEARANCE_STUDIO_LABEL}</span>
        </ContextMenuItemRow>
      ) : null}
      {onOpenPluginInspector !== undefined ? (
        <ContextMenuItemRow
          isExiting={isExiting}
          role="menuitem"
          onClick={() => runAndClose(onOpenPluginInspector)}
        >
          <SlidersIcon size={13} className="shrink-0" />
          <span className="sd-truncate">{CONTEXT_MENU_CONSTANTS.PLUGIN_INSPECTOR_LABEL}</span>
        </ContextMenuItemRow>
      ) : null}
      <ContextMenuExtraGroup
        isExiting={isExiting}
        extraItems={extraItems}
        {...(props.onTweakPrompt === undefined ? {} : { onTweakPrompt: props.onTweakPrompt })}
        onExecute={runAndClose}
      />
      <ContextMenuFooterGroup
        isExiting={isExiting}
        archivedCount={archivedCount}
        hasDrawerItem={hasDrawerItem}
        onArchive={() => runAndClose(props.onArchive)}
        {...(onOpenDrawer === undefined ? {} : { onOpenDrawer: () => runAndClose(onOpenDrawer) })}
      />
    </>
  );
}

/** 渲染遵循 Apple Liquid Glass Regular 材质与对称退场规范的小组件右键上下文菜单。 */
export function WidgetContextMenu(props: WidgetContextMenuProps) {
  const isExiting = props.isExiting === true;
  const archivedCount = props.archivedCount ?? 0;
  const hasDrawerItem = archivedCount > 0 && props.onOpenDrawer !== undefined;
  const menuRef = useRef<HTMLDivElement | null>(null);
  const extraFeatureCount =
    (props.onOpenPluginInspector !== undefined ? 1 : 0) +
    (props.onToggleCollapse !== undefined ? 1 : 0);
  const estimatedHeight = estimateMenuHeight(
    props.supportedSizes.length,
    props.extraItems.length,
    props.onTweakPrompt !== undefined,
    hasDrawerItem,
    props.onOpenStyleStudio !== undefined,
    extraFeatureCount,
  );
  const position = useClampedMenuPosition(
    menuRef,
    props.anchor,
    estimatedHeight,
    isExiting,
    props.onSyncHitRegions,
  );
  useMenuDismissListeners(props.onClose, !isExiting);

  return (
    <>
      {!isExiting ? <ContextMenuScrim onClose={props.onClose} /> : null}
      <div ref={menuRef} {...buildContextMenuContainerProps(isExiting, position)}>
        <ContextMenuBodySections
          props={props}
          isExiting={isExiting}
          archivedCount={archivedCount}
          hasDrawerItem={hasDrawerItem}
        />
      </div>
    </>
  );
}
