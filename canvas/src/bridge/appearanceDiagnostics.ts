// 在校验失败路径定位 WidgetAppearance 外观配置与背景图资产 RPC 响应中的首个不合规字段。
import {
  BRIDGE_CONSTANTS,
  DIAGNOSTIC_LABELS,
  WIDGET_APPEARANCE_KEYS,
  WIDGET_BACKDROP_CONFIG_KEYS,
  WIDGET_BACKDROP_FOCAL_POINT_KEYS,
  WIDGET_BACKDROP_IMAGE_CONFIG_KEYS,
  WIDGET_BACKDROP_IMAGE_SOURCES,
  WIDGET_BACKDROP_KINDS,
  WIDGET_BACKDROP_MESH_CONFIG_KEYS,
  WIDGET_BACKDROP_SCRIM_STRENGTHS,
  WIDGET_BORDER_STYLES,
  WIDGET_CORNER_STYLES,
  WIDGET_DECORATIONS_CONFIG_KEYS,
  WIDGET_DENSITIES,
  WIDGET_INK_MODES,
  WIDGET_PICK_BACKDROP_ASSET_RESULT_KEYS,
  WIDGET_STYLE_PRESETS,
  WIDGET_UPDATE_APPEARANCE_RESULT_KEYS,
} from "./constants";
import {
  checkArrayItems,
  checkBoolean,
  checkBoundedString,
  checkEnum,
  checkNumberInRange,
  checkOptionalBoundedString,
  checkPattern,
  checkRecord,
  checkUnexpectedKeys,
  describeValueType,
  formatFieldPath,
  formatIssue,
  runChecks,
} from "./diagnosticPrimitives";
import { isRecord } from "./validatorPrimitives";

/** 诊断可选数值字段在给定闭区间内的合法性。 */
function checkOptionalRange(
  value: unknown,
  min: number,
  max: number,
  path: string,
  allowNull = false,
): string | null {
  if (value === undefined || (allowNull && value === null)) {
    return null;
  }
  return checkNumberInRange(value, min, max, path);
}

/** 诊断可选 6 位十六进制颜色字段的格式合法性。 */
function checkOptionalHex(value: unknown, path: string, allowNull = false): string | null {
  if (value === undefined || (allowNull && value === null)) {
    return null;
  }
  return checkPattern(value, BRIDGE_CONSTANTS.HEX_COLOR_PATTERN, DIAGNOSTIC_LABELS.HEX_COLOR, path);
}

/** 诊断背景图焦点坐标对象中的首个不合规字段。 */
function diagnoseBackdropFocalPoint(value: unknown, path: string): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  const min = BRIDGE_CONSTANTS.MIN_FOCAL_PERCENT;
  const max = BRIDGE_CONSTANTS.MAX_FOCAL_PERCENT;
  return runChecks([
    () => checkUnexpectedKeys(value, WIDGET_BACKDROP_FOCAL_POINT_KEYS, path),
    () => checkNumberInRange(value.x, min, max, formatFieldPath(path, "x")),
    () => checkNumberInRange(value.y, min, max, formatFieldPath(path, "y")),
  ]);
}

/** 诊断预模糊背景图配置对象中的首个不合规字段。 */
function diagnoseBackdropImage(value: unknown, path: string): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  const p = (field: string): string => formatFieldPath(path, field);
  return runChecks([
    () => checkUnexpectedKeys(value, WIDGET_BACKDROP_IMAGE_CONFIG_KEYS, path),
    () => checkEnum(value.source, WIDGET_BACKDROP_IMAGE_SOURCES, p("source")),
    () => checkBoundedString(value.assetRef, BRIDGE_CONSTANTS.MAX_ASSET_REF_LENGTH, p("assetRef")),
    () =>
      value.focalPoint === undefined
        ? null
        : diagnoseBackdropFocalPoint(value.focalPoint, p("focalPoint")),
    () =>
      checkOptionalRange(
        value.blurRadiusPx,
        BRIDGE_CONSTANTS.MIN_BLUR_RADIUS_PX,
        BRIDGE_CONSTANTS.MAX_BLUR_RADIUS_PX,
        p("blurRadiusPx"),
      ),
    () =>
      checkOptionalRange(
        value.opacity,
        BRIDGE_CONSTANTS.MIN_BACKDROP_OPACITY,
        BRIDGE_CONSTANTS.MAX_BACKDROP_OPACITY,
        p("opacity"),
      ),
    () =>
      checkOptionalRange(
        value.scrimOpacityFloor,
        BRIDGE_CONSTANTS.MIN_SCRIM_OPACITY_FLOOR,
        BRIDGE_CONSTANTS.MAX_SCRIM_OPACITY_FLOOR,
        p("scrimOpacityFloor"),
      ),
    () => diagnoseBackdropImageOptics(value, path),
  ]);
}

