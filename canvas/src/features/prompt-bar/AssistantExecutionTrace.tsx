// 渲染对话助手气泡内的 Apple Liquid Glass 实时流式思考过程与每一步执行轨迹时间轴。
import type { AssistantExecutionStep } from "@bridge/types";
import { SparklesIcon } from "@design-system/Icons";
import type { AssistantLiveExecutionStep } from "@store/assistantState";
import { useEffect, useId, useRef, useState } from "react";
import { TraceStepNode, TraceToolRow } from "./AssistantTraceStepNode";
import {
  type TraceStepModel,
  type TraceToolItem,
  formatStepDuration,
  normalizeLiveTraceSteps,
  normalizeSettledTraceSteps,
  summarizeTraceSteps,
} from "./assistantTraceModel";
import { ASSISTANT_THREAD_CONSTANTS, ASSISTANT_TRACE_CONSTANTS } from "./constants";
import { useStreamingAutoScroll } from "./useStreamingAutoScroll";

/** 实时流式思考与持久化执行轨迹组件联合属性契约。 */
export type AssistantExecutionTraceProps =
  | {
      isLive: true;
      liveSteps: readonly AssistantLiveExecutionStep[];
      liveThinkingMessage?: string | null;
      reducedMotion: boolean;
      isExiting?: boolean;
    }
  | {
      isLive?: false;
      steps: readonly AssistantExecutionStep[];
      defaultExpanded: boolean;
      reducedMotion: boolean;
      isExiting?: boolean;
    };

/** 顶部折叠切换条组件属性契约。 */
interface TraceToggleBarProps {
  isLive: boolean;
  expanded: boolean;
  isExiting: boolean;
  bodyId: string;
  stepCount: number;
  toolCount: number;
  totalDurationMs: number;
  alertTone: "failed" | "warning" | "normal";
  onToggle: () => void;
}

/** 展开后步骤轨迹滚动容器属性契约。 */
interface TraceTimelineBodyProps {
  bodyId: string;
  normalizedSteps: readonly TraceStepModel[];
  isLive: boolean;
  isExiting: boolean;
  reducedMotion: boolean;
  expanded: boolean;
}

/** 轨迹正文分派容器属性契约。 */
interface TraceSectionBodyProps extends TraceTimelineBodyProps {
  alertTools: readonly TraceToolItem[];
}

/** 渲染顶部折叠切换条中的摘要文案并确保步数、操作数与耗时使用等宽数字。 */
function TraceToggleLabel({
  isLive,
  stepCount,
  toolCount,
  totalDurationMs,
}: Pick<TraceToggleBarProps, "isLive" | "stepCount" | "toolCount" | "totalDurationMs">) {
  if (isLive) {
    return (
      <span className="sd-trace-toggle-label sd-truncate">
        {ASSISTANT_TRACE_CONSTANTS.LIVE_TITLE_PREFIX}
        <span className="sd-mono-tabular">{stepCount}</span>
        {ASSISTANT_TRACE_CONSTANTS.LIVE_TITLE_SUFFIX}
      </span>
    );
  }
  return (
    <span className="sd-trace-toggle-label sd-truncate">
      {ASSISTANT_TRACE_CONSTANTS.SETTLED_TITLE_PREFIX}
      {ASSISTANT_TRACE_CONSTANTS.META_SEPARATOR}
      <span className="sd-mono-tabular">{stepCount}</span>
      {ASSISTANT_TRACE_CONSTANTS.STEPS_UNIT_SUFFIX}
      {toolCount > 0 ? (
        <>
          {ASSISTANT_TRACE_CONSTANTS.META_SEPARATOR}
          <span className="sd-mono-tabular">{toolCount}</span>
          {ASSISTANT_TRACE_CONSTANTS.TOOLS_UNIT_SUFFIX}
        </>
      ) : null}
      {totalDurationMs > 0 ? (
        <>
          {ASSISTANT_TRACE_CONSTANTS.META_SEPARATOR}
          <span className="sd-mono-tabular">{formatStepDuration(totalDurationMs)}</span>
        </>
      ) : null}
    </span>
  );
}

