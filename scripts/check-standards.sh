#!/usr/bin/env bash
# 执行仓库规范巡检并在本机可用时串联 SwiftLint、SwiftFormat 与 Biome 静态检查。
set -euo pipefail

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" # 当前工程脚本目录路径
readonly REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)" # 仓库根目录路径
readonly CHECK_STANDARDS_PY="${SCRIPT_DIR}/lib/check_standards.py" # Python 定制规范巡检模块路径
readonly MACOS_DIR="${REPO_ROOT}/macos" # macOS Swift 工程目录路径
readonly CANVAS_DIR="${REPO_ROOT}/canvas" # Web 画布工程目录路径
readonly SWIFTLINT_CONFIG="${MACOS_DIR}/.swiftlint.yml" # SwiftLint 配置文件路径
readonly SWIFTFORMAT_CONFIG="${MACOS_DIR}/.swiftformat" # SwiftFormat 配置文件路径

# 运行仓库内置 Python 规范巡检脚本。
run_builtin_standards_check() {
  python3 "${CHECK_STANDARDS_PY}" "${REPO_ROOT}"
}

# 在存在 Swift 源码且本机已安装工具时运行 SwiftLint 与 SwiftFormat 校验。
run_swift_lint_if_available() {
  local has_swift
  has_swift="$(find "${MACOS_DIR}" -name "*.swift" -not -path "*/.build/*" -print -quit 2>/dev/null || true)"
  if [[ -z "${has_swift}" ]]; then
    echo "[INFO] macos 暂无 Swift 源码，跳过 SwiftLint 与 SwiftFormat 检查。"
    return 0
  fi

  if command -v swiftlint >/dev/null 2>&1; then
    (cd "${MACOS_DIR}" && swiftlint lint --config "${SWIFTLINT_CONFIG}" --strict)
  else
    echo "[INFO] 本机未安装 swiftlint，跳过 SwiftLint 检查（可通过 brew install swiftlint 安装）。"
  fi

  if command -v swiftformat >/dev/null 2>&1; then
    swiftformat --lint --config "${SWIFTFORMAT_CONFIG}" "${MACOS_DIR}"
  else
    echo "[INFO] 本机未安装 swiftformat，跳过 SwiftFormat 检查（可通过 brew install swiftformat 安装）。"
  fi
}

# 在画布工程与 Biome 就绪时运行 TypeScript 静态检查。
run_biome_if_available() {
  if [[ ! -f "${CANVAS_DIR}/package.json" ]]; then
    echo "[INFO] canvas/package.json 尚未初始化，跳过 Biome 检查。"
    return 0
  fi

  if [[ -x "${CANVAS_DIR}/node_modules/.bin/biome" ]]; then
    (cd "${CANVAS_DIR}" && ./node_modules/.bin/biome check .)
  elif command -v biome >/dev/null 2>&1; then
    (cd "${CANVAS_DIR}" && biome check .)
  else
    echo "[INFO] 本机与 canvas 依赖均未安装 biome，跳过 Biome 检查。"
  fi
}

# 顺序执行全部静态规范检查项。
main() {
  run_builtin_standards_check
  run_swift_lint_if_available
  run_biome_if_available
  echo "[PASS] 静态规范检查全部完成。"
}

main "$@"
