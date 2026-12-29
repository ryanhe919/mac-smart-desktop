// 提供历史收纳抽屉与代码编辑器菜单使用的 Apple SF Symbols 风格线性 SVG 图标。
import type { IconProps } from "./Icons";

/** 渲染历史抽屉关闭按钮使用的线性叉号图标。 */
export function CloseIcon({ size = 14, className }: IconProps) {
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 16 16"
      fill="none"
      stroke="currentColor"
      strokeWidth={1.7}
      strokeLinecap="round"
      strokeLinejoin="round"
      className={className}
      aria-hidden="true"
    >
      <path d="M4.2 4.2 11.8 11.8M11.8 4.2 4.2 11.8" />
    </svg>
  );
}

/** 渲染从历史收纳抽屉恢复小组件使用的回退弧箭头图标。 */
export function RestoreIcon({ size = 13, className }: IconProps) {
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 16 16"
      fill="none"
      stroke="currentColor"
      strokeWidth={1.6}
      strokeLinecap="round"
      strokeLinejoin="round"
      className={className}
      aria-hidden="true"
    >
      <path d="M3.2 7.5A4.8 4.8 0 1 1 4.6 11" />
      <path d="M3.2 4.2v3.3h3.3" />
    </svg>
  );
}

/** 渲染永久删除小组件操作使用的极简线性垃圾桶图标。 */
export function TrashIcon({ size = 13, className }: IconProps) {
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 16 16"
      fill="none"
      stroke="currentColor"
      strokeWidth={1.6}
      strokeLinecap="round"
      strokeLinejoin="round"
      className={className}
      aria-hidden="true"
    >
      <path d="M2.8 4.5h10.4M6 4.5V3.2A1 1 0 0 1 7 2.2h2a1 1 0 0 1 1 1v1.3" />
      <path d="M4.2 4.5 4.8 12.6a1.2 1.2 0 0 0 1.2 1.1h4a1.2 1.2 0 0 0 1.2-1.1l.6-8.1" />
    </svg>
  );
}

/** 渲染右键菜单在代码编辑器中打开项目使用的尖括号代码图标。 */
export function CodeEditorIcon({ size = 14, className }: IconProps) {
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 16 16"
      fill="none"
      stroke="currentColor"
      strokeWidth={1.6}
      strokeLinecap="round"
      strokeLinejoin="round"
      className={className}
      aria-hidden="true"
    >
      <path d="M5.5 4.5 2.2 8l3.3 3.5M10.5 4.5 13.8 8l-3.3 3.5M9.1 3.4 6.9 12.6" />
    </svg>
  );
}

/** 渲染外部关联网页微标与右键菜单打开网页动作使用的地球经纬图标。 */
export function GlobeIcon({ size = 14, className }: IconProps) {
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 16 16"
      fill="none"
      stroke="currentColor"
      strokeWidth={1.5}
      strokeLinecap="round"
      strokeLinejoin="round"
      className={className}
      aria-hidden="true"
    >
      <circle cx="8" cy="8" r="5.8" />
      <ellipse cx="8" cy="8" rx="2.7" ry="5.8" />
      <path d="M2.4 8h11.2M3.3 5.2h9.4M3.3 10.8h9.4" />
    </svg>
  );
}

/** 渲染倒计时与时间类声明式积木标题使用的时钟线性图标。 */
export function ClockIcon({ size = 14, className }: IconProps) {
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 16 16"
      fill="none"
      stroke="currentColor"
      strokeWidth={1.6}
      strokeLinecap="round"
      strokeLinejoin="round"
      className={className}
      aria-hidden="true"
    >
      <circle cx="8" cy="8" r="5.8" />
      <path d="M8 4.8V8l2.2 1.6" />
    </svg>
  );
}

/** 渲染统计指标与趋势类声明式积木标题使用的柱状图表线性图标。 */
export function ChartIcon({ size = 14, className }: IconProps) {
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 16 16"
      fill="none"
      stroke="currentColor"
      strokeWidth={1.6}
      strokeLinecap="round"
      strokeLinejoin="round"
      className={className}
      aria-hidden="true"
    >
      <path d="M3 13V9.5M8 13V5.5M13 13V3.2M2 13h12" />
    </svg>
  );
}

/** 渲染工作流主线芯片右侧指向提示使用的极细右向折角箭头图标。 */
export function ChevronRightIcon({ size = 10, className }: IconProps) {
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 16 16"
      fill="none"
      stroke="currentColor"
      strokeWidth={1.8}
      strokeLinecap="round"
      strokeLinejoin="round"
      className={className}
      aria-hidden="true"
    >
      <path d="M6 3.5 10.5 8 6 12.5" />
    </svg>
  );
}
