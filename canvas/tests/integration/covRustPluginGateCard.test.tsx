// 覆盖 RustPluginGateCard 全部异常/停用/待授权状态与 PluginMockPreviewShell 预览壳测试。
import type { RustPluginSummary } from "@bridge/types";
import { PLUGIN_INSPECTOR_CONSTANTS as INSP_C } from "@features/plugin-inspector/constants";
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { PluginMockPreviewShell, RustPluginGateCard } from "@widgets/core/RustPluginGateCard";
import { RUST_PLUGIN_GATE_CONSTANTS as GATE_C } from "@widgets/core/constants";
import { afterEach, describe, expect, it, vi } from "vitest";
import { makeTestPlugin } from "./covTestFixtures";

const PLUGIN_ID = "gate-plugin-1"; // 门禁测试插件标识
const LONG_ERROR_LINE =
  "error[E0425]: cannot find value `missing_symbol` in this scope with extra long diagnostic detail"; // 超过截断上限的编译错误首行

/** 构造 Rust 插件门禁测试夹具。 */
function makePlugin(overrides?: Partial<RustPluginSummary>): RustPluginSummary {
  return makeTestPlugin(PLUGIN_ID, {
    name: "磁盘监控",
    description: "监控磁盘空间",
    status: "pending_approval",
    snapshotCount: 1,
    sourcePreview: "fn main() {}",
    ...overrides,
  });
}

afterEach(() => {
  cleanup();
  vi.restoreAllMocks();
});

