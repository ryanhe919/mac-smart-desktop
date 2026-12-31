// 渲染嵌入对话助手气泡内的暖琥珀锁定组件二次确认卡与确认/保持锁定双操作按钮。
import type { AssistantLockedConfirmation } from "@bridge/types";
import { LockIcon } from "@design-system/Icons";
import { InertOrButton } from "@design-system/InertOrButton";
import type { LockedConfirmationResolution } from "@store/assistantState";
import { ASSISTANT_THREAD_CONSTANTS } from "./constants";

/** 涉锁组件二次确认卡组件属性契约。 */
export interface LockedConfirmationCardProps {
  confirmation: AssistantLockedConfirmation;
  resolution: LockedConfirmationResolution;
  isBusy: boolean;
  isExiting: boolean;
  onConfirm: () => void;
  onKeep: () => void;
}

/** 渲染涉锁二次确认卡底部的待确认双按钮或已收敛状态标签。 */
function LockedConfirmationActions({
  resolution,
  isBusy,
  isExiting,
  onConfirm,
  onKeep,
}: Omit<LockedConfirmationCardProps, "confirmation">) {
  if (resolution !== "pending") {
    return (
      <span className="sd-locked-confirm-resolved">
        {resolution === "confirmed"
          ? ASSISTANT_THREAD_CONSTANTS.LOCKED_CONFIRMED_STATUS
          : ASSISTANT_THREAD_CONSTANTS.LOCKED_KEPT_STATUS}
      </span>
    );
  }
  return (
    <div className="sd-locked-confirm-actions">
      <InertOrButton
        isExiting={isExiting}
        disabled={isBusy}
        className="sd-locked-confirm-primary sd-focus-ring"
        inertClassName="sd-locked-confirm-primary"
        onClick={onConfirm}
      >
        {ASSISTANT_THREAD_CONSTANTS.CONFIRM_LOCKED_LABEL}
      </InertOrButton>
      <InertOrButton
        isExiting={isExiting}
        disabled={isBusy}
        className="sd-locked-confirm-secondary sd-focus-ring"
        inertClassName="sd-locked-confirm-secondary"
        onClick={onKeep}
      >
        {ASSISTANT_THREAD_CONSTANTS.KEEP_LOCKED_LABEL}
      </InertOrButton>
    </div>
  );
}

/** 渲染嵌入助手气泡内的暖琥珀锁定组件二次确认卡与涉锁组件标题列表。 */
export function LockedConfirmationCard({
  confirmation,
  resolution,
  isBusy,
  isExiting,
  onConfirm,
  onKeep,
}: LockedConfirmationCardProps) {
  return (
    <div
      data-locked-operation={confirmation.operation}
      data-confirmation-state={resolution}
      className="sd-locked-confirm-card"
    >
      <div className="sd-locked-confirm-head">
        <LockIcon locked={true} size={12} className="sd-locked-confirm-icon shrink-0" />
        <span className="sd-locked-confirm-title">{confirmation.promptText}</span>
      </div>
      <div className="sd-locked-confirm-titles">
        {confirmation.widgetTitles.map((title, index) => (
          <span
            key={`${confirmation.widgetIds[index] ?? title}-${index}`}
            className="sd-locked-confirm-widget-chip sd-truncate"
          >
            {title}
          </span>
        ))}
      </div>
      <LockedConfirmationActions
        resolution={resolution}
        isBusy={isBusy}
        isExiting={isExiting}
        onConfirm={onConfirm}
        onKeep={onKeep}
      />
    </div>
  );
}
