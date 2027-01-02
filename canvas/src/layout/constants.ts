// 定义桌面画布网格排版、点击穿透热区采集与拖拽交互统一常量。

/** 画布网格布局、热区防抖与拖拽提示常量集合。 */
export const LAYOUT_CONSTANTS = {
  HIT_REGION_DEBOUNCE_MS: 50, // 热区矩形同步给原生点击穿透层的防抖毫秒数
  HIT_REGION_ATTR: "data-hit-region", // 标记桌面交互热区元素的 DOM 属性名称
  HIT_ID_ATTR: "data-hit-id", // 标记原生玻璃背板池复用唯一标识的 DOM 属性名称
  CORNER_RADIUS_ATTR: "data-corner-radius", // 标记原生玻璃背板圆角值的 DOM 属性名称
  GLASS_STYLE_ATTR: "data-glass-style", // 标记原生玻璃背板材质风格的 DOM 属性名称
  TINT_COLOR_ATTR: "data-tint-color", // 标记原生彩色液态玻璃微染六位十六进制色值的 DOM 属性名称
  HOVERED_ATTR: "data-hovered", // 标记桌面常态指针悬浮同步状态的 DOM 属性名称
  STYLE_ATTR: "style", // 标记元素内联样式的 DOM 属性名称
  CLASS_ATTR: "class", // 标记元素样式类名的 DOM 属性名称
  STYLE_DECLARATION_SEPARATOR: ";", // 内联样式属性声明列表的分号分隔符
  STYLE_COLON_SEPARATOR: ":", // 内联样式属性名与取值的冒号分隔符
  HIT_UNTRANSFORMED_ATTR: "data-hit-untransformed", // 标记热区采集需通过逆变换剥离 CSS 动画偏移与缩放的属性名称
  HIT_REGION_ACTIVE_VALUE: "true", // 声明元素纳入点击穿透热区采集的属性值
  HOVERED_FALSE_VALUE: "false", // 声明热区当前处于非悬浮态的属性值
  HIT_REGION_SELECTOR: '[data-hit-region="true"]', // 查询全部活跃交互热区元素的 CSS 选择器
  MAX_HIT_ID_LENGTH: 128, // 热区稳定标识最大允许字符长度
  MAX_CORNER_RADIUS_PX: 9999, // 热区圆角值最大允许像素数
  MATRIX_2D_PREFIX: "matrix(", // 标准 2D CSS 计算变换矩阵字符串前缀
  MATRIX_3D_PREFIX: "matrix3d(", // 标准 3D CSS 计算变换矩阵字符串前缀
  MATRIX_CLOSE_SUFFIX: ")", // CSS 计算变换矩阵字符串闭合括号后缀
  TRANSFORM_NONE_VALUE: "none", // CSS 计算样式无变换时的标准关键字
  MATRIX_2D_LENGTH: 6, // 2D 变换矩阵包含的标量元素数量
  MATRIX_3D_LENGTH: 16, // 3D 变换矩阵包含的标量元素数量
  MATRIX_2D_SCALE_X_INDEX: 0, // 2D 变换矩阵中水平缩放分量 a 的数组索引
  MATRIX_2D_SCALE_Y_INDEX: 3, // 2D 变换矩阵中垂直缩放分量 d 的数组索引
  MATRIX_2D_TX_INDEX: 4, // 2D 变换矩阵中水平位移分量 tx 的数组索引
  MATRIX_2D_TY_INDEX: 5, // 2D 变换矩阵中垂直位移分量 ty 的数组索引
  MATRIX_3D_SCALE_X_INDEX: 0, // 3D 变换矩阵中水平缩放分量 m11 的数组索引
  MATRIX_3D_SCALE_Y_INDEX: 5, // 3D 变换矩阵中垂直缩放分量 m22 的数组索引
  MATRIX_3D_TX_INDEX: 12, // 3D 变换矩阵中水平位移分量 m41 的数组索引
  MATRIX_3D_TY_INDEX: 13, // 3D 变换矩阵中垂直位移分量 m42 的数组索引
  TRANSFORM_ORIGIN_DEFAULT_RATIO: 0.5, // 未解析出有效变换原点时默认采用的居中比例
  PERCENT_SUFFIX: "%", // CSS 百分比长度单位后缀
  PERCENT_DIVISOR: 100, // CSS 百分比值换算为比例系数的除数
  ORIGIN_LEFT_KEYWORD: "left", // CSS 变换原点左侧关键字
  ORIGIN_RIGHT_KEYWORD: "right", // CSS 变换原点右侧关键字
  ORIGIN_TOP_KEYWORD: "top", // CSS 变换原点顶部关键字
  ORIGIN_BOTTOM_KEYWORD: "bottom", // CSS 变换原点底部关键字
  ORIGIN_CENTER_KEYWORD: "center", // CSS 变换原点居中关键字
  GRID_GAP_PX: 14, // 桌面相邻小组件之间的网格间距像素值
  SAFE_EDGE_PADDING_PX: 24, // 画布四周安全留白边距像素值
  DRAG_AUTO_LOCK_TOAST_MS: 1800, // 拖拽自动锁定轻提示显示时长毫秒数
  MIN_REGION_DIMENSION_PX: 1, // 有效交互热区矩形允许的最小宽高像素阈值
  MIN_CELL_DIMENSION_PX: 1, // 网格单元格换算保护的最小宽高像素阈值
  CENTER_ZONE_MIN_COLUMNS: 6, // 启用水平中央壁纸呼吸区惩罚的最小网格总列数
  CENTER_ZONE_COL_DIVISOR: 3, // 划分左轨、中央呼吸区与右轨的等分列除数
  CENTER_ZONE_MIN_ROWS: 4, // 启用垂直中央视觉区惩罚的最小网格总行数
  CENTER_ZONE_ROW_DIVISOR: 4, // 计算上下边缘安全行数的总行除数
  CENTER_COL_PENALTY_WEIGHT: 40, // 候选落位每侵入一列中央呼吸区叠加的距离惩罚权重
  CENTER_CORE_CELL_PENALTY_WEIGHT: 25, // 候选落位每侵入一个核心中央单元格叠加的距离惩罚权重
  OPPOSITE_RAIL_PENALTY_WEIGHT: 32, // 候选落位跨越画布中线迁移至对侧轨道时的距离惩罚权重
  HALF_DIVISOR: 2, // 计算网格中线与矩形水平中心点使用的二分除数
  MOTION_SUBPIXEL_EPSILON_PX: 1, // 判定小组件位置变化时忽略的亚像素位移阈值
  MOTION_SCALE_EPSILON: 0.015, // 判定小组件尺寸形变时忽略的微小缩放误差阈值
  CONTAINER_RESIZE_EPSILON_PX: 2, // 判定画布容器尺寸突变以跳过布局动效的像素阈值
  MOTION_COUNTER_SCALE_MIN: 0.2, // 反缩放计算时防止内容过度放大的最小缩放下界
  MOTION_SAMPLE_STEPS: 20, // 缩放形变生成同步反缩放线性关键帧的采样步数
  MOTION_REFLOW_MS: 380, // 纯位移重排与布局调整动效时长毫秒数
  MOTION_RESIZE_MS: 360, // 小组件尺寸形变与档位切换动效时长毫秒数
  MOTION_SETTLE_MS: 260, // 拖拽移动与手柄缩放松手吸附落位动效时长毫秒数
  MOTION_CONTENT_OPACITY_MS: 220, // 缩放形变期间内部内容轻柔稳定透明度过渡时长毫秒数
  MOTION_CONTENT_START_OPACITY: 0.78, // 缩放形变开始时内部内容稳定过渡的起始透明度
  MOTION_CONTENT_OPACITY_EASING: "ease-out", // 缩放形变期间内部内容稳定过渡缓动函数
  MOTION_SAMPLED_EASING: "linear", // 预采样分段贝塞尔关键帧播放使用的线性缓动标识
  MOTION_SNAP_GHOST_GLIDE_MS: 160, // 编辑态吸附预览虚框跨格滑行动效时长毫秒数
  SNAP_SIZE_SEPARATOR: "×", // M4 吸附预览虚框右下角尺码角标宽高分隔符
  MOTION_WIDGET_EXIT_MS: 200, // 组件归档或删除后无交互退出幽灵保留时长毫秒数
  BEZIER_NEWTON_MAX_ITERATIONS: 8, // 三次贝塞尔曲线牛顿迭代求解最大步数
  BEZIER_BISECT_MAX_ITERATIONS: 16, // 三次贝塞尔曲线二分兜底求解最大步数
  BEZIER_EPSILON: 1e-6, // 三次贝塞尔曲线求解收敛精度容差
  MOTION_NUMBER_PRECISION: 4, // 关键帧数值序列化保留的最大小数位数
  MOTION_ZERO_THRESHOLD: 1e-4, // 关键帧变换数值归零防科学计数法阈值
  REDUCED_MOTION_MEDIA_QUERY: "(prefers-reduced-motion: reduce)", // 检测系统减弱动态效果偏好的媒体查询表达式
  WIDGET_EXITING_ATTR_VALUE: "true", // 标记无交互退出幽灵节点的属性取值
  WIDGET_EXIT_TINT_CSS_VAR: "--sd-widget-tint", // 退出幽灵节点注入模块微染主色的 CSS 变量名
  OVERLAY_EXIT_HUD_MS: 130, // HUD 背板与 Smart Prompt Bar 对称退场时长毫秒数
  OVERLAY_EXIT_EDIT_MS: 130, // 编辑模式顶部控制胶囊对称退场时长毫秒数
  OVERLAY_EXIT_CONTEXT_MENU_MS: 90, // 右键上下文菜单对称退场时长毫秒数
  OVERLAY_EXIT_DRAWER_MS: 140, // 历史收纳抽屉对称退场时长毫秒数
  OVERLAY_EXIT_ASSISTANT_THREAD_MS: 130, // 悬浮对话助手面板对称退场时长毫秒数
  OVERLAY_EXIT_TOAST_MS: 180, // 底部自动锁定轻提示对称退场时长毫秒数
  OVERLAY_EXIT_KIND_HUD_BACKDROP: "hud-backdrop", // HUD 背景背板退场态标记值
  OVERLAY_EXIT_KIND_EDIT_BAR: "edit-bar", // 编辑模式顶部控制胶囊退场态标记值
  OVERLAY_EXIT_KIND_PROMPT_BAR: "prompt-bar", // Smart Prompt Bar 退场态标记值
  OVERLAY_EXIT_KIND_CONTEXT_MENU: "context-menu", // 右键上下文菜单退场态标记值
  OVERLAY_EXIT_KIND_DRAWER: "drawer", // 历史收纳抽屉退场态标记值
  OVERLAY_EXIT_KIND_ASSISTANT_THREAD: "assistant-thread", // 悬浮对话助手面板退场态标记值
  OVERLAY_EXIT_KIND_TOAST: "toast", // 底部自动锁定轻提示退场态标记值
  GHOST_FORGE_HIT_ID: "sd-ghost-forge", // 桌面 Rust 插件锻造骨架卡上报原生玻璃背板的稳定标识
  GHOST_FORGE_CORNER_RADIUS_PX: 22, // 桌面 Rust 插件锻造骨架卡圆角像素值
  GHOST_FORGE_GLASS_STYLE: "clear", // 桌面 Rust 插件锻造骨架卡原生液态玻璃风格
  GHOST_FORGE_DEFAULT_W: 4, // 桌面锻造骨架卡默认占据网格列数
  GHOST_FORGE_DEFAULT_H: 2, // 桌面锻造骨架卡默认占据网格行数
  GHOST_FORGE_TITLE: "正在锻造 Rust 插件小组件…", // 桌面锻造骨架卡主标题文案
  GHOST_FORGE_AUTO_FIX_KEYWORD: "修复", // 判定当前锻造阶段为自动修复的关键词
  GHOST_FORGE_AUTO_FIX_LABEL: "自动修复", // 锻造第 4 步自动修复阶段的替换文案
  GHOST_FORGE_AUTO_FIX_STEP: 4, // 锻造流程中触发自动修复文案替换的步骤序号
  SCRIM_CORNER_RADIUS_PX: 0, // 全屏透明点击关闭背板热区的默认圆角像素值
  SCRIM_GLASS_STYLE: "none", // 全屏透明点击关闭背板热区的默认无原生玻璃风格
  POPOVER_FALLBACK_VIEWPORT_W_PX: 1440, // 无浏览器窗口环境下的默认视口宽度兜底像素值
  POPOVER_FALLBACK_VIEWPORT_H_PX: 900, // 无浏览器窗口环境下的默认视口高度兜底像素值
  POPOVER_WIDGET_SELECTOR_PREFIX: '[data-widget-id="', // 按小组件编号查询锚点 DOM 元素的选择器前缀
  POPOVER_WIDGET_SELECTOR_SUFFIX: '"]', // 按小组件编号查询锚点 DOM 元素的选择器后缀
  POPOVER_ORIGIN_CENTER: "center center", // 侧边浮层居中兜底时的缩放动画原点
  POPOVER_ORIGIN_LEFT_TOP: "left top", // 侧边浮层位于锚点右侧时的缩放动画原点
  POPOVER_ORIGIN_RIGHT_TOP: "right top", // 侧边浮层位于锚点左侧时的缩放动画原点
  POPOVER_ORIGIN_CENTER_TOP: "center top", // 侧边浮层位于锚点下方时的缩放动画原点
  POPOVER_ORIGIN_CENTER_BOTTOM: "center bottom", // 侧边浮层位于锚点上方时的缩放动画原点
  RESIZE_EVENT_NAME: "resize", // 监听窗口尺寸变化以刷新侧边浮层定位的事件名
} as const;

