// 验证 Stage 4 21 个错误码、pluginCommands、RustPluginSummary 六项 v2 字段与四条新增 RPC 边界校验。
import {
  BRIDGE_METHODS,
  isBridgeResponse,
  isPluginCommandName,
  isPluginCommandSpec,
  isPluginFieldSpec,
  isRustPluginSummary,
  isRustToolchainStatus,
  validateMethodResult,
} from "@bridge/index";
import { isUniquePluginCommandArray } from "@bridge/pluginValidators";
import type {
  PluginCommandSpec,
  PluginFieldSpec,
  RustPluginSummary,
  StateSnapshot,
} from "@bridge/types";
import { isWidgetInstance } from "@bridge/validators";
import { describe, expect, it } from "vitest";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";
import { PLUGIN_STAGE4_VALIDATOR_CONSTANTS as C } from "./pluginStage4Constants";

/** 构造携带全部六项 Stage 4 v2 可选字段的合法 RustPluginSummary 测试样本。 */
function makeV2PluginSummary(overrides: Partial<RustPluginSummary> = {}): RustPluginSummary {
  const fieldSpecs: PluginFieldSpec[] = [
    { key: "host", label: "主机", type: "string", required: true },
    { key: "port", label: "端口", type: "integer", min: 1024, max: 65535, defaultValue: 8080 },
    { key: "ratio", label: "阈值比例", type: "number", min: 0, max: 1 },
    { key: "enabled", label: "开启告警", type: "boolean", defaultValue: true },
    { key: "mode", label: "采样模式", type: "enum", options: ["fast", "full"] },
    { key: "logPath", label: "日志路径", type: "path", required: false },
  ];
  const commands: PluginCommandSpec[] = [
    {
      name: C.VALID_CMD_PRIMARY,
      label: "立即刷新",
      description: "强制触发即时采样",
      mutating: false,
      paramsSchema: fieldSpecs.slice(0, 1),
      timeoutMs: C.VALID_TIMEOUT_MS,
    },
    { name: C.VALID_CMD_SECONDARY, label: "设置阈值", mutating: true },
  ];
  return {
    id: C.VALID_PLUGIN_ID,
    name: "GPU Thermal",
    description: "Collects Apple Silicon temperature telemetry.",
    version: "2.0.0",
    buildKind: "rustc_single",
    source: "ai_generated",
    topics: [C.VALID_TOPIC],
    permissions: {
      readSystemMetrics: true,
      readFilesystemPaths: [],
      networkLocalhost: false,
      spawnSubprocess: false,
    },
    intervalMs: 2_000,
    approvalState: "approved",
    enabled: true,
    status: "running",
    sourceHash: C.VALID_HASH,
    sourcePreview: "fn main() {}",
    lastError: null,
    lastSignalAt: C.VALID_TS_MS,
    createdAt: C.VALID_TS_MS,
    updatedAt: C.VALID_TS_MS,
    protocolVersion: 2,
    commands,
    configSchema: fieldSpecs,
    config: { port: 8080, enabled: true },
    snapshotCount: C.VALID_SNAPSHOT_COUNT,
    samplePayloads: { [C.VALID_TOPIC]: { tempC: C.SAMPLE_TEMP_C } },
    ...overrides,
  };
}

/** 返回桌面权威状态快照夹具的深拷贝实例。 */
function cloneFixtureSnapshot(): StateSnapshot {
  return structuredClone(desktopSnapshotFixture as StateSnapshot);
}

