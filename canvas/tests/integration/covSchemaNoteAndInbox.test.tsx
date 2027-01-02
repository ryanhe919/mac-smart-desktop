// 覆盖 QuickNoteWidget 与 InboxDockWidget 全分支、窄宽双形态与边界交互测试。
import type { InboxSignalItem, SafeAction, SignalsMap, WidgetInstance } from "@bridge/types";
import { act, cleanup, fireEvent, render, screen } from "@testing-library/react";
import type { WidgetRenderContext } from "@widgets/core/BaseWidgetTemplate";
import { InboxDockWidget } from "@widgets/schema/InboxDockWidget";
import { QuickNoteWidget } from "@widgets/schema/QuickNoteWidget";
import { SCHEMA_WIDGET_CONSTANTS as C, WIDGET_TINT_PALETTE } from "@widgets/schema/constants";
import { afterEach, describe, expect, it, vi } from "vitest";
import {
  TEST_NOW_MS,
  makeTestSandboxWidget,
  makeTestSchemaWidget,
  makeTestSignals,
} from "./covTestFixtures";

/** 构造桌面信号夹具并允许注入最近收件文件列表。 */
function makeSignals(inboxItems: InboxSignalItem[] = []): SignalsMap {
  return makeTestSignals({ inbox: inboxItems });
}

/** 构造速记便签小组件实例夹具。 */
function makeNoteWidget(
  content: unknown,
  config: { placeholder: string; monospace: boolean; copyable: boolean } = {
    placeholder: "记点什么",
    monospace: false,
    copyable: true,
  },
): WidgetInstance {
  return makeTestSchemaWidget({
    id: "w-note-1",
    title: "便签卡",
    sizeHint: "S",
    grid: { x: 0, y: 0, w: 2, h: 2 },
    spec: { schemaVersion: 1, template: "quick_note", config },
    state: content === undefined ? {} : { content },
  });
}

/** 构造临时收件浮岛小组件实例夹具。 */
function makeInboxWidget(gridW: number, maxItems = 6): WidgetInstance {
  return makeTestSchemaWidget({
    id: "w-inbox-1",
    title: "最近文件",
    sizeHint: gridW <= 2 ? "S" : "M",
    grid: { x: 0, y: 0, w: gridW, h: 2 },
    spec: {
      schemaVersion: 1,
      template: "inbox_dock",
      config: {
        maxItems,
        kinds: ["screenshot", "download"],
        showThumbnails: false,
        actions: ["quick_look_file", "reveal_in_finder", "copy_text"],
      },
    },
  });
}

/** 构造模板渲染上下文夹具。 */
function makeContext(
  widget: WidgetInstance,
  signals: SignalsMap,
  overrides?: Partial<WidgetRenderContext>,
): WidgetRenderContext {
  return {
    widget,
    signals,
    isEditing: false,
    invokeAction: vi.fn<(action: SafeAction) => Promise<void>>().mockResolvedValue(undefined),
    updateState: vi.fn().mockResolvedValue(undefined),
    refreshSignals: vi.fn().mockResolvedValue(undefined),
    ...overrides,
  };
}

afterEach(() => {
  cleanup();
  vi.useRealTimers();
  vi.restoreAllMocks();
});

