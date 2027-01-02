// 覆盖 snapshotValidators 的全部原始守卫、动作、热区、主题、网格、组件与信号拒绝分支。
import {
  BRIDGE_CONSTANTS,
  isHexColor,
  isHitRegion,
  isSafeAction,
  isStateSnapshot,
  isThemeState,
} from "@bridge/index";
import {
  isFiniteNumber,
  isGridConfig,
  isGridRect,
  isNonEmptyString,
  isNonNegativeInt,
  isOneOf,
  isPlannerStatusPayload,
  isRecord,
  isSignalTopic,
  isSignalUpdatedPayload,
  isWidgetInstance,
  isWindowModeChangedPayload,
} from "@bridge/snapshotValidators";
import { isBridgeErrorCode } from "@bridge/validators";
import { describe, expect, it } from "vitest";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";

const VALID_SHA256 = "a".repeat(64); // 合法 64 位小写十六进制哈希值
const TEST_TS = 1_760_000_000_000; // 合法非负整数时间戳
const TEST_PLUGIN_ID = "sys-monitor-1"; // 示例插件标识
const TEST_PLUGIN_TOPIC = "plugin.sys-monitor-1.metrics"; // 示例插件主题
const OVERLONG_ID = "a".repeat(BRIDGE_CONSTANTS.MAX_ID_LENGTH + 1); // 超长协议标识符
const OVERLONG_URL = `https://example.com/${"a".repeat(BRIDGE_CONSTANTS.MAX_URL_LENGTH)}`; // 超长链接地址
const OVERLONG_COPY = "c".repeat(BRIDGE_CONSTANTS.MAX_COPY_TEXT_LENGTH + 1); // 超长剪贴板文本

/** 克隆标准桌面快照夹具并按需覆盖指定顶层字段。 */
function makeSnapshot(overrides?: Record<string, unknown>): Record<string, unknown> {
  return { ...structuredClone(desktopSnapshotFixture), ...overrides };
}

/** 构造合法沙箱微组件实例并支持局部字段覆盖。 */
function makeSandboxWidget(overrides?: Record<string, unknown>): Record<string, unknown> {
  return {
    id: "w-sandbox-1",
    title: "倒计时",
    renderMode: "sandbox",
    source: "user_prompt",
    status: "active",
    locked: false,
    sizeHint: "S",
    grid: { x: 0, y: 0, w: 2, h: 2 },
    priorityScore: 0.9,
    userPrompt: null,
    capabilities: {
      subscriptions: ["system.time"],
      pluginSubscriptions: [TEST_PLUGIN_TOPIC],
      pluginCommands: ["refresh"],
      actions: ["copy_text"],
      storage: true,
    },
    state: {},
    version: 1,
    createdAt: TEST_TS,
    updatedAt: TEST_TS,
    lastInteractedAt: TEST_TS,
    pluginId: TEST_PLUGIN_ID,
    sandbox: {
      bundleVersion: 1,
      html: "<div>ok</div>",
      cspProfile: "strict_no_network",
      auditedAt: TEST_TS,
      contentHash: VALID_SHA256,
    },
    ...overrides,
  };
}

