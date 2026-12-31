// 实现 Mock 对话助手的偏好记忆保存与开放工作台创意组件及一键提案胶囊场景执行器。
import {
  BRIDGE_CONSTANTS,
  MOCK_ASSISTANT_CREATIVE_CONSTANTS,
  MOCK_ASSISTANT_MESSAGES,
  MOCK_ASSISTANT_WORKBENCH_CREATE_KEYWORDS,
  MOCK_ASSISTANT_WORKBENCH_SUGGESTIONS,
} from "./constants";
import type { MockAssistantOutcome, MockAssistantTurnContext } from "./mockAssistantHandlers";
import { allocateMockPromptSlot, archiveEvictedWidgets } from "./mockPromptOps";
import { computeDeterministicHex64, escapeHtml } from "./mockPromptTemplates";
import type { SandboxWidgetInstance } from "./types";

/** 构造使用沙箱 Apple Liquid Glass 交互原语的互动专注冲刺工作台微组件 HTML。 */
function buildMockWorkbenchSandboxHtml(title: string, projectName: string): string {
  const safeTitle = escapeHtml(title);
  const safeProject = escapeHtml(projectName);
  return [
    '<div style="height:100%;display:flex;flex-direction:column;justify-content:space-between;gap:8px;">',
    '<div style="display:flex;align-items:center;justify-content:space-between;gap:6px;">',
    `<span class="sd-truncate" style="font-size:12px;font-weight:600;color:var(--sd-text-primary)">${safeTitle}</span>`,
    `<span class="sd-badge">${safeProject}</span>`,
    "</div>",
    '<div class="sd-segmented" role="tablist">',
    '<button type="button" class="sd-segmented-btn sd-segmented-btn--active" data-mode="focus">专注 25m</button>',
    '<button type="button" class="sd-segmented-btn" data-mode="review">审校 10m</button>',
    "</div>",
    '<div style="display:flex;align-items:center;justify-content:space-between;gap:8px;">',
    '<span id="sd-wb-clock" class="sd-hero-value sd-mono-tabular" style="font-size:22px;line-height:26px;">25:00</span>',
    '<div style="display:flex;align-items:center;gap:6px;">',
    '<button id="sd-wb-toggle" type="button" class="sd-btn-primary">开始专注</button>',
    '<button id="sd-wb-reset" type="button" class="sd-btn">重置</button>',
    "</div>",
    "</div>",
    "</div>",
    '<script>(function(){var clock=document.getElementById("sd-wb-clock");var toggle=document.getElementById("sd-wb-toggle");var reset=document.getElementById("sd-wb-reset");var tabs=document.querySelectorAll(".sd-segmented-btn");var active=false;var secs=1500;function paint(){var m=Math.floor(secs/60);var s=secs%60;if(clock){clock.textContent=String(m).padStart(2,"0")+":"+String(s).padStart(2,"0");}}for(var i=0;i<tabs.length;i+=1){tabs[i].addEventListener("click",function(e){for(var j=0;j<tabs.length;j+=1){tabs[j].classList.remove("sd-segmented-btn--active");}e.currentTarget.classList.add("sd-segmented-btn--active");secs=e.currentTarget.dataset.mode==="review"?600:1500;active=false;if(toggle){toggle.textContent="开始专注";}paint();});}if(toggle){toggle.addEventListener("click",function(){active=!active;toggle.textContent=active?"暂停":"继续专注";});}if(reset){reset.addEventListener("click",function(){active=false;secs=1500;if(toggle){toggle.textContent="开始专注";}paint();});}paint();})();</script>',
  ].join("");
}

