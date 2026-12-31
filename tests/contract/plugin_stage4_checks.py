# 校验 Stage 4 双向 Rust 插件命令能力、六项 v2 摘要扩展字段与四条新增 RPC 的正负例及引用闭环。

from __future__ import annotations

import copy
from pathlib import Path
from typing import Any

import constants
from schema_validator import SchemaRegistry, validate_instance


# 构造携带全部六项 Stage 4 v2 可选字段的完整 RustPluginSummary 正例载荷。
def build_stage4_v2_plugin_summary(base_summary: dict[str, Any]) -> dict[str, Any]:
    summary = copy.deepcopy(base_summary)
    summary["protocolVersion"] = 2
    summary["commands"] = [
        {
            "name": constants.PLUGIN_SAMPLE_COMMAND,
            "label": "立即刷新",
            "description": "强制触发一次即时采样",
            "mutating": False,
            "timeoutMs": constants.PLUGIN_SAMPLE_TIMEOUT_MS,
            "paramsSchema": [
                {
                    "key": "verbose",
                    "label": "详细输出",
                    "type": "boolean",
                    "required": False,
                    "defaultValue": False,
                },
                {
                    "key": "mode",
                    "label": "模式",
                    "type": "enum",
                    "options": ["fast", "full"],
                },
            ],
        },
        {
            "name": constants.PLUGIN_SAMPLE_COMMAND_SECOND,
            "label": "调整告警阈值",
            "mutating": True,
        },
    ]
    summary["configSchema"] = [
        {
            "key": "thresholdC",
            "label": "温度告警阈值",
            "type": "integer",
            "required": True,
            "min": 40,
            "max": 100,
            "defaultValue": 80,
        },
        {
            "key": "logDir",
            "label": "诊断目录",
            "type": "path",
            "required": False,
        },
    ]
    summary["config"] = {"thresholdC": 82}
    summary["snapshotCount"] = 2
    summary["samplePayloads"] = {
        constants.PLUGIN_SAMPLE_TOPIC: {"tempC": 51.2, "watts": 14.5},
    }
    return summary


# 构造四条 Stage 4 新增 plugin.* RPC 正例请求封包清单。
def build_stage4_rpc_positive_requests() -> list[tuple[str, dict[str, Any]]]:
    return [
        (
            "plugin.invokeCommand",
            {
                "kind": "request",
                "id": "req-pl-s4-1",
                "method": "plugin.invokeCommand",
                "params": {
                    "widgetId": "w-sandbox-gpu",
                    "command": constants.PLUGIN_SAMPLE_COMMAND,
                    "params": {"verbose": True},
                    "timeoutMs": constants.PLUGIN_SAMPLE_TIMEOUT_MS,
                },
            },
        ),
        (
            "plugin.updateConfig",
            {
                "kind": "request",
                "id": "req-pl-s4-2",
                "method": "plugin.updateConfig",
                "params": {
                    "pluginId": constants.PLUGIN_SAMPLE_ID,
                    "config": {"thresholdC": 85},
                    "intervalMs": constants.PLUGIN_SAMPLE_INTERVAL_MS,
                },
            },
        ),
        (
            "plugin.getLogs",
            {
                "kind": "request",
                "id": "req-pl-s4-3",
                "method": "plugin.getLogs",
                "params": {
                    "pluginId": constants.PLUGIN_SAMPLE_ID,
                    "limit": constants.PLUGIN_SAMPLE_LOGS_LIMIT,
                },
            },
        ),
        (
            "plugin.rollback",
            {
                "kind": "request",
                "id": "req-pl-s4-4",
                "method": "plugin.rollback",
                "params": {
                    "pluginId": constants.PLUGIN_SAMPLE_ID,
                    "snapshotId": constants.PLUGIN_SAMPLE_SNAPSHOT_ID,
                },
            },
        ),
    ]


