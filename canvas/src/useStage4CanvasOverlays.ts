// 协调插件参数反转/侧边 Inspector、安全审查浮层、迷你胶囊折叠态、孤儿回收与 AI 修复预填状态。
import type { RustPluginSummary, StateSnapshot } from "@bridge/types";
import type { OpenPluginInspectorState } from "@features/plugin-inspector/PluginInspectorPopover";
import type { OpenPluginReviewState } from "@features/plugin-inspector/PluginSecurityReviewPopover";
import { PLUGIN_INSPECTOR_CONSTANTS } from "@features/plugin-inspector/constants";
import type { PromptPrefillDraft } from "@features/prompt-bar/SmartPromptBar";
import {
  type Dispatch,
  type SetStateAction,
  useCallback,
  useEffect,
  useRef,
  useState,
} from "react";

/** 构造用于「AI 一键诊断修复」的预填修复指令文本。 */
export function buildPluginAiFixPrompt(plugin: RustPluginSummary): string {
  const errorExcerpt = (plugin.lastError ?? plugin.status).trim().slice(0, 260);
  return `请诊断并修复 Rust 插件「${plugin.name}」(pluginId: ${plugin.id}, 状态: ${plugin.status}) 的报错并重新编译运行。错误上下文：${errorExcerpt}`;
}

/** 判断目标小组件与绑定插件是否满足 M6 卡片背面原位翻转调参条件。 */
function canUseCardBackInspector(
  snapshot: StateSnapshot | null,
  widgetId: string,
  plugin: RustPluginSummary,
): boolean {
  const widget = snapshot?.widgets.find((item) => item.id === widgetId);
  if (widget === undefined) {
    return false;
  }
  const fieldCount = plugin.configSchema?.length ?? 0;
  return (
    widget.grid.w >= PLUGIN_INSPECTOR_CONSTANTS.CARD_BACK_MIN_GRID_W &&
    widget.grid.h >= PLUGIN_INSPECTOR_CONSTANTS.CARD_BACK_MIN_GRID_H &&
    fieldCount <= PLUGIN_INSPECTOR_CONSTANTS.CARD_BACK_MAX_FIELDS
  );
}

/** Stage 4 浮层协调器所需的外部状态与互斥关闭依赖集合。 */
export interface Stage4OverlayControllerDeps {
  snapshot: StateSnapshot | null;
  isEditMode: boolean;
  canvasCommandSeq: number;
  modeTransitionSeq: number;
  openPromptForWidget: (widgetId: string) => void;
  closeMenu: () => void;
  closeStyleStudio: () => void;
  closeDrawer: () => void;
  collapseAssistantInHud: () => void;
}

/** Stage 4 画布交互浮层与折叠态控制器返回契约。 */
export interface Stage4CanvasOverlaysHandle {
  flippedWidgetId: string | null;
  pluginInspectorState: OpenPluginInspectorState | null;
  pluginReviewState: OpenPluginReviewState | null;
  collapsedWidgetIds: ReadonlySet<string>;
  prefillDraft: PromptPrefillDraft | null;
  hasOpenPluginOverlay: boolean;
  openPluginInspector(widgetId: string): void;
  openSecurityReview(widgetId: string, pluginId: string): void;
  closePluginOverlays(): void;
  closeCardBack(): void;
  toggleCollapseWidget(widgetId: string): void;
  expandCollapsedWidget(widgetId: string): void;
  diagnosePluginWithAI(widgetId: string, plugin: RustPluginSummary): void;
  consumePrefillDraft(): void;
}

/** 从折叠态集合中剔除已不存在于活跃桌面的组件编号。 */
function pruneCollapsedWidgetSet(
  prev: ReadonlySet<string>,
  activeWidgetIds: ReadonlySet<string>,
): ReadonlySet<string> {
  if (prev.size === 0) {
    return prev;
  }
  let changed = false;
  const next = new Set<string>();
  for (const id of prev) {
    if (activeWidgetIds.has(id)) {
      next.add(id);
    } else {
      changed = true;
    }
  }
  return changed ? next : prev;
}

/** 校验当前翻转背面目标卡片是否仍存在且满足尺寸门槛，否则关闭或切至侧边参数面板。 */
function reconcileFlippedCardState(
  snapshot: StateSnapshot,
  flippedWidgetId: string,
  setFlippedWidgetId: Dispatch<SetStateAction<string | null>>,
  setPluginInspectorState: Dispatch<SetStateAction<OpenPluginInspectorState | null>>,
): void {
  const widget = snapshot.widgets.find((item) => item.id === flippedWidgetId);
  const plugin =
    widget?.pluginId !== undefined && widget.pluginId !== null
      ? snapshot.plugins.find((item) => item.id === widget.pluginId)
      : undefined;
  if (widget === undefined || plugin === undefined) {
    setFlippedWidgetId(null);
    return;
  }
  if (!canUseCardBackInspector(snapshot, flippedWidgetId, plugin)) {
    setFlippedWidgetId(null);
    setPluginInspectorState({ widgetId: flippedWidgetId, pluginId: plugin.id });
  }
}

