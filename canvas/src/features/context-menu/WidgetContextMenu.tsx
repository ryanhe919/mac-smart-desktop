// 渲染严格对齐 Apple 原生尺寸、同心圆角、视口防裁切与分组秩序的小组件右键上下文菜单。
import type { SizeHint, WidgetInstance } from "@bridge/types";
import {
  ArchiveIcon,
  CheckIcon,
  CodeEditorIcon,
  CopyIcon,
  EditLayoutIcon,
  ExternalLinkIcon,
  EyeIcon,
  FinderIcon,
  GlobeIcon,
  LockIcon,
  RefreshIcon,
  SparklesIcon,
  TerminalIcon,
} from "@design-system/Icons";
import type { WidgetMenuIconName, WidgetMenuItem } from "@widgets/core/BaseWidgetTemplate";
import type { ContextMenuAnchor } from "@widgets/core/WidgetHost";
import { type ReactNode, useEffect, useLayoutEffect, useRef, useState } from "react";
import { CONTEXT_MENU_CONSTANTS, CONTEXT_MENU_SIZE_LABELS } from "./constants";

/** 右键上下文菜单组件输入属性契约。 */
export interface WidgetContextMenuProps {
  widget: WidgetInstance;
  anchor: ContextMenuAnchor;
  isEditing: boolean;
  activeSize: SizeHint;
  supportedSizes: readonly SizeHint[];
  extraItems: readonly WidgetMenuItem[];
  archivedCount?: number;
  onToggleEditMode: () => void;
  onToggleLock: () => void;
  onSelectSize: (size: SizeHint) => void;
  onTweakPrompt?: () => void;
  onArchive: () => void;
  onOpenDrawer?: () => void;
  onClose: () => void;
}

/** 经视口边界裁切修正后的菜单定位坐标与动画原点。 */
interface ClampedMenuPosition {
  left: number;
  top: number;
  transformOrigin: string;
}

/** 将专属业务菜单项图标枚举渲染为对应 14px 线性图标。 */
function renderMenuIcon(icon?: WidgetMenuIconName): ReactNode {
  switch (icon) {
    case "finder":
      return <FinderIcon size={14} className="shrink-0" />;
    case "editor":
      return <CodeEditorIcon size={14} className="shrink-0" />;
    case "terminal":
      return <TerminalIcon size={14} className="shrink-0" />;
    case "browser":
      return <ExternalLinkIcon size={14} className="shrink-0" />;
    case "globe":
      return <GlobeIcon size={14} className="shrink-0" />;
    case "copy":
      return <CopyIcon size={14} className="shrink-0" />;
    case "eye":
      return <EyeIcon size={14} className="shrink-0" />;
    case "refresh":
      return <RefreshIcon size={14} className="shrink-0" />;
    default:
      return <span className="inline-block w-[14px] shrink-0" aria-hidden="true" />;
  }
}

/** 估算右键菜单初次渲染时的高度以消除首帧边缘跳动。 */
function estimateMenuHeight(
  sizeCount: number,
  extraCount: number,
  hasTweakItem: boolean,
  hasDrawerItem: boolean,
): number {
  const actionGroupCount = extraCount + (hasTweakItem ? 1 : 0);
  const itemCount = 3 + sizeCount + actionGroupCount + (hasDrawerItem ? 1 : 0);
  const dividerCount = actionGroupCount > 0 ? 3 : 2;
  return (
    CONTEXT_MENU_CONSTANTS.MENU_PADDING_PX * 2 +
    itemCount * CONTEXT_MENU_CONSTANTS.MENU_ITEM_HEIGHT_PX +
    dividerCount * CONTEXT_MENU_CONSTANTS.DIVIDER_HEIGHT_PX
  );
}

