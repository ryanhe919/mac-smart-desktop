// 覆盖 BlocksWidget 全部积木节点/图标/色调与 DevPortsWidget 全交互及框架微标测试。
import type {
  BlockNode,
  DevPortSignalItem,
  SafeAction,
  SignalsMap,
  WidgetInstance,
} from "@bridge/types";
import { act, cleanup, fireEvent, render, screen } from "@testing-library/react";
import type { WidgetRenderContext } from "@widgets/core/BaseWidgetTemplate";
import { BlocksWidget } from "@widgets/schema/BlocksWidget";
import { DevPortsWidget } from "@widgets/schema/DevPortsWidget";
import {
  SCHEMA_WIDGET_CONSTANTS as C,
  FRAMEWORK_BADGE_RULES,
  WIDGET_TINT_PALETTE,
} from "@widgets/schema/constants";
import { afterEach, describe, expect, it, vi } from "vitest";
import { makeTestSandboxWidget, makeTestSchemaWidget, makeTestSignals } from "./covTestFixtures";

const HEADER_ICON_NAMES = [
  "folder",
  "server",
  "port",
  "clock",
  "timer",
  "chart",
  "stats",
  "check",
  "done",
  "inbox",
  "note",
  "terminal",
  "globe",
  "cube",
  "unknown-icon",
] as const; // 覆盖全部标题语义图标与默认兜底图标的名称清单

/** 构造空桌面信号集合并允许注入监听端口列表。 */
function makeSignals(ports: DevPortSignalItem[] = []): SignalsMap {
  return makeTestSignals({ ports });
}

/** 构造声明式积木小组件实例夹具。 */
function makeBlocksWidget(root: BlockNode): WidgetInstance {
  return makeTestSchemaWidget({
    id: "w-blocks-1",
    title: "自定义积木",
    spec: { schemaVersion: 1, template: "blocks", root },
  });
}

/** 构造本地端口雷达小组件实例夹具。 */
function makePortsWidget(
  config: {
    maxItems: number;
    showFramework: boolean;
    showProjectLink: boolean;
  } = {
    maxItems: 10,
    showFramework: true,
    showProjectLink: true,
  },
): WidgetInstance {
  return makeTestSchemaWidget({
    id: "w-ports-1",
    title: "本地端口",
    spec: {
      schemaVersion: 1,
      template: "dev_ports",
      config: {
        ...config,
        actions: ["open_in_chrome", "copy_text", "open_in_iterm2"],
      },
    },
  });
}

/** 构造用于错误模板与沙箱态兜底测试的沙箱模式小组件。 */
function makeSandboxWidget(): WidgetInstance {
  return makeTestSandboxWidget("w-sandbox-1", "沙箱卡");
}

/** 构造渲染与动作回调上下文夹具。 */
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
  vi.restoreAllMocks();
});

