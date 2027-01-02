// 定义通用小组件模板骨架、预设尺寸网格映射、缩放范围与拖拽交互统一常量。
import type { SizeHint } from "@bridge/types";

/** 预设尺寸档位对应的桌面网格行列尺寸结构。 */
export interface SizePresetDimensions {
  readonly w: number;
  readonly h: number;
}

/** 通用小组件宿主外壳、编辑态控件与拖拽缩放交互常量集合。 */
export const WIDGET_CORE_CONSTANTS = {
  OUTER_CORNER_RADIUS_PX: 22, // 桌面小组件外层原生玻璃圆角像素值
  MIN_GRID_W: 2, // 编辑态手柄缩放允许的最小网格宽度
  MIN_GRID_H: 2, // 编辑态手柄缩放允许的最小网格高度
  DRAG_THRESHOLD_PX: 4, // 区分普通点击与开启位置拖拽的最小指针位移像素阈值
  GLASS_STYLE_IDLE: "clear", // 桌面常态小组件上报给原生的玻璃背板样式
  GLASS_STYLE_DRAGGING: "regular", // 拖拽或缩放激活态小组件上报给原生的玻璃背板样式
  LOCKED_DRAG_HINT: "请先点击左上角解锁后再拖动", // 编辑态尝试拖动已锁定小组件时的轻提示文案
  AUTO_LOCK_TOAST_TEXT: "已固定位置", // 拖拽移动或缩放落位自动上锁后的轻提示文案
  RESIZE_HANDLE_ARIA_PREFIX: "缩放小组件尺寸：", // 右下角圆弧缩放手柄无障碍标签前缀
  SANDBOX_FALLBACK_LABEL: "沙箱微组件", // 沙箱模式小组件占位展示文案
  UNKNOWN_TEMPLATE_FALLBACK: "暂不支持的小组件模板", // 未在注册表匹配到模板时的兜底展示文案
  PRIMARY_MOUSE_BUTTON: 0, // 触发拖拽与缩放手势的鼠标主键编号
  DRAG_SCALE: 1.02, // 拖拽移动过程中小组件轻微浮起放大倍率
  SANDBOX_GLASS_TINT_HEX: "#5AC8FA", // 隔离沙箱微组件默认天蓝液态玻璃微染色
  WIDGET_BODY_ATTR_VALUE: "true", // 供原生离屏视觉体检定位小组件主体容器的属性值
  WIDGET_EYEBROW_ATTR_VALUE: "true", // 供视觉回归断言稳定定位外层语义微标容器的属性值
  MENU_ITEM_ID_ATTR: "data-menu-item-id", // 列表行或芯片元素标注右键上下文定位标识的数据属性名
  MENU_ITEM_ID_SELECTOR: "[data-menu-item-id]", // 向上查找最近右键命中行项标识的 CSS 属性选择器
  ENTER_STAGGER_STEP_MS: 24, // 桌面小组件按网格坐标错峰入场的单格步进延迟毫秒数
  ENTER_STAGGER_MAX_MS: 240, // 桌面小组件错峰入场延迟的上限毫秒数
  BACKDROP_CROSSFADE_MS: 320, // 动态背景图或封面切换时的双槽交叉淡入淡出时长毫秒数
  STYLE_BUTTON_ARIA_PREFIX: "定制小组件外观：", // 编辑态右上角调色盘微标无障碍标签前缀
  DROP_IMAGE_HINT_TEXT: "松手设为模糊背景图", // 拖入本地图片悬停卡片时的底部轻浮提示文案
  DROP_IMAGE_INVALID_TOAST: "仅支持拖入 PNG、JPG、WebP 或 HEIC 图片文件", // 拖入非图片文件时的轻提示文案
  DROP_IMAGE_TOO_LARGE_TOAST: "图片体积超过 10MB 上限，请压缩后再拖入", // 拖入超大图片文件时的轻提示文案
  DROP_IMAGE_FAILED_TOAST: "读取拖入图片失败，请重试", // 拖入图片编码或应用失败时的轻提示文案
  DROP_IMAGE_APPLIED_TOAST: "已设为模糊背景图", // 拖入图片成功应用后的轻提示文案
  DROP_IMAGE_EXTENSIONS: [".png", ".jpg", ".jpeg", ".webp", ".heic"] as const, // 允许拖入卡片设为背景图的图片后缀白名单
  DROP_IMAGE_MIMES: ["image/png", "image/jpeg", "image/webp", "image/heic", "image/heif"] as const, // 允许拖入卡片设为背景图的图片 MIME 白名单
  DATA_TRANSFER_FILES_TYPE: "Files", // 拖拽事件载荷包含本地文件的标准类型标识
  DATA_URL_BASE64_MARKER: ";base64,", // FileReader DataURL 中 Base64 正文前的标准分隔标记
  COMPACT_CARD_MAX_GRID_W: 2, // 窄卡片单列紧凑布局的最大网格宽度阈值
  PLUGIN_SETTINGS_BUTTON_ARIA_PREFIX: "打开插件参数设置：", // 编辑态插件参数微标无障碍标签前缀
  ZEN_PILL_CORNER_RADIUS_PX: 21, // 42px 高迷你胶囊折叠态同步原生玻璃底座的圆角像素值
  ZEN_PILL_EXPAND_ARIA_PREFIX: "展开小组件卡片：", // 单击迷你胶囊还原完整卡片的无障碍标签前缀
  ZEN_PILL_LOCKED_BADGE: "已锁定", // 迷你胶囊折叠态下已锁定小组件的紧凑状态徽标文案
  ZEN_PILL_ACTIVE_BADGE: "展开", // 迷你胶囊折叠态默认紧凑状态徽标文案
  ZEN_PILL_PLUGIN_PENDING_BADGE: "待授权", // 迷你胶囊折叠态下待授权插件的状态徽标文案
  ZEN_PILL_PLUGIN_RUNNING_BADGE: "运行中", // 迷你胶囊折叠态下运行中插件的状态徽标文案
  ZEN_PILL_PLUGIN_ERROR_BADGE: "异常", // 迷你胶囊折叠态下异常插件的状态徽标文案
} as const;

