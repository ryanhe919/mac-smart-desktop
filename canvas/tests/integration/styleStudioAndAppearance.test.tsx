// 验证 7 套外观预设渲染、WCAG 护盾计算、亮色沙箱反色与 CSP、热区联动及样式工坊批量应用撤销闭环。
import {
  BRIDGE_METHODS,
  type BridgeClient,
  type BridgeMethodMap,
  type BridgeMethodName,
  createMockBridge,
} from "@bridge/index";
import type { SandboxWidgetInstance, StateSnapshot, WidgetAppearance } from "@bridge/types";
import {
  computeDeterministicScrimAlphaMin,
  resolveScrimAlpha,
  resolveWidgetAppearance,
} from "@design-system/widgetAppearance";
import { CONTEXT_MENU_CONSTANTS } from "@features/context-menu/constants";
import { STYLE_STUDIO_CONSTANTS } from "@features/style-studio/constants";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import { collectHitRegions } from "@layout/hitRegionSync";
import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { WidgetHost } from "@widgets/core/WidgetHost";
import { SANDBOX_CONSTANTS } from "@widgets/sandbox/constants";
import { assembleSandboxDocument } from "@widgets/sandbox/sandboxDocument";
import { defaultWidgetRegistry } from "@widgets/schema/index";
import { createRef } from "react";
import { afterEach, describe, expect, it, vi } from "vitest";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";
import { App } from "../../src/App";
import { STYLE_STUDIO_TEST_CONSTANTS as C } from "./appearanceConstants";

/** 记录测试期间通过 Bridge 发送的 RPC 方法名与参数。 */
interface RecordedRpcCall {
  method: BridgeMethodName;
  params: unknown;
}

/** 构造热区 DOMRect 测试桩对象。 */
function makeRect(x: number, y: number, width: number, height: number): DOMRect {
  return {
    x,
    y,
    left: x,
    top: y,
    width,
    height,
    right: x + width,
    bottom: y + height,
    toJSON: () => ({}),
  };
}

/** 为全部标记 data-hit-region 的元素安装非零矩形测量桩并返回恢复函数。 */
function installHitRectSpy(): () => void {
  const spy = vi.spyOn(HTMLElement.prototype, "getBoundingClientRect").mockImplementation(function (
    this: HTMLElement,
  ) {
    return this.getAttribute(LAYOUT_CONSTANTS.HIT_REGION_ATTR) ===
      LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE
      ? makeRect(
          C.MOCK_CARD_LEFT_PX,
          C.MOCK_CARD_TOP_PX,
          C.MOCK_CARD_WIDTH_PX,
          C.MOCK_CARD_HEIGHT_PX,
        )
      : makeRect(0, 0, 0, 0);
  });
  return () => spy.mockRestore();
}

/** 构造记录全部 RPC 调用并基于内存 Mock 状态演进的测试桥接客户端。 */
function createRecordingBridge(): {
  client: BridgeClient;
  calls: RecordedRpcCall[];
} {
  const inner = createMockBridge();
  const calls: RecordedRpcCall[] = [];
  const client: BridgeClient = {
    mode: "native",
    request: <M extends BridgeMethodName>(method: M, params: BridgeMethodMap[M]["params"]) => {
      calls.push({ method, params });
      return inner.request(method, params);
    },
    subscribe: inner.subscribe,
    dispose: inner.dispose,
  };
  return { client, calls };
}

/** 构造用于单卡渲染与热区验证的最小桌面快照副本。 */
function cloneSnapshot(): StateSnapshot {
  return structuredClone(desktopSnapshotFixture as StateSnapshot);
}

/** 构造单卡 WidgetHost 所需的最小回调与容器属性并渲染。 */
function renderSingleHost(
  snapshot: StateSnapshot,
  appearance: WidgetAppearance | undefined,
  theme = C.DARK_SYSTEM_THEME,
) {
  const baseWidget = snapshot.widgets[0];
  if (baseWidget === undefined) {
    throw new Error("Expected at least one widget in fixture");
  }
  const styledWidget = { ...baseWidget, appearance };
  const gridRef = createRef<HTMLElement | null>();
  return render(
    <WidgetHost
      widget={styledWidget}
      allWidgets={[styledWidget]}
      grid={snapshot.grid}
      gridContainerRef={gridRef}
      signals={snapshot.signals}
      theme={theme}
      registry={defaultWidgetRegistry}
      isEditing={false}
      isPending={false}
      onToggleLock={vi.fn()}
      onOpenContextMenu={vi.fn()}
      onInvokeAction={vi.fn(async () => {})}
      onUpdateState={vi.fn(async () => {})}
      onRefreshSignals={vi.fn(async () => {})}
      onCommitPlacement={vi.fn()}
      onSnapPreviewChange={vi.fn()}
      onSyncHitRegions={vi.fn()}
      onSetDragging={vi.fn()}
      onNotifyToast={vi.fn()}
    />,
  );
}

afterEach(() => {
  cleanup();
});

