// 实现实时上下文简报小组件子类，呈现来源胶囊、渐变流光竖条与直达编辑器的 2 列 Bento 主线芯片。
import type {
  ContextWorkstreamItem,
  ProjectSignalItem,
  SafeAction,
  SignalsMap,
  SizeHint,
  WidgetInstance,
} from "@bridge/types";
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

  /** 向右键菜单注入目标工作流主线的编辑器与 Finder 打开动作及末尾刷新摘要项。 */
  override getExtraMenuItems(context: WidgetActionContext): WidgetMenuItem[] {
    const stream = resolveTargetWorkstream(
      context.signals["context.brief"].workstreams,
      context.targetItemId,
    );
    const targetItems =
      stream === undefined
        ? []
        : buildWorkstreamMenuItems(
            resolveWorkstreamTarget(stream, context.signals),
            context.invokeAction,
          );
    return [
      ...targetItems,
      {
        id: SCHEMA_WIDGET_CONSTANTS.MENU_ID_BRIEF_REFRESH,
        label: SCHEMA_WIDGET_CONSTANTS.MENU_REFRESH_BRIEF,
        icon: "refresh",
        onSelect: () => {
          void context.refreshSignals();
        },
      },
    ];
  }

  /** 双击简报空白区时优先在编辑器打开首条工作流关联项目，否则回退定位关联文件。 */
  override handlePrimaryDoubleClick(context: WidgetActionContext): void {
    const firstStream = context.signals["context.brief"].workstreams[0];
    if (firstStream === undefined) {
      return;
    }
    const action = buildWorkstreamPrimaryAction(
      resolveWorkstreamTarget(firstStream, context.signals),
    );
    if (action !== null) {
      void context.invokeAction(action);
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
                index={index}
                item={stream}
                dotClassName={resolveWorkstreamDotClass(index)}
                primaryAction={buildWorkstreamPrimaryAction(
                  resolveWorkstreamTarget(stream, context.signals),
                )}
                isLarge={isLarge}
                isEditing={context.isEditing}
                onSelectAction={(action) => {
                  void context.invokeAction(action);
                }}
              />
            ))}
          </div>
        ) : null}
      </div>
    );
  }
}

/** 工作流主线解析后的本地项目与文件路径目标结构。 */
interface WorkstreamTarget {
  project: ProjectSignalItem | null;
  filePath: string | null;
}

/** 根据主线索引解析对应的星云紫系发光圆点样式类名。 */
function resolveWorkstreamDotClass(index: number): string {
  const clamped = index % WORKSTREAM_DOT_CLASSES.length;
  return WORKSTREAM_DOT_CLASSES[clamped] ?? WORKSTREAM_DOT_CLASSES[0];
}

/** 依据右键命中的工作流索引标识解析目标主线，未命中时回退至首条工作流。 */
function resolveTargetWorkstream(
  workstreams: readonly ContextWorkstreamItem[],
  targetItemId?: string,
): ContextWorkstreamItem | undefined {
  if (
    targetItemId !== undefined &&
    SCHEMA_WIDGET_CONSTANTS.WORKSTREAM_INDEX_PATTERN.test(targetItemId)
  ) {
    const matched = workstreams[Number(targetItemId)];
    if (matched !== undefined) {
      return matched;
    }
  }
  return workstreams[0];
}

/** 解析工作流主线条目关联的活跃项目与备选本地文件路径。 */
function resolveWorkstreamTarget(
  item: ContextWorkstreamItem,
  signals: SignalsMap,
): WorkstreamTarget {
  const project =
    item.projectId === null
      ? null
      : (signals["projects.recent"].items.find((proj) => proj.id === item.projectId) ?? null);
  return { project, filePath: item.filePath };
}

/** 构造在代码编辑器中打开关联项目的安全动作载荷。 */
function buildProjectEditorAction(project: ProjectSignalItem): SafeAction {
  return {
    type: "open_project_editor",
    projectPath: project.rootPath,
    ...(project.preferredIde === null ? {} : { editorId: project.preferredIde }),
  };
}

