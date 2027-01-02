// 实现 AI 靛蓝微染的通用声明式积木树小组件子类，支持语义图标、Bento 瓷砖与流光进度条。
import type { BlockNode, SafeAction, SemanticTone, SizeHint, WidgetInstance } from "@bridge/types";
import { GlassPill, type GlassPillTone } from "@design-system/GlassPill";
import {
  ChartIcon,
  CheckIcon,
  ClockIcon,
  CubeIcon,
  FolderCodeIcon,
  GlobeIcon,
  InboxIcon,
  NoteIcon,
  ServerPortIcon,
  SparklesIcon,
  TerminalIcon,
} from "@design-system/Icons";
import { BaseWidgetTemplate, type WidgetRenderContext } from "@widgets/core/BaseWidgetTemplate";
import type { ReactNode } from "react";
import { SCHEMA_WIDGET_CONSTANTS, WIDGET_TINT_PALETTE } from "./constants";

/** 渲染赋予 AI 靛蓝微染与 Bento 瓷砖质感的通用声明式积木小组件模板子类。 */
export class BlocksWidget extends BaseWidgetTemplate {
  readonly templateId = "blocks" as const;
  override readonly defaultSizeHint: SizeHint = "M";

  /** 返回通用声明式积木模块 AI Indigo 液态玻璃微染色。 */
  override getGlassTintHex(): string {
    return WIDGET_TINT_PALETTE.BLOCKS;
  }

  /** 返回通用声明式积木模块 AI Indigo 强调主色。 */
  override getAccentHex(): string {
    return WIDGET_TINT_PALETTE.BLOCKS;
  }

  /** 当积木树根首节点已自带标题积木时省略外部语义微标避免重复。 */
  override getEyebrowLabel(widget: WidgetInstance): string | null {
    if (widget.renderMode !== "schema" || widget.spec.template !== this.templateId) {
      return widget.title;
    }
    const root = widget.spec.root;
    if (root.type === "header") {
      return null;
    }
    if (root.type === "stack" && root.children[0]?.type === "header") {
      return null;
    }
    return widget.title;
  }

  /** 返回通用积木小组件语义微标左侧 AI 靛蓝立方体图标。 */
  override renderEyebrowIcon(): ReactNode {
    return <CubeIcon size={12} className="sd-eyebrow-icon-blocks shrink-0" />;
  }

  /** 递归渲染声明式积木树内容并绑定安全动作执行回调。 */
  renderBody(context: WidgetRenderContext): ReactNode {
    if (
      context.widget.renderMode !== "schema" ||
      context.widget.spec.template !== this.templateId
    ) {
      return null;
    }
    return (
      <div className="sd-widget-scroll h-full min-h-0 overflow-y-auto overflow-x-hidden">
        {renderBlockNode(context.widget.spec.root, context.widget.id, (action) => {
          void context.invokeAction(action).then((ok) => {
            if (ok === false) {
              context.onNotifyToast?.(SCHEMA_WIDGET_CONSTANTS.ACTION_FAILED_TOAST);
            }
          });
        })}
      </div>
    );
  }
}

/** 将积木语义色调映射为胶囊组件色调枚举值。 */
function mapToneToPillTone(tone?: SemanticTone): GlassPillTone {
  switch (tone) {
    case "accent":
      return "accent";
    case "success":
      return "success";
    case "warning":
      return "warning";
    case "danger":
      return "danger";
    default:
      return "default";
  }
}

/** 将积木语义色调映射为对应的 CSS 语义颜色变量名。 */
function mapToneToCssVar(tone?: SemanticTone): string {
  switch (tone) {
    case "accent":
      return "var(--sd-accent)";
    case "success":
      return "var(--sd-success)";
    case "warning":
      return "var(--sd-warning)";
    case "danger":
      return "var(--sd-danger)";
    default:
      return "var(--sd-text-primary)";
  }
}

/** 将栈布局间距枚举转换为对应 Tailwind 间距类名。 */
function resolveStackGapClass(gap?: "xs" | "sm" | "md"): string {
  switch (gap) {
    case "xs":
      return "gap-1";
    case "md":
      return "gap-3";
    default:
      return "gap-2";
  }
}