/** 自动回收已消失组件/插件的孤儿浮层状态，并在已翻转卡缩为 S 尺寸时切至侧边参数面板。 */
function useStage4OrphanCleanup(
  snapshot: StateSnapshot | null,
  flippedWidgetId: string | null,
  pluginInspectorState: OpenPluginInspectorState | null,
  pluginReviewState: OpenPluginReviewState | null,
  setFlippedWidgetId: Dispatch<SetStateAction<string | null>>,
  setPluginInspectorState: Dispatch<SetStateAction<OpenPluginInspectorState | null>>,
  setPluginReviewState: Dispatch<SetStateAction<OpenPluginReviewState | null>>,
  setCollapsedWidgetIds: Dispatch<SetStateAction<ReadonlySet<string>>>,
): void {
  useEffect(() => {
    if (snapshot === null) {
      return;
    }
    const activeWidgetIds = new Set(snapshot.widgets.map((item) => item.id));
    const activePluginIds = new Set(snapshot.plugins.map((item) => item.id));
    if (flippedWidgetId !== null) {
      reconcileFlippedCardState(
        snapshot,
        flippedWidgetId,
        setFlippedWidgetId,
        setPluginInspectorState,
      );
    }
    if (
      pluginInspectorState !== null &&
      (!activeWidgetIds.has(pluginInspectorState.widgetId) ||
        !activePluginIds.has(pluginInspectorState.pluginId))
    ) {
      setPluginInspectorState(null);
    }
    if (
      pluginReviewState !== null &&
      (!activeWidgetIds.has(pluginReviewState.widgetId) ||
        !activePluginIds.has(pluginReviewState.pluginId))
    ) {
      setPluginReviewState(null);
    }
    setCollapsedWidgetIds((prev) => pruneCollapsedWidgetSet(prev, activeWidgetIds));
  }, [
    snapshot,
    flippedWidgetId,
    pluginInspectorState,
    pluginReviewState,
    setFlippedWidgetId,
    setPluginInspectorState,
    setPluginReviewState,
    setCollapsedWidgetIds,
  ]);
}

/** 构造在命令、窗口模式或编辑态切换时自动清场插件浮层的副作用 Hook。 */
function useStage4TransitionCleanup(
  canvasCommandSeq: number,
  modeTransitionSeq: number,
  isEditMode: boolean,
  closePluginOverlays: () => void,
): void {
  const prevEditModeRef = useRef<boolean>(isEditMode);
  useEffect(() => {
    if (canvasCommandSeq > 0 || modeTransitionSeq > 0) {
      closePluginOverlays();
    }
  }, [canvasCommandSeq, modeTransitionSeq, closePluginOverlays]);

  useEffect(() => {
    if (prevEditModeRef.current !== isEditMode) {
      prevEditModeRef.current = isEditMode;
      closePluginOverlays();
    }
  }, [isEditMode, closePluginOverlays]);
}