describe("QuickNoteWidget 防抖保存、聚焦防覆盖、复制按钮与编辑只读态测试", () => {
  it("覆盖元信息钩子、右键复制菜单显隐与非 quick_note 兜底", () => {
    const tpl = new QuickNoteWidget();
    expect(tpl.getGlassTintHex()).toBe(WIDGET_TINT_PALETTE.QUICK_NOTE);
    expect(tpl.getAccentHex()).toBe(WIDGET_TINT_PALETTE.QUICK_NOTE);
    expect(tpl.getEyebrowLabel(makeNoteWidget("abc"))).toBeNull();
    expect(tpl.isFullBleed()).toBe(true);

    const sandboxCtx = makeContext(makeTestSandboxWidget("w-sb-1"), makeSignals());
    expect(tpl.getExtraMenuItems(sandboxCtx)).toEqual([]);
    expect(tpl.renderBody(sandboxCtx)).toBeNull();

    expect(tpl.getExtraMenuItems(makeContext(makeNoteWidget(""), makeSignals()))).toEqual([]);
    expect(
      tpl.getExtraMenuItems(
        makeContext(
          makeNoteWidget("hello", {
            placeholder: "p",
            monospace: true,
            copyable: false,
          }),
          makeSignals(),
        ),
      ),
    ).toEqual([]);

    const copyCtx = makeContext(makeNoteWidget("记事内容"), makeSignals());
    const menu = tpl.getExtraMenuItems(copyCtx);
    expect(menu).toHaveLength(1);
    menu[0]?.onSelect();
    expect(copyCtx.invokeAction).toHaveBeenCalledWith({
      type: "copy_text",
      text: "记事内容",
    });
  });

  it("覆盖防抖保存、连续输入重置定时器、失焦立即落盘、聚焦屏蔽外部覆盖、复制与只读态", async () => {
    vi.useFakeTimers();
    const tpl = new QuickNoteWidget();
    const updateState = vi.fn().mockResolvedValue(undefined);
    const invokeAction = vi.fn().mockResolvedValue(undefined);

    const ctx1 = makeContext(makeNoteWidget("初始文本"), makeSignals(), {
      updateState,
      invokeAction,
    });
    const { rerender, unmount } = render(<div>{tpl.renderBody(ctx1)}</div>);

    const textarea = screen.getByLabelText("便签卡") as HTMLTextAreaElement;
    expect(textarea.value).toBe("初始文本");
    expect(textarea.readOnly).toBe(false);

    fireEvent.focus(textarea);
    rerender(
      <div>
        {tpl.renderBody(
          makeContext(makeNoteWidget("外部推送文本"), makeSignals(), {
            updateState,
            invokeAction,
          }),
        )}
      </div>,
    );
    expect(textarea.value).toBe("初始文本");

    fireEvent.change(textarea, { target: { value: "草稿一" } });
    fireEvent.change(textarea, { target: { value: "草稿二" } });
    act(() => {
      vi.advanceTimersByTime(C.QUICK_NOTE_SAVE_DEBOUNCE_MS);
    });
    expect(updateState).toHaveBeenCalledTimes(1);
    expect(updateState).toHaveBeenCalledWith({ content: "草稿二" });

    fireEvent.blur(textarea);
    expect(updateState).toHaveBeenCalledTimes(1);

    rerender(
      <div>
        {tpl.renderBody(
          makeContext(makeNoteWidget("后端同步文本"), makeSignals(), {
            updateState,
            invokeAction,
          }),
        )}
      </div>,
    );
    expect(textarea.value).toBe("后端同步文本");

    const copyBtn = screen.getByRole("button", { name: C.MENU_COPY_NOTE });
    fireEvent.doubleClick(copyBtn);
    fireEvent.click(copyBtn);
    expect(invokeAction).toHaveBeenCalledWith({
      type: "copy_text",
      text: "后端同步文本",
    });
    await act(async () => {
      await Promise.resolve();
    });
    expect(copyBtn.getAttribute("data-copied")).toBe("true");

    fireEvent.change(textarea, { target: { value: "失焦提交" } });
    fireEvent.blur(textarea);
    expect(updateState).toHaveBeenCalledWith({ content: "失焦提交" });

    const editCtx = makeContext(
      makeNoteWidget("", {
        placeholder: "空",
        monospace: true,
        copyable: true,
      }),
      makeSignals(),
      { isEditing: true, updateState, invokeAction },
    );
    rerender(<div>{tpl.renderBody(editCtx)}</div>);
    expect((screen.getByLabelText("便签卡") as HTMLTextAreaElement).readOnly).toBe(true);
    expect(screen.queryByRole("button", { name: C.MENU_COPY_NOTE })).toBeNull();

    fireEvent.change(screen.getByLabelText("便签卡"), {
      target: { value: "卸载前未到期" },
    });
    unmount();
  });
});

