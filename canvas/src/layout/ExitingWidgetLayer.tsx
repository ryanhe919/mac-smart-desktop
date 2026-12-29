// 渲染小组件归档或删除时的无交互玻璃轮廓退出幽灵层。
import type { CSSProperties } from "react";
import { LAYOUT_CONSTANTS } from "./constants";
import type { ExitingWidgetGhost } from "./useExitingWidgets";

/** 支持注入模块微染 CSS 变量的退出幽灵样式扩展类型。 */
type ExitingGhostStyle = CSSProperties & {
  [LAYOUT_CONSTANTS.WIDGET_EXIT_TINT_CSS_VAR]?: string;
};

/** 退出幽灵层组件属性契约。 */
export interface ExitingWidgetLayerProps {
  ghosts: readonly ExitingWidgetGhost[];
}

/** 根据退出幽灵网格坐标与模块微染主色构造网格定位样式对象。 */
function buildExitingGhostStyle(ghost: ExitingWidgetGhost): ExitingGhostStyle {
  const style: ExitingGhostStyle = {
    gridColumn: `${ghost.grid.x + 1} / span ${ghost.grid.w}`,
    gridRow: `${ghost.grid.y + 1} / span ${ghost.grid.h}`,
  };
  if (ghost.tintColor !== null && ghost.tintColor.length > 0) {
    style[LAYOUT_CONSTANTS.WIDGET_EXIT_TINT_CSS_VAR] = ghost.tintColor;
  }
  return style;
}

/** 在主画布网格内渲染全部无交互且零热区污染的组件退出幽灵轮廓。 */
export function ExitingWidgetLayer({ ghosts }: ExitingWidgetLayerProps) {
  if (ghosts.length === 0) {
    return null;
  }
  return (
    <>
      {ghosts.map((ghost) => (
        <div
          key={ghost.id}
          aria-hidden="true"
          data-widget-exiting={LAYOUT_CONSTANTS.WIDGET_EXITING_ATTR_VALUE}
          className="sd-widget-exit-ghost pointer-events-none"
          style={buildExitingGhostStyle(ghost)}
        >
          <span className="sd-widget-exit-title sd-truncate">{ghost.title}</span>
        </div>
      ))}
    </>
  );
}
