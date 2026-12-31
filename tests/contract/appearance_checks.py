# 校验 ADR-0011 组件外观预设、模糊背景图光学参数与新增外观 RPC 的正负例契约。

from __future__ import annotations

import copy
from pathlib import Path
from typing import Any

import constants
from schema_validator import SchemaRegistry, validate_instance


# 构造完整的合法模糊背景图 WidgetAppearance 样本配置。
def build_valid_frosted_photo_appearance() -> dict[str, Any]:
    return {
        "preset": "frosted_photo",
        "backdrop": {
            "kind": "image",
            "image": {
                "source": "ai_generated",
                "assetRef": constants.APPEARANCE_SAMPLE_ASSET_REF,
                "focalPoint": {"x": 50, "y": 50},
                "blurRadiusPx": constants.APPEARANCE_SAMPLE_BLUR_PX,
                "opacity": constants.APPEARANCE_SAMPLE_OPACITY,
                "scrimStrength": "auto",
                "scrimOpacityFloor": constants.APPEARANCE_SAMPLE_SCRIM_FLOOR,
                "vignette": constants.APPEARANCE_SAMPLE_VIGNETTE,
                "dominantColor": constants.APPEARANCE_SAMPLE_DOMINANT_HEX,
                "avgLuminance": constants.APPEARANCE_SAMPLE_AVG_LUMINANCE,
                "p90Luminance": constants.APPEARANCE_SAMPLE_P90_LUMINANCE,
                "prompt": constants.APPEARANCE_SAMPLE_PROMPT,
            },
        },
        "inkMode": "auto",
        "accentOverride": constants.APPEARANCE_SAMPLE_ACCENT_HEX,
        "surfaceOpacity": 1.0,
        "borderStyle": "specular",
        "cornerStyle": "default",
        "density": "comfortable",
        "decorations": {
            "showEyebrow": True,
            "topAccentBar": False,
            "grainOverlay": True,
            "cursorSpecular": True,
        },
    }


# 构造全部 7 套预设及模糊背景图、极光网格与外观 RPC 的正例校验。
def validate_appearance_positive_cases(
    registry: SchemaRegistry,
    repo_root: Path,
    fixture: dict[str, Any],
) -> list[str]:
    errors: list[str] = []
    widget_path = repo_root / constants.WIDGET_SPEC_SCHEMA
    methods_path = repo_root / constants.METHODS_SCHEMA
    widget_defs = registry.load(widget_path)[constants.DEFS_KEY]
    methods_doc = registry.load(methods_path)
    appearance_schema = widget_defs[constants.DEF_WIDGET_APPEARANCE]
    widget_schema = widget_defs[constants.DEF_WIDGET_INSTANCE]

    declared_presets = tuple(widget_defs[constants.DEF_WIDGET_STYLE_PRESET]["enum"])
    if declared_presets != constants.EXPECTED_WIDGET_STYLE_PRESETS:
        errors.append(f"WidgetStylePreset 枚举与预期 7 套预设不一致: {declared_presets}")

    for preset in constants.EXPECTED_WIDGET_STYLE_PRESETS:
        sample = {"preset": preset}
        errors.extend(validate_instance(registry, appearance_schema, widget_path, sample, f"WidgetAppearance({preset})"))

    frosted = build_valid_frosted_photo_appearance()
    errors.extend(validate_instance(registry, appearance_schema, widget_path, frosted, "WidgetAppearance(frosted_photo_full)"))

    aurora = {
        "preset": "aurora_mesh",
        "backdrop": {
            "kind": "mesh",
            "mesh": {"colors": constants.APPEARANCE_SAMPLE_MESH_COLORS, "angleDeg": 135, "intensity": 0.72},
        },
    }
    errors.extend(validate_instance(registry, appearance_schema, widget_path, aurora, "WidgetAppearance(aurora_mesh)"))

    styled_widget = copy.deepcopy(fixture["widgets"][0])
    styled_widget["appearance"] = frosted
    errors.extend(validate_instance(registry, widget_schema, widget_path, styled_widget, "WidgetInstance(with_appearance)"))

    rpc_requests = [
        (
            "widget.updateAppearance",
            {
                "kind": "request",
                "id": "req-app-1",
                "method": "widget.updateAppearance",
                "params": {"widgetId": styled_widget["id"], "appearance": frosted, "applyToAll": False, "setAsDefault": True},
            },
        ),
        (
            "widget.pickBackdropAsset(file_picker)",
            {
                "kind": "request",
                "id": "req-app-2",
                "method": "widget.pickBackdropAsset",
                "params": {"widgetId": styled_widget["id"], "mode": "file_picker", "blurRadiusPx": constants.APPEARANCE_SAMPLE_BLUR_PX},
            },
        ),
        (
            "widget.pickBackdropAsset(ai_generate)",
            {
                "kind": "request",
                "id": "req-app-3",
                "method": "widget.pickBackdropAsset",
                "params": {"widgetId": styled_widget["id"], "mode": "ai_generate", "prompt": constants.APPEARANCE_SAMPLE_PROMPT},
            },
        ),
    ]
    for label, req in rpc_requests:
        errors.extend(validate_instance(registry, methods_doc, methods_path, req, label))
    return errors


