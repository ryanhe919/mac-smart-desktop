// 实现临时收件浮岛小组件子类，支持分类渐变徽标、双形态自适应卡片与 Quick Look 预览。
import type { InboxDockSpec, InboxSignalItem, SizeHint, WidgetInstance } from "@bridge/types";
import {
  CheckIcon,
  CopyIcon,
  DocumentFileIcon,
  FinderIcon,
  GenericFileIcon,
  ImageFileIcon,
  InboxIcon,
} from "@design-system/Icons";
import {
  BaseWidgetTemplate,
  type WidgetActionContext,
  type WidgetMenuItem,
  type WidgetRenderContext,
} from "@widgets/core/BaseWidgetTemplate";
import type { ReactNode } from "react";
import { WidgetEmptyState } from "./WidgetEmptyState";
import { SCHEMA_WIDGET_CONSTANTS, WIDGET_TINT_PALETTE } from "./constants";
import { useTransientFeedback } from "./useTransientFeedback";

/** 最近文件芯片分类视觉样式类型。 */
type InboxChipCategory = "screenshot" | "pdf" | "generic";

/** 渲染近期下载与截图临时收件浮岛并支持窄方砖与宽卡双形态自适应布局。 */
export class InboxDockWidget extends BaseWidgetTemplate<InboxDockSpec> {
  readonly templateId = "inbox_dock" as const;
  override readonly defaultSizeHint: SizeHint = "S";

  /** 按模板配置的文件分类筛选当前可见的最近收件文件列表。 */
  private selectInboxItems(context: WidgetActionContext): InboxSignalItem[] {
    return this.dispatchWithSpec(context.widget, [], (spec) =>
      context.signals["inbox.recent"].items.filter((item) => spec.config.kinds.includes(item.kind)),
    );
  }

  /** 返回最近文件模块 Sky Coral 液态玻璃微染色。 */
  override getGlassTintHex(): string {
    return WIDGET_TINT_PALETTE.INBOX_DOCK;
  }

  /** 返回最近文件模块 Sky Coral 强调主色。 */
  override getAccentHex(): string {
    return WIDGET_TINT_PALETTE.INBOX_DOCK;
  }

  /** 返回收件浮岛极轻 11px 语义微标文案。 */
  override getEyebrowLabel(_widget: WidgetInstance): string {
    return SCHEMA_WIDGET_CONSTANTS.EYEBROW_INBOX;
  }

  /** 返回收件浮岛语义微标左侧天蓝收件箱图标。 */
  override renderEyebrowIcon(): ReactNode {
    return <InboxIcon size={12} className="sd-eyebrow-icon-inbox shrink-0" />;
  }

  /** 返回收件浮岛顶标右侧最近文件数量微标。 */
  override renderEyebrowTrailing(context: WidgetRenderContext): ReactNode {
    const count = this.selectInboxItems(context).length;
    if (count === 0) {
      return null;
    }
    return (
      <span className="sd-eyebrow-pill sd-eyebrow-pill--inbox sd-mono-tabular">
        {count} {SCHEMA_WIDGET_CONSTANTS.INBOX_COUNT_UNIT}
      </span>
    );
  }

  /** 向右键菜单注入针对命中文件的快速预览、在 Finder 中显示与复制文件路径动作。 */
  override getExtraMenuItems(context: WidgetActionContext): WidgetMenuItem[] {
    const target = resolveTargetInboxItem(this.selectInboxItems(context), context.targetItemId);
    if (target === undefined) {
      return [];
    }
    return [
      {
        id: SCHEMA_WIDGET_CONSTANTS.MENU_ID_INBOX_QUICK_LOOK,
        label: SCHEMA_WIDGET_CONSTANTS.MENU_QUICK_LOOK,
        icon: "eye",
        onSelect: () => {
          void context.invokeAction({ type: "quick_look_file", filePath: target.path });
        },
      },
      {
        id: SCHEMA_WIDGET_CONSTANTS.MENU_ID_INBOX_REVEAL_FINDER,
        label: SCHEMA_WIDGET_CONSTANTS.MENU_REVEAL_FINDER,
        icon: "finder",
        onSelect: () => {
          void context.invokeAction({ type: "reveal_in_finder", filePath: target.path });
        },
      },
      {
        id: SCHEMA_WIDGET_CONSTANTS.MENU_ID_INBOX_COPY_PATH,
        label: SCHEMA_WIDGET_CONSTANTS.MENU_COPY_PATH,
        icon: "copy",
        onSelect: () => {
          void context.invokeAction({ type: "copy_text", text: target.path });
        },
      },
    ];
  }

  /** 双击收件浮岛空白区时快速预览当前可见分类下的最新文件。 */
  override handlePrimaryDoubleClick(context: WidgetActionContext): void {
    const first = this.selectInboxItems(context)[0];
    if (first !== undefined) {
      void context.invokeAction({ type: "quick_look_file", filePath: first.path });
    }
  }

