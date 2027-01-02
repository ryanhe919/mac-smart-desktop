// 渲染沙箱微组件发生运行期脚本异常或空白渲染时的零模糊轻量降级提示与 AI 修复入口。
import { SparklesIcon } from "@design-system/Icons";
import { useState } from "react";
import { SANDBOX_CONSTANTS } from "./constants";
import type { SandboxHealthReport } from "./sandboxBoundaryHandlers";

/** 沙箱渲染异常或空白态降级覆层属性契约。 */
export interface SandboxFallbackOverlayProps {
  health: SandboxHealthReport;
  onAiFix?: () => void;
}

/** 渲染遵循单层模糊红线的沙箱渲染异常或空白态降级提示与折叠日志详情面板。 */
export function SandboxFallbackOverlay({ health, onAiFix }: SandboxFallbackOverlayProps) {
  const [detailsOpen, setDetailsOpen] = useState<boolean>(false);
  const title =
    health.runtimeError !== null
      ? SANDBOX_CONSTANTS.FALLBACK_ERROR_TITLE
      : SANDBOX_CONSTANTS.FALLBACK_BLANK_TITLE;
  const detailText = health.runtimeError ?? SANDBOX_CONSTANTS.FALLBACK_BLANK_DETAIL;

  return (
    <div data-sandbox-fallback="true" role="alert" className="sd-sandbox-fallback">
      <div className="sd-sandbox-fallback-header">
        <span className="sd-sandbox-fallback-title">{title}</span>
        <div className="sd-sandbox-fallback-actions">
          <button
            type="button"
            aria-expanded={detailsOpen}
            className="sd-sandbox-fallback-btn sd-focus-ring"
            onClick={() => setDetailsOpen((prev) => !prev)}
          >
            {detailsOpen
              ? SANDBOX_CONSTANTS.FALLBACK_DETAILS_HIDE_LABEL
              : SANDBOX_CONSTANTS.FALLBACK_DETAILS_SHOW_LABEL}
          </button>
          {onAiFix !== undefined ? (
            <button
              type="button"
              data-sandbox-ai-fix="true"
              className="sd-sandbox-fallback-btn sd-sandbox-fallback-btn--primary sd-focus-ring"
              onClick={onAiFix}
            >
              <SparklesIcon size={11} />
              <span>{SANDBOX_CONSTANTS.FALLBACK_AI_FIX_LABEL}</span>
            </button>
          ) : null}
        </div>
      </div>
      {detailsOpen ? (
        <pre className="sd-sandbox-fallback-detail sd-mono-tabular sd-widget-scroll">
          {detailText}
        </pre>
      ) : null}
    </div>
  );
}
