// 实现 Mock 对话助手的涉锁二次确认、清理去重与共享桌面突变工具函数。
import { findNearestFreeRect } from "@layout/gridGeometry";
import {
  BRIDGE_CONSTANTS,
  MOCK_ASSISTANT_CLOCK_KEYWORDS,
  MOCK_ASSISTANT_MESSAGES,
  SCHEMA_SPEC_CONSTANTS,
} from "./constants";
import { arrangeWidgetsRespectingLocks } from "./mockLayoutOps";
import { allocateMockPromptSlot, archiveEvictedWidgets } from "./mockPromptOps";
import { buildMockAnalogClockHtml, computeDeterministicHex64 } from "./mockPromptTemplates";
import type {
  AssistantLockedConfirmation,
  AssistantLockedOperation,
  AssistantProgressPhase,
  AssistantSuggestedAction,
  AssistantToolCallStatus,
  AssistantToolName,
  GridConfig,
  GridRect,
  SandboxWidgetInstance,
  StateSnapshot,
  TimestampMs,
  WidgetInstance,
} from "./types";

/** 单个会话中待用户二次确认的涉锁操作上下文。 */
export interface PendingLockedRecord {
  operation: AssistantLockedOperation;
  widgetIds: string[];
  widgetTitles: string[];
  originalMessage: string;
}

/** 单轮 Mock 助手执行函数共享的操作上下文。 */
export interface MockAssistantTurnContext {
  snapshot: StateSnapshot;
  now: TimestampMs;
  nextWidgetSeq: () => number;
  saveCheckpoint: () => void;
  pushTheme: () => void;
  pushSnapshot: () => void;
  beginTool: (tool: AssistantToolName, runningMessage: string) => string;
  finishTool: (
    callId: string,
    tool: AssistantToolName,
    status: AssistantToolCallStatus,
    summary: string,
    affectedWidgetIds: string[],
  ) => void;
  setPendingConfirmation: (record: PendingLockedRecord | null) => void;
  emitProgress: (
    phase: AssistantProgressPhase,
    tool: AssistantToolName | null,
    callId: string | null,
    message: string,
    thinking?: string,
  ) => void;
}

/** 单轮 Mock 助手场景处理函数统一返回的结构化结果片段。 */
export interface MockAssistantOutcome {
  reply: string;
  canUndo: boolean;
  visualScore: number | null;
  pendingConfirmation: AssistantLockedConfirmation | null;
  suggestions?: readonly AssistantSuggestedAction[];
}

/** 清理意图预处理保留目标后的状态集合。 */
interface CleanupKeepResolution {
  keepIds: Set<string>;
  createdClock: WidgetInstance | null;
  hadExistingClock: boolean;
}

/** 判断小组件是否为模拟时钟或表盘类组件。 */
export function isClockWidget(widget: WidgetInstance): boolean {
  const haystack = `${widget.id} ${widget.title} ${widget.userPrompt ?? ""}`.toLowerCase();
  return MOCK_ASSISTANT_CLOCK_KEYWORDS.some((keyword) => haystack.includes(keyword));
}

/** 将多个指定活跃小组件移入历史收纳列表并返回实际收纳的组件编号集合。 */
export function archiveWidgetIds(
  snapshot: StateSnapshot,
  targetIds: readonly string[],
  now: TimestampMs,
): string[] {
  const targetSet = new Set(targetIds);
  const archivedIds: string[] = [];
  const retained: WidgetInstance[] = [];
  for (const widget of snapshot.widgets) {
    if (!targetSet.has(widget.id)) {
      retained.push(widget);
      continue;
    }
    widget.status = "archived";
    widget.version += 1;
    widget.updatedAt = now;
    widget.lastInteractedAt = now;
    snapshot.archivedWidgets.unshift(widget);
    archivedIds.push(widget.id);
  }
  snapshot.widgets = retained;
  snapshot.generatedAt = now;
  return archivedIds;
}

