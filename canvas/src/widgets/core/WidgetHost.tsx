// 通用小组件宿主容器，统一承载液态玻璃外壳、M1-M7 微动效、迷你胶囊折叠、插件反转调参与编辑控件。
import type {
  GridConfig,
  GridRect,
  PluginGetLogsParams,
  PluginGetLogsResult,
  PluginInvokeCommandParams,
  PluginInvokeCommandResult,
  PluginRollbackParams,
  PluginSignalsMap,
  PluginUpdateConfigParams,
  RustPluginSummary,
  SafeAction,
  SignalsMap,
  ThemeState,
  WidgetInstance,
} from "@bridge/types";
import { resolveWidgetAppearance } from "@design-system/widgetAppearance";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import { useWidgetLayoutMotion } from "@layout/useWidgetLayoutMotion";
import type { AppearancePreviewEntry } from "@store/appearanceMutations";
import type { SandboxPointerEvent } from "@widgets/sandbox/SandboxWidgetHost";
import { DEFAULT_SANDBOX_THEME } from "@widgets/sandbox/constants";
import { hasEmbeddedSandboxTitle } from "@widgets/sandbox/sandboxDocument";
import {
  type MouseEventHandler,
  type RefObject,
  useCallback,
  useEffect,
  useLayoutEffect,
  useMemo,
  useRef,
  useState,
} from "react";
import type { WidgetActionContext } from "./BaseWidgetTemplate";
import {
  buildShellClassName,
  buildShellStyle,
  buildSurfaceEnterStyle,
  resolveWidgetColors,
  resolveWidgetPresentation,
} from "./WidgetHostPresentation";
import { WidgetHostSurface, ZenPillCollapsedSurface } from "./WidgetHostSurface";
import type { WidgetRegistry } from "./WidgetRegistry";
import { WIDGET_CORE_CONSTANTS } from "./constants";
import { useCardFlipTransition, useInternalMicroTilt } from "./useCardFlipAndTilt";
import { useWidgetGestures } from "./useWidgetGestures";
import { useWidgetImageDrop } from "./useWidgetImageDrop";

/** 右键菜单展开锚点视口坐标与可选命中的行级条目标识。 */
export interface ContextMenuAnchor {
  x: number;
  y: number;
  targetItemId?: string;
}

/** M7 聚光环焦点模式枚举类型。 */
export type WidgetSpotlightMode = "focused" | "dimmed";

/** 通用小组件宿主组件属性契约。 */
export interface WidgetHostProps {
  widget: WidgetInstance;
  allWidgets: readonly WidgetInstance[];
  grid: GridConfig;
  gridContainerRef: RefObject<HTMLElement | null>;
  signals: SignalsMap;
  plugins?: readonly RustPluginSummary[];
  pluginSignals?: PluginSignalsMap;
  isPluginPending?: boolean;
  theme?: ThemeState;
  appearancePreview?: AppearancePreviewEntry;
  registry: WidgetRegistry;
  isEditing: boolean;
  isPending: boolean;
  isFlippedToBack?: boolean;
  isCollapsed?: boolean;
  spotlightMode?: WidgetSpotlightMode;
  onToggleLock: (widgetId: string) => void;
  onToggleCollapse?: (widgetId: string) => void;
  onOpenStyleStudio?: (widgetId: string) => void;
  onOpenPluginInspector?: (widgetId: string) => void;
  onOpenSecurityReview?: (widgetId: string, pluginId: string) => void;
  onCloseCardBack?: () => void;
  onDiagnosePluginWithAI?: (widgetId: string, plugin: RustPluginSummary) => void;
  onDropBackdropImage?: (widgetId: string, file: File) => void;
  onApprovePlugin?: (pluginId: string) => Promise<void>;
  onSetPluginEnabled?: (pluginId: string, enabled: boolean) => Promise<void>;
  onRemovePlugin?: (pluginId: string) => Promise<void>;
  onInvokePluginCommand?: (params: PluginInvokeCommandParams) => Promise<PluginInvokeCommandResult>;
  onUpdatePluginConfig?: (params: PluginUpdateConfigParams) => Promise<boolean>;
  onGetPluginLogs?: (params: PluginGetLogsParams) => Promise<PluginGetLogsResult | null>;
  onRollbackPlugin?: (params: PluginRollbackParams) => Promise<boolean>;
  onOpenContextMenu: (widgetId: string, anchor: ContextMenuAnchor) => void;
  onTweakPrompt?: (widgetId: string) => void;
  onInvokeAction: (widgetId: string, action: SafeAction) => Promise<unknown>;
  onUpdateState: (widgetId: string, statePatch: Record<string, unknown>) => Promise<unknown>;
  onRefreshSignals: () => Promise<void>;
  onCommitPlacement: (widgetId: string, grid: GridRect, locked: boolean) => void;
  onSnapPreviewChange: (preview: GridRect | null) => void;
  onHoverChange?: (widgetId: string, isHovered: boolean) => void;
  onSyncHitRegions: () => void;
  onSetDragging: (isDragging: boolean) => void;
  onNotifyToast: (message: string) => void;
}

