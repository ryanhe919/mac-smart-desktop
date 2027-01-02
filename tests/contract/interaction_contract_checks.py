# 校验 canvas.enterHUD、canvas.clearPlannerStatus 与 widget.pickBackdropAsset(inline_data) 的正负例契约。

from __future__ import annotations

from pathlib import Path
from typing import Any

import constants
import interaction_contract_constants as icc
from schema_validator import SchemaRegistry, validate_instance


# 构造合法的 widget.pickBackdropAsset(mode="inline_data") 请求封包样本。
def build_inline_backdrop_request(
    req_id: str = "req-inline-1",
    mode: str = icc.INLINE_DATA_MODE,
    image_data: Any = icc.SAMPLE_INLINE_BASE64,
    file_name: Any = icc.SAMPLE_INLINE_FILENAME,
    include_file_name: bool = True,
) -> dict[str, Any]:
    params: dict[str, Any] = {
        "widgetId": icc.SAMPLE_WIDGET_ID,
        "mode": mode,
        "blurRadiusPx": icc.SAMPLE_INLINE_BLUR_PX,
        "imageDataBase64": image_data,
    }
    if include_file_name:
        params["fileName"] = file_name
    return {
        "kind": "request",
        "id": req_id,
        "method": icc.METHOD_WIDGET_PICK_BACKDROP,
        "params": params,
    }


# 校验 canvas.enterHUD、canvas.clearPlannerStatus 与 inline_data 拖图全部正向契约样本。
def validate_interaction_rpc_positive_cases(
    registry: SchemaRegistry,
    repo_root: Path,
) -> list[str]:
    errors: list[str] = []
    methods_path = repo_root / constants.METHODS_SCHEMA
    methods_doc = registry.load(methods_path)
    defs = methods_doc[constants.DEFS_KEY]

    positive_pairs: list[tuple[str, dict[str, Any], dict[str, Any]]] = [
        (
            "CanvasEnterHUDRequest(empty_params)",
            defs[icc.DEF_CANVAS_ENTER_HUD_REQUEST],
            {"kind": "request", "id": "req-hud-1", "method": icc.METHOD_CANVAS_ENTER_HUD, "params": {}},
        ),
        (
            "CanvasEnterHUDRequest(omitted_params)",
            defs[icc.DEF_CANVAS_ENTER_HUD_REQUEST],
            {"kind": "request", "id": "req-hud-2", "method": icc.METHOD_CANVAS_ENTER_HUD},
        ),
        ("CanvasEnterHUDResult", defs[icc.DEF_CANVAS_ENTER_HUD_RESULT], {}),
        (
            "CanvasClearPlannerStatusRequest(empty_params)",
            defs[icc.DEF_CANVAS_CLEAR_PLANNER_REQUEST],
            {"kind": "request", "id": "req-clear-1", "method": icc.METHOD_CANVAS_CLEAR_PLANNER_STATUS, "params": {}},
        ),
        (
            "CanvasClearPlannerStatusRequest(omitted_params)",
            defs[icc.DEF_CANVAS_CLEAR_PLANNER_REQUEST],
            {"kind": "request", "id": "req-clear-2", "method": icc.METHOD_CANVAS_CLEAR_PLANNER_STATUS},
        ),
        ("CanvasClearPlannerStatusResult", defs[icc.DEF_CANVAS_CLEAR_PLANNER_RESULT], {}),
        (
            "WidgetPickBackdropAssetRequest(inline_data_full)",
            defs[icc.DEF_PICK_BACKDROP_REQUEST],
            build_inline_backdrop_request(),
        ),
        (
            "WidgetPickBackdropAssetRequest(inline_data_null_filename)",
            defs[icc.DEF_PICK_BACKDROP_REQUEST],
            build_inline_backdrop_request(req_id="req-inline-2", file_name=None, include_file_name=True),
        ),
        (
            "WidgetPickBackdropAssetRequest(inline_data_omitted_filename)",
            defs[icc.DEF_PICK_BACKDROP_REQUEST],
            build_inline_backdrop_request(req_id="req-inline-3", include_file_name=False),
        ),
    ]
    for label, target_schema, payload in positive_pairs:
        errors.extend(validate_instance(registry, target_schema, methods_path, payload, label))
        if payload.get("kind") == "request":
            errors.extend(validate_instance(registry, methods_doc, methods_path, payload, f"MethodsRoot({label})"))
    return errors


