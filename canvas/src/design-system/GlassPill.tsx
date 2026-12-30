// 封装 Apple Liquid Glass 悬浮胶囊容器与交互按钮原语。
import type { HitRegionGlassStyle } from "@bridge/types";
import type { CSSProperties, MouseEventHandler, ReactNode } from "react";

/** 悬浮胶囊尺寸档位联合类型。 */
export type GlassPillSize = "sm" | "md" | "lg";

/** 悬浮胶囊语义色调联合类型。 */
export type GlassPillTone =
  | "default"
  | "accent"
  | "accent-solid"
  | "success"
  | "warning"
  | "danger";

/** 悬浮胶囊容器或按钮组件属性定义。 */
export interface GlassPillProps {
  size?: GlassPillSize;
  tone?: GlassPillTone;
  hitRegion?: boolean;
  hitId?: string;
  cornerRadius?: number;
  glassStyle?: HitRegionGlassStyle;
  disabled?: boolean;
  ariaLabel?: string;
  ariaHidden?: boolean;
  ariaPressed?: boolean;
  overlayExiting?: string;
  title?: string;
  className?: string;
  style?: CSSProperties;
  onClick?: MouseEventHandler<HTMLButtonElement>;
  children: ReactNode;
}

/** 将胶囊尺寸档位映射为符合同心几何规范的内边距与高度样式类。 */
function resolvePillSizeClass(size: GlassPillSize): string {
  switch (size) {
    case "sm":
      return "min-h-[18px] px-[7px] py-[2px] text-[11px] leading-[14px] font-medium";
    case "md":
      return "min-h-[28px] px-3 py-1.5 text-[12px] leading-[16px] font-medium";
    case "lg":
      return "min-h-[48px] px-4 py-2.5 text-[13px] leading-[18px] font-medium";
  }
}

/** 将胶囊语义色调映射为对应的背景与前景样式类。 */
function resolvePillToneClass(tone: GlassPillTone): string {
  switch (tone) {
    case "accent":
      return "sd-pill-accent-tint";
    case "accent-solid":
      return "sd-pill-accent-solid";
    case "success":
      return "sd-pill-success-tint";
    case "warning":
      return "sd-pill-warning-tint";
    case "danger":
      return "sd-pill-danger-tint";
    case "default":
      return "";
  }
}

/** 组合胶囊原语尺寸、语义色调、交互状态与自定义扩展类名。 */
function buildPillClassName(
  size: GlassPillSize,
  tone: GlassPillTone,
  interactive: boolean,
  disabled: boolean,
  className?: string,
): string {
  return [
    "sd-glass-pill inline-flex items-center justify-center gap-1.5",
    resolvePillSizeClass(size),
    resolvePillToneClass(tone),
    interactive ? "sd-glass-pill--interactive" : "",
    disabled ? "opacity-50 cursor-not-allowed" : "",
    className ?? "",
  ]
    .filter(Boolean)
    .join(" ");
}

/** 组装胶囊原语跨按钮与容器形态复用的无障碍与原生热区属性集合。 */
function buildPillSharedProps(props: GlassPillProps, mergedClassName: string) {
  const hitRegion = props.hitRegion === true;
  return {
    className: mergedClassName,
    style: props.style,
    "aria-label": props.ariaHidden === true ? undefined : props.ariaLabel,
    "aria-hidden": props.ariaHidden === true ? true : undefined,
    "data-overlay-exiting": props.overlayExiting,
    title: props.title,
    "data-hit-region": hitRegion ? "true" : undefined,
    "data-hit-id": hitRegion ? props.hitId : undefined,
    "data-corner-radius":
      hitRegion && props.cornerRadius !== undefined ? String(props.cornerRadius) : undefined,
    "data-glass-style": hitRegion ? props.glassStyle : undefined,
  };
}

/** 渲染支持静态胶囊展示与可点击交互按钮双态的 Floating Pill Glass 原语。 */
export function GlassPill(props: GlassPillProps) {
  const { size = "md", tone = "default", disabled = false, ariaPressed, onClick, children } = props;
  const mergedClassName = buildPillClassName(
    size,
    tone,
    onClick !== undefined,
    disabled,
    props.className,
  );
  const sharedProps = buildPillSharedProps(props, mergedClassName);

  if (onClick !== undefined) {
    return (
      <button
        type="button"
        {...sharedProps}
        disabled={disabled}
        aria-pressed={ariaPressed}
        onClick={onClick}
      >
        {children}
      </button>
    );
  }
  return <div {...sharedProps}>{children}</div>;
}
