// 采集画布中所有活跃交互元素的视口矩形与原生玻璃属性并以防抖方式同步至原生层。
import { BRIDGE_CONSTANTS, HIT_REGION_GLASS_STYLES } from "@bridge/constants";
import type { CanvasUpdateHitRegionsParams, HitRegion, HitRegionGlassStyle } from "@bridge/types";
import { type RefObject, useCallback, useEffect, useRef } from "react";
import { HIT_REGION_OBSERVED_ATTRIBUTES, LAYOUT_CONSTANTS } from "./constants";
import { classifyHitRegionMutations } from "./hitRegionMutationFilter";
import { type DOMRectLike, resolveUntransformedRect } from "./hitRegionTransform";

export { type DOMRectLike, resolveUntransformedRect } from "./hitRegionTransform";

/** 热区防抖上报调度器接口定义。 */
export interface HitRegionReporter {
  schedule(container: HTMLElement): void;
  flush(container: HTMLElement): void;
  setDragging(isDragging: boolean, container?: HTMLElement): void;
  cancel(): void;
}

/** 供画布组件手动触发热区同步与拖拽态切换的 Hook 返回接口。 */
export interface HitRegionSyncHandle {
  syncNow(): void;
  setDragging(isDragging: boolean): void;
}

/** 解析热区元素声明的合法原生玻璃风格属性值。 */
function parseGlassStyle(raw: string | null): HitRegionGlassStyle | undefined {
  if (raw === null) {
    return undefined;
  }
  return HIT_REGION_GLASS_STYLES.find((style) => style === raw);
}

/** 解析热区元素声明的合法圆角像素属性值。 */
function parseCornerRadius(raw: string | null): number | undefined {
  if (raw === null || raw.length === 0) {
    return undefined;
  }
  const parsed = Number(raw);
  if (!Number.isFinite(parsed) || parsed < 0 || parsed > LAYOUT_CONSTANTS.MAX_CORNER_RADIUS_PX) {
    return undefined;
  }
  return parsed;
}

/** 解析热区元素声明的合法六位十六进制微染颜色属性值。 */
function parseTintColor(raw: string | null): string | undefined {
  if (raw === null || !BRIDGE_CONSTANTS.HEX_COLOR_PATTERN.test(raw)) {
    return undefined;
  }
  return raw;
}

/** 解析热区元素声明的桌面常态悬浮布尔属性值。 */
function parseHovered(raw: string | null): boolean | undefined {
  if (raw === LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE) {
    return true;
  }
  if (raw === LAYOUT_CONSTANTS.HOVERED_FALSE_VALUE) {
    return false;
  }
  return undefined;
}

/** 从单个活跃热区 DOM 元素提取几何矩形与可选原生玻璃元数据。 */
function buildHitRegionFromElement(element: HTMLElement, rect: DOMRectLike): HitRegion {
  const region: HitRegion = {
    x: rect.left,
    y: rect.top,
    width: rect.width,
    height: rect.height,
  };
  const hitId = element.getAttribute(LAYOUT_CONSTANTS.HIT_ID_ATTR);
  if (hitId !== null && hitId.length > 0 && hitId.length <= LAYOUT_CONSTANTS.MAX_HIT_ID_LENGTH) {
    region.id = hitId;
  }
  const cornerRadius = parseCornerRadius(element.getAttribute(LAYOUT_CONSTANTS.CORNER_RADIUS_ATTR));
  if (cornerRadius !== undefined) {
    region.cornerRadius = cornerRadius;
  }
  const glassStyle = parseGlassStyle(element.getAttribute(LAYOUT_CONSTANTS.GLASS_STYLE_ATTR));
  if (glassStyle !== undefined) {
    region.glassStyle = glassStyle;
  }
  const tintColor = parseTintColor(element.getAttribute(LAYOUT_CONSTANTS.TINT_COLOR_ATTR));
  if (tintColor !== undefined) {
    region.tintColor = tintColor;
  }
  const isHovered = parseHovered(element.getAttribute(LAYOUT_CONSTANTS.HOVERED_ATTR));
  if (isHovered !== undefined) {
    region.isHovered = isHovered;
  }
  return region;
}

/** 从指定容器收集所有标记为交互热区元素的视口矩形及原生玻璃元数据列表。 */
export function collectHitRegions(container: HTMLElement): HitRegion[] {
  const elements = container.querySelectorAll<HTMLElement>(LAYOUT_CONSTANTS.HIT_REGION_SELECTOR);
  const regions: HitRegion[] = [];
  for (const element of elements) {
    const rawRect = element.getBoundingClientRect();
    const rect =
      element.getAttribute(LAYOUT_CONSTANTS.HIT_UNTRANSFORMED_ATTR) ===
      LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE
        ? resolveUntransformedRect(element, rawRect)
        : rawRect;
    if (
      rect.width >= LAYOUT_CONSTANTS.MIN_REGION_DIMENSION_PX &&
      rect.height >= LAYOUT_CONSTANTS.MIN_REGION_DIMENSION_PX
    ) {
      regions.push(buildHitRegionFromElement(element, rect));
    }
  }
  return regions;
}

/** 判断两次热区上报载荷的拖拽标志、所有矩形坐标与原生玻璃属性是否完全一致。 */
export function areHitRegionPayloadsEqual(
  prev: CanvasUpdateHitRegionsParams | null,
  next: CanvasUpdateHitRegionsParams,
): boolean {
  if (prev === null || prev.isDragging !== next.isDragging) {
    return false;
  }
  if (prev.regions.length !== next.regions.length) {
    return false;
  }
  return prev.regions.every((region, index) => {
    const other = next.regions[index];
    return (
      other !== undefined &&
      region.x === other.x &&
      region.y === other.y &&
      region.width === other.width &&
      region.height === other.height &&
      region.id === other.id &&
      region.cornerRadius === other.cornerRadius &&
      region.glassStyle === other.glassStyle &&
      region.tintColor === other.tintColor &&
      region.isHovered === other.isHovered
    );
  });
}

