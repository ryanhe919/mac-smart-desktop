# 提供 SmartDesktop 统一小组件与 Rust 插件脚手架生成及静态校验命令行入口。

from __future__ import annotations

import argparse
from dataclasses import dataclass
import json
from pathlib import Path
import re
import sys

import widget_scaffold_constants as cfg
from widget_scaffold_templates import render_scaffold_files


# 表示单条脚手架校验违规项。
@dataclass(frozen=True)
class ValidationIssue:
    code: str
    message: str


# 判断值是否为严格整数而非布尔值。
def is_strict_int(value: object) -> bool:
    return isinstance(value, int) and not isinstance(value, bool)


# 判断值是否为无重复元素的字符串列表。
def is_unique_str_list(value: object) -> bool:
    return isinstance(value, list) and all(isinstance(item, str) for item in value) and len(value) == len(set(value))


# 校验并规范化命令行传入的信号主题参数。
def resolve_cli_topic(cli_kind: str, widget_id: str, raw_topic: str | None) -> tuple[str | None, str | None]:
    if cli_kind == cfg.CLI_KIND_RUST_PLUGIN:
        if not raw_topic:
            return f"plugin.{widget_id}.{cfg.DEFAULT_METRIC_NAME}", None
        candidate = raw_topic if raw_topic.startswith("plugin.") else f"plugin.{widget_id}.{raw_topic}"
        prefix = f"plugin.{widget_id}."
        if not candidate.startswith(prefix) or not re.match(cfg.PLUGIN_TOPIC_PATTERN, candidate):
            return None, f"Rust 插件主题 '{raw_topic}' 非法，须满足 plugin.{widget_id}.<metric>"
        if not (cfg.PLUGIN_TOPIC_MIN_LEN <= len(candidate) <= cfg.PLUGIN_TOPIC_MAX_LEN):
            return None, f"Rust 插件主题长度须在 {cfg.PLUGIN_TOPIC_MIN_LEN}..{cfg.PLUGIN_TOPIC_MAX_LEN} 之间"
        return candidate, None
    if not raw_topic:
        return cfg.DEFAULT_SIGNAL_TOPIC, None
    if raw_topic not in cfg.ALLOWED_SIGNAL_TOPICS:
        allowed = ", ".join(sorted(cfg.ALLOWED_SIGNAL_TOPICS))
        return None, f"信号主题 '{raw_topic}' 不在内置白名单中（允许：{allowed}）"
    return raw_topic, None