/** 创建带表盘指针的 Apple Liquid Glass 极简模拟时钟沙箱组件实例。 */
export function createMockClockWidget(
  ctx: MockAssistantTurnContext,
  message: string,
): WidgetInstance {
  const allocation = allocateMockPromptSlot(ctx.snapshot, "S");
  archiveEvictedWidgets(ctx.snapshot, allocation.evictedIds, ctx.now);
  const id = `${BRIDGE_CONSTANTS.MOCK_ASSISTANT_CLOCK_WIDGET_PREFIX}${ctx.nextWidgetSeq()}`;
  const title = BRIDGE_CONSTANTS.MOCK_ASSISTANT_CLOCK_TITLE;
  const html = buildMockAnalogClockHtml(title);
  const widget: SandboxWidgetInstance = {
    id,
    title,
    renderMode: "sandbox",
    source: "user_prompt",
    status: "active",
    locked: false,
    sizeHint: "S",
    grid: allocation.grid,
    priorityScore: BRIDGE_CONSTANTS.MOCK_PROMPT_DEFAULT_PRIORITY,
    userPrompt: message,
    capabilities: { subscriptions: ["system.time"], actions: [], storage: false },
    state: {},
    version: SCHEMA_SPEC_CONSTANTS.MIN_WIDGET_VERSION,
    createdAt: ctx.now,
    updatedAt: ctx.now,
    lastInteractedAt: ctx.now,
    sandbox: {
      bundleVersion: BRIDGE_CONSTANTS.SANDBOX_BUNDLE_VERSION,
      html,
      cspProfile: BRIDGE_CONSTANTS.SANDBOX_CSP_PROFILE,
      auditedAt: ctx.now,
      contentHash: computeDeterministicHex64(html),
    },
  };
  ctx.snapshot.widgets.push(widget);
  ctx.snapshot.generatedAt = ctx.now;
  return widget;
}

/** 构造已锁定组件二次确认对象并同步缓存至当前会话。 */
export function buildLockedConfirmation(
  ctx: MockAssistantTurnContext,
  operation: AssistantLockedOperation,
  lockedWidgets: readonly WidgetInstance[],
  originalMessage: string,
  prefix: string,
  suffix: string,
): AssistantLockedConfirmation {
  const widgetIds = lockedWidgets.map((item) => item.id);
  const widgetTitles = lockedWidgets.map((item) => item.title);
  const promptText = `${prefix}${widgetTitles.join("、")}${suffix}`;
  ctx.setPendingConfirmation({ operation, widgetIds, widgetTitles, originalMessage });
  return { operation, widgetIds, widgetTitles, promptText };
}

/** 为单组件移动或缩放指令计算不与其他组件重叠的新网格矩形。 */
export function computeNextSingleWidgetGrid(
  target: WidgetInstance,
  message: string,
  grid: GridConfig,
  others: readonly GridRect[],
): GridRect {
  const delta = BRIDGE_CONSTANTS.MOCK_ASSISTANT_RESIZE_DELTA;
  const minSpan = BRIDGE_CONSTANTS.MOCK_ASSISTANT_RESIZE_MIN_SPAN;
  let desiredW = target.grid.w;
  let desiredH = target.grid.h;
  let desiredX = target.grid.x;
  if (message.includes("放大") || message.includes("调大") || message.includes("改大")) {
    desiredW = Math.min(grid.columns, target.grid.w + delta);
    desiredH = Math.min(grid.rows, target.grid.h + delta);
  } else if (message.includes("缩小") || message.includes("调小") || message.includes("改小")) {
    desiredW = Math.max(minSpan, target.grid.w - delta);
    desiredH = Math.max(minSpan, target.grid.h - delta);
  } else if (message.includes("右")) {
    desiredX = Math.max(0, grid.columns - desiredW);
  } else if (message.includes("左")) {
    desiredX = 0;
  }
  return (
    findNearestFreeRect(desiredX, target.grid.y, desiredW, desiredH, grid, others) ?? target.grid
  );
}

/** 执行确认后的涉锁整桌重排操作并返回视觉评分。 */
function applyConfirmedLayout(
  ctx: MockAssistantTurnContext,
  targets: readonly WidgetInstance[],
  confirmedSet: ReadonlySet<string>,
): MockAssistantOutcome {
  const callId = ctx.beginTool("arrange_desktop_layout", MOCK_ASSISTANT_MESSAGES.ARRANGING_LAYOUT);
  const moved = arrangeWidgetsRespectingLocks(ctx.snapshot, ctx.now, confirmedSet);
  ctx.pushSnapshot();
  ctx.finishTool(callId, "arrange_desktop_layout", "completed", `已重排 ${moved.length} 项`, moved);
  const capId = ctx.beginTool(
    "capture_desktop_snapshot",
    MOCK_ASSISTANT_MESSAGES.CAPTURING_DESKTOP,
  );
  ctx.finishTool(capId, "capture_desktop_snapshot", "completed", "美学评分 94/100", []);
  return {
    reply: `已按你的确认连同 ${targets.length} 个已锁定组件完成 4-4-4 Bento 布局整理，美学评分 94/100。`,
    canUndo: true,
    visualScore: BRIDGE_CONSTANTS.MOCK_ASSISTANT_LAYOUT_SCORE,
    pendingConfirmation: null,
  };
}

