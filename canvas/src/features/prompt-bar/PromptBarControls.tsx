// 封装 Smart Prompt Bar 的错误提示条、多意图建议芯片、重展胶囊、微调标签与尾端控制按钮子组件。
import type { WidgetInstance } from "@bridge/types";
import { GlassPill } from "@design-system/GlassPill";
import { ArchiveIcon, CloseIcon, RefreshIcon, SparklesIcon } from "@design-system/Icons";
import type { FormEvent, RefObject } from "react";
import { CANVAS_CONSTANTS } from "../../constants";
import { ASSISTANT_THREAD_CONSTANTS, PROMPT_BAR_CONSTANTS, PROMPT_SUGGESTIONS } from "./constants";

/** 根据微调目标与原需求文案计算当前输入框展示的占位提示。 */
export function resolvePromptPlaceholder(targetWidget: WidgetInstance | null): string {
  if (targetWidget === null) {
    return PROMPT_BAR_CONSTANTS.DEFAULT_PLACEHOLDER;
  }
  const previousPrompt = targetWidget.userPrompt?.trim();
  if (previousPrompt !== undefined && previousPrompt.length > 0) {
    return `${PROMPT_BAR_CONSTANTS.TWEAK_PLACEHOLDER_PREFIX}${previousPrompt}${PROMPT_BAR_CONSTANTS.TWEAK_PLACEHOLDER_SUFFIX}`;
  }
  return PROMPT_BAR_CONSTANTS.TWEAK_FALLBACK_PLACEHOLDER;
}

/** 渲染失败时的脱敏错误反馈条与一键重试按钮。 */
export function PromptErrorBanner({
  errorText,
  canRetry,
  onRetry,
}: {
  errorText: string;
  canRetry: boolean;
  onRetry: () => void;
}) {
  return (
    <div
      role="alert"
      data-hit-region="true"
      data-hit-id={PROMPT_BAR_CONSTANTS.ERROR_HIT_REGION_ID}
      data-corner-radius={String(PROMPT_BAR_CONSTANTS.ERROR_CORNER_RADIUS_PX)}
      data-glass-style={PROMPT_BAR_CONSTANTS.GLASS_STYLE}
      className="sd-prompt-error-banner pointer-events-auto"
    >
      <span className="sd-truncate text-[12px] leading-[16px]">{errorText}</span>
      {canRetry ? (
        <button
          type="button"
          aria-label={PROMPT_BAR_CONSTANTS.RETRY_ARIA_LABEL}
          className="sd-prompt-retry-btn sd-focus-ring"
          onClick={onRetry}
        >
          <RefreshIcon size={12} />
          <span>{PROMPT_BAR_CONSTANTS.RETRY_LABEL}</span>
        </button>
      ) : null}
    </div>
  );
}

/** 渲染 HUD 默认态用于快速填充多意图示例指令的 4 枚建议芯片行。 */
export function PromptSuggestionRow({ onSelect }: { onSelect: (prompt: string) => void }) {
  return (
    <div className="pointer-events-auto flex flex-wrap items-center justify-center gap-1.5">
      {PROMPT_SUGGESTIONS.map((item) => (
        <GlassPill
          key={item.id}
          size="sm"
          tone="default"
          ariaLabel={`${PROMPT_BAR_CONSTANTS.SUGGESTION_ARIA_PREFIX}${item.label}`}
          title={item.prompt}
          className="sd-prompt-suggestion-chip"
          onClick={() => onSelect(item.prompt)}
        >
          <span>{item.label}</span>
        </GlassPill>
      ))}
    </div>
  );
}

/** 渲染对话流被收起但保留会话记录时的一键重展轻胶囊。 */
export function ExpandAssistantPill({ count, onExpand }: { count: number; onExpand: () => void }) {
  return (
    <GlassPill
      size="sm"
      tone="default"
      hitRegion={true}
      hitId={ASSISTANT_THREAD_CONSTANTS.EXPAND_HIT_REGION_ID}
      cornerRadius={PROMPT_BAR_CONSTANTS.CORNER_RADIUS_PX}
      glassStyle={PROMPT_BAR_CONSTANTS.GLASS_STYLE}
      ariaLabel={ASSISTANT_THREAD_CONSTANTS.EXPAND_ARIA_LABEL}
      className="sd-assistant-expand-pill pointer-events-auto"
      onClick={onExpand}
    >
      <SparklesIcon size={12} className="shrink-0 text-[var(--sd-accent)]" />
      <span className="sd-tabular">
        {ASSISTANT_THREAD_CONSTANTS.EXPAND_LABEL_PREFIX}
        {count}
        {ASSISTANT_THREAD_CONSTANTS.EXPAND_LABEL_SUFFIX}
      </span>
    </GlassPill>
  );
}