/** 构造打开插件参数、打开安全审查与 AI 诊断预填三个交互动作回调。 */
function useStage4PluginActions(
  deps: Stage4OverlayControllerDeps,
  expandCollapsedWidget: (widgetId: string) => void,
  closePluginOverlays: () => void,
  setFlippedWidgetId: Dispatch<SetStateAction<string | null>>,
  setPluginInspectorState: Dispatch<SetStateAction<OpenPluginInspectorState | null>>,
  setPluginReviewState: Dispatch<SetStateAction<OpenPluginReviewState | null>>,
  setPrefillDraft: Dispatch<SetStateAction<PromptPrefillDraft | null>>,
) {
  const { snapshot, isEditMode, closeMenu, closeStyleStudio, closeDrawer, collapseAssistantInHud } =
    deps;

  const openPluginInspector = useCallback(
    (widgetId: string): void => {
      closeMenu();
      closeStyleStudio();
      closeDrawer();
      collapseAssistantInHud();
      setPluginReviewState(null);
      const widget = snapshot?.widgets.find((item) => item.id === widgetId);
      const pluginId = widget?.pluginId;
      const plugin =
        pluginId !== undefined && pluginId !== null
          ? snapshot?.plugins.find((item) => item.id === pluginId)
          : undefined;
      if (plugin === undefined || pluginId === undefined || pluginId === null) {
        return;
      }
      expandCollapsedWidget(widgetId);
      if (!isEditMode && canUseCardBackInspector(snapshot, widgetId, plugin)) {
        setPluginInspectorState(null);
        setFlippedWidgetId((prev) => (prev === widgetId ? null : widgetId));
        return;
      }
      setFlippedWidgetId(null);
      setPluginInspectorState({ widgetId, pluginId });
    },
    [
      snapshot,
      isEditMode,
      closeMenu,
      closeStyleStudio,
      closeDrawer,
      collapseAssistantInHud,
      expandCollapsedWidget,
      setFlippedWidgetId,
      setPluginInspectorState,
      setPluginReviewState,
    ],
  );

  const openSecurityReview = useCallback(
    (widgetId: string, pluginId: string): void => {
      closeMenu();
      closeStyleStudio();
      closeDrawer();
      collapseAssistantInHud();
      expandCollapsedWidget(widgetId);
      setPluginInspectorState(null);
      setFlippedWidgetId(null);
      setPluginReviewState({ widgetId, pluginId });
    },
    [
      closeMenu,
      closeStyleStudio,
      closeDrawer,
      collapseAssistantInHud,
      expandCollapsedWidget,
      setPluginInspectorState,
      setFlippedWidgetId,
      setPluginReviewState,
    ],
  );

  const diagnosePluginWithAI = useCallback(
    (widgetId: string, plugin: RustPluginSummary): void => {
      closeMenu();
      closeStyleStudio();
      closePluginOverlays();
      deps.openPromptForWidget(widgetId);
      setPrefillDraft((prev) => ({
        text: buildPluginAiFixPrompt(plugin),
        seq: (prev?.seq ?? 0) + 1,
      }));
    },
    [closeMenu, closeStyleStudio, closePluginOverlays, deps.openPromptForWidget, setPrefillDraft],
  );

  return { openPluginInspector, openSecurityReview, diagnosePluginWithAI };
}

/** 管理插件反转与侧边参数面板、340px 安全审查浮层、迷你胶囊折叠态与 AI 修复预填草稿的 Hook。 */
export function useStage4CanvasOverlays(
  deps: Stage4OverlayControllerDeps,
): Stage4CanvasOverlaysHandle {
  const [flippedWidgetId, setFlippedWidgetId] = useState<string | null>(null);
  const [pluginInspectorState, setPluginInspectorState] = useState<OpenPluginInspectorState | null>(
    null,
  );
  const [pluginReviewState, setPluginReviewState] = useState<OpenPluginReviewState | null>(null);
  const [collapsedWidgetIds, setCollapsedWidgetIds] = useState<ReadonlySet<string>>(new Set());
  const [prefillDraft, setPrefillDraft] = useState<PromptPrefillDraft | null>(null);

  const closePluginOverlays = useCallback((): void => {
    setPluginInspectorState(null);
    setPluginReviewState(null);
    setFlippedWidgetId(null);
  }, []);

  const expandCollapsedWidget = useCallback((widgetId: string): void => {
    setCollapsedWidgetIds((prev) => {
      if (!prev.has(widgetId)) {
        return prev;
      }
      const next = new Set(prev);
      next.delete(widgetId);
      return next;
    });
  }, []);

  const toggleCollapseWidget = useCallback((widgetId: string): void => {
    setCollapsedWidgetIds((prev) => {
      const next = new Set(prev);
      if (next.has(widgetId)) {
        next.delete(widgetId);
      } else {
        next.add(widgetId);
      }
      return next;
    });
    setFlippedWidgetId((prev) => (prev === widgetId ? null : prev));
  }, []);

  const consumePrefillDraft = useCallback((): void => setPrefillDraft(null), []);

  useStage4TransitionCleanup(
    deps.canvasCommandSeq,
    deps.modeTransitionSeq,
    deps.isEditMode,
    closePluginOverlays,
  );
  useStage4OrphanCleanup(
    deps.snapshot,
    flippedWidgetId,
    pluginInspectorState,
    pluginReviewState,
    setFlippedWidgetId,
    setPluginInspectorState,
    setPluginReviewState,
    setCollapsedWidgetIds,
  );
  const actions = useStage4PluginActions(
    deps,
    expandCollapsedWidget,
    closePluginOverlays,
    setFlippedWidgetId,
    setPluginInspectorState,
    setPluginReviewState,
    setPrefillDraft,
  );

  return {
    flippedWidgetId,
    pluginInspectorState,
    pluginReviewState,
    collapsedWidgetIds,
    prefillDraft,
    hasOpenPluginOverlay:
      pluginReviewState !== null || pluginInspectorState !== null || flippedWidgetId !== null,
    ...actions,
    closePluginOverlays,
    closeCardBack: () => setFlippedWidgetId(null),
    toggleCollapseWidget,
    expandCollapsedWidget,
    consumePrefillDraft,
  };
}