/** 小、中、大、超大四档语义尺寸对应的标准桌面网格宽高映射表。 */
export const SIZE_PRESET_GRID: Readonly<Record<SizeHint, SizePresetDimensions>> = {
  S: { w: 2, h: 2 }, // 小尺寸档位对应的 2x2 网格尺寸
  M: { w: 4, h: 2 }, // 中尺寸档位对应的 4x2 网格尺寸
  L: { w: 4, h: 3 }, // 大尺寸档位对应的 4x3 网格尺寸
  XL: { w: 6, h: 4 }, // 超大尺寸档位对应的 6x4 网格尺寸
};

/** 全部内置小组件默认支持的尺寸档位顺序列表。 */
export const SUPPORTED_SIZES_ALL: readonly SizeHint[] = ["S", "M", "L", "XL"] as const; // 右键菜单尺寸切换选项顺序

/** Rust 插件待授权、异常与停用门禁卡片使用的中文文案与状态常量集合。 */
export const RUST_PLUGIN_GATE_CONSTANTS = {
  SOURCE_AI_LABEL: "AI 编译", // AI 自动编写并编译的 Rust 插件来源徽章文案
  SOURCE_LOCAL_LABEL: "本地", // 本地 Plugins 目录扫描发现的 Rust 插件来源徽章文案
  BUILD_RUSTC_LABEL: "rustc", // 单文件零依赖 rustc 构建形态徽章文案
  BUILD_CARGO_LABEL: "Cargo", // 本地标准 Cargo 项目构建形态徽章文案
  STATUS_PENDING_LABEL: "待授权", // pending_approval 插件状态微标文案
  STATUS_COMPILE_ERROR_LABEL: "编译失败", // compile_error 插件状态微标文案
  STATUS_RUNTIME_ERROR_LABEL: "运行异常", // runtime_error 插件状态微标文案
  STATUS_STOPPED_LABEL: "已停用", // stopped 插件状态微标文案
  PERM_SYSTEM_METRICS_LABEL: "系统指标", // readSystemMetrics 权限胶囊展示文案
  PERM_SUBPROCESS_LABEL: "本地子进程", // spawnSubprocess 权限胶囊展示文案
  PERM_LOCALHOST_LABEL: "回环网络", // networkLocalhost 权限胶囊展示文案
  PERM_FS_READ_LABEL: "只读路径", // readFilesystemPaths 非空时的权限胶囊展示文案
  PERM_MINIMAL_LABEL: "最小只读权限", // 未声明额外敏感权限时的兜底权限胶囊文案
  SOURCE_SHOW_LABEL: "查看 Rust 源码", // 折叠态展开源码预览按钮文案
  SOURCE_HIDE_LABEL: "收起源码", // 展开态收起源码预览按钮文案
  APPROVE_BUTTON_LABEL: "批准并运行", // 待授权卡片批准插件主操作按钮文案
  APPROVE_LOADING_LABEL: "启动中…", // 批准或启动插件 RPC 执行中的加载态按钮文案
  REMOVE_BUTTON_LABEL: "移除", // 移除插件及绑定卡片的次操作按钮文案
  RETRY_ENABLE_LABEL: "重新启用", // 编译失败或运行异常卡片的重新启用快捷按钮文案
  START_PLUGIN_LABEL: "启动插件", // 已停用卡片的重新启动插件主操作按钮文案
  PROCESSING_LABEL: "处理中…", // 启停或移除插件执行中的通用加载态文案
  STOPPED_NOTICE_TEXT: "该 Rust 插件当前已停用，重新启动后将恢复实时数据采集。", // stopped 态卡片主体说明文案
  COMPILE_ERROR_FALLBACK: "Rust 插件编译未通过，请检查源码或本机工具链配置。", // compile_error 且无 lastError 时的兜底诊断说明
  RUNTIME_ERROR_FALLBACK: "Rust 插件子进程异常退出并已触发熔断保护。", // runtime_error 且无 lastError 时的兜底诊断说明
  ROOT_CAUSE_COMPILE_PREFIX: "编译检查未通过：", // 编译异常态 1 句人话根因前缀
  ROOT_CAUSE_RUNTIME_PREFIX: "插件运行中断并触发熔断：", // 运行异常态 1 句人话根因前缀
  ROOT_CAUSE_MAX_LEN: 72, // 异常态 1 句人话根因摘要截断最大字符数
} as const;
