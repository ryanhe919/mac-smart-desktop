// 定义 Apple Liquid Glass 历史收纳抽屉的几何尺寸、原生热区属性与展示文案常量。

/** 历史收纳抽屉尺寸、热区标识、交互文案与无障碍标签常量集合。 */
export const DRAWER_CONSTANTS = {
  WIDTH_PX: 320, // 历史收纳抽屉固定宽度像素值
  CORNER_RADIUS_PX: 22, // 历史收纳抽屉外圆角及原生 NSGlassEffectView 圆角像素值
  EDGE_OFFSET_PX: 16, // 抽屉距离视口顶边、右边与底边的安全留白像素值
  HIT_REGION_ID: "sd-history-drawer", // 抽屉面板本体同步至原生玻璃背板池的稳定标识
  SCRIM_HIT_REGION_ID: "sd-history-drawer-scrim", // 抽屉透明外部点击关闭层的热区稳定标识
  GLASS_STYLE: "regular", // 抽屉面板挂载的原生液态玻璃样式
  SCRIM_GLASS_STYLE: "none", // 外部点击关闭背板的无玻璃热区样式
  SCRIM_CORNER_RADIUS_PX: 0, // 透明外部点击关闭背板的零圆角值
  TITLE: "历史收纳", // 历史收纳抽屉头部主标题文案
  DRAWER_ARIA_LABEL: "历史收纳抽屉", // 历史收纳抽屉对话框无障碍标签
  CLOSE_ARIA_LABEL: "关闭历史收纳抽屉", // 抽屉头部关闭按钮与外部背板的无障碍标签
  EMPTY_TITLE: "暂无已收纳小组件", // 历史抽屉为空时的主提示文案
  EMPTY_HINT: "右键任意桌面组件即可收纳至此，随时恢复", // 历史抽屉为空时的辅助说明文案
  RESTORE_LABEL: "恢复", // 恢复为系统自动托管小组件的按钮文案
  RESTORE_LOCKED_LABEL: "锁定恢复", // 恢复并立即锁定为锚点小组件的按钮文案
  DELETE_LABEL: "删除", // 永久删除已收纳小组件的按钮文案
  RESTORE_ARIA_PREFIX: "恢复小组件：", // 恢复按钮无障碍标签前缀
  RESTORE_LOCKED_ARIA_PREFIX: "恢复并锁定小组件：", // 锁定恢复按钮无障碍标签前缀
  DELETE_ARIA_PREFIX: "永久删除小组件：", // 永久删除按钮无障碍标签前缀
  SOURCE_AUTO_LABEL: "自动", // 系统自动生成来源小组件的紧凑标签文案
  SOURCE_CUSTOM_LABEL: "定制", // 用户自然语言定制来源小组件的紧凑标签文案
  DEFAULT_DOT_COLOR: "var(--sd-accent)", // 无专属模块微染色的组件卡片圆点回退色值
} as const;
