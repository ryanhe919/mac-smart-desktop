# 解析 Vitest 与 xcrun llvm-cov 覆盖率输出并按阈值汇总 SmartDesktop 覆盖率基线。

from __future__ import annotations

from dataclasses import dataclass
import json
from pathlib import Path
import subprocess
import sys

import coverage_constants as const


# 表示单个 Swift 源码文件的区域、函数与行覆盖率原始计数。
@dataclass(frozen=True)
class SwiftFileCoverage:
    target: str
    rel_path: str
    regions_total: int
    regions_missed: int
    functions_total: int
    functions_missed: int
    lines_total: int
    lines_missed: int


# 表示聚合后的 Swift 覆盖率统计计数。
@dataclass(frozen=True)
class SwiftAggregate:
    file_count: int
    regions_total: int
    regions_missed: int
    functions_total: int
    functions_missed: int
    lines_total: int
    lines_missed: int


# 根据总数与未覆盖数计算覆盖率百分比。
def compute_pct(total: int, missed: int) -> float:
    if total <= 0:
        return const.FULL_COVERAGE_PCT
    return ((total - missed) / total) * const.FULL_COVERAGE_PCT


# 将覆盖率指标字典格式化为百分比与覆盖计数字符串。
def format_canvas_metric(metric: dict[str, object]) -> str:
    covered = int(metric.get(const.CANVAS_METRIC_COVERED_KEY, 0))
    total = int(metric.get(const.CANVAS_METRIC_TOTAL_KEY, 0))
    pct = compute_pct(total, total - covered)
    return f"{pct:6.2f}% ({covered}/{total})"


# 提取单条前端指标的浮点覆盖率数值。
def extract_canvas_pct(metric: dict[str, object]) -> float:
    covered = int(metric.get(const.CANVAS_METRIC_COVERED_KEY, 0))
    total = int(metric.get(const.CANVAS_METRIC_TOTAL_KEY, 0))
    return compute_pct(total, total - covered)


# 将前端绝对文件路径归一化为相对于 canvas 目录的 POSIX 路径。
def normalize_canvas_path(raw_path: str) -> str:
    candidate = Path(raw_path)
    try:
        return candidate.resolve().relative_to(const.CANVAS_DIR.resolve()).as_posix()
    except ValueError:
        return candidate.as_posix()


# 汇总并打印 Canvas 前端的总体覆盖率与低于 90% 的文件清单。
def report_canvas_coverage(summary_path: Path) -> int:
    if not summary_path.is_file():
        print(f"[ERROR] 未找到前端覆盖率汇总文件：{summary_path}", file=sys.stderr)
        return const.EXIT_ERROR
    payload = json.loads(summary_path.read_text(encoding="utf-8"))
    total_entry = payload.get(const.CANVAS_TOTAL_KEY, {})
    print("=== Canvas 覆盖率汇总 ===")
    print(f"  Statements : {format_canvas_metric(total_entry.get(const.CANVAS_METRIC_STATEMENTS, {}))}")
    print(f"  Branches   : {format_canvas_metric(total_entry.get(const.CANVAS_METRIC_BRANCHES, {}))}")
    print(f"  Functions  : {format_canvas_metric(total_entry.get(const.CANVAS_METRIC_FUNCTIONS, {}))}")
    print(f"  Lines      : {format_canvas_metric(total_entry.get(const.CANVAS_METRIC_LINES, {}))}")
    print_canvas_below_threshold(payload)
    return const.EXIT_OK


# 筛选并输出行、分支或函数覆盖率低于阈值的前端文件列表。
def print_canvas_below_threshold(payload: dict[str, dict[str, dict[str, object]]]) -> None:
    below: list[tuple[float, str, float, float, float, float]] = []
    for raw_path, metrics in payload.items():
        if raw_path == const.CANVAS_TOTAL_KEY:
            continue
        lines_pct = extract_canvas_pct(metrics.get(const.CANVAS_METRIC_LINES, {}))
        branches_pct = extract_canvas_pct(metrics.get(const.CANVAS_METRIC_BRANCHES, {}))
        funcs_pct = extract_canvas_pct(metrics.get(const.CANVAS_METRIC_FUNCTIONS, {}))
        stmts_pct = extract_canvas_pct(metrics.get(const.CANVAS_METRIC_STATEMENTS, {}))
        if min(lines_pct, branches_pct, funcs_pct) < const.COVERAGE_THRESHOLD_PCT:
            below.append((lines_pct, normalize_canvas_path(raw_path), stmts_pct, branches_pct, funcs_pct, lines_pct))
    below.sort(key=lambda item: (item[0], item[1]))
    print(f"\n--- Canvas 低于 {const.COVERAGE_THRESHOLD_PCT:.0f}% 覆盖率文件清单（共 {len(below)} 个） ---")
    if not below:
        print("  （无）")
        return
    print(f"  {'File':<58} {'Lines':>8} {'Branch':>8} {'Funcs':>8} {'Stmts':>8}")
    for _, rel_path, stmts_pct, branches_pct, funcs_pct, lines_pct in below:
        print(f"  {rel_path:<58} {lines_pct:7.2f}% {branches_pct:7.2f}% {funcs_pct:7.2f}% {stmts_pct:7.2f}%")


