// 渲染 Apple Floating Pill Glass 风格的 Smart Prompt Bar，支持一句话新建、组件原位微调与审校反馈。
import type { PlannerStatusPayload, WidgetInstance } from "@bridge/types";
import { GlassPill } from "@design-system/GlassPill";
import { ArchiveIcon, CloseIcon, RefreshIcon, SparklesIcon } from "@design-system/Icons";
import {
  type FormEvent,
  type KeyboardEvent,
  type MouseEvent,
  type RefObject,
  useCallback,
  useEffect,
  useRef,
  useState,
} from "react";
import { CANVAS_CONSTANTS } from "../../constants";
import { PromptStatusPill, usePromptStatusVisible } from "./PromptStatusPill";
import { PROMPT_BAR_CONSTANTS, PROMPT_SUGGESTIONS } from "./constants";

/** Smart Prompt Bar 智能需求输入条组件属性契约。 */
export interface SmartPromptBarProps {
  isHudMode: boolean;
  targetWidget: WidgetInstance | null;
  plannerStatus: PlannerStatusPayload;
  isSubmitting: boolean;
  errorMessage: string | null;
  archivedCount: number;
  isDrawerOpen: boolean;
  onSubmitPrompt: (prompt: string, targetWidgetId?: string) => Promise<boolean>;
  onClearTarget: () => void;
  onToggleDrawer: () => void;
  onDismissHUD: () => void;
}

/** 根据微调目标与原需求文案计算当前输入框展示的占位提示。 */
function resolvePlaceholder(targetWidget: WidgetInstance | null): string {
  if (targetWidget === null) {
    return PROMPT_BAR_CONSTANTS.DEFAULT_PLACEHOLDER;
  }
  const previousPrompt = targetWidget.userPrompt?.trim();
  if (previousPrompt !== undefined && previousPrompt.length > 0) {
    return `${PROMPT_BAR_CONSTANTS.TWEAK_PLACEHOLDER_PREFIX}${previousPrompt}${PROMPT_BAR_CONSTANTS.TWEAK_PLACEHOLDER_SUFFIX}`;
  }
  return PROMPT_BAR_CONSTANTS.TWEAK_FALLBACK_PLACEHOLDER;
}

