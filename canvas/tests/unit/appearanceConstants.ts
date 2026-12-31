// 定义组件外观契约校验器单元测试使用的统一正负例与边界数值常量。
import type { WidgetAppearance } from "@bridge/types";

/** 外观与背景图 RPC 入站校验器单元测试常量集合。 */
export const APPEARANCE_VALIDATOR_TEST_CONSTANTS = {
  EXPECTED_PRESET_COUNT: 7, // ADR-0011 约定的组件视觉预设枚举总数
  SAMPLE_ASSET_REF: "a1b2c3d4e5f60708_b22.webp", // 合法预模糊背景图受控资产文件名样例
  SAMPLE_DOMINANT_HEX: "#1D3557", // 合法 6 位主色十六进制色值样例
  SAMPLE_ACCENT_HEX: "#0A84FF", // 合法 6 位强调色覆盖十六进制色值样例
  SAMPLE_SOLID_HEX: "#141A26", // 合法 6 位实色背景十六进制色值样例
  SAMPLE_MESH_COLORS: ["#1D4ED8", "#7C3AED", "#06B6D4"] as const, // 合法三色极光网格色团样例
  SAMPLE_PROMPT: "Soft sapphire twilight haze", // 合法 AI 氛围图提示词样例
  VALID_BLUR_PX: 22, // 合法默认背景模糊半径像素
  VALID_OPACITY: 0.68, // 合法默认背景图不透明度
  VALID_SCRIM_FLOOR: 0.25, // 合法护盾最小不透明度下限
  VALID_VIGNETTE: 0.65, // 合法默认方向渐晕强度
  VALID_AVG_LUMINANCE: 0.24, // 合法平均相对亮度光学元数据
  VALID_P90_LUMINANCE: 0.44, // 合法九十分位高光相对亮度光学元数据
  VALID_SURFACE_OPACITY: 1.1, // 合法表面不透明度乘子
  VALID_MESH_ANGLE_DEG: 135, // 合法极光网格渐变角度
  VALID_MESH_INTENSITY: 0.72, // 合法极光网格强度系数
  INVALID_SCRIM_FLOOR_LOW: 0.19, // 低于 0.20 下界的非法护盾下限负例
  INVALID_SCRIM_FLOOR_HIGH: 0.86, // 高于 0.85 上界的非法护盾下限负例
  INVALID_BLUR_OVER_MAX: 41, // 高于 40px 上界的非法模糊半径负例
  INVALID_BLUR_NEGATIVE: -1, // 低于 0px 下界的非法模糊半径负例
  INVALID_OPACITY_LOW: 0.24, // 低于 0.25 下界的非法不透明度负例
  INVALID_OPACITY_HIGH: 1.05, // 高于 1.0 上界的非法不透明度负例
  INVALID_SURFACE_LOW: 0.55, // 低于 0.6 下界的非法表面不透明度负例
  INVALID_SURFACE_HIGH: 1.45, // 高于 1.4 上界的非法表面不透明度负例
  INVALID_FOCAL_OVER: 101, // 超出 100 上界的非法焦点坐标负例
  INVALID_HEX: "#12345", // 不足 6 位的非法十六进制色值负例
  INVALID_PRESET: "rainbow_glass", // 未在白名单内的非法视觉预设枚举负例
  INVALID_MESH_TOO_FEW: ["#1D4ED8"] as const, // 少于 2 色的非法极光色团负例
  INVALID_MESH_TOO_MANY: ["#1D4ED8", "#7C3AED", "#06B6D4", "#F59E0B"] as const, // 超过 3 色的非法极光色团负例
  OVERLONG_PROMPT_LEN: 401, // 超出 400 字符上限的非法提示词长度
  OVERLONG_ASSET_REF_LEN: 257, // 超出 256 字符上限的非法资产引用长度
} as const;

/** 构造包含完整光学元数据与细粒度装饰开关的合法朦胧氛围图外观对象。 */
export function makeValidFrostedAppearance(): WidgetAppearance {
  const C = APPEARANCE_VALIDATOR_TEST_CONSTANTS;
  return {
    preset: "frosted_photo",
    backdrop: {
      kind: "image",
      image: {
        source: "ai_generated",
        assetRef: C.SAMPLE_ASSET_REF,
        focalPoint: { x: 50, y: 50 },
        blurRadiusPx: C.VALID_BLUR_PX,
        opacity: C.VALID_OPACITY,
        scrimStrength: "auto",
        scrimOpacityFloor: C.VALID_SCRIM_FLOOR,
        vignette: C.VALID_VIGNETTE,
        dominantColor: C.SAMPLE_DOMINANT_HEX,
        avgLuminance: C.VALID_AVG_LUMINANCE,
        p90Luminance: C.VALID_P90_LUMINANCE,
        prompt: C.SAMPLE_PROMPT,
      },
    },
    inkMode: "auto",
    accentOverride: C.SAMPLE_ACCENT_HEX,
    surfaceOpacity: C.VALID_SURFACE_OPACITY,
    borderStyle: "specular",
    cornerStyle: "default",
    density: "comfortable",
    decorations: {
      showEyebrow: true,
      topAccentBar: false,
      grainOverlay: true,
      cursorSpecular: true,
    },
  };
}
