// 实现活跃项目舱小组件模板子类，支持无框透明行、悬浮快捷按钮与双击直开 Finder。
import type { ProjectSignalItem, SizeHint, WidgetInstance } from "@bridge/types";
import { GlassPill } from "@design-system/GlassPill";
import { FinderIcon, FolderCodeIcon, TerminalIcon } from "@design-system/Icons";
import {
  BaseWidgetTemplate,
  type WidgetActionContext,
  type WidgetMenuItem,
  type WidgetRenderContext,
} from "@widgets/core/BaseWidgetTemplate";
import type { ReactNode } from "react";
import { SCHEMA_WIDGET_CONSTANTS } from "./constants";

/** 渲染单条活跃项目无边框行项、Git 微状态徽章与悬浮 Finder/iTerm2 微按钮。 */
function ProjectPodRow({
  project,
  showGitDiff,
  isEditing,
  onOpenFinder,
  onOpenITerm,
}: {
  project: ProjectSignalItem;
  showGitDiff: boolean;
  isEditing: boolean;
  onOpenFinder: (rootPath: string) => void;
  onOpenITerm: (rootPath: string) => void;
}) {
  const hasBadges = showGitDiff && (project.dirtyCount > 0 || project.aheadCount > 0);
  return (
    <li
      data-project-id={project.id}
      className="sd-widget-row"
      onDoubleClick={(event) => {
        if (isEditing) {
          return;
        }
        event.stopPropagation();
        onOpenFinder(project.rootPath);
      }}
    >
      <div className="flex min-w-0 flex-1 items-center gap-2">
        <FolderCodeIcon size={14} className="shrink-0 sd-text-secondary" />
        <div className="min-w-0 flex-1">
          <div className="sd-truncate text-[13px] leading-[18px] font-medium sd-text-primary">
            {project.name}
          </div>
          <div className="sd-truncate sd-mono-tabular text-[11px] leading-[14px] sd-text-secondary">
            {project.gitBranch ?? SCHEMA_WIDGET_CONSTANTS.NO_BRANCH_FALLBACK}
          </div>
        </div>
      </div>
      {hasBadges ? (
        <div className="sd-widget-row-meta">
          {project.dirtyCount > 0 ? (
            <GlassPill size="sm" tone="warning" className="sd-mono-tabular">
              +{project.dirtyCount}
            </GlassPill>
          ) : null}
          {project.aheadCount > 0 ? (
            <GlassPill size="sm" tone="accent" className="sd-mono-tabular">
              ↑{project.aheadCount}
            </GlassPill>
          ) : null}
        </div>
      ) : null}
      <div className="sd-widget-row-actions">
        <button
          type="button"
          className="sd-row-action-btn sd-focus-ring"
          aria-label={`${SCHEMA_WIDGET_CONSTANTS.ACTION_FINDER_ARIA} ${project.name}`}
          onClick={(event) => {
            event.stopPropagation();
            onOpenFinder(project.rootPath);
          }}
        >
          <FinderIcon size={12} />
          <span>{SCHEMA_WIDGET_CONSTANTS.ACTION_FINDER_LABEL}</span>
        </button>
        <button
          type="button"
          className="sd-row-action-btn sd-focus-ring"
          aria-label={`${SCHEMA_WIDGET_CONSTANTS.ACTION_ITERM_LABEL} ${project.name}`}
          onClick={(event) => {
            event.stopPropagation();
            onOpenITerm(project.rootPath);
          }}
        >
          <TerminalIcon size={12} />
          <span>{SCHEMA_WIDGET_CONSTANTS.ACTION_ITERM_LABEL}</span>
        </button>
      </div>
    </li>
  );
}

/** 渲染活跃项目舱无外框透明列表并响应双击进 Finder 与快捷按钮动作。 */
export class ProjectPodsWidget extends BaseWidgetTemplate {
  readonly templateId = "project_pods" as const;
  override readonly defaultSizeHint: SizeHint = "L";

  /** 返回活跃项目舱极轻 11px 语义微标文案。 */
  override getEyebrowLabel(_widget: WidgetInstance): string {
    return SCHEMA_WIDGET_CONSTANTS.EYEBROW_PROJECTS;
  }

  /** 返回活跃项目舱语义微标左侧代码文件夹图标。 */
  override renderEyebrowIcon(): ReactNode {
    return <FolderCodeIcon size={12} className="shrink-0 sd-text-secondary" />;
  }

  /** 向右键上下文菜单首项注入在 Finder 中打开主项目目录动作。 */
  override getExtraMenuItems(context: WidgetActionContext): WidgetMenuItem[] {
    const primary = context.signals["projects.recent"].items[0];
    if (primary === undefined) {
      return [];
    }
    return [
      {
        id: "project-open-finder",
        label: SCHEMA_WIDGET_CONSTANTS.MENU_OPEN_FINDER,
        icon: "finder",
        onSelect: () => {
          void context.invokeAction({ type: "reveal_in_finder", filePath: primary.rootPath });
        },
      },
    ];
  }

  /** 双击项目舱空白区时直接打开当前主活跃项目目录。 */
  override handlePrimaryDoubleClick(context: WidgetActionContext): void {
    const primary = context.signals["projects.recent"].items[0];
    if (primary !== undefined) {
      void context.invokeAction({ type: "reveal_in_finder", filePath: primary.rootPath });
    }
  }

  /** 渲染直接铺设在液态玻璃上的极简活跃项目列表。 */
  renderBody(context: WidgetRenderContext): ReactNode {
    if (
      context.widget.renderMode !== "schema" ||
      context.widget.spec.template !== this.templateId
    ) {
      return null;
    }
    const { maxItems, showGitDiff } = context.widget.spec.config;
    const projects = context.signals["projects.recent"].items.slice(0, maxItems);
    if (projects.length === 0) {
      return (
        <p className="m-0 text-[12px] leading-[16px] sd-text-secondary">
          {SCHEMA_WIDGET_CONSTANTS.EMPTY_PROJECTS_TEXT}
        </p>
      );
    }
    return (
      <ul className="m-0 flex list-none flex-col gap-0.5 p-0">
        {projects.map((project) => (
          <ProjectPodRow
            key={project.id}
            project={project}
            showGitDiff={showGitDiff}
            isEditing={context.isEditing}
            onOpenFinder={(rootPath) => {
              void context.invokeAction({ type: "reveal_in_finder", filePath: rootPath });
            }}
            onOpenITerm={(rootPath) => {
              void context.invokeAction({ type: "open_in_iterm2", directoryPath: rootPath });
            }}
          />
        ))}
      </ul>
    );
  }
}
