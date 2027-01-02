// 定义 Apple 原生风格小组件右键上下文菜单的几何尺寸、分组文案与热区标识常量。
import type { SizeHint } from "@bridge/types";

/** 右键上下文菜单尺寸约束、热区属性与菜单项文案常量集合。 */
export const CONTEXT_MENU_CONSTANTS = {
  MENU_WIDTH_PX: 188, // 右键上下文菜单固定宽度像素值
  MENU_CORNER_RADIUS_PX: 14, // 右键上下文菜单外圆角及原生 NSGlassEffectView 圆角像素值
  MENU_PADDING_PX: 6, // 右键上下文菜单内边距像素值（14 - 6 = 8 同心圆角）
  MENU_ITEM_HEIGHT_PX: 26, // 单条菜单项标准高度像素值
  DIVIDER_HEIGHT_PX: 11, // 单条分组分割线含上下外边距的估算高度像素值
  VIEWPORT_SAFE_MARGIN_PX: 12, // 菜单距离视口四边必须保留的最小安全留白像素值
  HIT_REGION_ID: "sd-context-menu", // 菜单本体同步给原生玻璃背板池的稳定标识
  SCRIM_HIT_REGION_ID: "sd-context-menu-scrim", // 菜单透明空白关闭背板的点击拦截标识
  GLASS_STYLE: "regular", // 菜单本体挂载的原生液态玻璃样式
  SCRIM_GLASS_STYLE: "none", // 菜单透明点击拦截背板的无玻璃样式
  SCRIM_CORNER_RADIUS_PX: 0, // 透明点击拦截背板的零圆角值
  CLOSE_KEY: "Escape", // 关闭右键上下文菜单的快捷键名称
  ARROW_DOWN_KEY: "ArrowDown", // 右键菜单向下移动聚焦菜单项的方向键名称
  ARROW_UP_KEY: "ArrowUp", // 右键菜单向上移动聚焦菜单项的方向键名称
  HOME_KEY: "Home", // 右键菜单跳转到首条菜单项的快捷键名称
  END_KEY: "End", // 右键菜单跳转到末条菜单项的快捷键名称
  IME_COMPOSING_KEY_CODE: 229, // 输入法组合态按键码，防止组合输入期间误关菜单
  MENU_ITEM_SELECTOR: 'button[role="menuitem"], button[role="menuitemradio"]', // 右键菜单内参与键盘上下导航的可聚焦菜单项选择器
  MENU_ARIA_LABEL: "小组件上下文菜单", // 右键菜单容器无障碍标签
  DISMISS_BACKDROP_ARIA: "关闭上下文菜单", // 点击外部空白关闭菜单的无障碍标签
  EDIT_DESKTOP_LABEL: "编辑桌面…", // 进入桌面编辑模式的菜单项文案
  EXIT_EDIT_LABEL: "退出编辑", // 退出桌面编辑模式的菜单项文案
  LOCK_POSITION_LABEL: "锁定位置", // 锁定小组件位置的菜单项文案
  UNLOCK_POSITION_LABEL: "解除锁定", // 解除小组件锁定的菜单项文案
  TWEAK_PROMPT_LABEL: "微调需求…", // 呼出 Smart Prompt Bar 对当前小组件原位微调的菜单项文案
  APPEARANCE_STUDIO_LABEL: "外观与风格…", // 打开样式工坊 Popover 定制小组件风格与模糊背景图的菜单项文案
  PLUGIN_INSPECTOR_LABEL: "插件参数设置…", // 打开可视化插件参数面板或翻转至背面调参的菜单项文案
  COLLAPSE_PILL_LABEL: "折叠为迷你胶囊", // 将当前小组件收折为 42px 迷你胶囊的菜单项文案
  EXPAND_CARD_LABEL: "展开完整卡片", // 将已折叠迷你胶囊还原为完整小组件卡片的菜单项文案
  EXPORT_WIDGET_LABEL: "导出此小组件…", // 唤起原生 .sdpreset 导出面板导出当前小组件的菜单项文案
  ARCHIVE_LABEL: "收纳到历史抽屉", // 收纳小组件至历史抽屉的菜单项文案
  VIEW_DRAWER_LABEL_PREFIX: "查看历史收纳", // 打开历史收纳抽屉的菜单项前缀文案
} as const;

/** 右键菜单尺寸预设选项的中文展示文案映射表。 */
export const CONTEXT_MENU_SIZE_LABELS: Readonly<Record<SizeHint, string>> = {
  S: "小", // 小尺寸档位菜单项文案
  M: "中", // 中尺寸档位菜单项文案
  L: "大", // 大尺寸档位菜单项文案
  XL: "超大", // 超大尺寸档位菜单项文案
};
