// 验证 Mock Bridge 收到清理多余组件指令时精准收纳未锁定自定义组件并保留核心组件与已锁定锚点。
import {
  BRIDGE_CONSTANTS,
  BRIDGE_EVENT_TOPICS,
  BRIDGE_METHODS,
  type GridRect,
  type PlannerStatusPayload,
  type SchemaWidgetInstance,
  type StateSnapshot,
  createMockBridge,
} from "@bridge/index";
import { afterEach, describe, expect, it } from "vitest";
import { cloneFixtureSnapshot, resetDom } from "./bentoTestSupport";
import { BENTO_AI_TEST_CONSTANTS, BRIDGE_INTEGRATION_CONSTANTS } from "./constants";

/** 构造用于验证 Mock 清理策略的额外自定义来源小组件实例。 */
function makeCustomPromptWidget(
  id: string,
  grid: GridRect,
  locked: boolean,
  priorityScore: number,
): SchemaWidgetInstance {
  return {
    id,
    title: id,
    renderMode: "schema",
    source: "user_prompt",
    status: "active",
    locked,
    sizeHint: "S",
    grid,
    priorityScore,
    userPrompt: id,
    capabilities: { subscriptions: [], actions: ["copy_text"], storage: true },
    state: {},
    version: 1,
    createdAt: BRIDGE_INTEGRATION_CONSTANTS.VALID_TS_MS,
    updatedAt: BRIDGE_INTEGRATION_CONSTANTS.VALID_TS_MS,
    lastInteractedAt: BRIDGE_INTEGRATION_CONSTANTS.VALID_TS_MS,
    spec: {
      schemaVersion: 1,
      template: "quick_note",
      config: { placeholder: id, monospace: true, copyable: true },
    },
  };
}

/** 构造包含五张核心组件、一张额外锁定锚点与两张额外未锁定自定义组件的测试快照。 */
function buildSnapshotWithExtraWidgets(): {
  snapshot: StateSnapshot;
  initialArchivedCount: number;
} {
  const snapshot = cloneFixtureSnapshot();
  const initialArchivedCount = snapshot.archivedWidgets.length;
  snapshot.widgets.push(
    makeCustomPromptWidget(
      BENTO_AI_TEST_CONSTANTS.MOCK_EXTRA_LOCKED_ANCHOR_ID,
      BENTO_AI_TEST_CONSTANTS.MOCK_EXTRA_LOCKED_ANCHOR_GRID,
      true,
      0.9,
    ),
    makeCustomPromptWidget(
      BENTO_AI_TEST_CONSTANTS.MOCK_EXTRA_UNLOCKED_A_ID,
      BENTO_AI_TEST_CONSTANTS.MOCK_EXTRA_UNLOCKED_A_GRID,
      false,
      0.3,
    ),
    makeCustomPromptWidget(
      BENTO_AI_TEST_CONSTANTS.MOCK_EXTRA_UNLOCKED_B_ID,
      BENTO_AI_TEST_CONSTANTS.MOCK_EXTRA_UNLOCKED_B_GRID,
      false,
      0.35,
    ),
  );
  return { snapshot, initialArchivedCount };
}

/** 断言清理多余组件后的权威快照保留五张核心卡与已锁定锚点并收纳两张额外未锁定组件。 */
function assertPrunedSnapshotState(snapshot: StateSnapshot, initialArchivedCount: number): void {
  const activeIds = snapshot.widgets.map((item) => item.id);
  expect(activeIds).toHaveLength(BENTO_AI_TEST_CONSTANTS.MOCK_PRUNE_RETAINED_ACTIVE_COUNT);
  for (const coreId of BRIDGE_INTEGRATION_CONSTANTS.EXPECTED_FIXTURE_WIDGET_IDS) {
    expect(activeIds).toContain(coreId);
  }
  const keptLocked = snapshot.widgets.find(
    (item) => item.id === BENTO_AI_TEST_CONSTANTS.MOCK_EXTRA_LOCKED_ANCHOR_ID,
  );
  expect(keptLocked?.locked).toBe(true);
  expect(keptLocked?.grid).toEqual(BENTO_AI_TEST_CONSTANTS.MOCK_EXTRA_LOCKED_ANCHOR_GRID);

  expect(activeIds).not.toContain(BENTO_AI_TEST_CONSTANTS.MOCK_EXTRA_UNLOCKED_A_ID);
  expect(activeIds).not.toContain(BENTO_AI_TEST_CONSTANTS.MOCK_EXTRA_UNLOCKED_B_ID);
  expect(snapshot.archivedWidgets).toHaveLength(initialArchivedCount + 2);
  for (const archivedId of [
    BENTO_AI_TEST_CONSTANTS.MOCK_EXTRA_UNLOCKED_A_ID,
    BENTO_AI_TEST_CONSTANTS.MOCK_EXTRA_UNLOCKED_B_ID,
  ]) {
    const item = snapshot.archivedWidgets.find((entry) => entry.id === archivedId);
    expect(item?.status).toBe("archived");
    expect(item?.version).toBe(2);
  }
}

describe("Mock Bridge redundant widget pruning", () => {
  afterEach(() => {
    resetDom();
  });

  it("archives extra unlocked user_prompt widgets while keeping 5 core widgets and locked anchors", async () => {
    const { snapshot, initialArchivedCount } = buildSnapshotWithExtraWidgets();
    const bridge = createMockBridge(snapshot);
    const statuses: PlannerStatusPayload[] = [];
    const unsubscribe = bridge.subscribe(BRIDGE_EVENT_TOPICS.PLANNER_STATUS, (payload) => {
      statuses.push(payload);
    });
    try {
      const result = await bridge.request(BRIDGE_METHODS.WIDGET_SUBMIT_PROMPT, {
        prompt: BENTO_AI_TEST_CONSTANTS.MOCK_PRUNE_PROMPT,
      });
      expect(result.widgetId).toBe(BRIDGE_CONSTANTS.LAYOUT_PLAN_WIDGET_ID);
      expect(statuses.map((item) => item.state)).toEqual([
        "thinking",
        "generating",
        "generating",
        "ready",
      ]);
      assertPrunedSnapshotState(result.snapshot, initialArchivedCount);
    } finally {
      unsubscribe();
      bridge.dispose();
    }
  });
});