# 校验 capabilities 声明是否满足白名单与禁令闭环约束。
def validate_capabilities(capabilities: object) -> list[ValidationIssue]:
    if not isinstance(capabilities, dict):
        return [ValidationIssue(cfg.ERR_CAPABILITIES, "capabilities 必须为 JSON 对象")]
    issues: list[ValidationIssue] = []
    unknown = sorted(set(capabilities.keys()) - cfg.CAPABILITIES_ALLOWED_KEYS)
    if unknown:
        issues.append(ValidationIssue(cfg.ERR_CAPABILITIES, f"capabilities 包含未定义字段: {', '.join(unknown)}"))
    missing = [key for key in cfg.CAPABILITIES_REQUIRED_KEYS if key not in capabilities]
    if missing:
        issues.append(ValidationIssue(cfg.ERR_CAPABILITIES, f"capabilities 缺少必填字段: {', '.join(missing)}"))
    subs = capabilities.get("subscriptions")
    if not is_unique_str_list(subs) or any(item not in cfg.ALLOWED_SIGNAL_TOPICS for item in subs):
        issues.append(ValidationIssue(cfg.ERR_CAPABILITIES, "capabilities.subscriptions 必须为无重复的合法内置 SignalTopic 列表"))
    actions = capabilities.get("actions")
    if not is_unique_str_list(actions):
        issues.append(ValidationIssue(cfg.ERR_CAPABILITIES, "capabilities.actions 必须为无重复字符串列表"))
    else:
        if cfg.FORBIDDEN_ACTION_RUN_SHELL in actions:
            issues.append(ValidationIssue(cfg.ERR_CAPABILITIES, "capabilities.actions 严禁声明 run_shell"))
        invalid_actions = [item for item in actions if item not in cfg.ALLOWED_SAFE_ACTIONS and item != cfg.FORBIDDEN_ACTION_RUN_SHELL]
        if invalid_actions:
            issues.append(ValidationIssue(cfg.ERR_CAPABILITIES, f"capabilities.actions 包含未授权动作: {', '.join(invalid_actions)}"))
    if not isinstance(capabilities.get("storage"), bool):
        issues.append(ValidationIssue(cfg.ERR_CAPABILITIES, "capabilities.storage 必须为布尔值"))
    if "pluginSubscriptions" in capabilities:
        plugin_subs = capabilities["pluginSubscriptions"]
        if not is_unique_str_list(plugin_subs) or any(
            not re.match(cfg.PLUGIN_TOPIC_PATTERN, item)
            or not (cfg.PLUGIN_TOPIC_MIN_LEN <= len(item) <= cfg.PLUGIN_TOPIC_MAX_LEN)
            for item in plugin_subs
        ):
            issues.append(ValidationIssue(cfg.ERR_CAPABILITIES, "capabilities.pluginSubscriptions 存在非法插件主题"))
    if "pluginCommands" in capabilities:
        plugin_cmds = capabilities["pluginCommands"]
        if not is_unique_str_list(plugin_cmds) or any(not re.match(cfg.PLUGIN_COMMAND_PATTERN, item) for item in plugin_cmds):
            issues.append(ValidationIssue(cfg.ERR_CAPABILITIES, "capabilities.pluginCommands 存在非法指令名"))
    return issues


# 校验 scaffold.json 顶层字段是否满足 widget-scaffold.schema.json 约束。
def validate_scaffold_spec(spec: dict[str, object]) -> list[ValidationIssue]:
    issues: list[ValidationIssue] = []
    unknown = sorted(set(spec.keys()) - cfg.SCAFFOLD_ALLOWED_KEYS)
    if unknown:
        issues.append(ValidationIssue(cfg.ERR_SCAFFOLD_SCHEMA, f"scaffold.json 包含未定义顶层字段: {', '.join(unknown)}"))
    missing = [key for key in cfg.SCAFFOLD_REQUIRED_KEYS if key not in spec]
    if missing:
        issues.append(ValidationIssue(cfg.ERR_SCAFFOLD_SCHEMA, f"scaffold.json 缺少必填字段: {', '.join(missing)}"))
    if not is_strict_int(spec.get("scaffoldVersion")) or spec.get("scaffoldVersion") != cfg.SCAFFOLD_VERSION:
        issues.append(ValidationIssue(cfg.ERR_SCAFFOLD_SCHEMA, f"scaffoldVersion 必须等于整数 {cfg.SCAFFOLD_VERSION}"))
    kind = spec.get("kind")
    if not isinstance(kind, str) or kind not in cfg.ALLOWED_SCHEMA_KINDS:
        issues.append(ValidationIssue(cfg.ERR_SCAFFOLD_SCHEMA, "kind 必须为 sandbox、rust_plugin 或 schema"))
    widget_id = spec.get("id")
    if not isinstance(widget_id, str) or not re.match(cfg.WIDGET_ID_PATTERN, widget_id):
        issues.append(ValidationIssue(cfg.ERR_SCAFFOLD_SCHEMA, f"id 必须匹配正则 {cfg.WIDGET_ID_PATTERN}"))
    title = spec.get("title")
    if not isinstance(title, str) or not (cfg.TITLE_MIN_LEN <= len(title) <= cfg.TITLE_MAX_LEN):
        issues.append(ValidationIssue(cfg.ERR_SCAFFOLD_SCHEMA, f"title 长度须在 {cfg.TITLE_MIN_LEN}..{cfg.TITLE_MAX_LEN} 之间"))
    if spec.get("sizeHint") not in cfg.ALLOWED_SIZE_SET:
        issues.append(ValidationIssue(cfg.ERR_SCAFFOLD_SCHEMA, "sizeHint 必须为 S、M、L 或 XL"))
    storage_ver = spec.get("storageSchemaVersion")
    if not is_strict_int(storage_ver) or storage_ver < cfg.STORAGE_SCHEMA_VERSION:
        issues.append(ValidationIssue(cfg.ERR_SCAFFOLD_SCHEMA, "storageSchemaVersion 必须为 >= 1 的整数"))
    slots = spec.get("layoutSlots")
    if not is_unique_str_list(slots) or len(slots) == 0:
        issues.append(ValidationIssue(cfg.ERR_SCAFFOLD_SCHEMA, "layoutSlots 必须为非空且无重复的字符串列表"))
    else:
        invalid_slots = [slot for slot in slots if slot not in cfg.CANONICAL_SLOT_SET]
        if invalid_slots:
            issues.append(ValidationIssue(cfg.ERR_SCAFFOLD_SCHEMA, f"layoutSlots 包含非标准槽位类: {', '.join(invalid_slots)}"))
    issues.extend(validate_capabilities(spec.get("capabilities")))
    if kind != cfg.SCHEMA_KIND_RUST_PLUGIN and "plugin" in spec:
        issues.append(ValidationIssue(cfg.ERR_PLUGIN_CONTRACT, f"kind 为 {kind} 时禁止声明 plugin 字段"))
    return issues


