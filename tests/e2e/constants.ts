// 定义 Playwright 业务全链路 E2E 测试使用的预设路由、选择器、坐标步长与断言常量。

/** 业务 E2E 测试使用的视口、预设路径、组件标识与拖拽参数常量集合。 */
export const E2E_CONSTANTS = {
  LIGHT_WARM_URL: "/?visualPreset=light-warm", // 亮色温暖波浪壁纸仿真预设访问路径
  VIEWPORT_WIDTH: 1440, // 基准桌面视口宽度像素值
  VIEWPORT_HEIGHT: 900, // 基准桌面视口高度像素值
  EXPECTED_WIDGET_COUNT: 5, // 共享夹具冷启动预期展示的桌面小组件总数
  PROJECT_WIDGET_ID: "w-project-pods", // 活跃项目舱小组件标识
  PROJECT_WIDGET_ARIA: "活跃项目", // 活跃项目舱无障碍区域名称
  PRIMARY_PROJECT_ID: "proj-smartdesktop", // 首条活跃项目行数据标识
  PRIMARY_PROJECT_PATH: "/Users/developer/Projects/SmartDesktop", // 首条活跃项目本地绝对路径
  PRIMARY_FOLDER_BTN_ARIA: "打开项目文件夹 SmartDesktop", // 首条项目行左侧蓝色文件夹按钮无障碍标签
  PRIMARY_ITERM_BTN_ARIA: "iTerm2 SmartDesktop", // 首条项目行右侧 iTerm2 按钮无障碍标签
  PROJECT_PODS_TINT_HEX: "#0A84FF", // 常用项目模块预期上报的蓝宝石微染色值
  HOVERED_CARD_CLASS: "sd-widget-hovered", // 桌面常态悬浮小组件卡片挂载的缩放微光类名
  IDLE_CORNER_X: 2, // 将鼠标移离全部小组件的画布安全左上角横坐标
  IDLE_CORNER_Y: 2, // 将鼠标移离全部小组件的画布安全左上角纵坐标
  EXPECTED_POINTER_EVENTS_AUTO: "auto", // 常态无需预悬停即可直接单击按钮的预期 pointer-events 值
  EXPECTED_HOVER_SCALE: 1.02, // 桌面常态悬浮卡片预期的 CSS transform 缩放倍率
  HOVER_SCALE_TOLERANCE: 0.005, // 悬浮放大矩阵缩放系数允许的浮点误差
  UNSCALED_HIT_RECT_TOLERANCE_PX: 0.5, // 验证零双重缩放时热区宽高与未悬浮基础矩形允许的误差像素
  QUICK_NOTE_ARIA: "调试命令速记", // 速记便签文本域无障碍标签
  UPDATED_NOTE_TEXT: "pnpm --dir canvas build\n./scripts/test-e2e-visual.sh", // 便签持久化测试写入正文
  CONTEXT_MENU_WIDTH_PX: 188, // Apple 原生右键上下文菜单固定宽度像素值
  CONTEXT_MENU_RADIUS_CSS: "14px", // 右键上下文菜单预期圆角样式值
  CONTEXT_MENU_POSITION_CSS: "fixed", // 右键上下文菜单必须采用视口固定定位防止被画布裁切
  CONTEXT_MENU_SAFE_MARGIN_PX: 12, // 右键上下文菜单距离视口四边最小安全留白像素值
  CONTEXT_MENU_WIDTH_TOLERANCE_PX: 1.5, // 右键菜单宽度渲染测量允许像素误差
  HIT_REGION_HEIGHT_TOLERANCE_PX: 2.5, // 尺寸切换后热区高度同步允许像素误差
  MIN_RESIZE_HEIGHT_SHRINK_PX: 40, // 项目舱由大切换至中预期高度最小缩减像素
  DRAG_MOVE_DELTA_X_PX: 460, // 编辑态拖拽移动卡片的水平位移像素
  DRAG_MOVE_DELTA_Y_PX: 120, // 编辑态拖拽移动卡片的垂直位移像素
  DRAG_MOVE_MIN_SHIFT_X_PX: 200, // 拖拽移动落位后预期的最小水平位移像素
  DRAG_MOVE_MIN_SHIFT_Y_PX: 50, // 拖拽移动落位后预期的最小垂直位移像素
  RESIZE_HANDLE_DELTA_X_PX: 140, // 拖拽右下角缩放手柄的水平扩展像素
  RESIZE_HANDLE_DELTA_Y_PX: 120, // 拖拽右下角缩放手柄的垂直扩展像素
  RESIZE_MIN_GROWTH_PX: 60, // 手柄缩放落位后预期的宽高最小增长像素
  MOUSE_DRAG_STEPS: 12, // 模拟真实鼠标拖拽的分段移动步数
  EDIT_DESKTOP_MENU_LABEL: "编辑桌面…", // 右键菜单进入编辑模式文案
  UNLOCK_MENU_LABEL: "解除锁定", // 右键菜单解除已锁定卡片文案
  OPEN_FINDER_MENU_LABEL: "在 Finder 中打开", // 右键菜单项目舱专属打开 Finder 文案
  ARCHIVE_MENU_LABEL: "收纳到历史抽屉", // 右键菜单收纳归档文案
  SIZE_SMALL_LABEL: "小", // 右键菜单小尺寸档位文案
  SIZE_MEDIUM_LABEL: "中", // 右键菜单中尺寸档位文案
  SIZE_LARGE_LABEL: "大", // 右键菜单大尺寸档位文案
  EDIT_DONE_ARIA: "完成桌面编辑", // 编辑态顶部完成胶囊无障碍标签
  LOCK_BADGE_ARIA: "锁定小组件位置", // 编辑态未锁定圆标无障碍标签
  UNLOCK_BADGE_ARIA: "解锁小组件位置", // 编辑态已锁定圆标无障碍标签
  PROJECT_RESIZE_HANDLE_ARIA: "缩放小组件尺寸：活跃项目", // 项目舱右下角缩放手柄无障碍标签
  PRIMARY_PORT_BADGE_ARIA: "在浏览器打开端口 SmartDesktop :5173", // 项目舱首行活跃端口微标无障碍标签
  PRIMARY_PORT_URL: "http://localhost:5173", // 点击项目舱活跃端口微标预期跳转的本地地址
  EDIT_DRAWER_ARIA: "切换历史收纳抽屉", // 编辑模式顶部历史收纳抽屉切换胶囊无障碍标签
  HISTORY_DRAWER_ARIA: "历史收纳抽屉", // 右侧历史收纳抽屉对话框无障碍标签
  HISTORY_DRAWER_HIT_ID: "sd-history-drawer", // 历史收纳抽屉同步原生玻璃背板池的热区标识
  HISTORY_DRAWER_CORNER_RADIUS: 22, // 历史收纳抽屉热区预期圆角像素值
  HISTORY_DRAWER_GLASS_STYLE: "regular", // 历史收纳抽屉热区预期原生玻璃样式
  ARCHIVED_BLOCKS_ID: "w-archived-blocks", // 共享夹具首条归档积木卡片标识
  ARCHIVED_BLOCKS_RESTORE_LOCKED_ARIA: "恢复并锁定小组件：本周交付进度", // 首条归档卡片锁定恢复按钮无障碍标签
  ARCHIVED_SANDBOX_DELETE_ARIA: "永久删除小组件：MVP 倒计时", // 次条归档卡片永久删除按钮无障碍标签
  INITIAL_ARCHIVED_CARD_COUNT: 2, // 共享夹具初始历史抽屉归档卡片数量
  EXPECTED_WIDGET_COUNT_AFTER_RESTORE: 6, // 恢复一张归档卡片后桌面预期活跃小组件总数
  DRAWER_EMPTY_TITLE: "暂无已收纳小组件", // 历史收纳抽屉清空后的预期空态提示文案
  ESCAPE_KEY: "Escape", // 逐层关闭浮层与编辑模式的键盘按键名
  FORBIDDEN_IDLE_TEXTS: ["桌面态", "刷新信号", "L 0.", "Mock 预览", "0,0", "4×3"] as const, // 纯净桌面常态严禁出现的调试文案与网格坐标列表
} as const;