/** 与原生 Core Animation 同频的三次贝塞尔缓动控制点常量集合。 */
export const MOTION_BEZIER_CURVES = {
  REFLOW: [0.22, 1, 0.36, 1] as const, // 纯位移重排与吸附虚框无过冲平滑曲线控制点
  RESIZE_SETTLE: [0.22, 1.06, 0.36, 1] as const, // 尺寸形变与拖拽松手落位微过冲曲线控制点
  LINEAR: [0, 0, 1, 1] as const, // 线性默认控制点
} as const;

/** MutationObserver 监听热区属性变化时关注的 DOM 属性白名单。 */
export const HIT_REGION_OBSERVED_ATTRIBUTES = [
  LAYOUT_CONSTANTS.HIT_REGION_ATTR,
  LAYOUT_CONSTANTS.HIT_UNTRANSFORMED_ATTR,
  LAYOUT_CONSTANTS.HIT_ID_ATTR,
  LAYOUT_CONSTANTS.CORNER_RADIUS_ATTR,
  LAYOUT_CONSTANTS.GLASS_STYLE_ATTR,
  LAYOUT_CONSTANTS.TINT_COLOR_ATTR,
  LAYOUT_CONSTANTS.HOVERED_ATTR,
  LAYOUT_CONSTANTS.STYLE_ATTR,
  LAYOUT_CONSTANTS.CLASS_ATTR,
] as const; // 影响热区几何尺寸、逆变换、原生玻璃风格、微染色或悬浮态的关键属性列表

/** 不影响热区几何矩形的高频追光与微距倾斜 CSS 变量前缀列表。 */
export const HIT_REGION_VOLATILE_STYLE_VAR_PREFIXES = [
  "--sd-ptr-", // 60fps/30fps 镜面追光坐标与淡出变量前缀
  "--sd-tilt-", // 60fps/30fps 内部微距 3D 倾斜变量前缀
] as const;
