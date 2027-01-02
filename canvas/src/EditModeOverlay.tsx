// 渲染桌面编辑模式顶部居中 AI 美化布局、完成与抽屉胶囊、审校反馈及对称退场背板。
import type { PlannerStatusPayload } from "@bridge/types";
import { GlassPill } from "@design-system/GlassPill";
import { ArchiveIcon, CheckIcon, SparklesIcon } from "@design-system/Icons";
import { PromptStatusPill } from "@features/prompt-bar/PromptStatusPill";
import { OverlayHitShell } from "@layout/OverlayHitShell";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import { useAnimatedPresence } from "@layout/useAnimatedPresence";
import type { ReactNode } from "react";
import { CANVAS_CONSTANTS } from "./constants";

/** 编辑模式顶部悬浮胶囊覆盖层组件属性契约。 */
export interface EditModeOverlayProps {
  isOpen?: boolean;
  reducedMotion?: boolean;
  archivedCount: number;
  isDrawerOpen: boolean;
  plannerStatus: PlannerStatusPayload;
  isSubmittingPrompt: boolean;
  onBeautifyLayout: () => void;
  onToggleDrawer: () => void;
  onExit: () => void;
  onSyncHitRegions?: () => void;
}

/** 单枚编辑模式控制胶囊组件属性契约。 */
interface EditModeActionPillProps {
  isExiting: boolean;
  hitId: string;
  tone?: "default" | "accent";
  disabled?: boolean;
  ariaLabel: string;
  ariaPressed?: boolean;
  pillClassName: string;
  onClick: () => void;
  children: ReactNode;
}

/** 编辑模式顶部三枚胶囊行组件属性契约。 */
interface EditModePillsRowProps {
  isExiting: boolean;
  isBeautifyBusy: boolean;
  isDrawerOpen: boolean;
  archivedCount: number;
  onBeautifyLayout: () => void;
  onToggleDrawer: () => void;
  onExit: () => void;
}

/** 渲染编辑态透明空白点击与右键退出热区背板按钮。 */
function EditModeBackdropScrim({ onExit }: { onExit: () => void }) {
  return (
    <button
      type="button"
      aria-label={CANVAS_CONSTANTS.EDIT_EXIT_BACKDROP_ARIA}
      data-hit-region={LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE}
      data-hit-id={CANVAS_CONSTANTS.EDIT_SCRIM_HIT_ID}
      data-corner-radius={String(CANVAS_CONSTANTS.ZERO_CORNER_RADIUS_PX)}
      data-glass-style="none"
      className="fixed inset-0 z-10 cursor-default border-0 bg-transparent p-0"
      onClick={onExit}
      onContextMenu={(event) => {
        event.preventDefault();
        onExit();
      }}
    />
  );
}

/** 渲染单枚附带无变换热区外层容器的编辑模式控制胶囊。 */
function EditModeActionPill({
  isExiting,
  hitId,
  tone,
  disabled,
  ariaLabel,
  ariaPressed,
  pillClassName,
  onClick,
  children,
}: EditModeActionPillProps) {
  const exitClass = isExiting ? "sd-edit-pill--exiting pointer-events-none" : "pointer-events-auto";
  return (
    <OverlayHitShell
      active={!isExiting}
      hitId={hitId}
      cornerRadius={CANVAS_CONSTANTS.PILL_CORNER_RADIUS_PX}
      glassStyle="regular"
      className="pointer-events-none inline-flex"
    >
      <GlassPill
        size="md"
        tone={tone ?? "default"}
        hitRegion={false}
        ariaHidden={isExiting}
        disabled={!isExiting && disabled === true}
        {...(isExiting
          ? {}
          : {
              ariaLabel,
              ...(ariaPressed === undefined ? {} : { ariaPressed }),
              onClick,
            })}
        className={`${pillClassName} ${exitClass}`}
      >
        {children}
      </GlassPill>
    </OverlayHitShell>
  );
}

