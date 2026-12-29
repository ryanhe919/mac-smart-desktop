// 渲染全透明桌面与 HUD 双态 Apple Liquid Glass 画布并协调点击穿透热区同步。
import type {
  BridgeClient,
  BridgeMode,
  MockBridgeControls,
  StateSnapshot,
  ThemeState,
  WindowMode,
} from "@bridge/types";
import { GlassPill } from "@design-system/GlassPill";
import { GlassSurface } from "@design-system/GlassSurface";
import { RefreshIcon, SparklesIcon } from "@design-system/Icons";
import { useHitRegionSync } from "@layout/hitRegionSync";
import { useDesktopState } from "@store/useDesktopState";
import { type CSSProperties, useEffect, useMemo, useRef } from "react";
import { MockPreviewBar } from "./MockPreviewBar";
import { WidgetVerificationCard } from "./WidgetVerificationCard";
import {
  APPEARANCE_LABELS,
  BRIDGE_MODE_LABELS,
  CANVAS_CONSTANTS,
  WALLPAPER_TONE_LABELS,
  WINDOW_MODE_LABELS,
} from "./constants";

/** 画布根组件可选依赖注入属性定义。 */
export interface AppProps {
  bridgeClient?: BridgeClient;
}

/** 顶部 Regular Liquid Glass 实时状态条组件属性定义。 */
interface LiveStatusBarProps {
  windowMode: WindowMode;
  theme: ThemeState;
  bridgeMode: BridgeMode;
  isRefreshing: boolean;
  onRefresh: () => void;
}

/** 已加载快照后的桌面内容层属性定义。 */
interface DesktopCanvasContentProps {
  snapshot: StateSnapshot;
  bridgeMode: BridgeMode;
  mockControls?: MockBridgeControls;
  pendingWidgetIds: ReadonlySet<string>;
  isRefreshingSignals: boolean;
  onToggleLock: (widgetId: string) => void;
  onDismissHUD: () => void;
  onRefreshSignals: () => void;
}

/** 渲染实时同步的外观、壁纸亮度、强调色与无障碍状态信息段。 */
function ThemeTelemetryStrip({ theme }: { theme: ThemeState }) {
  const luminanceText = theme.wallpaperLuminance.toFixed(CANVAS_CONSTANTS.LUMINANCE_DECIMALS);
  return (
    <div className="flex items-center gap-1.5 text-[11px] leading-[14px] sd-text-secondary">
      <span>{APPEARANCE_LABELS[theme.appearance]}</span>
      <span>{WALLPAPER_TONE_LABELS[theme.wallpaperTone]}</span>
      <span className="sd-mono-tabular">L {luminanceText}</span>
      <span
        className="h-2.5 w-2.5 shrink-0 rounded-full border border-white/30"
        style={{ backgroundColor: "var(--sd-accent)" }}
        title={theme.accentColor}
      />
      {theme.reducedTransparency ? (
        <GlassPill size="sm" tone="warning">
          {CANVAS_CONSTANTS.REDUCED_TRANSPARENCY_LABEL}
        </GlassPill>
      ) : null}
      {theme.reducedMotion ? (
        <GlassPill size="sm" tone="default">
          {CANVAS_CONSTANTS.REDUCED_MOTION_LABEL}
        </GlassPill>
      ) : null}
    </div>
  );
}

/** 渲染顶部实时同步窗口模式、主题参数与刷新动作的 Regular Liquid Glass 状态条。 */
function LiveStatusBar({
  windowMode,
  theme,
  bridgeMode,
  isRefreshing,
  onRefresh,
}: LiveStatusBarProps) {
  const modeDotColor = windowMode === "hud" ? "var(--sd-accent)" : "var(--sd-success)";

  return (
    <GlassSurface
      tier="regular"
      hitRegion={true}
      ariaLabel={CANVAS_CONSTANTS.APP_TITLE}
      className="pointer-events-auto flex items-center gap-2.5 px-3.5 py-2"
    >
      <div className="flex items-center gap-1.5">
        <span className="h-2 w-2 shrink-0 rounded-full" style={{ backgroundColor: modeDotColor }} />
        <span className="text-[12px] leading-[16px] font-semibold sd-text-primary">
          {WINDOW_MODE_LABELS[windowMode]}
        </span>
      </div>
      <span className="text-[11px] sd-text-secondary">·</span>
      <ThemeTelemetryStrip theme={theme} />
      <span className="text-[11px] sd-text-secondary">·</span>
      <span className="text-[11px] leading-[14px] sd-text-secondary">
        {BRIDGE_MODE_LABELS[bridgeMode]}
      </span>
      <GlassPill
        size="sm"
        tone="default"
        disabled={isRefreshing}
        ariaLabel={CANVAS_CONSTANTS.REFRESH_SIGNALS_LABEL}
        className="min-h-[28px] px-2.5"
        onClick={onRefresh}
      >
        <RefreshIcon size={12} className="sd-text-secondary" />
        <span>
          {isRefreshing
            ? CANVAS_CONSTANTS.REFRESHING_SIGNALS_LABEL
            : CANVAS_CONSTANTS.REFRESH_SIGNALS_LABEL}
        </span>
      </GlassPill>
    </GlassSurface>
  );
}

