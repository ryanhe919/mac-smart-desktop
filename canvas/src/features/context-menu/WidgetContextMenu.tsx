// 渲染严格对齐 Apple 原生尺寸、同心圆角、视口防裁切与对称退场动效的小组件右键上下文菜单。
import type { SizeHint, WidgetInstance } from "@bridge/types";
import {
  ArchiveIcon,
  CheckIcon,
  CollapsePillIcon,
  EditLayoutIcon,
  LockIcon,
  PaletteIcon,
  ShareExportIcon,
  SlidersIcon,
  SparklesIcon,
} from "@design-system/Icons";
import { OverlayDismissScrim } from "@layout/OverlayHitShell";
import type { WidgetMenuItem } from "@widgets/core/BaseWidgetTemplate";
import type { ContextMenuAnchor } from "@widgets/core/WidgetHost";
import { type ReactNode, useRef } from "react";
import { CONTEXT_MENU_CONSTANTS, CONTEXT_MENU_SIZE_LABELS } from "./constants";
import {
  buildContextMenuContainerProps,
  estimateMenuHeight,
  renderMenuIcon,
  useClampedMenuPosition,
  useMenuKeyboardAndDismiss,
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
  onExportWidget?: () => void;
  onArchive: () => void;
  onOpenDrawer?: () => void;
  onSyncHitRegions?: () => void;
  onClose: () => void;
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

/** 渲染菜单底部的导出方案、收纳组件与打开历史收纳抽屉分组项。 */
function ContextMenuFooterGroup({
  isExiting,
  archivedCount,
  hasDrawerItem,
  onExportWidget,
  onArchive,
  onOpenDrawer,
}: {
  isExiting: boolean;
  archivedCount: number;
  hasDrawerItem: boolean;
  onExportWidget?: () => void;
  onArchive: () => void;
  onOpenDrawer?: () => void;
}) {
  return (
    <>
      <hr className="sd-context-menu-divider" />
      {onExportWidget !== undefined ? (
        <ContextMenuItemRow isExiting={isExiting} role="menuitem" onClick={onExportWidget}>
          <ShareExportIcon size={14} className="shrink-0" />
          <span className="sd-truncate">{CONTEXT_MENU_CONSTANTS.EXPORT_WIDGET_LABEL}</span>
        </ContextMenuItemRow>
      ) : null}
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

/** 渲染菜单中部的样式工坊与插件参数设置入口分组项。 */
function ContextMenuCustomizationGroup({
  isExiting,
  onOpenStyleStudio,
  onOpenPluginInspector,
  onExecute,
}: {
  isExiting: boolean;
  onOpenStyleStudio?: () => void;
  onOpenPluginInspector?: () => void;
  onExecute: (action: () => void) => void;
}) {
  return (
    <>
      {onOpenStyleStudio !== undefined ? (
        <ContextMenuItemRow
          isExiting={isExiting}
          role="menuitem"
          onClick={() => onExecute(onOpenStyleStudio)}
        >
          <PaletteIcon size={13} className="shrink-0" />
          <span className="sd-truncate">{CONTEXT_MENU_CONSTANTS.APPEARANCE_STUDIO_LABEL}</span>
        </ContextMenuItemRow>
      ) : null}
      {onOpenPluginInspector !== undefined ? (
        <ContextMenuItemRow
          isExiting={isExiting}
          role="menuitem"
          onClick={() => onExecute(onOpenPluginInspector)}
        >
          <SlidersIcon size={13} className="shrink-0" />
          <span className="sd-truncate">{CONTEXT_MENU_CONSTANTS.PLUGIN_INSPECTOR_LABEL}</span>
        </ContextMenuItemRow>
      ) : null}
    </>
  );
}

/** 渲染右键菜单顶部的可选迷你胶囊折叠或展开切换项。 */
function ContextMenuCollapseItem({
  isExiting,
  isCollapsed,
  onToggleCollapse,
  onExecute,
}: {
  isExiting: boolean;
  isCollapsed: boolean;
  onToggleCollapse?: () => void;
  onExecute: (action: () => void) => void;
}) {
  if (onToggleCollapse === undefined) {
    return null;
  }
  return (
    <ContextMenuItemRow
      isExiting={isExiting}
      role="menuitem"
      onClick={() => onExecute(onToggleCollapse)}
    >
      <CollapsePillIcon size={14} className="shrink-0" />
      <span className="sd-truncate">
        {isCollapsed
          ? CONTEXT_MENU_CONSTANTS.EXPAND_CARD_LABEL
          : CONTEXT_MENU_CONSTANTS.COLLAPSE_PILL_LABEL}
      </span>
    </ContextMenuItemRow>
  );
}

/** 菜单主体分段组件属性契约。 */
interface ContextMenuBodySectionsProps {
  props: WidgetContextMenuProps;
  isExiting: boolean;
  archivedCount: number;
  hasDrawerItem: boolean;
}

/** 渲染菜单下半区的定制入口、专属业务动作与导出收纳分组列表。 */
function ContextMenuLowerSections({
  props,
  isExiting,
  archivedCount,
  hasDrawerItem,
  onExecute,
}: ContextMenuBodySectionsProps & { onExecute: (action: () => void) => void }) {
  const { onExportWidget, onOpenDrawer } = props;
  return (
    <>
      <ContextMenuCustomizationGroup
        isExiting={isExiting}
        {...(props.onOpenStyleStudio === undefined
          ? {}
          : { onOpenStyleStudio: props.onOpenStyleStudio })}
        {...(props.onOpenPluginInspector === undefined
          ? {}
          : { onOpenPluginInspector: props.onOpenPluginInspector })}
        onExecute={onExecute}
      />
      <ContextMenuExtraGroup
        isExiting={isExiting}
        extraItems={props.extraItems}
        {...(props.onTweakPrompt === undefined ? {} : { onTweakPrompt: props.onTweakPrompt })}
        onExecute={onExecute}
      />
      <ContextMenuFooterGroup
        isExiting={isExiting}
        archivedCount={archivedCount}
        hasDrawerItem={hasDrawerItem}
        {...(onExportWidget === undefined
          ? {}
          : { onExportWidget: () => onExecute(onExportWidget) })}
        onArchive={() => onExecute(props.onArchive)}
        {...(onOpenDrawer === undefined ? {} : { onOpenDrawer: () => onExecute(onOpenDrawer) })}
      />
    </>
  );
}

/** 渲染菜单主体内部的全部编辑、尺寸、专属动作、导出与收纳分组列表。 */
function ContextMenuBodySections({
  props,
  isExiting,
  archivedCount,
  hasDrawerItem,
}: ContextMenuBodySectionsProps) {
  const runAndClose = (action: () => void): void => {
    action();
    props.onClose();
  };
  return (
    <>
      <ContextMenuPrimaryGroup
        isEditing={props.isEditing}
        isExiting={isExiting}
        locked={props.widget.locked}
        onToggleEditMode={() => runAndClose(props.onToggleEditMode)}
        onToggleLock={() => runAndClose(props.onToggleLock)}
      />
      <ContextMenuCollapseItem
        isExiting={isExiting}
        isCollapsed={props.isCollapsed === true}
        {...(props.onToggleCollapse === undefined
          ? {}
          : { onToggleCollapse: props.onToggleCollapse })}
        onExecute={runAndClose}
      />
      <hr className="sd-context-menu-divider" />
      <ContextMenuSizeGroup
        isExiting={isExiting}
        activeSize={props.activeSize}
        supportedSizes={props.supportedSizes}
        onSelectSize={(size) => runAndClose(() => props.onSelectSize(size))}
      />
      <ContextMenuLowerSections
        props={props}
        isExiting={isExiting}
        archivedCount={archivedCount}
        hasDrawerItem={hasDrawerItem}
        onExecute={runAndClose}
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
    (props.onToggleCollapse !== undefined ? 1 : 0) +
    (props.onExportWidget !== undefined ? 1 : 0);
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
  useMenuKeyboardAndDismiss(menuRef, props.onClose, !isExiting);

  return (
    <>
      {!isExiting ? (
        <OverlayDismissScrim
          ariaLabel={CONTEXT_MENU_CONSTANTS.DISMISS_BACKDROP_ARIA}
          hitId={CONTEXT_MENU_CONSTANTS.SCRIM_HIT_REGION_ID}
          cornerRadius={CONTEXT_MENU_CONSTANTS.SCRIM_CORNER_RADIUS_PX}
          glassStyle={CONTEXT_MENU_CONSTANTS.SCRIM_GLASS_STYLE}
          zIndexClass="z-[54]"
          onDismiss={props.onClose}
        />
      ) : null}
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
