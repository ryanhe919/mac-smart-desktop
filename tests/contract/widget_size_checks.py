# 校验小组件 SizeHint 四档枚举与满画布任意大尺寸 GridRect 的正负例契约一致性。

from __future__ import annotations

import copy
from pathlib import Path
from typing import Any

import constants
from schema_validator import SchemaRegistry, validate_instance
import widget_size_constants as wsc


# 校验 SizeHint 接受四档枚举且 GridRect 与 WidgetInstance 接受满画布大尺寸正例。
def validate_widget_size_positive_cases(
    registry: SchemaRegistry,
    repo_root: Path,
    fixture: dict[str, Any],
) -> list[str]:
    errors: list[str] = []
    widget_path = repo_root / constants.WIDGET_SPEC_SCHEMA
    defs = registry.load(widget_path)[constants.DEFS_KEY]
    size_hint_schema = defs[wsc.DEF_SIZE_HINT]
    grid_rect_schema = defs[wsc.DEF_GRID_RECT]
    widget_schema = defs[constants.DEF_WIDGET_INSTANCE]

    declared_hints = tuple(size_hint_schema.get("enum", ()))
    if declared_hints != wsc.EXPECTED_SIZE_HINTS:
        errors.append(f"SizeHint 枚举与预期不一致: 期望 {wsc.EXPECTED_SIZE_HINTS}，实际 {declared_hints}")

    for hint in wsc.EXPECTED_SIZE_HINTS:
        errors.extend(validate_instance(registry, size_hint_schema, widget_path, hint, f"SizeHint({hint})"))

    for label, rect in (
        ("GridRect(6x4)", wsc.XL_PRESET_GRID_RECT),
        ("GridRect(8x6)", wsc.CUSTOM_LARGE_GRID_RECT),
        ("GridRect(12x8)", wsc.FULL_CANVAS_GRID_RECT),
    ):
        errors.extend(validate_instance(registry, grid_rect_schema, widget_path, rect, label))

    xl_full_widget = copy.deepcopy(fixture["widgets"][0])
    xl_full_widget["sizeHint"] = wsc.XL_SIZE_HINT
    xl_full_widget["grid"] = dict(wsc.FULL_CANVAS_GRID_RECT)
    errors.extend(validate_instance(registry, widget_schema, widget_path, xl_full_widget, "WidgetInstance(XL_12x8)"))

    xl_custom_widget = copy.deepcopy(fixture["widgets"][0])
    xl_custom_widget["sizeHint"] = wsc.XL_SIZE_HINT
    xl_custom_widget["grid"] = dict(wsc.CUSTOM_LARGE_GRID_RECT)
    errors.extend(validate_instance(registry, widget_schema, widget_path, xl_custom_widget, "WidgetInstance(XL_8x6)"))
    return errors


# 构造 SizeHint 非法档位与 GridRect 越界非正尺寸的契约安全负例清单。
def build_widget_size_negative_cases(
    registry: SchemaRegistry,
    repo_root: Path,
    fixture: dict[str, Any],
) -> list[tuple[str, dict[str, Any], Path, Any]]:
    widget_path = repo_root / constants.WIDGET_SPEC_SCHEMA
    defs = registry.load(widget_path)[constants.DEFS_KEY]
    size_hint_schema = defs[wsc.DEF_SIZE_HINT]
    grid_rect_schema = defs[wsc.DEF_GRID_RECT]
    widget_schema = defs[constants.DEF_WIDGET_INSTANCE]

    cases: list[tuple[str, dict[str, Any], Path, Any]] = []
    for bad_hint in wsc.NEGATIVE_INVALID_SIZE_HINTS:
        cases.append((f"SizeHint 拒绝非法档位 '{bad_hint}'", size_hint_schema, widget_path, bad_hint))

    bad_widget = copy.deepcopy(fixture["widgets"][0])
    bad_widget["sizeHint"] = wsc.NEGATIVE_INVALID_SIZE_HINTS[1]
    cases.append(("WidgetInstance 拒绝非法 sizeHint 档位", widget_schema, widget_path, bad_widget))
    cases.append(("GridRect 拒绝宽度为零", grid_rect_schema, widget_path, dict(wsc.NEGATIVE_ZERO_WIDTH_RECT)))
    cases.append(("GridRect 拒绝高度为零", grid_rect_schema, widget_path, dict(wsc.NEGATIVE_ZERO_HEIGHT_RECT)))
    cases.append(("GridRect 拒绝负数 x 坐标", grid_rect_schema, widget_path, dict(wsc.NEGATIVE_NEGATIVE_X_RECT)))
    return cases
