// 渲染内置 Schema 小组件在暂无真实本地感知数据时的克制极简空态占位视图。
import type { ReactNode } from "react";

/** 小组件空态占位组件属性定义。 */
export interface WidgetEmptyStateProps {
  icon: ReactNode;
  title: string;
  hint: string;
}

/** 渲染贴合液态玻璃表面的居中图标、简洁提示与辅助说明空态块。 */
export function WidgetEmptyState({ icon, title, hint }: WidgetEmptyStateProps) {
  return (
    <div className="sd-widget-empty">
      <div aria-hidden="true">{icon}</div>
      <p className="m-0 text-[12px] leading-[16px] font-medium sd-text-secondary">{title}</p>
      <p className="m-0 text-[11px] leading-[14px] sd-text-secondary opacity-75">{hint}</p>
    </div>
  );
}
