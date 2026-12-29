#!/usr/bin/env bash
# 手动触发执行隔离压力测试套件，严禁接入日常开发流与默认 CI。
set -euo pipefail

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" # 当前工程脚本目录路径
readonly REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)" # 仓库根目录路径
readonly STRESS_SWIFT_DIR="${REPO_ROOT}/tests/stress/swift" # Swift 原生压力测试隔离目录路径
readonly STRESS_WEB_DIR="${REPO_ROOT}/tests/stress/web" # Web 画布压力测试隔离目录路径
readonly STRESS_WEB_CONFIG="${STRESS_WEB_DIR}/playwright.stress.config.ts" # Web 隔离压力测试 Playwright 配置文件路径
readonly CANVAS_DIR="${REPO_ROOT}/canvas" # Web 画布工程目录路径
readonly CONFIRM_FLAG="--yes" # 跳过交互确认的显式命令行参数
readonly CONFIRM_TOKEN="YES" # 交互确认要求输入的精确口令

# 解析命令行参数并在未显式确认时要求人工二次确认。
confirm_manual_execution() {
  local arg="${1:-}"
  if [[ "${arg}" == "${CONFIRM_FLAG}" ]]; then
    echo "[INFO] 已通过 ${CONFIRM_FLAG} 参数确认执行手动压力测试。"
    return 0
  fi

  echo "[WARN] 即将运行高负载压力与长时稳定性测试（预计耗时 5-15 分钟）。"
  printf "请输入 %s 以确认继续执行: " "${CONFIRM_TOKEN}"
  local reply=""
  read -r reply
  if [[ "${reply}" != "${CONFIRM_TOKEN}" ]]; then
    echo "[INFO] 未收到确认口令，已安全取消压力测试。"
    return 1
  fi
}

# 运行隔离目录中的 Swift 压力测试套件。
run_swift_stress_tests() {
  local found
  found="$(find "${STRESS_SWIFT_DIR}/Tests" -type f -name "*.swift" -print -quit 2>/dev/null || true)"
  if [[ ! -f "${STRESS_SWIFT_DIR}/Package.swift" || -z "${found}" ]]; then
    echo "[INFO] tests/stress/swift 暂无可执行 Swift 压测套件，跳过。"
    return 0
  fi

  swift test --package-path "${STRESS_SWIFT_DIR}"
}

# 运行隔离目录中的 Web 画布内存与稳定性压力测试套件。
run_web_stress_tests() {
  local found
  found="$(find "${STRESS_WEB_DIR}" -type f -name "*.stress.spec.ts" -print -quit 2>/dev/null || true)"
  if [[ -z "${found}" ]]; then
    echo "[INFO] tests/stress/web 暂无可执行 Web 压测用例，跳过。"
    return 0
  fi

  if [[ ! -f "${STRESS_WEB_CONFIG}" ]]; then
    echo "[ERROR] 缺少 Web 压测配置文件：${STRESS_WEB_CONFIG}"
    return 1
  fi

  if ! command -v pnpm >/dev/null 2>&1; then
    echo "[ERROR] 未检测到 pnpm，无法运行 Web 压力测试。"
    return 1
  fi

  if [[ ! -x "${CANVAS_DIR}/node_modules/.bin/playwright" ]]; then
    echo "[ERROR] 检测到 Web 压测用例，但 canvas 尚未安装 Playwright 依赖（请运行 pnpm --dir canvas install）。"
    return 1
  fi

  pnpm --dir "${CANVAS_DIR}" exec playwright test --config "${STRESS_WEB_CONFIG}"
}

# 校验人工确认并顺序执行 Swift 与 Web 隔离压力测试。
main() {
  confirm_manual_execution "${1:-}"
  run_swift_stress_tests
  run_web_stress_tests
  echo "[PASS] 手动压力测试执行完成。"
}

main "$@"