/** 根据解析后的工作流目标构造首选原生安全动作，优先编辑器其次 Finder。 */
function buildWorkstreamPrimaryAction(target: WorkstreamTarget): SafeAction | null {
  if (target.project !== null) {
    return buildProjectEditorAction(target.project);
  }
  if (target.filePath !== null) {
    return { type: "reveal_in_finder", filePath: target.filePath };
  }
  return null;
}

/** 根据解析后的工作流目标构造右键菜单编辑器与 Finder 打开项列表。 */
function buildWorkstreamMenuItems(
  target: WorkstreamTarget,
  invokeAction: WidgetActionContext["invokeAction"],
): WidgetMenuItem[] {
  if (target.project !== null) {
    const matchedProject = target.project;
    return [
      {
        id: SCHEMA_WIDGET_CONSTANTS.MENU_ID_BRIEF_OPEN_EDITOR,
        label: SCHEMA_WIDGET_CONSTANTS.MENU_OPEN_EDITOR,
        icon: "editor",
        onSelect: () => {
          void invokeAction(buildProjectEditorAction(matchedProject));
        },
      },
      {
        id: SCHEMA_WIDGET_CONSTANTS.MENU_ID_BRIEF_OPEN_FINDER,
        label: SCHEMA_WIDGET_CONSTANTS.MENU_OPEN_FINDER,
        icon: "finder",
        onSelect: () => {
          void invokeAction({ type: "reveal_in_finder", filePath: matchedProject.rootPath });
        },
      },
    ];
  }
  if (target.filePath !== null) {
    const targetFilePath = target.filePath;
    return [
      {
        id: SCHEMA_WIDGET_CONSTANTS.MENU_ID_BRIEF_OPEN_FINDER,
        label: SCHEMA_WIDGET_CONSTANTS.MENU_OPEN_FINDER,
        icon: "finder",
        onSelect: () => {
          void invokeAction({ type: "reveal_in_finder", filePath: targetFilePath });
        },
      },
    ];
  }
  return [];
}

/** 单个工作流主线芯片组件渲染与交互属性定义。 */
interface WorkstreamChipProps {
  index: number;
  item: ContextWorkstreamItem;
  dotClassName: string;
  primaryAction: SafeAction | null;
  isLarge: boolean;
  isEditing: boolean;
  onSelectAction: (action: SafeAction) => void;
}

/** 单个工作流主线芯片主体内容展示属性定义。 */
interface WorkstreamChipBodyProps {
  item: ContextWorkstreamItem;
  dotClassName: string;
  isLarge: boolean;
  hasPrimaryAction: boolean;
}

/** 渲染单枚工作流主线芯片内部的圆点、标题、详情及可执行右箭头。 */
function WorkstreamChipBody({
  item,
  dotClassName,
  isLarge,
  hasPrimaryAction,
}: WorkstreamChipBodyProps) {
  return (
    <>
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
      {hasPrimaryAction ? (
        <ChevronRightIcon size={10} className="shrink-0 sd-text-secondary opacity-70" />
      ) : null}
    </>
  );
}

/** 渲染单枚可点击直达关联项目编辑器或文件的 Bento 工作流主线微卡芯片。 */
function WorkstreamChip(props: WorkstreamChipProps) {
  const { index, item, dotClassName, primaryAction, isLarge, isEditing, onSelectAction } = props;
  const isActionDisabled = primaryAction === null && !isEditing;
  const chipClass = isLarge
    ? "sd-brief-chip sd-brief-chip--large sd-focus-ring"
    : "sd-brief-chip sd-focus-ring";

  return (
    <button
      type="button"
      data-menu-item-id={String(index)}
      data-disabled={String(isActionDisabled)}
      aria-disabled={isActionDisabled}
      className={chipClass}
      title={item.detail}
      onClick={(event) => {
        event.stopPropagation();
        if (isEditing || primaryAction === null) {
          return;
        }
        onSelectAction(primaryAction);
      }}
      onDoubleClick={(event) => event.stopPropagation()}
    >
      <WorkstreamChipBody
        item={item}
        dotClassName={dotClassName}
        isLarge={isLarge}
        hasPrimaryAction={primaryAction !== null}
      />
    </button>
  );
}
