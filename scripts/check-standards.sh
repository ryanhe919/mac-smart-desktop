#!/usr/bin/env bash
# 执行仓库规范巡检并在本机可用或严格模式下串联 SwiftLint、SwiftFormat 与 Biome 静态检查。
set -euo pipefail

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" # 当前工程脚本目录路径
readonly REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)" # 仓库根目录路径
readonly CHECK_STANDARDS_PY="${SCRIPT_DIR}/lib/check_standards.py" # Python 定制规范巡检模块路径
readonly MACOS_DIR="${REPO_ROOT}/macos" # macOS Swift 工程目录路径
readonly CANVAS_DIR="${REPO_ROOT}/canvas" # Web 画布工程目录路径
readonly SWIFTLINT_CONFIG="${MACOS_DIR}/.swiftlint.yml" # SwiftLint 配置文件路径
readonly SWIFTFORMAT_CONFIG="${MACOS_DIR}/.swiftformat" # SwiftFormat 配置文件路径
readonly STRICT_STANDARDS_TOOLS="${STRICT_STANDARDS_TOOLS:-0}" # 是否开启严格外部 Lint 工具检查模式（1 为缺失即失败）
readonly STRICT_ENABLED_VALUE="1" # 开启严格外部 Lint 工具检查模式的环境变量取值
readonly MACOS_OS_NAME="Darwin" # macOS 宿主操作系统的 uname 标识

# 判断当前是否启用严格外部静态检查工具校验模式。
is_strict_tools() {
  [[ "${STRICT_STANDARDS_TOOLS}" == "${STRICT_ENABLED_VALUE}" ]]
}

# 判断当前宿主操作系统是否为 macOS。
is_macos_host() {
  [[ "$(uname -s)" == "${MACOS_OS_NAME}" ]]
}

# 运行仓库内置 Python 规范巡检脚本。
run_builtin_standards_check() {
  python3 "${CHECK_STANDARDS_PY}" "${REPO_ROOT}"
}

# 运行 SwiftLint 静态检查并在严格 macOS 模式下禁止静默跳过。
run_swiftlint_check() {
  if command -v swiftlint >/dev/null 2>&1; then
    (cd "${MACOS_DIR}" && swiftlint lint --config "${SWIFTLINT_CONFIG}" --strict)
    return 0
  fi

  if is_strict_tools && is_macos_host; then
    echo "[ERROR] 严格模式（STRICT_STANDARDS_TOOLS=1）要求 macOS 已安装 swiftlint（请执行 brew install swiftlint）。" >&2
    return 1
  fi

  echo "[INFO] 本机未安装 swiftlint，跳过 SwiftLint 检查（可通过 brew install swiftlint 安装）。"
}

# 运行 SwiftFormat 格式检查并在严格 macOS 模式下禁止静默跳过。
run_swiftformat_check() {
  if command -v swiftformat >/dev/null 2>&1; then
    swiftformat --lint --config "${SWIFTFORMAT_CONFIG}" "${MACOS_DIR}"
    return 0
  fi

  if is_strict_tools && is_macos_host; then
    echo "[ERROR] 严格模式（STRICT_STANDARDS_TOOLS=1）要求 macOS 已安装 swiftformat（请执行 brew install swiftformat）。" >&2
    return 1
  fi

  echo "[INFO] 本机未安装 swiftformat，跳过 SwiftFormat 检查（可通过 brew install swiftformat 安装）。"
}

# 在存在 Swift 源码且工具就绪时运行 SwiftLint 与 SwiftFormat 校验。
run_swift_lint_if_available() {
  local has_swift
  has_swift="$(find "${MACOS_DIR}" -name "*.swift" -not -path "*/.build/*" -print -quit 2>/dev/null || true)"
  if [[ -z "${has_swift}" ]]; then
    echo "[INFO] macos 暂无 Swift 源码，跳过 SwiftLint 与 SwiftFormat 检查。"
    return 0
  fi

  run_swiftlint_check
  run_swiftformat_check
}

# 在画布工程就绪时运行 Biome 静态检查并在严格模式下校验工具链完整性。
run_biome_if_available() {
  if [[ ! -f "${CANVAS_DIR}/package.json" ]]; then
    echo "[INFO] canvas/package.json 尚未初始化，跳过 Biome 检查。"
    return 0
  fi

  if is_strict_tools && ! command -v pnpm >/dev/null 2>&1; then
    echo "[ERROR] 严格模式（STRICT_STANDARDS_TOOLS=1）要求已安装 pnpm 以校验 Canvas 工程环境。" >&2
    return 1
  fi

  if [[ -x "${CANVAS_DIR}/node_modules/.bin/biome" ]]; then
    (cd "${CANVAS_DIR}" && ./node_modules/.bin/biome check .)
    return 0
  fi

  if command -v biome >/dev/null 2>&1; then
    (cd "${CANVAS_DIR}" && biome check .)
    return 0
  fi

  if is_strict_tools; then
    echo "[ERROR] 严格模式（STRICT_STANDARDS_TOOLS=1）要求已安装 biome（请先执行 pnpm --dir canvas install）。" >&2
    return 1
  fi

  echo "[INFO] 本机与 canvas 依赖均未安装 biome，跳过 Biome 检查。"
}

# 顺序执行全部静态规范检查项。
main() {
  run_builtin_standards_check
  run_swift_lint_if_available
  run_biome_if_available
  echo "[PASS] 静态规范检查全部完成。"
}

main "$@"
