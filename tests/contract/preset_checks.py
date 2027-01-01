# 校验 ADR-0013 PresetBundle 夹具、安全正负例、preset.exportWidgets RPC 与双端同步闭环。

from __future__ import annotations

import copy
import json
from pathlib import Path
import re
from typing import Any

import constants
import preset_constants as pc
from schema_validator import SchemaRegistry, validate_instance


# 校验共享 PresetBundle 确定性夹具、正例变体、安全负例与双端协议闭环。
def validate_preset_contracts(registry: SchemaRegistry, repo_root: Path) -> list[str]:
    fixture = json.loads((repo_root / constants.PRESET_BUNDLE_FIXTURE).read_text(encoding="utf-8"))
    errors: list[str] = []
    errors.extend(validate_preset_bundle_positive_cases(registry, repo_root, fixture))
    errors.extend(validate_preset_rpc_and_errors_positive_cases(registry, repo_root))
    errors.extend(validate_preset_negative_cases(registry, repo_root, fixture))
    errors.extend(check_preset_dual_end_closure(repo_root))
    return errors


# 校验 preset-bundle.fixture.json 及单卡子集、无壁纸等合法正例通过 PresetBundle Schema。
def validate_preset_bundle_positive_cases(
    registry: SchemaRegistry,
    repo_root: Path,
    fixture: dict[str, Any],
) -> list[str]:
    preset_path = repo_root / constants.PRESET_BUNDLE_SCHEMA
    preset_doc = registry.load(preset_path)
    errors = validate_instance(registry, preset_doc, preset_path, fixture, "PresetBundle(fixture)")

    subset_no_wallpaper = copy.deepcopy(fixture)
    subset_no_wallpaper["scope"] = "widget_subset"
    subset_no_wallpaper["metadata"]["includesWallpaper"] = False
    subset_no_wallpaper["widgets"] = [subset_no_wallpaper["widgets"][0]]
    subset_no_wallpaper["plugins"] = []
    subset_no_wallpaper["assets"] = []
    subset_no_wallpaper["wallpaper"] = None
    errors.extend(
        validate_instance(registry, preset_doc, preset_path, subset_no_wallpaper, "PresetBundle(widget_subset)")
    )
    return errors


# 校验 preset.exportWidgets 合法请求响应及两个新增方案错误码封包通过契约 Schema。
def validate_preset_rpc_and_errors_positive_cases(
    registry: SchemaRegistry,
    repo_root: Path,
) -> list[str]:
    errors: list[str] = []
    methods_path = repo_root / constants.METHODS_SCHEMA
    envelope_path = repo_root / constants.BRIDGE_ENVELOPE_SCHEMA
    methods_doc = registry.load(methods_path)
    methods_defs = methods_doc[constants.DEFS_KEY]
    envelope_defs = registry.load(envelope_path)[constants.DEFS_KEY]

    valid_requests: list[tuple[str, dict[str, Any]]] = [
        ("preset.exportWidgets(omitted_params)", {"kind": "request", "id": "req-pr-1", "method": pc.PRESET_EXPORT_METHOD}),
        ("preset.exportWidgets(empty_params)", {"kind": "request", "id": "req-pr-2", "method": pc.PRESET_EXPORT_METHOD, "params": {}}),
        (
            "preset.exportWidgets(single_widget)",
            {"kind": "request", "id": "req-pr-3", "method": pc.PRESET_EXPORT_METHOD, "params": {"widgetIds": [pc.PRESET_SAMPLE_WIDGET_ID_A]}},
        ),
        (
            "preset.exportWidgets(multi_widgets)",
            {
                "kind": "request",
                "id": "req-pr-4",
                "method": pc.PRESET_EXPORT_METHOD,
                "params": {"widgetIds": [pc.PRESET_SAMPLE_WIDGET_ID_A, pc.PRESET_SAMPLE_WIDGET_ID_B]},
            },
        ),
    ]
    for label, req in valid_requests:
        errors.extend(validate_instance(registry, methods_doc, methods_path, req, label))

    res_schema = methods_defs[pc.DEF_PRESET_EXPORT_RESULT]
    errors.extend(validate_instance(registry, res_schema, methods_path, {"opened": True}, "PresetExportWidgetsResult(true)"))

    err_schema = envelope_defs[constants.DEF_BRIDGE_ERROR_RESPONSE]
    for code in pc.PRESET_NEW_ERROR_CODES:
        err_resp = {"kind": "response", "id": f"req-err-{code}", "ok": False, "error": {"code": code, "message": "preset failure"}}
        errors.extend(validate_instance(registry, err_schema, envelope_path, err_resp, f"BridgeErrorResponse({code})"))
    return errors


