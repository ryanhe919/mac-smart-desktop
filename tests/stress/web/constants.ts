// 定义 Web 画布隔离内存与稳定性压力测试使用的循环规模、内存红线与交互选择器常量。

/** Web 沙箱微组件高频生命周期与 HUD 双态切换压测常量集合。 */
export const WEB_STRESS_CONSTANTS = {
  PRESET_URL: "/?visualPreset=light-warm", // 压测使用的无调试条亮色视觉预设地址
  BASELINE_WIDGET_COUNT: 5, // 共享夹具初始桌面活跃小组件总数
  ACTIVE_WITH_SANDBOX_COUNT: 6, // 创建单个沙箱微组件后预期活跃组件总数
  SANDBOX_CYCLES: 200, // 连续创建、刷新与归档删除沙箱微组件的总压测轮次
  HUD_TOGGLE_CYCLES: 100, // 连续执行桌面态与 HUD 浮现态双态切换的总轮次
  MAX_HEAP_GROWTH_MB: 30.0, // GC 后允许的 JS 堆内存最大净增红线兆字节数
  BYTES_PER_MEGABYTE: 1_048_576, // 字节转换为兆字节的换算系数
  GC_PASS_COUNT: 3, // 采集堆快照前连续触发 V8 垃圾回收与事件循环让出的轮数
  GC_SETTLE_DELAY_MS: 50, // 每轮 GC 之间等待 detached iframe 回收落稳的毫秒数
  BASE_SYSTEM_TIME_MS: 1_798_516_800_000, // 沙箱时间订阅刷新压测使用的基准毫秒时间戳
  SIGNAL_STEP_MS: 3_600_000, // 每轮刷新向沙箱推送的单小时递增毫秒步长
  SYSTEM_TIMEZONE: "Asia/Shanghai", // 刷新系统时间信号使用的确定性时区标识
  SYSTEM_ISO_DATE: "2026-12-29", // 刷新系统时间信号使用的确定性日期文本
  THEME_TOGGLE_INTERVAL: 25, // 每隔多少轮切换一次明暗外观以覆盖沙箱免重载换肤链路
  PROMPT_PREFIX: "做一个压力倒计时卡片 ", // 稳定命中沙箱倒计时模板的自然语言需求前缀
  PROMPT_WIDGET_ID_PREFIX: "w-prompt-", // MockBridge 顺序生成的沙箱小组件标识前缀
  PROMPT_INPUT_ARIA: "输入你想新建或微调的小组件需求", // Smart Prompt Bar 输入框无障碍标签
  PROMPT_SUBMIT_ARIA: "提交小组件需求", // Smart Prompt Bar 提交按钮无障碍标签
  ARCHIVE_MENU_LABEL: "收纳到历史抽屉", // 右键上下文菜单收纳归档项文案
  HUD_DRAWER_ARIA: "打开历史收纳抽屉", // HUD 底部工具栏打开历史抽屉按钮无障碍标签
  DRAWER_DIALOG_ARIA: "历史收纳抽屉", // 历史收纳抽屉对话框无障碍标签
  DRAWER_CLOSE_ARIA: "关闭历史收纳抽屉", // 历史收纳抽屉关闭按钮无障碍标签
  DELETE_BTN_SELECTOR: 'button[aria-label^="永久删除小组件："]', // 归档卡片内永久删除按钮选择器
  SANDBOX_EYEBROW_CLICK_X: 24, // 避开 iframe 精准右键点击沙箱卡片顶标的水平偏移像素
  SANDBOX_EYEBROW_CLICK_Y: 18, // 避开 iframe 精准右键点击沙箱卡片顶标的垂直偏移像素
  SANDBOX_METRIC_SELECTOR: "#sd-metric", // 沙箱倒计时微组件内部主数值节点选择器
  COUNTDOWN_VALUE_PATTERN: /^\d+d \d{2}h$/, // 验证沙箱脚本成功订阅并渲染倒计时的输出正则
  INITIAL_ARCHIVED_COUNT: 2, // 共享夹具初始归档卡片数量
} as const;
