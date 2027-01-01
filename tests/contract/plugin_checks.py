# 校验 ADR-0007 Rust 插件跨文件引用闭合性、正例封包与安全负例拦截能力。

from __future__ import annotations

import copy
from pathlib import Path
from typing import Any

import constants
from plugin_stage4_checks import (
    build_stage4_plugin_negative_cases,
    check_stage4_plugin_contract_refs,
    validate_stage4_plugin_positive_cases,
)
from schema_validator import SchemaRegistry, validate_instance


# 构造校验正例与负例复用的最小合法 RustToolchainStatus 载荷。
def build_sample_toolchain() -> dict[str, Any]:
    return {
        "available": True,
        "rustcPath": "/Users/dev/.cargo/bin/rustc",
        "rustcVersion": "rustc 1.84.0",
        "cargoPath": "/Users/dev/.cargo/bin/cargo",
        "cargoVersion": "cargo 1.84.0",
        "installHint": constants.PLUGIN_SAMPLE_INSTALL_HINT,
        "checkedAt": constants.PLUGIN_SAMPLE_TS_MS,
    }


# 构造校验正例与负例复用的最小合法 RustPluginSummary 载荷。
def build_sample_plugin_summary() -> dict[str, Any]:
    return {
        "id": constants.PLUGIN_SAMPLE_ID,
        "name": "GPU Thermal Monitor",
        "description": "Collects Apple Silicon temperature and power metrics.",
        "version": "1.0.0",
        "buildKind": "rustc_single",
        "source": "ai_generated",
        "topics": [constants.PLUGIN_SAMPLE_TOPIC],
        "permissions": {
            "readSystemMetrics": True,
            "readFilesystemPaths": [],
            "networkLocalhost": False,
            "spawnSubprocess": False,
        },
        "intervalMs": constants.PLUGIN_SAMPLE_INTERVAL_MS,
        "approvalState": "pending",
        "enabled": False,
        "status": "pending_approval",
        "sourceHash": constants.PLUGIN_SAMPLE_SHA256,
        "sourcePreview": "fn main() {}",
        "lastError": None,
        "lastSignalAt": None,
        "createdAt": constants.PLUGIN_SAMPLE_TS_MS,
        "updatedAt": constants.PLUGIN_SAMPLE_TS_MS,
    }


# 构造全部 5 个 plugin.* RPC 正例请求封包清单。
def build_plugin_rpc_positive_requests() -> list[tuple[str, dict[str, Any]]]:
    return [
        ("plugin.list", {"kind": "request", "id": "req-pl-1", "method": "plugin.list", "params": {}}),
        (
            "plugin.approve",
            {
                "kind": "request",
                "id": "req-pl-2",
                "method": "plugin.approve",
                "params": {"pluginId": constants.PLUGIN_SAMPLE_ID},
            },
        ),
        (
            "plugin.setEnabled",
            {
                "kind": "request",
                "id": "req-pl-3",
                "method": "plugin.setEnabled",
                "params": {"pluginId": constants.PLUGIN_SAMPLE_ID, "enabled": True},
            },
        ),
        (
            "plugin.remove",
            {
                "kind": "request",
                "id": "req-pl-4",
                "method": "plugin.remove",
                "params": {"pluginId": constants.PLUGIN_SAMPLE_ID},
            },
        ),
        ("plugin.scanLocal", {"kind": "request", "id": "req-pl-5", "method": "plugin.scanLocal", "params": {}}),
    ]


