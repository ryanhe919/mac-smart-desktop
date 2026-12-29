// 实现实时上下文简报小组件子类，呈现星云紫柔染、彩色火花图标、主线圆点与关联目录跳转。
import type { ContextWorkstreamItem, SignalsMap, SizeHint, WidgetInstance } from "@bridge/types";
import { SparklesIcon } from "@design-system/Icons";
import {
  BaseWidgetTemplate,
  type WidgetActionContext,
  type WidgetMenuItem,
  type WidgetRenderContext,
} from "@widgets/core/BaseWidgetTemplate";
import type { ReactNode } from "react";
import { WidgetEmptyState } from "./WidgetEmptyState";
import {
  CONTEXT_BRIEF_SUPPORTED_SIZES,
  SCHEMA_WIDGET_CONSTANTS,
  WIDGET_TINT_PALETTE,
  WORKSTREAM_DOT_CLASSES,
} from "./constants";

/** 渲染星云紫柔染的实时上下文简报并支持右键刷新及双击打开关联项目目录。 */
export class ContextBriefWidget extends BaseWidgetTemplate {
  readonly templateId = "context_brief" as const;
  override readonly defaultSizeHint: SizeHint = "M";
  override readonly supportedSizes: readonly SizeHint[] = CONTEXT_BRIEF_SUPPORTED_SIZES;

  /** 返回上下文简报 Nebula Indigo 液态玻璃微染色。 */
  override getGlassTintHex(): string {
    return WIDGET_TINT_PALETTE.CONTEXT_BRIEF;
  }

  /** 返回上下文简报 Nebula Indigo 强调主色。 */
  override getAccentHex(): string {
    return WIDGET_TINT_PALETTE.CONTEXT_BRIEF;
  }

  /** 返回上下文简报极轻 11px 语义微标文案。 */
  override getEyebrowLabel(_widget: WidgetInstance): string {
    return SCHEMA_WIDGET_CONSTANTS.EYEBROW_BRIEF;
  }

  /** 返回上下文简报语义微标左侧星云紫微光星芒图标。 */
  override renderEyebrowIcon(): ReactNode {
    return <SparklesIcon size={12} className="sd-eyebrow-icon-brief shrink-0" />;
  }

  /** 向右键菜单注入刷新摘要及打开关联项目目录动作。 */
  override getExtraMenuItems(context: WidgetActionContext): WidgetMenuItem[] {
    const items: WidgetMenuItem[] = [
      {
        id: "context-brief-refresh",
        label: SCHEMA_WIDGET_CONSTANTS.MENU_REFRESH_BRIEF,
        icon: "refresh",
        onSelect: () => {
          void context.refreshSignals();
        },
      },
    ];
    const firstStream = context.signals["context.brief"].workstreams[0];
    const targetPath =
      firstStream === undefined ? null : resolveWorkstreamPath(firstStream, context.signals);
    if (targetPath !== null) {
      items.unshift({
        id: "context-brief-open-finder",
        label: SCHEMA_WIDGET_CONSTANTS.MENU_OPEN_FINDER,
        icon: "finder",
        onSelect: () => {
          void context.invokeAction({ type: "reveal_in_finder", filePath: targetPath });
        },
      });
    }
    return items;
  }

  /** 双击简报空白区时打开首条工作流主线关联的项目目录。 */
  override handlePrimaryDoubleClick(context: WidgetActionContext): void {
    const firstStream = context.signals["context.brief"].workstreams[0];
    const targetPath =
      firstStream === undefined ? null : resolveWorkstreamPath(firstStream, context.signals);
    if (targetPath !== null) {
      void context.invokeAction({ type: "reveal_in_finder", filePath: targetPath });
    }
  }

