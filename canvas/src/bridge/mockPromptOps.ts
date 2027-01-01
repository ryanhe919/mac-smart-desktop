// 实现 Mock Bridge 针对自然语言生成与原位微调小组件的确定性规划、沙箱构建与锚点避让逻辑。
import { findNearestFreeRect } from "@layout/gridGeometry";
import {
  BRIDGE_CONSTANTS,
  BRIDGE_ERROR_MESSAGES,
  BRIDGE_EVENT_TOPICS,
  MOCK_COMPACT_SANDBOX_KEYWORDS,
  MOCK_NOTE_KEYWORDS,
  MOCK_SANDBOX_KEYWORDS,
  MOCK_XL_WIDGET_KEYWORDS,
} from "./constants";
import { executeMockLayoutBeautify, isMockLayoutBeautifyPrompt } from "./mockLayoutOps";
import { createMockRustPluginBundle, isMockRustPluginPrompt } from "./mockPluginOps";
import {
  buildMockBlocksSpec,
  buildMockSandboxHtml,
  computeDeterministicHex64,
} from "./mockPromptTemplates";
import { requireActiveWidget } from "./mockWidgetOps";
import { BridgeRpcError } from "./nativeBridge";
import type {
  BridgeErrorCode,
  GridRect,
  PlannerStatusPayload,
  SandboxWidgetInstance,
  SchemaWidgetInstance,
  SizeHint,
  StateSnapshot,
  TimestampMs,
  WidgetInstance,
  WidgetSubmitPromptParams,
} from "./types";

/** Mock 规划器状态事件发射回调函数签名。 */
export type MockPlannerEmitter = (
  topic: typeof BRIDGE_EVENT_TOPICS.PLANNER_STATUS,
  payload: PlannerStatusPayload,
) => void;

/** 锚点避让落位求解结果与需归档的最低分未锁定组件标识列表。 */
interface PromptSlotAllocation {
  grid: GridRect;
  evictedIds: string[];
}

/** 构造同步更新快照并向订阅者发射规划器状态事件的统一辅助函数。 */
function publishPlannerStatus(
  snapshot: StateSnapshot,
  emit: MockPlannerEmitter,
  status: PlannerStatusPayload,
): void {
  snapshot.plannerStatus = status;
  emit(BRIDGE_EVENT_TOPICS.PLANNER_STATUS, status);
}

/** 根据用户自然语言描述提炼简洁的小组件标题文本。 */
export function derivePromptTitle(prompt: string, fallback: string): string {
  const cleaned = prompt
    .replace(/^(请帮我|帮我|给我|请|做一个|建一个|新建一个|创建一个|改为|调整为|改成)/, "")
    .replace(/[。！!？?，,]+$/g, "")
    .trim();
  const candidate = cleaned.length > 0 ? cleaned : fallback;
  return candidate.length > BRIDGE_CONSTANTS.MOCK_PROMPT_MAX_TITLE_LENGTH
    ? candidate.slice(0, BRIDGE_CONSTANTS.MOCK_PROMPT_MAX_TITLE_LENGTH)
    : candidate;
}

/** 将标准语义尺寸档位解析为对应网格宽高数值。 */
function resolveGridSizeForHint(sizeHint: SizeHint): { w: number; h: number } {
  switch (sizeHint) {
    case "S":
      return {
        w: BRIDGE_CONSTANTS.SIZE_S_GRID_W,
        h: BRIDGE_CONSTANTS.SIZE_S_GRID_H,
      };
    case "M":
      return {
        w: BRIDGE_CONSTANTS.SIZE_M_GRID_W,
        h: BRIDGE_CONSTANTS.SIZE_M_GRID_H,
      };
    case "L":
      return {
        w: BRIDGE_CONSTANTS.SIZE_L_GRID_W,
        h: BRIDGE_CONSTANTS.SIZE_L_GRID_H,
      };
    case "XL":
      return {
        w: BRIDGE_CONSTANTS.SIZE_XL_GRID_W,
        h: BRIDGE_CONSTANTS.SIZE_XL_GRID_H,
      };
  }
}

/** 判断自然语言需求是否命中给定关键词数组中的任意一项。 */
function matchesAnyKeyword(prompt: string, keywords: readonly string[]): boolean {
  return keywords.some((keyword) => prompt.includes(keyword));
}

/** 在严格绕开全部已锁定锚点前提下为新组件求解落位并计算需归档的低分未锁定组件。 */
export function allocateMockPromptSlot(
  snapshot: StateSnapshot,
  sizeHint: SizeHint,
): PromptSlotAllocation {
  const rawSize = resolveGridSizeForHint(sizeHint);
  const w = Math.min(rawSize.w, snapshot.grid.columns);
  const h = Math.min(rawSize.h, snapshot.grid.rows);
  const allObstacles = snapshot.widgets.map((item) => item.grid);
  const direct = findNearestFreeRect(0, 0, w, h, snapshot.grid, allObstacles);
  if (direct !== null) {
    return { grid: direct, evictedIds: [] };
  }
  const unlockedSorted = snapshot.widgets
    .filter((item) => !item.locked)
    .sort((a, b) => a.priorityScore - b.priorityScore || a.lastInteractedAt - b.lastInteractedAt);
  const evictedIds: string[] = [];
  for (const candidate of unlockedSorted) {
    evictedIds.push(candidate.id);
    const remainingObstacles = snapshot.widgets
      .filter((item) => !evictedIds.includes(item.id))
      .map((item) => item.grid);
    const freed = findNearestFreeRect(0, 0, w, h, snapshot.grid, remainingObstacles);
    if (freed !== null) {
      return { grid: freed, evictedIds };
    }
  }
  throw new BridgeRpcError("LAYOUT_NO_SPACE", BRIDGE_ERROR_MESSAGES.LAYOUT_NO_SPACE);
}

