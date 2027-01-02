// 解析热区元素计算变换矩阵与变换原点以还原零偏移目标矩形。
import { LAYOUT_CONSTANTS } from "./constants";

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
  if (
    trimmed.length === 0 ||
    trimmed === LAYOUT_CONSTANTS.TRANSFORM_NONE_VALUE ||
    !trimmed.endsWith(LAYOUT_CONSTANTS.MATRIX_CLOSE_SUFFIX)
  ) {
    return null;
  }
  if (trimmed.startsWith(LAYOUT_CONSTANTS.MATRIX_2D_PREFIX)) {
    const body = trimmed.slice(LAYOUT_CONSTANTS.MATRIX_2D_PREFIX.length, -1);
    const nums = parseMatrixValues(body, LAYOUT_CONSTANTS.MATRIX_2D_LENGTH);
    return nums === null
      ? null
      : {
          a: nums[LAYOUT_CONSTANTS.MATRIX_2D_SCALE_X_INDEX] ?? 0,
          d: nums[LAYOUT_CONSTANTS.MATRIX_2D_SCALE_Y_INDEX] ?? 0,
          tx: nums[LAYOUT_CONSTANTS.MATRIX_2D_TX_INDEX] ?? 0,
          ty: nums[LAYOUT_CONSTANTS.MATRIX_2D_TY_INDEX] ?? 0,
        };
  }
  if (trimmed.startsWith(LAYOUT_CONSTANTS.MATRIX_3D_PREFIX)) {
    const body = trimmed.slice(LAYOUT_CONSTANTS.MATRIX_3D_PREFIX.length, -1);
    const nums = parseMatrixValues(body, LAYOUT_CONSTANTS.MATRIX_3D_LENGTH);
    return nums === null
      ? null
      : {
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
