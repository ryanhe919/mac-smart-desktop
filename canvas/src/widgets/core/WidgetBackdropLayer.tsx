// 渲染外层小组件五层光学合成栈的背景图双槽淡变、极光网、主色护盾、胶片噪点与顶部饰条。
import { WIDGET_APPEARANCE_CONSTANTS } from "@design-system/constants";
import type { ResolvedWidgetAppearance } from "@design-system/widgetAppearance";
import { type CSSProperties, useEffect, useRef, useState } from "react";
import { WIDGET_CORE_CONSTANTS } from "./constants";

/** 卡片背景图叠加透明度自定义变量的样式类型。 */
type BackdropImgStyle = CSSProperties & {
  "--sd-backdrop-img-opacity"?: string;
};

/** 卡片背景光学合成层组件属性定义。 */
export interface WidgetBackdropLayerProps {
  readonly resolved: ResolvedWidgetAppearance;
  readonly isBlurPreviewing: boolean;
  readonly reducedMotion: boolean;
  readonly reducedTransparency: boolean;
}

/** 维护动态背景图或封面切换时的双槽交叉淡入淡出前帧状态 Hook。 */
function useBackdropCrossfade(
  imageUrl: string | null,
  reducedMotion: boolean,
): { prevUrl: string | null; isTransitioning: boolean } {
  const activeUrlRef = useRef<string | null>(imageUrl);
  const [prevUrl, setPrevUrl] = useState<string | null>(null);

  useEffect(() => {
    const previous = activeUrlRef.current;
    activeUrlRef.current = imageUrl;
    if (reducedMotion || previous === null || imageUrl === null || previous === imageUrl) {
      setPrevUrl(null);
      return undefined;
    }
    setPrevUrl(previous);
    const timer = window.setTimeout(() => {
      setPrevUrl(null);
    }, WIDGET_CORE_CONSTANTS.BACKDROP_CROSSFADE_MS);
    return () => window.clearTimeout(timer);
  }, [imageUrl, reducedMotion]);

  return { prevUrl, isTransitioning: prevUrl !== null };
}

/** 计算背景图片元素的定位、透明度及滑块瞬态预览单元素滤镜样式。 */
function buildBackdropImgStyle(
  resolved: ResolvedWidgetAppearance,
  isBlurPreviewing: boolean,
): BackdropImgStyle {
  const base: BackdropImgStyle = {
    objectPosition: resolved.imageObjectPosition,
    opacity: resolved.imageOpacity,
    "--sd-backdrop-img-opacity": String(resolved.imageOpacity),
  };
  if (isBlurPreviewing) {
    base.filter = `blur(${resolved.imageBlurRadiusPx}px)`;
    base.transform = `scale(${WIDGET_APPEARANCE_CONSTANTS.BLUR_PREVIEW_SCALE})`;
  }
  return base;
}

/** 渲染背景图双槽淡入淡出图片层与对比度安全保护遮罩层。 */
function BackdropImageStack({
  imageUrl,
  prevUrl,
  isTransitioning,
  imgStyle,
}: {
  imageUrl: string | null;
  prevUrl: string | null;
  isTransitioning: boolean;
  imgStyle: BackdropImgStyle;
}) {
  return (
    <>
      {prevUrl !== null ? (
        <img
          src={prevUrl}
          alt=""
          draggable={false}
          className="sd-card-backdrop-img sd-card-backdrop-img--prev"
          style={imgStyle}
        />
      ) : null}
      {imageUrl !== null ? (
        <img
          src={imageUrl}
          alt=""
          draggable={false}
          className={
            isTransitioning
              ? "sd-card-backdrop-img sd-card-backdrop-img--entering"
              : "sd-card-backdrop-img"
          }
          style={imgStyle}
        />
      ) : null}
      <div className="sd-card-scrim" />
    </>
  );
}

/** 渲染遵循零嵌套模糊双轨性能红线的独立外层卡片背景光学合成节点。 */
export function WidgetBackdropLayer({
  resolved,
  isBlurPreviewing,
  reducedMotion,
  reducedTransparency,
}: WidgetBackdropLayerProps) {
  const { prevUrl, isTransitioning } = useBackdropCrossfade(resolved.imageUrl, reducedMotion);
  if (resolved.backdropKind === "none" && !resolved.topAccentBar && !resolved.grainOverlay) {
    return null;
  }
  const imgStyle = buildBackdropImgStyle(resolved, isBlurPreviewing);
  return (
    <div
      className="sd-card-backdrop"
      data-backdrop-kind={resolved.backdropKind}
      data-blur-preview={isBlurPreviewing ? "true" : undefined}
      aria-hidden="true"
    >
      {!reducedTransparency && resolved.backdropKind === "image" ? (
        <BackdropImageStack
          imageUrl={resolved.imageUrl}
          prevUrl={prevUrl}
          isTransitioning={isTransitioning}
          imgStyle={imgStyle}
        />
      ) : null}
      {!reducedTransparency &&
      resolved.backdropKind === "mesh" &&
      resolved.meshBackground !== null ? (
        <div
          className="sd-card-backdrop-mesh"
          style={{ backgroundImage: resolved.meshBackground }}
        />
      ) : null}
      {resolved.backdropKind === "solid" && resolved.solidColor !== null ? (
        <div className="sd-card-backdrop-solid" style={{ backgroundColor: resolved.solidColor }} />
      ) : null}
      {!reducedTransparency && resolved.grainOverlay ? <div className="sd-card-grain" /> : null}
      {resolved.topAccentBar ? <div className="sd-card-top-bar" /> : null}
    </div>
  );
}
