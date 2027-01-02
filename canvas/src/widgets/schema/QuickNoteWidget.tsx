// 实现仿原生 macOS Notes 暖金渐变顶带与暖色内衬编辑区的速记便签小组件子类。
import type { SizeHint, WidgetInstance } from "@bridge/types";
import { CheckIcon, CopyIcon, NoteIcon } from "@design-system/Icons";
import {
  BaseWidgetTemplate,
  type WidgetActionContext,
  type WidgetMenuItem,
  type WidgetRenderContext,
} from "@widgets/core/BaseWidgetTemplate";
import { type ReactNode, useEffect, useRef, useState } from "react";
import { SCHEMA_WIDGET_CONSTANTS, WIDGET_TINT_PALETTE } from "./constants";
import { useTransientFeedback } from "./useTransientFeedback";

/** 暖金顶带与内联编辑区一体化便签视图属性定义。 */
interface QuickNoteSheetProps {
  title: string;
  persistedContent: string;
  placeholder: string;
  monospace: boolean;
  copyable: boolean;
  isEditingDesktop: boolean;
  onPersist: (content: string) => Promise<unknown>;
  onCopy: (content: string) => Promise<unknown>;
  onToggleCollapse?: () => void;
  onNotifyToast?: (message: string) => void;
}

/** 从小组件持久化状态中读取当前便签文本字符串。 */
function readPersistedNoteContent(widget: WidgetInstance): string {
  return typeof widget.state.content === "string" ? widget.state.content : "";
}

/** 管理速记便签草稿、400ms 防抖落盘、失败回滚与卸载前挂起保存冲刷的 Hook。 */
function useQuickNoteDraft(
  persistedContent: string,
  onPersist: (content: string) => Promise<unknown>,
  onNotifyToast?: (message: string) => void,
) {
  const [draft, setDraft] = useState<string>(persistedContent);
  const draftRef = useRef<string>(persistedContent);
  draftRef.current = draft;
  const lastSavedRef = useRef<string>(persistedContent);
  const saveTimerRef = useRef<number | null>(null);
  const focusedRef = useRef<boolean>(false);
  const onPersistRef = useRef(onPersist);
  onPersistRef.current = onPersist;
  const onNotifyToastRef = useRef(onNotifyToast);
  onNotifyToastRef.current = onNotifyToast;

  const commitContent = (nextText: string): void => {
    if (saveTimerRef.current !== null) {
      window.clearTimeout(saveTimerRef.current);
      saveTimerRef.current = null;
    }
    if (nextText === lastSavedRef.current) {
      return;
    }
    const prevSaved = lastSavedRef.current;
    lastSavedRef.current = nextText;
    void onPersistRef.current(nextText).then((ok) => {
      if (ok === false) {
        lastSavedRef.current = prevSaved;
        onNotifyToastRef.current?.(SCHEMA_WIDGET_CONSTANTS.NOTE_SAVE_FAILED_TOAST);
      }
    });
  };

  useEffect(() => {
    lastSavedRef.current = persistedContent;
    if (!focusedRef.current) {
      setDraft(persistedContent);
    }
  }, [persistedContent]);

  useEffect(() => {
    return () => {
      if (saveTimerRef.current !== null) {
        window.clearTimeout(saveTimerRef.current);
        saveTimerRef.current = null;
      }
      if (draftRef.current !== lastSavedRef.current) {
        void onPersistRef.current(draftRef.current);
      }
    };
  }, []);

  const handleChange = (nextText: string): void => {
    setDraft(nextText);
    if (saveTimerRef.current !== null) {
      window.clearTimeout(saveTimerRef.current);
    }
    saveTimerRef.current = window.setTimeout(() => {
      saveTimerRef.current = null;
      commitContent(nextText);
    }, SCHEMA_WIDGET_CONSTANTS.QUICK_NOTE_SAVE_DEBOUNCE_MS);
  };

  return { draft, focusedRef, commitContent, handleChange };
}