# 构造 canvas.enterHUD 与 canvas.clearPlannerStatus 拒绝未声明额外字段的安全负例。
def build_hud_and_clear_negative_cases(
    defs: dict[str, Any],
    methods_path: Path,
) -> list[tuple[str, dict[str, Any], Path, dict[str, Any]]]:
    enter_req_schema = defs[icc.DEF_CANVAS_ENTER_HUD_REQUEST]
    enter_res_schema = defs[icc.DEF_CANVAS_ENTER_HUD_RESULT]
    clear_req_schema = defs[icc.DEF_CANVAS_CLEAR_PLANNER_REQUEST]
    clear_res_schema = defs[icc.DEF_CANVAS_CLEAR_PLANNER_RESULT]
    extra_key = constants.NEGATIVE_EXTRA_FIELD_KEY
    return [
        (
            "CanvasEnterHUDRequest 拒绝 params 额外字段",
            enter_req_schema,
            methods_path,
            {"kind": "request", "id": "req-hud-bad-1", "method": icc.METHOD_CANVAS_ENTER_HUD, "params": {extra_key: True}},
        ),
        (
            "CanvasEnterHUDRequest 拒绝顶层额外字段",
            enter_req_schema,
            methods_path,
            {"kind": "request", "id": "req-hud-bad-2", "method": icc.METHOD_CANVAS_ENTER_HUD, extra_key: 1},
        ),
        ("CanvasEnterHUDResult 拒绝额外字段", enter_res_schema, methods_path, {extra_key: True}),
        (
            "CanvasClearPlannerStatusRequest 拒绝 params 额外字段",
            clear_req_schema,
            methods_path,
            {"kind": "request", "id": "req-clr-bad-1", "method": icc.METHOD_CANVAS_CLEAR_PLANNER_STATUS, "params": {extra_key: True}},
        ),
        (
            "CanvasClearPlannerStatusRequest 拒绝顶层额外字段",
            clear_req_schema,
            methods_path,
            {"kind": "request", "id": "req-clr-bad-2", "method": icc.METHOD_CANVAS_CLEAR_PLANNER_STATUS, extra_key: 1},
        ),
        ("CanvasClearPlannerStatusResult 拒绝额外字段", clear_res_schema, methods_path, {extra_key: True}),
    ]


# 构造 widget.pickBackdropAsset 非法模式、超长 Base64、超长文件名与额外字段安全负例。
def build_interaction_rpc_negative_cases(
    registry: SchemaRegistry,
    repo_root: Path,
) -> list[tuple[str, dict[str, Any], Path, dict[str, Any]]]:
    methods_path = repo_root / constants.METHODS_SCHEMA
    defs = registry.load(methods_path)[constants.DEFS_KEY]
    pick_req_schema = defs[icc.DEF_PICK_BACKDROP_REQUEST]
    extra_key = constants.NEGATIVE_EXTRA_FIELD_KEY

    bad_mode = build_inline_backdrop_request(req_id="req-inline-bad-mode", mode=icc.NEGATIVE_INVALID_PICK_MODE)
    overlong_b64 = build_inline_backdrop_request(
        req_id="req-inline-bad-b64",
        image_data="A" * icc.NEGATIVE_OVERLONG_BASE64_LEN,
    )
    overlong_name = build_inline_backdrop_request(
        req_id="req-inline-bad-name",
        file_name=icc.NEGATIVE_OVERLONG_FILENAME,
    )
    extra_param = build_inline_backdrop_request(req_id="req-inline-bad-param")
    extra_param["params"][extra_key] = True
    extra_top = {**build_inline_backdrop_request(req_id="req-inline-bad-top"), extra_key: "inject"}

    cases = build_hud_and_clear_negative_cases(defs, methods_path)
    cases.extend([
        ("WidgetPickBackdropAssetRequest 拒绝非法 mode", pick_req_schema, methods_path, bad_mode),
        ("WidgetPickBackdropAssetRequest 拒绝超长 imageDataBase64", pick_req_schema, methods_path, overlong_b64),
        ("WidgetPickBackdropAssetRequest 拒绝超长 fileName", pick_req_schema, methods_path, overlong_name),
        ("WidgetPickBackdropAssetParams 拒绝未声明额外字段", pick_req_schema, methods_path, extra_param),
        ("WidgetPickBackdropAssetRequest 顶层拒绝未声明额外字段", pick_req_schema, methods_path, extra_top),
    ])
    return cases