/** 执行确认后的涉锁单组件移动或缩放操作。 */
function applyConfirmedMoveResize(
  ctx: MockAssistantTurnContext,
  targets: readonly WidgetInstance[],
  originalMessage: string,
): MockAssistantOutcome {
  const callId = ctx.beginTool("move_resize_widgets", MOCK_ASSISTANT_MESSAGES.MOVING_WIDGET);
  for (const target of targets) {
    const others = ctx.snapshot.widgets.filter((w) => w.id !== target.id).map((w) => w.grid);
    target.grid = computeNextSingleWidgetGrid(target, originalMessage, ctx.snapshot.grid, others);
    target.version += 1;
    target.updatedAt = ctx.now;
  }
  ctx.snapshot.generatedAt = ctx.now;
  ctx.pushSnapshot();
  const ids = targets.map((item) => item.id);
  ctx.finishTool(
    callId,
    "move_resize_widgets",
    "completed",
    `已调整 ${ids.length} 个锁定组件`,
    ids,
  );
  return {
    reply: `已按确认调整「${targets.map((t) => t.title).join("、")}」的位置与尺寸。`,
    canUndo: true,
    visualScore: null,
    pendingConfirmation: null,
  };
}

/** 执行用户确认涉锁操作后的后续变更并返回更新结果。 */
export function executeMockConfirmedLocked(
  ctx: MockAssistantTurnContext,
  pending: PendingLockedRecord | null,
  confirmedIds: readonly string[],
): MockAssistantOutcome {
  const operation = pending?.operation ?? "archive";
  const confirmedSet = new Set(confirmedIds);
  const targets = ctx.snapshot.widgets.filter((item) => confirmedSet.has(item.id));
  ctx.setPendingConfirmation(null);
  if (targets.length === 0) {
    return {
      reply: "待确认的已锁定组件已不在当前桌面，无需额外调整。",
      canUndo: false,
      visualScore: null,
      pendingConfirmation: null,
    };
  }
  ctx.saveCheckpoint();
  if (operation === "arrange_layout") {
    return applyConfirmedLayout(ctx, targets, confirmedSet);
  }
  if (operation === "move_resize") {
    return applyConfirmedMoveResize(ctx, targets, pending?.originalMessage ?? "");
  }
  const callId = ctx.beginTool("archive_widgets", MOCK_ASSISTANT_MESSAGES.ARCHIVING_CONFIRMED);
  const archived = archiveWidgetIds(ctx.snapshot, confirmedIds, ctx.now);
  ctx.pushSnapshot();
  ctx.finishTool(
    callId,
    "archive_widgets",
    "completed",
    `已收纳 ${archived.length} 个锁定组件`,
    archived,
  );
  return {
    reply: `已按确认将 ${archived.length} 个已锁定组件（${targets.map((t) => t.title).join("、")}）收纳至历史抽屉，可随时撤销或恢复。`,
    canUndo: true,
    visualScore: null,
    pendingConfirmation: null,
  };
}

/** 解析清理场景需要保留的组件集合并在缺失时钟时补建唯一模拟时钟。 */
function resolveCleanupKeepTargets(
  ctx: MockAssistantTurnContext,
  message: string,
  focusedWidgetId?: string,
): CleanupKeepResolution {
  const wantsClock = MOCK_ASSISTANT_CLOCK_KEYWORDS.some((kw) => message.toLowerCase().includes(kw));
  const keepIds = new Set<string>();
  if (!wantsClock) {
    if (focusedWidgetId !== undefined) {
      keepIds.add(focusedWidgetId);
    }
    return { keepIds, createdClock: null, hadExistingClock: false };
  }
  const existingClocks = ctx.snapshot.widgets.filter(isClockWidget);
  if (existingClocks.length > 0) {
    for (const clock of existingClocks) {
      keepIds.add(clock.id);
    }
    return { keepIds, createdClock: null, hadExistingClock: true };
  }
  ctx.saveCheckpoint();
  const designId = ctx.beginTool("design_widget", MOCK_ASSISTANT_MESSAGES.DESIGNING_CLOCK);
  const createdClock = createMockClockWidget(ctx, message);
  keepIds.add(createdClock.id);
  ctx.pushSnapshot();
  ctx.finishTool(designId, "design_widget", "completed", createdClock.title, [createdClock.id]);
  return { keepIds, createdClock, hadExistingClock: false };
}

