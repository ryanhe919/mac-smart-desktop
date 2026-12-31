// 定义思考流、步进执行轨迹校验器与 Reducer 单元测试使用的统一边界常量。

/** 思考流增量、步进执行轨迹校验与 Reducer 单测使用的边界与夹具常量集合。 */
export const TRACE_UNIT_TEST_CONSTANTS = {
  THINKING_DELTA_PHASE: "thinking_delta", // 流式思考增量进度阶段枚举值
  THINKING_MIN_SAMPLE: "思", // 单字符合法思考文本正例样本
  THINKING_MAX_LEN: 4000, // 单步思考文本与增量片段最大允许字符数
  THINKING_OVER_MAX_LEN: 4001, // 超出上限的非法思考文本字符数
  MAX_STEPS_COUNT: 20, // 单轮对话结果允许的最大步骤轨迹条数
  OVER_MAX_STEPS_COUNT: 21, // 超出上限的非法步骤轨迹条数
  MAX_STEP_LOGS_COUNT: 20, // 单步允许的最大子步骤进度日志条数
  OVER_MAX_STEP_LOGS_COUNT: 21, // 超出上限的非法子步骤进度日志条数
  MAX_STEP_DURATION_MS: 600_000, // 单步执行耗时允许的最大毫秒数
  OVER_MAX_STEP_DURATION_MS: 600_001, // 超出上限的非法单步耗时毫秒数
  NEGATIVE_DURATION_MS: -1, // 负值非法单步耗时毫秒数
  SAMPLE_DURATION_MS: 1250, // 合法单步执行耗时毫秒数样本
  STEP_TITLE: "规划并构建时间胶囊组件", // 合法单步执行标题样本
  STEP_THINKING: "先检查桌面网格剩余空间，再生成液态玻璃沙箱。", // 合法单步完整思考过程样本
  STEP_LOG_A: "正在生成 Liquid Glass 沙箱代码…", // 合法工具子步骤日志甲
  STEP_LOG_B: "第 1 轮离屏审校 89 分，达标准入", // 合法工具子步骤日志乙
  SESSION_ID: "sess-trace-unit-01", // Reducer 单元测试会话标识
  TURN_ID: "turn-trace-unit-01", // Reducer 单元测试轮次标识
  CALL_ID_A: "call-trace-a", // Reducer 单元测试首个工具调用标识
  CALL_ID_B: "call-trace-b", // Reducer 单元测试次个工具调用标识
  CALL_ID_C: "call-trace-c", // Reducer 单元测试第三个工具调用标识
  INITIAL_THINKING_MSG: "正在思考桌面调整方案…", // 初始思考阶段进度文案
  THINKING_CHUNK_A: "第一段推理内容：", // 流式思考增量拼接首段文本
  THINKING_CHUNK_B: "检查活跃项目舱与空闲列。", // 流式思考增量拼接次段文本
  TOOL_START_MSG: "正在生成小组件…", // 工具运行启动提示文案
  TOOL_DONE_MSG: "已生成时钟小组件", // 工具运行完成摘要文案
  TOOL_SKIPPED_MSG: "已跳过锁定组件", // 工具涉锁跳过摘要文案
  TOOL_ERROR_MSG: "离屏审校失败", // 工具执行失败摘要文案
  SECOND_STEP_MSG: "正在汇总最终回复…", // 第二步推理阶段进度文案
  READY_MSG: "处理完成", // 终态就绪事件进度文案
  ERROR_MSG: "模型推理超时", // 异常终态事件进度文案
} as const;