describe("BlocksWidget 全部积木节点、图标、色调、布局与动作回调测试", () => {
  it("覆盖微染色、顶标省略判定与非 blocks 模板兜底返回 null", () => {
    const tpl = new BlocksWidget();
    expect(tpl.getGlassTintHex()).toBe(WIDGET_TINT_PALETTE.BLOCKS);
    expect(tpl.getAccentHex()).toBe(WIDGET_TINT_PALETTE.BLOCKS);
    expect(tpl.renderEyebrowIcon()).not.toBeNull();

    const sandbox = makeSandboxWidget();
    expect(tpl.getEyebrowLabel(sandbox)).toBe(sandbox.title);
    expect(tpl.renderBody(makeContext(sandbox, makeSignals()))).toBeNull();

    const directHeader = makeBlocksWidget({ type: "header", title: "顶标题" });
    expect(tpl.getEyebrowLabel(directHeader)).toBeNull();

    const stackWithHeader = makeBlocksWidget({
      type: "stack",
      direction: "vertical",
      children: [{ type: "header", title: "栈首标题" }],
    });
    expect(tpl.getEyebrowLabel(stackWithHeader)).toBeNull();

    const markdownRoot = makeBlocksWidget({
      type: "markdown",
      content: "普通正文",
    });
    expect(tpl.getEyebrowLabel(markdownRoot)).toBe("自定义积木");
  });

  it("渲染全部积木类型（header/metric/list/badge/progress/button_row/markdown/stack）并触发安全动作", () => {
    const tpl = new BlocksWidget();
    const copyAction: SafeAction = { type: "copy_text", text: "copied-val" };
    const openAction: SafeAction = {
      type: "open_in_chrome",
      url: "http://localhost:3000",
    };

    const root: BlockNode = {
      type: "stack",
      direction: "vertical",
      gap: "md",
      children: [
        {
          type: "stack",
          direction: "horizontal",
          gap: "xs",
          children: HEADER_ICON_NAMES.map((icon) => ({
            type: "header" as const,
            title: `头-${icon}`,
            ...(icon === "folder" ? { subtitle: "副标题" } : {}),
            icon,
          })),
        },
        {
          type: "stack",
          direction: "horizontal",
          gap: "sm",
          children: [
            {
              type: "metric",
              label: "CPU",
              value: "42",
              unit: "%",
              tone: "accent",
            },
            {
              type: "metric",
              label: "内存",
              value: "8",
              unit: "GB",
              tone: "success",
            },
          ],
        },
        {
          type: "stack",
          direction: "horizontal",
          children: [
            { type: "metric", label: "延迟", value: "90", tone: "warning" },
            { type: "metric", label: "错误", value: "3", tone: "danger" },
            { type: "metric", label: "中性", value: "1", tone: "neutral" },
          ],
        },
        { type: "badge", text: "警告徽章", tone: "warning" },
        { type: "badge", text: "危险徽章", tone: "danger" },
        { type: "badge", text: "成功徽章", tone: "success" },
        { type: "badge", text: "默认徽章" },
        {
          type: "progress",
          label: "构建进度",
          value: 150,
          max: 100,
          tone: "success",
        },
        { type: "progress", label: "磁盘水位", value: -10, tone: "warning" },
        { type: "progress", value: 50, tone: "danger" },
        { type: "progress", label: "默认轨道", value: 30, tone: "accent" },
        { type: "list", items: [], emptyText: "自定义空列表" },
        { type: "list", items: [] },
        {
          type: "list",
          maxItems: 2,
          items: [
            {
              id: "li-1",
              title: "可点击项",
              subtitle: "明细说明",
              badge: "LIVE",
              badgeTone: "accent",
              action: copyAction,
            },
            { id: "li-2", title: "只读项" },
            { id: "li-3", title: "被截断项" },
          ],
        },
        {
          type: "button_row",
          buttons: [
            { label: "主动作", variant: "primary", action: openAction },
            { label: "次动作", variant: "secondary", action: copyAction },
          ],
        },
        { type: "markdown", content: "第一行\n第二行" },
      ],
    };

    const ctx = makeContext(makeBlocksWidget(root), makeSignals());
    render(<div>{tpl.renderBody(ctx)}</div>);

    expect(screen.getByText("头-folder")).toBeTruthy();
    expect(screen.getByText("副标题")).toBeTruthy();
    expect(screen.getByText("100%")).toBeTruthy();
    expect(screen.getByText("0%")).toBeTruthy();
    expect(screen.getByText("自定义空列表")).toBeTruthy();
    expect(screen.getByText(C.EMPTY_LIST_TEXT)).toBeTruthy();
    expect(screen.queryByText("被截断项")).toBeNull();
    expect(screen.getByText(/第一行/)).toBeTruthy();

    fireEvent.click(screen.getByRole("button", { name: /可点击项/ }));
    expect(ctx.invokeAction).toHaveBeenCalledWith(copyAction);

    expect(screen.queryByRole("button", { name: "只读项" })).toBeNull();
    fireEvent.click(screen.getByText("只读项"));
    expect(ctx.invokeAction).toHaveBeenCalledTimes(1);

    fireEvent.click(screen.getByRole("button", { name: "主动作" }));
    expect(ctx.invokeAction).toHaveBeenCalledWith(openAction);
    fireEvent.click(screen.getByRole("button", { name: "次动作" }));
    expect(ctx.invokeAction).toHaveBeenCalledTimes(3);
  });
});

