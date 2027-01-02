// 定义 gridGeometry 与 ContextBriefWidget 新鲜度及紧凑主线单元测试使用的常量夹具。
import type { GridConfig, GridRect } from "@bridge/types";
import type { GridCellMetrics } from "@layout/gridGeometry";

/** 网格几何局部重排单元测试使用的默认 12x8 网格配置与度量常量。 */
export const GRID_GEOMETRY_TEST_CONSTANTS = {
  DEFAULT_GRID: {
    columns: 12,
    rows: 8,
    cellGapPx: 14,
    safePaddingPx: 24,
    maxCoverageRatio: 0.38,
  } satisfies GridConfig, // 标准 12x8 桌面弹性网格配置样本
  METRICS: {
    cellW: 100,
    cellH: 80,
    stepX: 114,
    stepY: 94,
    gapPx: 14,
  } satisfies GridCellMetrics, // 标准网格单元与步进像素度量样本
  RIGHT_RAIL_M_RECT: { x: 8, y: 0, w: 4, h: 2 } satisfies GridRect, // 右轨顶部中尺寸组件起始矩形
  RIGHT_RAIL_L_RECT: { x: 8, y: 0, w: 4, h: 3 } satisfies GridRect, // 右轨顶部大尺寸原地扩缩预期矩形
  RIGHT_RAIL_BELOW_RECT: { x: 8, y: 2, w: 4, h: 2 } satisfies GridRect, // 紧贴右轨下方碰撞邻居矩形
  RIGHT_RAIL_X: 8, // 12 列画布右轨起始列坐标
  CENTER_TELEPORT_X: 4, // 禁止瞬移落入的画布正中央起始列坐标
  LARGE_PRESET: { w: 4, h: 3 }, // 大尺寸预设目标网格宽高
  SMALL_ORIGIN_RECT: { x: 0, y: 0, w: 4, h: 2 } satisfies GridRect, // 拖拽移动测试左上起始矩形
  LOCKED_TARGET_RECT: { x: 4, y: 0, w: 4, h: 2 } satisfies GridRect, // 拖拽目标位置处的锁定锚点矩形
  FULL_FILLER_A: { x: 8, y: 0, w: 4, h: 8 } satisfies GridRect, // 填满右侧剩余网格的锁定障碍 A
  FULL_FILLER_B: { x: 0, y: 2, w: 8, h: 6 } satisfies GridRect, // 填满左下剩余网格的锁定障碍 B
  DRAG_ONE_SLOT_RIGHT_PX: 456, // 向右拖动四列步进对应的水平像素偏移
  BASE_TIMESTAMP_MS: 1_798_606_800_000, // 测试组件构造统一基准毫秒时间戳
} as const;

/** 上下文简报新鲜度文案与紧凑主线芯片渲染测试常量集合。 */
export const BRIEF_FRESHNESS_TEST_CONSTANTS = {
  NOW_LOCAL_YEAR: 2026, // 本地基准测试日期年份
  NOW_LOCAL_MONTH: 11, // 本地基准测试日期零基月份（十二月）
  NOW_LOCAL_DAY: 30, // 本地基准测试日期自然日
  NOW_LOCAL_HOUR: 14, // 本地基准测试小时数
  NOW_LOCAL_MINUTE: 30, // 本地基准测试分钟数
  FRESH_DELTA_MS: 30 * 60 * 1000, // 同日两小时内新鲜简报三十分钟时间差
  STALE_DELTA_MS: 3 * 60 * 60 * 1000, // 同日超过两小时较旧简报三小时时间差
  YESTERDAY_DAY: 29, // 昨日简报测试自然日
  YESTERDAY_HOUR: 21, // 昨日简报测试小时数
  YESTERDAY_MINUTE: 5, // 昨日简报测试分钟数
  MULTIDAY_DAY: 25, // 多日前简报测试自然日
  MULTIDAY_HOUR: 9, // 多日前简报测试小时数
  MULTIDAY_MINUTE: 15, // 多日前简报测试分钟数
  EXPECTED_FRESH_LABEL: "更新 14:00", // 同日小于两小时预期的更新文案
  EXPECTED_STALE_LABEL: "更新 11:30 · 较旧", // 同日大于等于两小时预期的较旧文案
  EXPECTED_YESTERDAY_LABEL: "昨日 21:05", // 昨日生成简报预期的昨日时刻文案
  EXPECTED_MULTIDAY_LABEL: "12/25 09:15", // 多日前生成简报预期的月日时刻文案
  COMPACT_GRID: { x: 0, y: 3, w: 4, h: 2 } satisfies GridRect, // 4x2 紧凑上下文简报网格尺寸
  EXPECTED_COMPACT_CHIP_COUNT: 2, // 4x2 紧凑卡片下最多渲染的工作主线芯片数量
  EXPECTED_COMPACT_META_TEXT: "3 条主线", // 4x2 紧凑卡片元信息区准确展示的总主线计数文本
  DUPLICATE_STREAM_TITLE: "SmartDesktop", // 验证无 React Key 冲突使用的重复主线标题
  REACT_KEY_WARNING_PATTERN: /same key|unique "key"/i, // 检测 React 列表重复 Key 报错的匹配正则
} as const;
