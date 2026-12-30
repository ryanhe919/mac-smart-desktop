// 定义 Playwright 真实浏览器动效与对称浮层退场 E2E 测试使用的常量集合。

/** 真实浏览器动效遥测、时长断言、尺寸档位与对称退场标识常量集合。 */
export const E2E_MOTION_CONSTANTS = {
  TELEMETRY_WINDOW_KEY: "__SD_MOTION_E2E_LOG__", // 挂载在 window 上的页面内动效遥测对象键名
  MOTION_SELECTOR: ".sd-widget-motion", // 小组件 FLIP 外壳运动容器选择器
  CONTENT_FRAME_CLASS: "sd-widget-content-frame", // 小组件反缩放内容容器类名
  MOTION_CONTAINER_CLASS: "sd-widget-motion", // 小组件 FLIP 外壳容器类名
  SUBTLE_GLASS_CLASS: "sd-glass-subtle", // 桌面常态清玻璃卡片类名
  WIDGET_ID_ATTR: "data-widget-id", // 活跃小组件外壳唯一标识数据属性名
  WIDGET_ID_SELECTOR: "[data-widget-id]", // 查询全部活跃小组件外壳的选择器
  WIDGET_MOTION_ATTR: "data-widget-motion", // 小组件当前 FLIP 动效语义数据属性名
  WIDGET_EXITING_ATTR: "data-widget-exiting", // 小组件退场幽灵标记数据属性名
  WIDGET_EXITING_ACTIVE_VALUE: "true", // 小组件退场幽灵与热区启用态字符串值
  OVERLAY_EXITING_ATTR: "data-overlay-exiting", // 浮层对称退场态标识数据属性名
  HIT_REGION_ATTR: "data-hit-region", // 原生点击穿透热区数据属性名
  HIT_REGION_ACTIVE_SELECTOR: '[data-hit-region="true"]', // 查询嵌套活跃热区节点的选择器
  ARIA_HIDDEN_ATTR: "aria-hidden", // 无障碍隐藏状态属性名
  ROLE_ATTR: "role", // ARIA 语义角色属性名
  ARIA_LABEL_ATTR: "aria-label", // ARIA 无障碍标签属性名
  DIALOG_TAG_NAME: "DIALOG", // 原生对话框元素大写标签名
  DIALOG_OPEN_ATTR: "open", // 原生对话框展开状态布尔属性名
  IFRAME_SELECTOR: "iframe", // 查询隔离沙箱 iframe 元素的标签选择器
  EXIT_GHOST_SELECTOR: '[data-widget-exiting="true"]', // 组件退场幽灵节点选择器
  OVERLAY_EXIT_SELECTOR: "[data-overlay-exiting]", // 全部浮层退场态节点选择器
  DRAWER_CLOSE_ARIA: "关闭历史收纳抽屉", // 历史收纳抽屉头部关闭按钮无障碍标签
  RESIZE_MOTION_KIND: "resize", // 尺寸档位切换触发的 FLIP 动效语义名
  REFLOW_MOTION_KIND: "reflow", // AI 布局重排触发的 FLIP 动效语义名
  NONE_MOTION_KIND: "none", // 动效结束落稳后的空闲语义名
  EXPECTED_RESIZE_DURATION_MS: 360, // 小组件缩放形变规格预期时长毫秒数
  EXPECTED_REFLOW_DURATION_MS: 380, // AI 重排平移规格预期时长毫秒数
  EXPECTED_SAMPLED_KEYFRAMES: 21, // 二十步采样缩放形变预期关键帧总数
  EXPECTED_TRANSLATE_KEYFRAMES: 2, // 纯位移重排预期两帧关键帧数
  EXPECTED_ACTIVE_AFTER_ARCHIVE: 4, // 归档一个组件后的预期活跃小组件数量
  MIN_WIDTH_SHRINK_PX: 100, // 项目舱由中切换至小预期宽度最小缩减像素
  OVERLAY_KIND_CONTEXT_MENU: "context-menu", // 右键菜单退场态标识值
  OVERLAY_KIND_DRAWER: "drawer", // 历史抽屉退场态标识值
  OVERLAY_KIND_HUD_BACKDROP: "hud-backdrop", // HUD 背板退场态标识值
  OVERLAY_KIND_PROMPT_BAR: "prompt-bar", // Smart Prompt Bar 退场态标识值
} as const;
