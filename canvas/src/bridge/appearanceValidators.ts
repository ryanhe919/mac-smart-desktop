// 在 Bridge 唯一信任边界校验 WidgetAppearance 外观契约及背景图资产 RPC 返回结构。
import {
  BRIDGE_CONSTANTS,
  WIDGET_BACKDROP_IMAGE_SOURCES,
  WIDGET_BACKDROP_KINDS,
  WIDGET_BACKDROP_SCRIM_STRENGTHS,
  WIDGET_BORDER_STYLES,
  WIDGET_CORNER_STYLES,
  WIDGET_DENSITIES,
  WIDGET_INK_MODES,
  WIDGET_PICK_BACKDROP_MODES,
  WIDGET_STYLE_PRESETS,
} from "./constants";
import type {
  StateSnapshot,
  WidgetAppearance,
  WidgetBackdropConfig,
  WidgetBackdropFocalPoint,
  WidgetBackdropImageConfig,
  WidgetBackdropMeshConfig,
  WidgetDecorationsConfig,
  WidgetInstance,
  WidgetPickBackdropAssetParams,
  WidgetPickBackdropAssetResult,
  WidgetUpdateAppearanceResult,
} from "./types";

/** 校验任意值是否为非数组普通对象。 */
function isPlainObject(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

/** 校验任意值是否处于指定闭区间范围内的有限数字。 */
function isNumberInRange(value: unknown, min: number, max: number): value is number {
  return typeof value === "number" && Number.isFinite(value) && value >= min && value <= max;
}

/** 校验任意值是否属于给定字符串字面量枚举集合。 */
function isEnumMember<T extends string>(value: unknown, allowed: readonly T[]): value is T {
  return typeof value === "string" && allowed.some((item) => item === value);
}

/** 校验任意值是否为合法的 6 位十六进制 sRGB 颜色字符串。 */
function isHexColorString(value: unknown): value is string {
  return typeof value === "string" && BRIDGE_CONSTANTS.HEX_COLOR_PATTERN.test(value);
}

/** 校验对象所有键名均在白名单允许集合内。 */
function hasOnlyAllowedKeys(
  record: Record<string, unknown>,
  allowedKeys: readonly string[],
): boolean {
  return Object.keys(record).every((key) => allowedKeys.includes(key));
}

/** 校验背景图焦点百分比坐标对象（x 与 y 均在 0 到 100 之间）。 */
function isBackdropFocalPoint(value: unknown): value is WidgetBackdropFocalPoint {
  if (!isPlainObject(value) || !hasOnlyAllowedKeys(value, ["x", "y"])) {
    return false;
  }
  return (
    isNumberInRange(
      value.x,
      BRIDGE_CONSTANTS.MIN_FOCAL_PERCENT,
      BRIDGE_CONSTANTS.MAX_FOCAL_PERCENT,
    ) &&
    isNumberInRange(value.y, BRIDGE_CONSTANTS.MIN_FOCAL_PERCENT, BRIDGE_CONSTANTS.MAX_FOCAL_PERCENT)
  );
}

/** 校验背景图配置对象中的核心资产标识、模糊半径、不透明度与护盾下限。 */
function hasValidBackdropImageCore(value: Record<string, unknown>): boolean {
  const validSource = isEnumMember(value.source, WIDGET_BACKDROP_IMAGE_SOURCES);
  const validRef =
    typeof value.assetRef === "string" &&
    value.assetRef.length >= 1 &&
    value.assetRef.length <= BRIDGE_CONSTANTS.MAX_ASSET_REF_LENGTH;
  const validFocal = value.focalPoint === undefined || isBackdropFocalPoint(value.focalPoint);
  const validBlur =
    value.blurRadiusPx === undefined ||
    isNumberInRange(
      value.blurRadiusPx,
      BRIDGE_CONSTANTS.MIN_BLUR_RADIUS_PX,
      BRIDGE_CONSTANTS.MAX_BLUR_RADIUS_PX,
    );
  const validOpacity =
    value.opacity === undefined ||
    isNumberInRange(
      value.opacity,
      BRIDGE_CONSTANTS.MIN_BACKDROP_OPACITY,
      BRIDGE_CONSTANTS.MAX_BACKDROP_OPACITY,
    );
  const validScrimFloor =
    value.scrimOpacityFloor === undefined ||
    isNumberInRange(
      value.scrimOpacityFloor,
      BRIDGE_CONSTANTS.MIN_SCRIM_OPACITY_FLOOR,
      BRIDGE_CONSTANTS.MAX_SCRIM_OPACITY_FLOOR,
    );
  return validSource && validRef && validFocal && validBlur && validOpacity && validScrimFloor;
}

/** 校验背景图配置对象中的护盾档位、渐晕、主色、亮度及 AI 提示词字段。 */
function hasValidBackdropImageOptics(value: Record<string, unknown>): boolean {
  const validStrength =
    value.scrimStrength === undefined ||
    isEnumMember(value.scrimStrength, WIDGET_BACKDROP_SCRIM_STRENGTHS);
  const validVignette = value.vignette === undefined || isNumberInRange(value.vignette, 0, 1);
  const validDom = value.dominantColor === undefined || isHexColorString(value.dominantColor);
  const validAvg = value.avgLuminance === undefined || isNumberInRange(value.avgLuminance, 0, 1);
  const validP90 = value.p90Luminance === undefined || isNumberInRange(value.p90Luminance, 0, 1);
  const validPrompt =
    value.prompt === undefined ||
    value.prompt === null ||
    (typeof value.prompt === "string" &&
      value.prompt.length <= BRIDGE_CONSTANTS.MAX_BACKDROP_PROMPT_LENGTH);
  return validStrength && validVignette && validDom && validAvg && validP90 && validPrompt;
}

/** 校验任意值是否为合法的预模糊背景图配置对象。 */
export function isWidgetBackdropImageConfig(value: unknown): value is WidgetBackdropImageConfig {
  const allowedKeys = [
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
  ];
  if (!isPlainObject(value) || !hasOnlyAllowedKeys(value, allowedKeys)) {
    return false;
  }
  return hasValidBackdropImageCore(value) && hasValidBackdropImageOptics(value);
}

/** 校验任意值是否为合法的极光柔光网背景配置对象。 */
export function isWidgetBackdropMeshConfig(value: unknown): value is WidgetBackdropMeshConfig {
  if (!isPlainObject(value) || !hasOnlyAllowedKeys(value, ["colors", "angleDeg", "intensity"])) {
    return false;
  }
  const validColors =
    value.colors === undefined ||
    (Array.isArray(value.colors) &&
      value.colors.length >= BRIDGE_CONSTANTS.MIN_MESH_COLORS &&
      value.colors.length <= BRIDGE_CONSTANTS.MAX_MESH_COLORS &&
      value.colors.every(isHexColorString));
  const validAngle =
    value.angleDeg === undefined ||
    isNumberInRange(
      value.angleDeg,
      BRIDGE_CONSTANTS.MIN_MESH_ANGLE_DEG,
      BRIDGE_CONSTANTS.MAX_MESH_ANGLE_DEG,
    );
  const validIntensity = value.intensity === undefined || isNumberInRange(value.intensity, 0, 1);
  return validColors && validAngle && validIntensity;
}

/** 校验任意值是否为合法的外层小组件背景配置对象。 */
export function isWidgetBackdropConfig(value: unknown): value is WidgetBackdropConfig {
  if (
    !isPlainObject(value) ||
    !hasOnlyAllowedKeys(value, ["kind", "image", "mesh", "solidColor"])
  ) {
    return false;
  }
  const validKind = isEnumMember(value.kind, WIDGET_BACKDROP_KINDS);
  const validImage = value.image === undefined || isWidgetBackdropImageConfig(value.image);
  const validMesh = value.mesh === undefined || isWidgetBackdropMeshConfig(value.mesh);
  const validSolid = value.solidColor === undefined || isHexColorString(value.solidColor);
  return validKind && validImage && validMesh && validSolid;
}

/** 校验任意值是否为合法的表面细粒度装饰开关配置对象。 */
export function isWidgetDecorationsConfig(value: unknown): value is WidgetDecorationsConfig {
  const allowedKeys = ["showEyebrow", "topAccentBar", "grainOverlay", "cursorSpecular"];
  if (!isPlainObject(value) || !hasOnlyAllowedKeys(value, allowedKeys)) {
    return false;
  }
  return allowedKeys.every((key) => value[key] === undefined || typeof value[key] === "boolean");
}

/** 校验任意值是否为符合 widget-spec.schema.json 契约的 WidgetAppearance 对象。 */
export function isWidgetAppearance(value: unknown): value is WidgetAppearance {
  const allowedKeys = [
    "preset",
    "backdrop",
    "inkMode",
    "accentOverride",
    "surfaceOpacity",
    "borderStyle",
    "cornerStyle",
    "density",
    "decorations",
  ];
  if (!isPlainObject(value) || !hasOnlyAllowedKeys(value, allowedKeys)) {
    return false;
  }
  const validPreset =
    value.preset === undefined || isEnumMember(value.preset, WIDGET_STYLE_PRESETS);
  const validBackdrop = value.backdrop === undefined || isWidgetBackdropConfig(value.backdrop);
  const validInk = value.inkMode === undefined || isEnumMember(value.inkMode, WIDGET_INK_MODES);
  const validAccent =
    value.accentOverride === undefined ||
    value.accentOverride === null ||
    isHexColorString(value.accentOverride);
  const validSurfaceOpacity =
    value.surfaceOpacity === undefined ||
    isNumberInRange(
      value.surfaceOpacity,
      BRIDGE_CONSTANTS.MIN_SURFACE_OPACITY,
      BRIDGE_CONSTANTS.MAX_SURFACE_OPACITY,
    );
  const validBorder =
    value.borderStyle === undefined || isEnumMember(value.borderStyle, WIDGET_BORDER_STYLES);
  const validCorner =
    value.cornerStyle === undefined || isEnumMember(value.cornerStyle, WIDGET_CORNER_STYLES);
  const validDensity = value.density === undefined || isEnumMember(value.density, WIDGET_DENSITIES);
  const validDecorations =
    value.decorations === undefined || isWidgetDecorationsConfig(value.decorations);
  return (
    validPreset &&
    validBackdrop &&
    validInk &&
    validAccent &&
    validSurfaceOpacity &&
    validBorder &&
    validCorner &&
    validDensity &&
    validDecorations
  );
}

/** 校验 widget.updateAppearance RPC 的入站结果结构。 */
export function isWidgetUpdateAppearanceResult(
  value: unknown,
  isWidget: (candidate: unknown) => candidate is WidgetInstance,
  isSnapshot: (candidate: unknown) => candidate is StateSnapshot,
): value is WidgetUpdateAppearanceResult {
  return (
    isPlainObject(value) &&
    hasOnlyAllowedKeys(value, ["widget", "snapshot"]) &&
    isWidget(value.widget) &&
    isSnapshot(value.snapshot)
  );
}

/** 校验 widget.pickBackdropAsset RPC 的入站结果结构。 */
export function isWidgetPickBackdropAssetResult(
  value: unknown,
  isWidget: (candidate: unknown) => candidate is WidgetInstance,
  isSnapshot: (candidate: unknown) => candidate is StateSnapshot,
): value is WidgetPickBackdropAssetResult {
  const allowedKeys = [
    "cancelled",
    "assetRef",
    "dominantColor",
    "avgLuminance",
    "p90Luminance",
    "widget",
    "snapshot",
  ];
  if (!isPlainObject(value) || !hasOnlyAllowedKeys(value, allowedKeys)) {
    return false;
  }
  if (typeof value.cancelled !== "boolean") {
    return false;
  }
  const validRef =
    value.assetRef === undefined ||
    value.assetRef === null ||
    (typeof value.assetRef === "string" &&
      value.assetRef.length >= 1 &&
      value.assetRef.length <= BRIDGE_CONSTANTS.MAX_ASSET_REF_LENGTH);
  const validDom =
    value.dominantColor === undefined ||
    value.dominantColor === null ||
    isHexColorString(value.dominantColor);
  const validAvg =
    value.avgLuminance === undefined ||
    value.avgLuminance === null ||
    isNumberInRange(value.avgLuminance, 0, 1);
  const validP90 =
    value.p90Luminance === undefined ||
    value.p90Luminance === null ||
    isNumberInRange(value.p90Luminance, 0, 1);
  const validWidget = value.widget === undefined || value.widget === null || isWidget(value.widget);
  const validSnapshot =
    value.snapshot === undefined || value.snapshot === null || isSnapshot(value.snapshot);
  return validRef && validDom && validAvg && validP90 && validWidget && validSnapshot;
}

/** 校验 widget.pickBackdropAsset RPC 请求参数是否满足选图、生图或拖图直达契约。 */
export function isWidgetPickBackdropAssetParams(
  value: unknown,
): value is WidgetPickBackdropAssetParams {
  const allowedKeys = ["widgetId", "mode", "prompt", "blurRadiusPx", "imageDataBase64", "fileName"];
  if (!isPlainObject(value) || !hasOnlyAllowedKeys(value, allowedKeys)) {
    return false;
  }
  const validWidgetId =
    typeof value.widgetId === "string" &&
    value.widgetId.length >= 1 &&
    value.widgetId.length <= BRIDGE_CONSTANTS.MAX_ID_LENGTH;
  const validMode = isEnumMember(value.mode, WIDGET_PICK_BACKDROP_MODES);
  const validPrompt =
    value.prompt === undefined ||
    value.prompt === null ||
    (typeof value.prompt === "string" &&
      value.prompt.length <= BRIDGE_CONSTANTS.MAX_BACKDROP_PROMPT_LENGTH);
  const validBlur =
    value.blurRadiusPx === undefined ||
    isNumberInRange(
      value.blurRadiusPx,
      BRIDGE_CONSTANTS.MIN_BLUR_RADIUS_PX,
      BRIDGE_CONSTANTS.MAX_BLUR_RADIUS_PX,
    );
  const validInline =
    value.imageDataBase64 === undefined ||
    value.imageDataBase64 === null ||
    (typeof value.imageDataBase64 === "string" &&
      value.imageDataBase64.length <= BRIDGE_CONSTANTS.MAX_INLINE_IMAGE_BASE64_LENGTH);
  const validFileName =
    value.fileName === undefined ||
    value.fileName === null ||
    (typeof value.fileName === "string" &&
      value.fileName.length <= BRIDGE_CONSTANTS.MAX_BACKDROP_FILE_NAME_LENGTH);
  return validWidgetId && validMode && validPrompt && validBlur && validInline && validFileName;
}