/** 创建开放工作台定制场景下的互动专注冲刺沙箱小组件实例。 */
function createMockWorkbenchWidget(
  ctx: MockAssistantTurnContext,
  message: string,
): SandboxWidgetInstance {
  const sizeHint = MOCK_ASSISTANT_CREATIVE_CONSTANTS.WORKBENCH_WIDGET_SIZE;
  const allocation = allocateMockPromptSlot(ctx.snapshot, sizeHint);
  archiveEvictedWidgets(ctx.snapshot, allocation.evictedIds, ctx.now);
  const id = `${BRIDGE_CONSTANTS.MOCK_PROMPT_WIDGET_ID_PREFIX}${ctx.nextWidgetSeq()}`;
  const title = MOCK_ASSISTANT_CREATIVE_CONSTANTS.WORKBENCH_WIDGET_TITLE;
  const activeProject = ctx.snapshot.signals["projects.recent"].items[0]?.name ?? "工作区";
  const html = buildMockWorkbenchSandboxHtml(title, activeProject);
  const widget: SandboxWidgetInstance = {
    id,
    title,
    renderMode: "sandbox",
    source: "user_prompt",
    status: "active",
    locked: false,
    sizeHint,
    grid: allocation.grid,
    priorityScore: BRIDGE_CONSTANTS.MOCK_PROMPT_DEFAULT_PRIORITY,
    userPrompt: message,
    capabilities: { subscriptions: ["system.time"], actions: ["copy_text"], storage: true },
    state: {},
    version: 1,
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

/** 执行用户偏好记忆保存场景，调用 save_user_preference 原子工具且不污染撤销栈。 */
export function executeMockPreferenceIntent(
  ctx: MockAssistantTurnContext,
  message: string,
): MockAssistantOutcome {
  const callId = ctx.beginTool("save_user_preference", MOCK_ASSISTANT_MESSAGES.SAVING_PREFERENCE);
  const excerpt = message.slice(0, MOCK_ASSISTANT_CREATIVE_CONSTANTS.PREFERENCE_SUMMARY_MAX_LEN);
  const summary = `${MOCK_ASSISTANT_CREATIVE_CONSTANTS.PREFERENCE_SUMMARY_PREFIX}${excerpt}`;
  ctx.finishTool(callId, "save_user_preference", "completed", summary, []);
  return {
    reply: `已脱敏记录你的长期偏好（${excerpt}），后续新建组件与桌面排布会自动参考该习惯；你随时可在原生设置窗口「AI 记忆与偏好」中查看或清除。`,
    canUndo: false,
    visualScore: null,
    pendingConfirmation: null,
  };
}

/** 执行开放工作台定制与实用小组件灵感推荐场景，返回创意组件及 3 枚可一键点击提案胶囊。 */
export function executeMockWorkbenchIntent(
  ctx: MockAssistantTurnContext,
  message: string,
): MockAssistantOutcome {
  const lowered = message.toLowerCase();
  const shouldCreate = MOCK_ASSISTANT_WORKBENCH_CREATE_KEYWORDS.some((kw) =>
    lowered.includes(kw.toLowerCase()),
  );
  if (!shouldCreate) {
    const listId = ctx.beginTool("list_widgets", MOCK_ASSISTANT_MESSAGES.PLANNING_WORKBENCH);
    ctx.finishTool(
      listId,
      "list_widgets",
      "completed",
      `已分析 ${ctx.snapshot.widgets.length} 项组件与实时信号`,
      [],
    );
    return {
      reply:
        "结合你当前的活跃项目、本地端口与桌面空缺，推荐先补充互动效率或活数据监控类微组件。可直接点击下方提案一键落地：",
      canUndo: false,
      visualScore: null,
      pendingConfirmation: null,
      suggestions: [...MOCK_ASSISTANT_WORKBENCH_SUGGESTIONS],
    };
  }
  ctx.saveCheckpoint();
  const designId = ctx.beginTool("design_widget", MOCK_ASSISTANT_MESSAGES.PLANNING_WORKBENCH);
  const created = createMockWorkbenchWidget(ctx, message);
  ctx.pushSnapshot();
  ctx.finishTool(designId, "design_widget", "completed", created.title, [created.id]);
  const capId = ctx.beginTool("capture_widget_snapshot", MOCK_ASSISTANT_MESSAGES.CAPTURING_WIDGET);
  ctx.finishTool(
    capId,
    "capture_widget_snapshot",
    "completed",
    `视觉自检 ${BRIDGE_CONSTANTS.MOCK_ASSISTANT_CREATE_SCORE}/100`,
    [created.id],
  );
  return {
    reply: `已结合你当前的工作区信号定制「${created.title}」互动沙箱组件（视觉自检 ${BRIDGE_CONSTANTS.MOCK_ASSISTANT_CREATE_SCORE}/100）。你还可以一键继续扩展工作台：`,
    canUndo: true,
    visualScore: BRIDGE_CONSTANTS.MOCK_ASSISTANT_CREATE_SCORE,
    pendingConfirmation: null,
    suggestions: [...MOCK_ASSISTANT_WORKBENCH_SUGGESTIONS],
  };
}
