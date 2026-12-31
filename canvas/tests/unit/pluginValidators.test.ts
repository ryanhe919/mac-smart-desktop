// 验证 Rust 插件校验器、两条插件事件、五条插件 RPC 结果与旧组件向后兼容边界。
import {
  BRIDGE_EVENT_TOPICS,
  BRIDGE_METHODS,
  isPluginId,
  isPluginPermissions,
  isPluginSignalData,
  isPluginSignalTopic,
  isPluginSignalsMap,
  isPluginStateChangedPayload,
  isRustPluginSummary,
  isRustToolchainStatus,
  parseBridgeEvent,
  validateMethodResult,
} from "@bridge/index";
import type {
  PluginSignalData,
  RustPluginSummary,
  RustToolchainStatus,
  StateSnapshot,
} from "@bridge/types";
import { isWidgetInstance } from "@bridge/validators";
import { describe, expect, it } from "vitest";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";
import { PLUGIN_VALIDATOR_TEST_CONSTANTS as C } from "./pluginConstants";

/** 构造一份合法的本机 Rust 工具链探测状态测试对象。 */
function makeValidToolchain(overrides: Partial<RustToolchainStatus> = {}): RustToolchainStatus {
  return {
    available: true,
    rustcPath: C.RUSTC_PATH,
    rustcVersion: C.RUSTC_VERSION,
    cargoPath: C.CARGO_PATH,
    cargoVersion: C.CARGO_VERSION,
    installHint: C.INSTALL_HINT,
    checkedAt: C.VALID_TS_MS,
    ...overrides,
  };
}

/** 构造一份合法的 RustPluginSummary 摘要测试对象。 */
function makeValidPlugin(overrides: Partial<RustPluginSummary> = {}): RustPluginSummary {
  return {
    id: C.VALID_PLUGIN_ID,
    name: C.PLUGIN_NAME,
    description: C.PLUGIN_DESC,
    version: C.PLUGIN_VERSION,
    buildKind: "rustc_single",
    source: "ai_generated",
    topics: [C.VALID_TOPIC, C.SECOND_VALID_TOPIC],
    permissions: {
      readSystemMetrics: true,
      readFilesystemPaths: [],
      networkLocalhost: false,
      spawnSubprocess: false,
    },
    intervalMs: C.VALID_INTERVAL_MS,
    approvalState: "pending",
    enabled: false,
    status: "pending_approval",
    sourceHash: C.VALID_HASH,
    sourcePreview: C.SOURCE_PREVIEW,
    lastError: null,
    lastSignalAt: null,
    createdAt: C.VALID_TS_MS,
    updatedAt: C.VALID_TS_MS,
    ...overrides,
  };
}

/** 返回共享快照夹具的深拷贝实例。 */
function cloneSnapshot(): StateSnapshot {
  return structuredClone(desktopSnapshotFixture as StateSnapshot);
}