/** 解析折叠切换条左侧图标对应的语义警示样式类名。 */
function resolveToggleIconClass(alertTone: TraceToggleBarProps["alertTone"]): string {
  if (alertTone === "failed") {
    return "sd-trace-toggle-icon sd-trace-toggle-icon--failed shrink-0";
  }
  if (alertTone === "warning") {
    return "sd-trace-toggle-icon sd-trace-toggle-icon--warning shrink-0";
  }
  return "sd-trace-toggle-icon shrink-0";
}

/** 渲染顶部可点击折叠切换条，支持执行中与完成态双模式以及退场态无障碍惰性降级。 */
function TraceToggleBar(props: TraceToggleBarProps) {
  const { isLive, expanded, isExiting, bodyId, alertTone, onToggle } = props;
  const caret = expanded
    ? ASSISTANT_THREAD_CONSTANTS.TOOL_SUMMARY_CARET_EXPANDED
    : ASSISTANT_THREAD_CONSTANTS.TOOL_SUMMARY_CARET_COLLAPSED;
  const toggleClass = isLive ? "sd-trace-toggle sd-trace-toggle--live" : "sd-trace-toggle";
  const iconClass = resolveToggleIconClass(alertTone);
  const content = (
    <>
      {isLive ? (
        <span className="sd-tool-chip-dot sd-tool-chip-dot--running" aria-hidden="true" />
      ) : (
        <SparklesIcon size={ASSISTANT_TRACE_CONSTANTS.TOGGLE_ICON_SIZE_PX} className={iconClass} />
      )}
      <TraceToggleLabel
        isLive={isLive}
        stepCount={props.stepCount}
        toolCount={props.toolCount}
        totalDurationMs={props.totalDurationMs}
      />
      <span className="sd-trace-toggle-caret" aria-hidden="true">
        {caret}
      </span>
    </>
  );
  if (isExiting) {
    return <div className={toggleClass}>{content}</div>;
  }
  const ariaLabel = expanded
    ? ASSISTANT_TRACE_CONSTANTS.TOGGLE_COLLAPSE_ARIA
    : ASSISTANT_TRACE_CONSTANTS.TOGGLE_EXPAND_ARIA;
  return (
    <button
      type="button"
      aria-expanded={expanded}
      aria-controls={bodyId}
      aria-label={ariaLabel}
      className={toggleClass}
      onClick={onToggle}
    >
      {content}
    </button>
  );
}

/** 渲染展开后的多步骤轨迹滚动容器并维持步骤区与活跃思考区的近底自动滚底。 */
function TraceTimelineBody(props: TraceTimelineBodyProps) {
  const { bodyId, normalizedSteps, isLive, isExiting, reducedMotion, expanded } = props;
  const lastIndex = normalizedSteps.length - 1;
  const lastStep = normalizedSteps[lastIndex];
  const bodyScroll = useStreamingAutoScroll({
    streamTrigger: `${normalizedSteps.length}|${lastStep?.thinking.length ?? 0}|${lastStep?.toolCalls.length ?? 0}|${lastStep?.logs.length ?? 0}`,
    forceTrigger: `${expanded}`,
    enabled: isLive && !isExiting && expanded,
  });
  const thinkingScroll = useStreamingAutoScroll({
    streamTrigger: `${lastStep?.thinking.length ?? 0}`,
    forceTrigger: `${lastStep?.stepIndex ?? -1}|${expanded}`,
    enabled: isLive && !isExiting && expanded && (lastStep?.thinking.length ?? 0) > 0,
  });

  return (
    <div
      id={bodyId}
      ref={bodyScroll.containerRef}
      onScroll={bodyScroll.onScroll}
      className="sd-trace-body sd-widget-scroll"
    >
      {normalizedSteps.map((step, index) => {
        const isActiveStep = isLive && index === lastIndex;
        return (
          <TraceStepNode
            key={`${step.stepIndex}-${index}`}
            step={step}
            isActiveStep={isActiveStep}
            showCursor={isActiveStep && step.status === "running"}
            reducedMotion={reducedMotion}
            thinkingRef={thinkingScroll.containerRef}
            onThinkingScroll={thinkingScroll.onScroll}
          />
        );
      })}
    </div>
  );
}