describe("snapshotValidators primitive, action, hitRegion, theme and grid guards", () => {
  it("validates primitive helpers and rejects invalid types and bounds", () => {
    expect(isRecord({})).toBe(true);
    expect(isRecord(null)).toBe(false);
    expect(isRecord([])).toBe(false);
    expect(isNonEmptyString("a")).toBe(true);
    expect(isNonEmptyString("")).toBe(false);
    expect(isFiniteNumber(0)).toBe(true);
    expect(isFiniteNumber(Number.NaN)).toBe(false);
    expect(isFiniteNumber(Number.POSITIVE_INFINITY)).toBe(false);
    expect(isNonNegativeInt(0)).toBe(true);
    expect(isNonNegativeInt(-1)).toBe(false);
    expect(isNonNegativeInt(1.5)).toBe(false);
    expect(isOneOf("dark", ["dark", "light"] as const)).toBe(true);
    expect(isOneOf("blue", ["dark", "light"] as const)).toBe(false);
    expect(isSignalTopic("system.time")).toBe(true);
    expect(isSignalTopic("invalid.topic")).toBe(false);
    expect(isHexColor("#409CFF")).toBe(true);
    expect(isHexColor("#409CF")).toBe(false);
    expect(isHexColor(123)).toBe(false);
  });

  it("validates all 6 safe action variants and rejects malformed or forbidden payloads", () => {
    expect(isSafeAction({ type: "open_project_editor", projectPath: "/tmp/p" })).toBe(true);
    expect(
      isSafeAction({ type: "open_project_editor", projectPath: "/tmp/p", editorId: "cursor" }),
    ).toBe(true);
    expect(isSafeAction({ type: "open_project_editor", projectPath: "/tmp/p", editorId: "" })).toBe(
      false,
    );
    expect(isSafeAction({ type: "open_in_iterm2", directoryPath: "/tmp" })).toBe(true);
    expect(isSafeAction({ type: "open_in_iterm2", directoryPath: "" })).toBe(false);
    expect(isSafeAction({ type: "open_in_chrome", url: "https://example.com" })).toBe(true);
    expect(isSafeAction({ type: "open_in_chrome", url: "javascript:alert(1)" })).toBe(false);
    expect(isSafeAction({ type: "open_in_chrome", url: OVERLONG_URL })).toBe(false);
    expect(isSafeAction({ type: "reveal_in_finder", filePath: "/tmp/a.txt" })).toBe(true);
    expect(isSafeAction({ type: "quick_look_file", filePath: "/tmp/a.txt" })).toBe(true);
    expect(isSafeAction({ type: "quick_look_file", filePath: "" })).toBe(false);
    expect(isSafeAction({ type: "copy_text", text: "hello" })).toBe(true);
    expect(isSafeAction({ type: "copy_text", text: "" })).toBe(false);
    expect(isSafeAction({ type: "copy_text", text: OVERLONG_COPY })).toBe(false);
    expect(isSafeAction({ type: "exec_shell", cmd: "rm -rf /" })).toBe(false);
    expect(isSafeAction(null)).toBe(false);
  });

  it("validates HitRegion, ThemeState, GridConfig and GridRect boundary violations", () => {
    expect(
      isHitRegion({
        id: "hit-1",
        x: 0,
        y: 10,
        width: 100,
        height: 50,
        cornerRadius: 24,
        glassStyle: "regular",
        tintColor: "#112233",
        isHovered: true,
      }),
    ).toBe(true);
    expect(isHitRegion(null)).toBe(false);
    expect(isHitRegion({ x: 0, y: 0, width: -1, height: 10 })).toBe(false);
    expect(isHitRegion({ x: 0, y: 0, width: 10, height: 10, id: "" })).toBe(false);
    expect(isHitRegion({ x: 0, y: 0, width: 10, height: 10, id: OVERLONG_ID })).toBe(false);
    expect(isHitRegion({ x: 0, y: 0, width: 10, height: 10, cornerRadius: 10_000 })).toBe(false);
    expect(isHitRegion({ x: 0, y: 0, width: 10, height: 10, glassStyle: "opaque" })).toBe(false);
    expect(isHitRegion({ x: 0, y: 0, width: 10, height: 10, tintColor: "red" })).toBe(false);
    expect(isHitRegion({ x: 0, y: 0, width: 10, height: 10, isHovered: "yes" })).toBe(false);

    const validTheme = desktopSnapshotFixture.theme;
    expect(isThemeState(validTheme)).toBe(true);
    expect(isThemeState(null)).toBe(false);
    expect(isThemeState({ ...validTheme, wallpaperLuminance: 1.5 })).toBe(false);
    expect(isThemeState({ ...validTheme, wallpaperLuminance: -0.1 })).toBe(false);
    expect(isThemeState({ ...validTheme, reducedMotion: "false" })).toBe(false);

    expect(isGridConfig(desktopSnapshotFixture.grid)).toBe(true);
    expect(isGridConfig(null)).toBe(false);
    expect(isGridConfig({ ...desktopSnapshotFixture.grid, maxCoverageRatio: 0 })).toBe(false);
    expect(isGridConfig({ ...desktopSnapshotFixture.grid, maxCoverageRatio: 1.1 })).toBe(false);
    expect(isGridRect({ x: 0, y: 0, w: 1, h: 1 })).toBe(true);
    expect(isGridRect({ x: 0, y: 0, w: 0, h: 1 })).toBe(false);
    expect(isGridRect(null)).toBe(false);
  });
});

