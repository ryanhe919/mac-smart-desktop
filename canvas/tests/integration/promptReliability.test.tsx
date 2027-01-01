// 验证提示词长超时预算常量与 SmartPromptBar 错误条完整文本 title 属性。
import { BRIDGE_CONSTANTS } from "@bridge/index";
import { SmartPromptBar, type SmartPromptBarProps } from "@features/prompt-bar/SmartPromptBar";
import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { PROMPT_RELIABILITY_TEST_CONSTANTS } from "./constants";

/** 构造对话助手模式下的 SmartPromptBar 测试默认属性并按需覆写关键字段。 */
function createPromptBarProps(overrides: Partial<SmartPromptBarProps> = {}): SmartPromptBarProps {
  return {
    isHudMode: true,
    reducedMotion: false,
    targetWidget: null,
    plannerStatus: PROMPT_RELIABILITY_TEST_CONSTANTS.IDLE_PLANNER_STATUS,
    isSubmitting: false,
    errorMessage: null,
    archivedCount: 0,
    isDrawerOpen: false,
    assistantMessages: [],
    liveToolProgress: [],
    liveThinkingMessage: null,
    isAssistantBusy: false,
    isAssistantExpanded: false,
    assistantErrorMessage: null,
    onSendAssistantMessage: vi.fn(() => Promise.resolve(true)),
    onConfirmLocked: vi.fn(() => Promise.resolve(true)),
    onKeepLocked: vi.fn(),
    onUndoTurn: vi.fn(() => Promise.resolve(true)),
    onResetSession: vi.fn(() => Promise.resolve()),
    onSetAssistantExpanded: vi.fn(),
    onClearTarget: vi.fn(),
    onToggleDrawer: vi.fn(),
    onDismissHUD: vi.fn(),
    ...overrides,
  };
}

describe("Prompt RPC timeout budget and SmartPromptBar error banner tooltip", () => {
  afterEach(() => {
    cleanup();
  });

  it("sets AI prompt RPC idle/max timeouts to null while preserving legacy PROMPT_RPC_TIMEOUT_MS", () => {
    expect(BRIDGE_CONSTANTS.PROMPT_RPC_IDLE_TIMEOUT_MS).toBeNull();
    expect(BRIDGE_CONSTANTS.PROMPT_RPC_MAX_TIMEOUT_MS).toBeNull();
    expect(BRIDGE_CONSTANTS.PROMPT_RPC_TIMEOUT_MS).toBe(
      PROMPT_RELIABILITY_TEST_CONSTANTS.EXPECTED_PROMPT_RPC_TIMEOUT_MS,
    );
  });

  it("sets error span title attribute equal to full errorMessage text", () => {
    render(
      <SmartPromptBar
        {...createPromptBarProps({
          errorMessage: PROMPT_RELIABILITY_TEST_CONSTANTS.LONG_ERROR_MESSAGE,
        })}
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
        {...createPromptBarProps({
          plannerStatus: PROMPT_RELIABILITY_TEST_CONSTANTS.ERROR_PLANNER_STATUS,
        })}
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

  it("keeps PromptStatusPill at stage 3 with scaleX(0.82) during wallpaper generation", () => {
    render(
      <SmartPromptBar
        {...createPromptBarProps({
          plannerStatus: PROMPT_RELIABILITY_TEST_CONSTANTS.WALLPAPER_GENERATING_PLANNER_STATUS,
        })}
      />,
    );
    const statusPill = screen.getByRole("status");
    expect(statusPill.getAttribute("data-review-stage")).toBe(
      PROMPT_RELIABILITY_TEST_CONSTANTS.EXPECTED_WALLPAPER_REVIEW_STAGE,
    );
    const progressFill = statusPill.querySelector<HTMLElement>(
      PROMPT_RELIABILITY_TEST_CONSTANTS.REVIEW_BAR_FILL_SELECTOR,
    );
    expect(progressFill).not.toBeNull();
    expect(progressFill?.style.transform).toBe(
      PROMPT_RELIABILITY_TEST_CONSTANTS.EXPECTED_WALLPAPER_PROGRESS_TRANSFORM,
    );
  });
});