/** 渲染规划失败时的脱敏错误反馈条与一键重试按钮。 */
function PromptErrorBanner({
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

/** 渲染 HUD 新建模式下用于快速填充示例需求的建议芯片行。 */
function PromptSuggestionRow({ onSelect }: { onSelect: (prompt: string) => void }) {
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

/** 智能需求输入表单子组件属性契约。 */
interface PromptInputFormProps {
  inputRef: RefObject<HTMLInputElement | null>;
  value: string;
  isBusy: boolean;
  targetWidget: WidgetInstance | null;
  onChange: (next: string) => void;
  onClearTarget: () => void;
  onSubmit: (event: FormEvent<HTMLFormElement>) => void;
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
function PromptInputForm({
  inputRef,
  value,
  isBusy,
  targetWidget,
  onChange,
  onClearTarget,
  onSubmit,
}: PromptInputFormProps) {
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
        placeholder={resolvePlaceholder(targetWidget)}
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
function PromptBarTrailingControls({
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

/** 记录最近一次提交的需求文本与目标组件编号，供错误重试按钮安全复用。 */
interface LastPromptAttempt {
  prompt: string;
  targetWidgetId: string | null;
}

/** 在输入条处于激活态期间持续确保输入光标稳定落入需求文本框。 */
function usePromptAutoFocus(
  inputRef: RefObject<HTMLInputElement | null>,
  focusKey: string | null,
): void {
  useEffect(() => {
    if (focusKey === null) {
      return;
    }
    const focusInput = (): void => {
      inputRef.current?.focus();
    };
    focusInput();
    const frameId = window.requestAnimationFrame(focusInput);
    window.addEventListener("focus", focusInput);
    return () => {
      window.cancelAnimationFrame(frameId);
      window.removeEventListener("focus", focusInput);
    };
  }, [inputRef, focusKey]);
}

/** 渲染 HUD 模式底部或右键微调呼出的 Floating Pill Glass 智能需求输入条。 */
export function SmartPromptBar(props: SmartPromptBarProps) {
  const { isHudMode, targetWidget, plannerStatus, isSubmitting, errorMessage } = props;
  const inputRef = useRef<HTMLInputElement | null>(null);
  const [value, setValue] = useState<string>("");
  const [lastAttempt, setLastAttempt] = useState<LastPromptAttempt | null>(null);
  const isBusy =
    isSubmitting || plannerStatus.state === "thinking" || plannerStatus.state === "generating";
  const showStatusPill = usePromptStatusVisible(plannerStatus, isSubmitting);
  const activeError =
    errorMessage ??
    (plannerStatus.state === "error"
      ? (plannerStatus.message ?? PROMPT_BAR_CONSTANTS.STATUS_ERROR_FALLBACK)
      : null);
  const currentTargetId = targetWidget?.id ?? null;
  const focusKey =
    isHudMode || currentTargetId !== null ? `${String(isHudMode)}:${currentTargetId ?? ""}` : null;
  const canRetry =
    lastAttempt !== null &&
    lastAttempt.prompt.length > 0 &&
    lastAttempt.targetWidgetId === currentTargetId;

  usePromptAutoFocus(inputRef, focusKey);

  const executeSubmit = useCallback(
    async (promptText: string): Promise<void> => {
      const normalized = promptText.trim();
      if (normalized.length === 0 || isBusy) {
        return;
      }
      setLastAttempt({ prompt: normalized, targetWidgetId: currentTargetId });
      const ok = await props.onSubmitPrompt(normalized, targetWidget?.id);
      if (ok) {
        setValue("");
      }
    },
    [isBusy, props.onSubmitPrompt, targetWidget?.id, currentTargetId],
  );

  const barClassName = isBusy
    ? "sd-hud-bar sd-hud-bar--visible sd-prompt-bar sd-prompt-bar--busy pointer-events-auto w-full justify-between gap-2.5"
    : "sd-hud-bar sd-hud-bar--visible sd-prompt-bar pointer-events-auto w-full justify-between gap-2.5";

  return (
    <div className="pointer-events-none flex w-full max-w-[680px] flex-col items-center gap-2.5">
      {showStatusPill ? (
        <PromptStatusPill plannerStatus={plannerStatus} isSubmitting={isSubmitting} />
      ) : activeError !== null ? (
        <PromptErrorBanner
          errorText={activeError}
          canRetry={canRetry}
          onRetry={() => {
            if (lastAttempt !== null) {
              void executeSubmit(lastAttempt.prompt);
            }
          }}
        />
      ) : isHudMode && targetWidget === null ? (
        <PromptSuggestionRow
          onSelect={(promptText) => {
            setValue(promptText);
            inputRef.current?.focus();
          }}
        />
      ) : null}
      <GlassPill
        size="lg"
        hitRegion={true}
        hitId={PROMPT_BAR_CONSTANTS.HIT_REGION_ID}
        cornerRadius={PROMPT_BAR_CONSTANTS.CORNER_RADIUS_PX}
        glassStyle={PROMPT_BAR_CONSTANTS.GLASS_STYLE}
        ariaLabel={PROMPT_BAR_CONSTANTS.BAR_ARIA_LABEL}
        className={barClassName}
      >
        <PromptInputForm
          inputRef={inputRef}
          value={value}
          isBusy={isBusy}
          targetWidget={targetWidget}
          onChange={setValue}
          onClearTarget={props.onClearTarget}
          onSubmit={(event) => {
            event.preventDefault();
            void executeSubmit(value);
          }}
        />
        <PromptBarTrailingControls
          isHudMode={isHudMode}
          archivedCount={props.archivedCount}
          isDrawerOpen={props.isDrawerOpen}
          onToggleDrawer={props.onToggleDrawer}
          onDismissHUD={props.onDismissHUD}
          onClearTarget={props.onClearTarget}
        />
        {isBusy ? (
          <div className="sd-prompt-progress-track" aria-hidden="true">
            <div className="sd-prompt-progress-fill" />
          </div>
        ) : null}
      </GlassPill>
    </div>
  );
}
