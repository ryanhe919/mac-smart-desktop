// 封装小组件宿主所需的悬浮热区、手势动效、外观解析、插件绑定与内容展示聚合 Hook。
import type { ThemeState } from "@bridge/types";
import type { ExternalPointerHandler } from "@design-system/GlassSurface";
import { resolveWidgetAppearance } from "@design-system/widgetAppearance";
import { useWidgetLayoutMotion } from "@layout/useWidgetLayoutMotion";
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
import type { WidgetHostProps } from "./WidgetHost";
import {
  buildSurfaceEnterStyle,
  resolveWidgetColors,
  resolveWidgetPresentation,
} from "./WidgetHostPresentation";
import { useCardFlipTransition, useInternalMicroTilt } from "./useCardFlipAndTilt";
import { useWidgetGestures } from "./useWidgetGestures";
import { useWidgetImageDrop } from "./useWidgetImageDrop";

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

/** 驱动单个小组件的拖拽、缩放手势与 FLIP 网格布局动效控制 Hook。 */
function useWidgetSpatialMotion(
  props: WidgetHostProps,
  reducedMotion: boolean,
  cardRef: RefObject<HTMLDivElement | null>,
  motionRef: RefObject<HTMLDivElement | null>,
  contentRef: RefObject<HTMLDivElement | null>,
) {
  const gestures = useWidgetGestures({
    widget: props.widget,
    allWidgets: props.allWidgets,
    grid: props.grid,
    gridContainerRef: props.gridContainerRef,
    cardRef,
    isEditing: props.isEditing,
    onSyncHitRegions: props.onSyncHitRegions,
    onSetDragging: props.onSetDragging,
    onSnapPreviewChange: props.onSnapPreviewChange,
    onCommitPlacement: props.onCommitPlacement,
    onNotifyToast: props.onNotifyToast,
  });
  const layoutMotion = useWidgetLayoutMotion({
    grid: props.widget.grid,
    gridContainerRef: props.gridContainerRef,
    shellRef: cardRef,
    motionRef,
    contentRef,
    isInteracting: gestures.isInteracting,
    isResizing: gestures.isResizing,
    dragOffset: gestures.dragOffset,
    resizeSize: gestures.resizeSize,
    reducedMotion,
    onSyncHitRegions: props.onSyncHitRegions,
    onSetDragging: props.onSetDragging,
  });
  return { gestures, layoutMotion };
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
  const { gestures, layoutMotion } = useWidgetSpatialMotion(
    props,
    resolvedTheme.reducedMotion,
    cardRef,
    motionRef,
    contentRef,
  );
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

/** 拼装传入小组件顶标与主体展示解析器的回调参数映射表。 */
function buildPresentationCallbacks(
  props: WidgetHostProps,
  onSandboxPointer: (pointer: SandboxPointerEvent) => void,
) {
  return {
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
        : (pluginId: string) => props.onOpenSecurityReview?.(props.widget.id, pluginId),
    onDiagnoseWithAI:
      props.onDiagnosePluginWithAI === undefined
        ? undefined
        : (plugin: Parameters<NonNullable<WidgetHostProps["onDiagnosePluginWithAI"]>>[1]) =>
            props.onDiagnosePluginWithAI?.(props.widget.id, plugin),
    onFlipBack: props.onCloseCardBack,
    onToggleCollapse:
      props.onToggleCollapse === undefined
        ? undefined
        : () => props.onToggleCollapse?.(props.widget.id),
    onSandboxPointer,
    onSandboxContextMenu: (anchor: { x: number; y: number }) =>
      props.onOpenContextMenu(props.widget.id, anchor),
    onTweakPrompt: props.onTweakPrompt,
    onNotifyToast: props.onNotifyToast,
    onInvokeAction: props.onInvokeAction,
    onUpdateState: props.onUpdateState,
  };
}

/** 汇总小组件宿主所需的模板、外观解析模型、去重标题、插件绑定与交互句柄。 */
export function useWidgetHostModel(
  props: WidgetHostProps,
  cardRef: RefObject<HTMLDivElement | null>,
  motionRef: RefObject<HTMLDivElement | null>,
  contentRef: RefObject<HTMLDivElement | null>,
) {
  const externalPointerHandlerRef = useRef<ExternalPointerHandler | null>(null);
  const handleSandboxPointer = useCallback((pointer: SandboxPointerEvent): void => {
    externalPointerHandlerRef.current?.(pointer);
  }, []);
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
    ...buildPresentationCallbacks(props, handleSandboxPointer),
  });
  return {
    ...core,
    ...interactions,
    actionContext,
    resolvedTheme,
    externalPointerHandlerRef,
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