/** 根据光标锚点与视口尺寸计算满足四边 12px 安全留白的菜单定位与翻转原点。 */
function computeClampedPosition(
  anchor: ContextMenuAnchor,
  menuHeight: number,
): ClampedMenuPosition {
  const viewportW = typeof window === "undefined" ? 1440 : window.innerWidth;
  const viewportH = typeof window === "undefined" ? 900 : window.innerHeight;
  const margin = CONTEXT_MENU_CONSTANTS.VIEWPORT_SAFE_MARGIN_PX;
  const width = CONTEXT_MENU_CONSTANTS.MENU_WIDTH_PX;
  const flipsX = anchor.x + width + margin > viewportW;
  const flipsY = anchor.y + menuHeight + margin > viewportH;
  const rawLeft = flipsX ? anchor.x - width : anchor.x;
  const rawTop = flipsY ? anchor.y - menuHeight : anchor.y;
  const maxLeft = Math.max(margin, viewportW - width - margin);
  const maxTop = Math.max(margin, viewportH - menuHeight - margin);
  return {
    left: Math.min(maxLeft, Math.max(margin, rawLeft)),
    top: Math.min(maxTop, Math.max(margin, rawTop)),
    transformOrigin: `${flipsY ? "bottom" : "top"} ${flipsX ? "right" : "left"}`,
  };
}

/** 监听 Escape 键与窗口失焦事件以即时关闭右键菜单的辅助 Hook。 */
function useMenuDismissListeners(onClose: () => void): void {
  useEffect(() => {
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
  }, [onClose]);
}

/** 渲染桌面编辑开关与锚点锁定状态分组项。 */
function ContextMenuPrimaryGroup({
  isEditing,
  locked,
  onToggleEditMode,
  onToggleLock,
}: {
  isEditing: boolean;
  locked: boolean;
  onToggleEditMode: () => void;
  onToggleLock: () => void;
}) {
  return (
    <>
      <button
        type="button"
        role="menuitem"
        className="sd-context-menu-item"
        onClick={onToggleEditMode}
      >
        <EditLayoutIcon size={14} className="shrink-0" />
        <span className="sd-truncate">
          {isEditing
            ? CONTEXT_MENU_CONSTANTS.EXIT_EDIT_LABEL
            : CONTEXT_MENU_CONSTANTS.EDIT_DESKTOP_LABEL}
        </span>
      </button>
      <button type="button" role="menuitem" className="sd-context-menu-item" onClick={onToggleLock}>
        <LockIcon locked={locked} size={14} className="shrink-0" />
        <span className="sd-truncate">
          {locked
            ? CONTEXT_MENU_CONSTANTS.UNLOCK_POSITION_LABEL
            : CONTEXT_MENU_CONSTANTS.LOCK_POSITION_LABEL}
        </span>
      </button>
    </>
  );
}

/** 渲染小/中/大尺寸档位单选分组项并在当前匹配档位显示左侧对勾。 */
function ContextMenuSizeGroup({
  activeSize,
  supportedSizes,
  onSelectSize,
}: {
  activeSize: SizeHint;
  supportedSizes: readonly SizeHint[];
  onSelectSize: (size: SizeHint) => void;
}) {
  return (
    <>
      {supportedSizes.map((size) => (
        <button
          key={size}
          type="button"
          role="menuitemradio"
          aria-checked={activeSize === size}
          className="sd-context-menu-item"
          onClick={() => onSelectSize(size)}
        >
          <span className="flex w-[14px] shrink-0 items-center justify-center">
            {activeSize === size ? <CheckIcon size={12} /> : null}
          </span>
          <span className="sd-truncate">{CONTEXT_MENU_SIZE_LABELS[size]}</span>
        </button>
      ))}
    </>
  );
}

/** 渲染微调需求与具体小组件子类注入的专属业务动作分组项。 */
function ContextMenuExtraGroup({
  extraItems,
  onTweakPrompt,
  onExecute,
}: {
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
        <button
          type="button"
          role="menuitem"
          className="sd-context-menu-item"
          onClick={() => onExecute(onTweakPrompt)}
        >
          <SparklesIcon size={14} className="shrink-0" />
          <span className="sd-truncate">{CONTEXT_MENU_CONSTANTS.TWEAK_PROMPT_LABEL}</span>
        </button>
      ) : null}
      {extraItems.map((item) => (
        <button
          key={item.id}
          type="button"
          role="menuitem"
          className="sd-context-menu-item"
          onClick={() => onExecute(item.onSelect)}
        >
          {renderMenuIcon(item.icon)}
          <span className="sd-truncate">{item.label}</span>
        </button>
      ))}
    </>
  );
}