/** 渲染 HUD 态底部 Floating Pill Glass 控制条与快捷退出按钮。 */
function HudFloatingBar({ visible, onDismiss }: { visible: boolean; onDismiss: () => void }) {
  const visibilityClass = visible
    ? "sd-hud-bar sd-hud-bar--visible"
    : "sd-hud-bar sd-hud-bar--hidden";
  return (
    <GlassPill
      size="lg"
      hitRegion={visible}
      ariaLabel={CANVAS_CONSTANTS.HUD_PROMPT_HINT}
      className={`pointer-events-auto w-full max-w-[560px] justify-between gap-3 ${visibilityClass}`}
    >
      <div className="flex min-w-0 items-center gap-2">
        <SparklesIcon size={16} className="shrink-0 text-[var(--sd-accent)]" />
        <span className="sd-truncate text-[13px] leading-[18px] sd-text-primary">
          {CANVAS_CONSTANTS.HUD_PROMPT_HINT}
        </span>
      </div>
      <GlassPill
        size="md"
        tone="accent-solid"
        ariaLabel={CANVAS_CONSTANTS.HUD_DISMISS_LABEL}
        className="min-h-[32px] shrink-0 px-3.5"
        onClick={onDismiss}
      >
        <span>{CANVAS_CONSTANTS.HUD_DISMISS_LABEL}</span>
        <span className="sd-mono-tabular text-[11px] opacity-85">Esc</span>
      </GlassPill>
    </GlassPill>
  );
}

/** 根据当前快照计算用于驱动点击穿透热区重采样的结构指纹键。 */
function buildCanvasSyncKey(snapshot: StateSnapshot | null): string {
  if (snapshot === null) {
    return "empty";
  }
  const widgetKey = snapshot.widgets
    .map(
      (item) =>
        `${item.id}:${item.grid.x},${item.grid.y},${item.grid.w},${item.grid.h}:${item.locked}`,
    )
    .join("|");
  return `${snapshot.windowMode}|${widgetKey}|${snapshot.theme.reducedTransparency}`;
}

/** 根据网格配置生成画布主网格布局 CSS 样式对象。 */
function buildGridStyle(snapshot: StateSnapshot): CSSProperties {
  return {
    display: "grid",
    gridTemplateColumns: `repeat(${snapshot.grid.columns}, minmax(0, 1fr))`,
    gridTemplateRows: `repeat(${snapshot.grid.rows}, minmax(0, 1fr))`,
    gap: `${snapshot.grid.cellGapPx}px`,
    padding: `${snapshot.grid.safePaddingPx}px`,
  };
}

/** 在 HUD 浮现态下监听 Escape 快捷键以退回桌面层的辅助 Hook。 */
function useHudEscapeDismiss(isHudMode: boolean, dismissHUD: () => Promise<void>): void {
  useEffect(() => {
    if (!isHudMode) {
      return undefined;
    }
    const handleKeyDown = (event: KeyboardEvent): void => {
      if (event.key === CANVAS_CONSTANTS.HUD_DISMISS_KEY) {
        void dismissHUD();
      }
    };
    window.addEventListener("keydown", handleKeyDown);
    return () => {
      window.removeEventListener("keydown", handleKeyDown);
    };
  }, [isHudMode, dismissHUD]);
}