/** 依据声明式标题积木的图标名解析对应的 SF Symbols 风格线性图标。 */
function renderHeaderSemanticIcon(iconName?: string): ReactNode {
  switch (iconName?.trim().toLowerCase()) {
    case "folder":
      return <FolderCodeIcon size={13} />;
    case "server":
    case "port":
      return <ServerPortIcon size={13} />;
    case "clock":
    case "timer":
      return <ClockIcon size={13} />;
    case "chart":
    case "stats":
      return <ChartIcon size={13} />;
    case "check":
    case "done":
      return <CheckIcon size={13} />;
    case "inbox":
      return <InboxIcon size={13} />;
    case "note":
      return <NoteIcon size={13} />;
    case "terminal":
      return <TerminalIcon size={13} />;
    case "globe":
      return <GlobeIcon size={13} />;
    case "cube":
      return <CubeIcon size={13} />;
    default:
      return <SparklesIcon size={13} />;
  }
}

/** 渲染带 22x22 语义图标徽标的标题积木或 Bento 柔光大数字指标瓷砖。 */
function renderDisplayBlock(
  node: Extract<BlockNode, { type: "header" | "metric" }>,
  key: string,
): ReactNode {
  if (node.type === "header") {
    return (
      <div key={key} className="flex min-w-0 items-center gap-2">
        <span className="sd-block-header-icon" aria-hidden="true">
          {renderHeaderSemanticIcon(node.icon)}
        </span>
        <div className="flex min-w-0 flex-1 flex-col gap-0.5">
          <div className="sd-truncate text-[13px] leading-[17px] font-semibold sd-text-primary">
            {node.title}
          </div>
          {node.subtitle !== undefined ? (
            <div className="sd-truncate text-[11px] leading-[14px] sd-text-secondary">
              {node.subtitle}
            </div>
          ) : null}
        </div>
      </div>
    );
  }
  const tileToneClass =
    node.tone !== undefined && node.tone !== "neutral" ? `sd-block-metric-tile--${node.tone}` : "";
  return (
    <div key={key} className={`sd-block-metric-tile ${tileToneClass}`}>
      <span className="sd-truncate text-[11px] leading-[14px] font-medium sd-text-secondary">
        {node.label}
      </span>
      <div className="flex items-baseline gap-1">
        <span
          className="sd-tabular text-[24px] leading-[28px] font-semibold tracking-[-0.025em]"
          style={{ color: mapToneToCssVar(node.tone) }}
        >
          {node.value}
        </span>
        {node.unit !== undefined ? (
          <span className="text-[12px] leading-[16px] sd-text-secondary">{node.unit}</span>
        ) : null}
      </div>
    </div>
  );
}

/** 渲染声明式列表积木单行内部文案与可选状态胶囊。 */
function renderListRowInner(
  item: Extract<BlockNode, { type: "list" }>["items"][number],
): ReactNode {
  return (
    <>
      <div className="min-w-0 flex-1">
        <div className="sd-truncate text-[12.5px] leading-[16px] font-medium sd-text-primary">
          {item.title}
        </div>
        {item.subtitle !== undefined ? (
          <div className="sd-truncate text-[11px] leading-[14px] sd-text-secondary">
            {item.subtitle}
          </div>
        ) : null}
      </div>
      {item.badge !== undefined ? (
        <GlassPill size="sm" tone={mapToneToPillTone(item.badgeTone)} className="sd-mono-tabular">
          {item.badge}
        </GlassPill>
      ) : null}
    </>
  );
}

/** 渲染柔和内衬行卡风格的声明式列表积木节点，仅在声明动作时渲染为可点击按钮。 */
function renderListBlock(
  node: Extract<BlockNode, { type: "list" }>,
  key: string,
  onAction: (action: SafeAction) => void,
): ReactNode {
  const items = node.maxItems === undefined ? node.items : node.items.slice(0, node.maxItems);
  if (items.length === 0) {
    return (
      <p key={key} className="m-0 text-[12px] leading-[16px] sd-text-secondary">
        {node.emptyText ?? SCHEMA_WIDGET_CONSTANTS.EMPTY_LIST_TEXT}
      </p>
    );
  }
  return (
    <ul key={key} className="m-0 flex list-none flex-col gap-1 p-0">
      {items.map((item) => {
        const action = item.action;
        return (
          <li key={item.id}>
            {action !== undefined ? (
              <button
                type="button"
                className="sd-block-list-row sd-focus-ring"
                onClick={() => onAction(action)}
              >
                {renderListRowInner(item)}
              </button>
            ) : (
              <div className="sd-block-list-row sd-block-list-row--static">
                {renderListRowInner(item)}
              </div>
            )}
          </li>
        );
      })}
    </ul>
  );
}

