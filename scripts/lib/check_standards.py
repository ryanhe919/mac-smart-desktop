# 巡检仓库源码注释、文件行数、跨层依赖、生产日志与压测隔离规范。

from __future__ import annotations

from pathlib import Path
import re
import sys

from body_checks import (
    Violation,
    check_python_body_comments,
    check_swift_body_comments,
    check_ts_body_comments,
)
import constants
from cstyle_lexer import CStyleLexer, mask_non_code


# 收集仓库内所有需纳入巡检的源码文件路径。
def collect_source_files(repo_root: Path) -> list[Path]:
    return [
        path
        for path in sorted(repo_root.rglob("*"))
        if path.is_file()
        and not any(part in constants.IGNORED_DIR_NAMES for part in path.parts)
        and path.suffix in constants.SOURCE_EXTENSIONS
    ]


# 校验单个源码文件开头是否存在合法的一句功能注释。
def check_header_comment(rel_path: str, suffix: str, lines: list[str]) -> list[Violation]:
    index = next((idx for idx, line in enumerate(lines) if line.strip()), len(lines))
    if suffix == constants.PYTHON_EXTENSION:
        index = skip_python_preamble(lines, index)
    if index >= len(lines):
        return [Violation(constants.RULE_HEADER_COMMENT, rel_path, 1, "文件为空或缺少文件头功能注释")]
    if is_valid_header_line(suffix, lines[index].strip()):
        return []
    return [Violation(constants.RULE_HEADER_COMMENT, rel_path, index + 1, "文件开头缺少一句功能注释")]


# 跳过 Python 文件头部的解释器与编码声明行。
def skip_python_preamble(lines: list[str], start_index: int) -> int:
    index = start_index
    if index < len(lines) and lines[index].startswith("#!"):
        index += 1
    while index < len(lines) and not lines[index].strip():
        index += 1
    if index < len(lines) and re.match(constants.PYTHON_ENCODING_PATTERN, lines[index].strip()):
        index += 1
    while index < len(lines) and not lines[index].strip():
        index += 1
    return index


# 判断首条有效源码行是否为合法的文件头功能注释。
def is_valid_header_line(suffix: str, stripped: str) -> bool:
    if suffix == constants.PYTHON_EXTENSION:
        if stripped.startswith("#") and not stripped.startswith("#!"):
            return bool(stripped.lstrip("#").strip())
        return stripped.startswith('"""') or stripped.startswith("'''")
    if any(stripped.startswith(prefix) for prefix in constants.DIRECTIVE_COMMENT_PREFIXES):
        return False
    if stripped.startswith("//"):
        return bool(stripped.lstrip("/").strip())
    if stripped.startswith("/*"):
        return bool(stripped.removeprefix("/*").removesuffix("*/").strip())
    return False


# 按统一规则表校验分层依赖禁令与生产日志禁令。
def check_layer_and_logs(rel_path: str, suffix: str, masked_code: str) -> list[Violation]:
    violations: list[Violation] = []
    for prefix, exclude, extensions, pattern, rule, message in constants.LAYER_AND_LOG_RULES:
        if not rel_path.startswith(prefix) or (exclude and rel_path.startswith(exclude)) or suffix not in extensions:
            continue
        regex = re.compile(pattern)
        for line_no, line in enumerate(masked_code.splitlines(), start=1):
            if regex.search(line):
                violations.append(Violation(rule, rel_path, line_no, message))
    return violations


# 校验日常测试脚本与 CI 配置严守压力测试隔离红线。
def check_stress_isolation(repo_root: Path) -> list[Violation]:
    violations: list[Violation] = []
    for rel_path in constants.STRESS_GUARD_FILES:
        file_path = repo_root / rel_path
        if not file_path.is_file():
            if rel_path in constants.STRESS_REQUIRED_FILES:
                violations.append(Violation(constants.RULE_STRESS_ISOLATION, rel_path, 1, "缺少压测隔离关键流程文件"))
            continue
        for line_no, line in enumerate(file_path.read_text(encoding="utf-8").splitlines(), start=1):
            executable = line.split("#", 1)[0]
            if any(token in executable for token in constants.STRESS_FORBIDDEN_TOKENS):
                violations.append(Violation(constants.RULE_STRESS_ISOLATION, rel_path, line_no, "日常测试或默认 CI 严禁触发压力测试"))
    violations.extend(check_stress_workflow_trigger(repo_root))
    return violations


