#!/usr/bin/env bash
# 执行日常开发极速验证流水线（静态规范、共享契约、门禁单测、Swift 与 Canvas 测试）。
set -euo pipefail

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" # 当前工程脚本目录路径
readonly REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)" # 仓库根目录路径
readonly STANDARDS_SCRIPT="${SCRIPT_DIR}/check-standards.sh" # 静态规范巡检脚本路径
readonly CONTRACT_DIR="${REPO_ROOT}/tests/contract" # 跨端共享契约与门禁测试目录路径
readonly CONTRACT_VALIDATOR="${CONTRACT_DIR}/validate_contracts.py" # 跨端共享契约校验脚本路径
readonly RUST_SDK_MANIFEST="${REPO_ROOT}/tools/sd-plugin-sdk/Cargo.toml" # Rust 插件微 SDK Cargo 清单路径
readonly MACOS_DIR="${REPO_ROOT}/macos" # macOS Swift 工程目录路径
readonly CANVAS_DIR="${REPO_ROOT}/canvas" # Web 画布工程目录路径

# 执行共享 JSON Schema 契约校验与契约目录下的 Python 单元测试。
run_contract_validation() {
  if [[ -f "${CONTRACT_VALIDATOR}" ]]; then
    python3 "${CONTRACT_VALIDATOR}"
  else
    echo "[INFO] 尚未发现 ${CONTRACT_VALIDATOR}，跳过契约一致性校验。"
  fi

  local has_contract_tests
  has_contract_tests="$(find "${CONTRACT_DIR}" -maxdepth 1 -type f -name "test_*.py" -print -quit 2>/dev/null || true)"
  if [[ -n "${has_contract_tests}" ]]; then
    python3 -m unittest discover -s "${CONTRACT_DIR}" -p "test_*.py" -v
  else
    echo "[INFO] ${CONTRACT_DIR} 暂无 test_*.py 门禁自测用例，跳过。"
  fi
}

# 在本机具备 Cargo 且 SDK 清单存在时执行 sd-plugin-sdk 极速纯 std 单元测试。
run_rust_sdk_tests() {
  if [[ ! -f "${RUST_SDK_MANIFEST}" ]]; then
    echo "[INFO] 尚未发现 ${RUST_SDK_MANIFEST}，跳过 sd-plugin-sdk 单元测试。"
    return 0
  fi

  if command -v cargo >/dev/null 2>&1; then
    cargo test --manifest-path "${RUST_SDK_MANIFEST}"
  else
    echo "[INFO] 本机未安装 cargo，跳过 sd-plugin-sdk 单元测试。"
  fi
}

# 执行 macOS SwiftPM 单元与集成测试套件。
run_swift_fast_tests() {
  if [[ -f "${MACOS_DIR}/Package.swift" ]]; then
    swift test --package-path "${MACOS_DIR}"
  else
    echo "[INFO] macos/Package.swift 尚未初始化，跳过 Swift 测试。"
  fi
}

# 执行 Canvas Web 画布 Vitest 单元与集成测试套件。
run_canvas_fast_tests() {
  if [[ -f "${CANVAS_DIR}/package.json" ]]; then
    CI=true pnpm --dir "${CANVAS_DIR}" test
  else
    echo "[INFO] canvas/package.json 尚未初始化，跳过 Canvas Vitest 测试。"
  fi
}

# 顺序执行全部快速验证阶段并汇报结果。
main() {
  "${STANDARDS_SCRIPT}"
  run_contract_validation
  run_rust_sdk_tests
  run_swift_fast_tests
  run_canvas_fast_tests
  echo "[PASS] 快速验证流水线全部通过。"
}

main "$@"