# 校验 Stage 4 四条新 RPC 请求响应、四项新错误码、v2 摘要六字段与 capabilities.pluginCommands 正例。
def validate_stage4_plugin_positive_cases(
    registry: SchemaRegistry,
    repo_root: Path,
    fixture: dict[str, Any],
    base_summary: dict[str, Any],
) -> list[str]:
    errors: list[str] = []
    methods_path = repo_root / constants.METHODS_SCHEMA
    events_path = repo_root / constants.EVENTS_SCHEMA
    envelope_path = repo_root / constants.BRIDGE_ENVELOPE_SCHEMA
    widget_path = repo_root / constants.WIDGET_SPEC_SCHEMA
    methods_doc = registry.load(methods_path)
    methods_defs = methods_doc[constants.DEFS_KEY]
    events_defs = registry.load(events_path)[constants.DEFS_KEY]
    envelope_defs = registry.load(envelope_path)[constants.DEFS_KEY]
    widget_schema = registry.load(widget_path)[constants.DEFS_KEY][constants.DEF_WIDGET_INSTANCE]

    for label, req in build_stage4_rpc_positive_requests():
        errors.extend(validate_instance(registry, methods_doc, methods_path, req, label))

    v2_summary = build_stage4_v2_plugin_summary(base_summary)
    summary_schema = events_defs[constants.DEF_RUST_PLUGIN_SUMMARY]
    errors.extend(validate_instance(registry, summary_schema, events_path, v2_summary, "RustPluginSummary.v2"))
    v2_null_samples = {**v2_summary, "samplePayloads": None}
    errors.extend(validate_instance(registry, summary_schema, events_path, v2_null_samples, "RustPluginSummary.v2NullSamples"))

    result_cases: list[tuple[str, str, dict[str, Any]]] = [
        (
            "PluginInvokeCommandResult",
            constants.DEF_PLUGIN_INVOKE_COMMAND_RESULT,
            {
                "pluginId": constants.PLUGIN_SAMPLE_ID,
                "command": constants.PLUGIN_SAMPLE_COMMAND,
                "data": {"ok": True},
                "durationMs": constants.PLUGIN_SAMPLE_DURATION_MS,
            },
        ),
        (
            "PluginUpdateConfigResult",
            constants.DEF_PLUGIN_UPDATE_CONFIG_RESULT,
            {"plugin": v2_summary, "snapshot": fixture},
        ),
        (
            "PluginGetLogsResult",
            constants.DEF_PLUGIN_GET_LOGS_RESULT,
            {"pluginId": constants.PLUGIN_SAMPLE_ID, "lines": ["[INFO] ready"], "truncated": False},
        ),
        (
            "PluginRollbackResult",
            constants.DEF_PLUGIN_ROLLBACK_RESULT,
            {"plugin": v2_summary, "snapshot": fixture},
        ),
    ]
    for label, def_name, payload in result_cases:
        errors.extend(validate_instance(registry, methods_defs[def_name], methods_path, payload, label))

    for code in constants.PLUGIN_STAGE4_ERROR_CODES:
        err_resp = {"kind": "response", "id": "req-s4-err", "ok": False, "error": {"code": code, "message": "diagnostic"}}
        errors.extend(
            validate_instance(registry, envelope_defs[constants.DEF_BRIDGE_ERROR_RESPONSE], envelope_path, err_resp, code)
        )

    bound_widget = copy.deepcopy(fixture["archivedWidgets"][1])
    bound_widget["pluginId"] = constants.PLUGIN_SAMPLE_ID
    bound_widget["capabilities"]["pluginSubscriptions"] = [constants.PLUGIN_SAMPLE_TOPIC]
    bound_widget["capabilities"]["pluginCommands"] = [
        constants.PLUGIN_SAMPLE_COMMAND,
        constants.PLUGIN_SAMPLE_COMMAND_SECOND,
    ]
    errors.extend(validate_instance(registry, widget_schema, widget_path, bound_widget, "BoundPluginV2Widget"))
    errors.extend(validate_p2_wasm_engine_positive_cases(registry, events_path, events_defs, v2_summary))
    return errors


