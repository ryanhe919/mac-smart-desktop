// 回归验证 DF-08 快照引用去重、批量外观单次还原、Mock 外观零多余广播与沙箱首载零冗余 postMessage。
import {
  BRIDGE_EVENT_TOPICS,
  BRIDGE_METHODS,
  type BridgeClient,
  type StateSnapshot,
  type WidgetAppearance,
  createMockBridge,
} from "@bridge/index";
import { useWidgetAppearanceMutations } from "@store/appearanceMutations";
import {
  arePluginListsEquivalent,
  areRustToolchainsEquivalent,
  deduplicateSnapshot,
} from "@store/snapshotEquality";
import { act, cleanup, fireEvent, render, renderHook } from "@testing-library/react";
import { SandboxWidgetHost } from "@widgets/sandbox/SandboxWidgetHost";
import { SANDBOX_MESSAGE_TYPES } from "@widgets/sandbox/constants";
import { afterEach, describe, expect, it, vi } from "vitest";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";
import {
  PHASE2_DATAFLOW_CONSTANTS as C,
  PHASE2_THEME_FIXTURES,
  makePhase2PluginSummary,
  makePhase2SandboxWidget,
} from "./phase2DataflowConstants";

/** 克隆标准桌面快照夹具并保证深拷贝隔离。 */
function cloneFixtureSnapshot(): StateSnapshot {
  return structuredClone(desktopSnapshotFixture) as StateSnapshot;
}

/** 构造模拟按序返回递增快照的最小 BridgeClient 替身。 */
function createSequentialAppearanceClient(snapshots: readonly StateSnapshot[]): {
  client: BridgeClient;
  requestSpy: ReturnType<typeof vi.fn>;
} {
  const base = createMockBridge(cloneFixtureSnapshot());
  let callIndex = 0;
  const requestSpy = vi.fn((method: string, params: unknown) => {
    const chosen = snapshots[Math.min(callIndex, snapshots.length - 1)] ?? cloneFixtureSnapshot();
    callIndex += 1;
    const widgetId = (params as { widgetId: string }).widgetId;
    const widget = chosen.widgets.find((item) => item.id === widgetId) ?? chosen.widgets[0];
    return Promise.resolve({ widget, snapshot: chosen, method });
  });
  const client: BridgeClient = {
    ...base,
    request: (method, params) => requestSpy(method, params) as ReturnType<BridgeClient["request"]>,
  };
  return { client, requestSpy };
}