/** 管理桌面常态小组件指针悬浮状态并在变更后立即同步原生热区。 */
function useDesktopHoverState(
  widgetId: string,
  isEditing: boolean,
  isInteracting: boolean,
  onHoverChange: ((widgetId: string, isHovered: boolean) => void) | undefined,
  onSyncHitRegions: () => void,
): {
  isDesktopHovered: boolean;
  handleMouseEnter: MouseEventHandler<HTMLDivElement>;
  handleMouseLeave: MouseEventHandler<HTMLDivElement>;
} {
  const [isHovered, setIsHovered] = useState<boolean>(false);
  const prevEffectiveRef = useRef<boolean>(false);
  const isDesktopHovered = isHovered && !isEditing && !isInteracting;

  useEffect(() => {
    if (isEditing || isInteracting) {
      setIsHovered(false);
    }
  }, [isEditing, isInteracting]);

  useLayoutEffect(() => {
    if (prevEffectiveRef.current === isDesktopHovered) {
      return;
    }
    prevEffectiveRef.current = isDesktopHovered;
    if (onHoverChange !== undefined) {
      onHoverChange(widgetId, isDesktopHovered);
    } else {
      onSyncHitRegions();
    }
  }, [isDesktopHovered, widgetId, onHoverChange, onSyncHitRegions]);

  const handleMouseEnter = useCallback(() => {
    if (!isEditing && !isInteracting) {
      setIsHovered(true);
    }
  }, [isEditing, isInteracting]);
  const handleMouseLeave = useCallback(() => setIsHovered(false), []);
  return { isDesktopHovered, handleMouseEnter, handleMouseLeave };
}

/** 构造绑定当前小组件标识的模板动作与持久化回调上下文。 */
function useWidgetActionContext(props: WidgetHostProps): WidgetActionContext {
  const { widget, signals, onInvokeAction, onUpdateState, onRefreshSignals, onNotifyToast } = props;
  return useMemo(
    () => ({
      widget,
      signals,
      invokeAction: (action) => onInvokeAction(widget.id, action),
      updateState: (statePatch) => onUpdateState(widget.id, statePatch),
      refreshSignals: onRefreshSignals,
      onNotifyToast,
    }),
    [widget, signals, onInvokeAction, onUpdateState, onRefreshSignals, onNotifyToast],
  );
}

/** 驱动单个小组件宿主的手势、布局动效、悬浮、图片拖放、M2 微倾与 M6 翻转聚合控制器 Hook。 */
function useWidgetHostInteractions(
  props: WidgetHostProps,
  resolvedTheme: ThemeState,
  cardRef: RefObject<HTMLDivElement | null>,
  motionRef: RefObject<HTMLDivElement | null>,
  contentRef: RefObject<HTMLDivElement | null>,
) {
  const { widget, isEditing } = props;
  const gestures = useWidgetGestures({
    widget,
    allWidgets: props.allWidgets,
    grid: props.grid,
    gridContainerRef: props.gridContainerRef,
    cardRef,
    isEditing,
    onSyncHitRegions: props.onSyncHitRegions,
    onSetDragging: props.onSetDragging,
    onSnapPreviewChange: props.onSnapPreviewChange,
    onCommitPlacement: props.onCommitPlacement,
    onNotifyToast: props.onNotifyToast,
  });
  const layoutMotion = useWidgetLayoutMotion({
    grid: widget.grid,
    gridContainerRef: props.gridContainerRef,
    shellRef: cardRef,
    motionRef,
    contentRef,
    isInteracting: gestures.isInteracting,
    isResizing: gestures.isResizing,
    dragOffset: gestures.dragOffset,
    resizeSize: gestures.resizeSize,
    reducedMotion: resolvedTheme.reducedMotion,
    onSyncHitRegions: props.onSyncHitRegions,
    onSetDragging: props.onSetDragging,
  });
  const hover = useDesktopHoverState(
    widget.id,
    isEditing,
    gestures.isInteracting,
    props.onHoverChange,
    props.onSyncHitRegions,
  );
  const imageDrop = useWidgetImageDrop(widget.id, props.onDropBackdropImage, props.onNotifyToast);
  const flip = useCardFlipTransition(
    props.isFlippedToBack === true,
    resolvedTheme.reducedMotion,
    props.onSyncHitRegions,
  );
  const tiltEnabled =
    !isEditing &&
    !gestures.isInteracting &&
    !flip.isFlipping &&
    !flip.showBackFace &&
    props.isCollapsed !== true &&
    !resolvedTheme.reducedMotion;
  const tilt = useInternalMicroTilt(contentRef, tiltEnabled);
  return { gestures, layoutMotion, hover, imageDrop, flip, tilt };
}

