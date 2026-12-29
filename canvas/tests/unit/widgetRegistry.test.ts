// 验证 BaseWidgetTemplate 抽象基类体系、默认 6 类模板注册与自定义子类零侵入扩展能力。
import { BRIDGE_METHODS, createMockBridge } from "@bridge/index";
import type { SafeAction, SizeHint, StateSnapshot, WidgetInstance } from "@bridge/types";
import { cleanup, render, screen } from "@testing-library/react";
import {
  BaseWidgetTemplate,
  type WidgetActionContext,
  type WidgetMenuItem,
  type WidgetRenderContext,
  resolveActiveSizeTier,
} from "@widgets/core/BaseWidgetTemplate";
import { WidgetHost } from "@widgets/core/WidgetHost";
import { WidgetRegistry } from "@widgets/core/WidgetRegistry";
import { SIZE_PRESET_GRID } from "@widgets/core/constants";
import { CONTEXT_BRIEF_SUPPORTED_SIZES, SCHEMA_WIDGET_CONSTANTS } from "@widgets/schema/constants";
import { defaultWidgetRegistry } from "@widgets/schema/index";
import { type ReactNode, createElement } from "react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { WIDGET_REGISTRY_TEST_CONSTANTS } from "./constants";

/** 用于验证零侵入扩展能力的自定义小组件模板子类示例。 */
class CustomExtensionTemplate extends BaseWidgetTemplate {
  readonly templateId = "blocks" as const;
  override readonly defaultSizeHint: SizeHint = "S";

  /** 覆写返回自定义极轻语义微标文案。 */
  override getEyebrowLabel(_widget: WidgetInstance): string {
    return WIDGET_REGISTRY_TEST_CONSTANTS.CUSTOM_EYEBROW_LABEL;
  }

  /** 向右键上下文菜单注入自定义指标复制动作项。 */
  override getExtraMenuItems(context: WidgetActionContext): WidgetMenuItem[] {
    return [
      {
        id: WIDGET_REGISTRY_TEST_CONSTANTS.CUSTOM_MENU_ID,
        label: WIDGET_REGISTRY_TEST_CONSTANTS.CUSTOM_MENU_LABEL,
        icon: "copy",
        onSelect: () => {
          void context.invokeAction({
            type: "copy_text",
            text: WIDGET_REGISTRY_TEST_CONSTANTS.CUSTOM_COPY_PAYLOAD,
          });
        },
      },
    ];
  }

  /** 渲染自定义扩展业务内容主体。 */
  renderBody(_context: WidgetRenderContext): ReactNode {
    return createElement("div", null, WIDGET_REGISTRY_TEST_CONSTANTS.CUSTOM_BODY_TEXT);
  }
}

/** 通过确定性 Mock Bridge 加载跨端共享夹具快照用于模板测试。 */
async function loadFixtureSnapshot(): Promise<StateSnapshot> {
  const bridge = createMockBridge();
  try {
    return await bridge.request(BRIDGE_METHODS.CANVAS_READY, {});
  } finally {
    bridge.dispose();
  }
}

