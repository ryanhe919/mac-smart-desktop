# 校验 ADR-0014 统一小组件脚手架 Schema 夹具、信封正负例与跨端源码闭环。

from __future__ import annotations

import copy
import json
import os
from pathlib import Path
from typing import Any

import constants
from schema_validator import SchemaRegistry, validate_instance
import widget_scaffold_constants as wc


# 执行 ADR-0014 统一小组件脚手架夹具、正负例与跨文件源码闭环全部校验。
def validate_widget_scaffold_contracts(registry: SchemaRegistry, repo_root: Path) -> list[str]:
    fixture = json.loads((repo_root / constants.WIDGET_SCAFFOLD_FIXTURE).read_text(encoding="utf-8"))
    errors: list[str] = []
    errors.extend(validate_scaffold_positive_cases(registry, repo_root, fixture))
    errors.extend(validate_scaffold_negative_cases(registry, repo_root, fixture))
    errors.extend(check_scaffold_cross_file_closure(repo_root))
    return errors


# 校验 widget-scaffold.fixture.json、三类正例与三类版本化信封正例通过 Schema。
def validate_scaffold_positive_cases(
    registry: SchemaRegistry,
    repo_root: Path,
    fixture: dict[str, Any],
) -> list[str]:
    schema_path = repo_root / constants.WIDGET_SCAFFOLD_SCHEMA
    schema_doc = registry.load(schema_path)
    defs = schema_doc[constants.DEFS_KEY]
    errors: list[str] = []

    slot_enum = tuple(defs[wc.DEF_SCAFFOLD_SLOT_CLASS]["enum"])
    if slot_enum != wc.EXPECTED_SCAFFOLD_SLOTS:
        errors.append(f"WidgetScaffoldSlotClass 枚举与 15 项标准槽位不一致: {slot_enum}")
    if defs[wc.DEF_STANDARD_CMD_NAME]["enum"] != ["refresh"]:
        errors.append("PluginStandardCommandName 必须仅包含保留通用指令 refresh")

    errors.extend(validate_instance(registry, schema_doc, schema_path, fixture, "WidgetScaffoldSpec(fixture)"))

    sandbox_spec = copy.deepcopy(fixture)
    sandbox_spec["kind"] = "sandbox"
    sandbox_spec["id"] = "quick-timer"
    sandbox_spec["capabilities"] = {"subscriptions": ["system.time"], "actions": ["copy_text"], "storage": True}
    sandbox_spec.pop("plugin", None)
    errors.extend(validate_instance(registry, schema_doc, schema_path, sandbox_spec, "WidgetScaffoldSpec(sandbox)"))

    schema_spec = copy.deepcopy(sandbox_spec)
    schema_spec["kind"] = "schema"
    schema_spec["id"] = "build-card"
    errors.extend(validate_instance(registry, schema_doc, schema_path, schema_spec, "WidgetScaffoldSpec(schema)"))

    errors.extend(validate_envelope_positive_cases(registry, schema_path, defs))
    return errors


# 校验前端存储信封、Rust KV 信封与指令成功信封的全部合法正例。
def validate_envelope_positive_cases(
    registry: SchemaRegistry,
    schema_path: Path,
    defs: dict[str, Any],
) -> list[str]:
    errors: list[str] = []
    widget_env_schema = defs[wc.DEF_WIDGET_STORAGE_ENVELOPE]
    kv_env_schema = defs[wc.DEF_PLUGIN_KV_ENVELOPE]
    cmd_env_schema = defs[wc.DEF_PLUGIN_CMD_SUCCESS_ENVELOPE]

    cases: list[tuple[str, dict[str, Any], dict[str, Any]]] = [
        (
            "WidgetStorageEnvelope(valid)",
            widget_env_schema,
            {"schemaVersion": wc.SCHEMA_VERSION_VALID, "data": {"paused": False}, "updatedAt": wc.SAMPLE_TS_MS},
        ),
        (
            "PluginKVEnvelope(object)",
            kv_env_schema,
            {"schemaVersion": wc.SCHEMA_VERSION_VALID, "data": {"count": 1}, "updatedAt": wc.SAMPLE_TS_MS},
        ),
        (
            "PluginKVEnvelope(scalar)",
            kv_env_schema,
            {"schemaVersion": wc.SCHEMA_VERSION_VALID, "data": 42, "updatedAt": wc.SAMPLE_TS_MS},
        ),
        (
            "PluginCommandSuccessEnvelope(ack)",
            cmd_env_schema,
            {"ok": True, "updatedAt": wc.SAMPLE_TS_MS},
        ),
        (
            "PluginCommandSuccessEnvelope(with_data)",
            cmd_env_schema,
            {"ok": True, "data": {"paused": True}, "updatedAt": wc.SAMPLE_TS_MS},
        ),
    ]
    for label, schema, payload in cases:
        errors.extend(validate_instance(registry, schema, schema_path, payload, label))
    return errors


