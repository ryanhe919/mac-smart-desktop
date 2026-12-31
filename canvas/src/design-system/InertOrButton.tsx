// 提供浮层激活态可点击按钮与退场态无障碍惰性占位元素的统一切换原语。
import type { MouseEventHandler, ReactNode } from "react";

/** 退场惰性占位与激活按钮切换原语属性契约。 */
export interface InertOrButtonProps {
  isExiting: boolean;
  className: string;
  inertClassName?: string;
  disabled?: boolean;
  ariaLabel?: string;
  title?: string;
  onClick?: MouseEventHandler<HTMLButtonElement>;
  children: ReactNode;
}

/** 按浮层退场状态渲染无障碍惰性占位标签或可交互原生按钮。 */
export function InertOrButton({
  isExiting,
  className,
  inertClassName,
  disabled,
  ariaLabel,
  title,
  onClick,
  children,
}: InertOrButtonProps) {
  if (isExiting) {
    return <span className={inertClassName ?? className}>{children}</span>;
  }
  return (
    <button
      type="button"
      disabled={disabled}
      aria-label={ariaLabel}
      title={title}
      className={className}
      onClick={onClick}
    >
      {children}
    </button>
  );
}