/** 将锚点落位求解确定的低分未锁定组件安全移入历史收纳列表。 */
export function archiveEvictedWidgets(
  snapshot: StateSnapshot,
  evictedIds: readonly string[],
  now: TimestampMs,
): void {
  if (evictedIds.length === 0) {
    return;
  }
  const evictedSet = new Set(evictedIds);
  const retained: WidgetInstance[] = [];
  for (const widget of snapshot.widgets) {
    if (!evictedSet.has(widget.id)) {
      retained.push(widget);
      continue;
    }
    widget.status = "archived";
    widget.version += 1;
    widget.updatedAt = now;
    snapshot.archivedWidgets.unshift(widget);
  }
  snapshot.widgets = retained;
}

/** 构造隔离沙箱微组件实例并计算 64 位十六进制摘要。 */
function buildNewSandboxWidget(
  baseFields: Omit<SandboxWidgetInstance, "renderMode" | "capabilities" | "state" | "sandbox">,
  prompt: string,
  now: TimestampMs,
  baseEpochMs: TimestampMs,
): SandboxWidgetInstance {
  const html = buildMockSandboxHtml(
    baseFields.title,
    prompt,
    baseEpochMs + BRIDGE_CONSTANTS.MOCK_PROMPT_COUNTDOWN_OFFSET_MS,
  );
  return {
    ...baseFields,
    renderMode: "sandbox",
    capabilities: {
      subscriptions: ["system.time"],
      actions: ["copy_text"],
      storage: true,
    },
    state: {},
    sandbox: {
      bundleVersion: 1,
      html,
      cspProfile: "strict_no_network",
      auditedAt: now,
      contentHash: computeDeterministicHex64(html),
    },
  };
}

/** 构造速记便签或声明式积木树 Schema 小组件实例。 */
function buildNewSchemaWidget(
  baseFields: Omit<SchemaWidgetInstance, "renderMode" | "capabilities" | "state" | "spec">,
  prompt: string,
): SchemaWidgetInstance {
  if (matchesAnyKeyword(prompt, MOCK_NOTE_KEYWORDS)) {
    return {
      ...baseFields,
      renderMode: "schema",
      capabilities: {
        subscriptions: [],
        actions: ["copy_text"],
        storage: true,
      },
      state: { content: prompt },
      spec: {
        schemaVersion: 1,
        template: "quick_note",
        config: {
          placeholder: baseFields.title,
          monospace: true,
          copyable: true,
        },
      },
    };
  }
  return {
    ...baseFields,
    renderMode: "schema",
    capabilities: {
      subscriptions: ["projects.recent"],
      actions: ["copy_text"],
      storage: false,
    },
    state: {},
    spec: buildMockBlocksSpec(baseFields.title, prompt),
  };
}

/** 根据关键词路由构造全新隔离沙箱或声明式 Schema 小组件实例。 */
export function buildNewPromptWidget(
  id: string,
  prompt: string,
  grid: GridRect,
  sizeHint: SizeHint,
  now: TimestampMs,
  baseEpochMs: TimestampMs,
): WidgetInstance {
  const baseFields = {
    id,
    title: derivePromptTitle(prompt, id),
    source: "user_prompt" as const,
    status: "active" as const,
    locked: false,
    sizeHint,
    grid,
    priorityScore: BRIDGE_CONSTANTS.MOCK_PROMPT_DEFAULT_PRIORITY,
    userPrompt: prompt,
    version: 1,
    createdAt: now,
    updatedAt: now,
    lastInteractedAt: now,
  };
  return matchesAnyKeyword(prompt, MOCK_SANDBOX_KEYWORDS)
    ? buildNewSandboxWidget(baseFields, prompt, now, baseEpochMs)
    : buildNewSchemaWidget(baseFields, prompt);
}

/** 严格保持原坐标与锁定状态不变的前提下按微调需求原位更新目标组件内容与版本。 */
export function applyInPlacePromptTweak(
  target: WidgetInstance,
  prompt: string,
  now: TimestampMs,
  baseEpochMs: TimestampMs,
): void {
  const nextTitle = derivePromptTitle(prompt, target.title);
  target.title = nextTitle;
  target.userPrompt = prompt;
  target.version += 1;
  target.updatedAt = now;
  target.lastInteractedAt = now;
  if (target.renderMode === "sandbox") {
    const html = buildMockSandboxHtml(
      nextTitle,
      prompt,
      baseEpochMs + BRIDGE_CONSTANTS.MOCK_PROMPT_COUNTDOWN_OFFSET_MS,
    );
    target.sandbox = {
      bundleVersion: 1,
      html,
      cspProfile: "strict_no_network",
      auditedAt: now,
      contentHash: computeDeterministicHex64(html),
    };
    return;
  }
  if (target.spec.template === "quick_note") {
    target.spec.config.placeholder = nextTitle;
    target.state = { ...target.state, content: prompt };
    return;
  }
  if (target.spec.template === "blocks") {
    target.spec = buildMockBlocksSpec(nextTitle, prompt);
  }
}