# 校验 P2 双模执行引擎枚举、RustPluginSummary.executionEngine 与 RustToolchainStatus.wasmTargetAvailable 正例。
def validate_p2_wasm_engine_positive_cases(
    registry: SchemaRegistry,
    events_path: Path,
    events_defs: dict[str, Any],
    v2_summary: dict[str, Any],
) -> list[str]:
    errors: list[str] = []
    engine_schema = events_defs[constants.DEF_PLUGIN_EXECUTION_ENGINE]
    summary_schema = events_defs[constants.DEF_RUST_PLUGIN_SUMMARY]
    toolchain_schema = events_defs[constants.DEF_RUST_TOOLCHAIN_STATUS]
    engine_ref = summary_schema["properties"]["executionEngine"].get(constants.REF_KEY)
    if engine_ref != constants.LOCAL_PLUGIN_EXECUTION_ENGINE_REF:
        errors.append(
            f"RustPluginSummary.executionEngine 引用断链: 期望 {constants.LOCAL_PLUGIN_EXECUTION_ENGINE_REF}，实际 {engine_ref}"
        )
    for engine in constants.PLUGIN_EXECUTION_ENGINES:
        errors.extend(validate_instance(registry, engine_schema, events_path, engine, f"PluginExecutionEngine.{engine}"))
        summary_with_engine = {**v2_summary, "executionEngine": engine}
        errors.extend(
            validate_instance(registry, summary_schema, events_path, summary_with_engine, f"RustPluginSummary.{engine}")
        )
    base_toolchain = {
        "available": True,
        "rustcPath": "/Users/dev/.cargo/bin/rustc",
        "rustcVersion": "rustc 1.84.0",
        "cargoPath": "/Users/dev/.cargo/bin/cargo",
        "cargoVersion": "cargo 1.84.0",
        "installHint": constants.PLUGIN_SAMPLE_INSTALL_HINT,
        "checkedAt": constants.PLUGIN_SAMPLE_TS_MS,
    }
    for wasm_available in (True, False):
        tc_payload = {**base_toolchain, "wasmTargetAvailable": wasm_available}
        errors.extend(
            validate_instance(
                registry,
                toolchain_schema,
                events_path,
                tc_payload,
                f"RustToolchainStatus.wasmTargetAvailable={wasm_available}",
            )
        )
    return errors


