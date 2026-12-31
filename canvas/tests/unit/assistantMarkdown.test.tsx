// 验证 AssistantMarkdown 零依赖语法解析、未闭合降级、XSS 防护及对话面板中用户纯文本隔离。
import { AssistantMarkdown } from "@features/prompt-bar/AssistantMarkdown";
import { AssistantThreadPanel } from "@features/prompt-bar/AssistantThreadPanel";
import type { AssistantThreadMessage } from "@store/assistantState";
import { cleanup, render } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { ASSISTANT_MARKDOWN_TEST_CONSTANTS as C } from "./promptMarkdownConstants";

afterEach(() => {
  cleanup();
});

/** 构造同时包含用户原始 Markdown 文本与助手富文本消息的对话流测试消息列表。 */
function makeThreadMessages(): readonly AssistantThreadMessage[] {
  return [
    {
      id: C.USER_MESSAGE_ID,
      role: "user",
      content: C.USER_RAW_MARKDOWN_SAMPLE,
      ts: C.SAMPLE_TS_MS,
    },
    {
      id: C.ASSISTANT_MESSAGE_ID,
      role: "assistant",
      content: C.INLINE_CODE_AND_BOLD_SAMPLE,
      ts: C.SAMPLE_TS_MS,
    },
  ];
}

describe("AssistantMarkdown and AssistantThreadPanel rendering", () => {
  it("renders inline code, bold text, and nested inline code inside bold spans", () => {
    const first = render(<AssistantMarkdown content={C.INLINE_CODE_AND_BOLD_SAMPLE} />);
    const codeEl = first.container.querySelector("code.sd-md-inline-code");
    const boldEl = first.container.querySelector("strong.sd-md-strong");
    expect(codeEl?.textContent).toBe(C.EXPECTED_INLINE_CODE_TEXT);
    expect(boldEl?.textContent).toBe(C.EXPECTED_BOLD_TEXT);

    const nested = render(<AssistantMarkdown content={C.NESTED_BOLD_INLINE_CODE_SAMPLE} />);
    const nestedBold = nested.container.querySelector("strong.sd-md-strong");
    const nestedCode = nestedBold?.querySelector("code.sd-md-inline-code");
    expect(nestedCode?.textContent).toBe(C.EXPECTED_NESTED_CODE_TEXT);
  });

  it("renders unordered lists, ordered lists with custom start, and fenced code blocks", () => {
    const listView = render(<AssistantMarkdown content={C.LISTS_SAMPLE} />);
    const unorderedItems = listView.container.querySelectorAll("ul.sd-md-list--unordered li");
    const orderedList = listView.container.querySelector("ol.sd-md-list--ordered");
    const orderedItems = orderedList?.querySelectorAll("li") ?? [];
    expect(unorderedItems.length).toBe(C.EXPECTED_UNORDERED_COUNT);
    expect(orderedList?.getAttribute("start")).toBe(C.EXPECTED_ORDERED_START);
    expect(orderedItems.length).toBe(C.EXPECTED_ORDERED_COUNT);

    const codeView = render(<AssistantMarkdown content={C.FENCED_CODE_SAMPLE} />);
    const preEl = codeView.container.querySelector("pre.sd-md-code-block");
    const codeContent = preEl?.querySelector("code.sd-md-code-content");
    expect(codeContent?.textContent).toBe(C.EXPECTED_FENCED_CODE_BODY);
    expect(preEl?.querySelectorAll("strong").length).toBe(C.ZERO_COUNT);
    expect(preEl?.querySelectorAll("code.sd-md-inline-code").length).toBe(C.ZERO_COUNT);
  });

  it("gracefully degrades unclosed bold, inline code, and code fence markers to plain text", () => {
    const view = render(<AssistantMarkdown content={C.UNCLOSED_SYNTAX_SAMPLE} />);
    expect(view.container.querySelectorAll("pre.sd-md-code-block").length).toBe(C.ZERO_COUNT);
    expect(view.container.querySelectorAll("strong.sd-md-strong").length).toBe(C.ZERO_COUNT);
    expect(view.container.querySelectorAll("code.sd-md-inline-code").length).toBe(C.ZERO_COUNT);
    expect(view.container.textContent).toContain(C.UNCLOSED_PLAIN_NEEDLE);
    expect(view.container.textContent).toContain(C.UNCLOSED_FENCE_NEEDLE);
  });

  it("neutralizes script and img onerror XSS payloads across all markdown constructs", () => {
    const view = render(<AssistantMarkdown content={C.XSS_PAYLOAD_SAMPLE} />);
    expect(view.container.querySelectorAll("script").length).toBe(C.ZERO_COUNT);
    expect(view.container.querySelectorAll("img").length).toBe(C.ZERO_COUNT);
    expect(view.container.textContent).toContain(C.XSS_SCRIPT_TEXT_NEEDLE);
    expect(view.container.textContent).toContain(C.XSS_IMG_TEXT_NEEDLE);
  });

  it("renders assistant replies with AssistantMarkdown while keeping user messages plain text", () => {
    const view = render(
      <AssistantThreadPanel
        messages={makeThreadMessages()}
        liveToolProgress={[]}
        liveThinkingMessage={null}
        isBusy={false}
        reducedMotion={true}
        focusedWidgetTitle={null}
        onConfirmLocked={vi.fn()}
        onKeepLocked={vi.fn()}
        onUndoTurn={vi.fn()}
        onResetSession={vi.fn()}
        onCollapse={vi.fn()}
      />,
    );
    const userBubble = view.container.querySelector(".sd-assistant-msg--user");
    const assistantBubble = view.container.querySelector(".sd-assistant-msg--assistant");

    expect(userBubble?.textContent).toBe(C.USER_RAW_MARKDOWN_SAMPLE);
    expect(userBubble?.querySelectorAll("code").length).toBe(C.ZERO_COUNT);
    expect(userBubble?.querySelectorAll("strong").length).toBe(C.ZERO_COUNT);

    expect(assistantBubble?.querySelectorAll("code.sd-md-inline-code").length).toBe(C.ONE_COUNT);
    expect(assistantBubble?.querySelectorAll("strong.sd-md-strong").length).toBe(C.ONE_COUNT);
    expect(assistantBubble?.querySelector("code.sd-md-inline-code")?.textContent).toBe(
      C.EXPECTED_INLINE_CODE_TEXT,
    );
    expect(assistantBubble?.querySelector("strong.sd-md-strong")?.textContent).toBe(
      C.EXPECTED_BOLD_TEXT,
    );
  });
});
