// 实现浏览器 Mock Bridge 的小组件外观更新、全局默认记忆与背景图采集/AI 生图逻辑。
import { isWidgetAppearance, isWidgetPickBackdropAssetParams } from "./appearanceValidators";
import { BRIDGE_CONSTANTS, BRIDGE_ERROR_MESSAGES } from "./constants";
import {
  MOCK_BACKDROP_ASSETS,
  MOCK_BACKDROP_DEFAULTS,
  MOCK_BACKDROP_PROMPT_KEYWORDS,
} from "./mock/constants";
import { requireActiveWidget } from "./mockWidgetOps";
import { BridgeRpcError } from "./nativeBridge";
import type {
  StateSnapshot,
  WidgetAppearance,
  WidgetInstance,
  WidgetPickBackdropAssetParams,
  WidgetPickBackdropAssetResult,
  WidgetUpdateAppearanceParams,
  WidgetUpdateAppearanceResult,
} from "./types";

/** 描述 Mock 模式下全局默认外观状态及外观 RPC 控制接口。 */
export interface MockAppearanceController {
  getDefaultAppearance(): WidgetAppearance | null;
  updateAppearance(params: WidgetUpdateAppearanceParams): WidgetUpdateAppearanceResult;
  pickBackdropAsset(params: WidgetPickBackdropAssetParams): WidgetPickBackdropAssetResult;
}

/** 将可选外观配置归一化写入指定小组件实例并递增版本号与时间戳。 */
function applyAppearanceToWidget(
  widget: WidgetInstance,
  appearance: WidgetAppearance | null,
  now: number,
): void {
  widget.appearance = appearance === null ? null : structuredClone(appearance);
  widget.version += 1;
  widget.updatedAt = now;
  widget.lastInteractedAt = now;
}

/** 根据选图模式、提示词或文件名在 Mock 资产表中确定性选取匹配的氛围背景图元数据。 */
function selectMockBackdropAsset(
  mode: WidgetPickBackdropAssetParams["mode"],
  hintText: string | null | undefined,
  pickIndex: number,
) {
  if (
    (mode === "ai_generate" || mode === "inline_data") &&
    typeof hintText === "string" &&
    hintText.trim().length > 0
  ) {
    const normalized = hintText.trim().toLowerCase();
    if (MOCK_BACKDROP_PROMPT_KEYWORDS.WARM.some((kw) => normalized.includes(kw))) {
      return MOCK_BACKDROP_ASSETS[1];
    }
    if (MOCK_BACKDROP_PROMPT_KEYWORDS.AURORA.some((kw) => normalized.includes(kw))) {
      return MOCK_BACKDROP_ASSETS[2];
    }
    if (MOCK_BACKDROP_PROMPT_KEYWORDS.BRIGHT.some((kw) => normalized.includes(kw))) {
      return MOCK_BACKDROP_ASSETS[3];
    }
    if (mode === "ai_generate") {
      return MOCK_BACKDROP_ASSETS[0];
    }
  }
  const index = pickIndex % MOCK_BACKDROP_ASSETS.length;
  return MOCK_BACKDROP_ASSETS[index] ?? MOCK_BACKDROP_ASSETS[0];
}

/** 校验 inline_data 模式必须提供合法长度范围内的 Base64 图片字节内容。 */
function assertInlineBackdropPayload(params: WidgetPickBackdropAssetParams): void {
  if (params.mode !== "inline_data") {
    return;
  }
  const encoded = params.imageDataBase64?.trim() ?? "";
  if (encoded.length === 0 || encoded.length > BRIDGE_CONSTANTS.MAX_INLINE_IMAGE_BASE64_LENGTH) {
    throw new BridgeRpcError("INVALID_PARAMS", BRIDGE_ERROR_MESSAGES.INVALID_APPEARANCE);
  }
}

/** 校验并裁剪背景图模糊半径至合法协议范围。 */
function normalizeBlurRadius(blurRadiusPx: number | undefined): number {
  if (blurRadiusPx === undefined) {
    return BRIDGE_CONSTANTS.DEFAULT_BLUR_RADIUS_PX;
  }
  if (
    !Number.isFinite(blurRadiusPx) ||
    blurRadiusPx < BRIDGE_CONSTANTS.MIN_BLUR_RADIUS_PX ||
    blurRadiusPx > BRIDGE_CONSTANTS.MAX_BLUR_RADIUS_PX
  ) {
    throw new BridgeRpcError("INVALID_PARAMS", BRIDGE_ERROR_MESSAGES.INVALID_APPEARANCE);
  }
  return blurRadiusPx;
}

