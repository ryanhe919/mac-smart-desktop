// 定义原生 Bridge 分级超时、进度心跳续期与定时器清理单元测试使用的常量夹具。

/** 原生 Bridge 超时与心跳续期单元测试使用的时序、请求标识与诊断断言常量集合。 */
export const NATIVE_BRIDGE_TIMEOUT_TEST_CONSTANTS = {
  SHORT_DEFAULT_TIMEOUT_MS: 100, // 常规 RPC 短超时测试阈值毫秒数
  SHORT_PROMPT_IDLE_TIMEOUT_MS: 200, // AI 长任务空闲心跳超时窗口测试毫秒数
  SHORT_PROMPT_MAX_TIMEOUT_MS: 600, // AI 长任务绝对总时长上限测试毫秒数
  SHORT_PLUGIN_BUILD_TIMEOUT_MS: 500, // 插件构建分级超时自定义测试毫秒数
  HEARTBEAT_STEP_MS: 120, // 周期性心跳推送间隔毫秒数（短于 200ms 空闲窗）
  HIGH_FREQ_HEARTBEAT_STEP_MS: 100, // 验证硬上限兜底的高频心跳推送间隔毫秒数
  HIGH_FREQ_HEARTBEAT_TICKS: 6, // 覆盖 600ms 硬上限所需的高频推进步数
  MID_WINDOW_STEP_MS: 100, // 空闲超时窗口中段推进毫秒数
  PAST_MAX_ADVANCE_MS: 1_000, // 超过绝对总时长上限验证零残余定时器推进毫秒数
  PLUGIN_MID_RESPONSE_MS: 50_000, // 高于默认 10s 常规超时且低于 150s 插件编译上限的响应时刻
  PLUGIN_BEFORE_BUILD_TIMEOUT_MS: 149_999, // 紧邻 150s 插件编译超时前 1 毫秒检查点
  LONG_PENDING_WAIT_MS: 3_600_000, // 默认无超时 AI RPC 长时挂起一小时验证不触发前端拒绝的推进毫秒数
  CANVAS_READY_BEFORE_TIMEOUT_MS: 9_999, // 紧邻 canvas.ready 默认 10s 超时前 1 毫秒检查点
  PLUGIN_COMMAND_BEFORE_TIMEOUT_MS: 34_999, // 紧邻 plugin.invokeCommand 默认 35s 超时前 1 毫秒检查点
  ONE_MILLISECOND: 1, // 跨过超时边界的最小推进毫秒数
  EXPECTED_PLUGIN_TIMEOUT_DURATION: "150s", // 默认 150_000ms 插件超时在文案中的格式化秒数片段
  EXPECTED_CANVAS_READY_TIMEOUT_DURATION: "10s", // 默认 10_000ms 常规 RPC 超时在文案中的格式化秒数片段
  EXPECTED_PLUGIN_COMMAND_TIMEOUT_DURATION: "35s", // 默认 35_000ms 插件命令 RPC 超时在文案中的格式化秒数片段
  EXPECTED_DEFAULT_TIMEOUT_DURATION: "100ms", // 100ms 常规短超时在文案中的格式化毫秒片段
  EXPECTED_IDLE_TIMEOUT_DURATION: "200ms", // 200ms 空闲心跳超时在文案中的格式化毫秒片段
  EXPECTED_MAX_TIMEOUT_DURATION: "600ms", // 600ms 绝对总时长上限在文案中的格式化毫秒片段
  FIRST_REQUEST_ID: "sd-req-1", // 首个发出 RPC 请求的关联标识符
  SECOND_REQUEST_ID: "sd-req-2", // 第二个发出 RPC 请求的关联标识符
  PLUGIN_WIDGET_ID: "w-plugin-cmd-01", // plugin.invokeCommand 超时回归测试使用的合法目标组件标识
  PLUGIN_COMMAND_NAME: "refresh", // plugin.invokeCommand 超时回归测试使用的合法命令名称
  SESSION_ID: "sess-timeout-unit-01", // 对话助手请求与进度事件使用的测试会话标识
  TURN_ID: "turn-timeout-unit-01", // 对话助手回复与进度事件使用的测试轮次标识
  PROMPT_TEXT: "帮我生成一个番茄钟组件", // 提交组件或对话助手请求使用的示例自然语言指令
  ASSISTANT_REPLY: "已完成组件设计与可视化审校。", // 对话助手心跳续期成功后的预期回复正文
  CREATED_WIDGET_ID: "w-prompt-timeout-01", // widget.submitPrompt 成功返回的预期组件标识
  PLUGIN_ID: "sys-cpu-monitor", // 插件批准分级超时测试使用的合法插件标识
  PLUGIN_NAME: "CPU 监控插件", // 插件批准响应使用的插件展示名称
  PLUGIN_DESC: "采集本机 CPU 实时负载指标", // 插件批准响应使用的插件功能说明
  PLUGIN_VERSION: "0.1.0", // 插件批准响应使用的语义版本号
  PLUGIN_TOPIC: "plugin.sys-cpu-monitor.cpu", // 插件批准响应使用的合法插件信号主题
  PLUGIN_INTERVAL_MS: 2_000, // 插件批准响应使用的合法采样间隔毫秒数
  PLUGIN_SOURCE_HASH: "a1b2c3d4e5f60718293a4b5c6d7e8f901234567890abcdef1234567890abcdef", // 合法 64 位小写十六进制源码哈希
  PLUGIN_SOURCE_PREVIEW: "fn main() {}", // 插件批准响应使用的源码预览文本
  RUSTC_PATH: "/Users/dev/.cargo/bin/rustc", // 工具链探测响应使用的模拟 rustc 路径
  RUSTC_VERSION: "rustc 1.85.0", // 工具链探测响应使用的模拟 rustc 版本
  CARGO_PATH: "/Users/dev/.cargo/bin/cargo", // 工具链探测响应使用的模拟 cargo 路径
  CARGO_VERSION: "cargo 1.85.0", // 工具链探测响应使用的模拟 cargo 版本
  INSTALL_HINT: "curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh", // 工具链响应使用的安装指引文本
  PROGRESS_MSG: "正在执行第 1/3 轮视觉审校…", // 合法助手进度心跳提示文案
  PLANNER_MSG: "正在离屏渲染并审校小组件…", // 合法规划器状态心跳提示文案
  INVALID_PROGRESS_PHASE: "streaming", // 构造畸形 assistant.progress 封包使用的非法阶段值
  VALID_TS_MS: 1_798_700_000_000, // 合法事件与响应载荷统一毫秒时间戳
  SYSTEM_TIME_TZ: "Asia/Shanghai", // 合法 signal.updated 信号载荷时区字符串
  SYSTEM_TIME_ISO_DATE: "2026-12-31", // 合法 signal.updated 信号载荷日期字符串
  BACKEND_ERROR_MESSAGE: "大模型通道暂时不可用", // 模拟原生层返回领域失败响应的错误文案
  EXPECTED_SINGLE_CALLBACK_COUNT: 1, // 验证结算后无二次回调的预期回调次数
  ZERO_TIMERS: 0, // 断言无残余活跃定时器的零值常量
} as const;
