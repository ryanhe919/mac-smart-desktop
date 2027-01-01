// 定义右键上下文菜单单卡方案导出集成测试使用的锚点、目标组件与模拟错误常量。

/** 右键单卡导出集成测试常量集合。 */
export const PRESET_EXPORT_INTEGRATION_CONSTANTS = {
  TARGET_WIDGET_ID: "w-project-pods", // 测试右键菜单单卡导出选用的活跃小组件标识
  TARGET_WIDGET_ARIA: "活跃项目", // 测试目标活跃小组件卡片的无障碍名称
  CONTEXT_ANCHOR_X: 180, // 右键展开上下文菜单的水平视口坐标
  CONTEXT_ANCHOR_Y: 140, // 右键展开上下文菜单的垂直视口坐标
  MOCK_RPC_FAILURE_MESSAGE: "无法打开原生方案导出面板（归档校验失败）", // 模拟 preset.exportWidgets 拒绝时返回的错误文案
} as const;
