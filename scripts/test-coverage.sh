#!/usr/bin/env bash
# 执行 SmartDesktop 前端与 macOS Swift 代码覆盖率测试并汇总低于 90% 的文件清单。
set -euo pipefail

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" # 当前工程脚本目录路径
readonly REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)" # 仓库根目录路径
readonly CANVAS_DIR="${REPO_ROOT}/canvas" # Web 画布工程目录路径
readonly MACOS_DIR="${REPO_ROOT}/macos" # macOS Swift 工程目录路径
readonly COVERAGE_REPORT_PY="${SCRIPT_DIR}/lib/coverage_report.py" # 覆盖率报告汇总 Python 模块路径

# 打印命令行使用说明。
print_usage() {
  cat <<'EOF'
用法：./scripts/test-coverage.sh [选项]

选项：
  --canvas             运行 Canvas 前端覆盖率测试并输出汇总与低于 90% 文件清单
  --swift              运行 Swift 覆盖率测试并基于 llvm-cov report 统计 macos/Sources 覆盖率
  --swift-report-only  复用现有 macos/.build 下的 default.profdata 与测试产物直接生成 Swift 覆盖率报告
  -h, --help           显示此帮助信息

不传参数时依次执行 --canvas 与 --swift。
EOF
}

# 运行 Canvas Vitest 覆盖率测试并汇总总体与低覆盖率文件清单。
run_canvas_coverage() {
  CI=true pnpm --dir "${CANVAS_DIR}" test:coverage
  python3 "${COVERAGE_REPORT_PY}" canvas
}

# 运行 Swift 覆盖率测试并输出基于 llvm-cov report 的分 Target 汇总。
run_swift_coverage() {
  swift test --package-path "${MACOS_DIR}" --enable-code-coverage
  python3 "${COVERAGE_REPORT_PY}" swift
}

# 复用现有覆盖率数据直接生成 Swift 分 Target 汇总报告。
run_swift_report_only() {
  python3 "${COVERAGE_REPORT_PY}" swift
}

# 解析命令行参数并按需分发对应覆盖率流程。
main() {
  if [[ $# -eq 0 ]]; then
    run_canvas_coverage
    run_swift_coverage
    return 0
  fi

  local run_canvas=0
  local run_swift=0
  local run_swift_report=0

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --canvas)
        run_canvas=1
        ;;
      --swift)
        run_swift=1
        ;;
      --swift-report-only)
        run_swift_report=1
        ;;
      -h|--help)
        print_usage
        return 0
        ;;
      *)
        echo "[ERROR] 未知参数：$1" >&2
        print_usage >&2
        return 1
        ;;
    esac
    shift
  done

  if [[ "${run_canvas}" -eq 1 ]]; then
    run_canvas_coverage
  fi
  if [[ "${run_swift}" -eq 1 ]]; then
    run_swift_coverage
  elif [[ "${run_swift_report}" -eq 1 ]]; then
    run_swift_report_only
  fi
}

main "$@"