# 校验 5 个 plugin.* RPC、2 个 plugin.* 事件、插件错误码与绑定组件正例通过 Schema。
def validate_plugin_positive_cases(
    registry: SchemaRegistry,
    repo_root: Path,
    fixture: dict[str, Any],
) -> list[str]:
    errors: list[str] = []
    methods_path = repo_root / constants.METHODS_SCHEMA
    events_path = repo_root / constants.EVENTS_SCHEMA
    envelope_path = repo_root / constants.BRIDGE_ENVELOPE_SCHEMA
    widget_path = repo_root / constants.WIDGET_SPEC_SCHEMA
    methods_doc = registry.load(methods_path)
    events_doc = registry.load(events_path)
    envelope_defs = registry.load(envelope_path)[constants.DEFS_KEY]
    widget_schema = registry.load(widget_path)[constants.DEFS_KEY][constants.DEF_WIDGET_INSTANCE]

    for label, req in build_plugin_rpc_positive_requests():
        errors.extend(validate_instance(registry, methods_doc, methods_path, req, label))

    signal_event = {
        "kind": "event",
        "topic": "plugin.signalUpdated",
        "payload": {"topic": constants.PLUGIN_SAMPLE_TOPIC, "data": {"tempC": 52.4}, "ts": constants.PLUGIN_SAMPLE_TS_MS},
        "ts": constants.PLUGIN_SAMPLE_TS_MS,
    }
    state_event = {
        "kind": "event",
        "topic": "plugin.stateChanged",
        "payload": {"plugins": [build_sample_plugin_summary()], "rustToolchain": build_sample_toolchain()},
        "ts": constants.PLUGIN_SAMPLE_TS_MS,
    }
    errors.extend(validate_instance(registry, events_doc, events_path, signal_event, "plugin.signalUpdated"))
    errors.extend(validate_instance(registry, events_doc, events_path, state_event, "plugin.stateChanged"))

    toolchain_schema = events_doc[constants.DEFS_KEY][constants.DEF_RUST_TOOLCHAIN_STATUS]
    for source in constants.RUST_TOOLCHAIN_VALID_SOURCES:
        tc_sample = build_sample_toolchain()
        tc_sample["source"] = source
        tc_sample["diagnostic"] = None if source != "none" else constants.RUST_TOOLCHAIN_SAMPLE_DIAGNOSTIC
        errors.extend(validate_instance(registry, toolchain_schema, events_path, tc_sample, f"RustToolchainStatus.{source}"))

    for code in constants.PLUGIN_NEW_ERROR_CODES:
        err_resp = {"kind": "response", "id": "req-err", "ok": False, "error": {"code": code, "message": "diagnostic"}}
        errors.extend(
            validate_instance(registry, envelope_defs[constants.DEF_BRIDGE_ERROR_RESPONSE], envelope_path, err_resp, code)
        )

    bound_widget = copy.deepcopy(fixture["archivedWidgets"][1])
    bound_widget["pluginId"] = constants.PLUGIN_SAMPLE_ID
    bound_widget["capabilities"]["pluginSubscriptions"] = [constants.PLUGIN_SAMPLE_TOPIC]
    errors.extend(validate_instance(registry, widget_schema, widget_path, bound_widget, "BoundPluginSandboxWidget"))
    errors.extend(validate_stage4_plugin_positive_cases(registry, repo_root, fixture, build_sample_plugin_summary()))
    return errors


# 构造 Rust 插件契约的安全负例校验清单（非法 ID、主题、额外权限字段与错误码）。
def build_plugin_negative_cases(
    registry: SchemaRegistry,
    repo_root: Path,
    fixture: dict[str, Any],
) -> list[tuple[str, dict[str, Any], Path, Any]]:
    caps_path = repo_root / constants.CAPABILITIES_SCHEMA
    events_path = repo_root / constants.EVENTS_SCHEMA
    envelope_path = repo_root / constants.BRIDGE_ENVELOPE_SCHEMA
    widget_path = repo_root / constants.WIDGET_SPEC_SCHEMA
    caps_defs = registry.load(caps_path)[constants.DEFS_KEY]
    events_defs = registry.load(events_path)[constants.DEFS_KEY]
    envelope_defs = registry.load(envelope_path)[constants.DEFS_KEY]
    widget_schema = registry.load(widget_path)[constants.DEFS_KEY][constants.DEF_WIDGET_INSTANCE]

    bad_widget = copy.deepcopy(fixture["archivedWidgets"][1])
    bad_widget["pluginId"] = constants.NEGATIVE_PLUGIN_ID_UPPERCASE
    return [
        ("PluginId 包含大写字母", caps_defs[constants.DEF_PLUGIN_ID], caps_path, constants.NEGATIVE_PLUGIN_ID_UPPERCASE),
        ("PluginId 包含路径穿越", caps_defs[constants.DEF_PLUGIN_ID], caps_path, constants.NEGATIVE_PLUGIN_ID_TRAVERSAL),
        (
            "PluginSignalTopic 使用非法前缀",
            caps_defs[constants.DEF_PLUGIN_SIGNAL_TOPIC],
            caps_path,
            constants.NEGATIVE_PLUGIN_TOPIC_BAD_PREFIX,
        ),
        (
            "PluginSignalTopic 包含大写字母",
            caps_defs[constants.DEF_PLUGIN_SIGNAL_TOPIC],
            caps_path,
            constants.NEGATIVE_PLUGIN_TOPIC_UPPERCASE,
        ),
        (
            "PluginPermissions 携带未声明额外字段",
            caps_defs[constants.DEF_PLUGIN_PERMISSIONS],
            caps_path,
            {
                "readSystemMetrics": True,
                "readFilesystemPaths": [],
                "networkLocalhost": False,
                "spawnSubprocess": False,
                constants.NEGATIVE_EXTRA_FIELD_KEY: True,
            },
        ),
        (
            "BridgeErrorCode 注入未声明错误码",
            envelope_defs[constants.DEF_BRIDGE_ERROR_CODE],
            envelope_path,
            constants.NEGATIVE_BRIDGE_ERROR_CODE,
        ),
        (
            "PluginSignalData 携带非对象 data 载荷",
            events_defs[constants.DEF_PLUGIN_SIGNAL_DATA],
            events_path,
            {"topic": constants.PLUGIN_SAMPLE_TOPIC, "data": [1, 2, 3], "ts": constants.PLUGIN_SAMPLE_TS_MS},
        ),
        ("WidgetInstance 绑定非法大写 pluginId", widget_schema, widget_path, bad_widget),
        (
            "RustToolchainStatus 携带非法 source 枚举",
            events_defs[constants.DEF_RUST_TOOLCHAIN_STATUS],
            events_path,
            {**build_sample_toolchain(), "source": constants.NEGATIVE_TOOLCHAIN_SOURCE},
        ),
        (
            "RustToolchainStatus 携带 null source",
            events_defs[constants.DEF_RUST_TOOLCHAIN_STATUS],
            events_path,
            {**build_sample_toolchain(), "source": None},
        ),
        (
            "RustToolchainStatus 携带超长 diagnostic",
            events_defs[constants.DEF_RUST_TOOLCHAIN_STATUS],
            events_path,
            {**build_sample_toolchain(), "diagnostic": constants.NEGATIVE_TOOLCHAIN_DIAGNOSTIC_OVERLONG},
        ),
        *build_stage4_plugin_negative_cases(registry, repo_root, fixture, build_sample_plugin_summary()),
    ]


