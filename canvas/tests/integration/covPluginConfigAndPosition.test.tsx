// 覆盖 PluginConfigForm 全字段类型防抖热更新与 pluginInspectorPosition 防遮挡定位测试。
import type { PluginFieldSpec, PluginUpdateConfigParams, RustPluginSummary } from "@bridge/types";
import { PluginConfigForm } from "@features/plugin-inspector/PluginConfigForm";
import {
  PLUGIN_INSPECTOR_CONSTANTS as C,
  PLUGIN_INTERVAL_PRESETS,
} from "@features/plugin-inspector/constants";
import {
  computeSidePopoverPosition,
  useSidePopoverPosition,
} from "@features/plugin-inspector/pluginInspectorPosition";
import { act, cleanup, fireEvent, render, renderHook, screen } from "@testing-library/react";
import { useRef } from "react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { makeTestPlugin } from "./covTestFixtures";

const PLUGIN_ID = "rust-plugin-config-test"; // 配置表单测试插件标识
const TARGET_WIDGET_ID = "widget-inspector-pos"; // 侧边浮层定位目标小组件标识
const VIEWPORT_W = 1440; // 标准测试视口宽度
const VIEWPORT_H = 900; // 标准测试视口高度
const POPOVER_W = 280; // 侧边浮层测试宽度
const POPOVER_H = 380; // 侧边浮层测试高度
const POPOVER_MAX_H = 440; // 侧边浮层测试最大高度

/** 构造模拟的 DOMRect 对象。 */
function makeRect(left: number, top: number, width: number, height: number): DOMRect {
  return {
    x: left,
    y: top,
    left,
    top,
    width,
    height,
    right: left + width,
    bottom: top + height,
    toJSON: () => ({}),
  };
}

/** 临时设置窗口视口尺寸并返回恢复函数。 */
function setViewportSize(width: number, height: number): () => void {
  const prevW = window.innerWidth;
  const prevH = window.innerHeight;
  Object.defineProperty(window, "innerWidth", {
    configurable: true,
    value: width,
  });
  Object.defineProperty(window, "innerHeight", {
    configurable: true,
    value: height,
  });
  return () => {
    Object.defineProperty(window, "innerWidth", {
      configurable: true,
      value: prevW,
    });
    Object.defineProperty(window, "innerHeight", {
      configurable: true,
      value: prevH,
    });
  };
}

/** 构造带指定配置声明与当前值的 Rust 插件摘要夹具。 */
function makePlugin(overrides?: Partial<RustPluginSummary>): RustPluginSummary {
  return makeTestPlugin(PLUGIN_ID, overrides);
}

/** 构造覆盖布尔、整数滑块、浮点滑块、枚举、空枚举、路径、无界数值与文本的全类型字段声明。 */
function makeAllFieldSpecs(): PluginFieldSpec[] {
  return [
    { key: "enabled", label: "启用告警", type: "boolean", defaultValue: false },
    {
      key: "limit",
      label: "条目上限",
      type: "integer",
      min: 1,
      max: 20,
      defaultValue: 5,
    },
    { key: "threshold", label: "负载阈值", type: "number", min: 0, max: 10 },
    {
      key: "mode",
      label: "展示模式",
      type: "enum",
      options: ["compact", "full"],
    },
    { key: "emptyEnum", label: "空枚举回退", type: "enum", options: [] },
    { key: "watchPath", label: "监控路径", type: "path", defaultValue: "/tmp" },
    { key: "port", label: "监听端口", type: "integer" },
    { key: "title", label: "副标题", type: "string" },
  ];
}

afterEach(() => {
  cleanup();
  vi.useRealTimers();
  vi.restoreAllMocks();
});

