// 定义 Stage 4 前端双向插件交互、审查浮层、Inspector、迷你胶囊与 M1-M7 微动效集成测试常量。

/** Stage 4 集成测试统一夹具、DOM 标识与断言常量集合。 */
export const STAGE4_MOTION_TEST_CONSTANTS = {
  PLUGIN_ID: "gpu-thermal", // Stage 4 集成测试绑定的 Rust 插件标识
  PLUGIN_TOPIC: "plugin.gpu-thermal.metrics", // Stage 4 集成测试绑定的插件信号主题
  PLUGIN_NAME: "GPU 温控探针", // Stage 4 集成测试插件展示名称
  PLUGIN_DESC: "实时监控 Apple Silicon 温度并支持刷新与阈值调节。", // Stage 4 集成测试插件简介
  PLUGIN_VERSION: "2.1.0", // Stage 4 集成测试插件语义版本号
  PLUGIN_HASH: "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef", // 合法 64 位 SHA-256 摘要
  WIDGET_MEDIUM_ID: "w-s4-plugin-m", // M 尺寸（4×2）绑定插件的沙箱组件标识
  WIDGET_SMALL_ID: "w-s4-plugin-s", // S 尺寸（2×2）绑定插件的沙箱组件标识
  WIDGET_OTHER_ID: "w-project-pods", // 用于校验 M7 聚光环背景压暗的同屏对照组件标识
  WIDGET_TITLE: "GPU 实时温控", // 绑定插件沙箱组件展示标题
  ALLOWED_COMMAND: "refresh_now", // 授权在 pluginCommands 白名单中的合法双向指令
  DENIED_COMMAND: "wipe_cache", // 未在白名单声明应返回 CAPABILITY_DENIED 的越权指令
  CALL_ID_ALLOWED: "sd-pc-1", // 白名单调用请求关联标识
  CALL_ID_DENIED: "sd-pc-2", // 越权调用请求关联标识
  EXPECTED_CSP:
    "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data: blob:; font-src data:; connect-src 'none'; form-action 'none'; base-uri 'none';", // 严禁放宽的沙箱零网络 CSP 策略原文
  SANDBOX_HTML: '<div class="sd-hero-value">52°C</div>', // 沙箱测试渲染主体片段
  SOURCE_PREVIEW: 'fn main() { let _ = std::fs::read_to_string("/proc/stat"); }', // 安全审查矩阵源码预览样本
  COMPILE_ERROR_DETAIL: "error[E0425]: cannot find value `temp` in this scope", // 异常态诊断修复原始报错样本
  VALID_TS_MS: 1_798_517_200_000, // 固定毫秒时间戳
  COMMAND_DURATION_MS: 16, // 双向指令模拟返回耗时毫秒数
  INITIAL_THRESHOLD: 75, // 初始配置温度告警阈值
  UPDATED_THRESHOLD: 88, // 热更新后的温度告警阈值
  INITIAL_INTERVAL_MS: 2_000, // 初始采样间隔毫秒数
  SAMPLE_LOG_LINE: "[1798517200000] [INFO] plugin v2 hot config applied", // 模拟轮转运行日志返回行
  TOKEN_EXTRACT_REGEX: /var TOKEN="([^"]+)"/, // 从 srcdoc 提取随机 postMessage 信道令牌的正则
  MORNING_ANGLE_DEG: 118, // 清晨 06:00 对应的昼夜光学高光起始角度
  NOON_ANGLE_DEG: 135, // 正午 12:00 对应的昼夜光学标准高光角度
  EVENING_ANGLE_DEG: 165, // 傍晚 18:00 及夜间对应的昼夜光学高光角度
  MORNING_HOUR: 6, // 清晨昼夜测试本地小时
  NOON_HOUR: 12, // 正午昼夜测试本地小时
  EVENING_HOUR: 21, // 夜间 21:00 昼夜测试本地小时
  CONFIG_DEBOUNCE_WAIT_MS: 360, // 等待 300ms 防抖热更新触发的定时器推进毫秒数
  FLIP_HALF_WAIT_MS: 200, // 等待 M6 翻转半程 180ms 切换背面 DOM 的推进毫秒数
  FLIP_COMPLETE_WAIT_MS: 220, // 等待 M6 翻转后半程结束清理状态的推进毫秒数
  SNAP_SIZE_FIRST: "4×2", // M4 吸附预览虚框初始尺码角标文本
  SNAP_SIZE_SECOND: "2×2", // M4 吸附预览虚框跨格缩放后的尺码角标文本
  EXPECTED_REVIEW_WIDTH: "340px", // 340px 安全审查侧边浮层预期宽度样式值
  EXPECTED_INSPECTOR_WIDTH: "280px", // 280px 侧边参数 Inspector 浮层预期宽度样式值
  WASM_ENGINE_ATTR: "wasm", // WASM 沙箱执行引擎微标与护栏列 data 属性值
  NATIVE_ENGINE_ATTR: "native", // 原生进程执行引擎微标与护栏列 data 属性值
  WASM_BADGE_CLASS: "sd-plugin-engine-badge--wasm", // 翡翠绿 WASM 沙箱执行引擎微标样式类
  NATIVE_BADGE_CLASS: "sd-plugin-engine-badge--native", // 中性原生进程执行引擎微标样式类
  WASM_GUARDRAIL_PILL_CLASS: "sd-plugin-guardrail-pill--wasm", // WASM 专属 WASI 硬隔离护栏胶囊样式类
  WASM_GUARDRAIL_COUNT: 4, // WASM 沙箱审查浮层必须完整展示的 WASI 硬隔离护栏条目数量
} as const;