describe("Stage 4 plugin contract validators", () => {
  it("accepts all 21 BridgeErrorCode values and rejects undeclared codes", () => {
    expect(C.ALL_BRIDGE_ERROR_CODES).toHaveLength(C.EXPECTED_ERROR_CODE_COUNT);
    expect(Object.values(BRIDGE_METHODS)).toHaveLength(C.EXPECTED_RPC_METHOD_COUNT);
    for (const code of C.ALL_BRIDGE_ERROR_CODES) {
      expect(
        isBridgeResponse({
          kind: "response",
          id: "req-err-19",
          ok: false,
          error: { code, message: "diagnostic" },
        }),
      ).toBe(true);
    }
    expect(
      isBridgeResponse({
        kind: "response",
        id: "req-err-bad",
        ok: false,
        error: { code: C.UNKNOWN_ERROR_CODE, message: "denied" },
      }),
    ).toBe(false);
  });

  it("validates PluginCommandName, unique pluginCommands array, and WidgetInstance capabilities", () => {
    expect(isPluginCommandName(C.VALID_CMD_PRIMARY)).toBe(true);
    expect(isPluginCommandName(C.VALID_CMD_SECONDARY)).toBe(true);
    for (const bad of C.INVALID_COMMANDS) {
      expect(isPluginCommandName(bad)).toBe(false);
    }
    expect(isUniquePluginCommandArray([C.VALID_CMD_PRIMARY, C.VALID_CMD_SECONDARY])).toBe(true);
    expect(isUniquePluginCommandArray([C.VALID_CMD_PRIMARY, C.VALID_CMD_PRIMARY])).toBe(false);
    expect(isUniquePluginCommandArray([C.INVALID_COMMANDS[1]])).toBe(false);

    const snapshot = cloneFixtureSnapshot();
    const baseSandbox = snapshot.archivedWidgets[1];
    expect(baseSandbox).toBeDefined();
    if (!baseSandbox) {
      return;
    }
    const validWidget = {
      ...baseSandbox,
      pluginId: C.VALID_PLUGIN_ID,
      capabilities: {
        ...baseSandbox.capabilities,
        pluginSubscriptions: [C.VALID_TOPIC],
        pluginCommands: [C.VALID_CMD_PRIMARY, C.VALID_CMD_SECONDARY],
      },
    };
    expect(isWidgetInstance(validWidget)).toBe(true);
    expect(
      isWidgetInstance({
        ...validWidget,
        capabilities: {
          ...validWidget.capabilities,
          pluginCommands: [C.VALID_CMD_PRIMARY, C.VALID_CMD_PRIMARY],
        },
      }),
    ).toBe(false);
    expect(
      isWidgetInstance({
        ...validWidget,
        capabilities: {
          ...validWidget.capabilities,
          pluginCommands: [C.INVALID_COMMANDS[1]],
        },
      }),
    ).toBe(false);
  });

  it("validates RustPluginSummary six v2 optional fields and rejects malformed extensions", () => {
    const valid = makeV2PluginSummary();
    expect(isRustPluginSummary(valid)).toBe(true);
    expect(isRustPluginSummary({ ...valid, protocolVersion: 1, samplePayloads: null })).toBe(true);

    const {
      protocolVersion: _pv,
      commands: _cmds,
      configSchema: _cs,
      config: _cfg,
      snapshotCount: _sc,
      samplePayloads: _sp,
      ...legacyV1
    } = valid;
    expect(isRustPluginSummary(legacyV1)).toBe(true);

    expect(
      isPluginFieldSpec({
        key: "bad",
        label: "Bad",
        type: "unknown_type",
      }),
    ).toBe(false);
    expect(
      isPluginCommandSpec({
        name: C.VALID_CMD_PRIMARY,
        label: "Refresh",
        timeoutMs: C.INVALID_TIMEOUT_TOO_SMALL,
      }),
    ).toBe(false);
    expect(
      isPluginCommandSpec({
        name: C.VALID_CMD_PRIMARY,
        label: "Refresh",
        timeoutMs: C.INVALID_TIMEOUT_TOO_LARGE,
      }),
    ).toBe(false);

    for (const invalid of [
      { ...valid, protocolVersion: C.INVALID_PROTOCOL_VERSION },
      { ...valid, snapshotCount: C.OVER_MAX_SNAPSHOT_COUNT },
      { ...valid, snapshotCount: -1 },
      { ...valid, config: ["not-object"] },
      { ...valid, samplePayloads: { [C.VALID_TOPIC]: [1, 2, 3] } },
      { ...valid, commands: [{ name: C.INVALID_COMMANDS[1], label: "Bad" }] },
    ]) {
      expect(isRustPluginSummary(invalid)).toBe(false);
    }
  });

  it("validates all four new Stage 4 plugin RPC results and rejects malformed payloads", () => {
    const plugin = makeV2PluginSummary();
    const snapshot = cloneFixtureSnapshot();

    expect(
      validateMethodResult(BRIDGE_METHODS.PLUGIN_INVOKE_COMMAND, {
        pluginId: C.VALID_PLUGIN_ID,
        command: C.VALID_CMD_PRIMARY,
        data: { refreshed: true },
        durationMs: C.VALID_DURATION_MS,
      }),
    ).not.toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.PLUGIN_INVOKE_COMMAND, {
        pluginId: C.VALID_PLUGIN_ID,
        command: C.INVALID_COMMANDS[1],
        data: {},
        durationMs: C.VALID_DURATION_MS,
      }),
    ).toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.PLUGIN_INVOKE_COMMAND, {
        pluginId: C.VALID_PLUGIN_ID,
        command: C.VALID_CMD_PRIMARY,
        data: [],
        durationMs: -1,
      }),
    ).toBeNull();

    expect(
      validateMethodResult(BRIDGE_METHODS.PLUGIN_UPDATE_CONFIG, { plugin, snapshot }),
    ).not.toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.PLUGIN_UPDATE_CONFIG, { plugin: null, snapshot }),
    ).toBeNull();

    expect(
      validateMethodResult(BRIDGE_METHODS.PLUGIN_GET_LOGS, {
        pluginId: C.VALID_PLUGIN_ID,
        lines: [C.SAMPLE_LOG_LINE],
        truncated: false,
      }),
    ).not.toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.PLUGIN_GET_LOGS, {
        pluginId: C.VALID_PLUGIN_ID,
        lines: [123],
        truncated: false,
      }),
    ).toBeNull();

    expect(
      validateMethodResult(BRIDGE_METHODS.PLUGIN_ROLLBACK, { plugin, snapshot }),
    ).not.toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.PLUGIN_ROLLBACK, { plugin, snapshot: {} }),
    ).toBeNull();
  });

  it("validates P2 executionEngine on RustPluginSummary and wasmTargetAvailable on RustToolchainStatus", () => {
    const baseSummary = makeV2PluginSummary();
    expect(isRustPluginSummary(baseSummary)).toBe(true);
    for (const engine of C.VALID_EXECUTION_ENGINES) {
      expect(isRustPluginSummary({ ...baseSummary, executionEngine: engine })).toBe(true);
    }
    for (const invalidEngine of C.INVALID_EXECUTION_ENGINES) {
      expect(isRustPluginSummary({ ...baseSummary, executionEngine: invalidEngine })).toBe(false);
    }

    const baseToolchain = {
      available: true,
      rustcPath: C.SAMPLE_RUSTC_PATH,
      rustcVersion: C.SAMPLE_RUSTC_VERSION,
      cargoPath: null,
      cargoVersion: null,
      installHint: C.SAMPLE_INSTALL_HINT,
      checkedAt: C.VALID_TS_MS,
      source: "system" as const,
      diagnostic: null,
    };
    expect(isRustToolchainStatus(baseToolchain)).toBe(true);
    expect(isRustToolchainStatus({ ...baseToolchain, wasmTargetAvailable: true })).toBe(true);
    expect(isRustToolchainStatus({ ...baseToolchain, wasmTargetAvailable: false })).toBe(true);
    for (const invalidFlag of C.INVALID_WASM_TARGET_FLAGS) {
      expect(isRustToolchainStatus({ ...baseToolchain, wasmTargetAvailable: invalidFlag })).toBe(
        false,
      );
    }
  });
});
