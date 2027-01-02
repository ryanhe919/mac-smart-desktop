// 渲染桌面编辑态小组件左上角锁定切换圆标与右下角同心圆弧缩放手柄控件。
import { LockIcon, PaletteIcon, ResizeArcIcon, SlidersIcon } from "@design-system/Icons";
import { type PointerEventHandler, useEffect, useRef, useState } from "react";
import { CANVAS_CONSTANTS } from "../../constants";
import { WIDGET_CORE_CONSTANTS } from "./constants";

/** 根据锁定状态与切换脉冲相位组合锁圆标样式类名。 */
function buildLockBadgeClassName(locked: boolean, pulsePhase: number): string {
  const pulseClass =
    pulsePhase === 0
      ? ""
      : pulsePhase % 2 === 1
        ? "sd-edit-lock-badge--pulse"
        : "sd-edit-lock-badge--pulse-alt";
  return ["sd-edit-lock-badge", locked ? "sd-edit-lock-badge--locked" : "", pulseClass]
    .filter(Boolean)
    .join(" ");
}

/** 编辑态左上角 24x24 锁定与解锁圆标按钮组件。 */
function EditLockBadge({
  locked,
  disabled,
  onToggle,
}: {
  locked: boolean;
  disabled: boolean;
  onToggle: () => void;
}) {
  const prevLockedRef = useRef<boolean>(locked);
  const [pulsePhase, setPulsePhase] = useState<number>(0);

  useEffect(() => {
    if (prevLockedRef.current === locked) {
      return;
    }
    prevLockedRef.current = locked;
    setPulsePhase((prev) => prev + 1);
  }, [locked]);

  const ariaLabel = locked
    ? CANVAS_CONSTANTS.TOGGLE_LOCK_ARIA_UNLOCK
    : CANVAS_CONSTANTS.TOGGLE_LOCK_ARIA_LOCK;

  return (
    <button
      type="button"
      className="sd-edit-lock-hit sd-focus-ring"
      disabled={disabled}
      aria-label={ariaLabel}
      aria-pressed={locked}
      onPointerDown={(event) => event.stopPropagation()}
      onClick={(event) => {
        event.stopPropagation();
        onToggle();
      }}
    >
      <span
        data-lock-pulse={pulsePhase > 0 ? String(pulsePhase) : undefined}
        className={buildLockBadgeClassName(locked, pulsePhase)}
      >
        <LockIcon locked={locked} size={12} />
      </span>
    </button>
  );
}

/** 编辑态未锁定组件右下角 90 度同心圆弧缩放手柄组件。 */
function EditResizeHandle({
  title,
  isResizing,
  onPointerDown,
}: {
  title: string;
  isResizing: boolean;
  onPointerDown: PointerEventHandler<HTMLButtonElement>;
}) {
  return (
    <button
      type="button"
      className={
        isResizing
          ? "sd-edit-resize-handle sd-edit-resize-handle--active sd-focus-ring"
          : "sd-edit-resize-handle sd-focus-ring"
      }
      aria-label={`${WIDGET_CORE_CONSTANTS.RESIZE_HANDLE_ARIA_PREFIX}${title}`}
      onPointerDown={onPointerDown}
    >
      <ResizeArcIcon />
    </button>
  );
}

/** 编辑态右上角 24x24 调色盘样式工坊快捷圆标按钮组件。 */
function EditStyleBadge({
  title,
  disabled,
  onOpenStyleStudio,
}: {
  title: string;
  disabled: boolean;
  onOpenStyleStudio: () => void;
}) {
  return (
    <button
      type="button"
      className="sd-edit-style-hit sd-focus-ring"
      disabled={disabled}
      aria-label={`${WIDGET_CORE_CONSTANTS.STYLE_BUTTON_ARIA_PREFIX}${title}`}
      onPointerDown={(event) => event.stopPropagation()}
      onClick={(event) => {
        event.stopPropagation();
        onOpenStyleStudio();
      }}
    >
      <span className="sd-edit-style-badge">
        <PaletteIcon size={12} />
      </span>
    </button>
  );
}

/** 编辑态右上角插件参数设置快捷圆标按钮组件。 */
function EditPluginSettingsBadge({
  title,
  disabled,
  onOpenPluginInspector,
}: {
  title: string;
  disabled: boolean;
  onOpenPluginInspector: () => void;
}) {
  return (
    <button
      type="button"
      className="sd-edit-plugin-hit sd-focus-ring"
      disabled={disabled}
      aria-label={`${WIDGET_CORE_CONSTANTS.PLUGIN_SETTINGS_BUTTON_ARIA_PREFIX}${title}`}
      onPointerDown={(event) => event.stopPropagation()}
      onClick={(event) => {
        event.stopPropagation();
        onOpenPluginInspector();
      }}
    >
      <span className="sd-edit-plugin-badge">
        <SlidersIcon size={12} />
      </span>
    </button>
  );
}

/** 渲染编辑态小组件左上角锁定圆标、右上角调色盘与插件参数微标及右下角缩放手柄组合控件。 */
export function WidgetEditControls({
  title,
  locked,
  isEditing,
  isPending,
  isResizing,
  hideResizeHandle = false,
  onToggleLock,
  onOpenStyleStudio,
  onOpenPluginInspector,
  onResizePointerDown,
}: {
  title: string;
  locked: boolean;
  isEditing: boolean;
  isPending: boolean;
  isResizing: boolean;
  hideResizeHandle?: boolean;
  onToggleLock: () => void;
  onOpenStyleStudio?: () => void;
  onOpenPluginInspector?: () => void;
  onResizePointerDown: PointerEventHandler<HTMLButtonElement>;
}) {
  if (!isEditing) {
    return null;
  }
  return (
    <>
      <EditLockBadge locked={locked} disabled={isPending} onToggle={onToggleLock} />
      {onOpenPluginInspector !== undefined ? (
        <EditPluginSettingsBadge
          title={title}
          disabled={isPending}
          onOpenPluginInspector={onOpenPluginInspector}
        />
      ) : null}
      {onOpenStyleStudio !== undefined ? (
        <EditStyleBadge title={title} disabled={isPending} onOpenStyleStudio={onOpenStyleStudio} />
      ) : null}
      {!locked && !hideResizeHandle ? (
        <EditResizeHandle
          title={title}
          isResizing={isResizing}
          onPointerDown={onResizePointerDown}
        />
      ) : null}
    </>
  );
}