describe("pluginValidators trust-boundary checks", () => {
  it("validates PluginId, PluginSignalTopic, PluginPermissions, and RustToolchainStatus", () => {
    expect(isPluginId(C.VALID_PLUGIN_ID)).toBe(true);
    for (const badId of C.INVALID_PLUGIN_IDS) {
      expect(isPluginId(badId)).toBe(false);
    }

    expect(isPluginSignalTopic(C.VALID_TOPIC)).toBe(true);
    expect(isPluginSignalTopic(C.SECOND_VALID_TOPIC)).toBe(true);
    for (const badTopic of C.INVALID_TOPICS) {
      expect(isPluginSignalTopic(badTopic)).toBe(false);
    }

    const validPerms = makeValidPlugin().permissions;
    expect(isPluginPermissions(validPerms)).toBe(true);
    const overlongPaths = Array.from({ length: C.TOO_MANY_FS_PATHS }, (_, idx) => `/tmp/p${idx}`);
    expect(isPluginPermissions({ ...validPerms, readFilesystemPaths: overlongPaths })).toBe(false);
    expect(
      isPluginPermissions({ ...validPerms, readFilesystemPaths: ["/tmp/dup", "/tmp/dup"] }),
    ).toBe(false);
    expect(isPluginPermissions({ ...validPerms, networkLocalhost: "yes" })).toBe(false);

    expect(isRustToolchainStatus(makeValidToolchain())).toBe(true);
    expect(
      isRustToolchainStatus(
        makeValidToolchain({
          available: false,
          rustcPath: null,
          rustcVersion: null,
          cargoPath: null,
          cargoVersion: null,
        }),
      ),
    ).toBe(true);
    expect(isRustToolchainStatus({ ...makeValidToolchain(), installHint: "" })).toBe(false);
    expect(isRustToolchainStatus({ ...makeValidToolchain(), checkedAt: -1 })).toBe(false);
  });

  it("validates RustToolchainStatus optional source and diagnostic boundaries and backward compatibility", () => {
    const legacyOmitted = makeValidToolchain();
    expect("source" in legacyOmitted && "diagnostic" in legacyOmitted).toBe(false);
    expect(isRustToolchainStatus(legacyOmitted)).toBe(true);

    for (const source of C.VALID_TOOLCHAIN_SOURCES) {
      expect(isRustToolchainStatus(makeValidToolchain({ source }))).toBe(true);
    }
    for (const invalidSource of C.INVALID_TOOLCHAIN_SOURCES) {
      expect(isRustToolchainStatus({ ...makeValidToolchain(), source: invalidSource })).toBe(false);
    }

    const validDiagnostics = [
      null,
      "",
      C.VALID_TOOLCHAIN_DIAGNOSTIC,
      "d".repeat(C.MAX_TOOLCHAIN_DIAGNOSTIC_LENGTH),
    ];
    for (const diagnostic of validDiagnostics) {
      expect(isRustToolchainStatus(makeValidToolchain({ diagnostic }))).toBe(true);
    }
    const invalidDiagnostics = [
      "d".repeat(C.OVERLONG_TOOLCHAIN_DIAGNOSTIC_LENGTH),
      ...C.INVALID_TOOLCHAIN_DIAGNOSTICS,
    ];
    for (const diagnostic of invalidDiagnostics) {
      expect(isRustToolchainStatus({ ...makeValidToolchain(), diagnostic })).toBe(false);
    }

    const unavailable = makeValidToolchain({
      available: false,
      rustcPath: null,
      rustcVersion: null,
      cargoPath: null,
      cargoVersion: null,
      source: "none",
      diagnostic: C.VALID_TOOLCHAIN_DIAGNOSTIC,
    });
    expect(
      parseBridgeEvent({
        kind: "event",
        topic: BRIDGE_EVENT_TOPICS.PLUGIN_STATE_CHANGED,
        payload: { plugins: [makeValidPlugin()], rustToolchain: unavailable },
        ts: C.VALID_TS_MS,
      }),
    ).not.toBeNull();
  });

  it("validates RustPluginSummary, PluginSignalData, and PluginSignalsMap boundaries", () => {
    const plugin = makeValidPlugin();
    expect(isRustPluginSummary(plugin)).toBe(true);
    for (const badPlugin of [
      { ...plugin, id: C.INVALID_PLUGIN_IDS[3] },
      { ...plugin, topics: [] },
      { ...plugin, topics: [C.VALID_TOPIC, C.VALID_TOPIC] },
      { ...plugin, intervalMs: C.TOO_SMALL_INTERVAL_MS },
      { ...plugin, intervalMs: C.TOO_LARGE_INTERVAL_MS },
      { ...plugin, sourceHash: C.INVALID_HASH_UPPER },
      { ...plugin, lastError: "e".repeat(C.OVERLONG_ERROR_LENGTH) },
      { ...plugin, status: "unknown_state" },
    ]) {
      expect(isRustPluginSummary(badPlugin)).toBe(false);
    }

    const signalFrame: PluginSignalData = {
      topic: C.VALID_TOPIC,
      data: { tempC: C.TEMP_C_VALUE },
      ts: C.VALID_TS_MS,
    };
    expect(isPluginSignalData(signalFrame)).toBe(true);
    expect(isPluginSignalData({ ...signalFrame, data: [1, 2] })).toBe(false);
    expect(isPluginSignalData({ ...signalFrame, topic: C.INVALID_TOPICS[0] })).toBe(false);
    expect(isPluginSignalData({ ...signalFrame, ts: -10 })).toBe(false);

    expect(isPluginSignalsMap({ [C.VALID_TOPIC]: signalFrame })).toBe(true);
    expect(isPluginSignalsMap({ [C.INVALID_TOPICS[0]]: signalFrame })).toBe(false);
  });

  it("parses plugin.signalUpdated and plugin.stateChanged events and rejects invalid payloads", () => {
    const signalPayload: PluginSignalData = {
      topic: C.VALID_TOPIC,
      data: { tempC: C.TEMP_C_VALUE },
      ts: C.VALID_TS_MS,
    };
    const statePayload = {
      plugins: [makeValidPlugin()],
      rustToolchain: makeValidToolchain(),
    };
    expect(isPluginStateChangedPayload(statePayload)).toBe(true);

    const parsedSignal = parseBridgeEvent({
      kind: "event",
      topic: BRIDGE_EVENT_TOPICS.PLUGIN_SIGNAL_UPDATED,
      payload: signalPayload,
      ts: C.VALID_TS_MS,
    });
    expect(parsedSignal).not.toBeNull();

    const parsedState = parseBridgeEvent({
      kind: "event",
      topic: BRIDGE_EVENT_TOPICS.PLUGIN_STATE_CHANGED,
      payload: statePayload,
      ts: C.VALID_TS_MS,
    });
    expect(parsedState).not.toBeNull();

    expect(
      parseBridgeEvent({
        kind: "event",
        topic: BRIDGE_EVENT_TOPICS.PLUGIN_SIGNAL_UPDATED,
        payload: { ...signalPayload, data: "not-an-object" },
        ts: C.VALID_TS_MS,
      }),
    ).toBeNull();
    expect(
      parseBridgeEvent({
        kind: "event",
        topic: BRIDGE_EVENT_TOPICS.PLUGIN_STATE_CHANGED,
        payload: { plugins: [{ bad: true }], rustToolchain: makeValidToolchain() },
        ts: C.VALID_TS_MS,
      }),
    ).toBeNull();
  });

  it("validates all 5 plugin RPC results and preserves backward compatibility for legacy widgets", () => {
    const plugin = makeValidPlugin();
    const toolchain = makeValidToolchain();
    const snapshot = cloneSnapshot();

    expect(
      validateMethodResult(BRIDGE_METHODS.PLUGIN_LIST, {
        plugins: [plugin],
        rustToolchain: toolchain,
      }),
    ).not.toBeNull();
    expect(validateMethodResult(BRIDGE_METHODS.PLUGIN_LIST, { plugins: [] })).toBeNull();

    expect(
      validateMethodResult(BRIDGE_METHODS.PLUGIN_APPROVE, { plugin, snapshot }),
    ).not.toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.PLUGIN_APPROVE, { plugin, snapshot: {} }),
    ).toBeNull();

    expect(
      validateMethodResult(BRIDGE_METHODS.PLUGIN_SET_ENABLED, {
        plugin: makeValidPlugin({ enabled: true, status: "running", approvalState: "approved" }),
        snapshot,
      }),
    ).not.toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.PLUGIN_SET_ENABLED, { plugin: null, snapshot }),
    ).toBeNull();

    expect(validateMethodResult(BRIDGE_METHODS.PLUGIN_REMOVE, { snapshot })).not.toBeNull();
    expect(validateMethodResult(BRIDGE_METHODS.PLUGIN_REMOVE, { snapshot: null })).toBeNull();

    expect(
      validateMethodResult(BRIDGE_METHODS.PLUGIN_SCAN_LOCAL, {
        plugins: [plugin],
        rustToolchain: toolchain,
        snapshot,
      }),
    ).not.toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.PLUGIN_SCAN_LOCAL, {
        plugins: [plugin],
        rustToolchain: null,
        snapshot,
      }),
    ).toBeNull();

    const archivedTemplate = snapshot.archivedWidgets[1];
    expect(archivedTemplate).toBeDefined();
    if (!archivedTemplate) {
      return;
    }
    const { pluginId: _omittedPluginId, ...legacyBase } = structuredClone(archivedTemplate);
    const { pluginSubscriptions: _omittedPluginSubs, ...legacyCaps } = legacyBase.capabilities;
    const legacyWidget = { ...legacyBase, capabilities: legacyCaps };
    expect(isWidgetInstance(legacyWidget)).toBe(true);

    const boundWidget = {
      ...legacyWidget,
      pluginId: C.VALID_PLUGIN_ID,
      capabilities: { ...legacyCaps, pluginSubscriptions: [C.VALID_TOPIC] },
    };
    expect(isWidgetInstance(boundWidget)).toBe(true);
    expect(isWidgetInstance({ ...boundWidget, pluginId: C.INVALID_PLUGIN_IDS[3] })).toBe(false);
    expect(
      isWidgetInstance({
        ...boundWidget,
        capabilities: { ...legacyCaps, pluginSubscriptions: [C.VALID_TOPIC, C.VALID_TOPIC] },
      }),
    ).toBe(false);
  });
});
