// 定义对话助手实时流式思考过程与步进执行轨迹集成测试使用的统一常量。

/** 实时流式思考过程与持久化执行轨迹集成测试夹具与选择器常量集合。 */
export const TRACE_INTEGRATION_CONSTANTS = {
  TRACE_SELECTOR: ".sd-assistant-trace", // 思考与执行轨迹外框容器选择器
  LIVE_TRACE_SELECTOR: '.sd-assistant-trace[data-trace-mode="live"]', // 执行中实时思考轨迹容器选择器
  SETTLED_TRACE_SELECTOR: '.sd-assistant-trace[data-trace-mode="settled"]', // 完成后持久化轨迹容器选择器
  TOGGLE_BTN_SELECTOR: "button.sd-trace-toggle", // 轨迹折叠切换条按钮选择器
  TRACE_BODY_SELECTOR: ".sd-trace-body", // 轨迹展开态时间轴内容区选择器
  THINKING_BOX_SELECTOR: ".sd-trace-thinking", // 思考过程浅底展示块选择器
  CURSOR_SELECTOR: ".sd-trace-cursor", // 流式思考末尾闪烁光标选择器
  STEP_BADGE_SELECTOR: ".sd-trace-step-badge", // 两位数步号徽标选择器
  TRACE_TOOL_SELECTOR: ".sd-trace-tool", // 时间轴单条工具执行明细行选择器
  TRACE_LOG_SELECTOR: ".sd-trace-log", // 时间轴二级缩进子步骤日志项选择器
  TRACE_ALERTS_SELECTOR: ".sd-trace-alerts", // 折叠态下外显的警示工具列表选择器
  LEGACY_CHIP_ROW_SELECTOR: ".sd-tool-chip-row", // 无 steps 时平滑回退的工具胶囊行选择器
  LEGACY_SUMMARY_BTN_SELECTOR: 'button[data-tool-summary="completed"]', // 回退态多项已完成步骤收束按钮选择器
  MSG_TS_OLDER: 1_798_516_810_000, // 历史第一轮助手消息毫秒时间戳
  MSG_TS_LATEST: 1_798_516_860_000, // 最新第二轮助手消息毫秒时间戳
  OLDER_TURN_ID: "turn-trace-old-01", // 历史第一轮对话轮次标识
  LATEST_TURN_ID: "turn-trace-new-02", // 最新第二轮对话轮次标识
  LEGACY_TURN_ID: "turn-trace-legacy-03", // 仅含 toolCalls 回退轮次标识
  LIVE_STEP_TITLE_1: "扫描桌面并规划时钟布局", // Live 态第一步步骤标题
  LIVE_STEP_THINKING_1: "已检查现有双轨网格，中央呼吸区净空完好。", // Live 态第一步已收敛思考内容
  LIVE_STEP_TITLE_2: "生成极简模拟时钟沙箱", // Live 态第二步步骤标题
  LIVE_STEP_THINKING_2: "正在按 Apple Liquid Glass 规范输出表盘代码…", // Live 态第二步流式思考内容
  LIVE_LOG_A: "正在生成 Liquid Glass 沙箱代码…", // Live 态工具子步骤进度日志甲
  LIVE_LOG_B: "第 1 轮离屏审校 91 分，达标准入", // Live 态工具子步骤进度日志乙
  OLDER_STEP_TITLE: "尝试收纳桌面组件", // 历史轮次步骤标题
  OLDER_STEP_THINKING: "检测到活跃项目已锁定，将跳过并请求确认。", // 历史轮次思考文本
  OLDER_SKIPPED_SUMMARY: "已跳过锁定组件：活跃项目", // 历史轮次涉锁跳过工具摘要
  OLDER_FAILED_SUMMARY: "离屏审校连接超时", // 历史轮次失败工具摘要
  OLDER_REPLY: "已跳过锁定项并记录审校异常。", // 历史轮次助手回复正文
  LATEST_STEP_TITLE: "生成并替换浅色适配壁纸", // 最新轮次步骤标题
  LATEST_STEP_THINKING: "已分析亮色主题对比度，准备应用浅灰渐变壁纸。", // 最新轮次思考文本
  LATEST_LOG_TEXT: "正在校验新壁纸色彩与文字可读性…", // 最新轮次子步骤日志
  LATEST_TOOL_SUMMARY: "已替换桌面浅色极简壁纸", // 最新轮次工具执行摘要
  LATEST_REPLY: "已为你更换浅色极简桌面壁纸。", // 最新轮次助手回复正文
  LEGACY_REPLY: "已整理桌面并更新简报。", // 仅 toolCalls 回退轮次助手回复正文
  LEGACY_SUMMARY_1: "已读取当前桌面组件列表", // 回退轮次第一条完成工具摘要
  LEGACY_SUMMARY_2: "已按 4-4-4 排布未锁定组件", // 回退轮次第二条完成工具摘要
  STEP_DURATION_MS: 1450, // 持久化单步耗时毫秒样本
  RUST_FORGE_RUNNING_SUMMARY: "正在编译 Rust 插件并执行静态审计…", // 触发 Live 态 Rust 锻造第 4 阶段文案的工具进度摘要
  RUST_FORGE_EXPECTED_STAGE: "编译中", // Rust 锻造第 4 阶段在轨迹工具行中预期显示的阶段文案
  RUST_FORGE_INITIAL_TIMER: "0.0s", // Rust 锻造秒表初始显示读数
  RUST_FORGE_TICK_ADVANCE_MS: 1100, // 验证 Rust 锻造秒表实时递增推进的虚拟毫秒数
  RUST_FORGE_TICKED_TIMER: "1.1s", // 推进 1100ms 后 Rust 锻造秒表预期显示读数
  RUST_PLUGIN_TOOL_SELECTOR: 'li[data-tool-name="design_rust_plugin_widget"]', // Rust 插件工具行选择器
  RUST_PLUGIN_EDIT_TOOL_SELECTOR: 'li[data-tool-name="edit_rust_plugin_widget"]', // Rust 插件增量重编工具行选择器
  RUST_PLUGIN_EDIT_LABEL: "增量修改并重编 Rust 插件", // 第十七工具 edit_rust_plugin_widget 预期中文标签文案
  TOOL_CHIP_LABEL_SELECTOR: ".sd-tool-chip-label", // 工具胶囊与轨迹行主标签选择器
  SVG_ICON_SELECTOR: "svg", // 工具行线性语义图标 SVG 元素选择器
  GHOST_FORGE_CARD_SELECTOR: '[data-ghost-forge-card="true"]', // 桌面 Rust 插件 5 阶段锻造骨架卡选择器
  GHOST_FORGE_STEP_ATTR: "data-forge-step", // 锻造骨架卡当前激活阶段序号属性名
  GHOST_FORGE_EXPECTED_STEP_4: "4", // 编译中摘要在锻造骨架卡中对应的第 4 阶段序号
  EDIT_PLUGIN_PROGRESS_TURN_ID: "turn-edit-forge-01", // 模拟推送 edit_rust_plugin_widget 进度事件使用的轮次标识
  EDIT_PLUGIN_PROGRESS_CALL_ID: "call-edit-forge-01", // 模拟推送 edit_rust_plugin_widget 进度事件使用的调用标识
  TOOL_META_SELECTOR: ".sd-tool-chip-meta", // 工具行右侧摘要与秒表等宽文本选择器
  AUTOSCROLL_CLIENT_HEIGHT: 120, // 自动滚底单测容器可视高度像素
  AUTOSCROLL_HEIGHT_STEP_1: 400, // 自动滚底第一步展开后的内容总高度像素
  AUTOSCROLL_HEIGHT_STEP_2: 560, // 自动滚底第二步流式增量后的内容总高度像素
  AUTOSCROLL_HEIGHT_STEP_3: 700, // 手动上滑后追加流式增量时的内容总高度像素
  AUTOSCROLL_HEIGHT_STEP_4: 840, // 滚回近底后再次追加增量时的内容总高度像素
  AUTOSCROLL_USER_SCROLLED_UP_TOP: 40, // 模拟用户手动向上滚动远离底部的 scrollTop 像素值
  AUTOSCROLL_NEAR_BOTTOM_TOP: 560, // 模拟用户滚回距底 32px 容差范围内的 scrollTop 像素值
  LIVE_STEP_TITLE_3: "汇总最终桌面反馈", // 多步流式自动滚底测试第三步标题
  LIVE_STEP_THINKING_3: "验证卡片几何边界与对比度均达标。", // 多步流式自动滚底测试第三步思考文本
} as const;
