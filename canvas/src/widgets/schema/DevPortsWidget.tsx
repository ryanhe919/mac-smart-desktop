// 实现本地开发服务端口雷达小组件子类，呈现柔和行卡、大号焦点端口与 8 档框架彩色微标签。
import type { DevPortSignalItem, DevPortsSpec, SizeHint, WidgetInstance } from "@bridge/types";
import { CheckIcon, CopyIcon, ExternalLinkIcon, ServerPortIcon } from "@design-system/Icons";
import {
  BaseWidgetTemplate,
  type WidgetActionContext,
  type WidgetMenuItem,
  type WidgetRenderContext,
} from "@widgets/core/BaseWidgetTemplate";
import type { ReactNode } from "react";
import { WidgetEmptyState } from "./WidgetEmptyState";
import { FRAMEWORK_BADGE_RULES, SCHEMA_WIDGET_CONSTANTS, WIDGET_TINT_PALETTE } from "./constants";
import { useTransientFeedback } from "./useTransientFeedback";

/** 渲染本地监听服务端口雷达并响应单击操作或双击在 Chrome 中打开 localhost 地址。 */
export class DevPortsWidget extends BaseWidgetTemplate<DevPortsSpec> {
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

  /** 返回本地服务雷达顶标右侧带呼吸绿点的在线计数胶囊。 */
  override renderEyebrowTrailing(context: WidgetRenderContext): ReactNode {
    const count = context.signals["ports.listening"].items.length;
    const pillClass =
      count > 0
        ? "sd-eyebrow-pill sd-eyebrow-pill--ports sd-mono-tabular"
        : "sd-eyebrow-pill sd-eyebrow-pill--ports-empty sd-mono-tabular";
    const dotClass = count > 0 ? "sd-eyebrow-dot" : "sd-eyebrow-dot sd-eyebrow-dot--idle";

    return (
      <span className={pillClass}>
        <span className={dotClass} aria-hidden="true" />
        <span>
          {count} {SCHEMA_WIDGET_CONSTANTS.PORTS_ONLINE_UNIT}
        </span>
      </span>
    );
  }