# 校验 plugin.permissions 对象结构与边界约束。
def validate_plugin_permissions(permissions: object) -> list[ValidationIssue]:
    if not isinstance(permissions, dict):
        return [ValidationIssue(cfg.ERR_PLUGIN_CONTRACT, "plugin.permissions 必须为 JSON 对象")]
    issues: list[ValidationIssue] = []
    unknown = sorted(set(permissions.keys()) - cfg.PLUGIN_PERMISSIONS_ALLOWED_KEYS)
    if unknown:
        issues.append(ValidationIssue(cfg.ERR_PLUGIN_CONTRACT, f"plugin.permissions 包含未定义字段: {', '.join(unknown)}"))
    missing = [key for key in cfg.PLUGIN_PERMISSIONS_REQUIRED_KEYS if key not in permissions]
    if missing:
        issues.append(ValidationIssue(cfg.ERR_PLUGIN_CONTRACT, f"plugin.permissions 缺少必填字段: {', '.join(missing)}"))
    for bool_key in ("readSystemMetrics", "networkLocalhost", "spawnSubprocess"):
        if bool_key in permissions and not isinstance(permissions[bool_key], bool):
            issues.append(ValidationIssue(cfg.ERR_PLUGIN_CONTRACT, f"plugin.permissions.{bool_key} 必须为布尔值"))
    fs_paths = permissions.get("readFilesystemPaths")
    if not is_unique_str_list(fs_paths) or len(fs_paths) > cfg.PLUGIN_FS_PATHS_MAX_ITEMS or any(
        not (1 <= len(item) <= cfg.PLUGIN_FS_PATH_MAX_LEN) for item in fs_paths
    ):
        issues.append(ValidationIssue(cfg.ERR_PLUGIN_CONTRACT, "plugin.permissions.readFilesystemPaths 格式或数量非法"))
    return issues


