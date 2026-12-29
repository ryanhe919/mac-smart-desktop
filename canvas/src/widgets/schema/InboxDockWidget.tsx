// 实现临时收件浮岛小组件子类，支持双击 Quick Look 预览与右键或悬浮 Finder 定位。
import type { InboxSignalItem, SizeHint, WidgetInstance } from "@bridge/types";
import { CopyIcon, FinderIcon, InboxIcon } from "@design-system/Icons";
import {
  BaseWidgetTemplate,
  type WidgetActionContext,
  type WidgetMenuItem,
  type WidgetRenderContext,
} from "@widgets/core/BaseWidgetTemplate";
import type { ReactNode } from "react";
import { SCHEMA_WIDGET_CONSTANTS } from "./constants";

/** 将文件字节数格式化为紧凑等宽可读体积文案。 */
function formatFileSize(bytes: number): string {
  if (bytes >= SCHEMA_WIDGET_CONSTANTS.BYTES_PER_MB) {
    return `${(bytes / SCHEMA_WIDGET_CONSTANTS.BYTES_PER_MB).toFixed(1)} MB`;
  }
  return `${Math.max(1, Math.round(bytes / SCHEMA_WIDGET_CONSTANTS.BYTES_PER_KB))} KB`;
}

/** 渲染单条近期下载或截图无边框行项及悬浮定位与复制按钮。 */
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
      <span className="sd-truncate min-w-0 flex-1 text-[12px] leading-[16px] sd-text-primary">
        {item.name}
      </span>
      <div className="sd-widget-row-meta">
        <span className="sd-mono-tabular text-[11px] leading-[14px] sd-text-secondary">
          {formatFileSize(item.sizeBytes)}
        </span>
      </div>
      <div className="sd-widget-row-actions">
        <button
          type="button"
          className="sd-row-action-btn sd-focus-ring"
          aria-label={`${SCHEMA_WIDGET_CONSTANTS.ACTION_FINDER_ARIA} ${item.name}`}
          onClick={(event) => {
            event.stopPropagation();
            onRevealFinder(item.path);
          }}
        >
          <FinderIcon size={12} />
        </button>
        <button
          type="button"
          className="sd-row-action-btn sd-focus-ring"
          aria-label={`${SCHEMA_WIDGET_CONSTANTS.ACTION_COPY_ARIA} ${item.name}`}
          onClick={(event) => {
            event.stopPropagation();
            onCopyPath(item.path);
          }}
        >
          <CopyIcon size={12} />
        </button>
      </div>
    </li>
  );
}

/** 渲染近期下载与截图临时收件浮岛并响应双击 Quick Look 预览与 Finder 定位。 */
export class InboxDockWidget extends BaseWidgetTemplate {
  readonly templateId = "inbox_dock" as const;
  override readonly defaultSizeHint: SizeHint = "S";

  /** 返回收件浮岛极轻 11px 语义微标文案。 */
  override getEyebrowLabel(_widget: WidgetInstance): string {
    return SCHEMA_WIDGET_CONSTANTS.EYEBROW_INBOX;
  }

  /** 返回收件浮岛语义微标左侧收件箱图标。 */
  override renderEyebrowIcon(): ReactNode {
    return <InboxIcon size={12} className="shrink-0 sd-text-secondary" />;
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
        <p className="m-0 text-[12px] leading-[16px] sd-text-secondary">
          {SCHEMA_WIDGET_CONSTANTS.EMPTY_INBOX_TEXT}
        </p>
      );
    }
    return (
      <ul className="m-0 flex list-none flex-col gap-0.5 p-0">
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
