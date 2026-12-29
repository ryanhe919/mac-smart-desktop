// 提供真实浏览器动效 E2E 用例共用的页面内动画与退场遥测挂载及读取辅助函数。
import type { Page } from "@playwright/test";
import { E2E_MOTION_CONSTANTS } from "./motionConstants";

/** 记录页面内原生 Web Animation 调用的遥测条目结构。 */
export interface RecordedWebAnim {
  widgetId: string;
  isMotionContainer: boolean;
  isContentFrame: boolean;
  keyframeCount: number;
  duration: number;
}

/** 记录页面内组件退场幽灵瞬间属性快照的结构。 */
export interface RecordedExitGhost {
  ariaHidden: string | null;
  hasWidgetId: boolean;
  hasHitRegion: boolean;
  hasSubtleGlass: boolean;
  hasIframe: boolean;
  activeWidgetCount: number;
}

/** 记录页面内浮层对称退场瞬间属性快照的结构。 */
export interface RecordedOverlayExit {
  kind: string;
  ariaHidden: string | null;
  role: string | null;
  ariaLabel: string | null;
  hitRegion: string | null;
  isOpenDialog: boolean;
}

/** 页面内汇总全部动效遥测日志的结构。 */
export interface MotionTelemetryLog {
  animations: RecordedWebAnim[];
  motionAttrs: { widgetId: string; kind: string }[];
  exitGhosts: RecordedExitGhost[];
  overlayExits: RecordedOverlayExit[];
}

/** 传给浏览器页面内遥测注入脚本的样式类名、数据属性与键名配置结构。 */
interface TelemetryInjectConfig {
  key: string;
  motionClass: string;
  contentClass: string;
  subtleClass: string;
  widgetIdAttr: string;
  widgetIdSelector: string;
  widgetMotionAttr: string;
  widgetExitingAttr: string;
  activeAttrValue: string;
  overlayExitingAttr: string;
  hitRegionAttr: string;
  hitRegionActiveSelector: string;
  ariaHiddenAttr: string;
  roleAttr: string;
  ariaLabelAttr: string;
  dialogTagName: string;
  dialogOpenAttr: string;
  iframeSelector: string;
  exitGhostSelector: string;
  overlayExitSelector: string;
}

/** 组装传递给浏览器端注入脚本的统一动效遥测常量配置对象。 */
function buildTelemetryInjectConfig(): TelemetryInjectConfig {
  const c = E2E_MOTION_CONSTANTS;
  return {
    key: c.TELEMETRY_WINDOW_KEY,
    motionClass: c.MOTION_CONTAINER_CLASS,
    contentClass: c.CONTENT_FRAME_CLASS,
    subtleClass: c.SUBTLE_GLASS_CLASS,
    widgetIdAttr: c.WIDGET_ID_ATTR,
    widgetIdSelector: c.WIDGET_ID_SELECTOR,
    widgetMotionAttr: c.WIDGET_MOTION_ATTR,
    widgetExitingAttr: c.WIDGET_EXITING_ATTR,
    activeAttrValue: c.WIDGET_EXITING_ACTIVE_VALUE,
    overlayExitingAttr: c.OVERLAY_EXITING_ATTR,
    hitRegionAttr: c.HIT_REGION_ATTR,
    hitRegionActiveSelector: c.HIT_REGION_ACTIVE_SELECTOR,
    ariaHiddenAttr: c.ARIA_HIDDEN_ATTR,
    roleAttr: c.ROLE_ATTR,
    ariaLabelAttr: c.ARIA_LABEL_ATTR,
    dialogTagName: c.DIALOG_TAG_NAME,
    dialogOpenAttr: c.DIALOG_OPEN_ATTR,
    iframeSelector: c.IFRAME_SELECTOR,
    exitGhostSelector: c.EXIT_GHOST_SELECTOR,
    overlayExitSelector: c.OVERLAY_EXIT_SELECTOR,
  };
}

/** 在浏览器上下文中透明代理 Element.prototype.animate 并收集小组件动效调用记录。 */
async function attachAnimateHook(page: Page, cfg: TelemetryInjectConfig): Promise<void> {
  await page.evaluate((config: TelemetryInjectConfig) => {
    const log: MotionTelemetryLog = {
      animations: [],
      motionAttrs: [],
      exitGhosts: [],
      overlayExits: [],
    };
    (window as unknown as Record<string, unknown>)[config.key] = log;
    const origAnimate = Element.prototype.animate;
    Element.prototype.animate = function (
      keyframes: Keyframe[] | PropertyIndexedKeyframes | null,
      options?: number | KeyframeAnimationOptions,
    ): Animation {
      const widgetId =
        this.closest(config.widgetIdSelector)?.getAttribute(config.widgetIdAttr) ?? "";
      const duration =
        typeof options === "number"
          ? options
          : typeof options?.duration === "number"
            ? options.duration
            : 0;
      if (widgetId.length > 0) {
        log.animations.push({
          widgetId,
          isMotionContainer: this.classList.contains(config.motionClass),
          isContentFrame: this.classList.contains(config.contentClass),
          keyframeCount: Array.isArray(keyframes) ? keyframes.length : 0,
          duration,
        });
      }
      return origAnimate.call(this, keyframes, options);
    };
  }, cfg);
}

