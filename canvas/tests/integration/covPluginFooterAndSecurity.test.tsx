// 覆盖 PluginInspectorFooter、PluginSecurityReviewPopover 与 PluginSecurityMatrix 全分支测试。
import type {
  PluginGetLogsParams,
  PluginGetLogsResult,
  PluginRollbackParams,
  PluginRuntimeStatus,
  RustPluginSummary,
} from "@bridge/types";
import { PluginInspectorFooter } from "@features/plugin-inspector/PluginInspectorFooter";
import {
  PluginSecurityMatrix,
  buildPluginPermissionBadges,
} from "@features/plugin-inspector/PluginSecurityMatrix";
import { PluginSecurityReviewPopover } from "@features/plugin-inspector/PluginSecurityReviewPopover";
import { PLUGIN_INSPECTOR_CONSTANTS as C } from "@features/plugin-inspector/constants";
import { act, cleanup, fireEvent, render, screen } from "@testing-library/react";
import { RUST_PLUGIN_GATE_CONSTANTS as GATE_C } from "@widgets/core/constants";
import { afterEach, describe, expect, it, vi } from "vitest";
import { makeTestPlugin } from "./covTestFixtures";

const PLUGIN_ID = "rust-plugin-sec-test"; // 安全审查与底栏测试插件标识
const WIDGET_ID = "widget-sec-test"; // 关联小组件标识
const SAMPLE_RUST_SOURCE = [
  "fn main() {",
  '    let _ = std::process::Command::new("ps");',
  "",
  '    let _ = std::net::TcpStream::connect("127.0.0.1:8080");',
  '    let _ = std::fs::read_to_string("/tmp/a");',
  '    println!("cpu=12");',
  "}",
].join("\n"); // 包含空行与各类系统调用的测试 Rust 源码片段

/** 构造可覆盖状态、执行引擎、快照数与源码预览的 Rust 插件摘要夹具。 */
function makePlugin(overrides?: Partial<RustPluginSummary>): RustPluginSummary {
  return makeTestPlugin(PLUGIN_ID, {
    name: "网络探针",
    description: "本机回环状态巡检",
    version: "1.2.0",
    status: "pending_approval",
    executionEngine: "native",
    permissions: {
      readSystemMetrics: true,
      readFilesystemPaths: ["/tmp/a", "/var/log/app.log"],
      networkLocalhost: true,
      spawnSubprocess: true,
    },
    commands: [
      { name: "refresh", label: "立即刷新", mutating: false },
      { name: "restart", label: "重启服务", mutating: true },
    ],
    snapshotCount: 2,
    sourcePreview: SAMPLE_RUST_SOURCE,
    ...overrides,
  });
}

/** 构造用于测试异步日志加载态的延迟 Promise 控制器。 */
function createDeferred<T>() {
  let resolveFn: (value: T) => void = () => undefined;
  const promise = new Promise<T>((resolve) => {
    resolveFn = resolve;
  });
  return { promise, resolve: resolveFn };
}

afterEach(() => {
  cleanup();
  vi.restoreAllMocks();
});

