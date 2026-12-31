// 封装 Smart Prompt Bar 的错误提示条、多意图建议芯片、重展胶囊、微调标签与尾端控制按钮子组件。
import type { PlannerStatusPayload, WidgetInstance } from "@bridge/types";
import { GlassPill } from "@design-system/GlassPill";
import { ArchiveIcon, CloseIcon, RefreshIcon, SparklesIcon } from "@design-system/Icons";
import type { FormEvent, KeyboardEvent, MouseEvent, RefObject } from "react";
import { CANVAS_CONSTANTS } from "../../constants";
import { PromptStatusPill } from "./PromptStatusPill";
import {
  ASSISTANT_THREAD_CONSTANTS,
  PROMPT_BAR_CONSTANTS,
  PROMPT_SUGGESTIONS,
  type PromptSuggestionItem,
} from "./constants";

/** 智能需求输入表单子组件属性契约。 */
export interface PromptInputFormProps {
  inputRef: RefObject<HTMLInputElement | null>;
  value: string;
  isBusy: boolean;
  targetWidget: WidgetInstance | null;
  onChange: (next: string) => void;
  onClearTarget: () => void;
  onSubmit: (event: FormEvent<HTMLFormElement>) => void;
}

/** 底部输入条右侧尾端控制按钮子组件属性契约。 */
export interface PromptBarTrailingControlsProps {
  isHudMode: boolean;
  archivedCount: number;
  isDrawerOpen: boolean;
  onToggleDrawer: () => void;
  onDismissHUD: () => void;
  onClearTarget: () => void;
}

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
      <span className="sd-truncate text-[12px] leading-[16px]" title={errorText}>
        {errorText}
      </span>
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