/** 渲染输入条左侧的彩色微调目标胶囊标签与取消微调按钮。 */
function PromptTweakTargetChip({ title, onClear }: { title: string; onClear: () => void }) {
  return (
    <span className="sd-prompt-tweak-chip">
      <span className="sd-truncate max-w-[140px]">
        {PROMPT_BAR_CONSTANTS.TWEAK_CHIP_PREFIX}
        {title}
      </span>
      <button
        type="button"
        aria-label={PROMPT_BAR_CONSTANTS.TWEAK_CLEAR_ARIA_LABEL}
        className="sd-prompt-tweak-clear sd-focus-ring"
        onClick={onClear}
      >
        <CloseIcon size={10} />
      </button>
    </span>
  );
}

/** 渲染智能需求文本输入框、微调目标标签与发送胶囊按钮表单。 */
export function PromptInputForm({
  inputRef,
  value,
  isBusy,
  targetWidget,
  onChange,
  onClearTarget,
  onSubmit,
}: {
  inputRef: RefObject<HTMLInputElement | null>;
  value: string;
  isBusy: boolean;
  targetWidget: WidgetInstance | null;
  onChange: (next: string) => void;
  onClearTarget: () => void;
  onSubmit: (event: FormEvent<HTMLFormElement>) => void;
}) {
  const submitLabel = isBusy
    ? PROMPT_BAR_CONSTANTS.SUBMIT_BUSY_LABEL
    : targetWidget !== null
      ? PROMPT_BAR_CONSTANTS.SUBMIT_TWEAK_LABEL
      : PROMPT_BAR_CONSTANTS.SUBMIT_CREATE_LABEL;
  const submitDisabled = value.trim().length === 0 || isBusy;

  return (
    <form className="flex min-w-0 flex-1 items-center gap-2" onSubmit={onSubmit}>
      <SparklesIcon size={16} className="shrink-0 text-[var(--sd-accent)]" />
      {targetWidget !== null ? (
        <PromptTweakTargetChip title={targetWidget.title} onClear={onClearTarget} />
      ) : null}
      <input
        ref={inputRef}
        type="text"
        value={value}
        maxLength={PROMPT_BAR_CONSTANTS.MAX_PROMPT_LENGTH}
        disabled={isBusy}
        aria-label={PROMPT_BAR_CONSTANTS.INPUT_ARIA_LABEL}
        placeholder={resolvePromptPlaceholder(targetWidget)}
        className="sd-prompt-input"
        onChange={(event) => onChange(event.target.value)}
      />
      <button
        type="submit"
        disabled={submitDisabled}
        aria-label={PROMPT_BAR_CONSTANTS.SUBMIT_ARIA_LABEL}
        className="sd-glass-pill sd-glass-pill--interactive sd-pill-accent-solid sd-focus-ring min-h-[32px] shrink-0 px-3.5 text-[12px] leading-[16px] font-medium disabled:cursor-not-allowed disabled:opacity-45"
      >
        {submitLabel}
      </button>
    </form>
  );
}

/** 渲染 HUD 态抽屉与返回桌面胶囊或桌面微调态取消胶囊。 */
export function PromptBarTrailingControls({
  isHudMode,
  archivedCount,
  isDrawerOpen,
  onToggleDrawer,
  onDismissHUD,
  onClearTarget,
}: {
  isHudMode: boolean;
  archivedCount: number;
  isDrawerOpen: boolean;
  onToggleDrawer: () => void;
  onDismissHUD: () => void;
  onClearTarget: () => void;
}) {
  if (!isHudMode) {
    return (
      <GlassPill
        size="md"
        tone="default"
        ariaLabel={PROMPT_BAR_CONSTANTS.CANCEL_ARIA_LABEL}
        className="min-h-[32px] shrink-0 px-3"
        onClick={onClearTarget}
      >
        <span>{PROMPT_BAR_CONSTANTS.CANCEL_LABEL}</span>
        <span className="sd-mono-tabular text-[11px] opacity-80">Esc</span>
      </GlassPill>
    );
  }
  return (
    <div className="flex shrink-0 items-center gap-1.5">
      <GlassPill
        size="md"
        tone={isDrawerOpen ? "accent" : "default"}
        ariaLabel={CANVAS_CONSTANTS.HUD_DRAWER_ARIA_LABEL}
        ariaPressed={isDrawerOpen}
        className="min-h-[32px] shrink-0 px-3"
        onClick={onToggleDrawer}
      >
        <ArchiveIcon size={13} />
        <span>{CANVAS_CONSTANTS.HUD_DRAWER_LABEL}</span>
        {archivedCount > 0 ? (
          <span className="sd-mono-tabular text-[11px] opacity-80">({archivedCount})</span>
        ) : null}
      </GlassPill>
      <GlassPill
        size="md"
        tone="default"
        ariaLabel={CANVAS_CONSTANTS.HUD_DISMISS_LABEL}
        className="min-h-[32px] shrink-0 px-3"
        onClick={onDismissHUD}
      >
        <span>{CANVAS_CONSTANTS.HUD_DISMISS_LABEL}</span>
        <span className="sd-mono-tabular text-[11px] opacity-80">Esc</span>
      </GlassPill>
    </div>
  );
}
