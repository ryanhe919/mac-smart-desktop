// 验证 deriveContextualSuggestions 纯函数在多类实时信号、组件空缺与 Rust 工具链组合下稳定产出 4 枚不重复建议。
import { deriveContextualSuggestions } from "@features/prompt-bar/contextualSuggestions";
import { describe, expect, it } from "vitest";
import {
  CONTEXTUAL_SUGGESTIONS_TEST_CONSTANTS as C,
  cloneBaseSnapshot,
  makeCustomSandboxWidget,
  makeHardwarePluginSummary,
} from "./creativeConstants";

/** 断言推导结果包含恰好 4 枚建议且全部 id、label 与 prompt 互不重复。 */
function expectFourUniqueSuggestions(
  items: ReturnType<typeof deriveContextualSuggestions>,
  expectedLabels: readonly string[],
): void {
  expect(items).toHaveLength(C.EXPECTED_CHIP_COUNT);
  expect(items.map((item) => item.label)).toEqual([...expectedLabels]);
  expect(new Set(items.map((item) => item.id)).size).toBe(C.EXPECTED_CHIP_COUNT);
  expect(new Set(items.map((item) => item.label)).size).toBe(C.EXPECTED_CHIP_COUNT);
  expect(new Set(items.map((item) => item.prompt)).size).toBe(C.EXPECTED_CHIP_COUNT);
}

describe("deriveContextualSuggestions", () => {
  it("derives workbench, Git sprint, pomodoro, and beautify layout for default fixture, and Rust hardware when toolchain is ready", () => {
    const snapshot = cloneBaseSnapshot();
    expectFourUniqueSuggestions(deriveContextualSuggestions(snapshot), C.FIXTURE_EXPECTED_LABELS);

    snapshot.rustToolchain = {
      ...snapshot.rustToolchain,
      available: true,
      rustcPath: "/usr/local/bin/rustc",
      rustcVersion: "rustc 1.84.0",
    };
    expectFourUniqueSuggestions(
      deriveContextualSuggestions(snapshot),
      C.RUST_READY_EXPECTED_LABELS,
    );
  });

  it("falls through to service health and pomodoro when projects are clean and Rust toolchain is absent", () => {
    const snapshot = cloneBaseSnapshot();
    snapshot.signals["projects.recent"].items = snapshot.signals["projects.recent"].items.map(
      (project) => ({ ...project, dirtyCount: 0, aheadCount: 0 }),
    );
    snapshot.rustToolchain = {
      ...snapshot.rustToolchain,
      available: false,
      rustcPath: null,
      rustcVersion: null,
    };

    const items = deriveContextualSuggestions(snapshot);
    expectFourUniqueSuggestions(items, C.CLEAN_GIT_NO_RUST_LABELS);
  });

  it("skips existing custom sandbox gaps and running hardware plugins to recommend Chrome shelf and dev toolbox", () => {
    const snapshot = cloneBaseSnapshot();
    snapshot.widgets.push(
      makeCustomSandboxWidget("w-sb-git", "Git 冲刺看板"),
      makeCustomSandboxWidget("w-sb-svc", "服务健康看板"),
      makeCustomSandboxWidget("w-sb-pomo", "番茄钟专注计时"),
    );
    snapshot.plugins = [makeHardwarePluginSummary("running")];

    const items = deriveContextualSuggestions(snapshot);
    expectFourUniqueSuggestions(items, C.CHROME_AND_TOOLBOX_LABELS);
  });

  it("still offers Rust hardware monitor when toolchain is available and hardware plugin is stopped or pending approval", () => {
    const snapshot = cloneBaseSnapshot();
    snapshot.rustToolchain = {
      ...snapshot.rustToolchain,
      available: true,
      rustcPath: "/usr/local/bin/rustc",
      rustcVersion: "rustc 1.84.0",
    };
    snapshot.plugins = [makeHardwarePluginSummary("pending_approval")];
    const pendingItems = deriveContextualSuggestions(snapshot);
    expectFourUniqueSuggestions(pendingItems, C.RUST_READY_EXPECTED_LABELS);

    snapshot.plugins = [makeHardwarePluginSummary("stopped")];
    const stoppedItems = deriveContextualSuggestions(snapshot);
    expectFourUniqueSuggestions(stoppedItems, C.RUST_READY_EXPECTED_LABELS);
  });

  it("avoids duplicate pomodoro suggestions and produces 4 unique fallback items on an empty desktop", () => {
    const snapshot = cloneBaseSnapshot();
    snapshot.widgets = [];
    snapshot.signals["projects.recent"].items = [];
    snapshot.signals["ports.listening"].items = [];
    snapshot.signals["chrome.recent"].items = [];
    snapshot.rustToolchain = {
      ...snapshot.rustToolchain,
      available: false,
      rustcPath: null,
      rustcVersion: null,
    };

    const items = deriveContextualSuggestions(snapshot);
    expectFourUniqueSuggestions(items, C.EMPTY_DESKTOP_LABELS);
  });
});
