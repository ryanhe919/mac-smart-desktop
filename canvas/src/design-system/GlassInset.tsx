// 封装卡片内嵌非模糊同心圆角子容器原语以严格满足单层模糊性能防线。
import type { CSSProperties, ReactNode } from "react";

/** 内嵌非模糊子容器组件属性定义。 */
export interface GlassInsetProps {
  interactive?: boolean;
  className?: string;
  style?: CSSProperties;
  children: ReactNode;
}

/** 渲染圆角为 14px 且严禁启用 backdrop-filter 的卡片内部层次容器。 */
export function GlassInset({ interactive = false, className, style, children }: GlassInsetProps) {
  const interactiveClass = interactive ? "sd-glass-inset--interactive" : "";
  const mergedClassName = ["sd-glass-inset px-3 py-2.5", interactiveClass, className ?? ""]
    .filter(Boolean)
    .join(" ");

  return (
    <div className={mergedClassName} style={style}>
      {children}
    </div>
  );
}
