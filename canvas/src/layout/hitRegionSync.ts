// 采集画布中所有活跃交互元素的视口矩形与原生玻璃属性并以防抖方式同步至原生层。
import { BRIDGE_CONSTANTS, HIT_REGION_GLASS_STYLES } from "@bridge/constants";
import type { CanvasUpdateHitRegionsParams, HitRegion, HitRegionGlassStyle } from "@bridge/types";
import { type RefObject, useCallback, useEffect, useRef } from "react";
import { HIT_REGION_OBSERVED_ATTRIBUTES, LAYOUT_CONSTANTS } from "./constants";

/** 表示用于热区逆变换与几何采集的轻量矩形坐标与尺寸结构。 */
export interface DOMRectLike {
  readonly left: number;
  readonly top: number;
  readonly width: number;
  readonly height: number;
}

/** 表示从 CSS 计算变换矩阵提取的缩放与位移分量。 */
interface ParsedTransformMatrix {
  readonly a: number;
  readonly d: number;
  readonly tx: number;
  readonly ty: number;
}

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

/** 解析逗号分隔的 CSS 矩阵数字列表并在含非法数值时返回空值。 */
function parseMatrixValues(body: string, expectedLength: number): number[] | null {
  const parts = body.split(",");
  if (parts.length !== expectedLength) {
    return null;
  }
  const values = parts.map((item) => Number(item.trim()));
  return values.every((num) => Number.isFinite(num)) ? values : null;
}

/** 解析 2D matrix 与 3D matrix3d 计算样式字符串并提取缩放与位移分量。 */
function parseComputedTransformMatrix(rawTransform: string): ParsedTransformMatrix | null {
  const trimmed = rawTransform.trim();
  if (trimmed.length === 0 || trimmed === LAYOUT_CONSTANTS.TRANSFORM_NONE_VALUE) {
    return null;
  }
  if (!trimmed.endsWith(LAYOUT_CONSTANTS.MATRIX_CLOSE_SUFFIX)) {
    return null;
  }
  if (trimmed.startsWith(LAYOUT_CONSTANTS.MATRIX_2D_PREFIX)) {
    const body = trimmed.slice(LAYOUT_CONSTANTS.MATRIX_2D_PREFIX.length, -1);
    const nums = parseMatrixValues(body, LAYOUT_CONSTANTS.MATRIX_2D_LENGTH);
    if (nums === null) {
      return null;
    }
    return {
      a: nums[LAYOUT_CONSTANTS.MATRIX_2D_SCALE_X_INDEX] ?? 0,
      d: nums[LAYOUT_CONSTANTS.MATRIX_2D_SCALE_Y_INDEX] ?? 0,
      tx: nums[LAYOUT_CONSTANTS.MATRIX_2D_TX_INDEX] ?? 0,
      ty: nums[LAYOUT_CONSTANTS.MATRIX_2D_TY_INDEX] ?? 0,
    };
  }
  if (trimmed.startsWith(LAYOUT_CONSTANTS.MATRIX_3D_PREFIX)) {
    const body = trimmed.slice(LAYOUT_CONSTANTS.MATRIX_3D_PREFIX.length, -1);
    const nums = parseMatrixValues(body, LAYOUT_CONSTANTS.MATRIX_3D_LENGTH);
    if (nums === null) {
      return null;
    }
    return {
      a: nums[LAYOUT_CONSTANTS.MATRIX_3D_SCALE_X_INDEX] ?? 0,
      d: nums[LAYOUT_CONSTANTS.MATRIX_3D_SCALE_Y_INDEX] ?? 0,
      tx: nums[LAYOUT_CONSTANTS.MATRIX_3D_TX_INDEX] ?? 0,
      ty: nums[LAYOUT_CONSTANTS.MATRIX_3D_TY_INDEX] ?? 0,
    };
  }
  return null;
}

