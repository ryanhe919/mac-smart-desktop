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
import {
  hasOnlyAllowedKeys,
  isBoundedString,
  isHexColor,
  isNumberInRange,
  isOneOf,
  isRecord,
} from "./validatorPrimitives";
import {
  WIDGET_APPEARANCE_KEYS,
  WIDGET_BACKDROP_CONFIG_KEYS,
  WIDGET_BACKDROP_FOCAL_POINT_KEYS,
  WIDGET_BACKDROP_IMAGE_CONFIG_KEYS,
  WIDGET_BACKDROP_MESH_CONFIG_KEYS,
  WIDGET_DECORATIONS_CONFIG_KEYS,
  WIDGET_PICK_BACKDROP_ASSET_PARAMS_KEYS,
  WIDGET_PICK_BACKDROP_ASSET_RESULT_KEYS,
  WIDGET_UPDATE_APPEARANCE_RESULT_KEYS,
} from "./widgetSpecConstants";

/** 校验背景图焦点百分比坐标对象（x 与 y 均在 0 到 100 之间）。 */
function isBackdropFocalPoint(value: unknown): value is WidgetBackdropFocalPoint {
  if (!isRecord(value) || !hasOnlyAllowedKeys(value, WIDGET_BACKDROP_FOCAL_POINT_KEYS)) {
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
  const validSource = isOneOf(value.source, WIDGET_BACKDROP_IMAGE_SOURCES);
  const validRef = isBoundedString(value.assetRef, BRIDGE_CONSTANTS.MAX_ASSET_REF_LENGTH);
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
    isOneOf(value.scrimStrength, WIDGET_BACKDROP_SCRIM_STRENGTHS);
  const validVignette = value.vignette === undefined || isNumberInRange(value.vignette, 0, 1);
  const validDom = value.dominantColor === undefined || isHexColor(value.dominantColor);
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
  if (!isRecord(value) || !hasOnlyAllowedKeys(value, WIDGET_BACKDROP_IMAGE_CONFIG_KEYS)) {
    return false;
  }
  return hasValidBackdropImageCore(value) && hasValidBackdropImageOptics(value);
}

/** 校验任意值是否为合法的极光柔光网背景配置对象。 */
export function isWidgetBackdropMeshConfig(value: unknown): value is WidgetBackdropMeshConfig {
  if (!isRecord(value) || !hasOnlyAllowedKeys(value, WIDGET_BACKDROP_MESH_CONFIG_KEYS)) {
    return false;
  }
  const validColors =
    value.colors === undefined ||
    (Array.isArray(value.colors) &&
      value.colors.length >= BRIDGE_CONSTANTS.MIN_MESH_COLORS &&
      value.colors.length <= BRIDGE_CONSTANTS.MAX_MESH_COLORS &&
      value.colors.every(isHexColor));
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
  if (!isRecord(value) || !hasOnlyAllowedKeys(value, WIDGET_BACKDROP_CONFIG_KEYS)) {
    return false;
  }
  const validKind = isOneOf(value.kind, WIDGET_BACKDROP_KINDS);
  const validImage = value.image === undefined || isWidgetBackdropImageConfig(value.image);
  const validMesh = value.mesh === undefined || isWidgetBackdropMeshConfig(value.mesh);
  const validSolid = value.solidColor === undefined || isHexColor(value.solidColor);
  return validKind && validImage && validMesh && validSolid;
}

/** 校验任意值是否为合法的表面细粒度装饰开关配置对象。 */
export function isWidgetDecorationsConfig(value: unknown): value is WidgetDecorationsConfig {
  if (!isRecord(value) || !hasOnlyAllowedKeys(value, WIDGET_DECORATIONS_CONFIG_KEYS)) {
    return false;
  }
  return WIDGET_DECORATIONS_CONFIG_KEYS.every(
    (key) => value[key] === undefined || typeof value[key] === "boolean",
  );
}

/** 校验任意值是否为符合 widget-spec.schema.json 契约的 WidgetAppearance 对象。 */
export function isWidgetAppearance(value: unknown): value is WidgetAppearance {
  if (!isRecord(value) || !hasOnlyAllowedKeys(value, WIDGET_APPEARANCE_KEYS)) {
    return false;
  }
  const validPreset = value.preset === undefined || isOneOf(value.preset, WIDGET_STYLE_PRESETS);
  const validBackdrop = value.backdrop === undefined || isWidgetBackdropConfig(value.backdrop);
  const validInk = value.inkMode === undefined || isOneOf(value.inkMode, WIDGET_INK_MODES);
  const validAccent =
    value.accentOverride === undefined ||
    value.accentOverride === null ||
    isHexColor(value.accentOverride);
  const validSurfaceOpacity =
    value.surfaceOpacity === undefined ||
    isNumberInRange(
      value.surfaceOpacity,
      BRIDGE_CONSTANTS.MIN_SURFACE_OPACITY,
      BRIDGE_CONSTANTS.MAX_SURFACE_OPACITY,
    );
  const validBorder =
    value.borderStyle === undefined || isOneOf(value.borderStyle, WIDGET_BORDER_STYLES);
  const validCorner =
    value.cornerStyle === undefined || isOneOf(value.cornerStyle, WIDGET_CORNER_STYLES);
  const validDensity = value.density === undefined || isOneOf(value.density, WIDGET_DENSITIES);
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
    isRecord(value) &&
    hasOnlyAllowedKeys(value, WIDGET_UPDATE_APPEARANCE_RESULT_KEYS) &&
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
  if (!isRecord(value) || !hasOnlyAllowedKeys(value, WIDGET_PICK_BACKDROP_ASSET_RESULT_KEYS)) {
    return false;
  }
  if (typeof value.cancelled !== "boolean") {
    return false;
  }
  const validRef =
    value.assetRef === undefined ||
    value.assetRef === null ||
    isBoundedString(value.assetRef, BRIDGE_CONSTANTS.MAX_ASSET_REF_LENGTH);
  const validDom =
    value.dominantColor === undefined ||
    value.dominantColor === null ||
    isHexColor(value.dominantColor);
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
  if (!isRecord(value) || !hasOnlyAllowedKeys(value, WIDGET_PICK_BACKDROP_ASSET_PARAMS_KEYS)) {
    return false;
  }
  const validWidgetId = isBoundedString(value.widgetId, BRIDGE_CONSTANTS.MAX_ID_LENGTH);
  const validMode = isOneOf(value.mode, WIDGET_PICK_BACKDROP_MODES);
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
