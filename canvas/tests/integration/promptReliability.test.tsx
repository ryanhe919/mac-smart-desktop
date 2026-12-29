// 验证提示词长超时预算常量与 SmartPromptBar 错误条完整文本 title 属性。
import { BRIDGE_CONSTANTS } from "@bridge/index";
import { SmartPromptBar } from "@features/prompt-bar/SmartPromptBar";
import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { PROMPT_RELIABILITY_TEST_CONSTANTS } from "./constants";

describe("Prompt RPC timeout budget and SmartPromptBar error banner tooltip", () => {
  afterEach(() => {
    cleanup();
  });

  it("sets BRIDGE_CONSTANTS.PROMPT_RPC_TIMEOUT_MS to 240_000ms", () => {
    expect(BRIDGE_CONSTANTS.PROMPT_RPC_TIMEOUT_MS).toBe(
      PROMPT_RELIABILITY_TEST_CONSTANTS.EXPECTED_PROMPT_RPC_TIMEOUT_MS,
    );
  });

  it("sets error span title attribute equal to full errorMessage text", () => {
    render(
      <SmartPromptBar
        isHudMode={true}
        targetWidget={null}
        plannerStatus={PROMPT_RELIABILITY_TEST_CONSTANTS.IDLE_PLANNER_STATUS}
        isSubmitting={false}
        errorMessage={PROMPT_RELIABILITY_TEST_CONSTANTS.LONG_ERROR_MESSAGE}
        archivedCount={0}
        isDrawerOpen={false}
        onSubmitPrompt={vi.fn(() => Promise.resolve(true))}
        onClearTarget={vi.fn()}
        onToggleDrawer={vi.fn()}
        onDismissHUD={vi.fn()}
      />,
    );
    const alert = screen.getByRole("alert");
    const errorSpan = alert.querySelector("span");
    expect(errorSpan).not.toBeNull();
    expect(errorSpan?.textContent).toBe(PROMPT_RELIABILITY_TEST_CONSTANTS.LONG_ERROR_MESSAGE);
    expect(errorSpan?.getAttribute("title")).toBe(
      PROMPT_RELIABILITY_TEST_CONSTANTS.LONG_ERROR_MESSAGE,
    );
  });

  it("sets error span title attribute when error originates from plannerStatus", () => {
    render(
      <SmartPromptBar
        isHudMode={true}
        targetWidget={null}
        plannerStatus={PROMPT_RELIABILITY_TEST_CONSTANTS.ERROR_PLANNER_STATUS}
        isSubmitting={false}
        errorMessage={null}
        archivedCount={0}
        isDrawerOpen={false}
        onSubmitPrompt={vi.fn(() => Promise.resolve(true))}
        onClearTarget={vi.fn()}
        onToggleDrawer={vi.fn()}
        onDismissHUD={vi.fn()}
      />,
    );
    const alert = screen.getByRole("alert");
    const errorSpan = alert.querySelector("span");
    expect(errorSpan).not.toBeNull();
    expect(errorSpan?.textContent).toBe(PROMPT_RELIABILITY_TEST_CONSTANTS.PLANNER_ERROR_MESSAGE);
    expect(errorSpan?.getAttribute("title")).toBe(
      PROMPT_RELIABILITY_TEST_CONSTANTS.PLANNER_ERROR_MESSAGE,
    );
  });
});
