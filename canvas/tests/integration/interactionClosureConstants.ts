// 定义全站交互闭环、九级 Escape 守卫、浮层互斥与沙箱拖图集成回归测试常量。

/** 对话助手收起重展、九级 Escape 与桌面顶栏闭环回归测试常量集合。 */
export const INTERACTION_CLOSURE_CONSTANTS = {
  BUSY_PROMPT: "帮我设计一个极简模拟时钟", // 触发挂起态助手任务以便测试忙态收起与点击重展的指令
  SECOND_PROMPT: "再帮我整理一下全部桌面小组件", // 触发第二轮失败请求以便验证错误条不吞重展胶囊的指令
  LOCKED_CONFIRM_PROMPT: "移除多余组件，只保留便签", // 触发涉锁二次确认卡与琥珀提醒胶囊的指令
  MOCK_ERROR_MESSAGE: "网关请求超时，请稍后重试", // 模拟助手失败返回的用户可见脱敏报错文案
  MOCK_TURN_ID_FIRST: "turn-closure-1", // 第一轮完成消息使用的确定性轮次标识
  MOCK_TURN_ID_LOCKED: "turn-closure-locked", // 涉锁待确认消息使用的确定性轮次标识
  MOCK_FIRST_REPLY: "已为你生成并放置了极简模拟时钟。", // 第一轮完成消息返回的自然语言回复
  MOCK_LOCKED_REPLY: "已跳过 1 个已锁定组件，请确认是否一并处理。", // 涉锁待确认消息返回的回复文案
  MOCK_LOCKED_PROMPT_TEXT: "涉及 1 个已锁定组件，确认一并处理？", // 涉锁待确认卡片提示标题
  MOCK_LOCKED_WIDGET_ID: "w-project-pods", // 涉锁确认卡片引用的活跃锁定小组件标识
  MOCK_LOCKED_WIDGET_TITLE: "活跃项目", // 涉锁确认卡片引用的锁定小组件标题
  PLUGIN_ID: "gpu-thermal", // 插件浮层互斥、编辑态侧边栏防死锁回归使用的插件标识
  PLUGIN_WIDGET_ID: "w-plugin-gpu-card", // 绑定 Rust 插件的中尺寸桌面沙箱卡片标识
  PLUGIN_WIDGET_TITLE: "GPU 温度雷达", // 绑定 Rust 插件的桌面沙箱卡片无障碍标题
  PLUGIN_TOPIC: "plugin.gpu-thermal.metrics", // 绑定插件信号订阅主题名
  PLUGIN_HASH: "b".repeat(64), // 插件摘要合法 64 位 SHA-256 哈希夹具
  SANDBOX_HTML: "<div><span>GPU 48°C</span></div>", // 插件绑定沙箱卡片静态 HTML 片段
  SANDBOX_CONTEXT_CLIENT_X: 44, // 沙箱 iframe 内右键点击相对横坐标像素
  SANDBOX_CONTEXT_CLIENT_Y: 36, // 沙箱 iframe 内右键点击相对纵坐标像素
  SANDBOX_IFRAME_LEFT: 120, // 模拟沙箱 iframe 在宿主视口内的左侧偏移像素
  SANDBOX_IFRAME_TOP: 80, // 模拟沙箱 iframe 在宿主视口内的顶部偏移像素
  SANDBOX_IFRAME_WIDTH: 360, // 模拟沙箱 iframe 在宿主视口内的宽度像素
  SANDBOX_IFRAME_HEIGHT: 220, // 模拟沙箱 iframe 在宿主视口内的高度像素
  DROP_FILE_NAME: "kyoto-rain.png", // Finder 拖图直达 inline_data 测试使用的图片文件名
  DROP_FILE_MIME: "image/png", // Finder 拖图直达 inline_data 测试使用的合法 MIME 类型
  DROP_SAMPLE_BYTES: new Uint8Array([137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13]), // 模拟合法 PNG 图片字节样本
  DROP_ASSET_REF: "0123456789abcdef_b22.webp", // 模拟原生预烘焙返回的受控背景图资产文件名
  DROP_DOMINANT_HEX: "#1C2E4A", // 模拟原生光学分析返回的主色十六进制值
  DRAWER_INITIAL_SCROLL_TOP: 120, // 历史抽屉关闭前模拟用户已下滚的垂直滚动像素位置
  MENU_ANCHOR_X: 240, // 集成测试中右键打开上下文菜单的水平坐标
  MENU_ANCHOR_Y: 180, // 集成测试中右键打开上下文菜单的垂直坐标
  EXPECTED_Z_MENU_CLASS: "z-[55]", // 右键上下文菜单本体预期的最高语义层类名
  EXPECTED_Z_MENU_SCRIM_CLASS: "z-[54]", // 右键上下文菜单外部遮罩预期的语义层类名
  EXPECTED_Z_POPOVER_CLASS: "z-[48]", // 样式工坊与插件侧边浮层本体预期的语义层类名
  EXPECTED_Z_POPOVER_SCRIM_CLASS: "z-[46]", // 侧边浮层外部透明捕获层预期的语义层类名
  EXPECTED_Z_DRAWER_CLASS: "z-[42]", // 历史收纳抽屉本体预期的语义层类名
  EXPECTED_Z_DRAWER_SCRIM_CLASS: "z-[40]", // 历史收纳抽屉遮罩预期的语义层类名
  IME_KEY_CODE: 229, // 输入法组合态禁止误关浮层的标准 keyCode
  ESCAPE_LAYER_COUNT: 8, // 除去 Level 0 守卫外 Level 1 至 Level 8 的精确退出层数
  VALID_TS_MS: 1_798_517_200_000, // 确定性测试夹具毫秒时间戳
} as const;