describe("DevPortsWidget 空态、框架色阶、行操作、双击与右键菜单全分支测试", () => {
  it("空端口态渲染空状态卡片、空计数胶囊、空菜单且双击安全空转", () => {
    const tpl = new DevPortsWidget();
    expect(tpl.getGlassTintHex()).toBe(WIDGET_TINT_PALETTE.DEV_PORTS);
    expect(tpl.getAccentHex()).toBe(WIDGET_TINT_PALETTE.DEV_PORTS);
    expect(tpl.getEyebrowLabel(makePortsWidget())).toBe(C.EYEBROW_PORTS);
    expect(tpl.renderEyebrowIcon()).not.toBeNull();

    const emptyCtx = makeContext(makePortsWidget(), makeSignals([]));
    expect(tpl.getExtraMenuItems(emptyCtx)).toEqual([]);
    tpl.handlePrimaryDoubleClick(emptyCtx);
    expect(emptyCtx.invokeAction).not.toHaveBeenCalled();

    render(
      <div>
        {tpl.renderEyebrowTrailing(emptyCtx)}
        {tpl.renderBody(emptyCtx)}
      </div>,
    );
    expect(screen.getByText(`0 ${C.PORTS_ONLINE_UNIT}`)).toBeTruthy();
    expect(screen.getByText(C.EMPTY_PORTS_TEXT)).toBeTruthy();
    expect(tpl.renderBody(makeContext(makeSandboxWidget(), makeSignals([])))).toBeNull();
  });

  it("覆盖 8 档框架微标、打开/复制/双击、编辑态拦截双击及右键目标定位与可选 iTerm 菜单", async () => {
    const tpl = new DevPortsWidget();
    const ports: DevPortSignalItem[] = [
      ...FRAMEWORK_BADGE_RULES.map((rule, idx) => ({
        port: 3000 + idx,
        pid: 100 + idx,
        processName: rule.keywords[0] ?? "node",
        framework: idx === 0 ? "Vite" : null,
        projectId: idx === 0 ? "proj-1" : null,
        projectName: idx === 0 ? "smart-web" : null,
        cwd: idx === 0 ? "/tmp/smart-web" : null,
        url: `http://localhost:${3000 + idx}`,
      })),
      {
        port: 9999,
        pid: 999,
        processName: "custom-daemon",
        framework: null,
        projectId: null,
        projectName: null,
        cwd: null,
        url: "http://localhost:9999",
      },
    ];

    const ctx = makeContext(makePortsWidget(), makeSignals(ports), {
      targetItemId: "3000-100",
    });
    const menuItemsWithCwd = tpl.getExtraMenuItems(ctx);
    expect(menuItemsWithCwd).toHaveLength(3);
    for (const item of menuItemsWithCwd) {
      item.onSelect();
    }
    expect(ctx.invokeAction).toHaveBeenCalledWith({
      type: "open_in_chrome",
      url: "http://localhost:3000",
    });
    expect(ctx.invokeAction).toHaveBeenCalledWith({
      type: "copy_text",
      text: "http://localhost:3000",
    });
    expect(ctx.invokeAction).toHaveBeenCalledWith({
      type: "open_in_iterm2",
      directoryPath: "/tmp/smart-web",
    });

    const ctxNoCwd = makeContext(makePortsWidget(), makeSignals(ports), {
      targetItemId: "9999-999",
    });
    expect(tpl.getExtraMenuItems(ctxNoCwd)).toHaveLength(2);

    const ctxFallback = makeContext(makePortsWidget(), makeSignals(ports), {
      targetItemId: "non-existent",
    });
    expect(tpl.getExtraMenuItems(ctxFallback)).toHaveLength(3);

    tpl.handlePrimaryDoubleClick(ctx);
    expect(ctx.invokeAction).toHaveBeenLastCalledWith({
      type: "open_in_chrome",
      url: "http://localhost:3000",
    });

    const { rerender } = render(
      <div>
        {tpl.renderEyebrowTrailing(ctx)}
        {tpl.renderBody(ctx)}
      </div>,
    );
    expect(document.querySelector(".sd-port-framework-badge--vite")).not.toBeNull();
    expect(document.querySelector(".sd-port-framework-badge--default")).not.toBeNull();

    const openBtn = screen.getByRole("button", {
      name: `${C.ACTION_OPEN_ARIA} http://localhost:3000`,
    });
    fireEvent.doubleClick(openBtn);
    fireEvent.click(openBtn);

    const copyBtn = screen.getByRole("button", {
      name: `${C.ACTION_COPY_ARIA} http://localhost:3000`,
    });
    fireEvent.doubleClick(copyBtn);
    fireEvent.click(copyBtn);
    await act(async () => {
      await Promise.resolve();
    });
    expect(copyBtn.getAttribute("data-copied")).toBe("true");

    const row = document.querySelector<HTMLElement>('[data-port="3000"]');
    expect(row).not.toBeNull();
    if (row !== null) {
      fireEvent.doubleClick(row);
    }
    expect(ctx.invokeAction).toHaveBeenCalledTimes(7);

    const editCtx = makeContext(
      makePortsWidget({
        maxItems: 2,
        showFramework: false,
        showProjectLink: false,
      }),
      makeSignals(ports),
      { isEditing: true },
    );
    rerender(<div>{tpl.renderBody(editCtx)}</div>);
    const editRow = document.querySelector<HTMLElement>('[data-port="3000"]');
    if (editRow !== null) {
      fireEvent.doubleClick(editRow);
    }
    expect(editCtx.invokeAction).not.toHaveBeenCalled();
  });
});
