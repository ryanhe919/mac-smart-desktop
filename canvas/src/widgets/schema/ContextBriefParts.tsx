// 渲染上下文简报的流光竖条摘要元信息区与直达编辑器或文件的 Bento 主线微卡芯片。
import type { ContextWorkstreamItem, SafeAction, TimestampMs } from "@bridge/types";
import { ChevronRightIcon } from "@design-system/Icons";
import { SCHEMA_WIDGET_CONSTANTS, WORKSTREAM_DOT_CLASSES } from "./constants";

/** 渐变流光竖条上下文摘要与更新元信息区组件属性定义。 */
export interface ContextBriefSummaryLeadProps {
  summary: string;
  generatedAt: TimestampMs;
  nowMs: TimestampMs;
  workstreamCount: number;
  isAiFocused: boolean;
  isLarge: boolean;
}

/** 单个工作流主线芯片组件渲染与交互属性定义。 */
interface WorkstreamChipProps {
  index: number;
  item: ContextWorkstreamItem;
  dotClassName: string;
  primaryAction: SafeAction | null;
  isLarge: boolean;
  isEditing: boolean;
  onSelectAction: (action: SafeAction) => void;
}

/** 单个工作流主线芯片主体内容展示属性定义。 */
interface WorkstreamChipBodyProps {
  item: ContextWorkstreamItem;
  dotClassName: string;
  isLarge: boolean;
  hasPrimaryAction: boolean;
}

/** Bento 工作流主线芯片网格组件属性定义。 */
export interface WorkstreamChipGridProps {
  workstreams: readonly ContextWorkstreamItem[];
  resolveAction: (item: ContextWorkstreamItem) => SafeAction | null;
  isLarge: boolean;
  isEditing: boolean;
  onSelectAction: (action: SafeAction) => void;
}

/** 将有效日期对象格式化为两位小时与分钟组成的固定 HH:mm 时刻文案。 */
function formatHourMinute(date: Date): string {
  const hours = String(date.getHours()).padStart(
    SCHEMA_WIDGET_CONSTANTS.TIME_PAD_LENGTH,
    SCHEMA_WIDGET_CONSTANTS.TIME_PAD_CHAR,
  );
  const minutes = String(date.getMinutes()).padStart(
    SCHEMA_WIDGET_CONSTANTS.TIME_PAD_LENGTH,
    SCHEMA_WIDGET_CONSTANTS.TIME_PAD_CHAR,
  );
  return `${hours}:${minutes}`;
}

/** 计算两个本地日期对象之间相隔的自然日天数。 */
function computeCalendarDayDiff(genDate: Date, nowDate: Date): number {
  const genDayStart = new Date(
    genDate.getFullYear(),
    genDate.getMonth(),
    genDate.getDate(),
  ).getTime();
  const nowDayStart = new Date(
    nowDate.getFullYear(),
    nowDate.getMonth(),
    nowDate.getDate(),
  ).getTime();
  return Math.round((nowDayStart - genDayStart) / SCHEMA_WIDGET_CONSTANTS.MS_PER_DAY);
}

/** 结合当前系统时间将简报生成时间戳格式化为含新鲜度与跨日日期感知的元信息文案。 */
export function formatBriefFreshnessLabel(generatedAt: TimestampMs, nowMs: TimestampMs): string {
  const genDate = new Date(generatedAt);
  if (Number.isNaN(genDate.getTime())) {
    return `${SCHEMA_WIDGET_CONSTANTS.BRIEF_UPDATED_PREFIX} ${SCHEMA_WIDGET_CONSTANTS.BRIEF_TIME_FALLBACK}`;
  }
  const hhmm = formatHourMinute(genDate);
  const nowDate = new Date(nowMs);
  if (Number.isNaN(nowDate.getTime())) {
    return `${SCHEMA_WIDGET_CONSTANTS.BRIEF_UPDATED_PREFIX} ${hhmm}`;
  }
  const dayDiff = computeCalendarDayDiff(genDate, nowDate);
  if (dayDiff === 0) {
    const isStale = nowMs - generatedAt >= SCHEMA_WIDGET_CONSTANTS.BRIEF_STALE_THRESHOLD_MS;
    return isStale
      ? `${SCHEMA_WIDGET_CONSTANTS.BRIEF_UPDATED_PREFIX} ${hhmm}${SCHEMA_WIDGET_CONSTANTS.PROJECT_BADGE_SEPARATOR}${SCHEMA_WIDGET_CONSTANTS.BRIEF_STALE_LABEL}`
      : `${SCHEMA_WIDGET_CONSTANTS.BRIEF_UPDATED_PREFIX} ${hhmm}`;
  }
  if (dayDiff === SCHEMA_WIDGET_CONSTANTS.YESTERDAY_DAY_DIFF) {
    return `${SCHEMA_WIDGET_CONSTANTS.BRIEF_YESTERDAY_PREFIX} ${hhmm}`;
  }
  const month = genDate.getMonth() + SCHEMA_WIDGET_CONSTANTS.MONTH_INDEX_OFFSET;
  return `${month}${SCHEMA_WIDGET_CONSTANTS.BRIEF_DATE_SLASH}${genDate.getDate()} ${hhmm}`;
}

