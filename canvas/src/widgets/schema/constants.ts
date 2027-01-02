// 定义内置 Schema 小组件模板使用的语义微标、菜单文案、微染色板、框架色阶与防抖常量。
import type { SizeHint } from "@bridge/types";

/** 监听服务框架关键词到语义微标签样式后缀的映射规则结构。 */
export interface FrameworkBadgeRule {
  readonly keywords: readonly string[];
  readonly modifier: string;
}

/** 内置 Schema 小组件模块展示文案与交互参数常量集合。 */
export const SCHEMA_WIDGET_CONSTANTS = {
  EYEBROW_PROJECTS: "常用项目", // 活跃项目舱极轻语义微标文案
  EYEBROW_NOTE: "快捷便签", // 速记便签暖金极轻语义微标文案
  EYEBROW_PORTS: "本地端口", // 本地服务雷达极轻语义微标文案
  EYEBROW_BRIEF: "上下文简报", // 上下文简报极轻语义微标文案
  EYEBROW_INBOX: "最近文件", // 临时收件浮岛极轻语义微标文案
  PROJECT_COUNT_UNIT: "项目", // 活跃项目顶标右侧状态胶囊的项目计数单位
  PROJECT_DIRTY_UNIT: "改动", // 活跃项目顶标右侧状态胶囊的未提交改动计数单位
  PROJECT_BADGE_SEPARATOR: " · ", // 顶标状态胶囊与文件元信息两段文案之间的分隔符
  PORTS_ONLINE_UNIT: "在线", // 本地服务雷达顶标右侧在线计数胶囊单位文案
  BRIEF_SOURCE_RULE: "规则摘要", // 上下文简报为规则引擎生成时的来源胶囊文案
  BRIEF_SOURCE_AI: "AI 聚焦", // 上下文简报为大模型生成时的来源胶囊文案
  BRIEF_UPDATED_PREFIX: "更新", // 上下文简报紧凑元信息行的更新时刻前缀文案
  BRIEF_STALE_LABEL: "较旧", // 当天超过新鲜阈值时在更新时刻后附加的新鲜度提示文案
  BRIEF_YESTERDAY_PREFIX: "昨日", // 上下文简报生成于前一自然日时使用的日期前缀文案
  BRIEF_DATE_SLASH: "/", // 上下文简报跨多日展示月日格式时使用的分隔符
  BRIEF_META_DOT: "·", // 上下文简报元信息行中更新时刻与主线数量的轻量分隔点
  BRIEF_WORKSTREAM_UNIT: "条主线", // 上下文简报元信息行的工作流主线数量单位文案
  BRIEF_TIME_FALLBACK: "--:--", // 上下文简报时间戳异常时的时刻兜底文案
  BRIEF_STALE_THRESHOLD_MS: 7_200_000, // 同一自然日内判定上下文简报较旧的两小时毫秒阈值
  MS_PER_DAY: 86_400_000, // 计算两个自然日午夜时间差使用的单日毫秒数
  YESTERDAY_DAY_DIFF: 1, // 判定上下文简报生成于昨天的自然日差值
  MONTH_INDEX_OFFSET: 1, // 将 JavaScript 零基月份索引换算为公历月份的偏移量
  TIME_PAD_LENGTH: 2, // 固定两位小时与分钟格式化的补零目标宽度
  TIME_PAD_CHAR: "0", // 固定两位小时与分钟格式化的前导补零字符
  INBOX_COUNT_UNIT: "项", // 最近文件顶标右侧数量微胶囊单位文案
  MENU_OPEN_FINDER: "在 Finder 中打开", // 项目舱与上下文简报右键菜单打开目录文案
  MENU_OPEN_EDITOR: "在编辑器中打开", // 项目舱与上下文简报右键菜单启动默认代码编辑器文案
  MENU_OPEN_LINKED_WEB: "打开关联网页", // 项目舱右键菜单在 Chrome 中打开目标项目外部关联链接文案
  MENU_OPEN_ITERM: "在 iTerm2 中打开", // 项目舱与端口雷达右键菜单在 iTerm2 中打开目录文案
  MENU_QUICK_LOOK: "快速预览", // 收件浮岛右键菜单快速预览目标文件文案
  MENU_REVEAL_FINDER: "在 Finder 中显示", // 收件浮岛右键菜单定位文件文案
  MENU_OPEN_BROWSER: "在浏览器中打开", // 端口雷达右键菜单打开地址文案
  MENU_COPY_URL: "复制服务地址", // 端口雷达右键菜单复制地址文案
  MENU_COPY_PATH: "复制文件路径", // 收件浮岛右键菜单复制路径文案
  MENU_COPY_NOTE: "复制便签内容", // 便签右键菜单复制正文文案
  MENU_REFRESH_BRIEF: "刷新摘要", // 上下文简报右键菜单刷新信号文案
  MENU_ID_PROJECT_OPEN_EDITOR: "project-open-editor", // 项目舱右键菜单在编辑器中打开项标识
  MENU_ID_PROJECT_OPEN_ITERM: "project-open-iterm", // 项目舱右键菜单在 iTerm2 中打开项标识
  MENU_ID_PROJECT_OPEN_FINDER: "project-open-finder", // 项目舱右键菜单在 Finder 中打开项标识
  MENU_ID_PROJECT_OPEN_LINKED_URL: "project-open-linked-url", // 项目舱右键菜单打开关联网页项标识
  MENU_ID_PORTS_OPEN_BROWSER: "dev-ports-open-browser", // 端口雷达右键菜单在浏览器中打开项标识
  MENU_ID_PORTS_COPY_URL: "dev-ports-copy-url", // 端口雷达右键菜单复制服务地址项标识
  MENU_ID_PORTS_OPEN_ITERM: "dev-ports-open-iterm", // 端口雷达右键菜单在 iTerm2 中打开项标识
  MENU_ID_INBOX_QUICK_LOOK: "inbox-quick-look", // 收件浮岛右键菜单快速预览项标识
  MENU_ID_INBOX_REVEAL_FINDER: "inbox-reveal-finder", // 收件浮岛右键菜单在 Finder 中显示项标识
  MENU_ID_INBOX_COPY_PATH: "inbox-copy-path", // 收件浮岛右键菜单复制文件路径项标识
  MENU_ID_BRIEF_OPEN_EDITOR: "context-brief-open-editor", // 上下文简报右键菜单在编辑器中打开项标识
  MENU_ID_BRIEF_OPEN_FINDER: "context-brief-open-finder", // 上下文简报右键菜单在 Finder 中打开项标识
  MENU_ID_BRIEF_REFRESH: "context-brief-refresh", // 上下文简报右键菜单刷新摘要项标识
  MENU_ID_QUICK_NOTE_COPY: "quick-note-copy", // 速记便签右键菜单复制内容项标识
  ACTION_FINDER_LABEL: "Finder", // 项目行快捷打开 Finder 按钮文案与提示
  ACTION_EDITOR_LABEL: "在编辑器中打开", // 项目行右侧快捷在编辑器中打开按钮提示文案
  ACTION_EDITOR_ARIA: "在编辑器中打开", // 项目行右侧快捷在编辑器中打开按钮无障碍标签
  ACTION_ITERM_LABEL: "iTerm2", // 项目行快捷打开终端按钮文案与提示
  ACTION_OPEN_FOLDER_ARIA: "打开项目文件夹", // 项目行左侧彩色文件夹按钮无障碍标签
  ACTION_OPEN_PORT_ARIA: "在浏览器打开端口", // 项目行活跃端口微标单击打开浏览器无障碍标签
  ACTION_OPEN_LINKED_WEB_ARIA: "在 Chrome 中打开关联网页", // 项目行外部关联域名微标单击打开网页无障碍标签
  ACTION_QUICK_LOOK_ARIA: "快速预览", // 收件浮岛文件芯片单击快速预览无障碍标签
  ACTION_COPY_ARIA: "复制", // 行项快捷复制按钮无障碍标签
  ACTION_OPEN_ARIA: "打开", // 行项快捷打开链接按钮无障碍标签
  ACTION_FINDER_ARIA: "在 Finder 中打开", // 行项快捷定位目录无障碍标签
  LOCALHOST_URL_PREFIX: "http://localhost:", // 项目行活跃端口拼接本地访问地址的协议前缀
  WWW_HOST_PREFIX: "www.", // 外部关联域名微标精简展示时去除的标准主机前缀
  LOCAL_HOST_SUFFIX: ".localhost", // 判定为本机开发域名并排除出外部关联链接的后缀
  MAX_VISIBLE_PROJECT_PORTS: 2, // 单条项目行旁最多展示的活跃端口微标数量上限
  HEAT_SCORE_MIN: 0.15, // Spotlight 英雄卡片热度微条的最小可见填充比例
  HEAT_SCORE_MAX: 1, // Spotlight 英雄卡片热度微条的最大填充比例
  HEAT_SCORE_PCT_SCALE: 100, // 热度分数转换为百分比宽度的乘数
  EMPTY_PROJECTS_TEXT: "暂无近期活跃项目", // 项目列表为空时的占位提示文案
  EMPTY_PROJECTS_HINT: "在菜单栏设置中添加工作区目录", // 项目列表为空时的操作引导副文案
  EMPTY_PORTS_TEXT: "暂无运行中的本地端口", // 监听端口为空时的占位提示文案
  EMPTY_PORTS_HINT: "启动本地开发服务后自动出现", // 监听端口为空时的操作引导副文案
  EMPTY_BRIEF_TEXT: "暂无上下文摘要", // 上下文简报为空时的占位提示文案
  EMPTY_BRIEF_HINT: "持续工作片刻后自动生成摘要", // 上下文简报为空时的操作引导副文案
  EMPTY_INBOX_TEXT: "暂无近期下载或截图", // 收件列表为空时的占位提示文案
  EMPTY_INBOX_HINT: "新下载或截图会自动汇入此处", // 收件列表为空时的操作引导副文案
  EMPTY_LIST_TEXT: "暂无条目", // 通用积木列表为空时的默认占位文案
  NO_BRANCH_FALLBACK: "-", // 非 Git 目录分支名兜底符号
  PDF_FILE_EXTENSION: "pdf", // 识别收件浮岛 PDF 珊瑚红芯片的扩展名标识
  DEFAULT_FILE_EXT_LABEL: "FILE", // 文件缺少扩展名时元信息行展示的兜底标签
  INBOX_NARROW_GRID_W: 2, // 最近文件切换窄方砖双形态的最大网格列宽阈值
  INBOX_NARROW_MAX_ITEMS: 3, // 窄方砖形态下确保零溢出的最大展示文件条数
  COMPACT_BRIEF_MAX_CHIPS: 2, // 上下文简报紧凑高度下展示的最大 Bento 主线芯片数
  LARGE_BRIEF_MAX_CHIPS: 4, // 上下文简报大尺寸高度下展示的最大 Bento 主线芯片数
  QUICK_NOTE_SAVE_DEBOUNCE_MS: 400, // 速记便签输入防抖持久化毫秒数
  TRANSIENT_FEEDBACK_MS: 1000, // 便签、端口与最近文件一键复制后的翡翠绿对勾微确认持续毫秒数
  BYTES_PER_KB: 1024, // 文件大小千字节换算基数
  BYTES_PER_MB: 1048576, // 文件大小兆字节换算基数
  PROGRESS_DEFAULT_MAX: 100, // 积木进度条未声明上限时的默认最大值
  PROGRESS_MAX_PCT: 100, // 进度条宽度百分比上限值
  LARGE_GRID_HEIGHT_THRESHOLD: 3, // 上下文简报切换三行摘要与详细主线芯片的网格高度阈值
  BENTO_GRID_TWO_ITEMS: 2, // 水平声明式积木栈自动切换双列等宽 Bento 网格的子项数
  BENTO_GRID_THREE_ITEMS: 3, // 水平声明式积木栈自动切换三列等宽 Bento 网格的子项数
  DEFAULT_FRAMEWORK_BADGE_MODIFIER: "default", // 未命中已知框架关键词时使用的翡翠绿默认徽章样式后缀
  WORKSTREAM_INDEX_PATTERN: /^\d+$/, // 校验上下文简报右键行项索引为非负整数字符串的正则
  COMPACT_S_GRID_W: 2, // S 档位窄卡片隐藏次级修饰徽标以保护右侧操作按钮的最大网格列宽阈值
  ACTION_FAILED_TOAST: "操作执行失败，请稍后重试", // 安全动作执行失败时的底部轻提示文案
  COPY_FAILED_TOAST: "复制失败，请稍后重试", // 一键复制动作失败时的底部轻提示文案
  NOTE_SAVE_FAILED_TOAST: "便签保存失败，请重试", // 便签内容落盘失败时的底部轻提示文案
} as const;