describe("PluginConfigForm 全字段类型、边界值、防抖落盘与清理测试", () => {
  it("空 schema 显示友好文案，切换全部刷新频率并验证秒/分钟标签格式化与防抖失败清除徽标", async () => {
    vi.useFakeTimers();
    const onUpdate = vi
      .fn<(p: PluginUpdateConfigParams) => Promise<boolean>>()
      .mockResolvedValueOnce(true)
      .mockResolvedValueOnce(false);
    const plugin = makePlugin({ intervalMs: 300_000, configSchema: [] });

    render(<PluginConfigForm plugin={plugin} onUpdatePluginConfig={onUpdate} />);
    expect(screen.getByText(C.NO_CONFIG_FIELDS_TEXT)).toBeTruthy();
    expect(screen.getAllByText("5m").length).toBeGreaterThanOrEqual(2);

    const firstPreset = PLUGIN_INTERVAL_PRESETS[0];
    const secondPreset = PLUGIN_INTERVAL_PRESETS[1];
    if (firstPreset !== undefined && secondPreset !== undefined) {
      fireEvent.click(screen.getByRole("button", { name: firstPreset.label }));
      fireEvent.click(screen.getByRole("button", { name: secondPreset.label }));
    }
    expect(screen.getByText(C.SAVING_STATUS_TEXT)).toBeTruthy();

    await act(async () => {
      vi.advanceTimersByTime(C.CONFIG_DEBOUNCE_MS);
      await Promise.resolve();
    });
    expect(onUpdate).toHaveBeenCalledTimes(1);
    expect(onUpdate).toHaveBeenLastCalledWith({
      pluginId: PLUGIN_ID,
      config: {},
      intervalMs: 5000,
    });
    expect(screen.getByText(C.SAVED_STATUS_TEXT)).toBeTruthy();

    const thirdPreset = PLUGIN_INTERVAL_PRESETS[2];
    if (thirdPreset !== undefined) {
      fireEvent.click(screen.getByRole("button", { name: thirdPreset.label }));
    }
    await act(async () => {
      vi.advanceTimersByTime(C.CONFIG_DEBOUNCE_MS);
      await Promise.resolve();
    });
    expect(screen.queryByText(C.SAVED_STATUS_TEXT)).toBeNull();
    expect(screen.queryByText(C.SAVING_STATUS_TEXT)).toBeNull();
  });

  it("覆盖全部字段控件交互、非法数字忽略、默认草稿回填、plugin 切换重置与卸载自动冲刷挂起变更", async () => {
    vi.useFakeTimers();
    const onUpdate = vi
      .fn<(p: PluginUpdateConfigParams) => Promise<boolean>>()
      .mockResolvedValue(true);
    const pluginA = makePlugin({
      configSchema: makeAllFieldSpecs(),
      config: { mode: 123, title: null, port: 8080 },
    });

    const { rerender, unmount } = render(
      <PluginConfigForm plugin={pluginA} onUpdatePluginConfig={onUpdate} />,
    );

    const toggle = screen.getByRole("switch", { name: "启用告警" });
    expect(toggle.getAttribute("aria-checked")).toBe("false");
    fireEvent.click(toggle);
    expect(toggle.getAttribute("aria-checked")).toBe("true");

    const intRange = screen.getByLabelText("条目上限");
    fireEvent.change(intRange, { target: { value: "12" } });

    const floatRange = screen.getByLabelText("负载阈值");
    expect((floatRange as HTMLInputElement).value).toBe("0");
    fireEvent.change(floatRange, { target: { value: "4.5" } });

    const enumSelect = screen.getByLabelText("展示模式") as HTMLSelectElement;
    expect(enumSelect.value).toBe("compact");
    fireEvent.change(enumSelect, { target: { value: "full" } });

    const emptyEnumInput = screen.getByLabelText("空枚举回退");
    fireEvent.change(emptyEnumInput, { target: { value: "manual" } });

    const pathInput = screen.getByLabelText("监控路径");
    expect(pathInput.className).toContain("sd-mono-tabular");
    fireEvent.change(pathInput, { target: { value: "/var/log" } });

    const portInput = screen.getByLabelText("监听端口");
    fireEvent.change(portInput, { target: { value: "9090" } });

    const titleInput = screen.getByLabelText("副标题");
    expect((titleInput as HTMLInputElement).value).toBe("");
    fireEvent.change(titleInput, { target: { value: "核心节点" } });

    await act(async () => {
      vi.advanceTimersByTime(C.CONFIG_DEBOUNCE_MS);
      await Promise.resolve();
    });
    expect(onUpdate).toHaveBeenCalledTimes(1);
    expect(onUpdate).toHaveBeenLastCalledWith({
      pluginId: PLUGIN_ID,
      intervalMs: 5000,
      config: expect.objectContaining({
        enabled: true,
        limit: 12,
        threshold: 4.5,
        mode: "full",
        emptyEnum: "manual",
        watchPath: "/var/log",
        port: 9090,
        title: "核心节点",
      }),
    });

    const pluginB = makePlugin({
      intervalMs: 1000,
      configSchema: makeAllFieldSpecs(),
      config: { enabled: false, title: "已重置" },
    });
    rerender(<PluginConfigForm plugin={pluginB} onUpdatePluginConfig={onUpdate} />);
    expect((screen.getByLabelText("副标题") as HTMLInputElement).value).toBe("已重置");

    fireEvent.change(screen.getByLabelText("副标题"), {
      target: { value: "未落盘即卸载" },
    });
    unmount();
    expect(onUpdate).toHaveBeenCalledTimes(2);
    expect(onUpdate).toHaveBeenLastCalledWith({
      pluginId: PLUGIN_ID,
      intervalMs: 1000,
      config: expect.objectContaining({
        enabled: false,
        title: "未落盘即卸载",
      }),
    });
    act(() => {
      vi.advanceTimersByTime(C.CONFIG_DEBOUNCE_MS * 2);
    });
    expect(onUpdate).toHaveBeenCalledTimes(2);
  });
});