/** 根据主线索引解析对应的星云紫系发光圆点样式类名。 */
function resolveWorkstreamDotClass(index: number): string {
  const clamped = index % WORKSTREAM_DOT_CLASSES.length;
  return WORKSTREAM_DOT_CLASSES[clamped] ?? WORKSTREAM_DOT_CLASSES[0];
}

/** 渲染带渐变流光竖条的上下文摘要正文与紧邻的紧凑时刻及主线数元信息行。 */
export function ContextBriefSummaryLead({
  summary,
  generatedAt,
  nowMs,
  workstreamCount,
  isAiFocused,
  isLarge,
}: ContextBriefSummaryLeadProps) {
  return (
    <div className="min-h-0">
      <div className="sd-brief-lead min-h-0">
        <span
          key={isAiFocused ? String(generatedAt) : SCHEMA_WIDGET_CONSTANTS.BRIEF_SOURCE_RULE}
          className={isAiFocused ? "sd-brief-bar sd-brief-bar--ai" : "sd-brief-bar"}
          aria-hidden="true"
        />
        <p
          className={`${isLarge ? "sd-clamp-3" : "sd-clamp-2"} m-0 min-w-0 flex-1 text-[12.5px] leading-[18px] sd-text-primary`}
        >
          {summary}
        </p>
      </div>
      <div className="sd-brief-meta sd-mono-tabular">
        <span>{formatBriefFreshnessLabel(generatedAt, nowMs)}</span>
        {workstreamCount > 0 ? (
          <>
            <span aria-hidden="true">{SCHEMA_WIDGET_CONSTANTS.BRIEF_META_DOT}</span>
            <span>
              {workstreamCount} {SCHEMA_WIDGET_CONSTANTS.BRIEF_WORKSTREAM_UNIT}
            </span>
          </>
        ) : null}
      </div>
    </div>
  );
}

/** 渲染单枚工作流主线芯片内部的圆点、标题、详情及可执行右箭头。 */
function WorkstreamChipBody({
  item,
  dotClassName,
  isLarge,
  hasPrimaryAction,
}: WorkstreamChipBodyProps) {
  return (
    <>
      <div className="flex min-w-0 flex-1 items-center gap-1.5">
        <span className={dotClassName} aria-hidden="true" />
        <div className="min-w-0 flex-1">
          <div className="sd-truncate text-[11.5px] leading-[15px] font-medium sd-text-primary">
            {item.title}
          </div>
          {isLarge ? (
            <div className="sd-truncate text-[10.5px] leading-[14px] sd-text-secondary">
              {item.detail}
            </div>
          ) : null}
        </div>
      </div>
      {hasPrimaryAction ? (
        <ChevronRightIcon size={10} className="shrink-0 sd-text-secondary opacity-70" />
      ) : null}
    </>
  );
}

/** 渲染单枚可点击直达关联项目编辑器或文件的 Bento 工作流主线微卡芯片。 */
function WorkstreamChip(props: WorkstreamChipProps) {
  const { index, item, dotClassName, primaryAction, isLarge, isEditing, onSelectAction } = props;
  const isActionDisabled = primaryAction === null && !isEditing;
  const chipClass = isLarge
    ? "sd-brief-chip sd-brief-chip--large sd-focus-ring"
    : "sd-brief-chip sd-focus-ring";

  return (
    <button
      type="button"
      data-menu-item-id={String(index)}
      data-disabled={String(isActionDisabled)}
      aria-disabled={isActionDisabled}
      className={chipClass}
      title={item.detail}
      onClick={(event) => {
        event.stopPropagation();
        if (isEditing || primaryAction === null) {
          return;
        }
        onSelectAction(primaryAction);
      }}
      onDoubleClick={(event) => event.stopPropagation()}
    >
      <WorkstreamChipBody
        item={item}
        dotClassName={dotClassName}
        isLarge={isLarge}
        hasPrimaryAction={primaryAction !== null}
      />
    </button>
  );
}

/** 渲染上下文简报底部单列或双列 Bento 工作流主线微卡芯片网格。 */
export function WorkstreamChipGrid({
  workstreams,
  resolveAction,
  isLarge,
  isEditing,
  onSelectAction,
}: WorkstreamChipGridProps) {
  if (workstreams.length === 0) {
    return null;
  }
  const chipsGridClass =
    workstreams.length === 1 ? "sd-brief-chips sd-brief-chips--single" : "sd-brief-chips";

  return (
    <div className={chipsGridClass}>
      {workstreams.map((stream, index) => (
        <WorkstreamChip
          key={`${stream.title}-${index}`}
          index={index}
          item={stream}
          dotClassName={resolveWorkstreamDotClass(index)}
          primaryAction={resolveAction(stream)}
          isLarge={isLarge}
          isEditing={isEditing}
          onSelectAction={onSelectAction}
        />
      ))}
    </div>
  );
}
