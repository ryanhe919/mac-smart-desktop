#!/usr/bin/env bash
# 执行 Playwright 业务全链路 E2E 测试与视觉截图回归测试。
set -euo pipefail

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" # 当前工程脚本目录路径
readonly REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)" # 仓库根目录路径
readonly E2E_DIR="${REPO_ROOT}/tests/e2e" # 业务全链路 E2E 测试目录路径
readonly VISUAL_SPECS_DIR="${REPO_ROOT}/tests/visual/specs" # 视觉回归用例目录路径
readonly CANVAS_DIR="${REPO_ROOT}/canvas" # Web 画布工程目录路径
readonly PLAYWRIGHT_CONFIG="${CANVAS_DIR}/playwright.config.ts" # Playwright 配置文件路径

# 检测仓库中是否已存在可执行的 Playwright E2E 或视觉回归用例。
has_playwright_specs() {
  local found
  found="$(find "${E2E_DIR}" "${VISUAL_SPECS_DIR}" -type f \( -name "*.spec.ts" -o -name "*.spec.tsx" \) -print -quit 2>/dev/null || true)"
  [[ -n "${found}" ]]
}

# 使用画布工程中的 Playwright 运行业务 E2E 与视觉回归测试并透传附加参数。
run_playwright_suite() {
  if ! command -v pnpm >/dev/null 2>&1; then
    echo "[ERROR] 未检测到 pnpm，无法运行 Playwright 测试。"
    return 1
  fi

  if [[ ! -x "${CANVAS_DIR}/node_modules/.bin/playwright" ]]; then
    echo "[ERROR] 检测到 Playwright 测试用例，但 canvas 尚未安装 Playwright 依赖（请运行 pnpm --dir canvas install）。"
    return 1
  fi

  pnpm --dir "${CANVAS_DIR}" exec playwright test --config "${PLAYWRIGHT_CONFIG}" ${1+"$@"}
}

# 按当前仓库用例就绪状态执行或温和跳过 E2E 与视觉回归测试。
main() {
  if ! has_playwright_specs; then
    echo "[INFO] 尚未发现 Playwright E2E 或视觉回归用例，跳过执行。"
    return 0
  fi

  run_playwright_suite ${1+"$@"}
  echo "[PASS] E2E 与视觉回归测试全部通过。"
}

main ${1+"$@"}
