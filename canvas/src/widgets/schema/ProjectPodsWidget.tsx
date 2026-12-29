// 实现活跃项目舱小组件模板子类，支持彩色蓝文件夹单击、活跃端口微标、关联网页直达与编辑器菜单。
import type { ProjectSignalItem, SizeHint, WidgetInstance } from "@bridge/types";
import { GlassPill } from "@design-system/GlassPill";
import { FinderIcon, FolderCodeIcon, GlobeIcon, TerminalIcon } from "@design-system/Icons";
import {
  BaseWidgetTemplate,
  type WidgetActionContext,
  type WidgetMenuItem,
  type WidgetRenderContext,
} from "@widgets/core/BaseWidgetTemplate";
import type { ReactNode } from "react";
import { WidgetEmptyState } from "./WidgetEmptyState";
import {
  EXTERNAL_LINK_PROTOCOLS,
  LOCAL_LINK_HOSTS,
  SCHEMA_WIDGET_CONSTANTS,
  WIDGET_TINT_PALETTE,
} from "./constants";

/** 筛选后的项目首选外部关联网页链接及精简展示域名。 */
interface ProjectExternalLink {
  url: string;
  domain: string;
}

/** 渲染单条项目旁侧可单击在 Chrome 中直达外部关联网页的轻量域名微标胶囊。 */
function ProjectExternalLinkBadge({
  projectName,
  link,
  onOpenChrome,
}: {
  projectName: string;
  link: ProjectExternalLink;
  onOpenChrome: (url: string) => void;
}) {
  return (
    <button
      type="button"
      className="sd-project-link-badge sd-mono-tabular sd-focus-ring"
      title={link.url}
      aria-label={`${SCHEMA_WIDGET_CONSTANTS.ACTION_OPEN_LINKED_WEB_ARIA} ${projectName} ${link.domain}`}
      onClick={(event) => {
        event.stopPropagation();
        onOpenChrome(link.url);
      }}
      onDoubleClick={(event) => event.stopPropagation()}
    >
      <GlobeIcon size={9} className="shrink-0" />
      <span className="sd-truncate">{link.domain}</span>
    </button>
  );
}

/** 单条活跃项目行项属性定义。 */
interface ProjectPodRowProps {
  project: ProjectSignalItem;
  showGitDiff: boolean;
  showPorts: boolean;
  showITermBadge: boolean;
  isEditing: boolean;
  onOpenFinder: (rootPath: string) => void;
  onOpenITerm: (rootPath: string) => void;
  onOpenChrome: (url: string) => void;
}

/** 渲染单条项目分支文本及其旁侧可单击跳转 Chrome 的活跃端口与外部域名微标组。 */
function ProjectBranchMeta({
  project,
  showPorts,
  onOpenChrome,
}: {
  project: ProjectSignalItem;
  showPorts: boolean;
  onOpenChrome: (url: string) => void;
}) {
  const visiblePorts = showPorts
    ? project.activePorts.slice(0, SCHEMA_WIDGET_CONSTANTS.MAX_VISIBLE_PROJECT_PORTS)
    : [];
  const externalLink = resolvePrimaryExternalLink(project.linkedUrls);

  return (
    <div className="flex min-w-0 items-center gap-1.5 overflow-hidden">
      <span className="sd-truncate sd-mono-tabular text-[11px] leading-[14px] sd-text-secondary">
        {project.gitBranch ?? SCHEMA_WIDGET_CONSTANTS.NO_BRANCH_FALLBACK}
      </span>
      {visiblePorts.map((port) => {
        const url = `${SCHEMA_WIDGET_CONSTANTS.LOCALHOST_URL_PREFIX}${port}`;
        return (
          <button
            key={port}
            type="button"
            className="sd-project-port-badge sd-mono-tabular sd-focus-ring"
            title={url}
            aria-label={`${SCHEMA_WIDGET_CONSTANTS.ACTION_OPEN_PORT_ARIA} ${project.name} :${port}`}
            onClick={(event) => {
              event.stopPropagation();
              onOpenChrome(url);
            }}
            onDoubleClick={(event) => event.stopPropagation()}
          >
            :{port}
          </button>
        );
      })}
      {externalLink !== null ? (
        <ProjectExternalLinkBadge
          projectName={project.name}
          link={externalLink}
          onOpenChrome={onOpenChrome}
        />
      ) : null}
    </div>
  );
}

/** 渲染单条活跃项目右侧常态可见的 Finder 与带活跃态指示点的 iTerm2 快捷按钮组。 */
function ProjectRowActions({
  project,
  showITermBadge,
  onOpenFinder,
  onOpenITerm,
}: {
  project: ProjectSignalItem;
  showITermBadge: boolean;
  onOpenFinder: (rootPath: string) => void;
  onOpenITerm: (rootPath: string) => void;
}) {
  const hasActiveITerm = showITermBadge && project.hasITermSession;
  return (
    <div className="sd-widget-row-actions">
      <button
        type="button"
        className="sd-quick-btn sd-quick-btn--finder sd-focus-ring"
        title={SCHEMA_WIDGET_CONSTANTS.ACTION_FINDER_LABEL}
        aria-label={`${SCHEMA_WIDGET_CONSTANTS.ACTION_FINDER_ARIA} ${project.name}`}
        onClick={(event) => {
          event.stopPropagation();
          onOpenFinder(project.rootPath);
        }}
        onDoubleClick={(event) => event.stopPropagation()}
      >
        <FinderIcon size={13} />
      </button>
      <button
        type="button"
        className="sd-quick-btn sd-quick-btn--iterm sd-focus-ring"
        title={SCHEMA_WIDGET_CONSTANTS.ACTION_ITERM_LABEL}
        aria-label={`${SCHEMA_WIDGET_CONSTANTS.ACTION_ITERM_LABEL} ${project.name}`}
        onClick={(event) => {
          event.stopPropagation();
          onOpenITerm(project.rootPath);
        }}
        onDoubleClick={(event) => event.stopPropagation()}
      >
        <TerminalIcon size={13} />
        {hasActiveITerm ? <span className="sd-iterm-active-dot" aria-hidden="true" /> : null}
      </button>
    </div>
  );
}

