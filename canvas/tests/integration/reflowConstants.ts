// 定义画布局部重排与保锁集成测试使用的组件标识、网格解析正则与断言常量。

/** 局部重排集成测试使用的组件标识与预期坐标常量集合。 */
export const REFLOW_INTEGRATION_CONSTANTS = {
  DEV_PORTS_ID: "w-dev-ports", // 右轨顶部待切换大尺寸的未锁定端口组件标识
  INBOX_DOCK_ID: "w-inbox-dock", // 右轨中部待被轻推让位的未锁定收件组件标识
  QUICK_NOTE_ID: "w-quick-note", // 右轨右侧参与碰撞或锁保护验证的速记组件标识
  PROJECT_PODS_ID: "w-project-pods", // 左轨顶部应保持原位不动的项目舱组件标识
  CONTEXT_BRIEF_ID: "w-context-brief", // 左轨中部应保持原位不动的简报组件标识
  GRID_TRACK_PATTERN: /^(\d+)\s*\/\s*span\s*(\d+)$/, // 解析内联 gridColumn 与 gridRow 样式的正则
  RIGHT_RAIL_START_COL: 8, // 12 列网格右轨起始列索引
  LARGE_GRID_ROW_SPAN: 3, // 切大尺寸后端口组件预期的行跨度
  EXPECTED_UNLOCKED_ATTR: "false", // 切换尺寸后未锁定组件应保留的 data-locked 属性值
  EXPECTED_LOCKED_ATTR: "true", // 锁定锚点应完整保留的 data-locked 属性值
  CENTER_RAIL_START_COL: 4, // 禁止撞锁后瞬移进入的中央列索引
  CONTEXT_MENU_CLIENT_X: 200, // 触发右键上下文菜单使用的模拟指针横坐标
  CONTEXT_MENU_CLIENT_Y: 160, // 触发右键上下文菜单使用的模拟指针纵坐标
} as const;