# 在 macos/.build 目录中定位最新的 default.profdata 文件。
def find_profdata(build_dir: Path) -> Path | None:
    for rel in const.SWIFT_PROFDATA_CANDIDATES:
        candidate = build_dir / rel
        if candidate.is_file():
            return candidate
    discovered = [path for path in build_dir.rglob(const.SWIFT_PROFDATA_NAME) if path.is_file()]
    if not discovered:
        return None
    return max(discovered, key=lambda item: item.stat().st_mtime)


# 在 SwiftPM 构建产物目录中收集去重后的 .xctest 可执行文件路径列表。
def find_test_binaries(build_dir: Path, profdata_path: Path) -> list[Path]:
    search_dirs = [profdata_path.parent.parent] + [build_dir / rel for rel in const.SWIFT_BIN_DIR_CANDIDATES]
    seen: set[Path] = set()
    binaries: list[Path] = []
    for directory in search_dirs:
        if not directory.is_dir():
            continue
        for bundle in sorted(directory.glob(const.XCTEST_GLOB_PATTERN)):
            binary = bundle.joinpath(*const.XCTEST_MACOS_SUBDIR, bundle.stem)
            if not binary.is_file():
                continue
            resolved = binary.resolve()
            if resolved not in seen:
                seen.add(resolved)
                binaries.append(resolved)
        if binaries:
            break
    return binaries


# 调用 xcrun llvm-cov report 生成 macos/Sources 原始文本覆盖率报告。
def invoke_llvm_cov_report(profdata_path: Path, binaries: list[Path]) -> tuple[int, str, str]:
    cmd = list(const.LLVM_COV_COMMAND) + [str(binaries[0])]
    cmd.extend(f"--object={binary}" for binary in binaries[1:])
    cmd.extend([
        f"--instr-profile={profdata_path}",
        f"--ignore-filename-regex={const.LLVM_COV_IGNORE_REGEX}",
        const.LLVM_COV_NO_BRANCH_FLAG,
        str(const.MACOS_SOURCES_DIR),
    ])
    result = subprocess.run(cmd, capture_output=True, text=True, check=False)
    return result.returncode, result.stdout, result.stderr


# 解析 xcrun llvm-cov report 标准输出中的单文件覆盖率统计行。
def parse_llvm_cov_report(report_text: str) -> list[SwiftFileCoverage]:
    records: list[SwiftFileCoverage] = []
    target_set = set(const.SWIFT_TARGETS)
    for raw_line in report_text.splitlines():
        record = parse_llvm_cov_row(raw_line, target_set)
        if record is not None:
            records.append(record)
    return records


# 将单行 llvm-cov report 文本解析为 SwiftFileCoverage 记录。
def parse_llvm_cov_row(raw_line: str, target_set: set[str]) -> SwiftFileCoverage | None:
    stripped = raw_line.strip()
    if not stripped or stripped.startswith(const.LLVM_COV_HEADER_PREFIX) or stripped.startswith(const.LLVM_COV_TOTAL_PREFIX):
        return None
    if set(stripped) == {const.LLVM_COV_DIVIDER_CHAR}:
        return None
    parts = stripped.rsplit(maxsplit=const.LLVM_COV_NUMERIC_FIELDS)
    if len(parts) < const.LLVM_COV_MIN_COLUMNS:
        return None
    rel_path = parts[0]
    if const.SWIFT_SOURCES_MARKER in rel_path:
        rel_path = rel_path.split(const.SWIFT_SOURCES_MARKER, 1)[1]
    if not rel_path.endswith(const.SWIFT_SOURCE_EXTENSION):
        return None
    target = rel_path.split(const.SWIFT_PATH_SEPARATOR, 1)[0]
    if target not in target_set:
        return None
    return SwiftFileCoverage(
        target=target,
        rel_path=rel_path,
        regions_total=int(parts[1]),
        regions_missed=int(parts[2]),
        functions_total=int(parts[4]),
        functions_missed=int(parts[5]),
        lines_total=int(parts[7]),
        lines_missed=int(parts[8]),
    )


# 将一组 SwiftFileCoverage 记录聚合为 Target 或总体覆盖率指标。
def aggregate_swift_records(records: list[SwiftFileCoverage]) -> SwiftAggregate:
    return SwiftAggregate(
        file_count=len(records),
        regions_total=sum(item.regions_total for item in records),
        regions_missed=sum(item.regions_missed for item in records),
        functions_total=sum(item.functions_total for item in records),
        functions_missed=sum(item.functions_missed for item in records),
        lines_total=sum(item.lines_total for item in records),
        lines_missed=sum(item.lines_missed for item in records),
    )