# 校验全部脚手架与三类信封安全负例均被 JSON Schema 严格拒绝。
def validate_scaffold_negative_cases(
    registry: SchemaRegistry,
    repo_root: Path,
    fixture: dict[str, Any],
) -> list[str]:
    schema_path = repo_root / constants.WIDGET_SCAFFOLD_SCHEMA
    schema_doc = registry.load(schema_path)
    defs = schema_doc[constants.DEFS_KEY]
    cases = build_envelope_negative_cases(defs)
    cases.extend(build_spec_negative_cases(schema_doc, fixture))
    errors: list[str] = []
    for label, schema, payload in cases:
        if not validate_instance(registry, schema, schema_path, payload, label):
            errors.append(f"脚手架契约负例校验失效（本应拒绝却通过）: {label}")
    return errors


# 构造三类版本化信封与指令成功信封的安全负例清单。
def build_envelope_negative_cases(
    defs: dict[str, Any],
) -> list[tuple[str, dict[str, Any], dict[str, Any]]]:
    widget_env = defs[wc.DEF_WIDGET_STORAGE_ENVELOPE]
    kv_env = defs[wc.DEF_PLUGIN_KV_ENVELOPE]
    cmd_env = defs[wc.DEF_PLUGIN_CMD_SUCCESS_ENVELOPE]
    return [
        (
            "WidgetStorageEnvelope(version_0)",
            widget_env,
            {"schemaVersion": wc.SCHEMA_VERSION_ZERO, "data": {}, "updatedAt": wc.SAMPLE_TS_MS},
        ),
        (
            "WidgetStorageEnvelope(missing_updatedAt)",
            widget_env,
            {"schemaVersion": wc.SCHEMA_VERSION_VALID, "data": {}},
        ),
        (
            "WidgetStorageEnvelope(extra_field)",
            widget_env,
            {"schemaVersion": wc.SCHEMA_VERSION_VALID, "data": {}, "updatedAt": wc.SAMPLE_TS_MS, wc.EXTRA_FIELD_KEY: 1},
        ),
        (
            "WidgetStorageEnvelope(non_object_data)",
            widget_env,
            {"schemaVersion": wc.SCHEMA_VERSION_VALID, "data": [1, 2], "updatedAt": wc.SAMPLE_TS_MS},
        ),
        (
            "PluginKVEnvelope(version_0)",
            kv_env,
            {"schemaVersion": wc.SCHEMA_VERSION_ZERO, "data": {}, "updatedAt": wc.SAMPLE_TS_MS},
        ),
        (
            "PluginKVEnvelope(missing_updatedAt)",
            kv_env,
            {"schemaVersion": wc.SCHEMA_VERSION_VALID, "data": "ok"},
        ),
        (
            "PluginKVEnvelope(extra_field)",
            kv_env,
            {"schemaVersion": wc.SCHEMA_VERSION_VALID, "data": {}, "updatedAt": wc.SAMPLE_TS_MS, wc.EXTRA_FIELD_KEY: True},
        ),
        (
            "PluginCommandSuccessEnvelope(ok_false)",
            cmd_env,
            {"ok": False, "updatedAt": wc.SAMPLE_TS_MS},
        ),
        (
            "PluginCommandSuccessEnvelope(missing_updatedAt)",
            cmd_env,
            {"ok": True, "data": {}},
        ),
        (
            "PluginCommandSuccessEnvelope(extra_field)",
            cmd_env,
            {"ok": True, "updatedAt": wc.SAMPLE_TS_MS, wc.EXTRA_FIELD_KEY: "bad"},
        ),
        (
            "PluginCommandSuccessEnvelope(non_object_data)",
            cmd_env,
            {"ok": True, "data": "scalar", "updatedAt": wc.SAMPLE_TS_MS},
        ),
    ]


