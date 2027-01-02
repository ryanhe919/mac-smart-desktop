// 定义 Bridge 契约校验失败字段级诊断使用的空对象键白名单与标准化原因标签常量。

/** 要求为空对象的 RPC 响应允许的属性键名零元素白名单列表。 */
export const EMPTY_OBJECT_KEYS = [] as const; // 与 EmptyObject 契约 additionalProperties: false 对齐的空键集合

/** 契约校验失败字段级诊断使用的统一标准化英文原因标签常量表。 */
export const DIAGNOSTIC_LABELS = {
  EXPECTED_OBJECT: "expected object", // 期望普通对象但收到非对象值时的诊断前缀
  EXPECTED_ARRAY: "expected array", // 期望数组但收到非数组值时的诊断前缀
  EXPECTED_STRING: "expected string", // 期望字符串但收到非字符串值时的诊断前缀
  EXPECTED_BOOLEAN: "expected boolean", // 期望布尔值但收到非布尔值时的诊断前缀
  EXPECTED_FINITE_NUMBER: "expected finite number", // 期望有限数字但收到非法数值时的诊断前缀
  EXPECTED_INTEGER: "expected integer", // 期望整数但收到非整数值时的诊断前缀
  EXPECTED_TRUE: "expected true", // 期望字面量 true 但收到其它值时的诊断文本
  EMPTY_STRING: "empty string", // 必填非空字符串为空串时的诊断文本
  EMPTY_ARRAY: "empty array", // 必填非空数组为空数组时的诊断文本
  OUT_OF_RANGE: "out of range", // 数值超出允许上下界时的诊断前缀
  UNEXPECTED_KEYS: "unexpected keys", // 对象包含协议未声明的额外未知字段时的诊断前缀
  MISSING_KEYS: "missing keys", // 严格键集合对象缺失必填字段时的诊断前缀
  INVALID_VALUE: "invalid value", // 枚举或字面量值不在白名单内时的诊断前缀
  INVALID_RECT: "invalid rect", // 小组件网格矩形坐标或跨度不合法时的诊断文本
  DUPLICATE_VALUE: "duplicate value", // 要求唯一元素的数组中出现重复值时的诊断文本
  HEX_COLOR: "hex color", // 6 位十六进制颜色格式校验标签
  SHA256_HEX: "sha256 hex", // 64 位小写 SHA-256 十六进制哈希格式校验标签
  PLUGIN_ID: "pluginId", // Rust 插件标识符正则格式校验标签
  PLUGIN_SIGNAL_TOPIC: "plugin signal topic", // Rust 插件信号主题正则格式校验标签
  PLUGIN_COMMAND_NAME: "plugin command", // Rust 插件双向命令名称正则格式校验标签
  UNKNOWN_TOPIC: "unknown topic", // 入站事件封包携带未注册主题名时的诊断前缀
  MUTUALLY_EXCLUSIVE_ERROR: "unexpected error field when ok=true", // 成功响应封包同时携带 error 字段时的诊断文本
  MUTUALLY_EXCLUSIVE_RESULT: "unexpected result field when ok=false", // 失败响应封包同时携带 result 字段时的诊断文本
  MUTUALLY_EXCLUSIVE_SANDBOX: "unexpected sandbox field when renderMode=schema", // schema 模式小组件同时携带 sandbox 字段时的诊断文本
  MUTUALLY_EXCLUSIVE_SPEC: "unexpected spec field when renderMode=sandbox", // sandbox 模式小组件同时携带 spec 字段时的诊断文本
  PAYLOAD_PREFIX: "payload", // 事件封包诊断载荷内部字段时使用的路径前缀
} as const;
