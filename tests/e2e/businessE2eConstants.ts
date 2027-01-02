// 定义六大业务验收 E2E 套件共用的外观工坊、插件检查器、沙箱安全、Schema 交互、助手边界与浮层布局常量。

/** Style Studio 外观与风格工坊及拖拽设图测试常量集合。 */
export const STYLE_STUDIO_E2E = {
  MENU_LABEL: "外观与风格…", // 右键菜单呼出样式工坊入口文案
  DIALOG_ARIA: "外观与风格工坊", // 样式工坊对话框无障碍名称
  HIT_ID: "sd-style-studio", // 样式工坊同步原生热区标识
  UNDO_TOAST_HIT_ID: "sd-style-undo-toast", // 批量换装 3 秒撤销轻提示热区标识
  CORNER_RADIUS_PX: 18, // 样式工坊容器圆角像素值
  GLASS_STYLE: "regular", // 样式工坊玻璃材质层级
  EDIT_PALETTE_PORTS_ARIA: "定制小组件外观：本地服务雷达", // 编辑态端口雷达右上角调色盘按钮无障碍标签
  EDIT_PALETTE_PROJECT_ARIA: "定制小组件外观：活跃项目", // 编辑态活跃项目右上角调色盘按钮无障碍标签
  TAB_STYLE: "风格", // 风格页签按钮名称
  TAB_BACKDROP: "背景图", // 背景图页签按钮名称
  TAB_EFFECTS: "微效", // 微效页签按钮名称
  ACCENT_EMERALD_LABEL: "翡翠绿", // 翡翠绿强调色点无障碍名称
  ACCENT_EMERALD_HEX: "#30D158", // 翡翠绿强调色十六进制色值
  ACCENT_SYSTEM_LABEL: "跟随系统", // 恢复系统强调色按钮文案
  CORNER_SHARP_LABEL: "利落 12", // 12px 利落圆角选项文案
  CORNER_COMPACT_LABEL: "紧凑 16", // 16px 紧凑圆角选项文案
  DENSITY_COMPACT_LABEL: "紧凑", // 紧凑留白密度选项文案
  DENSITY_SPACIOUS_LABEL: "舒展", // 舒展留白密度选项文案
  BUILTIN_ALPINE_ID: "alpine_dawn", // 高亮 p90Luminance 内置氛围图标识（触发 WCAG 护盾）
  BUILTIN_KYOTO_ID: "kyoto_rain", // 深色低亮内置氛围图标识
  BUILTIN_SUNSET_ID: "sunset_silk", // 暖色落日 AI 提示词命中的内置氛围图标识
  PICK_FILE_LABEL: "本地选图…", // 背景图页签本地选图按钮文案
  AI_PROMPT_ARIA: "一句话生成氛围图（如深夜雨后霓虹散景）…", // AI 氛围图提示词输入框无障碍标签
  AI_PROMPT_WARM: "深夜落日夕阳散景", // 触发 Mock 命中落日暮丝背景图的暖色提示词
  AI_GENERATE_LABEL: "AI 生成", // AI 生成氛围图提交按钮文案
  BLUR_SLIDER_ARIA: "模糊度", // 模糊度滑块无障碍标签
  OPACITY_SLIDER_ARIA: "通透度", // 背景图通透度滑块无障碍标签
  VIGNETTE_SLIDER_ARIA: "暗角强度", // 方向性暗角滑块无障碍标签
  SCRIM_LIGHT_LABEL: "轻", // 可读暗角护盾轻档位文案
  GUARDRAIL_TEXT: "已自动保持 ≥ 4.5:1 可读护盾", // WCAG 低对比度安全护盾徽章文案
  FOCAL_TOP_LEFT_ARIA: "左上", // 九宫格画面焦点左上角按钮无障碍标签
  INK_DARK_LABEL: "深字", // 强制深色文字墨水选项文案
  INK_LIGHT_LABEL: "亮字", // 强制亮色文字墨水选项文案
  TOGGLE_EYEBROW_LABEL: "显示顶栏标签", // 顶栏语义标签微效开关标签
  TOGGLE_TOP_BAR_LABEL: "顶部彩色饰条", // 顶部彩色饰条微效开关标签
  TOGGLE_GRAIN_LABEL: "防色带胶片噪点", // 防色带胶片噪点微效开关标签
  TOGGLE_SPECULAR_LABEL: "光标追光高光", // 光标追光高光微效开关标签
  BORDER_NONE_LABEL: "无边", // 无外边框风格选项文案
  BORDER_HAIRLINE_LABEL: "发丝线", // 发丝线外边框风格选项文案
  BORDER_GLOW_LABEL: "微光", // 微光外边框风格选项文案
  SET_DEFAULT_LABEL: "设为默认", // 保存为新组件默认外观按钮文案
  APPLY_ALL_LABEL: "应用到全部", // 全桌批量换装按钮文案
  RESET_LABEL: "恢复默认", // 恢复清玻璃默认外观按钮文案
  DONE_LABEL: "完成", // 关闭样式工坊确认按钮文案
  UNDO_LABEL: "撤销", // 全桌批量换装轻提示撤销按钮文案
  DEFAULT_TOAST: "已保存为新组件默认外观", // 设为默认后的轻提示文案
  BATCH_WARM_PAPER_TOAST: "已将「暖纸手账」应用至 5 个组件", // 全桌批量应用暖纸手账的轻提示文案
  UNDO_RESTORED_TOAST: "已还原全部组件原外观", // 点击撤销全桌换装后的还原轻提示文案
  INVALID_DROP_TOAST: "仅支持拖入 PNG、JPG、WebP 或 HEIC 图片文件", // 拖入非图片文件的拦截提示文案
  APPLIED_DROP_TOAST: "已设为模糊背景图", // 拖入有效图片后的设图成功提示文案
  DEBOUNCE_SETTLE_MS: 320, // 等待 250ms 滑块防抖落盘完成的缓冲毫秒数
} as const;