/** 拼接清理场景的自然语言执行总结文案。 */
function buildCleanupReply(
  resolution: CleanupKeepResolution,
  unlockedCount: number,
  lockedExtras: readonly WidgetInstance[],
): string {
  const parts: string[] = [];
  if (resolution.hadExistingClock) {
    parts.push(MOCK_ASSISTANT_MESSAGES.KEEP_ONLY_CLOCK_SUMMARY);
  } else if (resolution.createdClock !== null) {
    parts.push(`已新建「${resolution.createdClock.title}」。`);
  }
  if (unlockedCount > 0) {
    parts.push(`已收纳 ${unlockedCount} 个未锁定多余组件至历史抽屉。`);
  }
  if (lockedExtras.length > 0) {
    parts.push(
      `其余 ${lockedExtras.length} 个已锁定组件（${lockedExtras.map((w) => w.title).join("、")}）已自动跳过，请在下方确认是否一并处理。`,
    );
  }
  return parts.length > 0 ? parts.join("") : "当前桌面已很简洁，没有需要清理的多余组件。";
}

/** 执行清理多余组件或仅保留时钟等场景，严格去重并保护已锁定组件。 */
export function executeMockCleanupIntent(
  ctx: MockAssistantTurnContext,
  message: string,
  focusedWidgetId?: string,
): MockAssistantOutcome {
  const listId = ctx.beginTool("list_widgets", MOCK_ASSISTANT_MESSAGES.LISTING_WIDGETS);
  ctx.finishTool(
    listId,
    "list_widgets",
    "completed",
    `共 ${ctx.snapshot.widgets.length} 个组件`,
    [],
  );
  const resolution = resolveCleanupKeepTargets(ctx, message, focusedWidgetId);
  const extras = ctx.snapshot.widgets.filter((item) => !resolution.keepIds.has(item.id));
  const unlockedExtras = extras.filter((item) => !item.locked);
  const lockedExtras = extras.filter((item) => item.locked);
  let didMutate = resolution.createdClock !== null;
  if (unlockedExtras.length > 0) {
    if (!didMutate) {
      ctx.saveCheckpoint();
    }
    const archId = ctx.beginTool("archive_widgets", MOCK_ASSISTANT_MESSAGES.ARCHIVING_UNLOCKED);
    const archivedIds = archiveWidgetIds(
      ctx.snapshot,
      unlockedExtras.map((w) => w.id),
      ctx.now,
    );
    didMutate = true;
    ctx.pushSnapshot();
    ctx.finishTool(
      archId,
      "archive_widgets",
      "completed",
      `已收纳 ${archivedIds.length} 项`,
      archivedIds,
    );
  }
  let pendingConfirmation: AssistantLockedConfirmation | null = null;
  if (lockedExtras.length > 0) {
    const skipId = ctx.beginTool("archive_widgets", MOCK_ASSISTANT_MESSAGES.ARCHIVING_UNLOCKED);
    const skippedIds = lockedExtras.map((item) => item.id);
    ctx.finishTool(
      skipId,
      "archive_widgets",
      "skipped_locked",
      `跳过已锁定 ${skippedIds.length} 项`,
      skippedIds,
    );
    pendingConfirmation = buildLockedConfirmation(
      ctx,
      "archive",
      lockedExtras,
      message,
      MOCK_ASSISTANT_MESSAGES.LOCKED_CONFIRM_ARCHIVE_PREFIX,
      MOCK_ASSISTANT_MESSAGES.LOCKED_CONFIRM_ARCHIVE_SUFFIX,
    );
  }
  return {
    reply: buildCleanupReply(resolution, unlockedExtras.length, lockedExtras),
    canUndo: didMutate,
    visualScore:
      resolution.createdClock !== null ? BRIDGE_CONSTANTS.MOCK_ASSISTANT_CREATE_SCORE : null,
    pendingConfirmation,
  };
}