# 校验 widget.html 槽位标记、安全 API 禁令、单层模糊红线与无文档壳约束。
def validate_widget_html(target_dir: Path, kind: object) -> list[ValidationIssue]:
    html_path = target_dir / cfg.FILE_WIDGET_HTML
    if not html_path.is_file():
        if kind in (cfg.SCHEMA_KIND_SANDBOX, cfg.SCHEMA_KIND_RUST_PLUGIN):
            return [ValidationIssue(cfg.ERR_HTML_MISSING, f"缺少必填前端文件 {cfg.FILE_WIDGET_HTML}")]
        return []
    content = html_path.read_text(encoding="utf-8")
    issues: list[ValidationIssue] = []
    for marker, message in cfg.HTML_REQUIRED_MARKERS:
        if marker not in content:
            issues.append(ValidationIssue(cfg.ERR_HTML_CONTRACT, message))
    for pattern, message in cfg.HTML_FORBIDDEN_API_PATTERNS:
        if re.search(pattern, content):
            issues.append(ValidationIssue(cfg.ERR_HTML_SECURITY, message))
    if re.search(cfg.HTML_DOCUMENT_SHELL_PATTERN, content):
        issues.append(ValidationIssue(cfg.ERR_HTML_SHELL, "widget.html 禁止包含 <!DOCTYPE>、<html> 或 <body> 文档壳标签"))
    for match in re.finditer(cfg.HTML_BACKDROP_FILTER_PATTERN, content):
        raw_val = match.group(1).strip().lower()
        normalized = raw_val.removesuffix(cfg.CSS_IMPORTANT_SUFFIX).strip()
        if normalized != cfg.CSS_BACKDROP_NONE:
            issues.append(ValidationIssue(cfg.ERR_HTML_BACKDROP, f"widget.html 禁止声明非 none 的 backdrop-filter: {match.group(1).strip()}"))
    return issues


# 校验 Rust 插件的 plugin 声明闭环、manifest.json 与 src/main.rs 安全契约。
def validate_rust_plugin(target_dir: Path, spec: dict[str, object]) -> list[ValidationIssue]:
    issues: list[ValidationIssue] = []
    plugin = spec.get("plugin")
    if not isinstance(plugin, dict):
        issues.append(ValidationIssue(cfg.ERR_PLUGIN_CONTRACT, "kind 为 rust_plugin 时 scaffold.json 必须包含 plugin 对象"))
    else:
        unknown = sorted(set(plugin.keys()) - cfg.PLUGIN_ALLOWED_KEYS)
        if unknown:
            issues.append(ValidationIssue(cfg.ERR_PLUGIN_CONTRACT, f"plugin 块包含未定义字段: {', '.join(unknown)}"))
        missing = [key for key in cfg.PLUGIN_REQUIRED_KEYS if key not in plugin]
        if missing:
            issues.append(ValidationIssue(cfg.ERR_PLUGIN_CONTRACT, f"plugin 块缺少必填字段: {', '.join(missing)}"))
        plugin_id = plugin.get("pluginId")
        if not isinstance(plugin_id, str) or not re.match(cfg.WIDGET_ID_PATTERN, plugin_id) or plugin_id != spec.get("id"):
            issues.append(ValidationIssue(cfg.ERR_PLUGIN_CONTRACT, "plugin.pluginId 必须合法且与 scaffold.json id 一致"))
        interval_ms = plugin.get("intervalMs")
        if not is_strict_int(interval_ms) or not (cfg.MIN_PLUGIN_INTERVAL_MS <= interval_ms <= cfg.MAX_PLUGIN_INTERVAL_MS):
            issues.append(ValidationIssue(cfg.ERR_PLUGIN_CONTRACT, f"plugin.intervalMs 必须在 {cfg.MIN_PLUGIN_INTERVAL_MS}..{cfg.MAX_PLUGIN_INTERVAL_MS} 之间"))
        topics = plugin.get("topics")
        if not is_unique_str_list(topics) or len(topics) == 0 or any(
            not re.match(cfg.PLUGIN_TOPIC_PATTERN, item)
            or not (cfg.PLUGIN_TOPIC_MIN_LEN <= len(item) <= cfg.PLUGIN_TOPIC_MAX_LEN)
            or (isinstance(plugin_id, str) and not item.startswith(f"plugin.{plugin_id}."))
            for item in topics
        ):
            issues.append(ValidationIssue(cfg.ERR_PLUGIN_CONTRACT, "plugin.topics 必须为非空且归属于 plugin.<pluginId>.<metric> 的主题列表"))
        commands = plugin.get("commands")
        if not is_unique_str_list(commands) or any(not re.match(cfg.PLUGIN_COMMAND_PATTERN, item) for item in commands):
            issues.append(ValidationIssue(cfg.ERR_PLUGIN_CONTRACT, "plugin.commands 必须为无重复的合法指令名列表"))
        issues.extend(validate_plugin_permissions(plugin.get("permissions")))
        capabilities = spec.get("capabilities")
        if isinstance(capabilities, dict):
            if capabilities.get("pluginSubscriptions") != topics:
                issues.append(ValidationIssue(cfg.ERR_PLUGIN_CONTRACT, "capabilities.pluginSubscriptions 必须与 plugin.topics 完全一致"))
            if capabilities.get("pluginCommands") != commands:
                issues.append(ValidationIssue(cfg.ERR_PLUGIN_CONTRACT, "capabilities.pluginCommands 必须与 plugin.commands 完全一致"))
    issues.extend(validate_rust_files(target_dir, spec.get("id")))
    return issues


