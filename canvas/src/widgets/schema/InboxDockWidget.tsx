// 实现临时收件浮岛小组件子类，支持按类型着色文件芯片、常态可见快捷操作与 Quick Look 预览。
import type { InboxSignalItem, SizeHint, WidgetInstance } from "@bridge/types";
import {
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

/** 最近文件芯片分类视觉样式类型。 */
type InboxChipCategory = "screenshot" | "pdf" | "generic";

/** 渲染近期下载与截图临时收件浮岛并响应芯片单击/行双击 Quick Look 与 Finder 定位。 */
export class InboxDockWidget extends BaseWidgetTemplate {
  readonly templateId = "inbox_dock" as const;
  override readonly defaultSizeHint: SizeHint = "S";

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

  /** 向右键菜单注入在 Finder 中显示与复制文件路径动作。 */
  override getExtraMenuItems(context: WidgetActionContext): WidgetMenuItem[] {
    const first = context.signals["inbox.recent"].items[0];
    if (first === undefined) {
      return [];
    }
    return [
      {
        id: "inbox-reveal-finder",
        label: SCHEMA_WIDGET_CONSTANTS.MENU_REVEAL_FINDER,
        icon: "finder",
        onSelect: () => {
          void context.invokeAction({ type: "reveal_in_finder", filePath: first.path });
        },
      },
      {
        id: "inbox-copy-path",
        label: SCHEMA_WIDGET_CONSTANTS.MENU_COPY_PATH,
        icon: "copy",
        onSelect: () => {
          void context.invokeAction({ type: "copy_text", text: first.path });
        },
      },
    ];
  }

  /** 双击收件浮岛空白区时快速预览最新文件。 */
  override handlePrimaryDoubleClick(context: WidgetActionContext): void {
    const first = context.signals["inbox.recent"].items[0];
    if (first !== undefined) {
      void context.invokeAction({ type: "quick_look_file", filePath: first.path });
    }
  }

  /** 渲染直接铺设在液态玻璃上的近期下载与截图列表。 */
  renderBody(context: WidgetRenderContext): ReactNode {
    if (
      context.widget.renderMode !== "schema" ||
      context.widget.spec.template !== this.templateId
    ) {
      return null;
    }
    const { maxItems, kinds } = context.widget.spec.config;
    const filtered = context.signals["inbox.recent"].items
      .filter((item) => kinds.includes(item.kind))
      .slice(0, maxItems);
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
      <ul className="sd-widget-scroll m-0 flex h-full min-h-0 list-none flex-col gap-0.5 overflow-y-auto overflow-x-hidden p-0">
        {filtered.map((item) => (
          <InboxFileRow
            key={item.id}
            item={item}
            isEditing={context.isEditing}
            onQuickLook={(filePath) => {
              void context.invokeAction({ type: "quick_look_file", filePath });
            }}
            onRevealFinder={(filePath) => {
              void context.invokeAction({ type: "reveal_in_finder", filePath });
            }}
            onCopyPath={(filePath) => {
              void context.invokeAction({ type: "copy_text", text: filePath });
            }}
          />
        ))}
      </ul>
    );
  }
}

/** 将文件字节数格式化为紧凑等宽可读体积文案。 */
function formatFileSize(bytes: number): string {
  if (bytes >= SCHEMA_WIDGET_CONSTANTS.BYTES_PER_MB) {
    return `${(bytes / SCHEMA_WIDGET_CONSTANTS.BYTES_PER_MB).toFixed(1)} MB`;
  }
  return `${Math.max(1, Math.round(bytes / SCHEMA_WIDGET_CONSTANTS.BYTES_PER_KB))} KB`;
}

/** 依据文件来源与扩展名判定彩色芯片分类。 */
function resolveInboxChipCategory(item: InboxSignalItem): InboxChipCategory {
  if (item.kind === "screenshot") {
    return "screenshot";
  }
  if (item.fileExtension.toLowerCase() === SCHEMA_WIDGET_CONSTANTS.PDF_FILE_EXTENSION) {
    return "pdf";
  }
  return "generic";
}

/** 依据文件分类渲染对应的 13px 线性图标。 */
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

/** 渲染单条近期下载或截图无边框行项、分类彩色文件芯片与常态可单击操作按钮。 */
function InboxFileRow({
  item,
  isEditing,
  onQuickLook,
  onRevealFinder,
  onCopyPath,
}: {
  item: InboxSignalItem;
  isEditing: boolean;
  onQuickLook: (filePath: string) => void;
  onRevealFinder: (filePath: string) => void;
  onCopyPath: (filePath: string) => void;
}) {
  const chipCategory = resolveInboxChipCategory(item);
  return (
    <li
      data-inbox-id={item.id}
      className="sd-widget-row"
      onDoubleClick={(event) => {
        if (isEditing) {
          return;
        }
        event.stopPropagation();
        onQuickLook(item.path);
      }}
    >
      <div className="flex min-w-0 flex-1 items-center gap-2">
        <button
          type="button"
          className={`sd-inbox-chip sd-inbox-chip--${chipCategory} sd-focus-ring`}
          title={SCHEMA_WIDGET_CONSTANTS.ACTION_QUICK_LOOK_ARIA}
          aria-label={`${SCHEMA_WIDGET_CONSTANTS.ACTION_QUICK_LOOK_ARIA} ${item.name}`}
          onClick={(event) => {
            event.stopPropagation();
            onQuickLook(item.path);
          }}
          onDoubleClick={(event) => event.stopPropagation()}
        >
          {renderInboxChipIcon(chipCategory)}
        </button>
        <span className="sd-truncate min-w-0 flex-1 text-[12px] leading-[16px] sd-text-primary">
          {item.name}
        </span>
      </div>
      <div className="sd-widget-row-meta">
        <span className="sd-mono-tabular text-[11px] leading-[14px] sd-text-secondary">
          {formatFileSize(item.sizeBytes)}
        </span>
      </div>
      <div className="sd-widget-row-actions">
        <button
          type="button"
          className="sd-quick-btn sd-quick-btn--inbox sd-focus-ring"
          title={SCHEMA_WIDGET_CONSTANTS.ACTION_FINDER_LABEL}
          aria-label={`${SCHEMA_WIDGET_CONSTANTS.ACTION_FINDER_ARIA} ${item.name}`}
          onClick={(event) => {
            event.stopPropagation();
            onRevealFinder(item.path);
          }}
          onDoubleClick={(event) => event.stopPropagation()}
        >
          <FinderIcon size={12} />
        </button>
        <button
          type="button"
          className="sd-quick-btn sd-quick-btn--neutral sd-focus-ring"
          title={SCHEMA_WIDGET_CONSTANTS.ACTION_COPY_ARIA}
          aria-label={`${SCHEMA_WIDGET_CONSTANTS.ACTION_COPY_ARIA} ${item.name}`}
          onClick={(event) => {
            event.stopPropagation();
            onCopyPath(item.path);
          }}
          onDoubleClick={(event) => event.stopPropagation()}
        >
          <CopyIcon size={12} />
        </button>
      </div>
    </li>
  );
}
