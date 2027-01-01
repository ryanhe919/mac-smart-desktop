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

/** 渲染样式工坊入口与 style_widget 工具胶囊使用的调色盘线性图标。 */
export function PaletteIcon({ size = 14, className }: IconProps) {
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
      <path d="M8 2.2a5.8 5.8 0 1 0 0 11.6c.95 0 1.45-.58 1.45-1.26 0-.42-.16-.75-.32-1.02-.22-.37.04-.84.47-.84h1.36A2.84 2.84 0 0 0 13.8 7.84 5.65 5.65 0 0 0 8 2.2Z" />
      <circle cx="5.4" cy="6.4" r="0.7" fill="currentColor" stroke="none" />
      <circle cx="8" cy="4.9" r="0.7" fill="currentColor" stroke="none" />
      <circle cx="10.6" cy="6.4" r="0.7" fill="currentColor" stroke="none" />
      <circle cx="5.2" cy="9.4" r="0.7" fill="currentColor" stroke="none" />
    </svg>
  );
}

/** 渲染插件参数设置入口与编辑态齿轮微标使用的调节滑块线性图标。 */
export function SlidersIcon({ size = 14, className }: IconProps) {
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
      <path d="M2.5 4.5h11M2.5 8h11M2.5 11.5h11" />
      <circle cx="5.5" cy="4.5" r="1.4" fill="currentColor" />
      <circle cx="10.5" cy="8" r="1.4" fill="currentColor" />
      <circle cx="6.5" cy="11.5" r="1.4" fill="currentColor" />
    </svg>
  );
}

/** 渲染迷你胶囊折叠与展开操作使用的紧凑胶囊线性图标。 */
export function CollapsePillIcon({ size = 14, className }: IconProps) {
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
      <rect x="2" y="5.2" width="12" height="5.6" rx="2.8" />
      <path d="M5.5 8h5" />
    </svg>
  );
}

/** 渲染 WCAG 主色护盾与安全对比度提示使用的盾牌线性图标。 */
export function ShieldIcon({ size = 13, className }: IconProps) {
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
      <path d="M8 2.2 13 4.2v3.6c0 3-2.1 5.1-5 6-2.9-.9-5-3-5-6V4.2L8 2.2Z" />
      <path d="M5.7 8.2 7.2 9.7 10.4 6.5" />
    </svg>
  );
}

/** 渲染右键菜单导出小组件方案使用的向上分享导出线性图标。 */
export function ShareExportIcon({ size = 14, className }: IconProps) {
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
      <path d="M8 2.2v7.2M5.5 4.7 8 2.2l2.5 2.5" />
      <path d="M5.5 6.8H4.2A1.4 1.4 0 0 0 2.8 8.2v4.1a1.4 1.4 0 0 0 1.4 1.4h7.6a1.4 1.4 0 0 0 1.4-1.4V8.2a1.4 1.4 0 0 0-1.4-1.4h-1.3" />
    </svg>
  );
}
