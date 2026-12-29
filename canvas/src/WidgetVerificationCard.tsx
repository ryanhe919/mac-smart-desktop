// 渲染遵循 Apple Liquid Glass 同心圆角与等宽数字规范的 M0 桌面小组件验证卡片。
import type {
  ContextBriefData,
  InboxRecentData,
  PortsListeningData,
  ProjectsRecentData,
  SignalsMap,
  WidgetInstance,
} from "@bridge/types";
import { GlassInset } from "@design-system/GlassInset";
import { GlassPill } from "@design-system/GlassPill";
import { GlassSurface } from "@design-system/GlassSurface";
import {
  CubeIcon,
  FolderCodeIcon,
  InboxIcon,
  LockIcon,
  NoteIcon,
  ServerPortIcon,
  SparklesIcon,
} from "@design-system/Icons";
import type { CSSProperties } from "react";
import { CANVAS_CONSTANTS, WIDGET_LOCK_LABELS } from "./constants";

/** 单个小组件验证卡片的输入属性契约。 */
export interface WidgetVerificationCardProps {
  widget: WidgetInstance;
  signals: SignalsMap;
  isPending: boolean;
  onToggleLock: (widgetId: string) => void;
}

/** 将字节数格式化为紧凑等宽可读文件体积文本。 */
function formatByteSize(bytes: number): string {
  if (bytes >= CANVAS_CONSTANTS.BYTES_PER_MB) {
    return `${(bytes / CANVAS_CONSTANTS.BYTES_PER_MB).toFixed(1)} MB`;
  }
  return `${Math.max(1, Math.round(bytes / CANVAS_CONSTANTS.BYTES_PER_KB))} KB`;
}

/** 根据小组件模板返回对应的 SF Symbols 风格标题图标。 */
function renderWidgetIcon(widget: WidgetInstance) {
  if (widget.renderMode === "sandbox") {
    return <CubeIcon size={14} className="shrink-0 sd-text-secondary" />;
  }
  switch (widget.spec.template) {
    case "project_pods":
      return <FolderCodeIcon size={14} className="shrink-0 sd-text-secondary" />;
    case "dev_ports":
      return <ServerPortIcon size={14} className="shrink-0 sd-text-secondary" />;
    case "context_brief":
      return <SparklesIcon size={14} className="shrink-0 sd-text-secondary" />;
    case "inbox_dock":
      return <InboxIcon size={14} className="shrink-0 sd-text-secondary" />;
    case "quick_note":
      return <NoteIcon size={14} className="shrink-0 sd-text-secondary" />;
    case "blocks":
      return <CubeIcon size={14} className="shrink-0 sd-text-secondary" />;
  }
}

/** 渲染活跃项目信号预览列表内容。 */
function renderProjectsBody(data: ProjectsRecentData, maxItems: number) {
  const visible = data.items.slice(0, Math.min(maxItems, CANVAS_CONSTANTS.MAX_PREVIEW_ITEMS));
  if (visible.length === 0) {
    return (
      <p className="text-[12px] leading-[16px] sd-text-secondary">
        {CANVAS_CONSTANTS.NO_DATA_FALLBACK}
      </p>
    );
  }
  return (
    <ul className="m-0 flex list-none flex-col gap-1.5 p-0">
      {visible.map((project) => (
        <li
          key={project.id}
          className="flex items-center justify-between gap-2 rounded-[8px] px-1.5 py-1"
        >
          <div className="min-w-0 flex-1">
            <div className="sd-truncate text-[13px] leading-[18px] font-medium sd-text-primary">
              {project.name}
            </div>
            <div className="sd-truncate sd-mono-tabular text-[11px] leading-[14px] sd-text-secondary">
              {project.gitBranch ?? "-"}
            </div>
          </div>
          <div className="flex shrink-0 items-center gap-1">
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
        </li>
      ))}
    </ul>
  );
}

/** 渲染本地监听服务端口信号预览列表内容。 */
function renderPortsBody(data: PortsListeningData, maxItems: number) {
  const visible = data.items.slice(0, Math.min(maxItems, CANVAS_CONSTANTS.MAX_PREVIEW_ITEMS));
  if (visible.length === 0) {
    return (
      <p className="text-[12px] leading-[16px] sd-text-secondary">
        {CANVAS_CONSTANTS.NO_DATA_FALLBACK}
      </p>
    );
  }
  return (
    <ul className="m-0 flex list-none flex-col gap-1.5 p-0">
      {visible.map((entry) => (
        <li
          key={`${entry.port}-${entry.pid}`}
          className="flex items-center justify-between gap-2 rounded-[8px] px-1.5 py-0.5"
        >
          <div className="flex min-w-0 items-center gap-1.5">
            <span
              className="h-1.5 w-1.5 shrink-0 rounded-full"
              style={{ backgroundColor: "var(--sd-success)" }}
            />
            <span className="sd-mono-tabular text-[12px] leading-[16px] font-medium sd-text-primary">
              :{entry.port}
            </span>
            <span className="sd-truncate text-[12px] leading-[16px] sd-text-secondary">
              {entry.framework ?? entry.processName}
            </span>
          </div>
          <span className="sd-truncate text-[11px] leading-[14px] sd-text-secondary">
            {entry.projectName ?? entry.processName}
          </span>
        </li>
      ))}
    </ul>
  );
}

/** 渲染上下文简报摘要与工作流要点。 */
function renderContextBriefBody(data: ContextBriefData) {
  return (
    <div className="flex flex-col gap-1.5">
      <p className="sd-clamp-3 m-0 text-[12px] leading-[17px] sd-text-primary">{data.summary}</p>
      <div className="flex items-center gap-1.5 text-[11px] leading-[14px] sd-text-secondary">
        <span className="sd-mono-tabular">{data.workstreams.length} 条主线</span>
        <span>·</span>
        <span className="sd-mono-tabular">{data.sourceMode}</span>
      </div>
    </div>
  );
}