describe("InboxDockWidget 窄卡/宽卡、空态、三类文件徽标与全动作测试", () => {
  it("空列表与错误模板兜底正常，宽窄形态覆盖 screenshot/pdf/generic 徽标、体积格式化与操作按钮", async () => {
    const tpl = new InboxDockWidget();
    expect(tpl.getGlassTintHex()).toBe(WIDGET_TINT_PALETTE.INBOX_DOCK);
    expect(tpl.getAccentHex()).toBe(WIDGET_TINT_PALETTE.INBOX_DOCK);
    expect(tpl.getEyebrowLabel(makeInboxWidget(4))).toBe(C.EYEBROW_INBOX);
    expect(tpl.renderEyebrowIcon()).not.toBeNull();

    const emptyCtx = makeContext(makeInboxWidget(4), makeSignals([]));
    expect(tpl.renderEyebrowTrailing(emptyCtx)).toBeNull();
    expect(tpl.getExtraMenuItems(emptyCtx)).toEqual([]);
    tpl.handlePrimaryDoubleClick(emptyCtx);
    expect(emptyCtx.invokeAction).not.toHaveBeenCalled();

    const sandboxCtx = makeContext(makeTestSandboxWidget("w-sb-2"), makeSignals([]));
    expect(tpl.renderBody(sandboxCtx)).toBeNull();
    expect(tpl.getExtraMenuItems(sandboxCtx)).toEqual([]);

    const items: InboxSignalItem[] = [
      {
        id: "f-shot",
        name: "Screen.png",
        path: "/tmp/Screen.png",
        kind: "screenshot",
        fileExtension: "png",
        sizeBytes: 2_621_440,
        thumbnailUrl: null,
        addedAt: TEST_NOW_MS,
      },
      {
        id: "f-pdf",
        name: "Spec.pdf",
        path: "/tmp/Spec.pdf",
        kind: "download",
        fileExtension: "pdf",
        sizeBytes: 500,
        thumbnailUrl: null,
        addedAt: TEST_NOW_MS,
      },
      {
        id: "f-bin",
        name: "README",
        path: "/tmp/README",
        kind: "download",
        fileExtension: "",
        sizeBytes: 4096,
        thumbnailUrl: null,
        addedAt: TEST_NOW_MS,
      },
      {
        id: "f-extra",
        name: "Extra.zip",
        path: "/tmp/Extra.zip",
        kind: "download",
        fileExtension: "zip",
        sizeBytes: 8192,
        thumbnailUrl: null,
        addedAt: TEST_NOW_MS,
      },
    ];

    const narrowCtx = makeContext(makeInboxWidget(2, 6), makeSignals(items), {
      targetItemId: "f-pdf",
    });
    const menu = tpl.getExtraMenuItems(narrowCtx);
    expect(menu).toHaveLength(3);
    for (const entry of menu) {
      entry.onSelect();
    }
    expect(narrowCtx.invokeAction).toHaveBeenCalledWith({
      type: "quick_look_file",
      filePath: "/tmp/Spec.pdf",
    });
    expect(narrowCtx.invokeAction).toHaveBeenCalledWith({
      type: "reveal_in_finder",
      filePath: "/tmp/Spec.pdf",
    });
    expect(narrowCtx.invokeAction).toHaveBeenCalledWith({
      type: "copy_text",
      text: "/tmp/Spec.pdf",
    });

    tpl.handlePrimaryDoubleClick(narrowCtx);
    expect(narrowCtx.invokeAction).toHaveBeenLastCalledWith({
      type: "quick_look_file",
      filePath: "/tmp/Screen.png",
    });

    const { rerender } = render(
      <div>
        {tpl.renderEyebrowTrailing(narrowCtx)}
        {tpl.renderBody(narrowCtx)}
      </div>,
    );
    expect(screen.getByText(`4 ${C.INBOX_COUNT_UNIT}`)).toBeTruthy();
    expect(document.querySelectorAll(".sd-inbox-card--narrow")).toHaveLength(3);
    expect(screen.getByText("PNG · 2.5 MB")).toBeTruthy();
    expect(screen.getByText("PDF · 1 KB")).toBeTruthy();
    expect(screen.getByText("FILE · 4 KB")).toBeTruthy();

    const previewBtn = screen.getByRole("button", {
      name: `${C.ACTION_QUICK_LOOK_ARIA} Screen.png`,
    });
    fireEvent.doubleClick(previewBtn);
    fireEvent.click(previewBtn);
    const finderBtn = screen.getByRole("button", {
      name: `${C.ACTION_FINDER_ARIA} Screen.png`,
    });
    fireEvent.doubleClick(finderBtn);
    fireEvent.click(finderBtn);
    const copyBtn = screen.getByRole("button", {
      name: `${C.ACTION_COPY_ARIA} Screen.png`,
    });
    fireEvent.doubleClick(copyBtn);
    fireEvent.click(copyBtn);
    await act(async () => {
      await Promise.resolve();
    });
    expect(copyBtn.getAttribute("data-copied")).toBe("true");

    const row = document.querySelector<HTMLElement>('[data-inbox-id="f-shot"]');
    if (row !== null) {
      fireEvent.doubleClick(row);
    }

    const wideEditCtx = makeContext(makeInboxWidget(4, 6), makeSignals(items), {
      isEditing: true,
      targetItemId: "missing-id",
    });
    expect(tpl.getExtraMenuItems(wideEditCtx)).toHaveLength(3);
    rerender(<div>{tpl.renderBody(wideEditCtx)}</div>);
    expect(document.querySelectorAll(".sd-inbox-card")).toHaveLength(4);
    const wideRow = document.querySelector<HTMLElement>('[data-inbox-id="f-shot"]');
    if (wideRow !== null) {
      fireEvent.doubleClick(wideRow);
    }
    expect(wideEditCtx.invokeAction).not.toHaveBeenCalled();

    rerender(<div>{tpl.renderBody(emptyCtx)}</div>);
    expect(screen.getByText(C.EMPTY_INBOX_TEXT)).toBeTruthy();
  });
});