# 构造 Stage 4 指令名、pluginCommands、v2 摘要六字段与四条新 RPC 参数边界的安全负例清单。
def build_stage4_plugin_negative_cases(
    registry: SchemaRegistry,
    repo_root: Path,
    fixture: dict[str, Any],
    base_summary: dict[str, Any],
) -> list[tuple[str, dict[str, Any], Path, Any]]:
    caps_path = repo_root / constants.CAPABILITIES_SCHEMA
    methods_path = repo_root / constants.METHODS_SCHEMA
    events_path = repo_root / constants.EVENTS_SCHEMA
    widget_path = repo_root / constants.WIDGET_SPEC_SCHEMA
    caps_defs = registry.load(caps_path)[constants.DEFS_KEY]
    methods_defs = registry.load(methods_path)[constants.DEFS_KEY]
    events_defs = registry.load(events_path)[constants.DEFS_KEY]
    widget_schema = registry.load(widget_path)[constants.DEFS_KEY][constants.DEF_WIDGET_INSTANCE]
    v2_summary = build_stage4_v2_plugin_summary(base_summary)

    dup_cmd_widget = copy.deepcopy(fixture["archivedWidgets"][1])
    dup_cmd_widget["pluginId"] = constants.PLUGIN_SAMPLE_ID
    dup_cmd_widget["capabilities"]["pluginCommands"] = [
        constants.PLUGIN_SAMPLE_COMMAND,
        constants.PLUGIN_SAMPLE_COMMAND,
    ]
    bad_cmd_widget = copy.deepcopy(fixture["archivedWidgets"][1])
    bad_cmd_widget["capabilities"]["pluginCommands"] = [constants.NEGATIVE_PLUGIN_COMMAND_UPPERCASE]

    return [
        ("PluginCommandName 包含大写字母", caps_defs[constants.DEF_PLUGIN_COMMAND_NAME], caps_path, constants.NEGATIVE_PLUGIN_COMMAND_UPPERCASE),
        ("PluginCommandName 超过 32 字符上限", caps_defs[constants.DEF_PLUGIN_COMMAND_NAME], caps_path, constants.NEGATIVE_PLUGIN_COMMAND_TOO_LONG),
        ("WidgetCapabilities.pluginCommands 包含重复指令", widget_schema, widget_path, dup_cmd_widget),
        ("WidgetCapabilities.pluginCommands 包含非法大写指令", widget_schema, widget_path, bad_cmd_widget),
        (
            "RustPluginSummary 携带非法 protocolVersion",
            events_defs[constants.DEF_RUST_PLUGIN_SUMMARY],
            events_path,
            {**v2_summary, "protocolVersion": constants.NEGATIVE_PLUGIN_PROTOCOL_VERSION},
        ),
        (
            "RustPluginSummary 携带超限 snapshotCount",
            events_defs[constants.DEF_RUST_PLUGIN_SUMMARY],
            events_path,
            {**v2_summary, "snapshotCount": constants.NEGATIVE_PLUGIN_SNAPSHOT_COUNT_OVER_MAX},
        ),
        (
            "RustPluginSummary.samplePayloads 含非对象值",
            events_defs[constants.DEF_RUST_PLUGIN_SUMMARY],
            events_path,
            {**v2_summary, "samplePayloads": {constants.PLUGIN_SAMPLE_TOPIC: [1, 2]}},
        ),
        (
            "PluginInvokeCommandParams 超时低于 500ms 下限",
            methods_defs[constants.DEF_PLUGIN_INVOKE_COMMAND_PARAMS],
            methods_path,
            {
                "widgetId": "w-sandbox-gpu",
                "command": constants.PLUGIN_SAMPLE_COMMAND,
                "timeoutMs": constants.NEGATIVE_PLUGIN_TIMEOUT_TOO_SMALL,
            },
        ),
        (
            "PluginInvokeCommandParams 超时高于 30000ms 上限",
            methods_defs[constants.DEF_PLUGIN_INVOKE_COMMAND_PARAMS],
            methods_path,
            {
                "widgetId": "w-sandbox-gpu",
                "command": constants.PLUGIN_SAMPLE_COMMAND,
                "timeoutMs": constants.NEGATIVE_PLUGIN_TIMEOUT_TOO_LARGE,
            },
        ),
        (
            "PluginUpdateConfigParams 缺失必填 config 字段",
            methods_defs[constants.DEF_PLUGIN_UPDATE_CONFIG_PARAMS],
            methods_path,
            {"pluginId": constants.PLUGIN_SAMPLE_ID},
        ),
        (
            "PluginGetLogsParams 超过 200 行上限",
            methods_defs[constants.DEF_PLUGIN_GET_LOGS_PARAMS],
            methods_path,
            {"pluginId": constants.PLUGIN_SAMPLE_ID, "limit": constants.NEGATIVE_PLUGIN_LOGS_LIMIT_OVER_MAX},
        ),
        (
            "PluginRollbackParams 携带未声明额外字段",
            methods_defs[constants.DEF_PLUGIN_ROLLBACK_PARAMS],
            methods_path,
            {"pluginId": constants.PLUGIN_SAMPLE_ID, constants.NEGATIVE_EXTRA_FIELD_KEY: True},
        ),
        *build_p2_wasm_engine_negative_cases(events_defs, events_path, v2_summary),
    ]


# 构造 P2 执行引擎枚举、RustPluginSummary.executionEngine 与 RustToolchainStatus.wasmTargetAvailable 负例清单。
def build_p2_wasm_engine_negative_cases(
    events_defs: dict[str, Any],
    events_path: Path,
    v2_summary: dict[str, Any],
) -> list[tuple[str, dict[str, Any], Path, Any]]:
    base_toolchain = {
        "available": True,
        "rustcPath": "/Users/dev/.cargo/bin/rustc",
        "rustcVersion": "rustc 1.84.0",
        "cargoPath": "/Users/dev/.cargo/bin/cargo",
        "cargoVersion": "cargo 1.84.0",
        "installHint": constants.PLUGIN_SAMPLE_INSTALL_HINT,
        "checkedAt": constants.PLUGIN_SAMPLE_TS_MS,
    }
    return [
        (
            "PluginExecutionEngine 传入未声明引擎值",
            events_defs[constants.DEF_PLUGIN_EXECUTION_ENGINE],
            events_path,
            constants.NEGATIVE_PLUGIN_EXECUTION_ENGINE,
        ),
        (
            "RustPluginSummary 携带非法 executionEngine",
            events_defs[constants.DEF_RUST_PLUGIN_SUMMARY],
            events_path,
            {**v2_summary, "executionEngine": constants.NEGATIVE_PLUGIN_EXECUTION_ENGINE},
        ),
        (
            "RustPluginSummary 携带 null executionEngine",
            events_defs[constants.DEF_RUST_PLUGIN_SUMMARY],
            events_path,
            {**v2_summary, "executionEngine": None},
        ),
        (
            "RustToolchainStatus 携带字符串类型 wasmTargetAvailable",
            events_defs[constants.DEF_RUST_TOOLCHAIN_STATUS],
            events_path,
            {**base_toolchain, "wasmTargetAvailable": constants.NEGATIVE_WASM_TARGET_STRING},
        ),
        (
            "RustToolchainStatus 携带 null wasmTargetAvailable",
            events_defs[constants.DEF_RUST_TOOLCHAIN_STATUS],
            events_path,
            {**base_toolchain, "wasmTargetAvailable": None},
        ),
    ]