describe("Widget appearance engine, sandbox ink/CSP, and HitRegion linkage", () => {
  it("renders all 7 presets with expected data attributes and computes WCAG scrim guardrails", () => {
    const snapshot = cloneSnapshot();
    for (const preset of C.ALL_PRESETS) {
      const appearance: WidgetAppearance =
        preset === "frosted_photo"
          ? {
              preset,
              backdrop: {
                kind: "image",
                image: { source: "builtin", assetRef: C.BUILTIN_BACKDROP_ID },
              },
            }
          : { preset };
      const { container, unmount } = renderSingleHost(snapshot, appearance);
      const card = container.querySelector("[data-widget-preset]");
      expect(card?.getAttribute("data-widget-preset")).toBe(preset);
      expect(card?.getAttribute("data-has-backdrop")).toBe(
        preset === "liquid_glass" || preset === "editorial_mono" ? "false" : "true",
      );
      unmount();
    }

    const lowMin = computeDeterministicScrimAlphaMin(C.SCRIM_LOW_P90);
    const highMin = computeDeterministicScrimAlphaMin(C.SCRIM_HIGH_P90);
    expect(highMin).toBeGreaterThan(lowMin);
    expect(lowMin).toBeGreaterThanOrEqual(C.SCRIM_HARD_FLOOR);

    const lightOnBright = resolveScrimAlpha(C.SCRIM_HIGH_P90, "light", 0.05, "light");
    expect(lightOnBright.alpha).toBeGreaterThanOrEqual(C.SCRIM_HIGH_P90_LIGHT_FLOOR);
    expect(lightOnBright.guardrailActive).toBe(true);

    const strongScrim = resolveScrimAlpha(C.SCRIM_LOW_P90, "strong", C.SCRIM_HARD_FLOOR, "light");
    const autoScrim = resolveScrimAlpha(C.SCRIM_LOW_P90, "auto", C.SCRIM_HARD_FLOOR, "light");
    expect(strongScrim.alpha).toBeGreaterThanOrEqual(autoScrim.alpha);
  });

  it("forces data-card-ink=light on frosted_photo sandbox iframe under light theme while keeping STRICT_CSP unchanged", () => {
    expect(SANDBOX_CONSTANTS.STRICT_CSP).toBe(C.EXPECTED_STRICT_CSP);
    expect(SANDBOX_CONSTANTS.STRICT_CSP).not.toContain("smartdesktop://");

    const appearance: WidgetAppearance = {
      preset: "frosted_photo",
      backdrop: {
        kind: "image",
        image: { source: "builtin", assetRef: C.BUILTIN_BACKDROP_ID },
      },
      inkMode: "auto",
    };
    const resolved = resolveWidgetAppearance({
      appearance,
      theme: C.LIGHT_SYSTEM_THEME,
      templateDefaultTint: null,
      templateDefaultAccent: null,
      isDragging: false,
    });
    expect(resolved.cardInk).toBe("light");
    expect(resolved.sandboxSync.cardInk).toBe("light");

    const doc = assembleSandboxDocument({
      html: C.SANDBOX_SAMPLE_HTML,
      channelToken: C.SANDBOX_CHANNEL_TOKEN,
      theme: C.LIGHT_SYSTEM_THEME,
      appearanceSync: resolved.sandboxSync,
    });
    expect(doc).toContain('data-appearance="light"');
    expect(doc).toContain('data-card-ink="light"');
    expect(doc).toContain('data-widget-preset="frosted_photo"');
    expect(doc).toContain(
      `<meta http-equiv="Content-Security-Policy" content="${C.EXPECTED_STRICT_CSP}" />`,
    );

    const snapshot = cloneSnapshot();
    const sandboxWidget: SandboxWidgetInstance = {
      ...(snapshot.archivedWidgets[1] as SandboxWidgetInstance),
      status: "active",
      appearance,
    };
    const { container } = render(
      <WidgetHost
        widget={sandboxWidget}
        allWidgets={[sandboxWidget]}
        grid={snapshot.grid}
        gridContainerRef={createRef<HTMLElement | null>()}
        signals={snapshot.signals}
        theme={C.LIGHT_SYSTEM_THEME}
        registry={defaultWidgetRegistry}
        isEditing={false}
        isPending={false}
        onToggleLock={vi.fn()}
        onOpenContextMenu={vi.fn()}
        onInvokeAction={vi.fn(async () => {})}
        onUpdateState={vi.fn(async () => {})}
        onRefreshSignals={vi.fn(async () => {})}
        onCommitPlacement={vi.fn()}
        onSnapPreviewChange={vi.fn()}
        onSyncHitRegions={vi.fn()}
        onSetDragging={vi.fn()}
        onNotifyToast={vi.fn()}
      />,
    );
    const iframe = container.querySelector("iframe");
    expect(iframe?.getAttribute("srcdoc")).toContain('data-card-ink="light"');
    expect(iframe?.getAttribute("srcdoc")).toContain(C.EXPECTED_STRICT_CSP);
  });

  it("synchronizes HitRegion cornerRadius and glassStyle with cornerStyle and opaque backdrop presets", () => {
    const restoreRects = installHitRectSpy();
    const snapshot = cloneSnapshot();
    try {
      const cases: readonly {
        appearance: WidgetAppearance;
        expectedRadius: number;
        expectedGlass: "clear" | "none";
      }[] = [
        {
          appearance: { preset: "liquid_glass", cornerStyle: "default" },
          expectedRadius: C.CORNER_DEFAULT_PX,
          expectedGlass: "clear",
        },
        {
          appearance: { preset: "warm_paper", cornerStyle: "compact" },
          expectedRadius: C.CORNER_COMPACT_PX,
          expectedGlass: "none",
        },
        {
          appearance: {
            preset: "frosted_photo",
            cornerStyle: "sharp",
            backdrop: {
              kind: "image",
              image: {
                source: "builtin",
                assetRef: C.BUILTIN_BACKDROP_ID,
                opacity: C.OPAQUE_BACKDROP_OPACITY,
              },
            },
          },
          expectedRadius: C.CORNER_SHARP_PX,
          expectedGlass: "none",
        },
      ];
      for (const item of cases) {
        const { container, unmount } = renderSingleHost(snapshot, item.appearance);
        const regions = collectHitRegions(container);
        expect(regions).toHaveLength(1);
        expect(regions[0]?.cornerRadius).toBe(item.expectedRadius);
        expect(regions[0]?.glassStyle).toBe(item.expectedGlass);
        unmount();
      }
    } finally {
      restoreRects();
    }
  });
});

