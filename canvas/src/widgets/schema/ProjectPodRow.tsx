// 渲染活跃项目舱 Spotlight 英雄内衬卡与紧凑次级项目行组件及其外部链接解析器。
import type { ProjectSignalItem } from "@bridge/types";
import { GlassPill } from "@design-system/GlassPill";
import { CodeEditorIcon, FinderIcon, GlobeIcon, TerminalIcon } from "@design-system/Icons";
import { EXTERNAL_LINK_PROTOCOLS, LOCAL_LINK_HOSTS, SCHEMA_WIDGET_CONSTANTS } from "./constants";

/** 筛选后的项目首选外部关联网页链接及精简展示域名。 */
export interface ProjectExternalLink {
  url: string;
  domain: string;
}

/** 单条活跃项目行项或英雄内衬卡属性定义。 */
export interface ProjectPodRowProps {
  project: ProjectSignalItem;
  isHero: boolean;
  isCompactWidth?: boolean;
  showGitDiff: boolean;
  showPorts: boolean;
  showITermBadge: boolean;
  isEditing: boolean;
  onOpenEditor: (project: ProjectSignalItem) => void;
  onOpenFinder: (rootPath: string) => void;
  onOpenITerm: (rootPath: string) => void;
  onOpenChrome: (url: string) => void;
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
export function resolvePrimaryExternalLink(
  linkedUrls: readonly string[],
): ProjectExternalLink | null {
  for (const rawUrl of linkedUrls) {
    const resolved = parseExternalLink(rawUrl);
    if (resolved !== null) {
      return resolved;
    }
  }
  return null;
}

/** 将项目热度分数裁剪并转换为热度微条百分比宽度字符串。 */
function computeHeatPercent(heatScore: number): string {
  const clamped = Math.min(
    SCHEMA_WIDGET_CONSTANTS.HEAT_SCORE_MAX,
    Math.max(SCHEMA_WIDGET_CONSTANTS.HEAT_SCORE_MIN, heatScore),
  );
  return `${Math.round(clamped * SCHEMA_WIDGET_CONSTANTS.HEAT_SCORE_PCT_SCALE)}%`;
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

/** 渲染单条项目旁侧可单击跳转本机活跃端口的微标按钮组。 */
function ProjectPortBadges({
  projectName,
  ports,
  onOpenChrome,
}: {
  projectName: string;
  ports: readonly number[];
  onOpenChrome: (url: string) => void;
}) {
  return (
    <>
      {ports.map((port) => {
        const url = `${SCHEMA_WIDGET_CONSTANTS.LOCALHOST_URL_PREFIX}${port}`;
        return (
          <button
            key={port}
            type="button"
            className="sd-project-port-badge sd-mono-tabular sd-focus-ring"
            title={url}
            aria-label={`${SCHEMA_WIDGET_CONSTANTS.ACTION_OPEN_PORT_ARIA} ${projectName} :${port}`}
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
    </>
  );
}

/** 渲染单条项目分支文本及其旁侧可单击跳转 Chrome 的活跃端口与外部域名微标组。 */
function ProjectBranchMeta({
  project,
  isHero,
  isCompactWidth,
  showPorts,
  onOpenChrome,
}: {
  project: ProjectSignalItem;
  isHero: boolean;
  isCompactWidth: boolean;
  showPorts: boolean;
  onOpenChrome: (url: string) => void;
}) {
  const visiblePorts =
    showPorts && !isCompactWidth
      ? project.activePorts.slice(0, SCHEMA_WIDGET_CONSTANTS.MAX_VISIBLE_PROJECT_PORTS)
      : [];
  const externalLink = isCompactWidth ? null : resolvePrimaryExternalLink(project.linkedUrls);
  const branchTextClass = isHero
    ? "sd-truncate sd-mono-tabular text-[11px] leading-[14px] sd-text-secondary"
    : "sd-truncate sd-mono-tabular text-[10.5px] leading-[14px] sd-text-secondary";

  return (
    <div className="flex min-w-0 items-center gap-1.5 overflow-hidden">
      <span className={branchTextClass}>
        {project.gitBranch ?? SCHEMA_WIDGET_CONSTANTS.NO_BRANCH_FALLBACK}
      </span>
      <ProjectPortBadges
        projectName={project.name}
        ports={visiblePorts}
        onOpenChrome={onOpenChrome}
      />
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

/** 渲染单条活跃项目右侧常态可见的代码编辑器与带活跃态指示点的 iTerm2 快捷按钮组。 */
function ProjectRowActions({
  project,
  isHero,
  showITermBadge,
  onOpenEditor,
  onOpenITerm,
}: {
  project: ProjectSignalItem;
  isHero: boolean;
  showITermBadge: boolean;
  onOpenEditor: (project: ProjectSignalItem) => void;
  onOpenITerm: (rootPath: string) => void;
}) {
  const hasActiveITerm = showITermBadge && project.hasITermSession;
  const sizeClass = isHero ? "sd-quick-btn--hero" : "sd-quick-btn--compact";
  const iconSize = isHero ? 13 : 12;

  return (
    <div className="sd-widget-row-actions">
      <button
        type="button"
        className={`sd-quick-btn sd-quick-btn--editor ${sizeClass} sd-focus-ring`}
        title={SCHEMA_WIDGET_CONSTANTS.ACTION_EDITOR_LABEL}
        aria-label={`${SCHEMA_WIDGET_CONSTANTS.ACTION_EDITOR_ARIA} ${project.name}`}
        onClick={(event) => {
          event.stopPropagation();
          onOpenEditor(project);
        }}
        onDoubleClick={(event) => event.stopPropagation()}
      >
        <CodeEditorIcon size={iconSize} />
      </button>
      <button
        type="button"
        className={`sd-quick-btn sd-quick-btn--iterm ${sizeClass} sd-focus-ring`}
        title={SCHEMA_WIDGET_CONSTANTS.ACTION_ITERM_LABEL}
        aria-label={`${SCHEMA_WIDGET_CONSTANTS.ACTION_ITERM_LABEL} ${project.name}`}
        onClick={(event) => {
          event.stopPropagation();
          onOpenITerm(project.rootPath);
        }}
        onDoubleClick={(event) => event.stopPropagation()}
      >
        <TerminalIcon size={iconSize} />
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

/** 渲染项目行左侧可直达 Finder 目录的图标按钮。 */
function ProjectPodFolderButton({
  project,
  effectiveHero,
  onOpenFinder,
}: {
  project: ProjectSignalItem;
  effectiveHero: boolean;
  onOpenFinder: (rootPath: string) => void;
}) {
  const folderClass = effectiveHero
    ? "sd-folder-btn sd-folder-btn--hero sd-focus-ring"
    : "sd-folder-btn sd-folder-btn--compact sd-focus-ring";
  return (
    <button
      type="button"
      className={folderClass}
      title={SCHEMA_WIDGET_CONSTANTS.ACTION_FINDER_LABEL}
      aria-label={`${SCHEMA_WIDGET_CONSTANTS.ACTION_OPEN_FOLDER_ARIA} ${project.name}`}
      onClick={(event) => {
        event.stopPropagation();
        onOpenFinder(project.rootPath);
      }}
      onDoubleClick={(event) => event.stopPropagation()}
    >
      <FinderIcon size={effectiveHero ? 15 : 13} />
    </button>
  );
}

/** 渲染项目名称、英雄态热度条与内联 Git 状态徽章主标题行。 */
function ProjectPodTitleLine({
  project,
  effectiveHero,
  showGitDiff,
}: {
  project: ProjectSignalItem;
  effectiveHero: boolean;
  showGitDiff: boolean;
}) {
  const titleClass = effectiveHero
    ? "sd-truncate text-[14px] leading-[18px] font-semibold sd-text-primary"
    : "sd-truncate text-[12.5px] leading-[16px] font-medium sd-text-primary";
  return (
    <div className="flex min-w-0 items-center gap-1.5">
      <span className={titleClass}>{project.name}</span>
      {effectiveHero ? (
        <span className="sd-heat-track" aria-hidden="true">
          <span className="sd-heat-fill" style={{ width: computeHeatPercent(project.heatScore) }} />
        </span>
      ) : null}
      {effectiveHero ? <ProjectGitBadges project={project} showGitDiff={showGitDiff} /> : null}
    </div>
  );
}

/** 渲染首条最热项目 Spotlight 英雄内衬卡或次级紧凑项目内衬行。 */
export function ProjectPodRow(props: ProjectPodRowProps) {
  const { project, isHero, showGitDiff, showPorts, showITermBadge, isEditing } = props;
  const isCompactWidth = props.isCompactWidth === true;
  const effectiveHero = isHero && !isCompactWidth;
  return (
    <li
      data-project-id={project.id}
      data-menu-item-id={project.id}
      className={effectiveHero ? "sd-hero-pod" : "sd-pod-row"}
      onDoubleClick={(event) => {
        if (isEditing) {
          return;
        }
        event.stopPropagation();
        props.onOpenEditor(project);
      }}
    >
      <div className="flex min-w-0 flex-1 items-center gap-2">
        <ProjectPodFolderButton
          project={project}
          effectiveHero={effectiveHero}
          onOpenFinder={props.onOpenFinder}
        />
        <div className="flex min-w-0 flex-1 flex-col gap-0.5">
          <ProjectPodTitleLine
            project={project}
            effectiveHero={effectiveHero}
            showGitDiff={showGitDiff}
          />
          <ProjectBranchMeta
            project={project}
            isHero={effectiveHero}
            isCompactWidth={isCompactWidth}
            showPorts={showPorts}
            onOpenChrome={props.onOpenChrome}
          />
        </div>
      </div>
      {!effectiveHero && !isCompactWidth ? (
        <ProjectGitBadges project={project} showGitDiff={showGitDiff} />
      ) : null}
      <ProjectRowActions
        project={project}
        isHero={effectiveHero}
        showITermBadge={showITermBadge}
        onOpenEditor={props.onOpenEditor}
        onOpenITerm={props.onOpenITerm}
      />
    </li>
  );
}
