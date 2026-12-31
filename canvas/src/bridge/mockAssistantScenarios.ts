// 实现 Mock 对话助手的只读检查、整桌整理、壁纸替换、新建组件、单组件调整与历史恢复场景执行器。
import {
  BRIDGE_CONSTANTS,
  MOCK_ASSISTANT_CLOCK_KEYWORDS,
  MOCK_ASSISTANT_MESSAGES,
  MOCK_THEME_DEFAULTS,
  MOCK_WALLPAPER_DARK_KEYWORDS,
  MOCK_WALLPAPER_LIGHT_KEYWORDS,
  MOCK_WALLPAPER_TONE_LABELS,
} from "./constants";
import {
  type MockAssistantOutcome,
  type MockAssistantTurnContext,
  buildLockedConfirmation,
  computeNextSingleWidgetGrid,
  createMockClockWidget,
} from "./mockAssistantHandlers";
import { arrangeWidgetsRespectingLocks } from "./mockLayoutOps";
import {
  allocateMockPromptSlot,
  applyInPlacePromptTweak,
  archiveEvictedWidgets,
  buildNewPromptWidget,
  derivePromptTitle,
  resolveNewPromptSizeHint,
} from "./mockPromptOps";
import { restoreMockWidget } from "./mockWidgetOps";
import type { ThemeState, WidgetInstance } from "./types";

export {
  executeMockPreferenceIntent,
  executeMockWorkbenchIntent,
} from "./mockAssistantCreativeScenarios";

/** 执行只读桌面检查与排版美学诊断，严格零改动桌面与零撤销记录。 */
export function executeMockInspectIntent(ctx: MockAssistantTurnContext): MockAssistantOutcome {
  const listId = ctx.beginTool("list_widgets", MOCK_ASSISTANT_MESSAGES.LISTING_WIDGETS);
  const widgets = ctx.snapshot.widgets;
  ctx.finishTool(listId, "list_widgets", "completed", `活跃 ${widgets.length} 项`, []);
  const capId = ctx.beginTool(
    "capture_desktop_snapshot",
    MOCK_ASSISTANT_MESSAGES.CAPTURING_DESKTOP,
  );
  const totalCells = ctx.snapshot.grid.columns * ctx.snapshot.grid.rows;
  const usedCells = widgets.reduce((sum, item) => sum + item.grid.w * item.grid.h, 0);
  const coveragePct = totalCells > 0 ? Math.round((usedCells / totalCells) * 100) : 0;
  const lockedCount = widgets.filter((item) => item.locked).length;
  const score =
    usedCells / Math.max(1, totalCells) <= ctx.snapshot.grid.maxCoverageRatio
      ? BRIDGE_CONSTANTS.MOCK_ASSISTANT_INSPECT_PASS_SCORE
      : BRIDGE_CONSTANTS.MOCK_ASSISTANT_INSPECT_WARN_SCORE;
  ctx.finishTool(
    capId,
    "capture_desktop_snapshot",
    "completed",
    `覆盖率 ${coveragePct}% · ${score}/100`,
    [],
  );
  const titles = widgets.map((item) => `${item.title}${item.locked ? "（已锁）" : ""}`).join("、");
  return {
    reply: `当前桌面共有 ${widgets.length} 个活跃组件（${lockedCount} 个已锁定）：${titles || "无"}。网格覆盖率 ${coveragePct}%（${usedCells}/${totalCells} 格），排版美学评分 ${score}/100，未对桌面做任何改动。`,
    canUndo: false,
    visualScore: score,
    pendingConfirmation: null,
  };
}

