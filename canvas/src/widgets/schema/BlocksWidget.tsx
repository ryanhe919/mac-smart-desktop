// 实现通用声明式积木树小组件子类，递归渲染全部标准 BlockNode 语义积木节点。
import type { BlockNode, SafeAction, SemanticTone, SizeHint, WidgetInstance } from "@bridge/types";
import { GlassPill, type GlassPillTone } from "@design-system/GlassPill";
import { CubeIcon } from "@design-system/Icons";
import { BaseWidgetTemplate, type WidgetRenderContext } from "@widgets/core/BaseWidgetTemplate";
import type { ReactNode } from "react";
import { SCHEMA_WIDGET_CONSTANTS } from "./constants";

/** 渲染任意符合 BlocksSpec 契约的声明式积木小组件模板子类。 */
export class BlocksWidget extends BaseWidgetTemplate {
  readonly templateId = "blocks" as const;
  override readonly defaultSizeHint: SizeHint = "M";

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

  /** 返回通用积木小组件语义微标左侧立方体图标。 */
  override renderEyebrowIcon(): ReactNode {
    return <CubeIcon size={12} className="shrink-0 sd-text-secondary" />;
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
          void context.invokeAction(action);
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

/** 渲染声明式标题或大号指标积木节点。 */
function renderDisplayBlock(
  node: Extract<BlockNode, { type: "header" | "metric" }>,
  key: string,
): ReactNode {
  if (node.type === "header") {
    return (
      <div key={key} className="flex min-w-0 flex-col gap-0.5">
        <div className="sd-truncate text-[13px] leading-[18px] font-semibold sd-text-primary">
          {node.title}
        </div>
        {node.subtitle !== undefined ? (
          <div className="sd-truncate text-[11px] leading-[14px] sd-text-secondary">
            {node.subtitle}
          </div>
        ) : null}
      </div>
    );
  }
  return (
    <div key={key} className="flex flex-col gap-0.5">
      <span className="text-[11px] leading-[14px] sd-text-secondary">{node.label}</span>
      <div className="flex items-baseline gap-1">
        <span
          className="sd-tabular text-[26px] leading-[30px] font-semibold tracking-[-0.025em]"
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

/** 渲染声明式列表积木节点。 */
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
    <ul key={key} className="m-0 flex list-none flex-col gap-0.5 p-0">
      {items.map((item) => (
        <li key={item.id}>
          <button
            type="button"
            className="sd-widget-row w-full text-left"
            onClick={() => {
              if (item.action !== undefined) {
                onAction(item.action);
              }
            }}
          >
            <div className="min-w-0 flex-1">
              <div className="sd-truncate text-[13px] leading-[18px] font-medium sd-text-primary">
                {item.title}
              </div>
              {item.subtitle !== undefined ? (
                <div className="sd-truncate text-[11px] leading-[14px] sd-text-secondary">
                  {item.subtitle}
                </div>
              ) : null}
            </div>
            {item.badge !== undefined ? (
              <GlassPill
                size="sm"
                tone={mapToneToPillTone(item.badgeTone)}
                className="sd-mono-tabular"
              >
                {item.badge}
              </GlassPill>
            ) : null}
          </button>
        </li>
      ))}
    </ul>
  );
}

/** 渲染声明式进度条积木节点。 */
function renderProgressBlock(
  node: Extract<BlockNode, { type: "progress" }>,
  key: string,
): ReactNode {
  const max = node.max ?? SCHEMA_WIDGET_CONSTANTS.PROGRESS_DEFAULT_MAX;
  const pct = Math.min(
    SCHEMA_WIDGET_CONSTANTS.PROGRESS_MAX_PCT,
    Math.max(0, (node.value / max) * SCHEMA_WIDGET_CONSTANTS.PROGRESS_MAX_PCT),
  );
  return (
    <div key={key} className="flex flex-col gap-1">
      {node.label !== undefined ? (
        <div className="flex items-center justify-between text-[11px] leading-[14px] sd-text-secondary">
          <span className="sd-truncate">{node.label}</span>
          <span className="sd-mono-tabular">{Math.round(pct)}%</span>
        </div>
      ) : null}
      <div
        className="h-1.5 w-full overflow-hidden rounded-full"
        style={{ background: "var(--sd-rt-row-hover-bg)" }}
      >
        <div
          className="h-full rounded-full"
          style={{ width: `${pct}%`, background: mapToneToCssVar(node.tone ?? "accent") }}
        />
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

/** 递归渲染单个声明式 BlockNode 节点树。 */
function renderBlockNode(
  node: BlockNode,
  key: string,
  onAction: (action: SafeAction) => void,
): ReactNode {
  switch (node.type) {
    case "stack": {
      const dirClass = node.direction === "horizontal" ? "flex-row items-center" : "flex-col";
      return (
        <div key={key} className={`flex min-w-0 ${dirClass} ${resolveStackGapClass(node.gap)}`}>
          {node.children.map((child, idx) => renderBlockNode(child, `${key}-${idx}`, onAction))}
        </div>
      );
    }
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