# 构造并验证全部 PresetBundle 互斥、防伪造、路径穿越、体积与 RPC 边界安全负例均被拒绝。
def validate_preset_negative_cases(
    registry: SchemaRegistry,
    repo_root: Path,
    fixture: dict[str, Any],
) -> list[str]:
    cases = build_preset_bundle_negative_cases(registry, repo_root, fixture)
    cases.extend(build_preset_rpc_negative_cases(registry, repo_root))
    errors: list[str] = []
    for label, schema, base_path, payload in cases:
        if not validate_instance(registry, schema, base_path, payload, label):
            errors.append(f"方案包负例校验失效（本应拒绝却通过）: {label}")
    return errors


# 构造针对 PresetBundle 组件互斥、防伪造字段、插件路径、壁纸体积、原图穿越与护盾下限的负例清单。
def build_preset_bundle_negative_cases(
    registry: SchemaRegistry,
    repo_root: Path,
    fixture: dict[str, Any],
) -> list[tuple[str, dict[str, Any], Path, Any]]:
    preset_path = repo_root / constants.PRESET_BUNDLE_SCHEMA
    preset_doc = registry.load(preset_path)

    schema_with_html = copy.deepcopy(fixture)
    schema_with_html["widgets"][0]["sandboxHtml"] = "<div>conflict</div>"

    sandbox_with_spec = copy.deepcopy(fixture)
    sandbox_with_spec["widgets"][2]["spec"] = copy.deepcopy(fixture["widgets"][0]["spec"])

    sandbox_forged_audited_at = copy.deepcopy(fixture)
    sandbox_forged_audited_at["widgets"][2]["auditedAt"] = pc.PRESET_SAMPLE_FAKE_AUDIT_TS_MS

    sandbox_forged_hash = copy.deepcopy(fixture)
    sandbox_forged_hash["widgets"][2]["contentHash"] = pc.PRESET_SAMPLE_FAKE_HASH

    plugin_forged_approval = copy.deepcopy(fixture)
    plugin_forged_approval["plugins"][0]["approvalState"] = "approved"

    plugin_forged_enabled = copy.deepcopy(fixture)
    plugin_forged_enabled["plugins"][0]["enabled"] = True

    plugin_traversal = copy.deepcopy(fixture)
    plugin_traversal["plugins"][0]["sourceFiles"] = [pc.NEGATIVE_PLUGIN_TRAVERSAL_SOURCE]

    plugin_bin_path = copy.deepcopy(fixture)
    plugin_bin_path["plugins"][0]["sourceFiles"] = [pc.NEGATIVE_PLUGIN_BINARY_BIN_PATH]

    plugin_wasm_path = copy.deepcopy(fixture)
    plugin_wasm_path["plugins"][0]["sourceFiles"] = [pc.NEGATIVE_PLUGIN_BINARY_WASM_PATH]

    plugin_kv_path = copy.deepcopy(fixture)
    plugin_kv_path["plugins"][0]["sourceFiles"] = [pc.NEGATIVE_PLUGIN_KV_PATH]

    wallpaper_too_small = copy.deepcopy(fixture)
    wallpaper_too_small["wallpaper"]["sizeBytes"] = pc.NEGATIVE_WALLPAPER_TOO_SMALL_BYTES

    wallpaper_too_large = copy.deepcopy(fixture)
    wallpaper_too_large["wallpaper"]["sizeBytes"] = pc.NEGATIVE_WALLPAPER_TOO_LARGE_BYTES

    raw_asset_traversal = copy.deepcopy(fixture)
    raw_asset_traversal["assets"][0]["rawArchivePath"] = pc.NEGATIVE_RAW_ASSET_TRAVERSAL_PATH

    raw_asset_escape = copy.deepcopy(fixture)
    raw_asset_escape["assets"][0]["rawArchivePath"] = pc.NEGATIVE_RAW_ASSET_ESCAPE_PATH

    low_scrim_floor = copy.deepcopy(fixture)
    low_scrim_floor["widgets"][2]["appearance"]["backdrop"]["image"]["scrimOpacityFloor"] = pc.NEGATIVE_SCRIM_FLOOR_BELOW_MIN

    return [
        ("PresetSchemaWidgetEntry 拒绝同时携带 sandboxHtml", preset_doc, preset_path, schema_with_html),
        ("PresetSandboxWidgetEntry 拒绝同时携带 spec", preset_doc, preset_path, sandbox_with_spec),
        ("PresetSandboxWidgetEntry 拒绝伪造 auditedAt", preset_doc, preset_path, sandbox_forged_audited_at),
        ("PresetSandboxWidgetEntry 拒绝伪造 contentHash", preset_doc, preset_path, sandbox_forged_hash),
        ("PresetPluginEntry 拒绝伪造 approvalState", preset_doc, preset_path, plugin_forged_approval),
        ("PresetPluginEntry 拒绝伪造 enabled", preset_doc, preset_path, plugin_forged_enabled),
        ("PresetPluginEntry.sourceFiles 拒绝 ../ 路径穿越", preset_doc, preset_path, plugin_traversal),
        ("PresetPluginEntry.sourceFiles 拒绝 bin/ 二进制路径", preset_doc, preset_path, plugin_bin_path),
        ("PresetPluginEntry.sourceFiles 拒绝 .wasm 二进制路径", preset_doc, preset_path, plugin_wasm_path),
        ("PresetPluginEntry.sourceFiles 拒绝 data/kv.json 运行态路径", preset_doc, preset_path, plugin_kv_path),
        ("PresetWallpaperEntry 拒绝体积 < 1 KB", preset_doc, preset_path, wallpaper_too_small),
        ("PresetWallpaperEntry 拒绝体积 > 8 MB", preset_doc, preset_path, wallpaper_too_large),
        ("PresetAssetEntry.rawArchivePath 拒绝 ../ 穿越路径", preset_doc, preset_path, raw_asset_traversal),
        ("PresetAssetEntry.rawArchivePath 拒绝嵌套穿越文件名", preset_doc, preset_path, raw_asset_escape),
        ("PresetWidgetEntry 拒绝 scrimOpacityFloor < 0.20", preset_doc, preset_path, low_scrim_floor),
    ]