  /** 向右键菜单注入针对命中端口在浏览器中打开、复制地址与可选在 iTerm2 中打开服务目录动作。 */
  override getExtraMenuItems(context: WidgetActionContext): WidgetMenuItem[] {
    const target = resolveTargetPort(
      context.signals["ports.listening"].items,
      context.targetItemId,
    );
    if (target === undefined) {
      return [];
    }
    const items: WidgetMenuItem[] = [
      {
        id: SCHEMA_WIDGET_CONSTANTS.MENU_ID_PORTS_OPEN_BROWSER,
        label: SCHEMA_WIDGET_CONSTANTS.MENU_OPEN_BROWSER,
        icon: "browser",
        onSelect: () => {
          void context.invokeAction({ type: "open_in_chrome", url: target.url });
        },
      },
      {
        id: SCHEMA_WIDGET_CONSTANTS.MENU_ID_PORTS_COPY_URL,
        label: SCHEMA_WIDGET_CONSTANTS.MENU_COPY_URL,
        icon: "copy",
        onSelect: () => {
          void context.invokeAction({ type: "copy_text", text: target.url });
        },
      },
    ];
    if (target.cwd !== null) {
      const targetDir = target.cwd;
      items.push({
        id: SCHEMA_WIDGET_CONSTANTS.MENU_ID_PORTS_OPEN_ITERM,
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

  /** 渲染柔和内衬行卡风格的本地监听服务端口列表。 */
  renderBody(context: WidgetRenderContext): ReactNode {
    return this.dispatchWithSpec(context.widget, null, (spec) => {
      const { maxItems, showFramework, showProjectLink } = spec.config;
      const isCompactWidth = context.widget.grid.w <= SCHEMA_WIDGET_CONSTANTS.COMPACT_S_GRID_W;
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
        <ul className="sd-widget-scroll m-0 flex h-full min-h-0 list-none flex-col gap-[5px] overflow-y-auto overflow-x-hidden p-0">
          {ports.map((entry) => (
            <DevPortRow
              key={formatDevPortItemId(entry)}
              entry={entry}
              showFramework={showFramework}
              showProjectLink={showProjectLink && !isCompactWidth}
              isCompactWidth={isCompactWidth}
              isEditing={context.isEditing}
              onOpenChrome={(url) => context.invokeAction({ type: "open_in_chrome", url })}
              onCopyUrl={(url) => context.invokeAction({ type: "copy_text", text: url })}
              {...(context.onNotifyToast === undefined
                ? {}
                : { onNotifyToast: context.onNotifyToast })}
            />
          ))}
        </ul>
      );
    });
  }
}

/** 生成本地监听服务行项的唯一菜单定位与列表键标识。 */
function formatDevPortItemId(entry: DevPortSignalItem): string {
  return `${entry.port}-${entry.pid}`;
}

/** 依据右键命中的端口标识解析目标监听服务，未命中时回退至列表首项。 */
function resolveTargetPort(
  items: readonly DevPortSignalItem[],
  targetItemId?: string,
): DevPortSignalItem | undefined {
  if (targetItemId !== undefined) {
    const matched = items.find((item) => formatDevPortItemId(item) === targetItemId);
    if (matched !== undefined) {
      return matched;
    }
  }
  return items[0];
}

/** 依据监听服务框架或进程名解析 8 档语义彩色微标签修饰后缀。 */
function resolveFrameworkBadgeModifier(framework: string | null, processName: string): string {
  const haystack = `${framework ?? ""} ${processName}`.toLowerCase();
  for (const rule of FRAMEWORK_BADGE_RULES) {
    if (rule.keywords.some((keyword) => haystack.includes(keyword))) {
      return rule.modifier;
    }
  }
  return SCHEMA_WIDGET_CONSTANTS.DEFAULT_FRAMEWORK_BADGE_MODIFIER;
}

/** 渲染单条本机监听服务行右侧的浏览器打开与地址复制操作按钮区。 */
function DevPortRowActions({
  url,
  copied,
  onOpen,
  onCopy,
}: {
  url: string;
  copied: boolean;
  onOpen: () => void;
  onCopy: () => void;
}) {
  const copyBtnClass = copied
    ? "sd-quick-btn sd-quick-btn--copied sd-quick-btn--compact sd-focus-ring"
    : "sd-quick-btn sd-quick-btn--neutral sd-quick-btn--compact sd-focus-ring";
  return (
    <div className="sd-widget-row-actions">
      <button
        type="button"
        className="sd-quick-btn sd-quick-btn--iterm sd-quick-btn--compact sd-focus-ring"
        title={SCHEMA_WIDGET_CONSTANTS.ACTION_OPEN_ARIA}
        aria-label={`${SCHEMA_WIDGET_CONSTANTS.ACTION_OPEN_ARIA} ${url}`}
        onClick={(event) => {
          event.stopPropagation();
          onOpen();
        }}
        onDoubleClick={(event) => event.stopPropagation()}
      >
        <ExternalLinkIcon size={12} />
      </button>
      <button
        type="button"
        data-copied={copied ? "true" : undefined}
        className={copyBtnClass}
        title={SCHEMA_WIDGET_CONSTANTS.ACTION_COPY_ARIA}
        aria-label={`${SCHEMA_WIDGET_CONSTANTS.ACTION_COPY_ARIA} ${url}`}
        onClick={(event) => {
          event.stopPropagation();
          onCopy();
        }}
        onDoubleClick={(event) => event.stopPropagation()}
      >
        {copied ? <CheckIcon size={12} /> : <CopyIcon size={12} />}
      </button>
    </div>
  );
}

/** 渲染单条本机监听服务行左侧的大号焦点端口、框架彩色微标与关联项目名称。 */
function DevPortRowInfo({
  entry,
  showFramework,
  showProjectLink,
  isCompactWidth,
}: {
  entry: DevPortSignalItem;
  showFramework: boolean;
  showProjectLink: boolean;
  isCompactWidth: boolean;
}) {
  const frameworkLabel = entry.framework ?? entry.processName;
  const frameworkModifier = resolveFrameworkBadgeModifier(entry.framework, entry.processName);
  return (
    <div className="flex min-w-0 flex-1 items-center gap-1.5">
      <span className="sd-mono-tabular min-w-[44px] shrink-0 text-[13.5px] leading-[18px] font-semibold sd-text-primary">
        :{entry.port}
      </span>
      {showFramework ? (
        <span
          className={`sd-port-framework-badge sd-port-framework-badge--${frameworkModifier} sd-mono-tabular sd-truncate ${isCompactWidth ? "max-w-[56px]" : "max-w-[84px]"}`}
        >
          {frameworkLabel}
        </span>
      ) : null}
      {showProjectLink ? (
        <span className="sd-truncate min-w-0 flex-1 text-[11px] leading-[14px] sd-text-secondary">
          {entry.projectName ?? entry.processName}
        </span>
      ) : null}
    </div>
  );
}

/** 单条本机监听服务行项组件属性契约。 */
interface DevPortRowProps {
  entry: DevPortSignalItem;
  showFramework: boolean;
  showProjectLink: boolean;
  isCompactWidth: boolean;
  isEditing: boolean;
  onOpenChrome: (url: string) => Promise<unknown>;
  onCopyUrl: (url: string) => Promise<unknown>;
  onNotifyToast?: (message: string) => void;
}

/** 渲染单条本机监听服务柔和内衬行卡、大号焦点端口、语义框架微标签与常态操作按钮。 */
function DevPortRow(props: DevPortRowProps) {
  const { entry, isEditing, onOpenChrome, onCopyUrl, onNotifyToast } = props;
  const { active: copied, trigger: triggerCopied } = useTransientFeedback();
  const handleOpenChrome = (): void => {
    void onOpenChrome(entry.url).then((ok) => {
      if (ok === false) {
        onNotifyToast?.(SCHEMA_WIDGET_CONSTANTS.ACTION_FAILED_TOAST);
      }
    });
  };
  const handleCopy = (): void => {
    void onCopyUrl(entry.url).then((ok) => {
      if (ok === false) {
        onNotifyToast?.(SCHEMA_WIDGET_CONSTANTS.COPY_FAILED_TOAST);
        return;
      }
      triggerCopied();
    });
  };
  return (
    <li
      data-port={String(entry.port)}
      data-menu-item-id={formatDevPortItemId(entry)}
      className="sd-port-row"
      onDoubleClick={(event) => {
        if (isEditing) {
          return;
        }
        event.stopPropagation();
        handleOpenChrome();
      }}
    >
      <DevPortRowInfo
        entry={entry}
        showFramework={props.showFramework}
        showProjectLink={props.showProjectLink}
        isCompactWidth={props.isCompactWidth}
      />
      <DevPortRowActions
        url={entry.url}
        copied={copied}
        onOpen={handleOpenChrome}
        onCopy={handleCopy}
      />
    </li>
  );
}