/** 构造小组件模板、外观解析与绑定插件的派生视图参数对象。 */
function useResolvedWidgetCore(
  props: WidgetHostProps,
  resolvedTheme: ThemeState,
  isInteracting: boolean,
) {
  const { widget, registry, appearancePreview } = props;
  const template =
    widget.renderMode === "schema" ? registry.resolve(widget.spec.template) : undefined;
  const { tintHex, accentHex } = resolveWidgetColors(widget, template);
  const effectiveAppearance =
    appearancePreview !== undefined ? appearancePreview.appearance : (widget.appearance ?? null);
  const resolvedAppearance = useMemo(
    () =>
      resolveWidgetAppearance({
        appearance: effectiveAppearance,
        theme: resolvedTheme,
        templateDefaultTint: tintHex,
        templateDefaultAccent: accentHex,
        isDragging: isInteracting,
      }),
    [effectiveAppearance, resolvedTheme, tintHex, accentHex, isInteracting],
  );
  const sandboxHtml = widget.renderMode === "sandbox" ? widget.sandbox.html : null;
  const embeddedTitle = useMemo(
    () => (sandboxHtml === null ? false : hasEmbeddedSandboxTitle(sandboxHtml, widget.title)),
    [sandboxHtml, widget.title],
  );
  const boundPlugin =
    widget.pluginId !== undefined && widget.pluginId !== null
      ? props.plugins?.find((item) => item.id === widget.pluginId)
      : undefined;
  return { template, resolvedAppearance, embeddedTitle, boundPlugin };
}

/** 汇总小组件宿主所需的模板、外观解析模型、去重标题、插件绑定与交互句柄。 */
function useWidgetHostModel(
  props: WidgetHostProps,
  cardRef: RefObject<HTMLDivElement | null>,
  motionRef: RefObject<HTMLDivElement | null>,
  contentRef: RefObject<HTMLDivElement | null>,
) {
  const [sandboxPointer, setSandboxPointer] = useState<SandboxPointerEvent | null>(null);
  const resolvedTheme = props.theme ?? DEFAULT_SANDBOX_THEME;
  const actionContext = useWidgetActionContext(props);
  const interactions = useWidgetHostInteractions(
    props,
    resolvedTheme,
    cardRef,
    motionRef,
    contentRef,
  );
  const core = useResolvedWidgetCore(props, resolvedTheme, interactions.gestures.isInteracting);
  const presentation = resolveWidgetPresentation({
    widget: props.widget,
    template: core.template,
    actionContext,
    theme: resolvedTheme,
    appearanceSync: core.resolvedAppearance.sandboxSync,
    showEyebrow: core.resolvedAppearance.showEyebrow,
    embeddedTitle: core.embeddedTitle,
    isEditing: props.isEditing,
    isInteracting: interactions.gestures.isInteracting,
    showBackFace: interactions.flip.showBackFace,
    boundPlugin: core.boundPlugin,
    pluginSignals: props.pluginSignals,
    isPluginPending: props.isPluginPending,
    onApprovePlugin: props.onApprovePlugin,
    onSetPluginEnabled: props.onSetPluginEnabled,
    onRemovePlugin: props.onRemovePlugin,
    onInvokePluginCommand: props.onInvokePluginCommand,
    onUpdatePluginConfig: props.onUpdatePluginConfig,
    onGetPluginLogs: props.onGetPluginLogs,
    onRollbackPlugin: props.onRollbackPlugin,
    onOpenSecurityReview:
      props.onOpenSecurityReview === undefined
        ? undefined
        : (pluginId) => props.onOpenSecurityReview?.(props.widget.id, pluginId),
    onDiagnoseWithAI:
      props.onDiagnosePluginWithAI === undefined
        ? undefined
        : (plugin) => props.onDiagnosePluginWithAI?.(props.widget.id, plugin),
    onFlipBack: props.onCloseCardBack,
    onToggleCollapse:
      props.onToggleCollapse === undefined
        ? undefined
        : () => props.onToggleCollapse?.(props.widget.id),
    onSandboxPointer: setSandboxPointer,
    onSandboxContextMenu: (anchor) => props.onOpenContextMenu(props.widget.id, anchor),
    onTweakPrompt: props.onTweakPrompt,
    onNotifyToast: props.onNotifyToast,
    onInvokeAction: props.onInvokeAction,
    onUpdateState: props.onUpdateState,
  });
  return {
    ...core,
    ...interactions,
    actionContext,
    resolvedTheme,
    sandboxPointer,
    presentation,
    isBlurPreviewing: props.appearancePreview?.isBlurPreviewing === true,
    isFullBleed: core.template?.isFullBleed() ?? false,
    surfaceEnterStyle: buildSurfaceEnterStyle(
      props.widget.grid,
      resolvedTheme.reducedMotion,
      core.resolvedAppearance.hasExplicitAppearance
        ? core.resolvedAppearance.cardCssVars
        : undefined,
    ),
  };
}