describe("RustPluginGateCard 全状态门禁与 PluginMockPreviewShell 预览壳测试", () => {
  it("覆盖 pending_approval、stopped、compile_error、runtime_error 与 AI 修复/回滚/移除/日志折叠", () => {
    const onApprove = vi.fn();
    const onEnable = vi.fn();
    const onRemove = vi.fn();
    const onRollback = vi.fn().mockResolvedValue(true);
    const onReview = vi.fn();
    const onDiagnose = vi.fn();

    const { rerender } = render(
      <RustPluginGateCard
        plugin={makePlugin({ status: "pending_approval" })}
        isCompactCard={true}
        onApprovePlugin={onApprove}
        onRemovePlugin={onRemove}
        onRollbackPlugin={onRollback}
        onOpenSecurityReview={onReview}
      />,
    );
    expect(screen.getByText(GATE_C.SOURCE_AI_LABEL)).toBeTruthy();
    expect(screen.getByText(GATE_C.BUILD_RUSTC_LABEL)).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: GATE_C.APPROVE_BUTTON_LABEL }));
    fireEvent.click(screen.getByRole("button", { name: GATE_C.REMOVE_BUTTON_LABEL }));
    fireEvent.click(screen.getByRole("button", { name: INSP_C.ROLLBACK_BUTTON_LABEL }));
    fireEvent.click(screen.getByRole("button", { name: INSP_C.REVIEW_AND_ENABLE_LABEL }));
    expect(onApprove).toHaveBeenCalledWith(PLUGIN_ID);
    expect(onRemove).toHaveBeenCalledWith(PLUGIN_ID);
    expect(onRollback).toHaveBeenCalledWith({ pluginId: PLUGIN_ID });
    expect(onReview).toHaveBeenCalledWith(PLUGIN_ID);

    rerender(
      <RustPluginGateCard
        plugin={makePlugin({ status: "pending_approval", snapshotCount: 0 })}
        isPending={true}
        onApprovePlugin={onApprove}
        onRemovePlugin={onRemove}
      />,
    );
    expect(
      (screen.getByRole("button", { name: GATE_C.APPROVE_LOADING_LABEL }) as HTMLButtonElement)
        .disabled,
    ).toBe(true);

    rerender(
      <RustPluginGateCard
        plugin={makePlugin({
          status: "compile_error",
          source: "local",
          buildKind: "cargo",
          lastError: `${LONG_ERROR_LINE}\nsecond line`,
        })}
        onSetPluginEnabled={onEnable}
        onRemovePlugin={onRemove}
        onRollbackPlugin={onRollback}
        onDiagnoseWithAI={onDiagnose}
      />,
    );
    expect(screen.getByText(GATE_C.SOURCE_LOCAL_LABEL)).toBeTruthy();
    expect(screen.getByText(GATE_C.BUILD_CARGO_LABEL)).toBeTruthy();
    const rootCause = document.querySelector('[data-plugin-root-cause="true"]');
    expect(rootCause?.textContent).toContain(GATE_C.ROOT_CAUSE_COMPILE_PREFIX);
    expect(rootCause?.textContent).toContain("…");
    fireEvent.click(screen.getByRole("button", { name: INSP_C.ERROR_LOGS_HIDE_LABEL }));
    expect(document.querySelector(".sd-plugin-error-box")).toBeNull();
    fireEvent.click(screen.getByRole("button", { name: INSP_C.AI_FIX_BUTTON_LABEL }));
    fireEvent.click(screen.getByRole("button", { name: GATE_C.RETRY_ENABLE_LABEL }));
    fireEvent.click(screen.getByRole("button", { name: INSP_C.ROLLBACK_BUTTON_LABEL }));
    fireEvent.click(screen.getByRole("button", { name: GATE_C.REMOVE_BUTTON_LABEL }));
    expect(onDiagnose).toHaveBeenCalledTimes(1);
    expect(onEnable).toHaveBeenCalledWith(PLUGIN_ID, true);
    expect(onRollback).toHaveBeenCalledTimes(2);
    expect(onRemove).toHaveBeenCalledTimes(2);

    rerender(
      <RustPluginGateCard
        plugin={makePlugin({ status: "compile_error", lastError: null, snapshotCount: 0 })}
        onSetPluginEnabled={onEnable}
        onRemovePlugin={onRemove}
      />,
    );
    expect(screen.getAllByText(GATE_C.COMPILE_ERROR_FALLBACK).length).toBeGreaterThanOrEqual(1);

    rerender(
      <RustPluginGateCard
        plugin={makePlugin({ status: "runtime_error", lastError: "panic: boom", snapshotCount: 0 })}
        onSetPluginEnabled={onEnable}
        onRemovePlugin={onRemove}
      />,
    );
    expect(document.querySelector('[data-plugin-root-cause="true"]')?.textContent).toContain(
      GATE_C.ROOT_CAUSE_RUNTIME_PREFIX,
    );

    rerender(
      <RustPluginGateCard
        plugin={makePlugin({ status: "runtime_error", lastError: null, snapshotCount: 0 })}
        isPending={true}
        onSetPluginEnabled={onEnable}
        onRemovePlugin={onRemove}
      />,
    );
    expect(screen.getAllByText(GATE_C.RUNTIME_ERROR_FALLBACK).length).toBeGreaterThanOrEqual(1);
    expect(
      (screen.getByRole("button", { name: GATE_C.PROCESSING_LABEL }) as HTMLButtonElement).disabled,
    ).toBe(true);

    rerender(
      <RustPluginGateCard
        plugin={makePlugin({ status: "stopped" })}
        isPending={false}
        onSetPluginEnabled={onEnable}
        onRemovePlugin={onRemove}
      />,
    );
    expect(screen.getByText(GATE_C.STOPPED_NOTICE_TEXT)).toBeTruthy();
    expect(screen.getByRole("button", { name: GATE_C.START_PLUGIN_LABEL })).toBeTruthy();

    rerender(
      <RustPluginGateCard
        plugin={makePlugin({ status: "stopped" })}
        isPending={true}
        onSetPluginEnabled={onEnable}
        onRemovePlugin={onRemove}
      />,
    );
    expect(
      (screen.getByRole("button", { name: GATE_C.APPROVE_LOADING_LABEL }) as HTMLButtonElement)
        .disabled,
    ).toBe(true);
  });

  it("PluginMockPreviewShell 渲染预览主体并响应审查与移除回调", () => {
    const onReview = vi.fn();
    const onRemove = vi.fn();
    render(
      <PluginMockPreviewShell
        plugin={makePlugin({ status: "pending_approval" })}
        onOpenSecurityReview={onReview}
        onRemovePlugin={onRemove}
      >
        <div>模拟内容</div>
      </PluginMockPreviewShell>,
    );
    expect(screen.getByText("模拟内容")).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: INSP_C.REVIEW_AND_ENABLE_LABEL }));
    fireEvent.click(screen.getByRole("button", { name: GATE_C.REMOVE_BUTTON_LABEL }));
    expect(onReview).toHaveBeenCalledWith(PLUGIN_ID);
    expect(onRemove).toHaveBeenCalledWith(PLUGIN_ID);
  });
});
