// 实现无标题栏直接内联编辑并防抖持久化保存的原生速记便签小组件子类。
import type { SizeHint, WidgetInstance } from "@bridge/types";
import {
  BaseWidgetTemplate,
  type WidgetActionContext,
  type WidgetMenuItem,
  type WidgetRenderContext,
} from "@widgets/core/BaseWidgetTemplate";
import { type ReactNode, useEffect, useRef, useState } from "react";
import { SCHEMA_WIDGET_CONSTANTS } from "./constants";

/** 便签内联编辑组件输入属性定义。 */
interface QuickNoteEditorProps {
  ariaLabel: string;
  persistedContent: string;
  placeholder: string;
  monospace: boolean;
  isEditingDesktop: boolean;
  onPersist: (content: string) => Promise<void>;
}

/** 渲染省略冗余微标、支持直接点击编辑与防抖持久化的极简便签小组件模板。 */
export class QuickNoteWidget extends BaseWidgetTemplate {
  readonly templateId = "quick_note" as const;
  override readonly defaultSizeHint: SizeHint = "S";

  /** 便签内容高度自解释，直接省略顶部语义微标。 */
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

  /** 渲染直接铺于玻璃上的无框内联文本编辑器。 */
  renderBody(context: WidgetRenderContext): ReactNode {
    if (
      context.widget.renderMode !== "schema" ||
      context.widget.spec.template !== this.templateId
    ) {
      return null;
    }
    const { placeholder, monospace } = context.widget.spec.config;
    return (
      <QuickNoteEditor
        key={context.widget.id}
        ariaLabel={context.widget.title}
        persistedContent={readPersistedNoteContent(context.widget)}
        placeholder={placeholder}
        monospace={monospace}
        isEditingDesktop={context.isEditing}
        onPersist={(content) => context.updateState({ content })}
      />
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
      className={`sd-note-textarea ${fontClass}`}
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
