// 验证项目舱外部关联域名微标胶囊、localhost 过滤、右键打开关联网页及沙箱胶囊防折行样式。
import {
  BRIDGE_CONSTANTS,
  BRIDGE_METHODS,
  type BridgeClient,
  type BridgeMethodMap,
  type BridgeMethodName,
  createMockBridge,
} from "@bridge/index";
import { CONTEXT_MENU_CONSTANTS } from "@features/context-menu/constants";
import { cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { DEFAULT_SANDBOX_THEME } from "@widgets/sandbox/constants";
import { assembleSandboxDocument } from "@widgets/sandbox/sandboxDocument";
import { SCHEMA_WIDGET_CONSTANTS } from "@widgets/schema/constants";
import { afterEach, describe, expect, it } from "vitest";
import { App } from "../../src/App";
import { BRIDGE_INTEGRATION_CONSTANTS, SANDBOX_PROMPT_TEST_CONSTANTS } from "./constants";

/** 记录测试期间通过原生模式客户端发出的 RPC 调用明细。 */
interface RecordedRpcCall {
  method: BridgeMethodName;
  params: unknown;
}

/** 创建记录全部 RPC 请求并复用共享夹具的原生模式测试桥接客户端。 */
function createRecordingBridge(): { client: BridgeClient; calls: RecordedRpcCall[] } {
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

/** 清理测试结束后的全局调试挂载对象与文档根属性。 */
function resetDomState(): void {
  Reflect.deleteProperty(window, BRIDGE_CONSTANTS.GLOBAL_MOCK_CONTROLS_KEY);
  document.documentElement.removeAttribute("style");
  document.documentElement.removeAttribute("data-render-surface");
}

describe("ProjectPods external Chrome links and sandbox pill nowrap rule", () => {
  afterEach(() => {
    cleanup();
    resetDomState();
  });

  it("renders github.com badge for SmartDesktop, omits localhost-only telemetry-api, and invokes open_in_chrome on click", async () => {
    const { client, calls } = createRecordingBridge();
    try {
      const { container } = render(<App bridgeClient={client} />);
      const projectCard = await screen.findByLabelText(
        BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL,
      );
      const linkBadge = within(projectCard).getByRole("button", {
        name: SANDBOX_PROMPT_TEST_CONSTANTS.PRIMARY_PROJECT_LINK_BADGE_ARIA,
      });
      expect(linkBadge.textContent).toContain(
        SANDBOX_PROMPT_TEST_CONSTANTS.PRIMARY_PROJECT_LINK_BADGE_TEXT,
      );

      const telemetryRow = container.querySelector(
        `[data-project-id="${SANDBOX_PROMPT_TEST_CONSTANTS.LOCALHOST_ONLY_PROJECT_ID}"]`,
      );
      const emptyLinkRow = container.querySelector(
        `[data-project-id="${SANDBOX_PROMPT_TEST_CONSTANTS.NO_LINKS_PROJECT_ID}"]`,
      );
      expect(telemetryRow).not.toBeNull();
      expect(
        telemetryRow?.querySelector(SANDBOX_PROMPT_TEST_CONSTANTS.LINK_BADGE_SELECTOR),
      ).toBeNull();
      expect(emptyLinkRow).not.toBeNull();
      expect(
        emptyLinkRow?.querySelector(SANDBOX_PROMPT_TEST_CONSTANTS.LINK_BADGE_SELECTOR),
      ).toBeNull();

      fireEvent.click(linkBadge);
      await waitFor(() => {
        expect(calls).toContainEqual({
          method: BRIDGE_METHODS.ACTION_INVOKE,
          params: {
            widgetId: BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ID,
            action: {
              type: "open_in_chrome",
              url: SANDBOX_PROMPT_TEST_CONSTANTS.PRIMARY_PROJECT_LINK_URL,
            },
          },
        });
      });
    } finally {
      client.dispose();
    }
  });

  it("dispatches open_in_chrome when selecting open linked web from project context menu", async () => {
    const { client, calls } = createRecordingBridge();
    try {
      render(<App bridgeClient={client} />);
      const projectCard = await screen.findByLabelText(
        BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL,
      );
      fireEvent.contextMenu(projectCard, {
        clientX: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_X,
        clientY: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_Y,
      });
      const menu = await screen.findByRole("menu", {
        name: CONTEXT_MENU_CONSTANTS.MENU_ARIA_LABEL,
      });
      fireEvent.click(
        within(menu).getByRole("menuitem", {
          name: SCHEMA_WIDGET_CONSTANTS.MENU_OPEN_LINKED_WEB,
        }),
      );
      await waitFor(() => {
        expect(calls).toContainEqual({
          method: BRIDGE_METHODS.ACTION_INVOKE,
          params: {
            widgetId: BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ID,
            action: {
              type: "open_in_chrome",
              url: SANDBOX_PROMPT_TEST_CONSTANTS.PRIMARY_PROJECT_LINK_URL,
            },
          },
        });
      });
    } finally {
      client.dispose();
    }
  });

  it("injects white-space: nowrap on .sd-glass-pill in assembled sandbox documents", () => {
    const html = assembleSandboxDocument({
      html: SANDBOX_PROMPT_TEST_CONSTANTS.SANDBOX_HTML,
      channelToken: SANDBOX_PROMPT_TEST_CONSTANTS.SANDBOX_WRAP_CHANNEL_TOKEN,
      theme: DEFAULT_SANDBOX_THEME,
    });
    const ruleStart = html.indexOf(SANDBOX_PROMPT_TEST_CONSTANTS.SANDBOX_PILL_NOWRAP_RULE);
    expect(ruleStart).toBeGreaterThan(-1);
    const ruleEnd = html.indexOf("}", ruleStart);
    expect(ruleEnd).toBeGreaterThan(ruleStart);
    const pillRuleBlock = html.slice(ruleStart, ruleEnd + 1);
    expect(pillRuleBlock).toContain(SANDBOX_PROMPT_TEST_CONSTANTS.SANDBOX_NOWRAP_DECLARATION);
  });
});