/** 组装采图或 AI 生图后的标准 frosted_photo 小组件外观配置对象。 */
function buildPickedBackdropAppearance(
  target: WidgetInstance,
  params: WidgetPickBackdropAssetParams,
  chosen: (typeof MOCK_BACKDROP_ASSETS)[number],
  blurRadiusPx: number,
): WidgetAppearance {
  return {
    ...(target.appearance ?? {}),
    preset: "frosted_photo",
    backdrop: {
      kind: "image",
      image: {
        source: params.mode === "ai_generate" ? "ai_generated" : "user_file",
        assetRef: chosen.assetRef,
        focalPoint: {
          x: MOCK_BACKDROP_DEFAULTS.FOCAL_CENTER_PCT,
          y: MOCK_BACKDROP_DEFAULTS.FOCAL_CENTER_PCT,
        },
        blurRadiusPx,
        opacity: BRIDGE_CONSTANTS.DEFAULT_BACKDROP_OPACITY,
        scrimStrength: "auto",
        scrimOpacityFloor: BRIDGE_CONSTANTS.MIN_SCRIM_OPACITY_FLOOR,
        vignette: MOCK_BACKDROP_DEFAULTS.VIGNETTE_STRENGTH,
        dominantColor: chosen.dominantColor,
        avgLuminance: chosen.avgLuminance,
        p90Luminance: chosen.p90Luminance,
        ...(params.prompt !== undefined ? { prompt: params.prompt } : {}),
      },
    },
    inkMode: target.appearance?.inkMode ?? "auto",
  };
}

/** 执行单个 Mock 背景图采集、拖图直达或 AI 生图请求并返回权威快照结果。 */
function executeMockBackdropPick(
  snapshot: StateSnapshot,
  params: WidgetPickBackdropAssetParams,
  pickIndex: number,
  onSnapshotChanged: (next: StateSnapshot) => void,
): WidgetPickBackdropAssetResult {
  const target = requireActiveWidget(snapshot, params.widgetId);
  if (!isWidgetPickBackdropAssetParams(params)) {
    throw new BridgeRpcError("INVALID_PARAMS", BRIDGE_ERROR_MESSAGES.INVALID_APPEARANCE);
  }
  assertInlineBackdropPayload(params);
  const blurRadiusPx = normalizeBlurRadius(params.blurRadiusPx);
  const hintText = params.mode === "inline_data" ? params.fileName : params.prompt;
  const chosen = selectMockBackdropAsset(params.mode, hintText, pickIndex);
  const nextAppearance = buildPickedBackdropAppearance(target, params, chosen, blurRadiusPx);
  const now = Date.now();
  applyAppearanceToWidget(target, nextAppearance, now);
  snapshot.generatedAt = now;
  const clonedSnapshot = structuredClone(snapshot);
  onSnapshotChanged(clonedSnapshot);
  return {
    cancelled: false,
    assetRef: chosen.assetRef,
    dominantColor: chosen.dominantColor,
    avgLuminance: chosen.avgLuminance,
    p90Luminance: chosen.p90Luminance,
    widget: structuredClone(target),
    snapshot: clonedSnapshot,
  };
}

/** 创建维护 Mock 默认外观与背景资产采集计数器的外观控制器。 */
export function createMockAppearanceController(
  snapshot: StateSnapshot,
  onSnapshotChanged: (next: StateSnapshot) => void,
): MockAppearanceController {
  let defaultAppearance: WidgetAppearance | null = null;
  let pickSequence = 0;

  const updateAppearance = (params: WidgetUpdateAppearanceParams): WidgetUpdateAppearanceResult => {
    const target = requireActiveWidget(snapshot, params.widgetId);
    if (params.appearance !== null && !isWidgetAppearance(params.appearance)) {
      throw new BridgeRpcError("INVALID_PARAMS", BRIDGE_ERROR_MESSAGES.INVALID_APPEARANCE);
    }
    const now = Date.now();
    if (params.applyToAll === true) {
      for (const item of snapshot.widgets) {
        applyAppearanceToWidget(item, params.appearance, now);
      }
    } else {
      applyAppearanceToWidget(target, params.appearance, now);
    }
    if (params.setAsDefault === true) {
      defaultAppearance = params.appearance === null ? null : structuredClone(params.appearance);
    }
    snapshot.generatedAt = now;
    const clonedSnapshot = structuredClone(snapshot);
    onSnapshotChanged(clonedSnapshot);
    return { widget: structuredClone(target), snapshot: clonedSnapshot };
  };

  const pickBackdropAsset = (
    params: WidgetPickBackdropAssetParams,
  ): WidgetPickBackdropAssetResult => {
    const index = pickSequence;
    pickSequence += 1;
    return executeMockBackdropPick(snapshot, params, index, onSnapshotChanged);
  };

  return {
    getDefaultAppearance: () =>
      defaultAppearance === null ? null : structuredClone(defaultAppearance),
    updateAppearance,
    pickBackdropAsset,
  };
}
