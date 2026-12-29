// 渲染桌面编辑态小组件左上角锁定切换圆标与右下角同心圆弧缩放手柄控件。
import { LockIcon, ResizeArcIcon } from "@design-system/Icons";
import type { PointerEventHandler } from "react";
import { CANVAS_CONSTANTS } from "../../constants";
import { WIDGET_CORE_CONSTANTS } from "./constants";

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
        className={locked ? "sd-edit-lock-badge sd-edit-lock-badge--locked" : "sd-edit-lock-badge"}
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

/** 渲染编辑态小组件左上角锁定圆标与右下角缩放手柄组合控件。 */
export function WidgetEditControls({
  title,
  locked,
  isEditing,
  isPending,
  isResizing,
  onToggleLock,
  onResizePointerDown,
}: {
  title: string;
  locked: boolean;
  isEditing: boolean;
  isPending: boolean;
  isResizing: boolean;
  onToggleLock: () => void;
  onResizePointerDown: PointerEventHandler<HTMLButtonElement>;
}) {
  if (!isEditing) {
    return null;
  }
  return (
    <>
      <EditLockBadge locked={locked} disabled={isPending} onToggle={onToggleLock} />
      {!locked ? (
        <EditResizeHandle
          title={title}
          isResizing={isResizing}
          onPointerDown={onResizePointerDown}
        />
      ) : null}
    </>
  );
}