/** 根据需求关键词决定新建小组件使用的默认语义尺寸档位。 */
export function resolveNewPromptSizeHint(prompt: string): SizeHint {
  if (matchesAnyKeyword(prompt, MOCK_NOTE_KEYWORDS)) {
    return "S";
  }
  if (matchesAnyKeyword(prompt, MOCK_COMPACT_SANDBOX_KEYWORDS)) {
    return "S";
  }
  if (matchesAnyKeyword(prompt.toLowerCase(), MOCK_XL_WIDGET_KEYWORDS)) {
    return "XL";
  }
  return "M";
}

/** 执行新建或原位微调组件突变并返回最终生成的组件编号。 */
function executeMockPromptMutation(
  snapshot: StateSnapshot,
  trimmedPrompt: string,
  targetWidgetId: string | undefined,
  sequence: number,
  now: TimestampMs,
): string {
  const baseEpochMs = snapshot.signals["system.time"].now;
  if (targetWidgetId !== undefined) {
    const target = requireActiveWidget(snapshot, targetWidgetId);
    applyInPlacePromptTweak(target, trimmedPrompt, now, baseEpochMs);
    return target.id;
  }
  if (isMockRustPluginPrompt(trimmedPrompt)) {
    const bundle = createMockRustPluginBundle(snapshot, trimmedPrompt, sequence, now);
    return bundle.widget.id;
  }
  const sizeHint = resolveNewPromptSizeHint(trimmedPrompt);
  const allocation = allocateMockPromptSlot(snapshot, sizeHint);
  archiveEvictedWidgets(snapshot, allocation.evictedIds, now);
  const newId = `${BRIDGE_CONSTANTS.MOCK_PROMPT_WIDGET_ID_PREFIX}${sequence}`;
  const created = buildNewPromptWidget(
    newId,
    trimmedPrompt,
    allocation.grid,
    sizeHint,
    now,
    baseEpochMs,
  );
  snapshot.widgets.push(created);
  return created.id;
}

/** 执行 Mock 模式下完整的一句话新建与原位微调闭环并依序发射规划进度事件。 */
export function submitMockPrompt(
  snapshot: StateSnapshot,
  params: WidgetSubmitPromptParams,
  emit: MockPlannerEmitter,
  sequence: number,
): { widgetId: string; snapshot: StateSnapshot } {
  const trimmed = params.prompt.trim();
  if (trimmed.length === 0 || trimmed.length > BRIDGE_CONSTANTS.MAX_PROMPT_LENGTH) {
    throw new BridgeRpcError("INVALID_PARAMS", BRIDGE_ERROR_MESSAGES.INVALID_PROMPT);
  }
  const requestId = `${BRIDGE_CONSTANTS.MOCK_PROMPT_REQUEST_ID_PREFIX}${sequence}`;
  const requestedTarget = params.targetWidgetId ?? null;
  if (params.targetWidgetId === undefined && isMockLayoutBeautifyPrompt(trimmed)) {
    return executeMockLayoutBeautify(snapshot, trimmed, requestId, emit, Date.now());
  }
  publishPlannerStatus(snapshot, emit, {
    state: "thinking",
    requestId,
    targetWidgetId: requestedTarget,
    message: BRIDGE_CONSTANTS.MOCK_PLANNER_THINKING_MSG,
    errorCode: null,
  });
  publishPlannerStatus(snapshot, emit, {
    state: "generating",
    requestId,
    targetWidgetId: requestedTarget,
    message: BRIDGE_CONSTANTS.MOCK_PLANNER_GENERATING_MSG,
    errorCode: null,
  });
  try {
    const now = Date.now();
    const resolvedWidgetId = executeMockPromptMutation(
      snapshot,
      trimmed,
      params.targetWidgetId,
      sequence,
      now,
    );
    snapshot.generatedAt = now;
    publishPlannerStatus(snapshot, emit, {
      state: "ready",
      requestId,
      targetWidgetId: resolvedWidgetId,
      message: null,
      errorCode: null,
    });
    return { widgetId: resolvedWidgetId, snapshot: structuredClone(snapshot) };
  } catch (error: unknown) {
    const errorCode: BridgeErrorCode =
      error instanceof BridgeRpcError ? error.code : "INTERNAL_ERROR";
    const message = error instanceof Error ? error.message : BRIDGE_ERROR_MESSAGES.INVALID_RESPONSE;
    publishPlannerStatus(snapshot, emit, {
      state: "error",
      requestId,
      targetWidgetId: requestedTarget,
      message,
      errorCode,
    });
    throw error;
  }
}