  /** 渲染富媒体内衬卡列表并根据网格宽度自适应窄方砖或宽卡操作形态。 */
  renderBody(context: WidgetRenderContext): ReactNode {
    return this.dispatchWithSpec(context.widget, null, (spec) => {
      const isNarrow = context.widget.grid.w <= SCHEMA_WIDGET_CONSTANTS.INBOX_NARROW_GRID_W;
      const limit = isNarrow
        ? Math.min(spec.config.maxItems, SCHEMA_WIDGET_CONSTANTS.INBOX_NARROW_MAX_ITEMS)
        : spec.config.maxItems;
      const filtered = context.signals["inbox.recent"].items
        .filter((item) => spec.config.kinds.includes(item.kind))
        .slice(0, limit);
      if (filtered.length === 0) {
        return (
          <WidgetEmptyState
            icon={<InboxIcon size={18} className="sd-eyebrow-icon-inbox opacity-65" />}
            title={SCHEMA_WIDGET_CONSTANTS.EMPTY_INBOX_TEXT}
            hint={SCHEMA_WIDGET_CONSTANTS.EMPTY_INBOX_HINT}
          />
        );
      }
      return (
        <ul className="sd-widget-scroll m-0 flex h-full min-h-0 list-none flex-col gap-[5px] overflow-y-auto overflow-x-hidden p-0">
          {filtered.map((item) => (
            <InboxFileRow
              key={item.id}
              item={item}
              isNarrow={isNarrow}
              isEditing={context.isEditing}
              onQuickLook={(filePath) =>
                context.invokeAction({ type: "quick_look_file", filePath })
              }
              onRevealFinder={(filePath) =>
                context.invokeAction({ type: "reveal_in_finder", filePath })
              }
              onCopyPath={(filePath) => context.invokeAction({ type: "copy_text", text: filePath })}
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

/** 将文件字节数格式化为紧凑等宽可读体积文案。 */
function formatFileSize(bytes: number): string {
  if (bytes >= SCHEMA_WIDGET_CONSTANTS.BYTES_PER_MB) {
    return `${(bytes / SCHEMA_WIDGET_CONSTANTS.BYTES_PER_MB).toFixed(1)} MB`;
  }
  return `${Math.max(1, Math.round(bytes / SCHEMA_WIDGET_CONSTANTS.BYTES_PER_KB))} KB`;
}

/** 将文件扩展名与体积组合为紧凑大写等宽元信息文案。 */
function formatFileMeta(item: InboxSignalItem): string {
  const ext =
    item.fileExtension.trim().toUpperCase() || SCHEMA_WIDGET_CONSTANTS.DEFAULT_FILE_EXT_LABEL;
  return `${ext}${SCHEMA_WIDGET_CONSTANTS.PROJECT_BADGE_SEPARATOR}${formatFileSize(item.sizeBytes)}`;
}

/** 依据文件来源与扩展名判定彩色渐变徽标分类。 */
function resolveInboxChipCategory(item: InboxSignalItem): InboxChipCategory {
  if (item.kind === "screenshot") {
    return "screenshot";
  }
  if (item.fileExtension.toLowerCase() === SCHEMA_WIDGET_CONSTANTS.PDF_FILE_EXTENSION) {
    return "pdf";
  }
  return "generic";
}

/** 依据文件分类渲染对应的 13px 白色线性图标。 */
function renderInboxChipIcon(category: InboxChipCategory): ReactNode {
  switch (category) {
    case "screenshot":
      return <ImageFileIcon size={13} />;
    case "pdf":
      return <DocumentFileIcon size={13} />;
    case "generic":
      return <GenericFileIcon size={13} />;
  }
}

/** 依据右键命中的文件标识解析目标收件项，未命中时回退至列表首项。 */
function resolveTargetInboxItem(
  items: readonly InboxSignalItem[],
  targetItemId?: string,
): InboxSignalItem | undefined {
  if (targetItemId !== undefined) {
    const matched = items.find((item) => item.id === targetItemId);
    if (matched !== undefined) {
      return matched;
    }
  }
  return items[0];
}

/** 渲染单条收件文件行右侧的 Finder 定位与一键复制路径操作按钮区。 */
function InboxRowActions({
  itemName,
  isNarrow,
  copied,
  onReveal,
  onCopy,
}: {
  itemName: string;
  isNarrow: boolean;
  copied: boolean;
  onReveal: () => void;
  onCopy: () => void;
}) {
  const actionsClass = isNarrow ? "sd-inbox-hover-dock" : "sd-widget-row-actions";
  const btnSizeClass = isNarrow ? "sd-quick-btn--compact" : "";
  const copyToneClass = copied ? "sd-quick-btn--copied" : "sd-quick-btn--neutral";
  return (
    <div className={actionsClass}>
      <button
        type="button"
        className={`sd-quick-btn sd-quick-btn--inbox ${btnSizeClass} sd-focus-ring`}
        title={SCHEMA_WIDGET_CONSTANTS.ACTION_FINDER_LABEL}
        aria-label={`${SCHEMA_WIDGET_CONSTANTS.ACTION_FINDER_ARIA} ${itemName}`}
        onClick={(event) => {
          event.stopPropagation();
          onReveal();
        }}
        onDoubleClick={(event) => event.stopPropagation()}
      >
        <FinderIcon size={12} />
      </button>
      <button
        type="button"
        data-copied={copied ? "true" : undefined}
        className={`sd-quick-btn ${copyToneClass} ${btnSizeClass} sd-focus-ring`}
        title={SCHEMA_WIDGET_CONSTANTS.ACTION_COPY_ARIA}
        aria-label={`${SCHEMA_WIDGET_CONSTANTS.ACTION_COPY_ARIA} ${itemName}`}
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

/** 渲染单条收件文件行左侧可点击 Quick Look 预览的文件芯片与扩展名元信息。 */
function InboxRowLeadButton({
  item,
  onQuickLook,
}: {
  item: InboxSignalItem;
  onQuickLook: () => void;
}) {
  const chipCategory = resolveInboxChipCategory(item);
  return (
    <button
      type="button"
      className="flex min-w-0 flex-1 cursor-pointer items-center gap-2 border-0 bg-transparent p-0 text-left sd-focus-ring"
      title={SCHEMA_WIDGET_CONSTANTS.ACTION_QUICK_LOOK_ARIA}
      aria-label={`${SCHEMA_WIDGET_CONSTANTS.ACTION_QUICK_LOOK_ARIA} ${item.name}`}
      onClick={(event) => {
        event.stopPropagation();
        onQuickLook();
      }}
      onDoubleClick={(event) => event.stopPropagation()}
    >
      <span className={`sd-inbox-chip sd-inbox-chip--${chipCategory}`} aria-hidden="true">
        {renderInboxChipIcon(chipCategory)}
      </span>
      <span className="flex min-w-0 flex-1 flex-col gap-0.5">
        <span className="sd-truncate text-[12px] leading-[15px] font-semibold sd-text-primary">
          {item.name}
        </span>
        <span className="sd-truncate sd-mono-tabular text-[10px] leading-[13px] sd-text-secondary">
          {formatFileMeta(item)}
        </span>
      </span>
    </button>
  );
}

/** 单条近期收件文件内衬卡组件属性契约。 */
interface InboxFileRowProps {
  item: InboxSignalItem;
  isNarrow: boolean;
  isEditing: boolean;
  onQuickLook: (filePath: string) => Promise<unknown>;
  onRevealFinder: (filePath: string) => Promise<unknown>;
  onCopyPath: (filePath: string) => Promise<unknown>;
  onNotifyToast?: (message: string) => void;
}

/** 渲染单条近期下载或截图富媒体内衬卡与自适应操作按钮区。 */
function InboxFileRow(props: InboxFileRowProps) {
  const { item, isNarrow, isEditing, onQuickLook, onRevealFinder, onCopyPath, onNotifyToast } =
    props;
  const { active: copied, trigger: triggerCopied } = useTransientFeedback();
  const cardClass = isNarrow ? "sd-inbox-card sd-inbox-card--narrow" : "sd-inbox-card";
  const runAction = (actionPromise: Promise<unknown>): void => {
    void actionPromise.then((ok) => {
      if (ok === false) {
        onNotifyToast?.(SCHEMA_WIDGET_CONSTANTS.ACTION_FAILED_TOAST);
      }
    });
  };
  const handleCopyPath = (): void => {
    void onCopyPath(item.path).then((ok) => {
      if (ok === false) {
        onNotifyToast?.(SCHEMA_WIDGET_CONSTANTS.COPY_FAILED_TOAST);
        return;
      }
      triggerCopied();
    });
  };
  return (
    <li
      data-inbox-id={item.id}
      data-menu-item-id={item.id}
      className={cardClass}
      onDoubleClick={(event) => {
        if (isEditing) {
          return;
        }
        event.stopPropagation();
        runAction(onQuickLook(item.path));
      }}
    >
      <InboxRowLeadButton item={item} onQuickLook={() => runAction(onQuickLook(item.path))} />
      <InboxRowActions
        itemName={item.name}
        isNarrow={isNarrow}
        copied={copied}
        onReveal={() => runAction(onRevealFinder(item.path))}
        onCopy={handleCopyPath}
      />
    </li>
  );
}