# 校验 Stage 4 四条新 RPC 跨文件 $ref 引用闭合性。
def check_stage4_plugin_contract_refs(methods_defs: dict[str, Any]) -> list[str]:
    errors: list[str] = []
    checks = [
        (methods_defs[constants.DEF_PLUGIN_INVOKE_COMMAND_PARAMS]["properties"]["command"].get(constants.REF_KEY), constants.EXPECTED_PLUGIN_COMMAND_REF, "PluginInvokeCommandParams.command"),
        (methods_defs[constants.DEF_PLUGIN_INVOKE_COMMAND_RESULT]["properties"]["pluginId"].get(constants.REF_KEY), constants.EXPECTED_PLUGIN_ID_REF, "PluginInvokeCommandResult.pluginId"),
        (methods_defs[constants.DEF_PLUGIN_INVOKE_COMMAND_RESULT]["properties"]["command"].get(constants.REF_KEY), constants.EXPECTED_PLUGIN_COMMAND_REF, "PluginInvokeCommandResult.command"),
        (methods_defs[constants.DEF_PLUGIN_UPDATE_CONFIG_PARAMS]["properties"]["pluginId"].get(constants.REF_KEY), constants.EXPECTED_PLUGIN_ID_REF, "PluginUpdateConfigParams.pluginId"),
        (methods_defs[constants.DEF_PLUGIN_UPDATE_CONFIG_RESULT]["properties"]["plugin"].get(constants.REF_KEY), constants.EXPECTED_PLUGIN_SUMMARY_REF, "PluginUpdateConfigResult.plugin"),
        (methods_defs[constants.DEF_PLUGIN_UPDATE_CONFIG_RESULT]["properties"]["snapshot"].get(constants.REF_KEY), constants.EXPECTED_STATE_SNAPSHOT_REF, "PluginUpdateConfigResult.snapshot"),
        (methods_defs[constants.DEF_PLUGIN_GET_LOGS_PARAMS]["properties"]["pluginId"].get(constants.REF_KEY), constants.EXPECTED_PLUGIN_ID_REF, "PluginGetLogsParams.pluginId"),
        (methods_defs[constants.DEF_PLUGIN_GET_LOGS_RESULT]["properties"]["pluginId"].get(constants.REF_KEY), constants.EXPECTED_PLUGIN_ID_REF, "PluginGetLogsResult.pluginId"),
        (methods_defs[constants.DEF_PLUGIN_ROLLBACK_PARAMS]["properties"]["pluginId"].get(constants.REF_KEY), constants.EXPECTED_PLUGIN_ID_REF, "PluginRollbackParams.pluginId"),
        (methods_defs[constants.DEF_PLUGIN_ROLLBACK_RESULT]["properties"]["plugin"].get(constants.REF_KEY), constants.EXPECTED_PLUGIN_SUMMARY_REF, "PluginRollbackResult.plugin"),
        (methods_defs[constants.DEF_PLUGIN_ROLLBACK_RESULT]["properties"]["snapshot"].get(constants.REF_KEY), constants.EXPECTED_STATE_SNAPSHOT_REF, "PluginRollbackResult.snapshot"),
    ]
    for actual, expected, label in checks:
        if actual != expected:
            errors.append(f"{label} 引用断链: 期望 {expected}，实际 {actual}")
    return errors