/** 六类内置 Apple Tinted Liquid Glass 模块的官方六位十六进制微染主色板。 */
export const WIDGET_TINT_PALETTE = {
  PROJECT_PODS: "#0A84FF", // 常用项目模块 Sapphire Blue 液态玻璃微染色
  QUICK_NOTE: "#FF9F0A", // 快捷便签模块 Warm Amber Gold 液态玻璃微染色
  DEV_PORTS: "#30D158", // 本地端口模块 Emerald Mint 液态玻璃微染色
  CONTEXT_BRIEF: "#8944FF", // 上下文简报模块 Nebula Indigo 液态玻璃微染色
  INBOX_DOCK: "#32ADE6", // 最近文件模块 Sky Coral 液态玻璃微染色
  BLOCKS: "#5E5CE6", // 声明式积木模块 AI Indigo 液态玻璃微染色
} as const;

/** 常见本地开发框架到 8 档差异化语义彩色微标签修饰类的匹配顺序表。 */
export const FRAMEWORK_BADGE_RULES: readonly FrameworkBadgeRule[] = [
  { keywords: ["vite"], modifier: "vite" }, // Vite 紫靛微标签匹配规则
  { keywords: ["fastapi", "uvicorn"], modifier: "fastapi" }, // FastAPI 青绿微标签匹配规则
  { keywords: ["ollama"], modifier: "ollama" }, // Ollama 翡翠微标签匹配规则
  { keywords: ["react"], modifier: "react" }, // React 天蓝微标签匹配规则
  { keywords: ["postgres", "psql"], modifier: "postgres" }, // Postgres 钴蓝微标签匹配规则
  { keywords: ["python", "django", "flask"], modifier: "python" }, // Python 琥珀微标签匹配规则
  { keywords: ["next", "node"], modifier: "node" }, // Next 与 Node 蓝灰微标签匹配规则
] as const;

