// 实现本地开发服务端口雷达小组件子类，呈现翡翠绿呼吸点、彩色框架微标签与常态可见操作按钮。
import type { DevPortSignalItem, SizeHint, WidgetInstance } from "@bridge/types";
import { CopyIcon, ExternalLinkIcon, ServerPortIcon } from "@design-system/Icons";
import {
  BaseWidgetTemplate,
  type WidgetActionContext,
  type WidgetMenuItem,
  type WidgetRenderContext,
} from "@widgets/core/BaseWidgetTemplate";
import type { ReactNode } from "react";
import { WidgetEmptyState } from "./WidgetEmptyState";
import { SCHEMA_WIDGET_CONSTANTS, WIDGET_TINT_PALETTE } from "./constants";

/** 渲染单条本机监听服务端口行项、翡翠动态呼吸点与常态可单击操作按钮。 */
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
        <span className="sd-port-dot" aria-hidden="true" />
        <span className="sd-mono-tabular shrink-0 text-[12px] leading-[16px] font-medium sd-text-primary">
          :{entry.port}
        </span>
        {showFramework ? (
          <span className="sd-port-framework-badge sd-mono-tabular sd-truncate max-w-[78px]">
            {entry.framework ?? entry.processName}
          </span>
        ) : null}
        {showProjectLink ? (
          <span className="sd-truncate min-w-0 flex-1 text-[11px] leading-[14px] sd-text-secondary">
            {entry.projectName ?? entry.processName}
          </span>
        ) : null}
      </div>
      <div className="sd-widget-row-actions">
        <button
          type="button"
          className="sd-quick-btn sd-quick-btn--iterm sd-focus-ring"
          title={SCHEMA_WIDGET_CONSTANTS.ACTION_OPEN_ARIA}
          aria-label={`${SCHEMA_WIDGET_CONSTANTS.ACTION_OPEN_ARIA} ${entry.url}`}
          onClick={(event) => {
            event.stopPropagation();
            onOpenChrome(entry.url);
          }}
          onDoubleClick={(event) => event.stopPropagation()}
        >
          <ExternalLinkIcon size={12} />
        </button>
        <button
          type="button"
          className="sd-quick-btn sd-quick-btn--neutral sd-focus-ring"
          title={SCHEMA_WIDGET_CONSTANTS.ACTION_COPY_ARIA}
          aria-label={`${SCHEMA_WIDGET_CONSTANTS.ACTION_COPY_ARIA} ${entry.url}`}
          onClick={(event) => {
            event.stopPropagation();
            onCopyUrl(entry.url);
          }}
          onDoubleClick={(event) => event.stopPropagation()}
        >
          <CopyIcon size={12} />
        </button>
      </div>
    </li>
  );
}

/** 渲染本地监听服务端口雷达并响应单击操作或双击在 Chrome 中打开 localhost 地址。 */
export class DevPortsWidget extends BaseWidgetTemplate {
  readonly templateId = "dev_ports" as const;
  override readonly defaultSizeHint: SizeHint = "M";

  /** 返回本地端口模块 Emerald Mint 液态玻璃微染色。 */
  override getGlassTintHex(): string {
    return WIDGET_TINT_PALETTE.DEV_PORTS;
  }

  /** 返回本地端口模块 Emerald Mint 强调主色。 */
  override getAccentHex(): string {
    return WIDGET_TINT_PALETTE.DEV_PORTS;
  }

  /** 返回本地服务雷达极轻 11px 语义微标文案。 */
  override getEyebrowLabel(_widget: WidgetInstance): string {
    return SCHEMA_WIDGET_CONSTANTS.EYEBROW_PORTS;
  }

  /** 返回本地服务雷达语义微标左侧翡翠绿射频雷达图标。 */
  override renderEyebrowIcon(): ReactNode {
    return <ServerPortIcon size={12} className="sd-eyebrow-icon-ports shrink-0" />;
  }

  /** 向右键菜单注入在浏览器中打开、复制地址与可选在 iTerm2 中打开服务目录动作。 */
  override getExtraMenuItems(context: WidgetActionContext): WidgetMenuItem[] {
    const primary = context.signals["ports.listening"].items[0];
    if (primary === undefined) {
      return [];
    }
    const items: WidgetMenuItem[] = [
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
    if (primary.cwd !== null) {
      const targetDir = primary.cwd;
      items.push({
        id: "dev-ports-open-iterm",
        label: SCHEMA_WIDGET_CONSTANTS.MENU_OPEN_ITERM,
        icon: "terminal",
        onSelect: () => {
          void context.invokeAction({ type: "open_in_iterm2", directoryPath: targetDir });
        },
      });
    }
    return items;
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
        <WidgetEmptyState
          icon={<ServerPortIcon size={18} className="sd-eyebrow-icon-ports opacity-65" />}
          title={SCHEMA_WIDGET_CONSTANTS.EMPTY_PORTS_TEXT}
          hint={SCHEMA_WIDGET_CONSTANTS.EMPTY_PORTS_HINT}
        />
      );
    }
    return (
      <ul className="sd-widget-scroll m-0 flex h-full min-h-0 list-none flex-col gap-0.5 overflow-y-auto overflow-x-hidden p-0">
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
