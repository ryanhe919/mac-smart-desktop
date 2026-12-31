// 基于权威 StateSnapshot 实时信号、工具链与桌面组件空缺纯函数推导 4 枚动态创意建议芯片。
import type { RustPluginSummary, StateSnapshot, WidgetInstance } from "@bridge/types";
import {
  CONTEXTUAL_SUGGESTION_ITEMS,
  CONTEXTUAL_SUGGESTION_MATCHERS,
  type PromptSuggestionItem,
} from "./constants";

/** 将单个小组件的标识、标题与需求文案拼接为小写检索引擎文本。 */
function buildWidgetSearchText(widget: WidgetInstance): string {
  return `${widget.id} ${widget.title} ${widget.userPrompt ?? ""}`.toLowerCase();
}

/** 判断活跃桌面中是否存在命中任意关键词的自定义沙箱微组件。 */
function hasMatchingSandboxWidget(
  widgets: readonly WidgetInstance[],
  keywords: readonly string[],
): boolean {
  return widgets.some((widget) => {
    if (widget.renderMode !== "sandbox") {
      return false;
    }
    const text = buildWidgetSearchText(widget);
    return keywords.some((keyword) => text.includes(keyword));
  });
}

/** 判断活跃桌面中是否存在命中任意关键词的组件（不限渲染模式）。 */
function hasMatchingWidget(
  widgets: readonly WidgetInstance[],
  keywords: readonly string[],
): boolean {
  return widgets.some((widget) => {
    const text = buildWidgetSearchText(widget);
    return keywords.some((keyword) => text.includes(keyword));
  });
}

/** 判断已注册 Rust 插件列表中是否存在正在运行的硬件或系统监控类插件。 */
function hasRunningHardwarePlugin(plugins: readonly RustPluginSummary[]): boolean {
  return plugins.some((plugin) => {
    if (plugin.status !== CONTEXTUAL_SUGGESTION_MATCHERS.RUNNING_PLUGIN_STATUS) {
      return false;
    }
    const text =
      `${plugin.id} ${plugin.name} ${plugin.description} ${plugin.topics.join(" ")}`.toLowerCase();
    return CONTEXTUAL_SUGGESTION_MATCHERS.HARDWARE_PLUGIN_KEYWORDS.some((keyword) =>
      text.includes(keyword),
    );
  });
}

/** 推导槽位 1 工作台升级主推创意建议。 */
function resolveWorkspaceUpgradeSlot(snapshot: StateSnapshot): PromptSuggestionItem {
  return snapshot.signals["projects.recent"].items.length > 0
    ? CONTEXTUAL_SUGGESTION_ITEMS.WORKBENCH_ACTIVE
    : CONTEXTUAL_SUGGESTION_ITEMS.WORKBENCH_FRESH;
}

/** 推导槽位 2 紧扣实时信号与桌面空缺的活数据创意小组件建议。 */
function resolveLiveDataWidgetSlot(snapshot: StateSnapshot): PromptSuggestionItem {
  const hasDirtyOrAhead = snapshot.signals["projects.recent"].items.some(
    (item) => item.dirtyCount > 0 || item.aheadCount > 0,
  );
  if (
    hasDirtyOrAhead &&
    !hasMatchingSandboxWidget(snapshot.widgets, CONTEXTUAL_SUGGESTION_MATCHERS.GIT_SANDBOX_KEYWORDS)
  ) {
    return CONTEXTUAL_SUGGESTION_ITEMS.GIT_SPRINT;
  }
  if (
    snapshot.signals["ports.listening"].items.length > 0 &&
    !hasMatchingSandboxWidget(
      snapshot.widgets,
      CONTEXTUAL_SUGGESTION_MATCHERS.SERVICE_SANDBOX_KEYWORDS,
    )
  ) {
    return CONTEXTUAL_SUGGESTION_ITEMS.SERVICE_HEALTH;
  }
  if (
    snapshot.signals["chrome.recent"].items.length > 0 &&
    !hasMatchingSandboxWidget(
      snapshot.widgets,
      CONTEXTUAL_SUGGESTION_MATCHERS.CHROME_SANDBOX_KEYWORDS,
    )
  ) {
    return CONTEXTUAL_SUGGESTION_ITEMS.CHROME_SHELF;
  }
  return CONTEXTUAL_SUGGESTION_ITEMS.FOCUS_POMODORO;
}

/** 推导槽位 3 原生 Rust 采集插件或互动效率工具建议。 */
function resolveNativeOrUtilitySlot(
  snapshot: StateSnapshot,
  slot2: PromptSuggestionItem,
): PromptSuggestionItem {
  if (snapshot.rustToolchain.available && !hasRunningHardwarePlugin(snapshot.plugins)) {
    return CONTEXTUAL_SUGGESTION_ITEMS.RUST_HARDWARE;
  }
  const hasTimerWidget = hasMatchingWidget(
    snapshot.widgets,
    CONTEXTUAL_SUGGESTION_MATCHERS.POMODORO_WIDGET_KEYWORDS,
  );
  if (!hasTimerWidget && slot2.id !== CONTEXTUAL_SUGGESTION_ITEMS.FOCUS_POMODORO.id) {
    return CONTEXTUAL_SUGGESTION_ITEMS.POMODORO_TODO;
  }
  return CONTEXTUAL_SUGGESTION_ITEMS.DEV_TOOLBOX;
}

/** 依据当前桌面实时信号、本机工具链与组件空缺确定性推导恰好 4 枚创意建议芯片。 */
export function deriveContextualSuggestions(
  snapshot: StateSnapshot,
): readonly PromptSuggestionItem[] {
  const slot1 = resolveWorkspaceUpgradeSlot(snapshot);
  const slot2 = resolveLiveDataWidgetSlot(snapshot);
  const slot3 = resolveNativeOrUtilitySlot(snapshot, slot2);
  const slot4 = CONTEXTUAL_SUGGESTION_ITEMS.BEAUTIFY_LAYOUT;
  return [slot1, slot2, slot3, slot4];
}
