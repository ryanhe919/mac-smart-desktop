// 渲染 Smart Prompt Bar 底部无变换热区外层容器、液态玻璃输入胶囊与退场态惰性镜像。
import type { WidgetInstance } from "@bridge/types";
import { GlassPill } from "@design-system/GlassPill";
import { ArchiveIcon, SparklesIcon } from "@design-system/Icons";
import { OverlayHitShell } from "@layout/OverlayHitShell";
import type { RefObject } from "react";
import { CANVAS_CONSTANTS } from "../../constants";
import {
  PromptBarTrailingControls,
  PromptInputForm,
  resolvePromptPlaceholder,
} from "./PromptBarControls";
import { PROMPT_BAR_CONSTANTS } from "./constants";

/** 保存输入条关闭前右侧控制按钮模式用于退场镜像一致渲染。 */
export interface LastDockTrailingSnapshot {
  isHudMode: boolean;
  archivedCount: number;
  isDrawerOpen: boolean;
  targetWidget: WidgetInstance | null;
}

/** 底部 Floating Pill Glass 输入胶囊主体组件属性契约。 */
export interface PromptBarDockPillProps {
  isHudMode: boolean;
  isBarExiting: boolean;
  archivedCount: number;
  isDrawerOpen: boolean;
  targetWidget: WidgetInstance | null;
  trailingSnapshot: LastDockTrailingSnapshot;
  inputRef: RefObject<HTMLInputElement | null>;
  value: string;
  isBusy: boolean;
  onChange: (next: string) => void;
  onClearTarget: () => void;
  onToggleDrawer: () => void;
  onDismissHUD: () => void;
  onSubmitPrompt: () => void;
}

/** 渲染输入条退场期间与激活态右侧按钮对齐的无障碍惰性图标与标签镜像。 */
function ExitingPromptTrailingMirror({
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

/** 渲染输入条退场期间的无障碍惰性文案预览与右侧按钮镜像内容。 */
function ExitingPromptDockContent({
  value,
  trailingSnapshot,
}: {
  value: string;
  trailingSnapshot: LastDockTrailingSnapshot;
}) {
  const previewText =
    value.trim().length > 0 ? value : resolvePromptPlaceholder(trailingSnapshot.targetWidget);
  return (
    <>
      <div className="flex min-w-0 flex-1 items-center gap-2">
        <SparklesIcon size={16} className="shrink-0 text-[var(--sd-accent)]" />
        <span className="sd-prompt-input sd-truncate opacity-70">{previewText}</span>
      </div>
      <ExitingPromptTrailingMirror
        isHudMode={trailingSnapshot.isHudMode}
        archivedCount={trailingSnapshot.archivedCount}
        isDrawerOpen={trailingSnapshot.isDrawerOpen}
      />
    </>
  );
}

/** 渲染输入条激活态的表单、尾端控制按钮与底部流光进度条。 */
function ActivePromptDockContent(props: PromptBarDockPillProps) {
  return (
    <>
      <PromptInputForm
        inputRef={props.inputRef}
        value={props.value}
        isBusy={props.isBusy}
        targetWidget={props.targetWidget}
        onChange={props.onChange}
        onClearTarget={props.onClearTarget}
        onSubmit={(event) => {
          event.preventDefault();
          props.onSubmitPrompt();
        }}
      />
      <PromptBarTrailingControls
        isHudMode={props.isHudMode}
        archivedCount={props.archivedCount}
        isDrawerOpen={props.isDrawerOpen}
        onToggleDrawer={props.onToggleDrawer}
        onDismissHUD={props.onDismissHUD}
        onClearTarget={props.onClearTarget}
      />
      {props.isBusy ? (
        <div className="sd-prompt-progress-track" aria-hidden="true">
          <div className="sd-prompt-progress-fill" />
        </div>
      ) : null}
    </>
  );
}

/** 渲染底部 Floating Pill Glass 输入表单、尾端控制按钮与退场态惰性外壳。 */
export function PromptBarDockPill(props: PromptBarDockPillProps) {
  const { isBarExiting, isBusy } = props;
  const barClassName = isBarExiting
    ? "sd-hud-bar sd-hud-bar--hidden sd-hud-bar--exiting sd-prompt-bar pointer-events-none w-full justify-between gap-2.5"
    : isBusy
      ? "sd-hud-bar sd-hud-bar--visible sd-prompt-bar sd-prompt-bar--busy pointer-events-auto w-full justify-between gap-2.5"
      : "sd-hud-bar sd-hud-bar--visible sd-prompt-bar pointer-events-auto w-full justify-between gap-2.5";

  return (
    <OverlayHitShell
      active={!isBarExiting}
      hitId={PROMPT_BAR_CONSTANTS.HIT_REGION_ID}
      cornerRadius={PROMPT_BAR_CONSTANTS.CORNER_RADIUS_PX}
      glassStyle={PROMPT_BAR_CONSTANTS.GLASS_STYLE}
      className="pointer-events-none w-full"
    >
      <GlassPill
        size="lg"
        hitRegion={false}
        ariaHidden={isBarExiting}
        {...(isBarExiting ? {} : { ariaLabel: PROMPT_BAR_CONSTANTS.BAR_ARIA_LABEL })}
        className={barClassName}
      >
        {isBarExiting ? (
          <ExitingPromptDockContent value={props.value} trailingSnapshot={props.trailingSnapshot} />
        ) : (
          <ActivePromptDockContent {...props} />
        )}
      </GlassPill>
    </OverlayHitShell>
  );
}
