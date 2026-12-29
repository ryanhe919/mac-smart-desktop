// 渲染桌面助手对话流中 4 态实时与终态工具执行步骤轨迹胶囊行。
import type { AssistantToolCallStatus, AssistantToolName } from "@bridge/types";
import { ImageFileIcon, LockIcon } from "@design-system/Icons";
import { ASSISTANT_THREAD_CONSTANTS, ASSISTANT_TOOL_LABELS } from "./constants";

/** 单个工具步骤胶囊的统一展示数据结构。 */
export interface AssistantToolChipStep {
  callId: string;
  tool: AssistantToolName;
  status: "running" | AssistantToolCallStatus;
  summary: string;
}

/** 工具步骤胶囊行组件属性契约。 */
export interface AssistantToolChipsProps {
  steps: readonly AssistantToolChipStep[];
}

/** 根据工具步骤状态渲染对应的圆点或琥珀锁图标指示器。 */
function ToolStepIndicator({ status }: { status: AssistantToolChipStep["status"] }) {
  if (status === "skipped_locked") {
    return <LockIcon locked={true} size={10} className="sd-tool-chip-lock shrink-0" />;
  }
  return <span className={`sd-tool-chip-dot sd-tool-chip-dot--${status}`} aria-hidden="true" />;
}

/** 为壁纸生成替换工具渲染对应相框线性图标，其余工具维持原有状态圆点视觉。 */
function ToolStepGlyph({ tool }: { tool: AssistantToolName }) {
  if (tool !== ASSISTANT_THREAD_CONSTANTS.WALLPAPER_TOOL_NAME) {
    return null;
  }
  return (
    <ImageFileIcon size={ASSISTANT_THREAD_CONSTANTS.TOOL_CHIP_ICON_SIZE_PX} className="shrink-0" />
  );
}

/** 裁剪过长的工具步骤摘要以保持胶囊紧凑不挤占对话气泡宽度。 */
function formatStepSummary(summary: string, toolLabel: string): string | null {
  const trimmed = summary.trim();
  if (trimmed.length === 0 || trimmed === toolLabel) {
    return null;
  }
  const maxLen = ASSISTANT_THREAD_CONSTANTS.TOOL_SUMMARY_MAX_LENGTH;
  return trimmed.length > maxLen ? `${trimmed.slice(0, maxLen)}…` : trimmed;
}

/** 渲染零二次模糊的 20px 高工具步骤轨迹胶囊集合。 */
export function AssistantToolChips({ steps }: AssistantToolChipsProps) {
  if (steps.length === 0) {
    return null;
  }
  return (
    <ul
      aria-label={ASSISTANT_THREAD_CONSTANTS.LIVE_TOOL_LIST_ARIA_LABEL}
      className="sd-tool-chip-row"
    >
      {steps.map((step) => {
        const label = ASSISTANT_TOOL_LABELS[step.tool];
        const detail = formatStepSummary(step.summary, label);
        return (
          <li
            key={step.callId}
            data-tool-name={step.tool}
            data-tool-status={step.status}
            title={step.summary}
            className={`sd-tool-chip sd-tool-chip--${step.status}`}
          >
            <ToolStepIndicator status={step.status} />
            <ToolStepGlyph tool={step.tool} />
            <span className="sd-tool-chip-label">{label}</span>
            {detail !== null ? (
              <span className="sd-tool-chip-meta sd-mono-tabular sd-truncate">{detail}</span>
            ) : null}
          </li>
        );
      })}
    </ul>
  );
}
