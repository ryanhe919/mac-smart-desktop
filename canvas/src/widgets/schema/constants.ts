// 定义内置 Schema 小组件模板使用的语义微标、菜单文案、防抖时长与体积换算常量。
import type { SizeHint } from "@bridge/types";

/** 内置 Schema 小组件模块展示文案与交互参数常量集合。 */
export const SCHEMA_WIDGET_CONSTANTS = {
  EYEBROW_PROJECTS: "常用项目", // 活跃项目舱极轻语义微标文案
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
  ACTION_FINDER_LABEL: "Finder", // 项目行悬浮快捷打开 Finder 微按钮文案
  ACTION_ITERM_LABEL: "iTerm2", // 项目行悬浮快捷打开终端微按钮文案
  ACTION_COPY_ARIA: "复制", // 行项悬浮复制微按钮无障碍标签
  ACTION_OPEN_ARIA: "打开", // 行项悬浮打开链接微按钮无障碍标签
  ACTION_FINDER_ARIA: "在 Finder 中打开", // 行项悬浮定位目录无障碍标签
  EMPTY_PROJECTS_TEXT: "暂无近期活跃项目", // 项目列表为空时的占位提示文案
  EMPTY_PORTS_TEXT: "暂无运行中的本地端口", // 监听端口为空时的占位提示文案
  EMPTY_INBOX_TEXT: "暂无近期下载或截图", // 收件列表为空时的占位提示文案
  EMPTY_LIST_TEXT: "暂无条目", // 通用积木列表为空时的默认占位文案
  NO_BRANCH_FALLBACK: "-", // 非 Git 目录分支名兜底符号
  WORKSTREAM_UNIT: "条主线", // 上下文简报底部主线计数单位文案
  QUICK_NOTE_SAVE_DEBOUNCE_MS: 400, // 速记便签输入防抖持久化毫秒数
  BYTES_PER_KB: 1024, // 文件大小千字节换算基数
  BYTES_PER_MB: 1048576, // 文件大小兆字节换算基数
  PROGRESS_DEFAULT_MAX: 100, // 积木进度条未声明上限时的默认最大值
  PROGRESS_MAX_PCT: 100, // 进度条宽度百分比上限值
  LARGE_GRID_HEIGHT_THRESHOLD: 3, // 上下文简报切换 4 行摘要与展示主线列表的网格高度阈值
} as const;

/** 上下文简报模板支持的中/大尺寸档位列表。 */
export const CONTEXT_BRIEF_SUPPORTED_SIZES: readonly SizeHint[] = ["M", "L"] as const; // 简报正文可读性所需的最小与最大尺寸档位