/** 创建带防抖节流、去重与拖拽状态管理的交互热区上报调度器。 */
export function createHitRegionReporter(
  onReport: (payload: CanvasUpdateHitRegionsParams) => void,
  debounceMs: number = LAYOUT_CONSTANTS.HIT_REGION_DEBOUNCE_MS,
): HitRegionReporter {
  let timerId: number | undefined;
  let dragging = false;
  let lastPayload: CanvasUpdateHitRegionsParams | null = null;

  const emitIfChanged = (container: HTMLElement): void => {
    const payload: CanvasUpdateHitRegionsParams = {
      regions: collectHitRegions(container),
      isDragging: dragging,
    };
    if (!areHitRegionPayloadsEqual(lastPayload, payload)) {
      lastPayload = payload;
      onReport(payload);
    }
  };
  const cancel = (): void => {
    if (timerId !== undefined) {
      window.clearTimeout(timerId);
      timerId = undefined;
    }
  };
  const flush = (container: HTMLElement): void => {
    cancel();
    emitIfChanged(container);
  };
  const schedule = (container: HTMLElement): void => {
    cancel();
    timerId = window.setTimeout(() => {
      timerId = undefined;
      emitIfChanged(container);
    }, debounceMs);
  };
  const setDragging = (isDragging: boolean, container?: HTMLElement): void => {
    dragging = isDragging;
    if (container !== undefined) {
      flush(container);
    }
  };
  return { schedule, flush, setDragging, cancel };
}

/** 将容器及全部当前热区子节点重新注册至 ResizeObserver 监听列表。 */
function observeHitRegionTargets(observer: ResizeObserver, container: HTMLElement): void {
  observer.disconnect();
  observer.observe(container);
  const elements = container.querySelectorAll<HTMLElement>(LAYOUT_CONSTANTS.HIT_REGION_SELECTOR);
  for (const element of elements) {
    observer.observe(element);
  }
}

/** 挂载容器尺寸、DOM 变更与窗口缩放监听器并返回统一清理函数。 */
function attachHitRegionObservers(container: HTMLElement, reporter: HitRegionReporter): () => void {
  const resizeObserver =
    typeof ResizeObserver === "function"
      ? new ResizeObserver(() => reporter.schedule(container))
      : null;
  if (resizeObserver !== null) {
    observeHitRegionTargets(resizeObserver, container);
  }
  const mutationObserver =
    typeof MutationObserver === "function"
      ? new MutationObserver((records) => {
          const action = classifyHitRegionMutations(records);
          if (action.shouldReobserve && resizeObserver !== null) {
            observeHitRegionTargets(resizeObserver, container);
          }
          if (action.shouldSchedule) {
            reporter.schedule(container);
          }
        })
      : null;
  if (mutationObserver !== null) {
    mutationObserver.observe(container, {
      childList: true,
      subtree: true,
      attributes: true,
      attributeOldValue: true,
      attributeFilter: [...HIT_REGION_OBSERVED_ATTRIBUTES],
    });
  }
  const handleWindowResize = (): void => {
    reporter.schedule(container);
  };
  window.addEventListener("resize", handleWindowResize);
  reporter.flush(container);
  return () => {
    window.removeEventListener("resize", handleWindowResize);
    resizeObserver?.disconnect();
    mutationObserver?.disconnect();
    reporter.cancel();
  };
}

/** 在同步键值变更时调度一次防抖热区采集的辅助 Hook。 */
function useSyncKeyTrigger(
  containerRef: RefObject<HTMLElement | null>,
  reporterRef: RefObject<HitRegionReporter | null>,
  syncKey: string,
): void {
  const lastSyncKeyRef = useRef<string>(syncKey);
  useEffect(() => {
    if (lastSyncKeyRef.current === syncKey) {
      return;
    }
    lastSyncKeyRef.current = syncKey;
    const container = containerRef.current;
    const reporter = reporterRef.current;
    if (container !== null && reporter !== null) {
      reporter.schedule(container);
    }
  }, [containerRef, reporterRef, syncKey]);
}

/** 自动监听容器尺寸、DOM 变更与窗口缩放并防抖同步点击穿透热区的 Hook。 */
export function useHitRegionSync(
  containerRef: RefObject<HTMLElement | null>,
  onReport: (payload: CanvasUpdateHitRegionsParams) => void,
  syncKey: string,
): HitRegionSyncHandle {
  const reportCallbackRef = useRef(onReport);
  reportCallbackRef.current = onReport;

  const reporterRef = useRef<HitRegionReporter | null>(null);
  if (reporterRef.current === null) {
    reporterRef.current = createHitRegionReporter((payload) => {
      reportCallbackRef.current(payload);
    });
  }

  useEffect(() => {
    const container = containerRef.current;
    const reporter = reporterRef.current;
    if (container === null || reporter === null) {
      return undefined;
    }
    return attachHitRegionObservers(container, reporter);
  }, [containerRef]);

  useSyncKeyTrigger(containerRef, reporterRef, syncKey);

  const syncNow = useCallback((): void => {
    const container = containerRef.current;
    if (container !== null && reporterRef.current !== null) {
      reporterRef.current.flush(container);
    }
  }, [containerRef]);

  const setDragging = useCallback(
    (isDragging: boolean): void => {
      const container = containerRef.current;
      if (reporterRef.current !== null) {
        reporterRef.current.setDragging(isDragging, container ?? undefined);
      }
    },
    [containerRef],
  );

  return { syncNow, setDragging };
}