/** 在浏览器上下文中挂载小组件动效语义属性观察器。 */
async function attachMotionAttrObserver(page: Page, cfg: TelemetryInjectConfig): Promise<void> {
  await page.evaluate((config: TelemetryInjectConfig) => {
    const log = (window as unknown as Record<string, MotionTelemetryLog>)[config.key];
    if (log === undefined) {
      return;
    }
    const observer = new MutationObserver((mutations) => {
      for (const mutation of mutations) {
        if (!(mutation.target instanceof Element)) {
          continue;
        }
        const kind = mutation.target.getAttribute(config.widgetMotionAttr) ?? "";
        const widgetId =
          mutation.target.closest(config.widgetIdSelector)?.getAttribute(config.widgetIdAttr) ?? "";
        if (widgetId.length > 0 && kind.length > 0) {
          log.motionAttrs.push({ widgetId, kind });
        }
      }
    });
    observer.observe(document.body, {
      subtree: true,
      attributes: true,
      attributeFilter: [config.widgetMotionAttr],
    });
  }, cfg);
}

/** 在浏览器上下文中挂载小组件退出幽灵节点属性快照观察器。 */
async function attachWidgetExitObserver(page: Page, cfg: TelemetryInjectConfig): Promise<void> {
  await page.evaluate((config: TelemetryInjectConfig) => {
    const log = (window as unknown as Record<string, MotionTelemetryLog>)[config.key];
    if (log === undefined) {
      return;
    }
    const captureGhost = (el: Element): void => {
      if (el.getAttribute(config.widgetExitingAttr) !== config.activeAttrValue) {
        return;
      }
      log.exitGhosts.push({
        ariaHidden: el.getAttribute(config.ariaHiddenAttr),
        hasWidgetId: el.hasAttribute(config.widgetIdAttr),
        hasHitRegion: el.hasAttribute(config.hitRegionAttr),
        hasSubtleGlass: el.classList.contains(config.subtleClass),
        hasIframe: el.querySelector(config.iframeSelector) !== null,
        activeWidgetCount: document.querySelectorAll(config.widgetIdSelector).length,
      });
    };
    const scanNode = (node: Node): void => {
      if (!(node instanceof Element)) {
        return;
      }
      captureGhost(node);
      node.querySelectorAll(config.exitGhostSelector).forEach(captureGhost);
    };
    const observer = new MutationObserver((mutations) => {
      for (const mutation of mutations) {
        if (mutation.type === "attributes" && mutation.target instanceof Element) {
          captureGhost(mutation.target);
        }
        mutation.addedNodes.forEach(scanNode);
      }
    });
    observer.observe(document.body, {
      subtree: true,
      childList: true,
      attributes: true,
      attributeFilter: [config.widgetExitingAttr],
    });
  }, cfg);
}

/** 在浏览器上下文中挂载浮层对称退场态属性快照观察器。 */
async function attachOverlayExitObserver(page: Page, cfg: TelemetryInjectConfig): Promise<void> {
  await page.evaluate((config: TelemetryInjectConfig) => {
    const log = (window as unknown as Record<string, MotionTelemetryLog>)[config.key];
    if (log === undefined) {
      return;
    }
    const captureOverlay = (el: Element): void => {
      const kind = el.getAttribute(config.overlayExitingAttr);
      if (kind === null) {
        return;
      }
      const hasNestedHit = el.querySelector(config.hitRegionActiveSelector) !== null;
      const nestedHit = hasNestedHit ? config.activeAttrValue : null;
      log.overlayExits.push({
        kind,
        ariaHidden: el.getAttribute(config.ariaHiddenAttr),
        role: el.getAttribute(config.roleAttr),
        ariaLabel: el.getAttribute(config.ariaLabelAttr),
        hitRegion: el.getAttribute(config.hitRegionAttr) ?? nestedHit,
        isOpenDialog: el.tagName === config.dialogTagName && el.hasAttribute(config.dialogOpenAttr),
      });
    };
    const scanNode = (node: Node): void => {
      if (!(node instanceof Element)) {
        return;
      }
      captureOverlay(node);
      node.querySelectorAll(config.overlayExitSelector).forEach(captureOverlay);
    };
    const observer = new MutationObserver((mutations) => {
      for (const mutation of mutations) {
        if (mutation.type === "attributes" && mutation.target instanceof Element) {
          captureOverlay(mutation.target);
        }
        mutation.addedNodes.forEach(scanNode);
      }
    });
    observer.observe(document.body, {
      subtree: true,
      childList: true,
      attributes: true,
      attributeFilter: [config.overlayExitingAttr],
    });
  }, cfg);
}

/** 在页面内完整安装动画代理与退场 DOM 观察器以便零抖动验证动效契约。 */
export async function installMotionTelemetry(page: Page): Promise<void> {
  const cfg = buildTelemetryInjectConfig();
  await attachAnimateHook(page, cfg);
  await attachMotionAttrObserver(page, cfg);
  await attachWidgetExitObserver(page, cfg);
  await attachOverlayExitObserver(page, cfg);
}

/** 读取页面内当前累计捕获的全部动效遥测快照。 */
export async function readMotionTelemetry(page: Page): Promise<MotionTelemetryLog> {
  return page.evaluate((key: string) => {
    const log = (window as unknown as Record<string, MotionTelemetryLog | undefined>)[key];
    return (
      log ?? {
        animations: [],
        motionAttrs: [],
        exitGhosts: [],
        overlayExits: [],
      }
    );
  }, E2E_MOTION_CONSTANTS.TELEMETRY_WINDOW_KEY);
}