# 构造 WidgetScaffoldSpec 顶层契约非法槽位、禁用动作、越界版本与额外字段负例清单。
def build_spec_negative_cases(
    schema_doc: dict[str, Any],
    fixture: dict[str, Any],
) -> list[tuple[str, dict[str, Any], dict[str, Any]]]:
    bad_slot = copy.deepcopy(fixture)
    bad_slot["layoutSlots"].append(wc.INVALID_SLOT_CLASS)

    run_shell_cap = copy.deepcopy(fixture)
    run_shell_cap["capabilities"]["actions"] = [wc.FORBIDDEN_ACTION_RUN_SHELL]

    extra_top = copy.deepcopy(fixture)
    extra_top[wc.EXTRA_FIELD_KEY] = True

    bad_scaffold_ver = copy.deepcopy(fixture)
    bad_scaffold_ver["scaffoldVersion"] = wc.SCAFFOLD_VERSION_INVALID

    bad_storage_ver = copy.deepcopy(fixture)
    bad_storage_ver["storageSchemaVersion"] = wc.SCHEMA_VERSION_ZERO

    bad_id = copy.deepcopy(fixture)
    bad_id["id"] = wc.INVALID_WIDGET_ID

    return [
        ("WidgetScaffoldSpec(invalid_slot)", schema_doc, bad_slot),
        ("WidgetScaffoldSpec(run_shell_action)", schema_doc, run_shell_cap),
        ("WidgetScaffoldSpec(extra_top_field)", schema_doc, extra_top),
        ("WidgetScaffoldSpec(invalid_scaffoldVersion)", schema_doc, bad_scaffold_ver),
        ("WidgetScaffoldSpec(storageSchemaVersion_0)", schema_doc, bad_storage_ver),
        ("WidgetScaffoldSpec(invalid_id)", schema_doc, bad_id),
    ]


# 跨文件核查前端沙箱运行时、Rust SDK 与脚手架 CLI 入口均暴露 ADR-0014 约定接口且可执行。
def check_scaffold_cross_file_closure(repo_root: Path) -> list[str]:
    errors: list[str] = []
    sdk_path = repo_root / wc.SANDBOX_SDK_SCRIPT_PATH
    runtime_path = repo_root / wc.SANDBOX_RUNTIME_PATH
    rust_sdk_path = repo_root / wc.RUST_SDK_LIB_PATH
    cli_path = repo_root / wc.SCAFFOLD_CLI_SCRIPT_PATH

    combined_ts = sdk_path.read_text(encoding="utf-8") + "\n" + runtime_path.read_text(encoding="utf-8")
    for token in wc.REQUIRED_SANDBOX_RUNTIME_TOKENS:
        if token not in combined_ts:
            errors.append(f"前端沙箱 SDK 与运行时缺少 ADR-0014 必要暴露符号: {token}")

    rust_src = rust_sdk_path.read_text(encoding="utf-8")
    for token in wc.REQUIRED_RUST_SDK_TOKENS:
        if token not in rust_src:
            errors.append(f"tools/sd-plugin-sdk/src/lib.rs 缺少 ADR-0014 必要公开符号: {token}")

    if not cli_path.is_file():
        errors.append(f"缺少统一小组件脚手架 CLI 脚本: {wc.SCAFFOLD_CLI_SCRIPT_PATH}")
    elif not os.access(cli_path, os.X_OK):
        errors.append(f"统一小组件脚手架 CLI 脚本缺少可执行权限: {wc.SCAFFOLD_CLI_SCRIPT_PATH}")
    return errors