/** 渲染无冗余窗口标题栏的 Apple 原生桌面小组件通用宿主外壳。 */
export function WidgetHost(props: WidgetHostProps) {
  const { widget } = props;
  const isCollapsed = props.isCollapsed === true;
  const cardRef = useRef<HTMLDivElement | null>(null);
  const motionRef = useRef<HTMLDivElement | null>(null);
  const contentRef = useRef<HTMLDivElement | null>(null);
  const model = useWidgetHostModel(props, cardRef, motionRef, contentRef);
  const cornerRadius = isCollapsed
    ? WIDGET_CORE_CONSTANTS.ZEN_PILL_CORNER_RADIUS_PX
    : model.resolvedAppearance.cornerRadiusPx;

  return (
    <div
      ref={cardRef}
      data-widget-id={widget.id}
      data-locked={String(widget.locked)}
      data-collapsed={isCollapsed ? "true" : undefined}
      data-spotlight={props.spotlightMode}
      data-flipping={model.flip.isFlipping ? "true" : undefined}
      data-active-layer={model.tilt.isActiveLayer || model.flip.isFlipping ? "true" : undefined}
      data-hit-region="true"
      data-hit-untransformed={
        model.flip.isFlipping ? LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE : undefined
      }
      data-hit-id={widget.id}
      data-corner-radius={String(cornerRadius)}
      data-glass-style={model.resolvedAppearance.hitGlassStyle}
      data-tint-color={model.resolvedAppearance.hitTintColor ?? undefined}
      data-hovered={String(model.hover.isDesktopHovered)}
      className={buildShellClassName(
        model.gestures.isInteracting,
        model.layoutMotion.isAnimating,
        isCollapsed,
      )}
      style={buildShellStyle(widget.grid, model.gestures.dragOffset, model.gestures.resizeSize)}
      onMouseEnter={model.hover.handleMouseEnter}
      onMouseLeave={model.hover.handleMouseLeave}
    >
      {isCollapsed ? (
        <ZenPillCollapsedSurface
          props={props}
          template={model.template}
          boundPlugin={model.boundPlugin}
          resolvedAppearance={model.resolvedAppearance}
          resolvedTheme={model.resolvedTheme}
          isBlurPreviewing={model.isBlurPreviewing}
          surfaceEnterStyle={model.surfaceEnterStyle}
          gestures={model.gestures}
          isDesktopHovered={model.hover.isDesktopHovered}
        />
      ) : (
        <WidgetHostSurface
          props={props}
          template={model.template}
          boundPlugin={model.boundPlugin}
          actionContext={model.actionContext}
          presentation={model.presentation}
          resolvedAppearance={model.resolvedAppearance}
          isBlurPreviewing={model.isBlurPreviewing}
          resolvedTheme={model.resolvedTheme}
          isFullBleed={model.isFullBleed}
          surfaceEnterStyle={model.surfaceEnterStyle}
          gestures={model.gestures}
          layoutMotion={model.layoutMotion}
          imageDrop={model.imageDrop}
          flip={model.flip}
          isDesktopHovered={model.hover.isDesktopHovered}
          sandboxPointer={model.sandboxPointer}
          onPointerTilt={model.tilt.handlePointerTilt}
          motionRef={motionRef}
          contentRef={contentRef}
        />
      )}
    </div>
  );
}
