// 定义 ADR-0013 preset.exportWidgets 边界校验与双端桥接单元测试使用的统一常量。

/** 桌面方案导出桥接与校验器单元测试常量集合。 */
export const PRESET_BRIDGE_TEST_CONSTANTS = {
  EXPECTED_ERROR_CODE_COUNT: 21, // 跨端桥接协议闭合的全部机器可读错误码总数
  EXPECTED_RPC_METHOD_COUNT: 30, // 跨端桥接协议闭合的全部 30 个 RPC 方法总数
  PRESET_INVALID_ARCHIVE_CODE: "PRESET_INVALID_ARCHIVE", // 方案包归档结构或哈希违约错误码
  PRESET_AUDIT_FAILED_CODE: "PRESET_AUDIT_FAILED", // 方案包全量代码重审未通过错误码
  INVALID_PARAMS_CODE: "INVALID_PARAMS", // 方案导出参数边界违约错误码
  WIDGET_NOT_FOUND_CODE: "WIDGET_NOT_FOUND", // 指定小组件不存在时的领域错误码
  INTERNAL_ERROR_CODE: "INTERNAL_ERROR", // 响应未通过入站校验时抛出的错误码
  UNKNOWN_ERROR_CODE: "PRESET_UNKNOWN_ERR", // 未在契约声明应被拒绝的非法错误码负例
  PRIMARY_WIDGET_ID: "w-project-pods", // 共享夹具首个合法活跃小组件标识
  SECONDARY_WIDGET_ID: "w-dev-ports", // 共享夹具次个合法活跃小组件标识
  MISSING_WIDGET_ID: "w-missing-preset-404", // 用于触发 WIDGET_NOT_FOUND 的不存在组件标识
  OVER_MAX_WIDGET_COUNT: 65, // 超过 64 项上限的非法 widgetIds 长度负例
  GENERATED_ID_PREFIX: "w-batch-", // 批量构造超限 widgetIds 数组使用的编号前缀
  ARCHIVE_ERROR_MESSAGE: "Invalid .sdpreset archive structure", // 模拟原生返回 PRESET_INVALID_ARCHIVE 的诊断消息
  AUDIT_ERROR_MESSAGE: "All widgets blocked by sandbox auditor", // 模拟原生返回 PRESET_AUDIT_FAILED 的诊断消息
  DIAGNOSTIC_ERROR_MESSAGE: "preset diagnostic", // 通用错误响应测试诊断文案
  SHORT_TIMEOUT_MS: 2_000, // 原生桥接单元测试使用的短超时毫秒数
} as const;
