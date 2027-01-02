// 定义 Bridge 契约校验失败字段级诊断使用的允许键白名单与文案标签常量。

/** 背景图焦点坐标对象允许的属性键名白名单列表。 */
export const WIDGET_BACKDROP_FOCAL_KEYS = ["x", "y"] as const; // 与 appearanceValidators 焦点坐标校验对齐的键集合

/** 预模糊背景图配置对象允许的属性键名白名单列表。 */
export const WIDGET_BACKDROP_IMAGE_KEYS = [
  "source",
  "assetRef",
  "focalPoint",
  "blurRadiusPx",
  "opacity",
  "scrimStrength",
  "scrimOpacityFloor",
  "vignette",
  "dominantColor",
  "avgLuminance",
  "p90Luminance",
  "prompt",
] as const; // 与 widget-spec.schema.json WidgetBackdropImageConfig 对齐的键集合

/** 极光柔光网背景配置对象允许的属性键名白名单列表。 */
export const WIDGET_BACKDROP_MESH_KEYS = ["colors", "angleDeg", "intensity"] as const; // 与 WidgetBackdropMeshConfig 对齐的键集合

/** 外层小组件背景配置对象允许的属性键名白名单列表。 */
export const WIDGET_BACKDROP_KEYS = ["kind", "image", "mesh", "solidColor"] as const; // 与 WidgetBackdropConfig 对齐的键集合

/** 小组件表面装饰开关配置对象允许的属性键名白名单列表。 */
export const WIDGET_DECORATIONS_KEYS = [
  "showEyebrow",
  "topAccentBar",
  "grainOverlay",
  "cursorSpecular",
] as const; // 与 WidgetDecorationsConfig 对齐的键集合

/** 小组件视觉外观配置对象允许的属性键名白名单列表。 */
export const WIDGET_APPEARANCE_KEYS = [
  "preset",
  "backdrop",
  "inkMode",
  "accentOverride",
  "surfaceOpacity",
  "borderStyle",
  "cornerStyle",
  "density",
  "decorations",
] as const; // 与 widget-spec.schema.json WidgetAppearance 对齐的键集合

/** widget.updateAppearance RPC 响应允许的属性键名白名单列表。 */
export const WIDGET_UPDATE_APPEARANCE_RESULT_KEYS = ["widget", "snapshot"] as const; // 与 WidgetUpdateAppearanceResult 契约对齐的键集合

/** widget.pickBackdropAsset RPC 响应允许的属性键名白名单列表。 */
export const WIDGET_PICK_BACKDROP_RESULT_KEYS = [
  "cancelled",
  "assetRef",
  "dominantColor",
  "avgLuminance",
  "p90Luminance",
  "widget",
  "snapshot",
] as const; // 与 WidgetPickBackdropAssetResult 契约对齐的键集合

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
  PAYLOAD_PREFIX: "payload", // 事件封包诊断载荷内部字段时使用的路径前缀
} as const;