describe("PluginInspectorFooter 状态标签、异步日志展开与快照回滚全分支测试", () => {
  it("准确渲染 running / pending_approval / stopped / error 四种状态标签并控制回滚按钮显隐", () => {
    const statuses: readonly { status: PluginRuntimeStatus; label: string }[] = [
      { status: "running", label: C.STATUS_RUNNING_LABEL },
      { status: "pending_approval", label: C.STATUS_PENDING_LABEL },
      { status: "stopped", label: C.STATUS_STOPPED_LABEL },
      { status: "compile_error", label: C.STATUS_ERROR_LABEL },
    ];
    const onLogs = vi.fn<(p: PluginGetLogsParams) => Promise<PluginGetLogsResult | null>>();
    const onRollback = vi
      .fn<(p: PluginRollbackParams) => Promise<boolean>>()
      .mockResolvedValue(true);

    const { rerender } = render(
      <PluginInspectorFooter
        plugin={makePlugin({ status: "running", snapshotCount: 0 })}
        isBusy={false}
        onGetPluginLogs={onLogs}
        onRollbackPlugin={onRollback}
      />,
    );
    expect(document.querySelector('[data-plugin-action="rollback"]')).toBeNull();

    for (const item of statuses) {
      rerender(
        <PluginInspectorFooter
          plugin={makePlugin({ status: item.status, snapshotCount: 1 })}
          isBusy={item.status === "stopped"}
          onGetPluginLogs={onLogs}
          onRollbackPlugin={onRollback}
        />,
      );
      expect(screen.getByText(item.label)).toBeTruthy();
      const rollbackBtn = document.querySelector<HTMLButtonElement>(
        '[data-plugin-action="rollback"]',
      );
      expect(rollbackBtn).not.toBeNull();
      expect(rollbackBtn?.disabled).toBe(item.status === "stopped");
    }

    const activeRollback = document.querySelector<HTMLButtonElement>(
      '[data-plugin-action="rollback"]',
    );
    if (activeRollback !== null) {
      fireEvent.click(activeRollback);
    }
    expect(onRollback).toHaveBeenCalledWith({ pluginId: PLUGIN_ID });
  });

  it("日志按钮覆盖加载中、多行日志展示、收起及空日志/null 降级提示", async () => {
    const deferred = createDeferred<PluginGetLogsResult | null>();
    const onLogs = vi
      .fn<(p: PluginGetLogsParams) => Promise<PluginGetLogsResult | null>>()
      .mockReturnValueOnce(deferred.promise)
      .mockResolvedValueOnce(null);
    const onRollback = vi
      .fn<(p: PluginRollbackParams) => Promise<boolean>>()
      .mockResolvedValue(true);

    render(
      <PluginInspectorFooter
        plugin={makePlugin()}
        isBusy={false}
        onGetPluginLogs={onLogs}
        onRollbackPlugin={onRollback}
      />,
    );

    const toggleBtn = screen.getByRole("button", { name: C.LOGS_TOGGLE_SHOW });
    fireEvent.click(toggleBtn);
    expect(screen.getByText(C.LOGS_LOADING_TEXT)).toBeTruthy();

    await act(async () => {
      deferred.resolve({
        pluginId: PLUGIN_ID,
        lines: ["[INFO] boot", "[INFO] tick=1"],
        truncated: false,
      });
      await deferred.promise;
    });
    const logsBox = document.querySelector('[data-plugin-logs-box="true"]');
    expect(logsBox?.textContent).toBe("[INFO] boot\n[INFO] tick=1");

    fireEvent.click(screen.getByRole("button", { name: C.LOGS_TOGGLE_HIDE }));
    expect(document.querySelector('[data-plugin-logs-box="true"]')).toBeNull();

    await act(async () => {
      fireEvent.click(screen.getByRole("button", { name: C.LOGS_TOGGLE_SHOW }));
      await Promise.resolve();
    });
    expect(screen.getByText(C.LOGS_EMPTY_TEXT)).toBeTruthy();
    expect(onLogs).toHaveBeenCalledWith({
      pluginId: PLUGIN_ID,
      limit: C.LOG_FETCH_LIMIT,
    });
  });
});

describe("PluginSecurityMatrix 权限胶囊联动高亮、WASM/Native 护栏与源码折叠测试", () => {
  it("buildPluginPermissionBadges 覆盖全部 4 类权限与最小权限回退", () => {
    const full = buildPluginPermissionBadges({
      readSystemMetrics: true,
      spawnSubprocess: true,
      networkLocalhost: true,
      readFilesystemPaths: ["/tmp"],
    });
    expect(full.map((item) => item.key)).toEqual(["metrics", "subprocess", "localhost", "fs"]);

    const minimal = buildPluginPermissionBadges({
      readSystemMetrics: false,
      spawnSubprocess: false,
      networkLocalhost: false,
      readFilesystemPaths: [],
    });
    expect(minimal).toEqual([{ key: "minimal", label: GATE_C.PERM_MINIMAL_LABEL }]);
  });

  it("点击权限胶囊自动展开源码、联动高亮对应行、再次点击取消聚焦并区分 WASM 与 Native 护栏", () => {
    const scrollIntoViewMock = vi.fn();
    Element.prototype.scrollIntoView = scrollIntoViewMock;

    const { rerender } = render(
      <PluginSecurityMatrix plugin={makePlugin({ executionEngine: "native" })} />,
    );
    expect(document.querySelector('[data-guardrail-engine="native"]')).not.toBeNull();
    expect(screen.getByText("/tmp/a")).toBeTruthy();
    expect(screen.getByText("restart · 写操作")).toBeTruthy();
    expect(document.querySelector(".sd-plugin-source-code")).toBeNull();

    const localhostBtn = document.querySelector<HTMLButtonElement>('[data-perm-key="localhost"]');
    expect(localhostBtn).not.toBeNull();
    if (localhostBtn !== null) {
      fireEvent.click(localhostBtn);
    }
    expect(localhostBtn?.getAttribute("aria-pressed")).toBe("true");
    expect(document.querySelector(".sd-plugin-source-code")).not.toBeNull();
    const highlighted = document.querySelectorAll('[data-source-highlighted="true"]');
    expect(highlighted.length).toBe(1);
    expect(scrollIntoViewMock).toHaveBeenCalledTimes(1);

    if (localhostBtn !== null) {
      fireEvent.click(localhostBtn);
    }
    expect(localhostBtn?.getAttribute("aria-pressed")).toBe("false");
    expect(document.querySelectorAll('[data-source-highlighted="true"]').length).toBe(3);

    fireEvent.click(screen.getByRole("button", { name: C.SOURCE_HIDE_LABEL }));
    expect(document.querySelector(".sd-plugin-source-code")).toBeNull();

    rerender(
      <PluginSecurityMatrix
        plugin={makePlugin({
          executionEngine: "wasm",
          sourcePreview: null,
          commands: [],
          permissions: {
            readSystemMetrics: false,
            readFilesystemPaths: [],
            networkLocalhost: false,
            spawnSubprocess: false,
          },
        })}
      />,
    );
    expect(document.querySelector('[data-guardrail-engine="wasm"]')).not.toBeNull();
    expect(document.querySelector('[data-plugin-source-toggle="true"]')).toBeNull();
    const minimalBtn = document.querySelector<HTMLButtonElement>('[data-perm-key="minimal"]');
    if (minimalBtn !== null) {
      fireEvent.click(minimalBtn);
    }
    expect(minimalBtn?.getAttribute("aria-pressed")).toBe("true");
  });
});

