// 定义内置 Schema 小组件模板使用的语义微标、菜单文案、防抖时长与体积换算常量。
import type { SizeHint } from "@bridge/types";

/** 内置 Schema 小组件模块展示文案与交互参数常量集合。 */
export const SCHEMA_WIDGET_CONSTANTS = {
  EYEBROW_PROJECTS: "常用项目", // 活跃项目舱极轻语义微标文案
  EYEBROW_NOTE: "快捷便签", // 速记便签暖金极轻语义微标文案
  EYEBROW_PORTS: "本地端口", // 本地服务雷达极轻语义微标文案
  EYEBROW_BRIEF: "上下文简报", // 上下文简报极轻语义微标文案
  EYEBROW_INBOX: "最近文件", // 临时收件浮岛极轻语义微标文案
  MENU_OPEN_FINDER: "在 Finder 中打开", // 项目舱与上下文简报右键菜单打开目录文案
  MENU_REVEAL_FINDER: "在 Finder 中显示", // 收件浮岛右键菜单定位文件文案
  MENU_OPEN_BROWSER: "在浏览器中打开", // 端口雷达右键菜单打开地址文案
  MENU_COPY_URL: "复制服务地址", // 端口雷达右键菜单复制地址文案
  MENU_COPY_PATH: "复制文件路径", // 收件浮岛右键菜单复制路径文案
  MENU_COPY_NOTE: "复制便签内容", // 便签右键菜单复制正文文案
  MENU_REFRESH_BRIEF: "刷新摘要", // 上下文简报右键菜单刷新信号文案
  ACTION_FINDER_LABEL: "Finder", // 项目行快捷打开 Finder 按钮文案与提示
  ACTION_ITERM_LABEL: "iTerm2", // 项目行快捷打开终端按钮文案与提示
  ACTION_OPEN_FOLDER_ARIA: "打开项目文件夹", // 项目行左侧彩色文件夹按钮无障碍标签
  ACTION_QUICK_LOOK_ARIA: "快速预览", // 收件浮岛文件芯片单击快速预览无障碍标签
  ACTION_COPY_ARIA: "复制", // 行项快捷复制按钮无障碍标签
  ACTION_OPEN_ARIA: "打开", // 行项快捷打开链接按钮无障碍标签
  ACTION_FINDER_ARIA: "在 Finder 中打开", // 行项快捷定位目录无障碍标签
  EMPTY_PROJECTS_TEXT: "暂无近期活跃项目", // 项目列表为空时的占位提示文案
  EMPTY_PORTS_TEXT: "暂无运行中的本地端口", // 监听端口为空时的占位提示文案
  EMPTY_INBOX_TEXT: "暂无近期下载或截图", // 收件列表为空时的占位提示文案
  EMPTY_LIST_TEXT: "暂无条目", // 通用积木列表为空时的默认占位文案
  NO_BRANCH_FALLBACK: "-", // 非 Git 目录分支名兜底符号
  PDF_FILE_EXTENSION: "pdf", // 识别收件浮岛 PDF 珊瑚红芯片的扩展名标识
  WORKSTREAM_UNIT: "条主线", // 上下文简报底部主线计数单位文案
  QUICK_NOTE_SAVE_DEBOUNCE_MS: 400, // 速记便签输入防抖持久化毫秒数
  BYTES_PER_KB: 1024, // 文件大小千字节换算基数
  BYTES_PER_MB: 1048576, // 文件大小兆字节换算基数
  PROGRESS_DEFAULT_MAX: 100, // 积木进度条未声明上限时的默认最大值
  PROGRESS_MAX_PCT: 100, // 进度条宽度百分比上限值
  LARGE_GRID_HEIGHT_THRESHOLD: 3, // 上下文简报切换 4 行摘要与展示主线列表的网格高度阈值
} as const;

/** 五大内置 Apple Tinted Liquid Glass 模块的官方六位十六进制微染主色板。 */
export const WIDGET_TINT_PALETTE = {
  PROJECT_PODS: "#0A84FF", // 常用项目模块 Sapphire Blue 液态玻璃微染色
  QUICK_NOTE: "#FF9F0A", // 快捷便签模块 Warm Amber Gold 液态玻璃微染色
  DEV_PORTS: "#30D158", // 本地端口模块 Emerald Mint 液态玻璃微染色
  CONTEXT_BRIEF: "#8944FF", // 上下文简报模块 Nebula Indigo 液态玻璃微染色
  INBOX_DOCK: "#32ADE6", // 最近文件模块 Sky Coral 液态玻璃微染色
} as const;

/** 上下文简报星云紫系工作流主线圆点样式类顺序表。 */
export const WORKSTREAM_DOT_CLASSES = [
  "sd-workstream-dot sd-workstream-dot--0",
  "sd-workstream-dot sd-workstream-dot--1",
  "sd-workstream-dot sd-workstream-dot--2",
] as const; // 按主线序号轮换的星云紫、紫粉与靛蓝 6px 圆点样式类

/** 上下文简报模板支持的中/大尺寸档位列表。 */
export const CONTEXT_BRIEF_SUPPORTED_SIZES: readonly SizeHint[] = ["M", "L"] as const; // 简报正文可读性所需的最小与最大尺寸档位