/** 解析单个 CSS transform-origin 轴坐标标记并换算为元素局部像素偏移。 */
function parseTransformOriginAxis(token: string | undefined, dimension: number): number {
  const fallback = dimension * LAYOUT_CONSTANTS.TRANSFORM_ORIGIN_DEFAULT_RATIO;
  if (token === undefined || token.length === 0) {
    return fallback;
  }
  if (
    token === LAYOUT_CONSTANTS.ORIGIN_LEFT_KEYWORD ||
    token === LAYOUT_CONSTANTS.ORIGIN_TOP_KEYWORD
  ) {
    return 0;
  }
  if (token === LAYOUT_CONSTANTS.ORIGIN_CENTER_KEYWORD) {
    return fallback;
  }
  if (
    token === LAYOUT_CONSTANTS.ORIGIN_RIGHT_KEYWORD ||
    token === LAYOUT_CONSTANTS.ORIGIN_BOTTOM_KEYWORD
  ) {
    return dimension;
  }
  if (token.endsWith(LAYOUT_CONSTANTS.PERCENT_SUFFIX)) {
    const pct = Number.parseFloat(token.slice(0, -1));
    return Number.isFinite(pct) ? (dimension * pct) / LAYOUT_CONSTANTS.PERCENT_DIVISOR : fallback;
  }
  const px = Number.parseFloat(token);
  return Number.isFinite(px) ? px : fallback;
}

/** 解析计算样式 transform-origin 并兼容关键词顺序差异返回局部原点坐标。 */
function parseTransformOrigin(
  rawOrigin: string,
  rawWidth: number,
  rawHeight: number,
): { ox: number; oy: number } {
  const tokens = rawOrigin.trim().split(/\s+/).filter(Boolean);
  const first = tokens[0];
  const second = tokens[1];
  const firstIsVertical =
    first === LAYOUT_CONSTANTS.ORIGIN_TOP_KEYWORD ||
    first === LAYOUT_CONSTANTS.ORIGIN_BOTTOM_KEYWORD;
  const secondIsHorizontal =
    second === LAYOUT_CONSTANTS.ORIGIN_LEFT_KEYWORD ||
    second === LAYOUT_CONSTANTS.ORIGIN_RIGHT_KEYWORD ||
    second === LAYOUT_CONSTANTS.ORIGIN_CENTER_KEYWORD;
  const xToken = firstIsVertical && secondIsHorizontal ? second : first;
  const yToken = firstIsVertical && secondIsHorizontal ? first : second;
  return {
    ox: parseTransformOriginAxis(xToken, rawWidth),
    oy: parseTransformOriginAxis(yToken, rawHeight),
  };
}

/** 对带 CSS 动画变换的元素执行逆矩阵还原以获取零偏移最终目标矩形。 */
export function resolveUntransformedRect(element: HTMLElement, rect: DOMRectLike): DOMRectLike {
  if (typeof window === "undefined" || typeof window.getComputedStyle !== "function") {
    return rect;
  }
  const style = window.getComputedStyle(element);
  const matrix = parseComputedTransformMatrix(style.transform);
  if (matrix === null || matrix.a <= 0 || matrix.d <= 0) {
    return rect;
  }
  const rawWidth = rect.width / matrix.a;
  const rawHeight = rect.height / matrix.d;
  if (!Number.isFinite(rawWidth) || !Number.isFinite(rawHeight)) {
    return rect;
  }
  const { ox, oy } = parseTransformOrigin(style.transformOrigin, rawWidth, rawHeight);
  return {
    left: rect.left - matrix.tx - ox * (1 - matrix.a),
    top: rect.top - matrix.ty - oy * (1 - matrix.d),
    width: rawWidth,
    height: rawHeight,
  };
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
      ? new MutationObserver(() => {
          if (resizeObserver !== null) {
            observeHitRegionTargets(resizeObserver, container);
          }
          reporter.schedule(container);
        })
      : null;
  if (mutationObserver !== null) {
    mutationObserver.observe(container, {
      childList: true,
      subtree: true,
      attributes: true,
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
