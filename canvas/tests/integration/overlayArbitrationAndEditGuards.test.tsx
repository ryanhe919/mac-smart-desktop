// 回归验证全局浮层互斥、点击外部关闭、孤儿防僵尸暗化、Z-Index、编辑态隔离与沙箱拖图及空桌面恢复。
import { BRIDGE_METHODS, type StateSnapshot } from "@bridge/index";
import { CONTEXT_MENU_CONSTANTS } from "@features/context-menu/constants";
import { DRAWER_CONSTANTS } from "@features/drawer/constants";
import { PLUGIN_INSPECTOR_CONSTANTS } from "@features/plugin-inspector/constants";
import { STYLE_STUDIO_CONSTANTS } from "@features/style-studio/constants";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import { act, cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { WIDGET_CORE_CONSTANTS } from "@widgets/core/constants";
import { SANDBOX_MESSAGE_TYPES } from "@widgets/sandbox/constants";
import { afterEach, describe, expect, it, vi } from "vitest";
import { App } from "../../src/App";
import { CANVAS_CONSTANTS } from "../../src/constants";
import { cloneFixtureSnapshot, resetDom } from "./bentoTestSupport";
import { BRIDGE_INTEGRATION_CONSTANTS } from "./constants";
import { INTERACTION_CLOSURE_CONSTANTS as IC } from "./interactionClosureConstants";
import {
  createControlledOverlayBridge,
  extractChannelTokenFromIframe,
  makePluginAwareSnapshot,
  openMenuOnWidget,
} from "./interactionClosureFixtures";

describe("Global overlay arbitration, click-outside, orphan cleanup, z-index, edit isolation, and recovery", () => {
  afterEach(() => {
    vi.useRealTimers();
    cleanup();
    resetDom();
    vi.restoreAllMocks();
  });

  it("enforces L-Main mutual exclusion, click-outside close, and strict Z-Index ordering", async () => {
    const bridge = createControlledOverlayBridge(makePluginAwareSnapshot());
    try {
      const { container } = render(<App bridgeClient={bridge.client} />);
      const projectMenu = await openMenuOnWidget(
        BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL,
      );
      expect(projectMenu.className).toContain(IC.EXPECTED_Z_MENU_CLASS);
      const menuScrim = screen.getByLabelText(CONTEXT_MENU_CONSTANTS.DISMISS_BACKDROP_ARIA);
      expect(menuScrim.className).toContain(IC.EXPECTED_Z_MENU_SCRIM_CLASS);

      fireEvent.click(
        within(projectMenu).getByRole("menuitem", {
          name: new RegExp(CONTEXT_MENU_CONSTANTS.VIEW_DRAWER_LABEL_PREFIX),
        }),
      );
      const drawerDialog = await screen.findByRole("dialog", {
        name: DRAWER_CONSTANTS.DRAWER_ARIA_LABEL,
      });
      expect(drawerDialog.parentElement?.className).toContain(IC.EXPECTED_Z_DRAWER_CLASS);
      expect(
        container.querySelector(
          `.${IC.EXPECTED_Z_DRAWER_SCRIM_CLASS.replace("[", "\\[").replace("]", "\\]")}`,
        ),
      ).not.toBeNull();

      const styleMenu = await openMenuOnWidget(
        BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL,
      );
      fireEvent.click(
        within(styleMenu).getByRole("menuitem", {
          name: CONTEXT_MENU_CONSTANTS.APPEARANCE_STUDIO_LABEL,
        }),
      );
      await waitFor(() => {
        expect(
          screen.queryByRole("dialog", { name: DRAWER_CONSTANTS.DRAWER_ARIA_LABEL }),
        ).toBeNull();
        expect(container.querySelector('[data-style-studio="true"]')).not.toBeNull();
      });
      const styleScrim = screen.getByLabelText(STYLE_STUDIO_CONSTANTS.SCRIM_ARIA_LABEL);
      expect(styleScrim.className).toContain(IC.EXPECTED_Z_POPOVER_SCRIM_CLASS);
      fireEvent.click(styleScrim);
      await waitFor(() => expect(container.querySelector('[data-style-studio="true"]')).toBeNull());
    } finally {
      bridge.client.dispose();
    }
  });

  it("clears orphan overlays and spotlight dimming when target widget disappears from snapshot", async () => {
    const initial = makePluginAwareSnapshot();
    const bridge = createControlledOverlayBridge(initial);
    try {
      const { container } = render(<App bridgeClient={bridge.client} />);
      const menu = await openMenuOnWidget(IC.PLUGIN_WIDGET_TITLE);
      fireEvent.click(
        within(menu).getByRole("menuitem", {
          name: CONTEXT_MENU_CONSTANTS.APPEARANCE_STUDIO_LABEL,
        }),
      );
      await waitFor(() => {
        expect(container.querySelector('[data-style-studio="true"]')).not.toBeNull();
        expect(container.querySelectorAll('[data-spotlight="dimmed"]').length).toBeGreaterThan(0);
      });

      const pruned: StateSnapshot = {
        ...initial,
        widgets: initial.widgets.filter((item) => item.id !== IC.PLUGIN_WIDGET_ID),
      };
      act(() => bridge.pushSnapshot(pruned));

      await waitFor(() => {
        expect(container.querySelector('[data-style-studio="true"]')).toBeNull();
        expect(container.querySelectorAll('[data-spotlight="dimmed"]')).toHaveLength(0);
      });
    } finally {
      bridge.client.dispose();
    }
  });

  it("isolates edit mode inner buttons via inert and routes plugin inspector to side popover without flip deadlock", async () => {
    const bridge = createControlledOverlayBridge(makePluginAwareSnapshot());
    try {
      const { container } = render(<App bridgeClient={bridge.client} />);
      const menu = await openMenuOnWidget(BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL);
      fireEvent.click(
        within(menu).getByRole("menuitem", { name: CONTEXT_MENU_CONSTANTS.EDIT_DESKTOP_LABEL }),
      );
      await waitFor(() => {
        expect(container.querySelector('[data-edit-mode="true"]')).not.toBeNull();
      });

      const widgetBodies = container.querySelectorAll<HTMLElement>('[data-widget-body="true"]');
      expect(widgetBodies.length).toBeGreaterThan(0);
      for (const body of widgetBodies) {
        expect(body.hasAttribute("inert")).toBe(true);
      }

      const pluginShell = container.querySelector<HTMLElement>(
        `[data-widget-id="${IC.PLUGIN_WIDGET_ID}"]`,
      );
      expect(pluginShell).not.toBeNull();
      const inspectorBadge = within(pluginShell as HTMLElement).getByRole("button", {
        name: `${WIDGET_CORE_CONSTANTS.PLUGIN_SETTINGS_BUTTON_ARIA_PREFIX}${IC.PLUGIN_WIDGET_TITLE}`,
      });
      fireEvent.click(inspectorBadge);

      const sidePopover = await waitFor(() => {
        const el = container.querySelector<HTMLElement>(
          `[data-plugin-inspector-popover="${IC.PLUGIN_ID}"]`,
        );
        expect(el).not.toBeNull();
        return el as HTMLElement;
      });
      expect(sidePopover.className).toContain(IC.EXPECTED_Z_POPOVER_CLASS);
      expect(container.querySelector(`[data-plugin-inspector-back="${IC.PLUGIN_ID}"]`)).toBeNull();

      const pluginScrim = screen.getByLabelText(PLUGIN_INSPECTOR_CONSTANTS.SCRIM_ARIA_LABEL);
      expect(pluginScrim.className).toContain(IC.EXPECTED_Z_POPOVER_SCRIM_CLASS);
      fireEvent.click(pluginScrim);
      await waitFor(() =>
        expect(
          container.querySelector(`[data-plugin-inspector-popover="${IC.PLUGIN_ID}"]`),
        ).toBeNull(),
      );
    } finally {
      bridge.client.dispose();
    }
  });

  it("relays sandbox sd:contextmenu coordinates to open WidgetContextMenu and ingests dropped images via inline_data", async () => {
    const bridge = createControlledOverlayBridge(makePluginAwareSnapshot());
    try {
      const { container } = render(<App bridgeClient={bridge.client} />);
      const pluginShell = await waitFor(() => {
        const el = container.querySelector<HTMLElement>(
          `[data-widget-id="${IC.PLUGIN_WIDGET_ID}"]`,
        );
        expect(el).not.toBeNull();
        return el as HTMLElement;
      });
      const iframe = pluginShell.querySelector<HTMLIFrameElement>("iframe");
      expect(iframe).not.toBeNull();
      if (iframe === null) {
        return;
      }
      vi.spyOn(iframe, "getBoundingClientRect").mockReturnValue({
        x: IC.SANDBOX_IFRAME_LEFT,
        y: IC.SANDBOX_IFRAME_TOP,
        left: IC.SANDBOX_IFRAME_LEFT,
        top: IC.SANDBOX_IFRAME_TOP,
        right: IC.SANDBOX_IFRAME_LEFT + IC.SANDBOX_IFRAME_WIDTH,
        bottom: IC.SANDBOX_IFRAME_TOP + IC.SANDBOX_IFRAME_HEIGHT,
        width: IC.SANDBOX_IFRAME_WIDTH,
        height: IC.SANDBOX_IFRAME_HEIGHT,
        toJSON: () => ({}),
      });
      const token = extractChannelTokenFromIframe(iframe);
      const fakeSource = {} as Window;
      Object.defineProperty(iframe, "contentWindow", { value: fakeSource, configurable: true });
      act(() => {
        window.dispatchEvent(
          new MessageEvent("message", {
            source: fakeSource,
            data: {
              type: SANDBOX_MESSAGE_TYPES.CONTEXT_MENU,
              channelToken: token,
              clientX: IC.SANDBOX_CONTEXT_CLIENT_X,
              clientY: IC.SANDBOX_CONTEXT_CLIENT_Y,
            },
          }),
        );
      });
      await screen.findByRole("menu", { name: CONTEXT_MENU_CONSTANTS.MENU_ARIA_LABEL });

      const projectCard = await screen.findByRole("region", {
        name: BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL,
      });
      const dropFile = new File([IC.DROP_SAMPLE_BYTES], IC.DROP_FILE_NAME, {
        type: IC.DROP_FILE_MIME,
      });
      fireEvent.drop(projectCard, {
        dataTransfer: { files: [dropFile], types: ["Files"] },
      });

      await waitFor(() => {
        expect(bridge.calls).toContainEqual(
          expect.objectContaining({
            method: BRIDGE_METHODS.WIDGET_PICK_BACKDROP_ASSET,
            params: expect.objectContaining({
              widgetId: BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ID,
              mode: "inline_data",
              fileName: IC.DROP_FILE_NAME,
              imageDataBase64: expect.any(String),
            }),
          }),
        );
      });
      await waitFor(() =>
        expect(container.querySelector('[data-style-studio="true"]')).not.toBeNull(),
      );
    } finally {
      bridge.client.dispose();
    }
  });

  it("renders empty-desktop recovery pill for 0 active widgets and preserves HistoryDrawer scroll position on close", async () => {
    const emptyWithArchive = cloneFixtureSnapshot();
    emptyWithArchive.widgets = [];
    const bridge = createControlledOverlayBridge(emptyWithArchive);
    try {
      const { container } = render(<App bridgeClient={bridge.client} />);
      const expectedRecoveryLabel = `${CANVAS_CONSTANTS.EMPTY_DESKTOP_OPEN_DRAWER_PREFIX}${emptyWithArchive.archivedWidgets.length}${CANVAS_CONSTANTS.EMPTY_DESKTOP_OPEN_DRAWER_SUFFIX}`;
      const recoveryBtn = await screen.findByRole("button", {
        name: expectedRecoveryLabel,
      });
      expect(recoveryBtn.getAttribute(LAYOUT_CONSTANTS.HIT_REGION_ATTR)).toBe(
        LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
      );
      expect(recoveryBtn.getAttribute("data-hit-id")).toBe(
        CANVAS_CONSTANTS.EMPTY_DESKTOP_PILL_HIT_ID,
      );

      fireEvent.click(recoveryBtn);
      const dialog = await screen.findByRole("dialog", {
        name: DRAWER_CONSTANTS.DRAWER_ARIA_LABEL,
      });
      const scroller = dialog.querySelector<HTMLElement>(".sd-widget-scroll");
      expect(scroller).not.toBeNull();
      if (scroller !== null) {
        scroller.scrollTop = IC.DRAWER_INITIAL_SCROLL_TOP;
      }

      fireEvent.click(
        within(dialog).getByRole("button", { name: DRAWER_CONSTANTS.CLOSE_ARIA_LABEL }),
      );
      const exitingDialog = container.querySelector<HTMLDialogElement>(
        "dialog.sd-history-drawer--exiting",
      );
      expect(exitingDialog).toBe(dialog);
      expect(exitingDialog?.querySelector<HTMLElement>(".sd-widget-scroll")?.scrollTop).toBe(
        IC.DRAWER_INITIAL_SCROLL_TOP,
      );

      const completelyEmpty: StateSnapshot = { ...emptyWithArchive, archivedWidgets: [] };
      act(() => bridge.pushSnapshot(completelyEmpty));
      const newWidgetPill = await screen.findByRole("button", {
        name: CANVAS_CONSTANTS.EMPTY_DESKTOP_OPEN_ASSISTANT_LABEL,
      });
      fireEvent.click(newWidgetPill);
      await waitFor(() => {
        expect(bridge.calls.some((item) => item.method === BRIDGE_METHODS.CANVAS_ENTER_HUD)).toBe(
          true,
        );
      });
    } finally {
      bridge.client.dispose();
    }
  });
});