describe("PluginSecurityReviewPopover 空态、快照回滚/保持预览、审批拒绝与禁用态测试", () => {
  it("空 reviewState 或未命中插件返回 null，覆盖批准、拒绝、保持预览、回滚与忙态禁用", () => {
    const onApprove = vi.fn<(id: string) => Promise<void>>().mockResolvedValue(undefined);
    const onRemove = vi.fn<(id: string) => Promise<void>>().mockResolvedValue(undefined);
    const onRollback = vi
      .fn<(p: PluginRollbackParams) => Promise<boolean>>()
      .mockResolvedValue(true);
    const onClose = vi.fn();
    const pluginNoSnap = makeTestPlugin(PLUGIN_ID, {
      name: "网络探针",
      description: "本机回环状态巡检",
      version: "1.2.0",
      status: "pending_approval",
      executionEngine: "native",
    });
    const pluginWithSnap = makePlugin({ snapshotCount: 3 });

    const { rerender } = render(
      <PluginSecurityReviewPopover
        reviewState={null}
        plugins={[pluginNoSnap]}
        pendingPluginIds={new Set()}
        onApprovePlugin={onApprove}
        onRemovePlugin={onRemove}
        onRollbackPlugin={onRollback}
        onClose={onClose}
      />,
    );
    expect(document.querySelector("[data-plugin-review-popover]")).toBeNull();

    rerender(
      <PluginSecurityReviewPopover
        reviewState={{ widgetId: WIDGET_ID, pluginId: "unknown-id" }}
        plugins={[pluginNoSnap]}
        pendingPluginIds={new Set()}
        onApprovePlugin={onApprove}
        onRemovePlugin={onRemove}
        onRollbackPlugin={onRollback}
        onClose={onClose}
      />,
    );
    expect(document.querySelector("[data-plugin-review-popover]")).toBeNull();

    rerender(
      <PluginSecurityReviewPopover
        reviewState={{ widgetId: WIDGET_ID, pluginId: PLUGIN_ID }}
        plugins={[pluginNoSnap]}
        pendingPluginIds={new Set()}
        onApprovePlugin={onApprove}
        onRemovePlugin={onRemove}
        onRollbackPlugin={onRollback}
        onClose={onClose}
      />,
    );
    fireEvent.click(screen.getByRole("button", { name: C.KEEP_PREVIEW_LABEL }));
    expect(onClose).toHaveBeenCalledTimes(1);

    fireEvent.click(screen.getByRole("button", { name: C.APPROVE_RUN_LABEL }));
    expect(onApprove).toHaveBeenCalledWith(PLUGIN_ID);
    expect(onClose).toHaveBeenCalledTimes(2);

    fireEvent.click(screen.getByRole("button", { name: C.REJECT_REMOVE_LABEL }));
    expect(onRemove).toHaveBeenCalledWith(PLUGIN_ID);
    expect(onClose).toHaveBeenCalledTimes(3);

    rerender(
      <PluginSecurityReviewPopover
        reviewState={{ widgetId: WIDGET_ID, pluginId: PLUGIN_ID }}
        plugins={[pluginWithSnap]}
        pendingPluginIds={new Set()}
        onApprovePlugin={onApprove}
        onRemovePlugin={onRemove}
        onRollbackPlugin={onRollback}
        onClose={onClose}
      />,
    );
    fireEvent.click(screen.getByRole("button", { name: C.ROLLBACK_BUTTON_LABEL }));
    expect(onRollback).toHaveBeenCalledWith({ pluginId: PLUGIN_ID });

    rerender(
      <PluginSecurityReviewPopover
        reviewState={{ widgetId: WIDGET_ID, pluginId: PLUGIN_ID }}
        plugins={[pluginWithSnap]}
        pendingPluginIds={new Set([PLUGIN_ID])}
        onApprovePlugin={onApprove}
        onRemovePlugin={onRemove}
        onRollbackPlugin={onRollback}
        onClose={onClose}
      />,
    );
    expect(
      (
        screen.getByRole("button", {
          name: C.APPROVE_RUN_LABEL,
        }) as HTMLButtonElement
      ).disabled,
    ).toBe(true);
    expect(
      (
        screen.getByRole("button", {
          name: C.REJECT_REMOVE_LABEL,
        }) as HTMLButtonElement
      ).disabled,
    ).toBe(true);
    expect(
      (
        screen.getByRole("button", {
          name: C.ROLLBACK_BUTTON_LABEL,
        }) as HTMLButtonElement
      ).disabled,
    ).toBe(true);
  });
});