describe("BaseWidgetTemplate and WidgetRegistry", () => {
  afterEach(() => {
    cleanup();
  });

  it("registers all 6 built-in subclasses extending BaseWidgetTemplate in defaultWidgetRegistry", async () => {
    const registered = defaultWidgetRegistry.list();
    expect(registered).toHaveLength(
      WIDGET_REGISTRY_TEST_CONSTANTS.EXPECTED_BUILTIN_TEMPLATES.length,
    );

    for (const templateId of WIDGET_REGISTRY_TEST_CONSTANTS.EXPECTED_BUILTIN_TEMPLATES) {
      const instance = defaultWidgetRegistry.resolve(templateId);
      expect(instance).toBeInstanceOf(BaseWidgetTemplate);
      expect(instance?.templateId).toBe(templateId);
    }

    const snapshot = await loadFixtureSnapshot();
    const quickNote = snapshot.widgets.find((item) => item.id === "w-quick-note");
    const projectPods = snapshot.widgets.find((item) => item.id === "w-project-pods");
    expect(quickNote).toBeDefined();
    expect(projectPods).toBeDefined();
    if (quickNote !== undefined) {
      expect(defaultWidgetRegistry.resolve("quick_note")?.getEyebrowLabel(quickNote)).toBeNull();
    }
    if (projectPods !== undefined) {
      expect(defaultWidgetRegistry.resolve("project_pods")?.getEyebrowLabel(projectPods)).toBe(
        SCHEMA_WIDGET_CONSTANTS.EYEBROW_PROJECTS,
      );
    }
    expect(defaultWidgetRegistry.resolve("context_brief")?.supportedSizes).toEqual(
      CONTEXT_BRIEF_SUPPORTED_SIZES,
    );
  });

  it("returns expected 6 Apple Tinted Liquid Glass hex colors for built-in subclasses and null by default", () => {
    for (const [templateId, expectedHex] of Object.entries(
      WIDGET_REGISTRY_TEST_CONSTANTS.EXPECTED_GLASS_TINTS,
    )) {
      const resolved = defaultWidgetRegistry.resolve(
        templateId as keyof typeof WIDGET_REGISTRY_TEST_CONSTANTS.EXPECTED_GLASS_TINTS,
      );
      expect(resolved?.getGlassTintHex()).toBe(expectedHex);
    }

    const customTemplate = new CustomExtensionTemplate();
    expect(customTemplate.getGlassTintHex()).toBeNull();
    expect(customTemplate.getAccentHex()).toBeNull();
  });

  it("resolves active S/M/L size tiers from grid dimensions with sizeHint fallback", async () => {
    const snapshot = await loadFixtureSnapshot();
    const sample = snapshot.widgets[0];
    expect(sample).toBeDefined();
    if (sample === undefined) {
      return;
    }

    expect(
      resolveActiveSizeTier({
        ...sample,
        grid: { x: 0, y: 0, ...SIZE_PRESET_GRID.S },
      }),
    ).toBe("S");
    expect(
      resolveActiveSizeTier({
        ...sample,
        grid: { x: 0, y: 0, ...SIZE_PRESET_GRID.M },
      }),
    ).toBe("M");
    expect(
      resolveActiveSizeTier({
        ...sample,
        grid: { x: 0, y: 0, ...SIZE_PRESET_GRID.L },
      }),
    ).toBe("L");
    expect(
      resolveActiveSizeTier({
        ...sample,
        sizeHint: "M",
        grid: WIDGET_REGISTRY_TEST_CONSTANTS.FALLBACK_SIZE_GRID,
      }),
    ).toBe("M");
  });

  it("supports zero-invasion extension by registering a custom BaseWidgetTemplate subclass", async () => {
    const snapshot = await loadFixtureSnapshot();
    const blocksWidget = snapshot.archivedWidgets.find((item) => item.id === "w-archived-blocks");
    expect(blocksWidget).toBeDefined();
    if (blocksWidget === undefined) {
      return;
    }

    const customRegistry = new WidgetRegistry().register(new CustomExtensionTemplate());
    const resolved = customRegistry.resolve("blocks");
    expect(resolved).toBeInstanceOf(CustomExtensionTemplate);

    const invokedActions: SafeAction[] = [];
    const extraItems = resolved?.getExtraMenuItems({
      widget: blocksWidget,
      signals: snapshot.signals,
      invokeAction: async (action) => {
        invokedActions.push(action);
      },
      updateState: async () => undefined,
      refreshSignals: async () => undefined,
    });
    expect(extraItems).toHaveLength(1);
    extraItems?.[0]?.onSelect();
    expect(invokedActions).toEqual([
      {
        type: "copy_text",
        text: WIDGET_REGISTRY_TEST_CONSTANTS.CUSTOM_COPY_PAYLOAD,
      },
    ]);

    const gridContainerRef = { current: null };
    render(
      createElement(WidgetHost, {
        widget: blocksWidget,
        allWidgets: [blocksWidget],
        grid: snapshot.grid,
        gridContainerRef,
        signals: snapshot.signals,
        registry: customRegistry,
        isEditing: false,
        isPending: false,
        onToggleLock: vi.fn(),
        onOpenContextMenu: vi.fn(),
        onInvokeAction: vi.fn(async () => undefined),
        onUpdateState: vi.fn(async () => undefined),
        onRefreshSignals: vi.fn(async () => undefined),
        onCommitPlacement: vi.fn(),
        onSnapPreviewChange: vi.fn(),
        onSyncHitRegions: vi.fn(),
        onSetDragging: vi.fn(),
        onNotifyToast: vi.fn(),
      }),
    );

    expect(screen.getByText(WIDGET_REGISTRY_TEST_CONSTANTS.CUSTOM_EYEBROW_LABEL)).toBeTruthy();
    expect(screen.getByText(WIDGET_REGISTRY_TEST_CONSTANTS.CUSTOM_BODY_TEXT)).toBeTruthy();
  });
});