/** 渲染轨迹折叠态下需继续外显的失败或涉锁警示工具列表。 */
function TraceCollapsedAlerts({
  alertTools,
  reducedMotion,
}: {
  alertTools: readonly TraceToolItem[];
  reducedMotion: boolean;
}) {
  if (alertTools.length === 0) {
    return null;
  }
  return (
    <ul
      aria-label={ASSISTANT_TRACE_CONSTANTS.ALERT_LIST_ARIA_LABEL}
      className="sd-trace-tools sd-trace-alerts"
    >
      {alertTools.map((tool) => (
        <TraceToolRow key={tool.callId} tool={tool} reducedMotion={reducedMotion} />
      ))}
    </ul>
  );
}

/** 按展开状态渲染轨迹折叠警示列表或展开后的多步骤时间轴正文。 */
function TraceSectionBody(props: TraceSectionBodyProps) {
  if (props.expanded) {
    return (
      <TraceTimelineBody
        bodyId={props.bodyId}
        normalizedSteps={props.normalizedSteps}
        isLive={props.isLive}
        isExiting={props.isExiting}
        reducedMotion={props.reducedMotion}
        expanded={props.expanded}
      />
    );
  }
  return props.isLive ? null : (
    <TraceCollapsedAlerts alertTools={props.alertTools} reducedMotion={props.reducedMotion} />
  );
}

/** 管理轨迹折叠展开状态并在非手动切换时同步默认展开策略的辅助 Hook。 */
function useTraceExpandedState(isLive: boolean, defaultExpanded: boolean) {
  const targetDefault = isLive ? true : defaultExpanded;
  const [expanded, setExpanded] = useState<boolean>(targetDefault);
  const userToggledRef = useRef<boolean>(false);

  useEffect(() => {
    if (!isLive && !userToggledRef.current) {
      setExpanded(targetDefault);
    }
  }, [isLive, targetDefault]);

  const toggle = (): void => {
    userToggledRef.current = true;
    setExpanded((prev) => !prev);
  };
  return { expanded, toggle };
}

/** 渲染助手气泡内的实时流式思考过程与每一步持久化执行轨迹时间轴组件。 */
export function AssistantExecutionTrace(props: AssistantExecutionTraceProps) {
  const isLive = props.isLive === true;
  const isExiting = props.isExiting === true;
  const { expanded, toggle } = useTraceExpandedState(isLive, isLive ? true : props.defaultExpanded);
  const bodyId = useId();
  const normalizedSteps = isLive
    ? normalizeLiveTraceSteps(props.liveSteps, props.liveThinkingMessage)
    : normalizeSettledTraceSteps(props.steps);
  if (normalizedSteps.length === 0) {
    return null;
  }
  const summary = summarizeTraceSteps(normalizedSteps);
  const traceClass = isLive
    ? "sd-assistant-trace sd-assistant-trace--live"
    : "sd-assistant-trace sd-assistant-trace--settled";
  return (
    <section
      aria-label={isExiting ? undefined : ASSISTANT_TRACE_CONSTANTS.TRACE_ARIA_LABEL}
      data-trace-mode={isLive ? "live" : "settled"}
      className={traceClass}
    >
      <TraceToggleBar
        isLive={isLive}
        expanded={expanded}
        isExiting={isExiting}
        bodyId={bodyId}
        stepCount={summary.stepCount}
        toolCount={summary.toolCount}
        totalDurationMs={summary.totalDurationMs}
        alertTone={summary.alertTone}
        onToggle={toggle}
      />
      <TraceSectionBody
        expanded={expanded}
        isLive={isLive}
        isExiting={isExiting}
        reducedMotion={props.reducedMotion}
        bodyId={bodyId}
        normalizedSteps={normalizedSteps}
        alertTools={summary.alertTools}
      />
    </section>
  );
}
