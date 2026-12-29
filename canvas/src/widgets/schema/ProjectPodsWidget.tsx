// 实现活跃项目舱小组件模板子类，支持 Spotlight 英雄内衬卡、状态胶囊与快捷目录打开动作。
import type { ProjectSignalItem, SizeHint, WidgetInstance } from "@bridge/types";
import { FolderCodeIcon } from "@design-system/Icons";
import {
  BaseWidgetTemplate,
  type WidgetActionContext,
  type WidgetMenuItem,
  type WidgetRenderContext,
} from "@widgets/core/BaseWidgetTemplate";
import type { ReactNode } from "react";
import { ProjectPodRow, resolvePrimaryExternalLink } from "./ProjectPodRow";
import { WidgetEmptyState } from "./WidgetEmptyState";
import { SCHEMA_WIDGET_CONSTANTS, WIDGET_TINT_PALETTE } from "./constants";

/** 构造项目舱顶标右侧状态微胶囊文案。 */
function formatProjectsTrailingText(items: readonly ProjectSignalItem[]): string {
  const dirtyCount = items.filter((item) => item.dirtyCount > 0).length;
  const baseText = `${items.length} ${SCHEMA_WIDGET_CONSTANTS.PROJECT_COUNT_UNIT}`;
  if (dirtyCount <= 0) {
    return baseText;
  }
  return `${baseText}${SCHEMA_WIDGET_CONSTANTS.PROJECT_BADGE_SEPARATOR}${dirtyCount} ${SCHEMA_WIDGET_CONSTANTS.PROJECT_DIRTY_UNIT}`;
}

/** 渲染活跃项目舱 Spotlight 英雄内衬卡与紧凑次级行列表并响应快捷打开动作。 */
export class ProjectPodsWidget extends BaseWidgetTemplate {
  readonly templateId = "project_pods" as const;
  override readonly defaultSizeHint: SizeHint = "L";

  /** 返回活跃项目舱 Sapphire Blue 液态玻璃微染色。 */
  override getGlassTintHex(): string {
    return WIDGET_TINT_PALETTE.PROJECT_PODS;
  }

  /** 返回活跃项目舱 Sapphire Blue 强调主色。 */
  override getAccentHex(): string {
    return WIDGET_TINT_PALETTE.PROJECT_PODS;
  }

  /** 返回活跃项目舱极轻 11px 语义微标文案。 */
  override getEyebrowLabel(_widget: WidgetInstance): string {
    return SCHEMA_WIDGET_CONSTANTS.EYEBROW_PROJECTS;
  }

  /** 返回活跃项目舱语义微标左侧蓝色代码文件夹图标。 */
  override renderEyebrowIcon(): ReactNode {
    return <FolderCodeIcon size={12} className="sd-eyebrow-icon-projects shrink-0" />;
  }

  /** 返回活跃项目舱顶标右侧项目总数与未提交改动状态微胶囊。 */
  override renderEyebrowTrailing(context: WidgetRenderContext): ReactNode {
    const items = context.signals["projects.recent"].items;
    if (items.length === 0) {
      return null;
    }
    return (
      <span className="sd-eyebrow-pill sd-eyebrow-pill--projects sd-mono-tabular">
        {formatProjectsTrailingText(items)}
      </span>
    );
  }

  /** 向右键上下文菜单注入在 Finder、代码编辑器及外部关联网页中打开主项目动作。 */
  override getExtraMenuItems(context: WidgetActionContext): WidgetMenuItem[] {
    const primary = context.signals["projects.recent"].items[0];
    if (primary === undefined) {
      return [];
    }
    const items: WidgetMenuItem[] = [
      {
        id: "project-open-finder",
        label: SCHEMA_WIDGET_CONSTANTS.MENU_OPEN_FINDER,
        icon: "finder",
        onSelect: () => {
          void context.invokeAction({
            type: "reveal_in_finder",
            filePath: primary.rootPath,
          });
        },
      },
      {
        id: "project-open-editor",
        label: SCHEMA_WIDGET_CONSTANTS.MENU_OPEN_EDITOR,
        icon: "editor",
        onSelect: () => {
          void context.invokeAction({
            type: "open_project_editor",
            projectPath: primary.rootPath,
            ...(primary.preferredIde === null ? {} : { editorId: primary.preferredIde }),
          });
        },
      },
    ];
    const externalLink = resolvePrimaryExternalLink(primary.linkedUrls);
    if (externalLink !== null) {
      items.push({
        id: "project-open-linked-url",
        label: SCHEMA_WIDGET_CONSTANTS.MENU_OPEN_LINKED_WEB,
        icon: "globe",
        onSelect: () => {
          void context.invokeAction({
            type: "open_in_chrome",
            url: externalLink.url,
          });
        },
      });
    }
    return items;
  }

  /** 双击项目舱空白区时直接打开当前主活跃项目目录。 */
  override handlePrimaryDoubleClick(context: WidgetActionContext): void {
    const primary = context.signals["projects.recent"].items[0];
    if (primary !== undefined) {
      void context.invokeAction({
        type: "reveal_in_finder",
        filePath: primary.rootPath,
      });
    }
  }

  /** 渲染 Spotlight 英雄内衬卡与紧凑次级活跃项目列表或空态提示。 */
  renderBody(context: WidgetRenderContext): ReactNode {
    if (
      context.widget.renderMode !== "schema" ||
      context.widget.spec.template !== this.templateId
    ) {
      return null;
    }
    const { maxItems, showGitDiff, showPorts, showITermBadge } = context.widget.spec.config;
    const projects = context.signals["projects.recent"].items.slice(0, maxItems);
    if (projects.length === 0) {
      return (
        <WidgetEmptyState
          icon={<FolderCodeIcon size={18} className="sd-eyebrow-icon-projects opacity-65" />}
          title={SCHEMA_WIDGET_CONSTANTS.EMPTY_PROJECTS_TEXT}
          hint={SCHEMA_WIDGET_CONSTANTS.EMPTY_PROJECTS_HINT}
        />
      );
    }
    return (
      <ul className="sd-widget-scroll m-0 flex h-full min-h-0 list-none flex-col gap-1.5 overflow-y-auto overflow-x-hidden p-0">
        {projects.map((project, index) => (
          <ProjectPodRow
            key={project.id}
            project={project}
            isHero={index === 0}
            showGitDiff={showGitDiff}
            showPorts={showPorts}
            showITermBadge={showITermBadge}
            isEditing={context.isEditing}
            onOpenFinder={(rootPath) => {
              void context.invokeAction({
                type: "reveal_in_finder",
                filePath: rootPath,
              });
            }}
            onOpenITerm={(rootPath) => {
              void context.invokeAction({
                type: "open_in_iterm2",
                directoryPath: rootPath,
              });
            }}
            onOpenChrome={(url) => {
              void context.invokeAction({ type: "open_in_chrome", url });
            }}
          />
        ))}
      </ul>
    );
  }
}