/** 渲染编辑模式顶部居中 AI 美化、完成与历史抽屉三枚胶囊行及对称退场态。 */
function EditModePillsRow(props: EditModePillsRowProps) {
  const { isExiting, isBeautifyBusy, isDrawerOpen, archivedCount } = props;
  const beautifyLabel = isBeautifyBusy
    ? CANVAS_CONSTANTS.EDIT_BEAUTIFY_BUSY_LABEL
    : CANVAS_CONSTANTS.EDIT_BEAUTIFY_LABEL;
  return (
    <div className="flex items-center justify-center gap-2">
      <EditModeActionPill
        isExiting={isExiting}
        hitId={CANVAS_CONSTANTS.EDIT_BEAUTIFY_HIT_ID}
        disabled={isBeautifyBusy}
        ariaLabel={CANVAS_CONSTANTS.EDIT_BEAUTIFY_ARIA_LABEL}
        pillClassName="sd-edit-beautify-pill text-[13px] leading-[18px] font-medium"
        onClick={props.onBeautifyLayout}
      >
        <SparklesIcon size={13} className="sd-edit-beautify-icon shrink-0" />
        <span>{beautifyLabel}</span>
      </EditModeActionPill>
      <EditModeActionPill
        isExiting={isExiting}
        hitId={CANVAS_CONSTANTS.EDIT_DONE_HIT_ID}
        ariaLabel={CANVAS_CONSTANTS.EDIT_DONE_ARIA_LABEL}
        pillClassName="sd-edit-done-pill sd-edit-done-pill--primary text-[13px] leading-[18px] font-semibold"
        onClick={props.onExit}
      >
        <CheckIcon size={13} className="sd-edit-done-icon shrink-0" />
        <span>{CANVAS_CONSTANTS.EDIT_DONE_LABEL}</span>
      </EditModeActionPill>
      <EditModeActionPill
        isExiting={isExiting}
        hitId={CANVAS_CONSTANTS.EDIT_DRAWER_HIT_ID}
        tone={isDrawerOpen ? "accent" : "default"}
        ariaLabel={CANVAS_CONSTANTS.EDIT_DRAWER_ARIA_LABEL}
        ariaPressed={isDrawerOpen}
        pillClassName="sd-edit-drawer-pill text-[13px] leading-[18px] font-medium"
        onClick={props.onToggleDrawer}
      >
        <ArchiveIcon size={13} />
        <span>{CANVAS_CONSTANTS.EDIT_DRAWER_LABEL}</span>
        <span className="sd-mono-tabular text-[11px] opacity-80">({archivedCount})</span>
      </EditModeActionPill>
    </div>
  );
}

/** 渲染桌面编辑模式顶部居中 AI 美化布局、完成与抽屉胶囊、审校反馈及对称退场背板。 */
export function EditModeOverlay(props: EditModeOverlayProps) {
  const { isMounted, isExiting } = useAnimatedPresence(
    props.isOpen ?? true,
    LAYOUT_CONSTANTS.OVERLAY_EXIT_EDIT_MS,
    props.reducedMotion ?? false,
    props.onSyncHitRegions,
  );
  if (!isMounted) {
    return null;
  }
  const isBeautifyBusy =
    props.isSubmittingPrompt ||
    props.plannerStatus.state === "thinking" ||
    props.plannerStatus.state === "generating";

  return (
    <>
      {!isExiting ? <EditModeBackdropScrim onExit={props.onExit} /> : null}
      <div
        aria-hidden={isExiting ? true : undefined}
        data-overlay-exiting={isExiting ? LAYOUT_CONSTANTS.OVERLAY_EXIT_KIND_EDIT_BAR : undefined}
        className="pointer-events-none fixed inset-x-0 z-30 flex flex-col items-center gap-2.5"
        style={{ top: `${CANVAS_CONSTANTS.EDIT_DONE_TOP_OFFSET_PX}px` }}
      >
        <EditModePillsRow
          isExiting={isExiting}
          isBeautifyBusy={isBeautifyBusy}
          isDrawerOpen={props.isDrawerOpen}
          archivedCount={props.archivedCount}
          onBeautifyLayout={props.onBeautifyLayout}
          onToggleDrawer={props.onToggleDrawer}
          onExit={props.onExit}
        />
        {!isExiting ? (
          <PromptStatusPill
            plannerStatus={props.plannerStatus}
            isSubmitting={props.isSubmittingPrompt}
            reducedMotion={props.reducedMotion ?? false}
          />
        ) : null}
      </div>
    </>
  );
}