/** 渲染 HUD 默认态用于快速填充动态或兜底创意指令的 4 枚建议芯片行。 */
export function PromptSuggestionRow({
  suggestions = PROMPT_SUGGESTIONS,
  onSelect,
}: {
  suggestions?: readonly PromptSuggestionItem[];
  onSelect: (prompt: string) => void;
}) {
  return (
    <div className="pointer-events-auto flex flex-wrap items-center justify-center gap-1.5">
      {suggestions.map((item) => (
        <GlassPill
          key={item.id}
          size="sm"
          tone="default"
          ariaLabel={`${PROMPT_BAR_CONSTANTS.SUGGESTION_ARIA_PREFIX}${item.label}`}
          title={item.prompt}
          className="sd-prompt-suggestion-chip"
          onClick={() => onSelect(item.prompt)}
        >
          <span className="sd-truncate">{item.label}</span>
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

/** 点击表单非按钮空白区域时主动将输入光标拉入文本框。 */
function focusPromptInputOnBlankClick(
  event: MouseEvent<HTMLFormElement>,
  inputRef: RefObject<HTMLInputElement | null>,
): void {
  const target = event.target;
  if (
    target instanceof Element &&
    target.closest(PROMPT_BAR_CONSTANTS.FORM_IGNORE_FOCUS_SELECTOR) !== null
  ) {
    return;
  }
  inputRef.current?.focus();
}

/** 表单容器自身响应键盘事件时将焦点同步转入输入框。 */
function focusPromptInputOnFormKeyDown(
  event: KeyboardEvent<HTMLFormElement>,
  inputRef: RefObject<HTMLInputElement | null>,
): void {
  if (event.target === event.currentTarget) {
    inputRef.current?.focus();
  }
}

/** 渲染智能需求文本输入框、微调目标标签与发送胶囊按钮表单。 */
export function PromptInputForm(props: PromptInputFormProps) {
  const { inputRef, value, isBusy, targetWidget, onChange, onClearTarget, onSubmit } = props;
  const submitLabel = isBusy
    ? PROMPT_BAR_CONSTANTS.SUBMIT_BUSY_LABEL
    : targetWidget !== null
      ? PROMPT_BAR_CONSTANTS.SUBMIT_TWEAK_LABEL
      : PROMPT_BAR_CONSTANTS.SUBMIT_CREATE_LABEL;
  const submitDisabled = value.trim().length === 0 || isBusy;

  return (
    <form
      className="flex min-w-0 flex-1 items-center gap-2"
      onClick={(event) => focusPromptInputOnBlankClick(event, inputRef)}
      onKeyDown={(event) => focusPromptInputOnFormKeyDown(event, inputRef)}
      onSubmit={onSubmit}
    >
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
        className="sd-glass-pill sd-glass-pill--interactive sd-pill-accent-solid sd-prompt-submit-btn sd-focus-ring min-h-[32px] shrink-0 px-3.5 text-[12px] leading-[16px] font-semibold disabled:cursor-not-allowed disabled:opacity-45"
      >
        {submitLabel}
      </button>
    </form>
  );
}

/** 渲染 HUD 态抽屉与返回桌面胶囊或桌面微调态取消胶囊。 */
export function PromptBarTrailingControls(props: PromptBarTrailingControlsProps) {
  const { isHudMode, archivedCount, isDrawerOpen, onToggleDrawer, onDismissHUD, onClearTarget } =
    props;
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

/** 渲染输入条退场期间与激活态右侧按钮对齐的无障碍惰性图标与标签镜像。 */
export function ExitingPromptTrailingMirror({
  isHudMode,
  archivedCount,
  isDrawerOpen,
}: {
  isHudMode: boolean;
  archivedCount: number;
  isDrawerOpen: boolean;
}) {
  const pillBase =
    "sd-glass-pill inline-flex min-h-[32px] shrink-0 items-center justify-center gap-1.5 px-3 text-[12px] leading-[16px] font-medium";
  const drawerClass = isDrawerOpen ? `${pillBase} sd-pill-accent-tint` : pillBase;
  return (
    <div className="flex shrink-0 items-center gap-1.5">
      <span className="sd-glass-pill sd-pill-accent-solid sd-prompt-submit-btn inline-flex min-h-[32px] shrink-0 items-center justify-center px-3.5 text-[12px] leading-[16px] font-semibold opacity-45">
        {PROMPT_BAR_CONSTANTS.SUBMIT_CREATE_LABEL}
      </span>
      {isHudMode ? (
        <>
          <span className={drawerClass}>
            <ArchiveIcon size={13} />
            <span>{CANVAS_CONSTANTS.HUD_DRAWER_LABEL}</span>
            {archivedCount > 0 ? (
              <span className="sd-mono-tabular text-[11px] opacity-80">({archivedCount})</span>
            ) : null}
          </span>
          <span className={pillBase}>
            <span>{CANVAS_CONSTANTS.HUD_DISMISS_LABEL}</span>
            <span className="sd-mono-tabular text-[11px] opacity-80">Esc</span>
          </span>
        </>
      ) : (
        <span className={pillBase}>
          <span>{PROMPT_BAR_CONSTANTS.CANCEL_LABEL}</span>
          <span className="sd-mono-tabular text-[11px] opacity-80">Esc</span>
        </span>
      )}
    </div>
  );
}

/** 对话流未展开时输入条上方辅助槽位子组件属性契约。 */
export interface PromptBarSecondarySlotProps {
  isBarExiting: boolean;
  showCollapsedStatus: boolean;
  collapsedStatusPayload: PlannerStatusPayload;
  isStatusSubmitting: boolean;
  activeError: string | null;
  canRetry: boolean;
  assistantMessageCount: number;
  isHudMode: boolean;
  hasTargetWidget: boolean;
  suggestions?: readonly PromptSuggestionItem[];
  onExpandAssistant: () => void;
  onRetry: () => void;
  onSelectSuggestion: (promptText: string) => void;
}

/** 渲染对话流未展开时输入条上方的辅助状态胶囊、错误条、重展入口或建议芯片行。 */
export function PromptBarSecondarySlot(props: PromptBarSecondarySlotProps) {
  if (props.isBarExiting) {
    return null;
  }
  if (props.showCollapsedStatus) {
    return (
      <PromptStatusPill
        plannerStatus={props.collapsedStatusPayload}
        isSubmitting={props.isStatusSubmitting}
      />
    );
  }
  if (props.activeError !== null) {
    return (
      <PromptErrorBanner
        errorText={props.activeError}
        canRetry={props.canRetry}
        onRetry={props.onRetry}
      />
    );
  }
  if (props.assistantMessageCount > 0) {
    return (
      <ExpandAssistantPill count={props.assistantMessageCount} onExpand={props.onExpandAssistant} />
    );
  }
  if (props.isHudMode && !props.hasTargetWidget) {
    return (
      <PromptSuggestionRow
        {...(props.suggestions === undefined ? {} : { suggestions: props.suggestions })}
        onSelect={props.onSelectSuggestion}
      />
    );
  }
  return null;
}