describe("DF-08 snapshot deduplication, batch appearance restore, mockAppearanceOps, and SandboxWidgetHost sync", () => {
  afterEach(() => {
    cleanup();
    vi.restoreAllMocks();
  });

  it("deduplicateSnapshot preserves prior reference on equivalent snapshots and replaces on real changes", () => {
    const first = cloneFixtureSnapshot();
    const equivalentClone = cloneFixtureSnapshot();
    expect(first).not.toBe(equivalentClone);
    expect(deduplicateSnapshot(first, equivalentClone)).toBe(first);

    const mutated = cloneFixtureSnapshot();
    const target = mutated.widgets[0];
    if (target === undefined) {
      throw new Error("Expected at least one widget in desktop snapshot fixture");
    }
    target.locked = !target.locked;
    expect(deduplicateSnapshot(first, mutated)).toBe(mutated);
  });

  it("detects plugin executionEngine, metadata, and toolchain changes even with identical timestamps", () => {
    const nativePlugin = makePhase2PluginSummary("native");
    const nativeClone = makePhase2PluginSummary("native");
    const wasmPlugin = makePhase2PluginSummary("wasm");
    const renamedPlugin = makePhase2PluginSummary("native", C.PLUGIN_NAME_V2);

    expect(arePluginListsEquivalent([nativePlugin], [nativeClone])).toBe(true);
    expect(arePluginListsEquivalent([nativePlugin], [wasmPlugin])).toBe(false);
    expect(arePluginListsEquivalent([nativePlugin], [renamedPlugin])).toBe(false);

    const base = cloneFixtureSnapshot();
    base.plugins = [nativePlugin];
    base.rustToolchain = {
      ...base.rustToolchain,
      available: true,
      rustcVersion: C.TOOLCHAIN_RUSTC_V1,
      diagnostic: null,
    };

    const sameClone = structuredClone(base);
    expect(deduplicateSnapshot(base, sameClone)).toBe(base);

    const engineChanged = structuredClone(base);
    engineChanged.plugins = [wasmPlugin];
    expect(deduplicateSnapshot(base, engineChanged)).toBe(engineChanged);

    const metadataChanged = structuredClone(base);
    metadataChanged.plugins = [renamedPlugin];
    expect(deduplicateSnapshot(base, metadataChanged)).toBe(metadataChanged);

    const toolchainChanged = structuredClone(base);
    toolchainChanged.rustToolchain = {
      ...base.rustToolchain,
      rustcVersion: C.TOOLCHAIN_RUSTC_V2,
      diagnostic: C.TOOLCHAIN_DIAGNOSTIC_NEW,
    };
    expect(areRustToolchainsEquivalent(base.rustToolchain, toolchainChanged.rustToolchain)).toBe(
      false,
    );
    expect(deduplicateSnapshot(base, toolchainChanged)).toBe(toolchainChanged);
  });

  it("restoreBatchAppearances commits only a single final snapshot after all RPCs settle", async () => {
    const snapshots = C.BATCH_WIDGET_IDS.map((_, index) => {
      const snap = cloneFixtureSnapshot();
      snap.generatedAt = C.SNAPSHOT_TIMESTAMP_BASE + index * C.SNAPSHOT_TIMESTAMP_STEP;
      return snap;
    });
    const { client, requestSpy } = createSequentialAppearanceClient(snapshots);
    let currentSnapshot: StateSnapshot | null = cloneFixtureSnapshot();
    const setSnapshotSpy = vi.fn(
      (updater: StateSnapshot | null | ((prev: StateSnapshot | null) => StateSnapshot | null)) => {
        currentSnapshot = typeof updater === "function" ? updater(currentSnapshot) : updater;
      },
    );
    const setErrorSpy = vi.fn();

    const { result } = renderHook(() =>
      useWidgetAppearanceMutations(client, setSnapshotSpy, setErrorSpy),
    );
    const restoreMap: Record<string, WidgetAppearance | null> = {};
    for (const id of C.BATCH_WIDGET_IDS) {
      restoreMap[id] = null;
    }

    await act(async () => {
      await result.current.restoreBatchAppearances(restoreMap);
    });

    expect(requestSpy).toHaveBeenCalledTimes(C.BATCH_WIDGET_IDS.length);
    expect(setSnapshotSpy).toHaveBeenCalledTimes(1);
    expect(currentSnapshot).toBe(snapshots[snapshots.length - 1]);
  });

  it("mockAppearanceOps returns updated snapshot in RPC without emitting extra state.snapshot events", async () => {
    const client = createMockBridge(cloneFixtureSnapshot());
    const snapshotEventSpy = vi.fn();
    const unsubscribe = client.subscribe(BRIDGE_EVENT_TOPICS.STATE_SNAPSHOT, snapshotEventSpy);
    const targetWidgetId = C.BATCH_WIDGET_IDS[0] ?? "w-project-pods";

    const updateResult = await client.request(BRIDGE_METHODS.WIDGET_UPDATE_APPEARANCE, {
      widgetId: targetWidgetId,
      appearance: { preset: "tinted_frost" },
    });
    expect(updateResult.widget.appearance?.preset).toBe("tinted_frost");
    expect(
      updateResult.snapshot.widgets.find((item) => item.id === targetWidgetId)?.appearance?.preset,
    ).toBe("tinted_frost");

    const pickResult = await client.request(BRIDGE_METHODS.WIDGET_PICK_BACKDROP_ASSET, {
      widgetId: targetWidgetId,
      mode: "ai_generate",
      prompt: C.MOCK_AI_BACKDROP_PROMPT,
    });
    expect(pickResult.cancelled).toBe(false);
    expect(pickResult.snapshot).not.toBeNull();
    expect(snapshotEventSpy).toHaveBeenCalledTimes(0);
    unsubscribe();
  });

  it("SandboxWidgetHost skips redundant initial-mount and unchanged onLoad postMessage dispatches", () => {
    const postMessageSpy = vi.fn();
    const fakeFrameWindow = { postMessage: postMessageSpy };
    const originalDescriptor = Object.getOwnPropertyDescriptor(
      HTMLIFrameElement.prototype,
      "contentWindow",
    );
    Object.defineProperty(HTMLIFrameElement.prototype, "contentWindow", {
      configurable: true,
      get: () => fakeFrameWindow,
    });

    try {
      const widget = makePhase2SandboxWidget(C.INITIAL_WIDGET_STATE);
      const signals = cloneFixtureSnapshot().signals;
      const view = render(
        <SandboxWidgetHost
          widget={widget}
          signals={signals}
          pluginConfig={C.INITIAL_PLUGIN_CONFIG}
          theme={PHASE2_THEME_FIXTURES.DARK}
          appearanceSync={PHASE2_THEME_FIXTURES.APPEARANCE_SYNC}
          isEditing={false}
          isInteracting={false}
          onInvokeAction={vi.fn().mockResolvedValue(undefined)}
          onUpdateState={vi.fn().mockResolvedValue(undefined)}
        />,
      );
      const iframe = view.container.querySelector("iframe");
      if (iframe === null) {
        throw new Error("Expected SandboxWidgetHost iframe element");
      }

      expect(postMessageSpy).toHaveBeenCalledTimes(0);

      fireEvent.load(iframe);
      expect(postMessageSpy).toHaveBeenCalledTimes(0);

      view.rerender(
        <SandboxWidgetHost
          widget={makePhase2SandboxWidget(C.UPDATED_WIDGET_STATE)}
          signals={signals}
          pluginConfig={C.INITIAL_PLUGIN_CONFIG}
          theme={PHASE2_THEME_FIXTURES.LIGHT}
          appearanceSync={PHASE2_THEME_FIXTURES.APPEARANCE_SYNC}
          isEditing={false}
          isInteracting={false}
          onInvokeAction={vi.fn().mockResolvedValue(undefined)}
          onUpdateState={vi.fn().mockResolvedValue(undefined)}
        />,
      );
      const dispatchedTypes = postMessageSpy.mock.calls.map(
        (call) => (call[0] as { type?: string } | undefined)?.type,
      );
      expect(dispatchedTypes).toContain(SANDBOX_MESSAGE_TYPES.THEME);
      expect(dispatchedTypes).toContain(SANDBOX_MESSAGE_TYPES.STORAGE_SYNC);
      expect(dispatchedTypes).not.toContain(SANDBOX_MESSAGE_TYPES.PLUGIN_CONFIG);

      postMessageSpy.mockClear();
      fireEvent.load(iframe);
      expect(postMessageSpy).toHaveBeenCalledTimes(2);

      postMessageSpy.mockClear();
      fireEvent.load(iframe);
      expect(postMessageSpy).toHaveBeenCalledTimes(0);
    } finally {
      if (originalDescriptor !== undefined) {
        Object.defineProperty(HTMLIFrameElement.prototype, "contentWindow", originalDescriptor);
      }
    }
  });
});
