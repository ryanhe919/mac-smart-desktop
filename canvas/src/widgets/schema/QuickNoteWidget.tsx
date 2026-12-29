// 实现暖琥珀金柔染、顶部微光细饰条且支持单击内联编辑防抖保存的速记便签子类。
import type { SizeHint, WidgetInstance } from "@bridge/types";
import { NoteIcon } from "@design-system/Icons";
import {
  BaseWidgetTemplate,
  type WidgetActionContext,
  type WidgetMenuItem,
  type WidgetRenderContext,
} from "@widgets/core/BaseWidgetTemplate";
import { type ReactNode, useEffect, useRef, useState } from "react";
import { SCHEMA_WIDGET_CONSTANTS, WIDGET_TINT_PALETTE } from "./constants";

/** 便签内联编辑组件输入属性定义。 */
interface QuickNoteEditorProps {
  ariaLabel: string;
  persistedContent: string;
  placeholder: string;
  monospace: boolean;
  isEditingDesktop: boolean;
  onPersist: (content: string) => Promise<void>;
}

/** 渲染暖金微染、顶部 2px 微光细饰条与直接点击编辑防抖持久化的极简便签模板。 */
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

  /** 便签内容高度自解释，省略宿主层标准顶标而由主体承载暖金细饰条与极轻微标。 */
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

  /** 渲染顶部 2px 暖金微光细饰条、极轻微标与直接铺于玻璃上的无框内联编辑器。 */
  renderBody(context: WidgetRenderContext): ReactNode {
    if (
      context.widget.renderMode !== "schema" ||
      context.widget.spec.template !== this.templateId
    ) {
      return null;
    }
    const { placeholder, monospace } = context.widget.spec.config;
    return (
      <div className="flex h-full min-h-0 flex-col gap-1.5">
        <div aria-hidden="true" className="sd-note-accent-bar shrink-0" />
        <div className="flex shrink-0 items-center gap-1 text-[11px] leading-[14px] font-semibold tracking-[0.02em] sd-text-secondary">
          <NoteIcon size={12} className="sd-note-eyebrow-icon shrink-0" />
          <span className="sd-truncate">{SCHEMA_WIDGET_CONSTANTS.EYEBROW_NOTE}</span>
        </div>
        <QuickNoteEditor
          key={context.widget.id}
          ariaLabel={context.widget.title}
          persistedContent={readPersistedNoteContent(context.widget)}
          placeholder={placeholder}
          monospace={monospace}
          isEditingDesktop={context.isEditing}
          onPersist={(content) => context.updateState({ content })}
        />
      </div>
    );
  }
}

/** 从小组件持久化状态中读取当前便签文本字符串。 */
function readPersistedNoteContent(widget: WidgetInstance): string {
  return typeof widget.state.content === "string" ? widget.state.content : "";
}

/** 渲染铺设在透明玻璃上的极简内联文本域并在失焦或 400ms 防抖后自动持久化。 */
function QuickNoteEditor({
  ariaLabel,
  persistedContent,
  placeholder,
  monospace,
  isEditingDesktop,
  onPersist,
}: QuickNoteEditorProps) {
  const [draft, setDraft] = useState<string>(persistedContent);
  const lastSavedRef = useRef<string>(persistedContent);
  const timerRef = useRef<number | null>(null);
  const focusedRef = useRef<boolean>(false);

  useEffect(() => {
    lastSavedRef.current = persistedContent;
    if (!focusedRef.current) {
      setDraft(persistedContent);
    }
  }, [persistedContent]);

  useEffect(() => {
    return () => {
      if (timerRef.current !== null) {
        window.clearTimeout(timerRef.current);
      }
    };
  }, []);

  const commitContent = (nextText: string): void => {
    if (timerRef.current !== null) {
      window.clearTimeout(timerRef.current);
      timerRef.current = null;
    }
    if (nextText === lastSavedRef.current) {
      return;
    }
    lastSavedRef.current = nextText;
    void onPersist(nextText);
  };

  const handleChange = (nextText: string): void => {
    setDraft(nextText);
    if (timerRef.current !== null) {
      window.clearTimeout(timerRef.current);
    }
    timerRef.current = window.setTimeout(() => {
      timerRef.current = null;
      commitContent(nextText);
    }, SCHEMA_WIDGET_CONSTANTS.QUICK_NOTE_SAVE_DEBOUNCE_MS);
  };

  const fontClass = monospace
    ? "sd-mono-tabular text-[12px] leading-[17px]"
    : "text-[13px] leading-[19px]";

  return (
    <textarea
      aria-label={ariaLabel}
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
  );
}