describe("snapshotValidators widget, signals, plannerStatus and snapshot guards", () => {
  it("validates schema and sandbox WidgetInstance and rejects malformed fields", () => {
    expect(isWidgetInstance(makeSandboxWidget())).toBe(true);
    expect(isWidgetInstance(null)).toBe(false);
    expect(isWidgetInstance(makeSandboxWidget({ pluginId: "INVALID!" }))).toBe(false);
    expect(
      isWidgetInstance(
        makeSandboxWidget({
          capabilities: {
            subscriptions: [],
            pluginSubscriptions: ["bad-topic"],
            actions: [],
            storage: false,
          },
        }),
      ),
    ).toBe(false);
    expect(
      isWidgetInstance(
        makeSandboxWidget({
          capabilities: {
            subscriptions: [],
            pluginCommands: ["BAD CMD"],
            actions: [],
            storage: false,
          },
        }),
      ),
    ).toBe(false);
    expect(isWidgetInstance(makeSandboxWidget({ appearance: { preset: "bad_preset" } }))).toBe(
      false,
    );
    expect(isWidgetInstance(makeSandboxWidget({ renderMode: "unknown" }))).toBe(false);
    expect(
      isWidgetInstance(makeSandboxWidget({ sandbox: { bundleVersion: 2, html: "<div/>" } })),
    ).toBe(false);
    expect(
      isWidgetInstance({ ...makeSandboxWidget(), renderMode: "schema", spec: { template: "" } }),
    ).toBe(false);
  });

  it("validates signals, windowMode, plannerStatus and full StateSnapshot rejection paths", () => {
    const snap = makeSnapshot();
    expect(isStateSnapshot(snap)).toBe(true);
    expect(isStateSnapshot(null)).toBe(false);
    expect(isStateSnapshot(makeSnapshot({ signals: null }))).toBe(false);
    expect(isStateSnapshot(makeSnapshot({ widgets: [null] }))).toBe(false);
    expect(isStateSnapshot(makeSnapshot({ generatedAt: -5 }))).toBe(false);

    expect(isWindowModeChangedPayload({ mode: "hud" })).toBe(true);
    expect(isWindowModeChangedPayload({ mode: "overlay" })).toBe(false);

    expect(
      isSignalUpdatedPayload({
        signal: "projects.recent",
        data: desktopSnapshotFixture.signals["projects.recent"],
      }),
    ).toBe(true);
    expect(isSignalUpdatedPayload({ signal: "projects.recent", data: null })).toBe(false);
    expect(
      isSignalUpdatedPayload({
        signal: "context.brief",
        data: { summary: "ok", workstreams: [], generatedAt: TEST_TS },
      }),
    ).toBe(true);
    expect(
      isSignalUpdatedPayload({
        signal: "context.brief",
        data: { summary: 123, workstreams: [], generatedAt: TEST_TS },
      }),
    ).toBe(false);
    expect(
      isSignalUpdatedPayload({
        signal: "system.time",
        data: { now: TEST_TS, timezone: "", isoDate: "2026-01-01" },
      }),
    ).toBe(false);
    expect(isSignalUpdatedPayload({ signal: "unknown", data: {} })).toBe(false);

    expect(isPlannerStatusPayload(desktopSnapshotFixture.plannerStatus, isBridgeErrorCode)).toBe(
      true,
    );
    expect(isPlannerStatusPayload(null, isBridgeErrorCode)).toBe(false);
    expect(
      isPlannerStatusPayload(
        { ...desktopSnapshotFixture.plannerStatus, errorCode: "BAD_CODE" },
        isBridgeErrorCode,
      ),
    ).toBe(false);
    expect(
      isPlannerStatusPayload(
        { ...desktopSnapshotFixture.plannerStatus, message: 123 },
        isBridgeErrorCode,
      ),
    ).toBe(false);
  });
});