/** Stage 4 插件安全审查、WASM 护栏、翻转调参、异常恢复与 AI 诊断测试常量集合。 */
export const PLUGIN_INSPECTOR_E2E = {
  MENU_SETTINGS_LABEL: "插件参数设置…", // 右键菜单打开插件参数设置入口文案
  REVIEW_HIT_ID: "sd-plugin-review", // 340px 安全审查浮层原生热区标识
  INSPECTOR_HIT_ID: "sd-plugin-inspector", // 280px 侧边参数浮层原生热区标识
  INSPECTOR_WIDTH_PX: 280, // S 尺寸侧边 Floating Inspector 浮层宽度像素值
  WIDTH_TOLERANCE_PX: 4, // 浮层宽度测量允许误差像素值
  KEEP_PREVIEW_LABEL: "保持预览", // 安全审查浮层底栏保持预览按钮文案
  ENGINE_NATIVE_LABEL: "原生进程", // 原生子进程执行引擎微标文案
  ENGINE_WASM_LABEL: "WASM 沙箱", // WASI 硬沙箱执行引擎微标文案
  WASM_GUARDRAILS: [
    "WASI 能力硬沙箱（零网络/零子进程）",
    "内存硬上限 32 MB",
    "Fuel 步数限流防死循环",
    "仅访问声明只读目录",
  ] as const, // WASM 执行引擎右栏强制展示的四项 WASI 护栏文案
  NATIVE_GUARDRAILS: ["禁止外部联网", "禁止写删文件", "禁止提权", "异常熔断"] as const, // 原生子进程右栏强制展示的四项护栏文案
  INTERVAL_5S_LABEL: "5s", // 采样频率分段胶囊 5 秒档位文案
  UNIT_FIELD_ARIA: "温度单位", // 枚举配置项温度单位下拉无障碍标签
  THRESHOLD_FIELD_ARIA: "高负载阈值 (%)", // 整数滑块配置项无障碍标签
  BATTERY_SWITCH_ARIA: "显示电池读数", // 布尔开关配置项无障碍标签
  SAVED_HINT_TEXT: "已热生效", // 防抖热更新成功后的提示文案
  LOGS_INTERVAL_SNIPPET: "interval=5000ms", // 运行日志内验证新采样周期热生效的片段
  BACK_TO_FRONT_LABEL: "返回正面", // 卡片背面返回正面按钮文案
  START_PLUGIN_LABEL: "启动插件", // stopped 态恢复启动插件按钮文案
  AI_FIX_LABEL: "AI 一键诊断修复", // 异常门禁卡片触发 AI 诊断修复主按钮文案
  ERROR_LOGS_SHOW_LABEL: "展开完整日志", // 异常卡片展开完整日志按钮文案
  ERROR_LOGS_HIDE_LABEL: "收起完整日志", // 异常卡片收起完整日志按钮文案
  COMPILE_ERROR_MSG: "error[E0425]: cannot find value `missing_metric` in this scope", // 模拟编译失败诊断原始报错串
  RUNTIME_ERROR_MSG: "thread 'main' panicked at 'sensor channel closed unexpectedly'", // 模拟运行异常熔断原始报错串
  ROOT_CAUSE_COMPILE_PREFIX: "编译检查未通过：", // 编译异常卡片人话根因前缀
  ROOT_CAUSE_RUNTIME_PREFIX: "插件运行中断并触发熔断：", // 运行异常卡片人话根因前缀
  PLUGIN_ID_FIRST: "sys-monitor-1", // Mock 生成的首个 Rust 插件确定性标识
  PLUGIN_TOPIC_FIRST: "plugin.sys-monitor-1.metrics", // Mock 生成的首个 Rust 插件信号主题
  PLUGIN_WIDGET_FIRST: "w-rust-plugin-1", // Mock 生成的首个 Rust 插件绑定小组件标识
} as const;

