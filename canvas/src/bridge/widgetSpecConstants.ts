// 定义与 shared/widget-schema 对齐的小组件能力、来源、状态、尺寸与模板闭合白名单常量。

/** 白名单允许的 6 种安全原生动作名称列表。 */
export const ACTION_TYPES = [
  "open_project_editor",
  "open_in_iterm2",
  "open_in_chrome",
  "reveal_in_finder",
  "quick_look_file",
  "copy_text",
] as const; // 与 capabilities.schema.json 对齐的全部 6 项安全动作类型集合

/** 小组件来源分类枚举白名单列表。 */
export const WIDGET_SOURCES = ["auto", "user_prompt"] as const; // 与 widget-spec.schema.json 对齐的组件来源值集合

/** 小组件生命周期状态枚举白名单列表。 */
export const WIDGET_STATUSES = ["active", "archived"] as const; // 与 widget-spec.schema.json 对齐的组件生命周期状态集合

/** 供自动排版引擎使用的组件尺寸档位枚举白名单列表。 */
export const WIDGET_SIZE_HINTS = ["S", "M", "L", "XL"] as const; // 与 widget-spec.schema.json 对齐的尺寸档位集合

/** Schema 模式内置组件模板名称闭合白名单列表。 */
export const SCHEMA_WIDGET_TEMPLATES = [
  "project_pods",
  "dev_ports",
  "context_brief",
  "inbox_dock",
  "quick_note",
  "blocks",
] as const; // 与 widget-spec.schema.json 对齐的全部 6 类声明式组件模板集合

/** WidgetCapabilities 允许出现的全部属性键名白名单列表。 */
export const WIDGET_CAPABILITIES_KEYS = [
  "subscriptions",
  "actions",
  "storage",
  "pluginSubscriptions",
  "pluginCommands",
] as const; // 与 capabilities.schema.json additionalProperties: false 对齐的能力对象键集合

/** 背景图焦点百分比坐标允许出现的全部属性键名白名单列表。 */
export const WIDGET_BACKDROP_FOCAL_POINT_KEYS = ["x", "y"] as const; // 与 WidgetBackdropFocalPoint 契约对齐的允许键名列表

/** 预模糊背景图配置对象允许出现的全部属性键名白名单列表。 */
export const WIDGET_BACKDROP_IMAGE_CONFIG_KEYS = [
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
] as const; // 与 WidgetBackdropImageConfig 契约对齐的允许键名列表

/** 极光柔光网背景配置对象允许出现的全部属性键名白名单列表。 */
export const WIDGET_BACKDROP_MESH_CONFIG_KEYS = ["colors", "angleDeg", "intensity"] as const; // 与 WidgetBackdropMeshConfig 契约对齐的允许键名列表

/** 外层小组件背景配置对象允许出现的全部属性键名白名单列表。 */
export const WIDGET_BACKDROP_CONFIG_KEYS = ["kind", "image", "mesh", "solidColor"] as const; // 与 WidgetBackdropConfig 契约对齐的允许键名列表

/** 表面细粒度装饰开关配置对象允许出现的全部属性键名白名单列表。 */
export const WIDGET_DECORATIONS_CONFIG_KEYS = [
  "showEyebrow",
  "topAccentBar",
  "grainOverlay",
  "cursorSpecular",
] as const; // 与 WidgetDecorationsConfig 契约对齐的允许键名列表

/** 小组件外观配置对象允许出现的全部属性键名白名单列表。 */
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
] as const; // 与 WidgetAppearance 契约对齐的允许键名列表

/** widget.updateAppearance RPC 结果允许出现的全部属性键名白名单列表。 */
export const WIDGET_UPDATE_APPEARANCE_RESULT_KEYS = ["widget", "snapshot"] as const; // 与 WidgetUpdateAppearanceResult 契约对齐的允许键名列表

/** widget.pickBackdropAsset RPC 结果允许出现的全部属性键名白名单列表。 */
export const WIDGET_PICK_BACKDROP_ASSET_RESULT_KEYS = [
  "cancelled",
  "assetRef",
  "dominantColor",
  "avgLuminance",
  "p90Luminance",
  "widget",
  "snapshot",
] as const; // 与 WidgetPickBackdropAssetResult 契约对齐的允许键名列表

/** widget.pickBackdropAsset RPC 请求参数允许出现的全部属性键名白名单列表。 */
export const WIDGET_PICK_BACKDROP_ASSET_PARAMS_KEYS = [
  "widgetId",
  "mode",
  "prompt",
  "blurRadiusPx",
  "imageDataBase64",
  "fileName",
] as const; // 与 WidgetPickBackdropAssetParams 契约对齐的允许键名列表

/** 小组件实例与 Schema 规格边界校验使用的数值与标识常量表。 */
export const SCHEMA_SPEC_CONSTANTS = {
  SCHEMA_VERSION: 1, // Schema 声明式组件规格契约版本号
  BLOCKS_TEMPLATE: "blocks", // 通用积木树声明式模板名称标识
  MIN_WIDGET_VERSION: 1, // 小组件乐观锁版本号允许的最小正整数
  MIN_PRIORITY_SCORE: 0, // 小组件优先级评分合法下限
  MAX_PRIORITY_SCORE: 1, // 小组件优先级评分合法上限
} as const;
