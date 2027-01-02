// 在 AI 触发 Rust 插件新建或增量重编期间渲染桌面 5 阶段锻造骨架卡（Ghost Forge Card）与实时秒表。
import type { GridConfig, GridRect, WidgetInstance } from "@bridge/types";
import { PROMPT_BAR_CONSTANTS, RUST_FORGE_STAGES } from "@features/prompt-bar/constants";
import { useEffect, useState } from "react";
import { LAYOUT_CONSTANTS } from "./constants";
import { findNearestFreeRect, findNearestFreeRectAvoidingCenter } from "./gridGeometry";

/** 桌面 Rust 插件锻造骨架卡组件属性契约。 */
export interface GhostForgeCardProps {
  activeMessage: string | null;
  grid: GridConfig;
  widgets: readonly WidgetInstance[];
  reducedMotion: boolean;
}

/** 根据当前进度描述文本推断 Rust 插件 5 阶段锻造所处的步骤序号（1..5）。 */
export function resolveRustForgeStep(message: string | null): number {
  const lowered = (message ?? "").toLowerCase();
  for (let i = RUST_FORGE_STAGES.length - 1; i >= 0; i -= 1) {
    const stage = RUST_FORGE_STAGES[i];
    if (stage?.keywords.some((kw) => lowered.includes(kw))) {
      return stage.step;
    }
  }
  return 1;
}

/** 为锻造骨架卡在整张网格内优先右轨且避开中央呼吸区寻找真空闲 4×2 网格槽位。 */
function findGhostForgeSlot(grid: GridConfig, widgets: readonly WidgetInstance[]): GridRect {
  const w = Math.min(LAYOUT_CONSTANTS.GHOST_FORGE_DEFAULT_W, grid.columns);
  const h = Math.min(LAYOUT_CONSTANTS.GHOST_FORGE_DEFAULT_H, grid.rows);
  const desiredX = Math.max(0, grid.columns - w);
  const desiredY = Math.max(0, grid.rows - h);
  const obstacles = widgets.map((item) => item.grid);
  return (
    findNearestFreeRectAvoidingCenter(desiredX, desiredY, w, h, grid, obstacles) ??
    findNearestFreeRect(desiredX, desiredY, w, h, grid, obstacles) ?? {
      x: desiredX,
      y: desiredY,
      w,
      h,
    }
  );
}

/** 提供以 100ms（减动效 1000ms）步进更新的 SF Mono 实时秒表读数字符串 Hook。 */
export function useForgeStopwatch(active: boolean, reducedMotion: boolean): string {
  const [elapsedMs, setElapsedMs] = useState<number>(0);

  useEffect(() => {
    if (!active) {
      setElapsedMs(0);
      return undefined;
    }
    const startedAt = Date.now();
    const tickMs = reducedMotion
      ? PROMPT_BAR_CONSTANTS.FORGE_STOPWATCH_REDUCED_TICK_MS
      : PROMPT_BAR_CONSTANTS.FORGE_STOPWATCH_TICK_MS;
    const id = window.setInterval(() => {
      setElapsedMs(Date.now() - startedAt);
    }, tickMs);
    return () => window.clearInterval(id);
  }, [active, reducedMotion]);

  return `${(elapsedMs / PROMPT_BAR_CONSTANTS.FORGE_STOPWATCH_REDUCED_TICK_MS).toFixed(1)}${PROMPT_BAR_CONSTANTS.FORGE_STOPWATCH_UNIT}`;
}

/** 渲染锻造骨架卡内部的 5 阶段步骤进度列表。 */
function GhostForgeStepList({
  currentStep,
  isAutoFix,
  elapsedLabel,
}: {
  currentStep: number;
  isAutoFix: boolean;
  elapsedLabel: string;
}) {
  return (
    <ul className="sd-ghost-forge-steps sd-widget-scroll">
      {RUST_FORGE_STAGES.map((stage) => {
        const isDone = stage.step < currentStep;
        const isCurrent = stage.step === currentStep;
        const stepLabel =
          stage.step === LAYOUT_CONSTANTS.GHOST_FORGE_AUTO_FIX_STEP && isCurrent
            ? `${isAutoFix ? LAYOUT_CONSTANTS.GHOST_FORGE_AUTO_FIX_LABEL : stage.label} (${elapsedLabel})`
            : stage.label;
        return (
          <li
            key={stage.step}
            className={
              isDone
                ? "sd-ghost-forge-step sd-ghost-forge-step--done"
                : isCurrent
                  ? "sd-ghost-forge-step sd-ghost-forge-step--active"
                  : "sd-ghost-forge-step"
            }
          >
            <span className="sd-ghost-forge-dot" aria-hidden="true" />
            <span>{stepLabel}</span>
          </li>
        );
      })}
    </ul>
  );
}

/** 渲染桌面预分配槽位的 5 阶段 Rust 插件锻造骨架卡（零嵌套模糊，带实时秒表）。 */
export function GhostForgeCard({
  activeMessage,
  grid,
  widgets,
  reducedMotion,
}: GhostForgeCardProps) {
  const isActive = activeMessage !== null;
  const elapsedLabel = useForgeStopwatch(isActive, reducedMotion);
  if (!isActive) {
    return null;
  }
  const currentStep = resolveRustForgeStep(activeMessage);
  const slot = findGhostForgeSlot(grid, widgets);
  const isAutoFix = activeMessage.includes(LAYOUT_CONSTANTS.GHOST_FORGE_AUTO_FIX_KEYWORD);
  return (
    <div
      data-ghost-forge-card="true"
      data-forge-step={String(currentStep)}
      data-hit-region={LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE}
      data-hit-id={LAYOUT_CONSTANTS.GHOST_FORGE_HIT_ID}
      data-corner-radius={String(LAYOUT_CONSTANTS.GHOST_FORGE_CORNER_RADIUS_PX)}
      data-glass-style={LAYOUT_CONSTANTS.GHOST_FORGE_GLASS_STYLE}
      aria-live="polite"
      className="sd-ghost-forge-card z-10"
      style={{
        gridColumn: `${slot.x + 1} / span ${slot.w}`,
        gridRow: `${slot.y + 1} / span ${slot.h}`,
      }}
    >
      <div className="sd-ghost-forge-header">
        <span className="sd-ghost-forge-title">{LAYOUT_CONSTANTS.GHOST_FORGE_TITLE}</span>
        <span className="sd-ghost-forge-timer sd-mono-tabular">{elapsedLabel}</span>
      </div>
      <GhostForgeStepList
        currentStep={currentStep}
        isAutoFix={isAutoFix}
        elapsedLabel={elapsedLabel}
      />
    </div>
  );
}
