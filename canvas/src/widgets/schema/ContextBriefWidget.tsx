// 实现实时上下文简报小组件子类，呈现来源胶囊、渐变流光竖条与常驻 2 列 Bento 主线芯片。
import type { ContextWorkstreamItem, SignalsMap, SizeHint, WidgetInstance } from "@bridge/types";
import { ChevronRightIcon, SparklesIcon } from "@design-system/Icons";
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

/** 渲染星云紫柔染的实时上下文简报并支持来源胶囊、流光竖条与 Bento 主线微卡交互。 */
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

  /** 返回上下文简报顶标右侧规则摘要或 AI 聚焦来源微光胶囊。 */
  override renderEyebrowTrailing(context: WidgetRenderContext): ReactNode {
    const isRule = context.signals["context.brief"].sourceMode === "rule";
    const pillClass = isRule
      ? "sd-eyebrow-pill sd-eyebrow-pill--brief-rule"
      : "sd-eyebrow-pill sd-eyebrow-pill--brief-ai";
    const label = isRule
      ? SCHEMA_WIDGET_CONSTANTS.BRIEF_SOURCE_RULE
      : SCHEMA_WIDGET_CONSTANTS.BRIEF_SOURCE_AI;

    return <span className={pillClass}>{label}</span>;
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

  /** 渲染左侧渐变流光竖条正文与全尺寸常驻 2 列 Bento 工作流主线微卡芯片。 */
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
    const chipLimit = isLarge
      ? Math.min(
          context.widget.spec.config.maxWorkstreams,
          SCHEMA_WIDGET_CONSTANTS.LARGE_BRIEF_MAX_CHIPS,
        )
      : Math.min(
          context.widget.spec.config.maxWorkstreams,
          SCHEMA_WIDGET_CONSTANTS.COMPACT_BRIEF_MAX_CHIPS,
        );
    const visibleWorkstreams = brief.workstreams.slice(0, chipLimit);
    const chipsGridClass =
      visibleWorkstreams.length === 1 ? "sd-brief-chips sd-brief-chips--single" : "sd-brief-chips";

    return (
      <div className="flex h-full min-h-0 flex-col justify-between gap-2">
        <div className="sd-brief-lead min-h-0">
          <span className="sd-brief-bar" aria-hidden="true" />
          <p
            className={`${isLarge ? "sd-clamp-3" : "sd-clamp-2"} m-0 min-w-0 flex-1 text-[12.5px] leading-[18px] sd-text-primary`}
          >
            {brief.summary}
          </p>
        </div>
        {visibleWorkstreams.length > 0 ? (
          <div className={chipsGridClass}>
            {visibleWorkstreams.map((stream, index) => (
              <WorkstreamChip
                key={stream.title}
                item={stream}
                dotClassName={resolveWorkstreamDotClass(index)}
                targetPath={resolveWorkstreamPath(stream, context.signals)}
                isLarge={isLarge}
                isEditing={context.isEditing}
                onRevealPath={(filePath) => {
                  void context.invokeAction({ type: "reveal_in_finder", filePath });
                }}
              />
            ))}
          </div>
        ) : null}
      </div>
    );
  }
}

/** 根据主线索引解析对应的星云紫系发光圆点样式类名。 */
function resolveWorkstreamDotClass(index: number): string {
  const clamped = index % WORKSTREAM_DOT_CLASSES.length;
  return WORKSTREAM_DOT_CLASSES[clamped] ?? WORKSTREAM_DOT_CLASSES[0];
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

/** 渲染单枚可点击直达关联项目或文件的 Bento 工作流主线微卡芯片。 */
function WorkstreamChip({
  item,
  dotClassName,
  targetPath,
  isLarge,
  isEditing,
  onRevealPath,
}: {
  item: ContextWorkstreamItem;
  dotClassName: string;
  targetPath: string | null;
  isLarge: boolean;
  isEditing: boolean;
  onRevealPath: (filePath: string) => void;
}) {
  const chipClass = isLarge
    ? "sd-brief-chip sd-brief-chip--large sd-focus-ring"
    : "sd-brief-chip sd-focus-ring";

  return (
    <button
      type="button"
      className={chipClass}
      title={item.detail}
      disabled={targetPath === null && !isEditing}
      onClick={(event) => {
        if (isEditing || targetPath === null) {
          return;
        }
        event.stopPropagation();
        onRevealPath(targetPath);
      }}
      onDoubleClick={(event) => event.stopPropagation()}
    >
      <div className="flex min-w-0 flex-1 items-center gap-1.5">
        <span className={dotClassName} aria-hidden="true" />
        <div className="min-w-0 flex-1">
          <div className="sd-truncate text-[11.5px] leading-[15px] font-medium sd-text-primary">
            {item.title}
          </div>
          {isLarge ? (
            <div className="sd-truncate text-[10.5px] leading-[14px] sd-text-secondary">
              {item.detail}
            </div>
          ) : null}
        </div>
      </div>
      {targetPath !== null ? (
        <ChevronRightIcon size={10} className="shrink-0 sd-text-secondary opacity-70" />
      ) : null}
    </button>
  );
}