/** 执行整桌 4-4-4 Bento 布局整理并在显式请求重排锁定锚点时返回二次确认。 */
export function executeMockLayoutIntent(
  ctx: MockAssistantTurnContext,
  message: string,
  includeLockedRequested: boolean,
): MockAssistantOutcome {
  const lockedWidgets = ctx.snapshot.widgets.filter((item) => item.locked);
  if (includeLockedRequested && lockedWidgets.length > 0) {
    const skipId = ctx.beginTool(
      "arrange_desktop_layout",
      MOCK_ASSISTANT_MESSAGES.ARRANGING_LAYOUT,
    );
    const ids = lockedWidgets.map((item) => item.id);
    ctx.finishTool(
      skipId,
      "arrange_desktop_layout",
      "skipped_locked",
      `锁定锚点 ${ids.length} 项待确认`,
      ids,
    );
    const confirmation = buildLockedConfirmation(
      ctx,
      "arrange_layout",
      lockedWidgets,
      message,
      MOCK_ASSISTANT_MESSAGES.LOCKED_CONFIRM_LAYOUT_PREFIX,
      MOCK_ASSISTANT_MESSAGES.LOCKED_CONFIRM_LAYOUT_SUFFIX,
    );
    return {
      reply: `检测到 ${lockedWidgets.length} 个已锁定锚点，请确认是否将其一并纳入 4-4-4 布局重排。`,
      canUndo: false,
      visualScore: null,
      pendingConfirmation: confirmation,
    };
  }
  ctx.saveCheckpoint();
  const arrId = ctx.beginTool("arrange_desktop_layout", MOCK_ASSISTANT_MESSAGES.ARRANGING_LAYOUT);
  const movedIds = arrangeWidgetsRespectingLocks(ctx.snapshot, ctx.now, new Set());
  ctx.pushSnapshot();
  ctx.finishTool(
    arrId,
    "arrange_desktop_layout",
    "completed",
    `整理完成（重排 ${movedIds.length} 项）`,
    movedIds,
  );
  const capId = ctx.beginTool(
    "capture_desktop_snapshot",
    MOCK_ASSISTANT_MESSAGES.CAPTURING_DESKTOP,
  );
  ctx.finishTool(
    capId,
    "capture_desktop_snapshot",
    "completed",
    `美学评分 ${BRIDGE_CONSTANTS.MOCK_ASSISTANT_LAYOUT_SCORE}/100`,
    [],
  );
  return {
    reply: `已完成桌面 4-4-4 Bento 布局整理（严格绕开 ${lockedWidgets.length} 个已锁定锚点），可视化审校评分 ${BRIDGE_CONSTANTS.MOCK_ASSISTANT_LAYOUT_SCORE}/100。`,
    canUndo: true,
    visualScore: BRIDGE_CONSTANTS.MOCK_ASSISTANT_LAYOUT_SCORE,
    pendingConfirmation: null,
  };
}

/** 执行新建模拟时钟或自定义沙箱/Schema 小组件并进行视觉自检评分。 */
export function executeMockDesignIntent(
  ctx: MockAssistantTurnContext,
  message: string,
): MockAssistantOutcome {
  ctx.saveCheckpoint();
  const isClock = MOCK_ASSISTANT_CLOCK_KEYWORDS.some((kw) => message.toLowerCase().includes(kw));
  const designId = ctx.beginTool(
    "design_widget",
    isClock ? MOCK_ASSISTANT_MESSAGES.DESIGNING_CLOCK : MOCK_ASSISTANT_MESSAGES.DESIGNING_WIDGET,
  );
  let created: WidgetInstance;
  if (isClock) {
    created = createMockClockWidget(ctx, message);
  } else {
    const sizeHint = resolveNewPromptSizeHint(message);
    const allocation = allocateMockPromptSlot(ctx.snapshot, sizeHint);
    archiveEvictedWidgets(ctx.snapshot, allocation.evictedIds, ctx.now);
    const newId = `${BRIDGE_CONSTANTS.MOCK_PROMPT_WIDGET_ID_PREFIX}${ctx.nextWidgetSeq()}`;
    created = buildNewPromptWidget(
      newId,
      message,
      allocation.grid,
      sizeHint,
      ctx.now,
      ctx.snapshot.signals["system.time"].now,
    );
    ctx.snapshot.widgets.push(created);
    ctx.snapshot.generatedAt = ctx.now;
  }
  ctx.pushSnapshot();
  ctx.finishTool(
    designId,
    "design_widget",
    "completed",
    derivePromptTitle(created.title, created.id),
    [created.id],
  );
  const capId = ctx.beginTool("capture_widget_snapshot", MOCK_ASSISTANT_MESSAGES.CAPTURING_WIDGET);
  ctx.finishTool(
    capId,
    "capture_widget_snapshot",
    "completed",
    `视觉自检 ${BRIDGE_CONSTANTS.MOCK_ASSISTANT_CREATE_SCORE}/100`,
    [created.id],
  );
  return {
    reply: `已为你新建「${created.title}」并放置于桌面空位，组件视觉自检评分 ${BRIDGE_CONSTANTS.MOCK_ASSISTANT_CREATE_SCORE}/100。`,
    canUndo: true,
    visualScore: BRIDGE_CONSTANTS.MOCK_ASSISTANT_CREATE_SCORE,
    pendingConfirmation: null,
  };
}

/** 执行单个目标组件的锁定或解锁状态变更。 */
function executeMockLockToggle(
  ctx: MockAssistantTurnContext,
  target: WidgetInstance,
  message: string,
): MockAssistantOutcome {
  ctx.saveCheckpoint();
  const lockId = ctx.beginTool("set_widget_lock", MOCK_ASSISTANT_MESSAGES.LOCKING_WIDGET);
  const nextLocked = !message.includes("解锁") && !message.includes("解除锁定");
  target.locked = nextLocked;
  target.version += 1;
  target.updatedAt = ctx.now;
  ctx.snapshot.generatedAt = ctx.now;
  ctx.pushSnapshot();
  ctx.finishTool(lockId, "set_widget_lock", "completed", nextLocked ? "已锁定" : "已解锁", [
    target.id,
  ]);
  return {
    reply: `已将「${target.title}」设为${nextLocked ? "锁定保护" : "可自动整理"}状态。`,
    canUndo: true,
    visualScore: null,
    pendingConfirmation: null,
  };
}

