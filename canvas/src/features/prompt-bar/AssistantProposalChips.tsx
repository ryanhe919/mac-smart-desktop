// 渲染助手消息气泡内最多 3 枚零二次模糊一键创意提案胶囊并支持对称退场惰性态。
import type { AssistantSuggestedAction } from "@bridge/types";
import { SparklesIcon } from "@design-system/Icons";
import { InertOrButton } from "@design-system/InertOrButton";
import { ASSISTANT_THREAD_CONSTANTS } from "./constants";

/** 助手消息气泡一键创意提案胶囊行组件属性契约。 */
export interface AssistantProposalChipsProps {
  suggestions: readonly AssistantSuggestedAction[];
  isBusy: boolean;
  isExiting: boolean;
  onSelectProposal?: (prompt: string) => void;
}

/** 渲染位于助手气泡正文下方的可一键点击创意提案胶囊行。 */
export function AssistantProposalChips({
  suggestions,
  isBusy,
  isExiting,
  onSelectProposal,
}: AssistantProposalChipsProps) {
  const bounded = suggestions.slice(0, ASSISTANT_THREAD_CONSTANTS.MAX_PROPOSAL_CHIPS);
  if (bounded.length === 0) {
    return null;
  }

  return (
    <div
      role={isExiting ? undefined : "group"}
      aria-label={isExiting ? undefined : ASSISTANT_THREAD_CONSTANTS.PROPOSALS_ARIA_LABEL}
      className="sd-assistant-proposals"
    >
      {bounded.map((item, index) => (
        <InertOrButton
          key={`${item.label}-${index}`}
          isExiting={isExiting}
          disabled={isBusy || onSelectProposal === undefined}
          ariaLabel={`${ASSISTANT_THREAD_CONSTANTS.PROPOSAL_CHIP_ARIA_PREFIX}${item.label}`}
          title={item.prompt}
          className="sd-assistant-proposal-chip sd-focus-ring"
          inertClassName="sd-assistant-proposal-chip"
          onClick={() => onSelectProposal?.(item.prompt)}
        >
          <SparklesIcon
            size={ASSISTANT_THREAD_CONSTANTS.PROPOSAL_ICON_SIZE_PX}
            className="sd-assistant-proposal-icon shrink-0"
          />
          <span className="sd-truncate">{item.label}</span>
        </InertOrButton>
      ))}
    </div>
  );
}
