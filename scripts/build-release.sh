#!/usr/bin/env bash
# 编译 Web 画布生产静态资源并打包生成内嵌资源的 macOS Release 应用产物。
set -euo pipefail

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" # 当前工程脚本目录路径
readonly REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)" # 仓库根目录路径
readonly CANVAS_DIR="${REPO_ROOT}/canvas" # Web 画布工程目录路径
readonly CANVAS_DIST_DIR="${CANVAS_DIR}/dist" # Web 画布生产构建产物目录路径
readonly MACOS_DIR="${REPO_ROOT}/macos" # macOS Swift 工程目录路径
readonly APP_NAME="SmartDesktop" # 发布产物应用与可执行文件名称
readonly OUTPUT_ROOT="${REPO_ROOT}/dist" # 发布构建统一输出根目录路径
readonly APP_BUNDLE_DIR="${OUTPUT_ROOT}/${APP_NAME}.app" # 组装后的 macOS App Bundle 路径
readonly APP_MACOS_DIR="${APP_BUNDLE_DIR}/Contents/MacOS" # App Bundle 二进制存放目录路径
readonly APP_CANVAS_RESOURCES_DIR="${APP_BUNDLE_DIR}/Contents/Resources/canvas" # App Bundle 内嵌画布静态资源目录路径
readonly APP_INFO_PLIST_SRC="${MACOS_DIR}/Sources/SmartDesktopApp/Resources/Info.plist" # 原生壳 Info.plist 源文件路径

# 校验画布工程与原生工程均已完成初始化。
verify_projects_initialized() {
  if [[ ! -f "${CANVAS_DIR}/package.json" ]]; then
    echo "[ERROR] 缺少 canvas/package.json，请先初始化 Web 画布工程后再打包。"
    return 1
  fi
  if [[ ! -f "${MACOS_DIR}/Package.swift" ]]; then
    echo "[ERROR] 缺少 macos/Package.swift，请先初始化 SwiftPM 工程后再打包。"
    return 1
  fi
}

# 编译 Web 画布生产静态产物。
build_canvas_assets() {
  echo "[INFO] 编译 Canvas 生产静态产物..."
  pnpm --dir "${CANVAS_DIR}" build
  if [[ ! -d "${CANVAS_DIST_DIR}" ]]; then
    echo "[ERROR] Canvas 构建未生成预期产物目录：${CANVAS_DIST_DIR}"
    return 1
  fi
}

# 编译 macOS Release 可执行文件并组装标准 App Bundle 结构。
assemble_macos_app_bundle() {
  echo "[INFO] 编译 macOS Release 二进制..."
  swift build -c release --package-path "${MACOS_DIR}"
  local bin_dir
  bin_dir="$(swift build -c release --show-bin-path --package-path "${MACOS_DIR}")"

  rm -rf "${APP_BUNDLE_DIR}"
  mkdir -p "${APP_MACOS_DIR}" "${APP_CANVAS_RESOURCES_DIR}"

  if [[ -f "${bin_dir}/${APP_NAME}" ]]; then
    cp "${bin_dir}/${APP_NAME}" "${APP_MACOS_DIR}/${APP_NAME}"
  elif [[ -f "${bin_dir}/${APP_NAME}App" ]]; then
    cp "${bin_dir}/${APP_NAME}App" "${APP_MACOS_DIR}/${APP_NAME}"
  else
    echo "[ERROR] 未在 ${bin_dir} 中找到 ${APP_NAME} 或 ${APP_NAME}App 可执行文件。"
    return 1
  fi

  cp -R "${CANVAS_DIST_DIR}/." "${APP_CANVAS_RESOURCES_DIR}/"
  if [[ -f "${APP_INFO_PLIST_SRC}" ]]; then
    cp "${APP_INFO_PLIST_SRC}" "${APP_BUNDLE_DIR}/Contents/Info.plist"
  fi
}

# 执行端到端发布编译与静态资源嵌入流程。
main() {
  verify_projects_initialized
  build_canvas_assets
  assemble_macos_app_bundle
  echo "[PASS] 发布产物已生成：${APP_BUNDLE_DIR}"
}

main "$@"