/** 隔离沙箱安全边界、双向命令与运行期错误隔离测试常量集合。 */
export const SANDBOX_SECURITY_E2E = {
  ARCHIVED_SANDBOX_ID: "w-archived-sandbox", // 共享夹具零动作零存储能力的归档沙箱组件标识
  ARCHIVED_SANDBOX_RESTORE_ARIA: "恢复小组件：MVP 倒计时", // 历史抽屉非锁恢复归档沙箱按钮无障碍标签
  ARCHIVED_SANDBOX_COUNTDOWN_TEXT: "5d 20h", // 确定性夹具时间戳下归档沙箱倒计时预期展示文本
  CRASH_WIDGET_ID: "w-sandbox-crash", // 注入脚本抛错隔离验证用的沙箱组件标识
  CRASH_ERROR_TEXT: "Simulated sandbox crash boom", // 沙箱脚本抛出的确定性异常消息
  ERROR_CODE_CAPABILITY_DENIED: "CAPABILITY_DENIED", // 未声明能力越权拒绝错误码
  ERROR_CODE_ACTION_FORBIDDEN: "ACTION_FORBIDDEN", // 非白名单危险动作拦截错误码
  ERROR_CODE_PLUGIN_NOT_RUNNING: "PLUGIN_NOT_RUNNING", // 插件未运行时调用双向命令返回的错误码
  FORGED_TOKEN: "forged-token-invalid-999", // 伪造 postMessage 信道令牌值
  ALLOWED_PLUGIN_CMD: "refresh", // Rust 插件声明的白名单双向指令名
  UNDECLARED_PLUGIN_CMD: "undeclared_danger_cmd", // 未在插件能力白名单声明的非法指令名
} as const;

/** 内置 Schema 组件交互、行级右键、空态与动态刷新测试常量集合。 */
export const SCHEMA_WIDGETS_E2E = {
  PORT_5173_OPEN_ARIA: "打开 http://localhost:5173", // 端口雷达 5173 打开浏览器按钮无障碍标签
  PORT_5173_COPY_ARIA: "复制 http://localhost:5173", // 端口雷达 5173 复制地址按钮无障碍标签
  PORT_8080_URL: "http://localhost:8080", // 端口雷达次条 8080 服务地址
  PORT_8080_CWD: "/Users/developer/Projects/telemetry-api", // 端口雷达次条 8080 工作目录
  PORT_11434_URL: "http://localhost:11434", // 端口雷达第三条无目录 Ollama 服务地址
  MENU_OPEN_ITERM: "在 iTerm2 中打开", // 右键菜单在 iTerm2 中打开目录文案
  MENU_COPY_URL: "复制服务地址", // 端口雷达右键菜单复制服务地址文案
  MENU_REFRESH_BRIEF: "刷新摘要", // 上下文简报右键菜单刷新信号文案
  MENU_QUICK_LOOK: "快速预览", // 收件浮岛右键菜单快速预览文案
  MENU_COPY_PATH: "复制文件路径", // 收件浮岛右键菜单复制文件路径文案
  EMPTY_PORTS_TEXT: "暂无运行中的本地端口", // 端口雷达空信号占位文案
  EMPTY_PORTS_BADGE: "0 在线", // 端口雷达空信号顶标计数胶囊文案
  EMPTY_BRIEF_TEXT: "暂无上下文摘要", // 上下文简报空信号占位文案
  EMPTY_INBOX_TEXT: "暂无近期下载或截图", // 收件浮岛空信号占位文案
  BRIEF_CHIP_FIRST_TEXT: "SmartDesktop 契约与画布", // 上下文简报首条工作流主线芯片标题
  BRIEF_YESTERDAY_PREFIX: "昨日", // 上下文简报过期时间戳展示的昨日元信息前缀
  BRIEF_UPDATED_PREFIX: "更新", // 上下文简报刷新后的当日更新元信息前缀
  INBOX_SECOND_ID: "inbox-dl-02", // 收件浮岛次条 PDF 下载文件标识
  INBOX_SECOND_PATH: "/Users/developer/Downloads/smartdesktop-glass-audit.pdf", // 收件浮岛次条 PDF 文件绝对路径
  INBOX_SECOND_FINDER_ARIA: "在 Finder 中打开 smartdesktop-glass-audit.pdf", // 次条 PDF 的 Finder 按钮无障碍标签
  INBOX_SECOND_COPY_ARIA: "复制 smartdesktop-glass-audit.pdf", // 次条 PDF 的复制路径按钮无障碍标签
  QUICK_NOTE_COPY_ARIA: "复制便签内容", // 速记便签暖金顶带复制按钮无障碍标签
  QUICK_NOTE_INITIAL_SNIPPET: "./scripts/check-standards.sh", // 共享夹具速记便签初始正文首行片段
  ARCHIVED_BLOCKS_RESTORE_ARIA: "恢复小组件：本周交付进度", // 历史抽屉非锁恢复积木卡片按钮无障碍标签
  BLOCKS_PREVIEW_BTN_LABEL: "打开本地预览", // 积木卡片按钮行打开本地预览按钮文案
} as const;

