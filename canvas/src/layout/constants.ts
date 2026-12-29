// 定义桌面画布网格排版、点击穿透热区采集与拖拽交互统一常量。

/** 画布网格布局、热区防抖与拖拽提示常量集合。 */
export const LAYOUT_CONSTANTS = {
  HIT_REGION_DEBOUNCE_MS: 50, // 热区矩形同步给原生点击穿透层的防抖毫秒数
  HIT_REGION_ATTR: "data-hit-region", // 标记桌面交互热区元素的 DOM 属性名称
  HIT_ID_ATTR: "data-hit-id", // 标记原生玻璃背板池复用唯一标识的 DOM 属性名称
  CORNER_RADIUS_ATTR: "data-corner-radius", // 标记原生玻璃背板圆角值的 DOM 属性名称
  GLASS_STYLE_ATTR: "data-glass-style", // 标记原生玻璃背板材质风格的 DOM 属性名称
  TINT_COLOR_ATTR: "data-tint-color", // 标记原生彩色液态玻璃微染六位十六进制色值的 DOM 属性名称
  HOVERED_ATTR: "data-hovered", // 标记桌面常态指针悬浮同步状态的 DOM 属性名称
  HIT_REGION_ACTIVE_VALUE: "true", // 声明元素纳入点击穿透热区采集的属性值
  HOVERED_FALSE_VALUE: "false", // 声明热区当前处于非悬浮态的属性值
  HIT_REGION_SELECTOR: '[data-hit-region="true"]', // 查询全部活跃交互热区元素的 CSS 选择器
  MAX_HIT_ID_LENGTH: 128, // 热区稳定标识最大允许字符长度
  MAX_CORNER_RADIUS_PX: 9999, // 热区圆角值最大允许像素数
  GRID_GAP_PX: 14, // 桌面相邻小组件之间的网格间距像素值
  SAFE_EDGE_PADDING_PX: 24, // 画布四周安全留白边距像素值
  DRAG_AUTO_LOCK_TOAST_MS: 1800, // 拖拽自动锁定轻提示显示时长毫秒数
  MIN_REGION_DIMENSION_PX: 1, // 有效交互热区矩形允许的最小宽高像素阈值
  MIN_CELL_DIMENSION_PX: 1, // 网格单元格换算保护的最小宽高像素阈值
} as const;

/** MutationObserver 监听热区属性变化时关注的 DOM 属性白名单。 */
export const HIT_REGION_OBSERVED_ATTRIBUTES = [
  LAYOUT_CONSTANTS.HIT_REGION_ATTR,
  LAYOUT_CONSTANTS.HIT_ID_ATTR,
  LAYOUT_CONSTANTS.CORNER_RADIUS_ATTR,
  LAYOUT_CONSTANTS.GLASS_STYLE_ATTR,
  LAYOUT_CONSTANTS.TINT_COLOR_ATTR,
  LAYOUT_CONSTANTS.HOVERED_ATTR,
  "style",
  "class",
] as const; // 影响热区几何尺寸、原生玻璃风格、微染色或悬浮态的关键属性列表