# 校验 5 个 plugin.* RPC、2 个 plugin.* 事件与 BridgeErrorCode 的跨文件 $ref 引用闭合性。
def check_plugin_contract_refs(
    envelope_defs: dict[str, Any],
    methods_defs: dict[str, Any],
    events_defs: dict[str, Any],
) -> list[str]:
    errors: list[str] = []
    declared_codes = set(envelope_defs[constants.DEF_BRIDGE_ERROR_CODE]["enum"])
    if declared_codes != constants.EXPECTED_BRIDGE_ERROR_CODES:
        errors.append(f"BridgeErrorCode 集合与预期 21 项不一致: {declared_codes ^ constants.EXPECTED_BRIDGE_ERROR_CODES}")
    checks = [
        (methods_defs[constants.DEF_PLUGIN_APPROVE_PARAMS]["properties"]["pluginId"].get(constants.REF_KEY), constants.EXPECTED_PLUGIN_ID_REF, "PluginApproveParams.pluginId"),
        (methods_defs[constants.DEF_PLUGIN_SET_ENABLED_PARAMS]["properties"]["pluginId"].get(constants.REF_KEY), constants.EXPECTED_PLUGIN_ID_REF, "PluginSetEnabledParams.pluginId"),
        (methods_defs[constants.DEF_PLUGIN_REMOVE_PARAMS]["properties"]["pluginId"].get(constants.REF_KEY), constants.EXPECTED_PLUGIN_ID_REF, "PluginRemoveParams.pluginId"),
        (methods_defs[constants.DEF_PLUGIN_LIST_RESULT]["properties"]["plugins"]["items"].get(constants.REF_KEY), constants.EXPECTED_PLUGIN_SUMMARY_REF, "PluginListResult.plugins"),
        (methods_defs[constants.DEF_PLUGIN_LIST_RESULT]["properties"]["rustToolchain"].get(constants.REF_KEY), constants.EXPECTED_RUST_TOOLCHAIN_REF, "PluginListResult.rustToolchain"),
        (methods_defs[constants.DEF_PLUGIN_APPROVE_RESULT]["properties"]["plugin"].get(constants.REF_KEY), constants.EXPECTED_PLUGIN_SUMMARY_REF, "PluginApproveResult.plugin"),
        (methods_defs[constants.DEF_PLUGIN_APPROVE_RESULT]["properties"]["snapshot"].get(constants.REF_KEY), constants.EXPECTED_STATE_SNAPSHOT_REF, "PluginApproveResult.snapshot"),
        (methods_defs[constants.DEF_PLUGIN_SET_ENABLED_RESULT]["properties"]["plugin"].get(constants.REF_KEY), constants.EXPECTED_PLUGIN_SUMMARY_REF, "PluginSetEnabledResult.plugin"),
        (methods_defs[constants.DEF_PLUGIN_SET_ENABLED_RESULT]["properties"]["snapshot"].get(constants.REF_KEY), constants.EXPECTED_STATE_SNAPSHOT_REF, "PluginSetEnabledResult.snapshot"),
        (methods_defs[constants.DEF_PLUGIN_REMOVE_RESULT]["properties"]["snapshot"].get(constants.REF_KEY), constants.EXPECTED_STATE_SNAPSHOT_REF, "PluginRemoveResult.snapshot"),
        (methods_defs[constants.DEF_PLUGIN_SCAN_LOCAL_RESULT]["properties"]["plugins"]["items"].get(constants.REF_KEY), constants.EXPECTED_PLUGIN_SUMMARY_REF, "PluginScanLocalResult.plugins"),
        (methods_defs[constants.DEF_PLUGIN_SCAN_LOCAL_RESULT]["properties"]["rustToolchain"].get(constants.REF_KEY), constants.EXPECTED_RUST_TOOLCHAIN_REF, "PluginScanLocalResult.rustToolchain"),
        (methods_defs[constants.DEF_PLUGIN_SCAN_LOCAL_RESULT]["properties"]["snapshot"].get(constants.REF_KEY), constants.EXPECTED_STATE_SNAPSHOT_REF, "PluginScanLocalResult.snapshot"),
        (events_defs[constants.DEF_PLUGIN_SIGNAL_UPDATED_EVENT]["properties"]["payload"].get(constants.REF_KEY), constants.LOCAL_PLUGIN_SIGNAL_DATA_REF, "PluginSignalUpdatedEvent.payload"),
        (events_defs[constants.DEF_PLUGIN_STATE_CHANGED_EVENT]["properties"]["payload"].get(constants.REF_KEY), constants.LOCAL_PLUGIN_STATE_CHANGED_REF, "PluginStateChangedEvent.payload"),
        (events_defs[constants.DEF_PLUGIN_STATE_CHANGED_PAYLOAD]["properties"]["plugins"]["items"].get(constants.REF_KEY), constants.LOCAL_PLUGIN_SUMMARY_REF, "PluginStateChangedPayload.plugins"),
        (events_defs[constants.DEF_PLUGIN_STATE_CHANGED_PAYLOAD]["properties"]["rustToolchain"].get(constants.REF_KEY), constants.LOCAL_RUST_TOOLCHAIN_REF, "PluginStateChangedPayload.rustToolchain"),
        (events_defs[constants.DEF_PLUGIN_SIGNAL_DATA]["properties"]["topic"].get(constants.REF_KEY), constants.EXPECTED_PLUGIN_TOPIC_REF, "PluginSignalData.topic"),
        (events_defs[constants.DEF_PLUGIN_SIGNAL_DATA]["properties"]["ts"].get(constants.REF_KEY), constants.EXPECTED_TIMESTAMP_REF, "PluginSignalData.ts"),
        (events_defs[constants.DEF_RUST_PLUGIN_SUMMARY]["properties"]["id"].get(constants.REF_KEY), constants.EXPECTED_PLUGIN_ID_REF, "RustPluginSummary.id"),
        (events_defs[constants.DEF_RUST_PLUGIN_SUMMARY]["properties"]["topics"]["items"].get(constants.REF_KEY), constants.EXPECTED_PLUGIN_TOPIC_REF, "RustPluginSummary.topics"),
        (events_defs[constants.DEF_RUST_PLUGIN_SUMMARY]["properties"]["permissions"].get(constants.REF_KEY), constants.EXPECTED_PLUGIN_PERMISSIONS_REF, "RustPluginSummary.permissions"),
        (events_defs[constants.DEF_STATE_SNAPSHOT]["properties"]["plugins"]["items"].get(constants.REF_KEY), constants.LOCAL_PLUGIN_SUMMARY_REF, "StateSnapshot.plugins"),
        (events_defs[constants.DEF_STATE_SNAPSHOT]["properties"]["pluginSignals"].get(constants.REF_KEY), constants.LOCAL_PLUGIN_SIGNALS_MAP_REF, "StateSnapshot.pluginSignals"),
        (events_defs[constants.DEF_STATE_SNAPSHOT]["properties"]["rustToolchain"].get(constants.REF_KEY), constants.LOCAL_RUST_TOOLCHAIN_REF, "StateSnapshot.rustToolchain"),
    ]
    for actual, expected, label in checks:
        if actual != expected:
            errors.append(f"{label} 引用断链: 期望 {expected}，实际 {actual}")
    errors.extend(check_stage4_plugin_contract_refs(methods_defs))
    return errors
