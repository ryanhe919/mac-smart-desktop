# 校验共享 JSON Schema 合法性、夹具一致性、安全红线与端到端跨文件数据流闭环。

from __future__ import annotations

import hashlib
import json
from pathlib import Path
import re
import sys
from typing import Any

import constants
from dataflow_checks import (
    validate_canvas_command_positive_cases,
    validate_dataflow_closure,
    validate_negative_contracts,
)
from preset_checks import validate_preset_contracts
from schema_validator import SchemaRegistry, validate_instance
from widget_scaffold_checks import validate_widget_scaffold_contracts


# 校验全部 8 个共享 Schema 的元数据、引用解析与内置示例。
def validate_schema_files(registry: SchemaRegistry, repo_root: Path) -> list[str]:
    errors: list[str] = []
    for rel_path in constants.ALL_SCHEMA_PATHS:
        full_path = repo_root / rel_path
        if not full_path.is_file():
            errors.append(f"缺少共享 Schema 文件: {rel_path}")
            continue
        doc = registry.load(full_path)
        if doc.get("$schema") != constants.EXPECTED_SCHEMA_DRAFT:
            errors.append(f"{rel_path}: $schema 必须为 {constants.EXPECTED_SCHEMA_DRAFT}")
        if doc.get("$id") != constants.EXPECTED_SCHEMA_IDS[rel_path]:
            errors.append(f"{rel_path}: $id 不匹配预期值 {constants.EXPECTED_SCHEMA_IDS[rel_path]}")
        errors.extend(registry.validate_all_refs(full_path))
    errors.extend(validate_theme_examples(registry, repo_root))
    return errors


# 校验主题契约 Schema 内置的 ThemeState 与 LiquidGlassTokenMap 示例。
def validate_theme_examples(registry: SchemaRegistry, repo_root: Path) -> list[str]:
    theme_path = repo_root / constants.THEME_TOKENS_SCHEMA
    defs = registry.load(theme_path)[constants.DEFS_KEY]
    errors: list[str] = []
    for def_name in (constants.DEF_THEME_STATE, constants.DEF_TOKEN_MAP):
        schema_def = defs[def_name]
        for idx, example in enumerate(schema_def.get("examples", ())):
            errors.extend(validate_instance(registry, schema_def, theme_path, example, f"{def_name}.examples[{idx}]"))
    return errors


# 对桌面权威快照夹具执行全量 Schema、网格、哈希与白名单动作校验。
def validate_snapshot_fixture(registry: SchemaRegistry, repo_root: Path) -> list[str]:
    fixture_path = repo_root / constants.SNAPSHOT_FIXTURE
    events_path = repo_root / constants.EVENTS_SCHEMA
    caps_path = repo_root / constants.CAPABILITIES_SCHEMA
    snapshot = json.loads(fixture_path.read_text(encoding="utf-8"))
    snapshot_schema = registry.load(events_path)[constants.DEFS_KEY][constants.DEF_STATE_SNAPSHOT]
    allowed_actions = set(registry.load(caps_path)[constants.DEFS_KEY][constants.DEF_ACTION_TYPE]["enum"])
    errors = validate_instance(registry, snapshot_schema, events_path, snapshot, "fixture")
    errors.extend(validate_grid_and_coverage(snapshot))
    errors.extend(validate_widgets_integrity(snapshot, allowed_actions))
    return errors


# 校验 12x8 网格边界、活跃组件零重叠与覆盖率不超上限。
def validate_grid_and_coverage(snapshot: dict[str, Any]) -> list[str]:
    errors: list[str] = []
    grid = snapshot["grid"]
    cols, rows = grid["columns"], grid["rows"]
    if cols != constants.EXPECTED_GRID_COLUMNS or rows != constants.EXPECTED_GRID_ROWS:
        errors.append(f"夹具网格尺寸必须为 {constants.EXPECTED_GRID_COLUMNS}x{constants.EXPECTED_GRID_ROWS}，实际 {cols}x{rows}")
    if grid["maxCoverageRatio"] > constants.MAX_COVERAGE_RATIO:
        errors.append(f"夹具 maxCoverageRatio={grid['maxCoverageRatio']} 超过上限 {constants.MAX_COVERAGE_RATIO}")
    occupied: dict[tuple[int, int], str] = {}
    for widget in snapshot["widgets"]:
        errors.extend(mark_widget_cells(widget, cols, rows, occupied))
    coverage = len(occupied) / (cols * rows)
    limit = min(grid["maxCoverageRatio"], constants.MAX_COVERAGE_RATIO)
    if coverage > limit:
        errors.append(f"活跃组件覆盖率 {coverage:.4f} 超过上限 {limit}")
    return errors


# 标记单个活跃组件网格占用并检测越界与重叠冲突。
def mark_widget_cells(widget: dict[str, Any], cols: int, rows: int, occupied: dict[tuple[int, int], str]) -> list[str]:
    errors: list[str] = []
    rect = widget["grid"]
    x_end, y_end = rect["x"] + rect["w"], rect["y"] + rect["h"]
    if x_end > cols or y_end > rows:
        errors.append(f"组件 {widget['id']} 网格越界: ({rect['x']},{rect['y']},{rect['w']},{rect['h']}) 超出 {cols}x{rows}")
    for cell_x in range(rect["x"], x_end):
        for cell_y in range(rect["y"], y_end):
            owner = occupied.get((cell_x, cell_y))
            if owner is not None:
                errors.append(f"组件 {widget['id']} 与 {owner} 在格子 ({cell_x},{cell_y}) 重叠")
            occupied[(cell_x, cell_y)] = widget["id"]
    return errors


