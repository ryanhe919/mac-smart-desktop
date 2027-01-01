// 定义 canvas.reportLog 校验与画布全局异常桥接上报单元测试使用的边界常量。

/** 画布错误上报与 canvas.reportLog 响应边界校验单元测试常量集合。 */
export const CANVAS_ERROR_REPORTING_CONSTANTS = {
  SAMPLE_SCOPE: "widgets.sandbox", // 合法画布日志作用域样本
  SAMPLE_WARN_MSG: "Sandbox render fallback triggered", // 合法告警级日志消息样本
  SAMPLE_ERROR_MSG: "Uncaught widget hydration error", // 合法错误级日志消息样本
  SAMPLE_INFO_MSG: "Canvas state hydrated cleanly", // 应被忽略的常规信息日志消息样本
  SAMPLE_DEBUG_MSG: "Pointer moved across tile", // 应被忽略的调试级日志消息样本
  SAMPLE_DETAIL_WIDGET: "w-clock-1", // 日志附加明细中的示例小组件标识
  SAMPLE_DETAIL_ATTEMPT: 2, // 日志附加明细中的示例重试次数
  BLANK_SCOPE: "   ", // 用于验证空白作用域回退默认值的测试样本
  BLANK_MESSAGE: "\t\n ", // 用于验证空白消息回退默认值的测试样本
  OVERLONG_SCOPE_LEN: 90, // 超过 64 字符契约上限的超长作用域测试长度
  OVERLONG_MESSAGE_LEN: 1_200, // 超过 1024 字符契约上限的超长消息测试长度
  OVERLONG_DETAIL_VAL_LEN: 2_300, // 序列化后超过 2048 字符契约上限的超长详情值长度
  OVERLONG_CHAR_SCOPE: "s", // 构造超长作用域使用的重复字符
  OVERLONG_CHAR_MESSAGE: "m", // 构造超长消息使用的重复字符
  OVERLONG_CHAR_DETAIL: "d", // 构造超长详情使用的重复字符
  WINDOW_ERROR_MSG: "ReferenceError: widgetSpec is not defined", // 窗口同步脚本错误事件消息样本
  WINDOW_ERROR_FILE: "canvas/src/App.tsx", // 窗口同步脚本错误来源文件名样本
  WINDOW_ERROR_LINE: 42, // 窗口同步脚本错误行号样本
  WINDOW_ERROR_COL: 11, // 窗口同步脚本错误列号样本
  REJECTION_ERROR_MSG: "Native transport socket closed", // 未处理 Promise 拒绝错误对象消息样本
  REJECTION_STRING_MSG: "Transient IPC timeout", // 未处理 Promise 拒绝纯字符串原因样本
  REJECTED_REPORT_ERR: "Bridge disconnected while reporting log", // 模拟 reportLog RPC 自身失败抛出的异常文案
  TEARDOWN_ERROR_MSG: "Post-teardown error must not be forwarded", // 注销监听后发射的验证隔离错误消息
  TEARDOWN_REJECTION_MSG: "Post-teardown rejection must not be forwarded", // 注销监听后发射的验证隔离拒绝消息
  INVALID_REPORT_RESULTS: [
    null,
    undefined,
    true,
    "recorded",
    [],
    {},
    { recorded: "true" },
    { recorded: 1 },
    { recorded: null },
    { recorded: true, extra: "unexpected" },
  ] as const, // 应被 validateCanvasReportLogResult 拒绝的非法响应载荷矩阵
} as const;
