// 实现本地开发服务端口雷达小组件子类，支持双击直开 Chrome 与悬浮复制服务地址。
import type { DevPortSignalItem, SizeHint, WidgetInstance } from "@bridge/types";
import { CopyIcon, ExternalLinkIcon, ServerPortIcon } from "@design-system/Icons";
import {
  BaseWidgetTemplate,
  type WidgetActionContext,
  type WidgetMenuItem,
  type WidgetRenderContext,
} from "@widgets/core/BaseWidgetTemplate";
import type { ReactNode } from "react";
import { SCHEMA_WIDGET_CONSTANTS } from "./constants";

/** 渲染单条本机监听服务端口行项及悬浮复制与直开操作。 */
function DevPortRow({
  entry,
  showFramework,
  showProjectLink,
  isEditing,
  onOpenChrome,
  onCopyUrl,
}: {
  entry: DevPortSignalItem;
  showFramework: boolean;
  showProjectLink: boolean;
  isEditing: boolean;
  onOpenChrome: (url: string) => void;
  onCopyUrl: (url: string) => void;
}) {
  return (
    <li
      data-port={String(entry.port)}
      className="sd-widget-row"
      onDoubleClick={(event) => {
        if (isEditing) {
          return;
        }
        event.stopPropagation();
        onOpenChrome(entry.url);
      }}
    >
      <div className="flex min-w-0 flex-1 items-center gap-1.5">
        <span
          className="h-1.5 w-1.5 shrink-0 rounded-full"
          style={{ backgroundColor: "var(--sd-success)" }}
        />
        <span className="sd-mono-tabular shrink-0 text-[12px] leading-[16px] font-medium sd-text-primary">
          :{entry.port}
        </span>
        {showFramework ? (
          <span className="sd-truncate text-[12px] leading-[16px] sd-text-secondary">
            {entry.framework ?? entry.processName}
          </span>
        ) : null}
      </div>
      {showProjectLink ? (
        <div className="sd-widget-row-meta">
          <span className="sd-truncate max-w-[110px] text-[11px] leading-[14px] sd-text-secondary">
            {entry.projectName ?? entry.processName}
          </span>
        </div>
      ) : null}
      <div className="sd-widget-row-actions">
        <button
          type="button"
          className="sd-row-action-btn sd-focus-ring"
          aria-label={`${SCHEMA_WIDGET_CONSTANTS.ACTION_OPEN_ARIA} ${entry.url}`}
          onClick={(event) => {
            event.stopPropagation();
            onOpenChrome(entry.url);
          }}
        >
          <ExternalLinkIcon size={12} />
        </button>
        <button
          type="button"
          className="sd-row-action-btn sd-focus-ring"
          aria-label={`${SCHEMA_WIDGET_CONSTANTS.ACTION_COPY_ARIA} ${entry.url}`}
          onClick={(event) => {
            event.stopPropagation();
            onCopyUrl(entry.url);
          }}
        >
          <CopyIcon size={12} />
        </button>
      </div>
    </li>
  );
}

/** 渲染本地监听服务端口雷达并响应双击在 Chrome 中打开 localhost 地址。 */
export class DevPortsWidget extends BaseWidgetTemplate {
  readonly templateId = "dev_ports" as const;
  override readonly defaultSizeHint: SizeHint = "M";

  /** 返回本地服务雷达极轻 11px 语义微标文案。 */
  override getEyebrowLabel(_widget: WidgetInstance): string {
    return SCHEMA_WIDGET_CONSTANTS.EYEBROW_PORTS;
  }

  /** 返回本地服务雷达语义微标左侧射频雷达图标。 */
  override renderEyebrowIcon(): ReactNode {
    return <ServerPortIcon size={12} className="shrink-0 sd-text-secondary" />;
  }

  /** 向右键菜单注入在浏览器中打开与复制首个服务地址动作。 */
  override getExtraMenuItems(context: WidgetActionContext): WidgetMenuItem[] {
    const primary = context.signals["ports.listening"].items[0];
    if (primary === undefined) {
      return [];
    }
    return [
      {
        id: "dev-ports-open-browser",
        label: SCHEMA_WIDGET_CONSTANTS.MENU_OPEN_BROWSER,
        icon: "browser",
        onSelect: () => {
          void context.invokeAction({ type: "open_in_chrome", url: primary.url });
        },
      },
      {
        id: "dev-ports-copy-url",
        label: SCHEMA_WIDGET_CONSTANTS.MENU_COPY_URL,
        icon: "copy",
        onSelect: () => {
          void context.invokeAction({ type: "copy_text", text: primary.url });
        },
      },
    ];
  }

  /** 双击卡片空白区时直接打开当前首选监听服务地址。 */
  override handlePrimaryDoubleClick(context: WidgetActionContext): void {
    const primary = context.signals["ports.listening"].items[0];
    if (primary !== undefined) {
      void context.invokeAction({ type: "open_in_chrome", url: primary.url });
    }
  }

  /** 渲染直接铺设在液态玻璃上的本地监听端口列表。 */
  renderBody(context: WidgetRenderContext): ReactNode {
    if (
      context.widget.renderMode !== "schema" ||
      context.widget.spec.template !== this.templateId
    ) {
      return null;
    }
    const { maxItems, showFramework, showProjectLink } = context.widget.spec.config;
    const ports = context.signals["ports.listening"].items.slice(0, maxItems);
    if (ports.length === 0) {
      return (
        <p className="m-0 text-[12px] leading-[16px] sd-text-secondary">
          {SCHEMA_WIDGET_CONSTANTS.EMPTY_PORTS_TEXT}
        </p>
      );
    }
    return (
      <ul className="m-0 flex list-none flex-col gap-0.5 p-0">
        {ports.map((entry) => (
          <DevPortRow
            key={`${entry.port}-${entry.pid}`}
            entry={entry}
            showFramework={showFramework}
            showProjectLink={showProjectLink}
            isEditing={context.isEditing}
            onOpenChrome={(url) => {
              void context.invokeAction({ type: "open_in_chrome", url });
            }}
            onCopyUrl={(url) => {
              void context.invokeAction({ type: "copy_text", text: url });
            }}
          />
        ))}
      </ul>
    );
  }
}