/** 对话助手与 SmartPromptBar 边界、保持锁定、多意图与错误态测试常量集合。 */
export const ASSISTANT_EDGE_E2E = {
  WHITESPACE_ONLY_INPUT: "   \t  ", // 纯空白非法输入拦截测试文本
  FIRST_SUGGESTION_ARIA: "填充示例需求：定制工作台", // 首枚动态建议芯片按钮无障碍标签
  FIRST_SUGGESTION_SNIPPET: "活跃项目", // 点击首枚建议芯片后预期填充至输入框的文案片段
  INSPECT_PROMPT: "检查当前桌面有哪些组件并评估覆盖率", // 触发只读桌面检查与覆盖率评估的指令
  INSPECT_REPLY_SNIPPET: "未对桌面做任何改动", // 只读检查回复中确认零改动的文案片段
  RESTORE_PROMPT: "恢复本周交付进度", // 触发从历史抽屉恢复积木卡片的对话指令
  LOCKED_RESIZE_PROMPT: "放大活跃项目", // 触发针对已锁定项目舱的涉锁移动缩放二次确认指令
  SECOND_CREATE_PROMPT: "建一个回归排查便签", // 连续两轮变更顺序撤销测试的第二轮新建指令
  KEPT_LOCKED_STATUS_TEXT: "已保持锁定", // 涉锁确认卡点击保持锁定后的收敛文案
  TWEAK_CLEAR_ARIA: "取消微调目标小组件", // 微调目标芯片右侧关闭按钮无障碍标签
  TWEAK_CANCEL_ARIA: "取消微调并关闭输入条", // 桌面态微调输入条右侧取消按钮无障碍标签
  RUST_TOOLCHAIN_MISSING_CODE: "RUST_TOOLCHAIN_MISSING", // 缺失本机 Rust 工具链错误码
  RUSTUP_GUIDE_SNIPPET: "rustup", // 缺失工具链错误横幅必须包含的安装指引关键词
  GENERIC_PLANNER_ERROR: "模型响应超时，请稍后重试", // 普通规划器超时报错横幅文案
  DESKTOP_ERROR_DISMISS_ARIA: "关闭规划错误提示", // 桌面态规划错误浮标关闭按钮无障碍标签
} as const;

/** Preset 导出、Zen Pill 折叠、Esc 优先级链、XL 布局边界、满位恢复与主题同步测试常量集合。 */
export const OVERLAYS_LAYOUT_THEME_E2E = {
  EXPORT_MENU_LABEL: "导出此小组件…", // 右键菜单导出单卡 .sdpreset 方案文案
  EXPORT_TOAST_TEXT: "已打开导出面板", // Mock 模式成功导出后的底部轻提示文案
  COLLAPSE_MENU_LABEL: "折叠为迷你胶囊", // 右键菜单折叠为 42px 迷你胶囊文案
  EXPAND_MENU_LABEL: "展开完整卡片", // 右键菜单将迷你胶囊还原为完整卡片文案
  ZEN_PILL_CORNER_RADIUS: 21, // 42px 高迷你胶囊热区圆角像素值
  ZEN_PILL_EXPECTED_HEIGHT_PX: 42, // 迷你胶囊折叠态预期高度像素值
  ZEN_PILL_HEIGHT_TOLERANCE_PX: 4, // 迷你胶囊高度测量允许误差像素值
  SIZE_XL_LABEL: "超大", // 右键菜单 XL (6x4) 超大尺寸档位文案
  LOCKED_DRAG_HINT_TEXT: "请先点击左上角解锁后再拖动", // 编辑态拖动已锁卡片时的提示文案
  CONTEXT_RESIZE_HANDLE_ARIA: "缩放小组件尺寸：上下文简报", // 上下文简报右下角缩放手柄无障碍标签
  MIN_GRID_SPAN: 2, // 手柄缩放允许的最小网格列宽与行高下限
  DARK_ACCENT_HEX: "#FF9F0A", // 主题动态同步测试切换的琥珀金强调色
  LIGHT_ACCENT_HEX: "#0A84FF", // 主题动态同步测试恢复的蓝宝石强调色
  STACKED_MENU_CLIENT_X: 900, // 叠层菜单右键触发点的视口横坐标像素值
  STACKED_MENU_CLIENT_Y: 120, // 叠层菜单右键触发点的视口纵坐标像素值
} as const;