/** 渲染带暖金渐变顶带、一键复制按钮与极轻暖色内衬编辑区的速记便签页。 */
function QuickNoteSheet({
  title,
  persistedContent,
  placeholder,
  monospace,
  copyable,
  isEditingDesktop,
  onPersist,
  onCopy,
  onToggleCollapse,
  onNotifyToast,
}: QuickNoteSheetProps) {
  const { draft, focusedRef, commitContent, handleChange } = useQuickNoteDraft(
    persistedContent,
    onPersist,
    onNotifyToast,
  );
  const { active: copied, trigger: triggerCopied } = useTransientFeedback();
  const displayTitle = title.trim().length > 0 ? title : SCHEMA_WIDGET_CONSTANTS.EYEBROW_NOTE;

  const handleCopyClick = (): void => {
    if (draft.length === 0) {
      return;
    }
    void onCopy(draft).then((ok) => {
      if (ok === false) {
        onNotifyToast?.(SCHEMA_WIDGET_CONSTANTS.COPY_FAILED_TOAST);
        return;
      }
      triggerCopied();
    });
  };

  const fontClass = monospace
    ? "sd-mono-tabular text-[12px] leading-[17px]"
    : "text-[12.5px] leading-[18.5px]";

  return (
    <div className="sd-note-sheet">
      <div
        className="sd-note-header-band"
        onDoubleClick={(event) => {
          if (!isEditingDesktop && onToggleCollapse !== undefined) {
            event.stopPropagation();
            onToggleCollapse();
          }
        }}
      >
        <div className="flex min-w-0 items-center gap-1.5">
          <NoteIcon size={13} className="sd-note-band-icon shrink-0" />
          <span className="sd-truncate text-[11px] leading-[14px] font-semibold tracking-[0.02em]">
            {displayTitle}
          </span>
        </div>
        {copyable && draft.length > 0 ? (
          <button
            type="button"
            data-copied={copied ? "true" : undefined}
            className={
              copied
                ? "sd-note-copy-btn sd-note-copy-btn--copied sd-focus-ring"
                : "sd-note-copy-btn sd-focus-ring"
            }
            title={SCHEMA_WIDGET_CONSTANTS.MENU_COPY_NOTE}
            aria-label={SCHEMA_WIDGET_CONSTANTS.MENU_COPY_NOTE}
            onClick={(event) => {
              event.stopPropagation();
              handleCopyClick();
            }}
            onDoubleClick={(event) => event.stopPropagation()}
          >
            {copied ? <CheckIcon size={11} /> : <CopyIcon size={11} />}
          </button>
        ) : null}
      </div>
      <div className="sd-note-body-inset">
        <textarea
          aria-label={title}
          className={`sd-note-textarea sd-note-textarea--warm sd-widget-scroll min-h-0 flex-1 ${fontClass}`}
          value={draft}
          placeholder={placeholder}
          readOnly={isEditingDesktop}
          spellCheck={false}
          onFocus={() => {
            focusedRef.current = true;
          }}
          onBlur={() => {
            focusedRef.current = false;
            commitContent(draft);
          }}
          onChange={(event) => handleChange(event.target.value)}
        />
      </div>
    </div>
  );
}

/** 渲染暖琥珀金微染与 Notes 风格暖金顶带的速记便签模板子类。 */
export class QuickNoteWidget extends BaseWidgetTemplate {
  readonly templateId = "quick_note" as const;
  override readonly defaultSizeHint: SizeHint = "S";

  /** 返回快捷便签 Warm Amber Gold 液态玻璃微染色。 */
  override getGlassTintHex(): string {
    return WIDGET_TINT_PALETTE.QUICK_NOTE;
  }

  /** 返回快捷便签 Warm Amber Gold 强调主色。 */
  override getAccentHex(): string {
    return WIDGET_TINT_PALETTE.QUICK_NOTE;
  }

  /** 便签由内部暖金顶带承载标题标识，省略宿主层默认顶标避免重复。 */
  override getEyebrowLabel(_widget: WidgetInstance): string | null {
    return null;
  }

  /** 返回供迷你胶囊折叠态展示的暖琥珀金便签图标。 */
  override renderEyebrowIcon(): ReactNode {
    return <NoteIcon size={12} className="sd-note-eyebrow-icon shrink-0" />;
  }

  /** 快捷便签采用全出血暖金顶带与正文区布局，豁免外层宿主卡片内边距。 */
  override isFullBleed(): boolean {
    return true;
  }

  /** 按配置向右键菜单注入一键复制便签内容动作。 */
  override getExtraMenuItems(context: WidgetActionContext): WidgetMenuItem[] {
    if (
      context.widget.renderMode !== "schema" ||
      context.widget.spec.template !== this.templateId
    ) {
      return [];
    }
    const content = readPersistedNoteContent(context.widget);
    if (!context.widget.spec.config.copyable || content.length === 0) {
      return [];
    }
    return [
      {
        id: "quick-note-copy",
        label: SCHEMA_WIDGET_CONSTANTS.MENU_COPY_NOTE,
        icon: "copy",
        onSelect: () => {
          void context.invokeAction({ type: "copy_text", text: content }).then((ok) => {
            if (ok === false) {
              context.onNotifyToast?.(SCHEMA_WIDGET_CONSTANTS.COPY_FAILED_TOAST);
            }
          });
        },
      },
    ];
  }

  /** 渲染暖金顶带与暖色内衬无框内联便签页。 */
  renderBody(context: WidgetRenderContext): ReactNode {
    if (
      context.widget.renderMode !== "schema" ||
      context.widget.spec.template !== this.templateId
    ) {
      return null;
    }
    const { placeholder, monospace, copyable } = context.widget.spec.config;
    return (
      <QuickNoteSheet
        key={context.widget.id}
        title={context.widget.title}
        persistedContent={readPersistedNoteContent(context.widget)}
        placeholder={placeholder}
        monospace={monospace}
        copyable={copyable}
        isEditingDesktop={context.isEditing}
        onPersist={(content) => context.updateState({ content })}
        onCopy={(content) => context.invokeAction({ type: "copy_text", text: content })}
        {...(context.onToggleCollapse === undefined
          ? {}
          : { onToggleCollapse: context.onToggleCollapse })}
        {...(context.onNotifyToast === undefined ? {} : { onNotifyToast: context.onNotifyToast })}
      />
    );
  }
}
