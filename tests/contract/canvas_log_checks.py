# 校验 canvas.reportLog 请求与响应契约的正向边界样本及非法字段拦截负例。

from __future__ import annotations

from pathlib import Path
from typing import Any

import constants
from schema_validator import SchemaRegistry, validate_instance


# 构造单条合法的 canvas.reportLog RPC 请求封包样本。
def build_valid_canvas_report_log_request(
    level: str = "error",
    detail: Any = constants.CANVAS_LOG_SAMPLE_DETAIL,
    include_detail: bool = True,
) -> dict[str, Any]:
    params: dict[str, Any] = {
        "level": level,
        "scope": constants.CANVAS_LOG_SAMPLE_SCOPE,
        "message": constants.CANVAS_LOG_SAMPLE_MESSAGE,
    }
    if include_detail:
        params["detail"] = detail
    return {
        "kind": "request",
        "id": f"req-log-{level}",
        "method": "canvas.reportLog",
        "params": params,
    }


# 校验 CanvasReportLogRequest 与 CanvasReportLogResult 全部合法正向契约样本。
def validate_canvas_report_log_positive_cases(
    registry: SchemaRegistry,
    repo_root: Path,
) -> list[str]:
    errors: list[str] = []
    methods_path = repo_root / constants.METHODS_SCHEMA
    methods_doc = registry.load(methods_path)
    defs = methods_doc[constants.DEFS_KEY]
    req_schema = defs[constants.DEF_CANVAS_REPORT_LOG_REQUEST]
    res_schema = defs[constants.DEF_CANVAS_REPORT_LOG_RESULT]

    for level in constants.CANVAS_LOG_VALID_LEVELS:
        req = build_valid_canvas_report_log_request(level=level)
        errors.extend(validate_instance(registry, req_schema, methods_path, req, f"CanvasReportLogRequest({level})"))
        errors.extend(validate_instance(registry, methods_doc, methods_path, req, f"BridgeMethods(canvas.reportLog/{level})"))

    omitted_detail = build_valid_canvas_report_log_request(level="warn", include_detail=False)
    null_detail = build_valid_canvas_report_log_request(level="info", detail=None, include_detail=True)
    errors.extend(validate_instance(registry, req_schema, methods_path, omitted_detail, "CanvasReportLogRequest(no_detail)"))
    errors.extend(validate_instance(registry, req_schema, methods_path, null_detail, "CanvasReportLogRequest(null_detail)"))

    for recorded in (True, False):
        res = {"recorded": recorded}
        errors.extend(validate_instance(registry, res_schema, methods_path, res, f"CanvasReportLogResult({recorded})"))
    return errors


# 构造 CanvasReportLogRequest 与 CanvasReportLogResult 的非法级别、越界长度与多余字段安全负例。
def build_canvas_report_log_negative_cases(
    registry: SchemaRegistry,
    repo_root: Path,
) -> list[tuple[str, dict[str, Any], Path, dict[str, Any]]]:
    methods_path = repo_root / constants.METHODS_SCHEMA
    defs = registry.load(methods_path)[constants.DEFS_KEY]
    req_schema = defs[constants.DEF_CANVAS_REPORT_LOG_REQUEST]
    res_schema = defs[constants.DEF_CANVAS_REPORT_LOG_RESULT]

    bad_level = build_valid_canvas_report_log_request(level=constants.NEGATIVE_CANVAS_LOG_LEVEL)
    empty_scope = build_valid_canvas_report_log_request()
    empty_scope["params"]["scope"] = ""
    overlong_scope = build_valid_canvas_report_log_request()
    overlong_scope["params"]["scope"] = constants.NEGATIVE_CANVAS_LOG_OVERLONG_SCOPE
    empty_message = build_valid_canvas_report_log_request()
    empty_message["params"]["message"] = ""
    overlong_message = build_valid_canvas_report_log_request()
    overlong_message["params"]["message"] = constants.NEGATIVE_CANVAS_LOG_OVERLONG_MESSAGE
    overlong_detail = build_valid_canvas_report_log_request(detail=constants.NEGATIVE_CANVAS_LOG_OVERLONG_DETAIL)
    extra_param_field = build_valid_canvas_report_log_request()
    extra_param_field["params"][constants.NEGATIVE_EXTRA_FIELD_KEY] = True
    extra_req_field = {
        **build_valid_canvas_report_log_request(),
        constants.NEGATIVE_EXTRA_FIELD_KEY: "inject",
    }

    return [
        ("CanvasReportLogRequest 拒绝非法日志级别", req_schema, methods_path, bad_level),
        ("CanvasReportLogRequest 拒绝空 scope", req_schema, methods_path, empty_scope),
        ("CanvasReportLogRequest 拒绝超长 scope", req_schema, methods_path, overlong_scope),
        ("CanvasReportLogRequest 拒绝空 message", req_schema, methods_path, empty_message),
        ("CanvasReportLogRequest 拒绝超长 message", req_schema, methods_path, overlong_message),
        ("CanvasReportLogRequest 拒绝超长 detail", req_schema, methods_path, overlong_detail),
        ("CanvasReportLogParams 拒绝未声明多余字段", req_schema, methods_path, extra_param_field),
        ("CanvasReportLogRequest 顶层拒绝未声明多余字段", req_schema, methods_path, extra_req_field),
        ("CanvasReportLogResult 拒绝缺失 recorded 字段", res_schema, methods_path, {}),
        ("CanvasReportLogResult 拒绝非布尔 recorded 字段", res_schema, methods_path, {"recorded": "true"}),
        (
            "CanvasReportLogResult 拒绝未声明多余字段",
            res_schema,
            methods_path,
            {"recorded": True, constants.NEGATIVE_EXTRA_FIELD_KEY: 1},
        ),
    ]