/** 执行单个目标组件的移动缩放并在涉锁时返回二次确认卡。 */
function executeMockSingleMoveResize(
  ctx: MockAssistantTurnContext,
  target: WidgetInstance,
  message: string,
): MockAssistantOutcome {
  if (target.locked) {
    const skipId = ctx.beginTool("move_resize_widgets", MOCK_ASSISTANT_MESSAGES.MOVING_WIDGET);
    ctx.finishTool(skipId, "move_resize_widgets", "skipped_locked", `跳过已锁定：${target.title}`, [
      target.id,
    ]);
    const confirmation = buildLockedConfirmation(
      ctx,
      "move_resize",
      [target],
      message,
      MOCK_ASSISTANT_MESSAGES.LOCKED_CONFIRM_MOVE_PREFIX,
      MOCK_ASSISTANT_MESSAGES.LOCKED_CONFIRM_MOVE_SUFFIX,
    );
    return {
      reply: `「${target.title}」当前已锁定，未自动移动或缩放，请在下方确认是否调整。`,
      canUndo: false,
      visualScore: null,
      pendingConfirmation: confirmation,
    };
  }
  ctx.saveCheckpoint();
  const moveId = ctx.beginTool("move_resize_widgets", MOCK_ASSISTANT_MESSAGES.MOVING_WIDGET);
  const others = ctx.snapshot.widgets.filter((w) => w.id !== target.id).map((w) => w.grid);
  target.grid = computeNextSingleWidgetGrid(target, message, ctx.snapshot.grid, others);
  target.version += 1;
  target.updatedAt = ctx.now;
  ctx.snapshot.generatedAt = ctx.now;
  ctx.pushSnapshot();
  ctx.finishTool(
    moveId,
    "move_resize_widgets",
    "completed",
    `${target.title} ${target.grid.w}×${target.grid.h}`,
    [target.id],
  );
  return {
    reply: `已调整「${target.title}」至 (${target.grid.x},${target.grid.y}) 尺寸 ${target.grid.w}×${target.grid.h}。`,
    canUndo: true,
    visualScore: null,
    pendingConfirmation: null,
  };
}

/** 执行针对单个目标组件的锁定切换、移动缩放或原地美化微调。 */
export function executeMockSingleWidgetIntent(
  ctx: MockAssistantTurnContext,
  target: WidgetInstance,
  message: string,
  isMoveResize: boolean,
): MockAssistantOutcome {
  if (message.includes("解锁") || message.includes("解除锁定") || message.includes("锁定")) {
    return executeMockLockToggle(ctx, target, message);
  }
  if (isMoveResize) {
    return executeMockSingleMoveResize(ctx, target, message);
  }
  ctx.saveCheckpoint();
  const editId = ctx.beginTool("beautify_or_edit_widget", MOCK_ASSISTANT_MESSAGES.EDITING_WIDGET);
  applyInPlacePromptTweak(target, message, ctx.now, ctx.snapshot.signals["system.time"].now);
  ctx.snapshot.generatedAt = ctx.now;
  ctx.pushSnapshot();
  ctx.finishTool(editId, "beautify_or_edit_widget", "completed", target.title, [target.id]);
  const capId = ctx.beginTool("capture_widget_snapshot", MOCK_ASSISTANT_MESSAGES.CAPTURING_WIDGET);
  ctx.finishTool(
    capId,
    "capture_widget_snapshot",
    "completed",
    `视觉自检 ${BRIDGE_CONSTANTS.MOCK_ASSISTANT_EDIT_SCORE}/100`,
    [target.id],
  );
  return {
    reply: `已原地美化并更新「${target.title}」，视觉自检评分 ${BRIDGE_CONSTANTS.MOCK_ASSISTANT_EDIT_SCORE}/100。`,
    canUndo: true,
    visualScore: BRIDGE_CONSTANTS.MOCK_ASSISTANT_EDIT_SCORE,
    pendingConfirmation: null,
  };
}