# 构造拒绝越界护盾下限、越界模糊半径、过低不透明度、极光色团越界与多余字段的安全负例。
def build_appearance_negative_cases(
    registry: SchemaRegistry,
    repo_root: Path,
) -> list[tuple[str, dict[str, Any], Path, dict[str, Any]]]:
    widget_path = repo_root / constants.WIDGET_SPEC_SCHEMA
    appearance_schema = registry.load(widget_path)[constants.DEFS_KEY][constants.DEF_WIDGET_APPEARANCE]

    low_scrim = build_valid_frosted_photo_appearance()
    low_scrim["backdrop"]["image"]["scrimOpacityFloor"] = constants.NEGATIVE_SCRIM_OPACITY_FLOOR_TOO_LOW

    high_blur = build_valid_frosted_photo_appearance()
    high_blur["backdrop"]["image"]["blurRadiusPx"] = constants.NEGATIVE_BLUR_RADIUS_OVER_MAX

    low_opacity = build_valid_frosted_photo_appearance()
    low_opacity["backdrop"]["image"]["opacity"] = constants.NEGATIVE_OPACITY_TOO_LOW

    mesh_too_few = {
        "preset": "aurora_mesh",
        "backdrop": {"kind": "mesh", "mesh": {"colors": constants.NEGATIVE_MESH_TOO_FEW_COLORS}},
    }
    mesh_too_many = {
        "preset": "aurora_mesh",
        "backdrop": {"kind": "mesh", "mesh": {"colors": constants.NEGATIVE_MESH_TOO_MANY_COLORS}},
    }
    extra_top_field = {
        **build_valid_frosted_photo_appearance(),
        constants.NEGATIVE_EXTRA_FIELD_KEY: True,
    }
    extra_image_field = build_valid_frosted_photo_appearance()
    extra_image_field["backdrop"]["image"][constants.NEGATIVE_EXTRA_FIELD_KEY] = "inject"

    return [
        ("WidgetAppearance 拒绝 scrimOpacityFloor < 0.20", appearance_schema, widget_path, low_scrim),
        ("WidgetAppearance 拒绝 blurRadiusPx > 40", appearance_schema, widget_path, high_blur),
        ("WidgetAppearance 拒绝 opacity < 0.25", appearance_schema, widget_path, low_opacity),
        ("WidgetAppearance 拒绝 mesh.colors 少于 2 色", appearance_schema, widget_path, mesh_too_few),
        ("WidgetAppearance 拒绝 mesh.colors 超过 3 色", appearance_schema, widget_path, mesh_too_many),
        ("WidgetAppearance 顶层拒绝未声明多余字段", appearance_schema, widget_path, extra_top_field),
        ("WidgetBackdropImageConfig 拒绝未声明多余字段", appearance_schema, widget_path, extra_image_field),
    ]