# 构造针对 preset.exportWidgets 请求参数与响应结果边界约束的安全负例清单。
def build_preset_rpc_negative_cases(
    registry: SchemaRegistry,
    repo_root: Path,
) -> list[tuple[str, dict[str, Any], Path, Any]]:
    methods_path = repo_root / constants.METHODS_SCHEMA
    methods_defs = registry.load(methods_path)[constants.DEFS_KEY]
    req_schema = methods_defs[pc.DEF_PRESET_EXPORT_REQUEST]
    res_schema = methods_defs[pc.DEF_PRESET_EXPORT_RESULT]
    over_limit_ids = [f"w-item-{idx}" for idx in range(pc.PRESET_OVER_MAX_WIDGET_IDS)]

    return [
        ("PresetExportWidgetsResult 拒绝 opened: false", res_schema, methods_path, {"opened": False}),
        ("PresetExportWidgetsResult 拒绝未声明额外字段", res_schema, methods_path, {"opened": True, constants.NEGATIVE_EXTRA_FIELD_KEY: 1}),
        (
            "PresetExportWidgetsRequest 拒绝空 widgetIds 数组",
            req_schema,
            methods_path,
            {"kind": "request", "id": "req-pr-bad-1", "method": pc.PRESET_EXPORT_METHOD, "params": {"widgetIds": []}},
        ),
        (
            "PresetExportWidgetsRequest 拒绝重复 widgetIds",
            req_schema,
            methods_path,
            {
                "kind": "request",
                "id": "req-pr-bad-2",
                "method": pc.PRESET_EXPORT_METHOD,
                "params": {"widgetIds": [pc.PRESET_SAMPLE_WIDGET_ID_A, pc.PRESET_SAMPLE_WIDGET_ID_A]},
            },
        ),
        (
            "PresetExportWidgetsRequest 拒绝超过 64 项 widgetIds",
            req_schema,
            methods_path,
            {"kind": "request", "id": "req-pr-bad-3", "method": pc.PRESET_EXPORT_METHOD, "params": {"widgetIds": over_limit_ids}},
        ),
        (
            "PresetExportWidgetsParams 拒绝未声明额外字段",
            req_schema,
            methods_path,
            {"kind": "request", "id": "req-pr-bad-4", "method": pc.PRESET_EXPORT_METHOD, "params": {constants.NEGATIVE_EXTRA_FIELD_KEY: True}},
        ),
    ]