  /** 渲染直接铺设在液态玻璃上的精炼上下文摘要与星云紫主线圆点。 */
  renderBody(context: WidgetRenderContext): ReactNode {
    if (
      context.widget.renderMode !== "schema" ||
      context.widget.spec.template !== this.templateId
    ) {
      return null;
    }
    const brief = context.signals["context.brief"];
    if (brief.summary.trim().length === 0 && brief.workstreams.length === 0) {
      return (
        <WidgetEmptyState
          icon={<SparklesIcon size={18} className="sd-eyebrow-icon-brief opacity-65" />}
          title={SCHEMA_WIDGET_CONSTANTS.EMPTY_BRIEF_TEXT}
          hint={SCHEMA_WIDGET_CONSTANTS.EMPTY_BRIEF_HINT}
        />
      );
    }
    const isLarge = context.widget.grid.h >= SCHEMA_WIDGET_CONSTANTS.LARGE_GRID_HEIGHT_THRESHOLD;
    const visibleWorkstreams = brief.workstreams.slice(
      0,
      context.widget.spec.config.maxWorkstreams,
    );

    return (
      <div className="flex h-full min-h-0 flex-col justify-between gap-2">
        <div className="sd-widget-scroll flex min-h-0 flex-1 flex-col gap-1.5 overflow-y-auto overflow-x-hidden">
          <p
            className={`${isLarge ? "sd-clamp-4" : "sd-clamp-3"} m-0 text-[13px] leading-[19px] sd-text-primary`}
          >
            {brief.summary}
          </p>
          {isLarge && visibleWorkstreams.length > 0 ? (
            <ul className="m-0 flex list-none flex-col gap-0.5 p-0">
              {visibleWorkstreams.map((stream, index) => (
                <WorkstreamRow
                  key={stream.title}
                  item={stream}
                  dotClassName={resolveWorkstreamDotClass(index)}
                  targetPath={resolveWorkstreamPath(stream, context.signals)}
                  isEditing={context.isEditing}
                  onRevealPath={(filePath) => {
                    void context.invokeAction({ type: "reveal_in_finder", filePath });
                  }}
                />
              ))}
            </ul>
          ) : null}
        </div>
        <WorkstreamFooter workstreams={visibleWorkstreams} totalCount={brief.workstreams.length} />
      </div>
    );
  }
}

/** 根据主线索引解析对应的星云紫系圆点样式类名。 */
function resolveWorkstreamDotClass(index: number): string {
  const clamped = Math.min(index, WORKSTREAM_DOT_CLASSES.length - 1);
  return WORKSTREAM_DOT_CLASSES[clamped] ?? WORKSTREAM_DOT_CLASSES[0];
}

/** 渲染卡片底部星云紫系主线圆点、当前主线提示与等宽主线计数。 */
function WorkstreamFooter({
  workstreams,
  totalCount,
}: {
  workstreams: readonly ContextWorkstreamItem[];
  totalCount: number;
}) {
  const leadStream = workstreams[0];
  return (
    <div className="flex shrink-0 items-center justify-between gap-2 text-[11px] leading-[14px] sd-text-secondary">
      <div className="flex min-w-0 items-center gap-1.5">
        <div className="flex shrink-0 items-center gap-1" aria-hidden="true">
          {workstreams.map((stream, index) => (
            <span key={stream.title} className={resolveWorkstreamDotClass(index)} />
          ))}
        </div>
        {leadStream !== undefined ? <span className="sd-truncate">{leadStream.title}</span> : null}
      </div>
      <span className="sd-mono-tabular shrink-0">
        {totalCount} {SCHEMA_WIDGET_CONSTANTS.WORKSTREAM_UNIT}
      </span>
    </div>
  );
}

/** 解析工作流主线条目关联的本地项目目录或文件路径。 */
function resolveWorkstreamPath(item: ContextWorkstreamItem, signals: SignalsMap): string | null {
  if (item.projectId !== null) {
    const matched = signals["projects.recent"].items.find((proj) => proj.id === item.projectId);
    if (matched !== undefined) {
      return matched.rootPath;
    }
  }
  return item.filePath;
}

/** 渲染单条带星云紫圆点且可双击直达关联项目目录的上下文工作流主线行项。 */
function WorkstreamRow({
  item,
  dotClassName,
  targetPath,
  isEditing,
  onRevealPath,
}: {
  item: ContextWorkstreamItem;
  dotClassName: string;
  targetPath: string | null;
  isEditing: boolean;
  onRevealPath: (filePath: string) => void;
}) {
  return (
    <li
      className="sd-widget-row"
      onDoubleClick={(event) => {
        if (isEditing || targetPath === null) {
          return;
        }
        event.stopPropagation();
        onRevealPath(targetPath);
      }}
    >
      <div className="flex min-w-0 flex-1 items-center gap-2">
        <span className={dotClassName} aria-hidden="true" />
        <div className="min-w-0 flex-1">
          <div className="sd-truncate text-[12px] leading-[16px] font-medium sd-text-primary">
            {item.title}
          </div>
          <div className="sd-truncate text-[11px] leading-[14px] sd-text-secondary">
            {item.detail}
          </div>
        </div>
      </div>
    </li>
  );
}
