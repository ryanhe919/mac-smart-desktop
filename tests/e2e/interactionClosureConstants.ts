// 定义全站交互闭环、桌面胶囊直达 HUD、编辑态隔离、沙箱右键与空桌面恢复 E2E 用例常量。

/** 业务全链路交互闭环 E2E 测试使用的选择器、无障碍标签与坐标常量集合。 */
export const E2E_INTERACTION_CONSTANTS = {
  EXPAND_PENDING_ARIA: "存在待确认的锁定组件操作，点击展开对话流", // 存在涉锁待确认项时重展胶囊无障碍标签
  STYLE_STUDIO_OUTSIDE_X: 1380, // 样式工坊点击外部空白关闭测试坐标横轴像素
  STYLE_STUDIO_OUTSIDE_Y: 840, // 样式工坊点击外部空白关闭测试坐标纵轴像素
  DESKTOP_PENDING_SELECTOR: '[data-pending-locked-reminder="true"]', // 桌面常态顶部涉锁待确认琥珀提醒胶囊选择器
  DESKTOP_PENDING_TRIGGER_SELECTOR: ".sd-desktop-confirm-trigger", // 桌面常态顶部琥珀提醒胶囊主点击区选择器
  APPEARANCE_STUDIO_MENU_LABEL: "外观与风格…", // 右键菜单打开样式工坊 Popover 菜单项文案
  STYLE_STUDIO_SELECTOR: '[data-style-studio="true"]', // 样式工坊侧边 Popover 容器选择器
  STYLE_STUDIO_SCRIM_ARIA: "点击空白关闭外观与风格面板", // 样式工坊点击外部关闭捕获层无障碍标签
  EMPTY_DESKTOP_PILL_HIT_ID: "sd-empty-desktop-pill", // 零活跃组件时桌面恢复轻胶囊热区标识
  EMPTY_DESKTOP_PILL_SELECTOR: '[data-hit-id="sd-empty-desktop-pill"]', // 空桌面恢复轻胶囊元素选择器
  SANDBOX_IFRAME_SELECTOR: '[data-widget-id^="w-clock-"] iframe', // 新建模拟时钟沙箱内嵌 iframe 选择器
  CONTEXT_MENU_SELECTOR: '[role="menu"]', // 右键上下文菜单角色选择器
  EDIT_BODY_SELECTOR: '[data-widget-body="true"]', // 小组件业务内容区选择器
  ZERO_WIDGET_COUNT: 0, // 收纳全部组件后桌面活跃组件预期总数
  MIN_SANDBOX_FRAME_WIDTH: 40, // 确认沙箱 iframe 已布局可右键点击的最小宽度像素
} as const;
