// 定义通用小组件模板骨架、预设尺寸网格映射、缩放范围与拖拽交互统一常量。
import type { SizeHint } from "@bridge/types";

/** 预设尺寸档位对应的桌面网格行列尺寸结构。 */
export interface SizePresetDimensions {
  readonly w: number;
  readonly h: number;
}

/** 通用小组件宿主外壳、编辑态控件与拖拽缩放交互常量集合。 */
export const WIDGET_CORE_CONSTANTS = {
  OUTER_CORNER_RADIUS_PX: 22, // 桌面小组件外层原生玻璃圆角像素值
  MIN_GRID_W: 2, // 编辑态手柄缩放允许的最小网格宽度
  MIN_GRID_H: 2, // 编辑态手柄缩放允许的最小网格高度
  MAX_GRID_W: 6, // 编辑态手柄缩放允许的最大网格宽度
  MAX_GRID_H: 5, // 编辑态手柄缩放允许的最大网格高度
  DRAG_THRESHOLD_PX: 4, // 区分普通点击与开启位置拖拽的最小指针位移像素阈值
  GLASS_STYLE_IDLE: "clear", // 桌面常态小组件上报给原生的玻璃背板样式
  GLASS_STYLE_DRAGGING: "regular", // 拖拽或缩放激活态小组件上报给原生的玻璃背板样式
  LOCKED_DRAG_HINT: "请先点击左上角解锁后再拖动", // 编辑态尝试拖动已锁定小组件时的轻提示文案
  AUTO_LOCK_TOAST_TEXT: "已固定位置", // 拖拽移动或缩放落位自动上锁后的轻提示文案
  RESIZE_HANDLE_ARIA_PREFIX: "缩放小组件尺寸：", // 右下角圆弧缩放手柄无障碍标签前缀
  SANDBOX_FALLBACK_LABEL: "沙箱微组件", // 沙箱模式小组件占位展示文案
  UNKNOWN_TEMPLATE_FALLBACK: "暂不支持的小组件模板", // 未在注册表匹配到模板时的兜底展示文案
  PRIMARY_MOUSE_BUTTON: 0, // 触发拖拽与缩放手势的鼠标主键编号
  DRAG_SCALE: 1.02, // 拖拽移动过程中小组件轻微浮起放大倍率
  SANDBOX_GLASS_TINT_HEX: "#5AC8FA", // 隔离沙箱微组件默认天蓝液态玻璃微染色
  WIDGET_BODY_ATTR_VALUE: "true", // 供原生离屏视觉体检定位小组件主体容器的属性值
  WIDGET_EYEBROW_ATTR_VALUE: "true", // 供视觉回归断言稳定定位外层语义微标容器的属性值
  MENU_ITEM_ID_ATTR: "data-menu-item-id", // 列表行或芯片元素标注右键上下文定位标识的数据属性名
  MENU_ITEM_ID_SELECTOR: "[data-menu-item-id]", // 向上查找最近右键命中行项标识的 CSS 属性选择器
  ENTER_STAGGER_STEP_MS: 24, // 桌面小组件按网格坐标错峰入场的单格步进延迟毫秒数
  ENTER_STAGGER_MAX_MS: 240, // 桌面小组件错峰入场延迟的上限毫秒数
} as const;

/** 小、中、大三档语义尺寸对应的标准桌面网格宽高映射表。 */
export const SIZE_PRESET_GRID: Readonly<Record<SizeHint, SizePresetDimensions>> = {
  S: { w: 2, h: 2 }, // 小尺寸档位对应的 2x2 网格尺寸
  M: { w: 4, h: 2 }, // 中尺寸档位对应的 4x2 网格尺寸
  L: { w: 4, h: 3 }, // 大尺寸档位对应的 4x3 网格尺寸
};

/** 全部内置小组件默认支持的尺寸档位顺序列表。 */
export const SUPPORTED_SIZES_ALL: readonly SizeHint[] = ["S", "M", "L"] as const; // 右键菜单尺寸切换选项顺序