/** 上下文简报星云紫系工作流主线发光圆点样式类顺序表。 */
export const WORKSTREAM_DOT_CLASSES = [
  "sd-workstream-dot sd-workstream-dot--0",
  "sd-workstream-dot sd-workstream-dot--1",
  "sd-workstream-dot sd-workstream-dot--2",
  "sd-workstream-dot sd-workstream-dot--3",
] as const; // 按主线序号轮换的星云紫、紫粉、靛蓝与天青 6px 发光圆点样式类

/** 上下文简报模板支持的中/大/超大尺寸档位列表。 */
export const CONTEXT_BRIEF_SUPPORTED_SIZES: readonly SizeHint[] = ["M", "L", "XL"] as const; // 简报正文可读性所需的最小与最大尺寸档位

/** 允许作为项目外部关联网页直达的 HTTP 与 HTTPS 协议白名单。 */
export const EXTERNAL_LINK_PROTOCOLS: readonly string[] = ["http:", "https:"] as const; // 过滤非网页协议链接的安全白名单

/** 判定为本机回环服务并从项目外部关联网页中排除的主机名列表。 */
export const LOCAL_LINK_HOSTS: readonly string[] = [
  "localhost",
  "127.0.0.1",
  "::1",
  "[::1]",
  "0.0.0.0",
] as const; // 排除本机环回主机以聚焦外部文档与代码仓库链接