/** 渲染临时下载与截图收件文件预览列表。 */
function renderInboxBody(data: InboxRecentData, maxItems: number) {
  const visible = data.items.slice(0, Math.min(maxItems, CANVAS_CONSTANTS.MAX_PREVIEW_ITEMS));
  if (visible.length === 0) {
    return (
      <p className="text-[12px] leading-[16px] sd-text-secondary">
        {CANVAS_CONSTANTS.NO_DATA_FALLBACK}
      </p>
    );
  }
  return (
    <ul className="m-0 flex list-none flex-col gap-1.5 p-0">
      {visible.map((item) => (
        <li
          key={item.id}
          className="flex items-center justify-between gap-2 rounded-[8px] px-1.5 py-0.5"
        >
          <span className="sd-truncate min-w-0 text-[12px] leading-[16px] sd-text-primary">
            {item.name}
          </span>
          <span className="sd-mono-tabular shrink-0 text-[11px] leading-[14px] sd-text-secondary">
            {formatByteSize(item.sizeBytes)}
          </span>
        </li>
      ))}
    </ul>
  );
}

/** 根据组件模式与模板分发渲染内嵌区域内容。 */
function renderWidgetBody(widget: WidgetInstance, signals: SignalsMap) {
  if (widget.renderMode === "sandbox") {
    return (
      <div className="flex items-center justify-between text-[12px] leading-[16px] sd-text-secondary">
        <span>{CANVAS_CONSTANTS.SANDBOX_BADGE_LABEL}</span>
        <span className="sd-mono-tabular">{widget.sandbox.cspProfile}</span>
      </div>
    );
  }
  switch (widget.spec.template) {
    case "project_pods":
      return renderProjectsBody(signals["projects.recent"], widget.spec.config.maxItems);
    case "dev_ports":
      return renderPortsBody(signals["ports.listening"], widget.spec.config.maxItems);
    case "context_brief":
      return renderContextBriefBody(signals["context.brief"]);
    case "inbox_dock":
      return renderInboxBody(signals["inbox.recent"], widget.spec.config.maxItems);
    case "quick_note": {
      const content =
        typeof widget.state.content === "string"
          ? widget.state.content
          : widget.spec.config.placeholder;
      return (
        <pre className="sd-mono-tabular sd-clamp-3 m-0 whitespace-pre-wrap break-all text-[11px] leading-[16px] sd-text-primary">
          {content}
        </pre>
      );
    }
    case "blocks":
      return (
        <div className="text-[12px] leading-[16px] sd-text-secondary">
          {CANVAS_CONSTANTS.BLOCKS_BADGE_LABEL}
        </div>
      );
  }
}

/** 渲染小组件卡片标题栏、网格坐标与锁定切换按钮。 */
function WidgetCardHeader({
  widget,
  isPending,
  onToggleLock,
}: Pick<WidgetVerificationCardProps, "widget" | "isPending" | "onToggleLock">) {
  const lockAriaLabel = widget.locked
    ? CANVAS_CONSTANTS.TOGGLE_LOCK_ARIA_UNLOCK
    : CANVAS_CONSTANTS.TOGGLE_LOCK_ARIA_LOCK;

  return (
    <header className="mb-2 flex shrink-0 items-center justify-between gap-2 px-1.5 pt-1">
      <div className="flex min-w-0 items-center gap-1.5">
        {renderWidgetIcon(widget)}
        <h2 className="sd-truncate m-0 text-[14px] leading-[20px] font-semibold tracking-[-0.012em] sd-text-primary">
          {widget.title}
        </h2>
      </div>
      <div className="flex shrink-0 items-center gap-1.5">
        <span className="sd-mono-tabular text-[11px] leading-[14px] sd-text-secondary">
          {widget.grid.x},{widget.grid.y}·{widget.grid.w}×{widget.grid.h}
        </span>
        <GlassPill
          size="sm"
          tone={widget.locked ? "accent" : "default"}
          disabled={isPending}
          ariaLabel={lockAriaLabel}
          ariaPressed={widget.locked}
          title={widget.locked ? WIDGET_LOCK_LABELS.locked : WIDGET_LOCK_LABELS.unlocked}
          className="h-[28px] min-w-[28px] px-2"
          onClick={() => onToggleLock(widget.id)}
        >
          <LockIcon
            locked={widget.locked}
            size={12}
            className={widget.locked ? "text-[var(--sd-accent)]" : "sd-text-secondary"}
          />
        </GlassPill>
      </div>
    </header>
  );
}

/** 渲染单个挂载在桌面 12×8 网格中的 Apple Liquid Glass 验证小组件卡片。 */
export function WidgetVerificationCard({
  widget,
  signals,
  isPending,
  onToggleLock,
}: WidgetVerificationCardProps) {
  const gridStyle: CSSProperties = {
    gridColumn: `${widget.grid.x + 1} / span ${widget.grid.w}`,
    gridRow: `${widget.grid.y + 1} / span ${widget.grid.h}`,
  };

  return (
    <GlassSurface
      tier="subtle"
      hitRegion={true}
      ariaLabel={widget.title}
      style={gridStyle}
      className="pointer-events-auto flex min-h-0 min-w-0 flex-col overflow-hidden p-[10px]"
    >
      <WidgetCardHeader widget={widget} isPending={isPending} onToggleLock={onToggleLock} />
      <GlassInset interactive={true} className="min-h-0 flex-1 overflow-hidden">
        {renderWidgetBody(widget, signals)}
      </GlassInset>
    </GlassSurface>
  );
}