# 校验 Rust 插件目录内的 manifest.json 与 src/main.rs 存在性及源码红线。
def validate_rust_files(target_dir: Path, expected_id: object) -> list[ValidationIssue]:
    issues: list[ValidationIssue] = []
    manifest_path = target_dir / cfg.FILE_MANIFEST_JSON
    if not manifest_path.is_file():
        issues.append(ValidationIssue(cfg.ERR_RUST_MISSING, f"缺少必填插件清单文件 {cfg.FILE_MANIFEST_JSON}"))
    else:
        try:
            manifest_data = json.loads(manifest_path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as exc:
            issues.append(ValidationIssue(cfg.ERR_PLUGIN_CONTRACT, f"manifest.json 解析失败: {exc}"))
        else:
            if not isinstance(manifest_data, dict) or manifest_data.get("id") != expected_id:
                issues.append(ValidationIssue(cfg.ERR_PLUGIN_CONTRACT, "manifest.json 必须为 JSON 对象且 id 与 scaffold.json 一致"))
    main_rs_path = target_dir / cfg.FILE_RUST_MAIN
    if not main_rs_path.is_file():
        issues.append(ValidationIssue(cfg.ERR_RUST_MISSING, f"缺少必填 Rust 源码文件 {cfg.FILE_RUST_MAIN}"))
        return issues
    rust_source = main_rs_path.read_text(encoding="utf-8")
    for marker, message in cfg.RUST_REQUIRED_MARKERS:
        if marker not in rust_source:
            issues.append(ValidationIssue(cfg.ERR_RUST_CONTRACT, message))
    for pattern, message in cfg.RUST_FORBIDDEN_PATTERNS:
        if re.search(pattern, rust_source):
            issues.append(ValidationIssue(cfg.ERR_RUST_SECURITY, message))
    return issues


# 对指定小组件或 Rust 插件目录执行完整 ADR-0014 脚手架静态校验。
def validate_scaffold_dir(target_dir: Path) -> tuple[list[ValidationIssue], dict[str, object] | None]:
    if not target_dir.is_dir():
        return [ValidationIssue(cfg.ERR_DIR_MISSING, f"目录不存在: {target_dir}")], None
    scaffold_path = target_dir / cfg.FILE_SCAFFOLD_JSON
    if not scaffold_path.is_file():
        return [ValidationIssue(cfg.ERR_SCAFFOLD_MISSING, f"缺少必填契约文件 {cfg.FILE_SCAFFOLD_JSON}")], None
    try:
        spec = json.loads(scaffold_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        return [ValidationIssue(cfg.ERR_SCAFFOLD_JSON, f"scaffold.json 解析失败: {exc}")], None
    if not isinstance(spec, dict):
        return [ValidationIssue(cfg.ERR_SCAFFOLD_JSON, "scaffold.json 顶层必须为 JSON 对象")], None
    issues = validate_scaffold_spec(spec)
    issues.extend(validate_widget_html(target_dir, spec.get("kind")))
    if spec.get("kind") == cfg.SCHEMA_KIND_RUST_PLUGIN:
        issues.extend(validate_rust_plugin(target_dir, spec))
    return issues, spec


# 输出目录校验结果并返回标准进程退出码。
def report_validation(target_dir: Path) -> int:
    issues, spec = validate_scaffold_dir(target_dir)
    if issues:
        for issue in issues:
            print(f"[FAIL] [{issue.code}] {issue.message}", file=sys.stderr)
        print(f"脚手架校验失败：{target_dir} 共发现 {len(issues)} 处违规。", file=sys.stderr)
        return cfg.EXIT_ERROR
    kind_label = spec.get("kind", "unknown") if spec else "unknown"
    id_label = spec.get("id", "unknown") if spec else "unknown"
    print(f"[PASS] 脚手架校验通过：{target_dir} (kind={kind_label}, id={id_label})")
    return cfg.EXIT_OK


# 执行脚手架生成模式并自动对输出目录运行内置校验。
def run_generate(args: argparse.Namespace) -> int:
    if not args.kind or not args.id or not args.title:
        print("[ERROR] 生成模式必须同时提供 --kind、--id 与 --title 参数。", file=sys.stderr)
        return cfg.EXIT_ERROR
    if not re.match(cfg.WIDGET_ID_PATTERN, args.id):
        print(f"[ERROR] --id '{args.id}' 非法，须匹配正则 {cfg.WIDGET_ID_PATTERN}。", file=sys.stderr)
        return cfg.EXIT_ERROR
    title = args.title.strip()
    if not (cfg.TITLE_MIN_LEN <= len(title) <= cfg.TITLE_MAX_LEN):
        print(f"[ERROR] --title 长度须在 {cfg.TITLE_MIN_LEN}..{cfg.TITLE_MAX_LEN} 之间。", file=sys.stderr)
        return cfg.EXIT_ERROR
    resolved_topic, topic_error = resolve_cli_topic(args.kind, args.id, args.topic)
    if topic_error or not resolved_topic:
        print(f"[ERROR] {topic_error}", file=sys.stderr)
        return cfg.EXIT_ERROR
    out_dir = Path(args.out).expanduser().resolve() if args.out else (Path.cwd() / args.id).resolve()
    files = render_scaffold_files(args.kind, args.id, title, args.size, resolved_topic, out_dir, args.sdk_path)
    existing = [rel_path for rel_path in files if (out_dir / rel_path).exists()]
    if existing and not args.force:
        print(f"[ERROR] 目标目录已存在文件（如需覆盖请附加 --force）: {', '.join(existing)}", file=sys.stderr)
        return cfg.EXIT_ERROR
    out_dir.mkdir(parents=True, exist_ok=True)
    for rel_path, content in files.items():
        file_path = out_dir / rel_path
        file_path.parent.mkdir(parents=True, exist_ok=True)
        file_path.write_text(content, encoding="utf-8")
        print(f"[CREATED] {file_path}")
    return report_validation(out_dir)


# 构建脚手架生成与校验命令行参数解析器。
def build_arg_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="SmartDesktop ADR-0014 统一小组件与 Rust 插件脚手架生成及校验工具")
    parser.add_argument("--kind", choices=cfg.CLI_KINDS, help="生成目标类型：sandbox | rust-plugin | schema")
    parser.add_argument("--id", help="小组件或插件唯一标识（^[a-z][a-z0-9_-]{1,31}$）")
    parser.add_argument("--title", help="小组件展示标题（1..80 字符）")
    parser.add_argument("--size", choices=cfg.ALLOWED_SIZES, default=cfg.DEFAULT_SIZE, help="默认语义尺寸档位（S|M|L|XL）")
    parser.add_argument("--topic", help="订阅内置信号主题或 Rust 插件推送主题")
    parser.add_argument("--out", help="脚手架输出目录路径（默认当前目录下的 <id>）")
    parser.add_argument("--sdk-path", help="显式指定 Cargo.toml 指向的 sd-plugin-sdk 路径")
    parser.add_argument("--force", action="store_true", help="允许覆盖输出目录中已存在的同名文件")
    parser.add_argument("--validate", help="校验指定小组件或 Rust 插件目录是否符合 ADR-0014 标准")
    return parser


# 解析命令行参数并分发至校验或生成流程。
def main(argv: list[str] | None = None) -> int:
    parser = build_arg_parser()
    args = parser.parse_args(argv)
    if args.validate:
        return report_validation(Path(args.validate).expanduser().resolve())
    return run_generate(args)


if __name__ == "__main__":
    sys.exit(main())
