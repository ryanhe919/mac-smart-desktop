// 协调插件参数反转/侧边 Inspector、安全审查浮层、迷你胶囊折叠态与 AI 一键诊断修复预填状态。
import type { RustPluginSummary, StateSnapshot } from "@bridge/types";
import type { OpenPluginInspectorState } from "@features/plugin-inspector/PluginInspectorPopover";
import type { OpenPluginReviewState } from "@features/plugin-inspector/PluginSecurityReviewPopover";
import { PLUGIN_INSPECTOR_CONSTANTS } from "@features/plugin-inspector/constants";
import type { PromptPrefillDraft } from "@features/prompt-bar/SmartPromptBar";
import { useCallback, useEffect, useState } from "react";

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
  diagnosePluginWithAI(widgetId: string, plugin: RustPluginSummary): void;
}

/** 管理插件反转与侧边参数面板、340px 安全审查浮层、迷你胶囊折叠态与 AI 修复预填草稿的 Hook。 */
export function useStage4CanvasOverlays(
  snapshot: StateSnapshot | null,
  canvasCommandSeq: number,
  openPromptForWidget: (widgetId: string) => void,
  closeMenu: () => void,
  closeStyleStudio: () => void,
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

  useEffect(() => {
    if (canvasCommandSeq > 0) {
      closePluginOverlays();
    }
  }, [canvasCommandSeq, closePluginOverlays]);

  const openPluginInspector = useCallback(
    (widgetId: string): void => {
      closeMenu();
      closeStyleStudio();
      setPluginReviewState(null);
      const widget = snapshot?.widgets.find((item) => item.id === widgetId);
      const pluginId = widget?.pluginId;
      if (pluginId === undefined || pluginId === null) {
        return;
      }
      const plugin = snapshot?.plugins.find((item) => item.id === pluginId);
      if (plugin === undefined) {
        return;
      }
      if (canUseCardBackInspector(snapshot, widgetId, plugin)) {
        setPluginInspectorState(null);
        setCollapsedWidgetIds((prev) => {
          if (!prev.has(widgetId)) {
            return prev;
          }
          const next = new Set(prev);
          next.delete(widgetId);
          return next;
        });
        setFlippedWidgetId((prev) => (prev === widgetId ? null : widgetId));
        return;
      }
      setFlippedWidgetId(null);
      setPluginInspectorState({ widgetId, pluginId });
    },
    [snapshot, closeMenu, closeStyleStudio],
  );

  const openSecurityReview = useCallback(
    (widgetId: string, pluginId: string): void => {
      closeMenu();
      closeStyleStudio();
      setPluginInspectorState(null);
      setFlippedWidgetId(null);
      setPluginReviewState({ widgetId, pluginId });
    },
    [closeMenu, closeStyleStudio],
  );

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

  const diagnosePluginWithAI = useCallback(
    (widgetId: string, plugin: RustPluginSummary): void => {
      closePluginOverlays();
      openPromptForWidget(widgetId);
      setPrefillDraft((prev) => ({
        text: buildPluginAiFixPrompt(plugin),
        seq: (prev?.seq ?? 0) + 1,
      }));
    },
    [closePluginOverlays, openPromptForWidget],
  );

  return {
    flippedWidgetId,
    pluginInspectorState,
    pluginReviewState,
    collapsedWidgetIds,
    prefillDraft,
    hasOpenPluginOverlay:
      pluginReviewState !== null || pluginInspectorState !== null || flippedWidgetId !== null,
    openPluginInspector,
    openSecurityReview,
    closePluginOverlays,
    closeCardBack: () => setFlippedWidgetId(null),
    toggleCollapseWidget,
    diagnosePluginWithAI,
  };
}
