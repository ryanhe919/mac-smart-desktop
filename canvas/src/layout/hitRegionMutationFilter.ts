// 过滤高频追光与微倾样式变更并判定热区 MutationObserver 是否需重绑监听器或调度采集。
import { HIT_REGION_VOLATILE_STYLE_VAR_PREFIXES, LAYOUT_CONSTANTS } from "./constants";

/** 热区 DOM 变更批次的分类调度决策结构。 */
export interface HitRegionMutationAction {
  readonly shouldReobserve: boolean;
  readonly shouldSchedule: boolean;
}

/** 判断单条内联样式声明是否属于高频追光或微距倾斜易变 CSS 自定义属性。 */
function isVolatileStyleDeclaration(declaration: string): boolean {
  const colonIndex = declaration.indexOf(LAYOUT_CONSTANTS.STYLE_COLON_SEPARATOR);
  if (colonIndex <= 0) {
    return false;
  }
  const propName = declaration.slice(0, colonIndex).trim().toLowerCase();
  return HIT_REGION_VOLATILE_STYLE_VAR_PREFIXES.some((prefix) => propName.startsWith(prefix));
}

/** 从内联样式文本中剥离高频追光与微距倾斜变量并生成规范化比对指纹。 */
export function stripVolatileStyleDeclarations(rawStyle: string | null): string {
  if (rawStyle === null || rawStyle.length === 0) {
    return "";
  }
  const stableParts: string[] = [];
  for (const part of rawStyle.split(LAYOUT_CONSTANTS.STYLE_DECLARATION_SEPARATOR)) {
    const trimmed = part.trim();
    if (trimmed.length > 0 && !isVolatileStyleDeclaration(trimmed)) {
      stableParts.push(trimmed);
    }
  }
  return stableParts.join(LAYOUT_CONSTANTS.STYLE_DECLARATION_SEPARATOR);
}

/** 判断单条 style 属性变更记录是否包含除高频追光与微倾变量外的实质样式变化。 */
function hasNonVolatileStyleChange(record: MutationRecord): boolean {
  if (!(record.target instanceof Element)) {
    return true;
  }
  const currentStyle = record.target.getAttribute(LAYOUT_CONSTANTS.STYLE_ATTR);
  return (
    stripVolatileStyleDeclarations(record.oldValue) !== stripVolatileStyleDeclarations(currentStyle)
  );
}

/** 对一批 DOM 变更记录分类以决定是否重建 ResizeObserver 监听集及是否调度热区采集。 */
export function classifyHitRegionMutations(
  records: readonly MutationRecord[],
): HitRegionMutationAction {
  let shouldSchedule = false;
  for (const record of records) {
    if (record.type === "childList") {
      return { shouldReobserve: true, shouldSchedule: true };
    }
    if (record.type !== "attributes") {
      continue;
    }
    if (record.attributeName === LAYOUT_CONSTANTS.HIT_REGION_ATTR) {
      return { shouldReobserve: true, shouldSchedule: true };
    }
    if (record.attributeName === LAYOUT_CONSTANTS.STYLE_ATTR) {
      if (hasNonVolatileStyleChange(record)) {
        shouldSchedule = true;
      }
      continue;
    }
    shouldSchedule = true;
  }
  return { shouldReobserve: false, shouldSchedule };
}