# 校验 Swift 原生端与 Canvas 前端对 preset.exportWidgets 与 2 个新错误码的声明闭环一致。
def check_preset_dual_end_closure(repo_root: Path) -> list[str]:
    errors: list[str] = []
    swift_rpc_src = (repo_root / constants.SWIFT_BRIDGE_RPC_MODELS_PATH).read_text(encoding="utf-8")
    swift_err_src = (repo_root / pc.SWIFT_SMART_DESKTOP_ERROR_PATH).read_text(encoding="utf-8")
    ts_const_src = (repo_root / constants.CANVAS_BRIDGE_CONSTANTS_PATH).read_text(encoding="utf-8")

    if re.search(pc.SWIFT_PRESET_METHOD_PATTERN, swift_rpc_src) is None:
        errors.append("Swift BridgeMethod 缺失 presetExportWidgets = 'preset.exportWidgets'")
    if re.search(pc.SWIFT_PRESET_ARCHIVE_ERR_PATTERN, swift_err_src) is None:
        errors.append("Swift BridgeErrorCode 缺失 presetInvalidArchive = 'PRESET_INVALID_ARCHIVE'")
    if re.search(pc.SWIFT_PRESET_AUDIT_ERR_PATTERN, swift_err_src) is None:
        errors.append("Swift BridgeErrorCode 缺失 presetAuditFailed = 'PRESET_AUDIT_FAILED'")
    if re.search(pc.TS_PRESET_METHOD_PATTERN, ts_const_src) is None:
        errors.append("Canvas BRIDGE_METHODS 缺失 PRESET_EXPORT_WIDGETS: 'preset.exportWidgets'")

    block_match = re.search(pc.TS_BRIDGE_ERROR_CODES_BLOCK_PATTERN, ts_const_src, re.DOTALL)
    if block_match is None:
        errors.append("Canvas bridge/constants.ts 缺失 BRIDGE_ERROR_CODES 定义")
    else:
        ts_codes = set(re.findall(pc.TS_QUOTED_STRING_PATTERN, block_match.group(1)))
        if ts_codes != constants.EXPECTED_BRIDGE_ERROR_CODES:
            errors.append(f"Canvas BRIDGE_ERROR_CODES 与契约 21 项不一致: {ts_codes ^ constants.EXPECTED_BRIDGE_ERROR_CODES}")
    return errors