/** 渲染遵循 Apple Liquid Glass Regular 材质与四段分组秩序的小组件右键上下文菜单。 */
export function WidgetContextMenu(props: WidgetContextMenuProps) {
  const {
    widget,
    anchor,
    isEditing,
    activeSize,
    supportedSizes,
    extraItems,
    archivedCount = 0,
    onOpenDrawer,
    onClose,
  } = props;
  const hasDrawerItem = archivedCount > 0 && onOpenDrawer !== undefined;
  const hasTweakItem = props.onTweakPrompt !== undefined;
  const menuRef = useRef<HTMLDivElement | null>(null);
  const estimatedHeight = estimateMenuHeight(
    supportedSizes.length,
    extraItems.length,
    hasTweakItem,
    hasDrawerItem,
  );
  const [position, setPosition] = useState<ClampedMenuPosition>(() =>
    computeClampedPosition(anchor, estimatedHeight),
  );

  useMenuDismissListeners(onClose);

  useLayoutEffect(() => {
    const measuredHeight = menuRef.current?.offsetHeight ?? estimatedHeight;
    setPosition(computeClampedPosition(anchor, measuredHeight));
  }, [anchor, estimatedHeight]);

  const runAndClose = (action: () => void): void => {
    action();
    onClose();
  };

  return (
    <>
      <button
        type="button"
        aria-label={CONTEXT_MENU_CONSTANTS.DISMISS_BACKDROP_ARIA}
        data-hit-region="true"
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
      <div
        ref={menuRef}
        role="menu"
        aria-label={CONTEXT_MENU_CONSTANTS.MENU_ARIA_LABEL}
        data-hit-region="true"
        data-hit-id={CONTEXT_MENU_CONSTANTS.HIT_REGION_ID}
        data-corner-radius={String(CONTEXT_MENU_CONSTANTS.MENU_CORNER_RADIUS_PX)}
        data-glass-style={CONTEXT_MENU_CONSTANTS.GLASS_STYLE}
        className="sd-glass-card sd-glass-regular sd-context-menu pointer-events-auto fixed z-50"
        style={{
          left: `${position.left}px`,
          top: `${position.top}px`,
          transformOrigin: position.transformOrigin,
        }}
      >
        <ContextMenuPrimaryGroup
          isEditing={isEditing}
          locked={widget.locked}
          onToggleEditMode={() => runAndClose(props.onToggleEditMode)}
          onToggleLock={() => runAndClose(props.onToggleLock)}
        />
        <hr className="sd-context-menu-divider" />
        <ContextMenuSizeGroup
          activeSize={activeSize}
          supportedSizes={supportedSizes}
          onSelectSize={(size) => runAndClose(() => props.onSelectSize(size))}
        />
        <ContextMenuExtraGroup
          extraItems={extraItems}
          {...(props.onTweakPrompt === undefined ? {} : { onTweakPrompt: props.onTweakPrompt })}
          onExecute={runAndClose}
        />
        <hr className="sd-context-menu-divider" />
        <button
          type="button"
          role="menuitem"
          className="sd-context-menu-item"
          onClick={() => runAndClose(props.onArchive)}
        >
          <ArchiveIcon size={14} className="shrink-0" />
          <span className="sd-truncate">{CONTEXT_MENU_CONSTANTS.ARCHIVE_LABEL}</span>
        </button>
        {hasDrawerItem && onOpenDrawer !== undefined ? (
          <button
            type="button"
            role="menuitem"
            className="sd-context-menu-item"
            onClick={() => runAndClose(onOpenDrawer)}
          >
            <ArchiveIcon size={14} className="shrink-0" />
            <span className="sd-truncate sd-tabular">
              {CONTEXT_MENU_CONSTANTS.VIEW_DRAWER_LABEL_PREFIX} ({archivedCount})
            </span>
          </button>
        ) : null}
      </div>
    </>
  );
}