# 校验手动压测工作流仅配置 workflow_dispatch 触发事件。
def check_stress_workflow_trigger(repo_root: Path) -> list[Violation]:
    workflow_path = repo_root / constants.STRESS_WORKFLOW_FILE
    if not workflow_path.is_file():
        return []
    lines = workflow_path.read_text(encoding="utf-8").splitlines()
    on_line, triggers = extract_workflow_triggers(lines)
    if triggers != [constants.STRESS_ALLOWED_TRIGGER]:
        return [
            Violation(
                constants.RULE_STRESS_ISOLATION,
                constants.STRESS_WORKFLOW_FILE,
                on_line,
                "stress-manual.yml 仅允许配置 workflow_dispatch 手动触发",
            )
        ]
    return []


# 解析 GitHub Actions 工作流文件顶层 on 节点声明的所有触发事件名。
def extract_workflow_triggers(lines: list[str]) -> tuple[int, list[str]]:
    on_regex = re.compile(constants.WORKFLOW_ON_PATTERN)
    for idx, raw_line in enumerate(lines):
        match = on_regex.match(raw_line)
        if not match:
            continue
        inline_val = match.group(1).split("#", 1)[0].strip()
        if inline_val:
            return idx + 1, parse_inline_triggers(inline_val)
        return idx + 1, parse_block_triggers(lines, idx + 1)
    return 1, []


# 解析单行标量或行内数组形式的 GitHub Actions 触发器配置。
def parse_inline_triggers(inline_val: str) -> list[str]:
    if inline_val.startswith("[") and inline_val.endswith("]"):
        items = [part.strip().strip("\"'") for part in inline_val[1:-1].split(",")]
        return [item for item in items if item]
    cleaned = inline_val.strip("\"'")
    return [cleaned] if cleaned else []


# 解析块级映射或块级列表形式的 GitHub Actions 触发器配置。
def parse_block_triggers(lines: list[str], start_idx: int) -> list[str]:
    triggers: list[str] = []
    child_indent: int | None = None
    for raw_line in lines[start_idx:]:
        code = raw_line.split("#", 1)[0].rstrip()
        if not code.strip():
            continue
        indent = len(code) - len(code.lstrip(" "))
        if indent == 0:
            break
        if child_indent is None:
            child_indent = indent
        if indent != child_indent:
            continue
        stripped = code.strip()
        if stripped.startswith("-"):
            triggers.append(stripped[1:].strip().strip("\"'"))
        elif ":" in stripped:
            triggers.append(stripped.split(":", 1)[0].strip().strip("\"'"))
    return [item for item in triggers if item]


# 对单个源码文件执行全量规范检查。
def inspect_source_file(repo_root: Path, file_path: Path) -> list[Violation]:
    rel_path = file_path.relative_to(repo_root).as_posix()
    source = file_path.read_text(encoding="utf-8")
    lines = source.splitlines()
    suffix = file_path.suffix
    violations = check_header_comment(rel_path, suffix, lines)
    if len(lines) > constants.MAX_FILE_LINES:
        violations.append(Violation(constants.RULE_FILE_LENGTH, rel_path, len(lines), f"文件行数 {len(lines)} 超过硬上限 {constants.MAX_FILE_LINES}"))
    if suffix == constants.PYTHON_EXTENSION:
        return violations + check_python_body_comments(rel_path, source)
    is_swift = suffix == constants.SWIFT_EXTENSION
    tokens = CStyleLexer(source, is_swift=is_swift).tokenize()
    body_violations = check_swift_body_comments(rel_path, tokens) if is_swift else check_ts_body_comments(rel_path, tokens)
    return violations + body_violations + check_layer_and_logs(rel_path, suffix, mask_non_code(source, tokens))


# 运行全仓库规范巡检并输出结果摘要。
def run_checks(repo_root: Path) -> int:
    source_files = collect_source_files(repo_root)
    violations: list[Violation] = []
    for file_path in source_files:
        violations.extend(inspect_source_file(repo_root, file_path))
    violations.extend(check_stress_isolation(repo_root))
    if violations:
        for item in violations:
            print(f"[{item.rule}] {item.path}:{item.line} - {item.message}")
        print(f"规范巡检失败：共检查 {len(source_files)} 个源码文件，发现 {len(violations)} 处违规。")
        return constants.EXIT_VIOLATION
    print(f"规范巡检通过：共检查 {len(source_files)} 个源码文件及压测隔离配置，发现 0 处违规。")
    return constants.EXIT_OK


# 作为命令行入口解析仓库根目录并执行规范巡检。
def main() -> int:
    repo_root = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path(__file__).resolve().parents[2]
    return run_checks(repo_root)


if __name__ == "__main__":
    sys.exit(main())