/** 诊断预模糊背景图配置中的护盾档位、渐晕、主色、亮度与提示词字段。 */
function diagnoseBackdropImageOptics(value: Record<string, unknown>, path: string): string | null {
  const p = (field: string): string => formatFieldPath(path, field);
  return runChecks([
    () =>
      value.scrimStrength === undefined
        ? null
        : checkEnum(value.scrimStrength, WIDGET_BACKDROP_SCRIM_STRENGTHS, p("scrimStrength")),
    () => checkOptionalRange(value.vignette, 0, 1, p("vignette")),
    () => checkOptionalHex(value.dominantColor, p("dominantColor")),
    () => checkOptionalRange(value.avgLuminance, 0, 1, p("avgLuminance")),
    () => checkOptionalRange(value.p90Luminance, 0, 1, p("p90Luminance")),
    () =>
      checkOptionalBoundedString(
        value.prompt,
        BRIDGE_CONSTANTS.MAX_BACKDROP_PROMPT_LENGTH,
        p("prompt"),
        true,
        true,
      ),
  ]);
}

/** 诊断极光柔光网背景颜色数组的色标数量与十六进制颜色格式。 */
function diagnoseMeshColors(value: unknown, path: string): string | null {
  if (value === undefined) {
    return null;
  }
  if (!Array.isArray(value)) {
    return formatIssue(
      path,
      `${DIAGNOSTIC_LABELS.EXPECTED_ARRAY}, got ${describeValueType(value)}`,
    );
  }
  const min = BRIDGE_CONSTANTS.MIN_MESH_COLORS;
  const max = BRIDGE_CONSTANTS.MAX_MESH_COLORS;
  if (value.length < min || value.length > max) {
    return formatIssue(
      path,
      `${DIAGNOSTIC_LABELS.OUT_OF_RANGE} (length ${value.length}, expected ${min}..${max})`,
    );
  }
  return checkArrayItems(value, path, null, (item, itemPath) =>
    checkPattern(item, BRIDGE_CONSTANTS.HEX_COLOR_PATTERN, DIAGNOSTIC_LABELS.HEX_COLOR, itemPath),
  );
}

/** 诊断极光柔光网背景配置中的色标、渐变角与强度字段。 */
function diagnoseBackdropMesh(value: unknown, path: string): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  const p = (field: string): string => formatFieldPath(path, field);
  return runChecks([
    () => checkUnexpectedKeys(value, WIDGET_BACKDROP_MESH_CONFIG_KEYS, path),
    () => diagnoseMeshColors(value.colors, p("colors")),
    () =>
      checkOptionalRange(
        value.angleDeg,
        BRIDGE_CONSTANTS.MIN_MESH_ANGLE_DEG,
        BRIDGE_CONSTANTS.MAX_MESH_ANGLE_DEG,
        p("angleDeg"),
      ),
    () => checkOptionalRange(value.intensity, 0, 1, p("intensity")),
  ]);
}

/** 诊断外层小组件背景配置对象中的首个不合规字段。 */
function diagnoseBackdropConfig(value: unknown, path: string): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  const p = (field: string): string => formatFieldPath(path, field);
  return runChecks([
    () => checkUnexpectedKeys(value, WIDGET_BACKDROP_CONFIG_KEYS, path),
    () => checkEnum(value.kind, WIDGET_BACKDROP_KINDS, p("kind")),
    () => (value.image === undefined ? null : diagnoseBackdropImage(value.image, p("image"))),
    () => (value.mesh === undefined ? null : diagnoseBackdropMesh(value.mesh, p("mesh"))),
    () => checkOptionalHex(value.solidColor, p("solidColor")),
  ]);
}

