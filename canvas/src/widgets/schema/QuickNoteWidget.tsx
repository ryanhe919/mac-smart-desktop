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

/** 暖金顶带与内联编辑区一体化便签视图属性定义。 */
interface QuickNoteSheetProps {
  title: string;
  persistedContent: string;
  placeholder: string;
  monospace: boolean;
  copyable: boolean;
  isEditingDesktop: boolean;
  onPersist: (content: string) => Promise<void>;
  onCopy: (content: string) => Promise<void>;
}

/** 从小组件持久化状态中读取当前便签文本字符串。 */
function readPersistedNoteContent(widget: WidgetInstance): string {
  return typeof widget.state.content === "string" ? widget.state.content : "";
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
}: QuickNoteSheetProps) {
  const [draft, setDraft] = useState<string>(persistedContent);
  const [copied, setCopied] = useState<boolean>(false);
  const lastSavedRef = useRef<string>(persistedContent);
  const saveTimerRef = useRef<number | null>(null);
  const copyTimerRef = useRef<number | null>(null);
  const focusedRef = useRef<boolean>(false);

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
      }
      if (copyTimerRef.current !== null) {
        window.clearTimeout(copyTimerRef.current);
      }
    };
  }, []);

  const commitContent = (nextText: string): void => {
    if (saveTimerRef.current !== null) {
      window.clearTimeout(saveTimerRef.current);
      saveTimerRef.current = null;
    }
    if (nextText === lastSavedRef.current) {
      return;
    }
    lastSavedRef.current = nextText;
    void onPersist(nextText);
  };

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

  const handleCopyClick = (): void => {
    if (draft.length === 0) {
      return;
    }
    void onCopy(draft);
    setCopied(true);
    if (copyTimerRef.current !== null) {
      window.clearTimeout(copyTimerRef.current);
    }
    copyTimerRef.current = window.setTimeout(() => {
      copyTimerRef.current = null;
      setCopied(false);
    }, SCHEMA_WIDGET_CONSTANTS.QUICK_NOTE_COPIED_MS);
  };

  const fontClass = monospace
    ? "sd-mono-tabular text-[12px] leading-[17px]"
    : "text-[12.5px] leading-[18.5px]";

  return (
    <div className="sd-note-sheet">
      <div className="sd-note-header-band">
        <div className="flex min-w-0 items-center gap-1.5">
          <NoteIcon size={13} className="sd-note-band-icon shrink-0" />
          <span className="sd-truncate text-[11px] leading-[14px] font-semibold tracking-[0.02em]">
            {SCHEMA_WIDGET_CONSTANTS.EYEBROW_NOTE}
          </span>
        </div>
        {copyable && draft.length > 0 ? (
          <button
            type="button"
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
          className={`sd-note-textarea sd-note-textarea--warm min-h-0 flex-1 ${fontClass}`}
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
          void context.invokeAction({ type: "copy_text", text: content });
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
      />
    );
  }
}