describe("pluginInspectorPosition 四向防遮挡定位与 resize 热区同步测试", () => {
  it("依次覆盖空矩形、零尺寸、右侧、左侧、下方、上方兜底及窄屏安全边距钳制", () => {
    const restore = setViewportSize(VIEWPORT_W, VIEWPORT_H);
    try {
      const nullPos = computeSidePopoverPosition(null, POPOVER_W, POPOVER_H, POPOVER_MAX_H);
      expect(nullPos.transformOrigin).toBe("center center");

      const zeroPos = computeSidePopoverPosition(
        makeRect(50, 50, 0, 0),
        POPOVER_W,
        POPOVER_H,
        POPOVER_MAX_H,
      );
      expect(zeroPos.transformOrigin).toBe("center center");

      const rightPos = computeSidePopoverPosition(
        makeRect(100, 100, 300, 200),
        POPOVER_W,
        POPOVER_H,
        POPOVER_MAX_H,
      );
      expect(rightPos.transformOrigin).toBe("left top");
      expect(rightPos.left).toBe(400 + C.ANCHOR_GAP_PX);

      const leftPos = computeSidePopoverPosition(
        makeRect(1080, 100, 320, 200),
        POPOVER_W,
        POPOVER_H,
        POPOVER_MAX_H,
      );
      expect(leftPos.transformOrigin).toBe("right top");
      expect(leftPos.left).toBe(1080 - C.ANCHOR_GAP_PX - POPOVER_W);

      const belowPos = computeSidePopoverPosition(
        makeRect(160, 40, 1120, 220),
        POPOVER_W,
        POPOVER_H,
        POPOVER_MAX_H,
      );
      expect(belowPos.transformOrigin).toBe("center top");
      expect(belowPos.top).toBe(260 + C.ANCHOR_GAP_PX);

      const abovePos = computeSidePopoverPosition(
        makeRect(160, 520, 1120, 320),
        POPOVER_W,
        POPOVER_H,
        POPOVER_MAX_H,
      );
      expect(abovePos.transformOrigin).toBe("center bottom");
      expect(abovePos.top).toBe(520 - C.ANCHOR_GAP_PX - POPOVER_H);

      const clampedFallback = computeSidePopoverPosition(
        makeRect(160, 200, 1120, 620),
        POPOVER_W,
        POPOVER_H,
        POPOVER_MAX_H,
      );
      expect(clampedFallback.transformOrigin).toBe("left top");
      expect(clampedFallback.top).toBe(200);
      expect(clampedFallback.left).toBe(VIEWPORT_W - POPOVER_W - C.VIEWPORT_MARGIN_PX);
    } finally {
      restore();
    }
  });

  it("useSidePopoverPosition 在挂载、无变化 resize 与位置变化 resize 时精准触发同步", () => {
    const restore = setViewportSize(VIEWPORT_W, VIEWPORT_H);
    const target = document.createElement("div");
    target.setAttribute("data-widget-id", TARGET_WIDGET_ID);
    let rect = makeRect(80, 80, 260, 180);
    vi.spyOn(target, "getBoundingClientRect").mockImplementation(() => rect);
    document.body.appendChild(target);
    const onSync = vi.fn();

    try {
      const { result, unmount } = renderHook(() => {
        const ref = useRef<HTMLElement | null>(null);
        return useSidePopoverPosition(
          TARGET_WIDGET_ID,
          ref,
          POPOVER_W,
          POPOVER_MAX_H,
          false,
          onSync,
        );
      });
      expect(result.current.transformOrigin).toBe("left top");
      expect(onSync).toHaveBeenCalledTimes(1);

      act(() => {
        window.dispatchEvent(new Event("resize"));
      });
      expect(onSync).toHaveBeenCalledTimes(1);

      rect = makeRect(1080, 80, 320, 180);
      act(() => {
        window.dispatchEvent(new Event("resize"));
      });
      expect(result.current.transformOrigin).toBe("right top");
      expect(onSync).toHaveBeenCalledTimes(2);
      const { result: noSyncResult, unmount: unmountNoSync } = renderHook(() => {
        const popEl = document.createElement("div");
        Object.defineProperty(popEl, "offsetHeight", { value: 300 });
        const ref = useRef<HTMLElement | null>(popEl);
        return useSidePopoverPosition(TARGET_WIDGET_ID, ref, POPOVER_W, POPOVER_MAX_H, false);
      });
      expect(noSyncResult.current.transformOrigin).toBe("right top");
      unmountNoSync();
      unmount();
    } finally {
      target.remove();
      restore();
    }
  });
});