/** 渲染单条项目未提交变更与未推送提交的紧凑等宽徽章组。 */
function ProjectGitBadges({
  project,
  showGitDiff,
}: {
  project: ProjectSignalItem;
  showGitDiff: boolean;
}) {
  if (!showGitDiff || (project.dirtyCount <= 0 && project.aheadCount <= 0)) {
    return null;
  }
  return (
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
  );
}

/** 渲染单条活跃项目无边框行项、左侧彩色蓝文件夹单击按钮、端口微标与快捷按钮组。 */
function ProjectPodRow(props: ProjectPodRowProps) {
  const { project, showGitDiff, showPorts, showITermBadge, isEditing } = props;
  return (
    <li
      data-project-id={project.id}
      className="sd-widget-row"
      onDoubleClick={(event) => {
        if (isEditing) {
          return;
        }
        event.stopPropagation();
        props.onOpenFinder(project.rootPath);
      }}
    >
      <div className="flex min-w-0 flex-1 items-center gap-2">
        <button
          type="button"
          className="sd-folder-btn sd-focus-ring"
          title={SCHEMA_WIDGET_CONSTANTS.ACTION_FINDER_LABEL}
          aria-label={`${SCHEMA_WIDGET_CONSTANTS.ACTION_OPEN_FOLDER_ARIA} ${project.name}`}
          onClick={(event) => {
            event.stopPropagation();
            props.onOpenFinder(project.rootPath);
          }}
          onDoubleClick={(event) => event.stopPropagation()}
        >
          <FinderIcon size={14} />
        </button>
        <div className="min-w-0 flex-1">
          <div className="sd-truncate text-[13px] leading-[18px] font-medium sd-text-primary">
            {project.name}
          </div>
          <ProjectBranchMeta
            project={project}
            showPorts={showPorts}
            onOpenChrome={props.onOpenChrome}
          />
        </div>
      </div>
      <ProjectGitBadges project={project} showGitDiff={showGitDiff} />
      <ProjectRowActions
        project={project}
        showITermBadge={showITermBadge}
        onOpenFinder={props.onOpenFinder}
        onOpenITerm={props.onOpenITerm}
      />
    </li>
  );
}

/** 渲染活跃项目舱无外框透明列表并响应单击蓝文件夹、端口跳转、双击进 Finder 与编辑器打开动作。 */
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
          void context.invokeAction({ type: "reveal_in_finder", filePath: primary.rootPath });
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
          void context.invokeAction({ type: "open_in_chrome", url: externalLink.url });
        },
      });
    }
    return items;
  }

  /** 双击项目舱空白区时直接打开当前主活跃项目目录。 */
  override handlePrimaryDoubleClick(context: WidgetActionContext): void {
    const primary = context.signals["projects.recent"].items[0];
    if (primary !== undefined) {
      void context.invokeAction({ type: "reveal_in_finder", filePath: primary.rootPath });
    }
  }

  /** 渲染直接铺设在液态玻璃上的可滚动极简活跃项目列表或空态提示。 */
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
      <ul className="sd-widget-scroll m-0 flex h-full min-h-0 list-none flex-col gap-0.5 overflow-y-auto overflow-x-hidden p-0">
        {projects.map((project) => (
          <ProjectPodRow
            key={project.id}
            project={project}
            showGitDiff={showGitDiff}
            showPorts={showPorts}
            showITermBadge={showITermBadge}
            isEditing={context.isEditing}
            onOpenFinder={(rootPath) => {
              void context.invokeAction({ type: "reveal_in_finder", filePath: rootPath });
            }}
            onOpenITerm={(rootPath) => {
              void context.invokeAction({ type: "open_in_iterm2", directoryPath: rootPath });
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

/** 解析单条外部 HTTP/HTTPS 关联链接并剔除本机回环地址。 */
function parseExternalLink(rawUrl: string): ProjectExternalLink | null {
  try {
    const parsed = new URL(rawUrl);
    const host = parsed.hostname.toLowerCase();
    if (
      !EXTERNAL_LINK_PROTOCOLS.includes(parsed.protocol) ||
      host.length === 0 ||
      LOCAL_LINK_HOSTS.includes(host) ||
      host.endsWith(SCHEMA_WIDGET_CONSTANTS.LOCAL_HOST_SUFFIX)
    ) {
      return null;
    }
    const domain = host.startsWith(SCHEMA_WIDGET_CONSTANTS.WWW_HOST_PREFIX)
      ? host.slice(SCHEMA_WIDGET_CONSTANTS.WWW_HOST_PREFIX.length)
      : host;
    return { url: rawUrl, domain };
  } catch {
    return null;
  }
}

/** 从项目关联链接列表中筛选首个非本机回环地址的 HTTP/HTTPS 外部网页链接。 */
function resolvePrimaryExternalLink(linkedUrls: readonly string[]): ProjectExternalLink | null {
  for (const rawUrl of linkedUrls) {
    const resolved = parseExternalLink(rawUrl);
    if (resolved !== null) {
      return resolved;
    }
  }
  return null;
}
