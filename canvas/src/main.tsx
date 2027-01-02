// 挂载 SmartDesktop Web 画布 React 根应用并加载 Apple Liquid Glass 全局样式。
import "@design-system/liquidGlass.css";
import "@design-system/liquidGlassAccessibility.css";
import "@design-system/interactions.css";
import "@design-system/widgetMotion.css";
import "@design-system/widgetVisuals.css";
import "@design-system/widgetBadges.css";
import "@design-system/portFrameworkBadges.css";
import "@design-system/bentoWidgets.css";
import "@design-system/quickNoteWidget.css";
import "@design-system/blocksWidgets.css";
import "@design-system/drawer.css";
import "@design-system/promptAndSandbox.css";
import "@design-system/promptReviewStatus.css";
import "@design-system/assistantThread.css";
import "@design-system/assistantTrace.css";
import "@design-system/assistantControls.css";
import "@design-system/assistantMarkdown.css";
import "@design-system/rustPluginGate.css";
import "@design-system/glassOptics.css";
import "@design-system/widgetAppearancePresets.css";
import "@design-system/stage4MicroInteractions.css";
import "@features/style-studio/styleStudio.css";
import "@features/plugin-inspector/pluginInspector.css";
import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import { App } from "./App";
import { CANVAS_CONSTANTS } from "./constants";

/** 定位宿主根节点并启动 SmartDesktop Web 画布应用。 */
function mountDesktopCanvas(): void {
  const rootElement = document.getElementById(CANVAS_CONSTANTS.ROOT_ELEMENT_ID);
  if (rootElement === null) {
    return;
  }
  createRoot(rootElement).render(
    <StrictMode>
      <App />
    </StrictMode>,
  );
}

mountDesktopCanvas();
