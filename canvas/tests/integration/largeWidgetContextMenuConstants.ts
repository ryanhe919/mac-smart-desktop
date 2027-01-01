// 定义右键菜单四档尺寸（含超大）展示、context_brief 三档筛选与 XL 切换回显集成测试常量。

/** 右键菜单超大尺寸档位集成测试常量集合。 */
export const LARGE_MENU_INTEGRATION_CONSTANTS = {
  PROJECT_WIDGET_ID: "w-project-pods", // 验证四档完整尺寸菜单的项目舱组件标识
  CONTEXT_BRIEF_WIDGET_ID: "w-context-brief", // 验证中/大/超大三档尺寸菜单的上下文简报组件标识
  MENU_ANCHOR_X: 160, // 右键打开上下文菜单的水平指针坐标
  MENU_ANCHOR_Y: 140, // 右键打开上下文菜单的垂直指针坐标
  XL_GRID_W: 6, // XL 尺寸档位切换后预期的网格列宽
  XL_GRID_H: 4, // XL 尺寸档位切换后预期的网格行高
  ARIA_CHECKED_ATTR: "aria-checked", // 单选菜单项激活回显状态属性名
  ARIA_CHECKED_TRUE: "true", // 单选菜单项处于选中状态的属性取值
  ARIA_CHECKED_FALSE: "false", // 单选菜单项未处于选中状态的属性取值
  GRID_TRACK_PATTERN: /^(\d+)\s*\/\s*span\s*(\d+)$/, // 解析网格起止与跨度样式字符串的正则表达式
} as const;