# 校验全部组件唯一性、沙箱哈希一致性与安全动作权限闭合。
def validate_widgets_integrity(snapshot: dict[str, Any], allowed_actions: set[str]) -> list[str]:
    errors: list[str] = []
    all_widgets = snapshot["widgets"] + snapshot["archivedWidgets"]
    seen_ids: set[str] = set()
    for widget in all_widgets:
        wid = widget["id"]
        if wid in seen_ids:
            errors.append(f"组件 ID 重复: {wid}")
        seen_ids.add(wid)
        errors.extend(validate_widget_actions(widget, allowed_actions))
        if widget["renderMode"] == "sandbox":
            errors.extend(validate_sandbox_integrity(widget))
    return errors


# 校验单个组件的权限动作列表与模板引用动作均在白名单且未越权。
def validate_widget_actions(widget: dict[str, Any], allowed_actions: set[str]) -> list[str]:
    errors: list[str] = []
    cap_actions = set(widget["capabilities"]["actions"])
    forbidden = cap_actions & constants.FORBIDDEN_SHELL_ACTIONS
    if forbidden:
        errors.append(f"组件 {widget['id']} 声明了禁止的 Shell 动作: {sorted(forbidden)}")
    unknown = cap_actions - allowed_actions
    if unknown:
        errors.append(f"组件 {widget['id']} 声明了非白名单动作: {sorted(unknown)}")
    for used_action in collect_spec_actions(widget.get("spec")):
        if used_action not in cap_actions:
            errors.append(f"组件 {widget['id']} 规格动作 '{used_action}' 超出自身 capabilities.actions")
    return errors


# 递归提取 Schema 规格配置与积木树中声明的全部动作类型。
def collect_spec_actions(spec: Any) -> list[str]:
    if not isinstance(spec, dict):
        return []
    actions: list[str] = []
    config = spec.get("config")
    if isinstance(config, dict) and isinstance(config.get("actions"), list):
        actions.extend(item for item in config["actions"] if isinstance(item, str))
    if "root" in spec:
        actions.extend(collect_block_actions(spec["root"]))
    return actions


# 递归提取声明式积木节点中的安全动作类型。
def collect_block_actions(node: Any) -> list[str]:
    if not isinstance(node, dict):
        return []
    actions: list[str] = []
    action = node.get("action")
    if isinstance(action, dict) and isinstance(action.get("type"), str):
        actions.append(action["type"])
    for key in ("children", "items", "buttons"):
        for item in node.get(key, ()):
            actions.extend(collect_block_actions(item))
    return actions


# 校验沙箱组件的 CSP 策略、SHA-256 格式与真实 HTML 内容哈希一致。
def validate_sandbox_integrity(widget: dict[str, Any]) -> list[str]:
    errors: list[str] = []
    sandbox = widget["sandbox"]
    if sandbox["cspProfile"] != constants.EXPECTED_CSP_PROFILE:
        errors.append(f"组件 {widget['id']} cspProfile 非法: {sandbox['cspProfile']}")
    content_hash = sandbox["contentHash"]
    if re.match(constants.SHA256_HEX_PATTERN, content_hash) is None:
        errors.append(f"组件 {widget['id']} contentHash 不满足 SHA-256 格式: {content_hash}")
    expected_hash = hashlib.sha256(sandbox["html"].encode("utf-8")).hexdigest()
    if content_hash != expected_hash:
        errors.append(f"组件 {widget['id']} contentHash 与真实 HTML 哈希不一致: {content_hash} != {expected_hash}")
    return errors


# 运行全量跨端契约校验套件并返回进程退出码。
def main() -> int:
    repo_root = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else constants.REPO_ROOT
    registry = SchemaRegistry()
    errors: list[str] = []
    errors.extend(validate_schema_files(registry, repo_root))
    errors.extend(validate_snapshot_fixture(registry, repo_root))
    errors.extend(validate_canvas_command_positive_cases(registry, repo_root))
    errors.extend(validate_negative_contracts(registry, repo_root))
    errors.extend(validate_dataflow_closure(registry, repo_root))
    errors.extend(validate_preset_contracts(registry, repo_root))
    errors.extend(validate_widget_scaffold_contracts(registry, repo_root))
    if errors:
        for message in errors:
            print(f"[CONTRACT_ERROR] {message}")
        print(f"跨端契约校验失败：共发现 {len(errors)} 处问题。")
        return constants.EXIT_FAILURE
    print("[PASS] 跨端契约校验通过：8 个 Schema、3 份权威夹具、102 组正例、124 组安全负例（含 widget_scaffold_checks、助手轨迹、edit_rust_plugin_widget、preset_checks、appearance_checks、plugin_stage4_checks、widget_size_checks 与 interaction_contract_checks）与全链路数据流闭环 0 违规。")
    return constants.EXIT_OK


if __name__ == "__main__":
    sys.exit(main())
