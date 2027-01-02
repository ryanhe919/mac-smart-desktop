// 仅在浏览器独立 Mock 模式下呈现的主题外观、壁纸色调与双态切换预览胶囊。
import { MOCK_THEME_DEFAULTS } from "@bridge/constants";
import type { MockBridgeControls, ThemeState, WallpaperTone, WindowMode } from "@bridge/types";
import { GlassPill } from "@design-system/GlassPill";
import {
  APPEARANCE_LABELS,
  CANVAS_CONSTANTS,
  WALLPAPER_TONE_LABELS,
  WINDOW_MODE_LABELS,
} from "./constants";

/** 浏览器 Mock 预览控制条组件属性定义。 */
export interface MockPreviewBarProps {
  theme: ThemeState;
  windowMode: WindowMode;
  controls: MockBridgeControls;
}

/** 根据壁纸色调分类返回对应的典型相对亮度基准值。 */
function resolveMockLuminance(tone: WallpaperTone): number {
  switch (tone) {
    case "dark":
      return MOCK_THEME_DEFAULTS.LUMINANCE_DARK;
    case "light":
      return MOCK_THEME_DEFAULTS.LUMINANCE_LIGHT;
    case "vibrant":
      return MOCK_THEME_DEFAULTS.LUMINANCE_VIBRANT;
  }
}

/** 依次轮换深壁纸、浅壁纸与高彩壁纸色调预设。 */
function resolveNextWallpaperTone(current: WallpaperTone): WallpaperTone {
  switch (current) {
    case "dark":
      return "light";
    case "light":
      return "vibrant";
    case "vibrant":
      return "dark";
  }
}

/** 构建浏览器 Mock 预览切换按钮对应的全部事件处理函数集合。 */
function createMockToggleHandlers(
  theme: ThemeState,
  windowMode: WindowMode,
  controls: MockBridgeControls,
) {
  return {
    toggleAppearance: (): void => {
      const nextAppearance = theme.appearance === "dark" ? "light" : "dark";
      const nextAccent =
        nextAppearance === "dark"
          ? MOCK_THEME_DEFAULTS.DARK_ACCENT_COLOR
          : MOCK_THEME_DEFAULTS.LIGHT_ACCENT_COLOR;
      controls.setTheme({ appearance: nextAppearance, accentColor: nextAccent });
    },
    cycleWallpaper: (): void => {
      const nextTone = resolveNextWallpaperTone(theme.wallpaperTone);
      controls.setTheme({
        wallpaperTone: nextTone,
        wallpaperLuminance: resolveMockLuminance(nextTone),
      });
    },
    toggleReducedTransparency: (): void => {
      controls.setTheme({ reducedTransparency: !theme.reducedTransparency });
    },
    toggleReducedMotion: (): void => {
      controls.setTheme({ reducedMotion: !theme.reducedMotion });
    },
    toggleWindowMode: (): void => {
      controls.setWindowMode(windowMode === "desktop" ? "hud" : "desktop");
    },
  };
}

/** 渲染仅在非原生浏览器预览时可见的紧凑主题与窗口模式切换胶囊。 */
export function MockPreviewBar({ theme, windowMode, controls }: MockPreviewBarProps) {
  const actions = createMockToggleHandlers(theme, windowMode, controls);

  return (
    <div role="toolbar" aria-label={CANVAS_CONSTANTS.MOCK_PREVIEW_BADGE} className="inline-flex">
      <GlassPill
        size="md"
        hitRegion={true}
        hitId={CANVAS_CONSTANTS.MOCK_BAR_HIT_ID}
        cornerRadius={CANVAS_CONSTANTS.PILL_CORNER_RADIUS_PX}
        glassStyle="regular"
        className="pointer-events-auto flex-nowrap gap-1.5 whitespace-nowrap px-2.5 py-1.5"
      >
        <span className="shrink-0 px-1.5 text-[11px] leading-[14px] font-medium tracking-[0.02em] sd-text-secondary">
          {CANVAS_CONSTANTS.MOCK_PREVIEW_BADGE}
        </span>
        <GlassPill size="sm" tone="default" onClick={actions.toggleAppearance}>
          {APPEARANCE_LABELS[theme.appearance]}
        </GlassPill>
        <GlassPill size="sm" tone="default" onClick={actions.cycleWallpaper}>
          {WALLPAPER_TONE_LABELS[theme.wallpaperTone]}
        </GlassPill>
        <GlassPill
          size="sm"
          tone={theme.reducedTransparency ? "accent-solid" : "default"}
          ariaPressed={theme.reducedTransparency}
          onClick={actions.toggleReducedTransparency}
        >
          {CANVAS_CONSTANTS.REDUCED_TRANSPARENCY_LABEL}
        </GlassPill>
        <GlassPill
          size="sm"
          tone={theme.reducedMotion ? "accent-solid" : "default"}
          ariaPressed={theme.reducedMotion}
          onClick={actions.toggleReducedMotion}
        >
          {CANVAS_CONSTANTS.REDUCED_MOTION_LABEL}
        </GlassPill>
        <GlassPill
          size="sm"
          tone={windowMode === "hud" ? "accent" : "default"}
          ariaPressed={windowMode === "hud"}
          onClick={actions.toggleWindowMode}
        >
          {WINDOW_MODE_LABELS[windowMode]}
        </GlassPill>
      </GlassPill>
    </div>
  );
}