/** 渲染视口底部居中悬浮的 HUD 控制胶囊与浏览器 Mock 预览条。 */
function BottomFloatingDock({
  snapshot,
  mockControls,
  onDismissHUD,
}: {
  snapshot: StateSnapshot;
  mockControls?: MockBridgeControls;
  onDismissHUD: () => void;
}) {
  const isHudMode = snapshot.windowMode === "hud";
  return (
    <div
      className="pointer-events-none fixed inset-x-0 z-30 flex flex-col items-center px-6"
      style={{
        bottom: `${CANVAS_CONSTANTS.PREVIEW_BOTTOM_OFFSET_PX}px`,
        gap: `${CANVAS_CONSTANTS.PREVIEW_STACK_GAP_PX}px`,
      }}
    >
      {isHudMode ? <HudFloatingBar visible={isHudMode} onDismiss={onDismissHUD} /> : null}
      {mockControls !== undefined ? (
        <MockPreviewBar
          theme={snapshot.theme}
          windowMode={snapshot.windowMode}
          controls={mockControls}
        />
      ) : null}
    </div>
  );
}

/** 渲染已加载权威状态快照后的双态遮罩、状态条、组件网格与底部控制层。 */
function DesktopCanvasContent(props: DesktopCanvasContentProps) {
  const { snapshot, bridgeMode, mockControls, pendingWidgetIds, isRefreshingSignals } = props;
  const isHudMode = snapshot.windowMode === "hud";
  return (
    <>
      {isHudMode ? (
        <button
          type="button"
          aria-label={CANVAS_CONSTANTS.HUD_DISMISS_LABEL}
          className="sd-hud-backdrop fixed inset-0 z-10 cursor-default border-0 p-0"
          onClick={props.onDismissHUD}
        />
      ) : null}
      <div
        className="pointer-events-none fixed inset-x-0 z-30 flex justify-center px-6"
        style={{ top: `${CANVAS_CONSTANTS.PREVIEW_TOP_OFFSET_PX}px` }}
      >
        <LiveStatusBar
          windowMode={snapshot.windowMode}
          theme={snapshot.theme}
          bridgeMode={bridgeMode}
          isRefreshing={isRefreshingSignals}
          onRefresh={props.onRefreshSignals}
        />
      </div>
      <main
        className="pointer-events-none relative z-20 h-full w-full"
        style={buildGridStyle(snapshot)}
      >
        {snapshot.widgets.map((widget) => (
          <WidgetVerificationCard
            key={widget.id}
            widget={widget}
            signals={snapshot.signals}
            isPending={pendingWidgetIds.has(widget.id)}
            onToggleLock={props.onToggleLock}
          />
        ))}
      </main>
      <BottomFloatingDock
        snapshot={snapshot}
        {...(mockControls === undefined ? {} : { mockControls })}
        onDismissHUD={props.onDismissHUD}
      />
    </>
  );
}

/** 渲染等待快照加载或异常时的轻量占位胶囊。 */
function LoadingFallbackView({ text }: { text: string }) {
  return (
    <main className="flex h-full w-full items-center justify-center bg-transparent">
      <GlassPill size="md" hitRegion={true}>
        <span className="text-[12px] leading-[16px] sd-text-secondary">{text}</span>
      </GlassPill>
    </main>
  );
}

/** SmartDesktop Web 画布顶层应用组件，保持唯一常驻容器以稳定绑定热区监听器。 */
export function App({ bridgeClient }: AppProps) {
  const canvasRef = useRef<HTMLDivElement | null>(null);
  const state = useDesktopState(bridgeClient);
  const syncKey = useMemo(() => buildCanvasSyncKey(state.snapshot), [state.snapshot]);

  useHitRegionSync(canvasRef, state.reportHitRegions, syncKey);
  useHudEscapeDismiss(state.snapshot?.windowMode === "hud", state.dismissHUD);

  const fallbackText =
    state.errorMessage ??
    (state.isLoading ? CANVAS_CONSTANTS.LOADING_TEXT : CANVAS_CONSTANTS.EMPTY_WIDGETS_TEXT);

  return (
    <div
      ref={canvasRef}
      data-window-mode={state.snapshot?.windowMode ?? "desktop"}
      className="relative h-screen w-screen overflow-hidden bg-transparent"
    >
      {state.snapshot === null ? (
        <LoadingFallbackView text={fallbackText} />
      ) : (
        <DesktopCanvasContent
          snapshot={state.snapshot}
          bridgeMode={state.bridgeMode}
          {...(state.mockControls === undefined ? {} : { mockControls: state.mockControls })}
          pendingWidgetIds={state.pendingWidgetIds}
          isRefreshingSignals={state.isRefreshingSignals}
          onToggleLock={(widgetId) => void state.toggleWidgetLock(widgetId)}
          onDismissHUD={() => void state.dismissHUD()}
          onRefreshSignals={() => void state.refreshSignals()}
        />
      )}
    </div>
  );
}