# 格式化输出单个 Swift Target 或总体的覆盖率汇总行。
def print_swift_aggregate_row(label: str, agg: SwiftAggregate) -> None:
    lines_cov = agg.lines_total - agg.lines_missed
    funcs_cov = agg.functions_total - agg.functions_missed
    regions_cov = agg.regions_total - agg.regions_missed
    lines_pct = compute_pct(agg.lines_total, agg.lines_missed)
    funcs_pct = compute_pct(agg.functions_total, agg.functions_missed)
    regions_pct = compute_pct(agg.regions_total, agg.regions_missed)
    print(
        f"  {label:<24} {agg.file_count:>5} "
        f"{lines_pct:7.2f}% ({lines_cov}/{agg.lines_total}) "
        f"{funcs_pct:7.2f}% ({funcs_cov}/{agg.functions_total}) "
        f"{regions_pct:7.2f}% ({regions_cov}/{agg.regions_total})"
    )


# 筛选并输出行、函数或区域覆盖率低于阈值的 Swift 源码文件列表。
def print_swift_below_threshold(records: list[SwiftFileCoverage]) -> None:
    below: list[tuple[float, str, float, float, int]] = []
    for item in records:
        lines_pct = compute_pct(item.lines_total, item.lines_missed)
        funcs_pct = compute_pct(item.functions_total, item.functions_missed)
        regions_pct = compute_pct(item.regions_total, item.regions_missed)
        if min(lines_pct, funcs_pct, regions_pct) < const.COVERAGE_THRESHOLD_PCT:
            below.append((lines_pct, item.rel_path, funcs_pct, regions_pct, item.lines_missed))
    below.sort(key=lambda entry: (entry[0], entry[1]))
    print(f"\n--- Swift 低于 {const.COVERAGE_THRESHOLD_PCT:.0f}% 覆盖率文件清单（共 {len(below)} 个） ---")
    if not below:
        print("  （无）")
        return
    print(f"  {'File':<68} {'Lines':>8} {'Funcs':>8} {'Regions':>8} {'MissLn':>7}")
    for lines_pct, rel_path, funcs_pct, regions_pct, missed_lines in below:
        print(f"  {rel_path:<68} {lines_pct:7.2f}% {funcs_pct:7.2f}% {regions_pct:7.2f}% {missed_lines:>7}")


# 执行 llvm-cov report 并打印按 Target 与总体分组的 Swift 覆盖率报告。
def report_swift_coverage(build_dir: Path) -> int:
    profdata_path = find_profdata(build_dir)
    if profdata_path is None:
        print(f"[ERROR] 未在 {build_dir} 中找到 {const.SWIFT_PROFDATA_NAME}，请先运行 --swift 生成覆盖率数据。", file=sys.stderr)
        return const.EXIT_ERROR
    binaries = find_test_binaries(build_dir, profdata_path)
    if not binaries:
        print(f"[ERROR] 未在 {build_dir} 中找到任何 .xctest 测试可执行文件。", file=sys.stderr)
        return const.EXIT_ERROR
    code, stdout, stderr = invoke_llvm_cov_report(profdata_path, binaries)
    if code != const.EXIT_OK:
        print(f"[ERROR] xcrun llvm-cov report 执行失败（退出码 {code}）：\n{stderr}", file=sys.stderr)
        return const.EXIT_ERROR
    records = parse_llvm_cov_report(stdout)
    print("=== Swift macos/Sources 覆盖率汇总 ===")
    print(f"  Profdata : {profdata_path}")
    print(f"  Binaries : {len(binaries)} 个 .xctest 产物")
    print(f"  {'Target':<24} {'Files':>5} {'Lines (Cov/Tot)':<22} {'Funcs (Cov/Tot)':<22} {'Regions (Cov/Tot)'}")
    for target in const.SWIFT_TARGETS:
        target_records = [item for item in records if item.target == target]
        print_swift_aggregate_row(target, aggregate_swift_records(target_records))
    print_swift_aggregate_row(const.SWIFT_TOTAL_LABEL, aggregate_swift_records(records))
    print_swift_below_threshold(records)
    return const.EXIT_OK


# 作为命令行入口按模式分发 Canvas 或 Swift 覆盖率报告汇总任务。
def main(argv: list[str]) -> int:
    if len(argv) < 2:
        print("用法：python3 coverage_report.py <canvas|swift>", file=sys.stderr)
        return const.EXIT_ERROR
    mode = argv[1]
    if mode == const.MODE_CANVAS:
        return report_canvas_coverage(const.CANVAS_SUMMARY_PATH)
    if mode == const.MODE_SWIFT:
        return report_swift_coverage(const.MACOS_BUILD_DIR)
    print(f"[ERROR] 不支持的覆盖率报告模式：{mode}", file=sys.stderr)
    return const.EXIT_ERROR


if __name__ == "__main__":
    sys.exit(main(sys.argv))
