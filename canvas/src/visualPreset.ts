// 仅在浏览器 Mock 模式下解析 URL 视觉验收预设参数以提供仿真 macOS 壁纸场景。
import type { BridgeMode } from "@bridge/types";
import {
  CANVAS_CONSTANTS,
  VISUAL_PRESETS,
  type VisualPresetConfig,
  type VisualPresetId,
} from "./constants";

/** 校验字符串是否为已注册的视觉验收预设标识。 */
function isVisualPresetId(value: string): value is VisualPresetId {
  return value in VISUAL_PRESETS;
}

/** 仅在浏览器 Mock 模式下读取当前页面 URL 指定的视觉验收预设配置。 */
export function resolveMockVisualPreset(bridgeMode: BridgeMode): VisualPresetConfig | null {
  if (bridgeMode !== "mock" || typeof window === "undefined") {
    return null;
  }
  const raw = new URLSearchParams(window.location.search).get(
    CANVAS_CONSTANTS.VISUAL_PRESET_QUERY_PARAM,
  );
  if (raw === null || !isVisualPresetId(raw)) {
    return null;
  }
  return VISUAL_PRESETS[raw];
}