describe("Style Studio Popover context-menu, slider preview, apply-all and 3s undo flow", () => {
  it("opens from context menu, previews slider changes with debounced commit, applies to all and restores via undo toast", async () => {
    const restoreRects = installHitRectSpy();
    const { client, calls } = createRecordingBridge();
    try {
      const { container } = render(<App bridgeClient={client} />);
      await waitFor(() => {
        expect(container.querySelectorAll("[data-widget-id]").length).toBeGreaterThan(1);
      });

      const widgetNodes = container.querySelectorAll("[data-widget-id]");
      const firstWidgetEl = widgetNodes[0] as HTMLElement;
      const firstSurface = firstWidgetEl.querySelector(".sd-glass-card") as HTMLElement;
      fireEvent.contextMenu(firstSurface, { clientX: 120, clientY: 120 });

      const styleMenuItem = await screen.findByText(CONTEXT_MENU_CONSTANTS.APPEARANCE_STUDIO_LABEL);
      fireEvent.click(styleMenuItem);

      const studioDialog = await screen.findByRole("dialog", {
        name: STYLE_STUDIO_CONSTANTS.PANEL_ARIA_LABEL,
      });
      expect(studioDialog.getAttribute("data-style-studio")).toBe("true");

      fireEvent.click(screen.getByRole("tab", { name: "背景图" }));
      const builtinBtn = container.querySelector(
        `[data-builtin-backdrop="${C.BUILTIN_BACKDROP_ID}"]`,
      ) as HTMLButtonElement;
      expect(builtinBtn).not.toBeNull();
      fireEvent.click(builtinBtn);

      const blurSlider = screen.getByLabelText(STYLE_STUDIO_CONSTANTS.BLUR_SLIDER_LABEL);
      fireEvent.change(blurSlider, {
        target: { value: C.SLIDER_PREVIEW_BLUR_PX },
      });
      expect(screen.getByText(`${C.SLIDER_PREVIEW_BLUR_PX}px`)).toBeTruthy();

      const opacitySlider = screen.getByLabelText(STYLE_STUDIO_CONSTANTS.OPACITY_SLIDER_LABEL);
      fireEvent.change(opacitySlider, {
        target: { value: C.SLIDER_PREVIEW_OPACITY_PCT },
      });
      expect(screen.getByText(`${C.SLIDER_PREVIEW_OPACITY_PCT}%`)).toBeTruthy();

      await waitFor(
        () => {
          const appearanceCalls = calls.filter(
            (entry) => entry.method === BRIDGE_METHODS.WIDGET_UPDATE_APPEARANCE,
          );
          expect(appearanceCalls.length).toBeGreaterThanOrEqual(2);
        },
        { timeout: C.DEBOUNCE_WAIT_MS * 4 },
      );

      fireEvent.click(
        screen.getByRole("button", {
          name: STYLE_STUDIO_CONSTANTS.APPLY_ALL_LABEL,
        }),
      );
      const undoButton = await screen.findByRole("button", {
        name: STYLE_STUDIO_CONSTANTS.UNDO_BUTTON_LABEL,
      });
      await waitFor(() => {
        const appliedCards = container.querySelectorAll('[data-widget-preset="frosted_photo"]');
        expect(appliedCards.length).toBe(widgetNodes.length);
      });

      fireEvent.click(undoButton);
      await screen.findByText(STYLE_STUDIO_CONSTANTS.UNDO_RESTORED_TOAST);
      await waitFor(() => {
        const remainingFrosted = container.querySelectorAll('[data-widget-preset="frosted_photo"]');
        expect(remainingFrosted.length).toBeLessThan(widgetNodes.length);
      });
    } finally {
      restoreRects();
      client.dispose();
    }
  });
});