/** 诊断表面装饰开关配置对象中的首个不合规字段。 */
function diagnoseDecorationsConfig(value: unknown, path: string): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  return runChecks([
    () => checkUnexpectedKeys(value, WIDGET_DECORATIONS_CONFIG_KEYS, path),
    ...WIDGET_DECORATIONS_CONFIG_KEYS.map(
      (key) => () =>
        value[key] === undefined ? null : checkBoolean(value[key], formatFieldPath(path, key)),
    ),
  ]);
}

/** 诊断 WidgetAppearance 外观配置对象中的首个不合规字段。 */
export function diagnoseWidgetAppearance(value: unknown, path: string): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  const p = (field: string): string => formatFieldPath(path, field);
  return runChecks([
    () => checkUnexpectedKeys(value, WIDGET_APPEARANCE_KEYS, path),
    () =>
      value.preset === undefined
        ? null
        : checkEnum(value.preset, WIDGET_STYLE_PRESETS, p("preset")),
    () =>
      value.backdrop === undefined ? null : diagnoseBackdropConfig(value.backdrop, p("backdrop")),
    () =>
      value.inkMode === undefined ? null : checkEnum(value.inkMode, WIDGET_INK_MODES, p("inkMode")),
    () => checkOptionalHex(value.accentOverride, p("accentOverride"), true),
    () =>
      checkOptionalRange(
        value.surfaceOpacity,
        BRIDGE_CONSTANTS.MIN_SURFACE_OPACITY,
        BRIDGE_CONSTANTS.MAX_SURFACE_OPACITY,
        p("surfaceOpacity"),
      ),
    () =>
      value.borderStyle === undefined
        ? null
        : checkEnum(value.borderStyle, WIDGET_BORDER_STYLES, p("borderStyle")),
    () =>
      value.cornerStyle === undefined
        ? null
        : checkEnum(value.cornerStyle, WIDGET_CORNER_STYLES, p("cornerStyle")),
    () =>
      value.density === undefined ? null : checkEnum(value.density, WIDGET_DENSITIES, p("density")),
    () =>
      value.decorations === undefined
        ? null
        : diagnoseDecorationsConfig(value.decorations, p("decorations")),
  ]);
}

/** 诊断 widget.updateAppearance RPC 响应结果中的首个不合规字段。 */
export function diagnoseWidgetUpdateAppearanceResult(
  value: unknown,
  diagnoseWidget: (candidate: unknown, path: string) => string | null,
  diagnoseSnapshot: (candidate: unknown, path: string) => string | null,
): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, "");
  }
  return runChecks([
    () => checkUnexpectedKeys(value, WIDGET_UPDATE_APPEARANCE_RESULT_KEYS, ""),
    () => diagnoseWidget(value.widget, "widget"),
    () => diagnoseSnapshot(value.snapshot, "snapshot"),
  ]);
}

/** 诊断 widget.pickBackdropAsset RPC 响应结果中的首个不合规字段。 */
export function diagnoseWidgetPickBackdropAssetResult(
  value: unknown,
  diagnoseWidget: (candidate: unknown, path: string) => string | null,
  diagnoseSnapshot: (candidate: unknown, path: string) => string | null,
): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, "");
  }
  return runChecks([
    () => checkUnexpectedKeys(value, WIDGET_PICK_BACKDROP_ASSET_RESULT_KEYS, ""),
    () => checkBoolean(value.cancelled, "cancelled"),
    () =>
      checkOptionalBoundedString(
        value.assetRef,
        BRIDGE_CONSTANTS.MAX_ASSET_REF_LENGTH,
        "assetRef",
        true,
      ),
    () => checkOptionalHex(value.dominantColor, "dominantColor", true),
    () => checkOptionalRange(value.avgLuminance, 0, 1, "avgLuminance", true),
    () => checkOptionalRange(value.p90Luminance, 0, 1, "p90Luminance", true),
    () =>
      value.widget === undefined || value.widget === null
        ? null
        : diagnoseWidget(value.widget, "widget"),
    () =>
      value.snapshot === undefined || value.snapshot === null
        ? null
        : diagnoseSnapshot(value.snapshot, "snapshot"),
  ]);
}
