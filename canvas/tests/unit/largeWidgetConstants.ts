// 定义大型小组件缩放边界、局部轻推回退、XL 尺寸回显与 Mock 四档面积推断单元测试常量。
import type { GridConfig, GridRect, SizeHint } from "@bridge/types";
import type { GridCellMetrics } from "@layout/gridGeometry";

/** 大型小组件画布网格几何与缩放边界单元测试常量集合。 */
export const LARGE_WIDGET_UNIT_CONSTANTS = {
  STANDARD_GRID: {
    columns: 12,
    rows: 8,
    cellGapPx: 14,
    safePaddingPx: 24,
    maxCoverageRatio: 0.38,
  } satisfies GridConfig, // 标准 12x8 画布网格配置夹具
  WIDE_GRID: {
    columns: 16,
    rows: 10,
    cellGapPx: 14,
    safePaddingPx: 24,
    maxCoverageRatio: 0.38,
  } satisfies GridConfig, // 超宽 16x10 自定义画布网格配置夹具
  METRICS: {
    cellW: 100,
    cellH: 80,
    stepX: 114,
    stepY: 94,
    gapPx: 14,
  } satisfies GridCellMetrics, // 标准单元格尺寸与步进像素度量夹具
  MIN_SPAN: 2, // 缩放允许的最小宽与最小高网格单元数
  ORIGIN_RECT: { x: 0, y: 0, w: 4, h: 2 } satisfies GridRect, // 左上起始 4x2 网格矩形
  START_RECT_W_PX: 442, // 4 列跨度对应的起始像素宽度（4*100 + 3*14）
  START_RECT_H_PX: 174, // 2 行跨度对应的起始像素高度（2*80 + 1*14）
  TARGET_8X6_RECT: { x: 0, y: 0, w: 8, h: 6 } satisfies GridRect, // 突破旧 6x5 上限的 8x6 目标网格矩形
  TARGET_8X6_DX: 456, // 从 4 列扩展至 8 列所需的 4 步进水平像素增量
  TARGET_8X6_DY: 376, // 从 2 行扩展至 6 行所需的 4 步进垂直像素增量
  EXPECTED_8X6_PX_W: 898, // 8 列跨度对应的预期像素宽度（8*100 + 7*14）
  EXPECTED_8X6_PX_H: 550, // 6 行跨度对应的预期像素高度（6*80 + 5*14）
  FULL_CANVAS_RECT: { x: 0, y: 0, w: 12, h: 8 } satisfies GridRect, // 满画布 12x8 目标网格矩形
  FULL_CANVAS_DX: 912, // 从 4 列扩展至 12 列所需的 8 步进水平像素增量
  FULL_CANVAS_DY: 564, // 从 2 行扩展至 8 行所需的 6 步进垂直像素增量
  OVERFLOW_DX: 1800, // 超过 12 列右边界用于验证钳位上限的超大水平增量
  OVERFLOW_DY: 1400, // 超过 8 行底边界用于验证钳位上限的超大垂直增量
  EXPECTED_FULL_PX_W: 1354, // 12 列满画布对应的预期像素宽度（12*100 + 11*14）
  EXPECTED_FULL_PX_H: 738, // 8 行满画布对应的预期像素高度（8*80 + 7*14）
  NEIGHBOR_BLOCKING_RECT: { x: 4, y: 0, w: 4, h: 2 } satisfies GridRect, // 紧邻目标右侧用于测试轻推与遇锁回退的邻居矩形
  FULL_PACKED_UNLOCKED_RECTS: [
    { x: 4, y: 0, w: 4, h: 4 },
    { x: 8, y: 0, w: 4, h: 4 },
    { x: 0, y: 2, w: 4, h: 6 },
    { x: 4, y: 4, w: 8, h: 4 },
  ] as readonly GridRect[], // 占满全部剩余画布导致无避让空间的未锁定邻居集合
  FALLBACK_LOCKED_MAX_W: 4, // 右侧遇锁定锚点时回退到的最大无冲突列宽
  XL_PRESET_W: 6, // XL 档位预设预期列宽
  XL_PRESET_H: 4, // XL 档位预设预期行高
  DEFAULT_PRIORITY_SCORE: 0.85, // 构造单元测试小组件使用的默认优先级分值
  DEFAULT_WIDGET_VERSION: 1, // 构造单元测试小组件使用的默认实例版本号
  DEFAULT_SCHEMA_VERSION: 1, // 构造单元测试速记小组件使用的默认 Schema 版本号
  DEFAULT_NOTE_PLACEHOLDER: "note", // 构造单元测试速记小组件使用的默认占位文本
  UNLOCKED_NEIGHBOR_ID: "w-unlocked-n", // 验证跨未锁邻居局部轻推测试的邻居组件标识
  LOCKED_NEIGHBOR_ID: "w-locked-n", // 验证遇锁定锚点回退测试的邻居组件标识
  PACKED_NEIGHBOR_ID_PREFIX: "w-packed-", // 占满画布的未锁定邻居组件标识前缀
  AREA_PROBE_WIDGET_ID: "w-area-probe", // 验证四档面积边界回推的小组件标识
  SIZE_TIER_PROBE_CASES: [
    {
      id: "w-s",
      rect: { x: 0, y: 0, w: 2, h: 2 } satisfies GridRect,
      initialHint: "L" satisfies SizeHint,
      expected: "S" satisfies SizeHint,
    },
    {
      id: "w-m",
      rect: { x: 0, y: 0, w: 4, h: 2 } satisfies GridRect,
      initialHint: "S" satisfies SizeHint,
      expected: "M" satisfies SizeHint,
    },
    {
      id: "w-l",
      rect: { x: 0, y: 0, w: 4, h: 3 } satisfies GridRect,
      initialHint: "M" satisfies SizeHint,
      expected: "L" satisfies SizeHint,
    },
    {
      id: "w-xl",
      rect: { x: 0, y: 0, w: 6, h: 4 } satisfies GridRect,
      initialHint: "M" satisfies SizeHint,
      expected: "XL" satisfies SizeHint,
    },
    {
      id: "w-custom",
      rect: { x: 0, y: 0, w: 8, h: 6 } satisfies GridRect,
      initialHint: "XL" satisfies SizeHint,
      expected: "XL" satisfies SizeHint,
    },
  ] as readonly { id: string; rect: GridRect; initialHint: SizeHint; expected: SizeHint }[], // 四档预设与自定义大尺寸的激活档位回显验证用例表
  BASE_TIMESTAMP_MS: 1_798_606_800_000, // 构造测试小组件使用的固定基准毫秒时间戳
  XL_PROMPTS: [
    "创建一个超大项目监控组件",
    "生成全屏开发看板",
    "来一个宽屏股票面板",
    "做一个大型看板总结",
    "create a fullscreen telemetry widget",
    "make an XL dashboard",
  ] as readonly string[], // 预期由 Mock 提示词推断为 XL 档位的提示词样例
  COMPACT_PROMPT: "创建一个番茄倒计时组件", // 预期推断为 S 档位的紧凑计时提示词
  DEFAULT_PROMPT: "创建一个普通监控卡片", // 预期回退为 M 档位的普通提示词
  AREA_BOUNDARY_CASES: [
    { rect: { x: 0, y: 0, w: 2, h: 2 } satisfies GridRect, expected: "S" satisfies SizeHint },
    { rect: { x: 0, y: 0, w: 4, h: 2 } satisfies GridRect, expected: "M" satisfies SizeHint },
    { rect: { x: 0, y: 0, w: 4, h: 3 } satisfies GridRect, expected: "L" satisfies SizeHint },
    { rect: { x: 0, y: 0, w: 4, h: 4 } satisfies GridRect, expected: "L" satisfies SizeHint },
    { rect: { x: 0, y: 0, w: 5, h: 4 } satisfies GridRect, expected: "XL" satisfies SizeHint },
    { rect: { x: 0, y: 0, w: 6, h: 4 } satisfies GridRect, expected: "XL" satisfies SizeHint },
    { rect: { x: 0, y: 0, w: 12, h: 8 } satisfies GridRect, expected: "XL" satisfies SizeHint },
  ] as readonly { rect: GridRect; expected: SizeHint }[], // 四档面积边界（4/8/16/17+）验证用例表
} as const;
