// 定义小组件 FLIP 布局动效、乐观落位回滚、退出幽灵与五类浮层对称退场集成测试常量集合。
import type { GridRect } from "@bridge/types";

/** 集成测试验证网格几何映射、动画录制、乐观回滚与浮层退场时序的常量集合。 */
export const MOTION_INTEGRATION_CONSTANTS = {
  CANVAS_WIDTH_PX: 1440, // 模拟桌面画布主网格视口宽度像素值
  CANVAS_HEIGHT_PX: 900, // 模拟桌面画布主网格视口高度像素值
  GRID_COLUMNS: 12, // 模拟桌面主网格总列数
  GRID_ROWS: 8, // 模拟桌面主网格总行数
  DEFAULT_HIT_RECT: { x: 100, y: 100, width: 240, height: 160 }, // 非网格浮层热区元素的模拟视口边界矩形
  GRID_TRACK_REGEX: /^(\d+)\s*\/\s*span\s+(\d+)$/, // 解析 style.gridColumn 与 style.gridRow 的正则
  TRANSLATE3D_REGEX: /translate3d\(([-\d.]+)(?:px)?,\s*([-\d.]+)(?:px)?/, // 解析三维位移 transform 的正则
  SCALE_REGEX: /scale\(([-\d.]+)(?:,\s*([-\d.]+))?\)/, // 解析拖拽态等内联 scale(...) 变换倍率的正则
  PX_VALUE_REGEX: /^([-\d.]+)px$/, // 解析缩放期间内联像素宽高的正则
  REFLOW_MIN_DELTA_X_PX: 100, // 跨四列重排预期的最小水平起始位移像素阈值
  DRAWER_SCRIM_SELECTOR: '[data-hit-id="sd-history-drawer-scrim"]', // 历史收纳抽屉透明关闭背板选择器
  PROJECT_WIDGET_ID: "w-project-pods", // 测试尺寸切换的目标活跃项目舱标识
  PROJECT_WIDGET_ARIA: "活跃项目", // 测试尺寸切换目标卡片无障碍区域名称
  DEV_PORTS_WIDGET_ID: "w-dev-ports", // 测试重排、拖拽与归档幽灵的未锁定端口雷达标识
  CONTEXT_BRIEF_WIDGET_ID: "w-context-brief", // 测试缩放失败回滚的未锁定上下文简报标识
  SANDBOX_EXIT_WIDGET_ID: "w-sandbox-motion-exit", // 测试沙箱组件归档幽灵零 iframe 契约的组件标识
  SANDBOX_EXIT_WIDGET_TITLE: "沙箱退场测试卡", // 沙箱退场幽灵测试组件标题
  SANDBOX_EXIT_HTML: '<div class="sd-glass-inset">live</div>', // 沙箱退场幽灵测试组件 HTML 片段
  SANDBOX_EXIT_HASH: "b".repeat(64), // 沙箱退场幽灵测试组件 64 位摘要
  SANDBOX_EXIT_GRID: { x: 4, y: 0, w: 2, h: 2 } satisfies GridRect, // 沙箱退场测试组件网格坐标
  REFLOW_TARGET_GRID: { x: 4, y: 0, w: 4, h: 2 } satisfies GridRect, // 触发纯位移重排的中间目标网格坐标
  REFLOW_MIDPOINT_TIME_MS: 190, // 重排中途打断衔接测试设置的已播放毫秒时间
  EXPECTED_SAMPLED_FRAMES: 21, // 二十步采样缩放形变预期的关键帧总数
  EXPECTED_TRANSLATE_FRAMES: 2, // 纯位移重排与吸附落位预期的两帧关键帧数
  CONTEXT_MENU_X: 220, // 集成测试触发右键菜单的水平坐标
  CONTEXT_MENU_Y: 160, // 集成测试触发右键菜单的垂直坐标
  DRAG_START_OFFSET_PX: 40, // 卡片内部开始拖拽指针相对左上角偏移像素
  DRAG_MOVE_DELTA_X_PX: -420, // 拖拽端口雷达向左跨列移动的水平像素增量
  DRAG_MOVE_DELTA_Y_PX: 220, // 拖拽端口雷达向下跨行移动的垂直像素增量
  RESIZE_DELTA_X_PX: 150, // 拖拽上下文简报右下角缩放手柄的水平扩展像素
  RESIZE_DELTA_Y_PX: 110, // 拖拽上下文简报右下角缩放手柄的垂直扩展像素
  PLACEMENT_FAIL_MESSAGE: "placement rpc rejected", // 模拟落位持久化失败触发回滚的错误文案
  EXIT_BEFORE_EXPIRE_MS: 199, // 组件退出幽灵 200ms 到期前 1ms 检查点
  EXIT_FAST_RESTORE_MS: 80, // 组件退出幽灵 200ms 内快速恢复清除检查点
  STEP_ONE_MS: 1, // 跨过定时器边界的最小推进毫秒数
  ASSISTANT_TEST_PROMPT: "检查当前桌面排版", // 触发悬浮对话面板展开的对话测试指令
  EXPECTED_RESIZE_HANDLE_ARIA: "缩放小组件尺寸：上下文简报", // 上下文简报右下角缩放手柄无障碍标签
  WIDGET_MOTION_SELECTOR: ".sd-widget-motion", // 小组件 FLIP 外壳运动容器选择器
  WIDGET_CONTENT_SELECTOR: ".sd-widget-content-frame", // 小组件反缩放内部内容容器选择器
  EXIT_GHOST_SELECTOR: '[data-widget-exiting="true"]', // 组件退场幽灵节点选择器
  OVERLAY_EXITING_SELECTOR: "[data-overlay-exiting]", // 全部浮层退场态节点选择器
  SNAP_GHOST_SELECTOR: ".sd-snap-ghost", // 编辑态吸附预览虚框选择器
  FLOATING_TOAST_SELECTOR: ".sd-floating-toast", // 底部自动锁定轻提示胶囊选择器
  OVERLAY_HIT_SHELL_CLASS: "sd-overlay-hit-shell", // 无变换外层浮层热区定位壳体类名
  EDIT_PILL_EXITING_SELECTOR: ".sd-edit-pill--exiting", // 编辑模式顶部胶囊对称退场态选择器
  EDIT_PILL_HIT_IDS: ["sd-edit-beautify", "sd-edit-done", "sd-edit-drawer"] as const, // 编辑模式顶部三枚胶囊稳定热区标识列表
  EXPECTED_EDIT_PILL_COUNT: 3, // 编辑模式顶部三枚悬浮控制胶囊预期总数
  EDIT_EXIT_BEFORE_EXPIRE_MS: 129, // 编辑模式胶囊 130ms 退场到期前 1ms 检查点
  ASSISTANT_THREAD_SELECTOR: ".sd-assistant-thread", // 悬浮对话助手面板根容器类名选择器
  QUICK_NOTE_WIDGET_ID: "w-quick-note", // 验证局部回滚保留并发状态的速记便签组件标识
  QUICK_NOTE_ARIA: "调试命令速记", // 速记便签卡片与文本域无障碍名称
  QUICK_NOTE_CONCURRENT_TEXT: "concurrent note preserved during placement rollback", // 落位失败回滚期间并发写入的便签正文
  PRIMARY_PROJECT_ROW_SELECTOR: '[data-project-id="proj-smartdesktop"]', // 活跃项目首行行级右键目标选择器
  STALE_PLACEMENT_FAIL_MESSAGE: "stale placement rpc rejected", // 并发旧落位请求延迟失败测试错误文案
  DRAG_SCALE_TOLERANCE: 0.002, // 拖拽外扩 1.02 倍几何矩形比对容差
  EXPECTED_DRAG_SCALE: 1.02, // 编辑态拖拽卡片时的预期中心外扩倍率
  EXPECTED_SMALL_GRID_COL: "1 / span 2", // 项目舱切换至小尺寸后的预期列网格样式值
  EXPECTED_MEDIUM_GRID_ROW: "1 / span 2", // 项目舱切换至中尺寸后的预期行网格样式值
  STREAMING_SNAPSHOT_A: { id: "turn-1", text: "a" }, // 流式更新回归测试初始非空快照
  STREAMING_SNAPSHOT_B: { id: "turn-1", text: "ab" }, // 流式更新回归测试稳定基线快照
  STREAMING_SNAPSHOT_C: { id: "turn-1", text: "abc" }, // 流式更新回归测试首段增量快照
  STREAMING_SNAPSHOT_D: { id: "turn-1", text: "abcd" }, // 流式更新回归测试次段增量快照
  STREAMING_SNAPSHOT_E: { id: "turn-1", text: "abcde" }, // 流式更新回归测试末段增量快照
  EXPECTED_STREAMING_DELTA_RENDERS: 3, // 连续三次流式增量更新零冗余同步重渲染的预期渲染增量
} as const;