/** 渲染 6px 流光渐变轨道样式的声明式进度条积木节点，安全防护非正上限除零。 */
function renderProgressBlock(
  node: Extract<BlockNode, { type: "progress" }>,
  key: string,
): ReactNode {
  const max = node.max ?? SCHEMA_WIDGET_CONSTANTS.PROGRESS_DEFAULT_MAX;
  const rawPct =
    max > 0 && Number.isFinite(max) && Number.isFinite(node.value)
      ? (node.value / max) * SCHEMA_WIDGET_CONSTANTS.PROGRESS_MAX_PCT
      : 0;
  const pct = Math.min(SCHEMA_WIDGET_CONSTANTS.PROGRESS_MAX_PCT, Math.max(0, rawPct));
  const fillToneClass =
    node.tone === "success" || node.tone === "warning" || node.tone === "danger"
      ? `sd-block-progress-fill sd-block-progress-fill--${node.tone}`
      : "sd-block-progress-fill";

  return (
    <div key={key} className="flex flex-col gap-1.5">
      {node.label !== undefined ? (
        <div className="flex items-center justify-between text-[11px] leading-[14px] sd-text-secondary">
          <span className="sd-truncate">{node.label}</span>
          <span className="sd-mono-tabular font-medium">{Math.round(pct)}%</span>
        </div>
      ) : null}
      <div className="sd-block-progress-track">
        <div className={fillToneClass} style={{ width: `${pct}%` }} />
      </div>
    </div>
  );
}

/** 渲染声明式按钮行积木节点。 */
function renderButtonRowBlock(
  node: Extract<BlockNode, { type: "button_row" }>,
  key: string,
  onAction: (action: SafeAction) => void,
): ReactNode {
  return (
    <div key={key} className="flex flex-wrap items-center gap-1.5">
      {node.buttons.map((button) => (
        <GlassPill
          key={`${key}-btn-${button.label}-${button.action.type}`}
          size="sm"
          tone={button.variant === "primary" ? "accent-solid" : "default"}
          onClick={() => onAction(button.action)}
        >
          {button.label}
        </GlassPill>
      ))}
    </div>
  );
}

/** 解析声明式栈容器在纵向与 2-3 列水平 Bento 网格下的布局样式类名。 */
function resolveStackContainerClass(node: Extract<BlockNode, { type: "stack" }>): string {
  const gapClass = resolveStackGapClass(node.gap);
  if (node.direction === "horizontal") {
    if (node.children.length === SCHEMA_WIDGET_CONSTANTS.BENTO_GRID_TWO_ITEMS) {
      return `sd-block-bento-2 min-w-0 ${gapClass}`;
    }
    if (node.children.length === SCHEMA_WIDGET_CONSTANTS.BENTO_GRID_THREE_ITEMS) {
      return `sd-block-bento-3 min-w-0 ${gapClass}`;
    }
    return `flex min-w-0 flex-row items-center ${gapClass}`;
  }
  return `flex min-w-0 flex-col ${gapClass}`;
}

/** 递归渲染单个声明式 BlockNode 节点树。 */
function renderBlockNode(
  node: BlockNode,
  key: string,
  onAction: (action: SafeAction) => void,
): ReactNode {
  switch (node.type) {
    case "stack":
      return (
        <div key={key} className={resolveStackContainerClass(node)}>
          {node.children.map((child, idx) => renderBlockNode(child, `${key}-${idx}`, onAction))}
        </div>
      );
    case "header":
    case "metric":
      return renderDisplayBlock(node, key);
    case "list":
      return renderListBlock(node, key, onAction);
    case "badge":
      return (
        <GlassPill key={key} size="sm" tone={mapToneToPillTone(node.tone)} className="w-fit">
          {node.text}
        </GlassPill>
      );
    case "progress":
      return renderProgressBlock(node, key);
    case "button_row":
      return renderButtonRowBlock(node, key, onAction);
    case "markdown":
      return (
        <p key={key} className="m-0 whitespace-pre-wrap text-[12px] leading-[17px] sd-text-primary">
          {node.content}
        </p>
      );
  }
}