/** 执行从历史收纳抽屉恢复指定或最近归档小组件的流程。 */
export function executeMockRestoreIntent(
  ctx: MockAssistantTurnContext,
  message: string,
): MockAssistantOutcome {
  const archived = ctx.snapshot.archivedWidgets;
  const target =
    archived.find((item) => message.includes(item.title) || message.includes(item.id)) ??
    archived[0];
  if (target === undefined) {
    return {
      reply: "历史抽屉当前为空，暂无可恢复的小组件。",
      canUndo: false,
      visualScore: null,
      pendingConfirmation: null,
    };
  }
  ctx.saveCheckpoint();
  const callId = ctx.beginTool("restore_widgets", MOCK_ASSISTANT_MESSAGES.RESTORING_WIDGET);
  restoreMockWidget(ctx.snapshot, target.id, false);
  ctx.pushSnapshot();
  ctx.finishTool(callId, "restore_widgets", "completed", target.title, [target.id]);
  return {
    reply: `已从历史抽屉恢复「${target.title}」至桌面空位。`,
    canUndo: true,
    visualScore: null,
    pendingConfirmation: null,
  };
}

/** 根据用户壁纸偏好与当前主题确定性推导替换后的壁纸色调与相对亮度。 */
function resolveNextWallpaperTheme(current: ThemeState, message: string): ThemeState {
  const lowered = message.toLowerCase();
  const wantsDark = MOCK_WALLPAPER_DARK_KEYWORDS.some((kw) => lowered.includes(kw));
  const wantsLight = MOCK_WALLPAPER_LIGHT_KEYWORDS.some((kw) => lowered.includes(kw));
  if (wantsDark && !wantsLight) {
    const luminance =
      current.wallpaperTone === "dark" &&
      current.wallpaperLuminance === MOCK_THEME_DEFAULTS.LUMINANCE_DARK_GENERATED
        ? MOCK_THEME_DEFAULTS.LUMINANCE_DARK
        : MOCK_THEME_DEFAULTS.LUMINANCE_DARK_GENERATED;
    return { ...current, wallpaperTone: "dark", wallpaperLuminance: luminance };
  }
  if (wantsLight && !wantsDark) {
    const luminance =
      current.wallpaperTone === "light" &&
      current.wallpaperLuminance === MOCK_THEME_DEFAULTS.LUMINANCE_LIGHT_GENERATED
        ? MOCK_THEME_DEFAULTS.LUMINANCE_LIGHT
        : MOCK_THEME_DEFAULTS.LUMINANCE_LIGHT_GENERATED;
    return { ...current, wallpaperTone: "light", wallpaperLuminance: luminance };
  }
  if (current.wallpaperTone === "vibrant") {
    const targetTone = current.appearance === "light" ? "light" : "dark";
    const luminance =
      targetTone === "light"
        ? MOCK_THEME_DEFAULTS.LUMINANCE_LIGHT_GENERATED
        : MOCK_THEME_DEFAULTS.LUMINANCE_DARK_GENERATED;
    return { ...current, wallpaperTone: targetTone, wallpaperLuminance: luminance };
  }
  return {
    ...current,
    wallpaperTone: "vibrant",
    wallpaperLuminance: MOCK_THEME_DEFAULTS.LUMINANCE_VIBRANT,
  };
}

/** 执行离屏视觉对比度评估并生成替换适配壁纸，同步推送主题更新与可撤销检查点。 */
export function executeMockWallpaperIntent(
  ctx: MockAssistantTurnContext,
  message: string,
): MockAssistantOutcome {
  ctx.saveCheckpoint();
  const capId = ctx.beginTool(
    "capture_desktop_snapshot",
    MOCK_ASSISTANT_MESSAGES.CAPTURING_DESKTOP,
  );
  ctx.finishTool(
    capId,
    "capture_desktop_snapshot",
    "completed",
    MOCK_ASSISTANT_MESSAGES.WALLPAPER_CAPTURE_SUMMARY,
    [],
  );
  const wallId = ctx.beginTool(
    "generate_and_apply_wallpaper",
    MOCK_ASSISTANT_MESSAGES.GENERATING_WALLPAPER,
  );
  const nextTheme = resolveNextWallpaperTheme(ctx.snapshot.theme, message);
  ctx.snapshot.theme = nextTheme;
  ctx.snapshot.generatedAt = ctx.now;
  ctx.pushTheme();
  ctx.pushSnapshot();
  const toneLabel = MOCK_WALLPAPER_TONE_LABELS[nextTheme.wallpaperTone];
  ctx.finishTool(wallId, "generate_and_apply_wallpaper", "completed", `已切换${toneLabel}壁纸`, []);
  return {
    reply: `已完成桌面视觉对比度评估，并生成替换了适配当前液态玻璃组件的${toneLabel}壁纸（亮度 ${nextTheme.wallpaperLuminance}），画布玻璃参数已同步刷新，可随时一键撤销恢复原壁纸。`,
    canUndo: true,
    visualScore: BRIDGE_CONSTANTS.MOCK_ASSISTANT_WALLPAPER_SCORE,
    pendingConfirmation: null,
  };
}
