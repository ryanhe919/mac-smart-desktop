#!/usr/bin/env bash
# 启动 Web 画布 Vite 开发服务与 macOS Debug 原生壳联调环境。
set -euo pipefail

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" # 当前工程脚本目录路径
readonly REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)" # 仓库根目录路径
readonly CANVAS_DIR="${REPO_ROOT}/canvas" # Web 画布工程目录路径
readonly MACOS_DIR="${REPO_ROOT}/macos" # macOS Swift 工程目录路径
readonly CANVAS_HOST="127.0.0.1" # 画布本地开发服务监听地址
readonly CANVAS_PORT="5173" # 画布本地开发服务监听端口
readonly CANVAS_DEV_URL="http://${CANVAS_HOST}:${CANVAS_PORT}" # 注入原生调试壳的画布热更新地址
readonly WAIT_RETRIES=20 # 等待 Vite 端口就绪的最大重试次数
readonly WAIT_INTERVAL_SECONDS=0.5 # 每次端口探测之间的等待秒数

CANVAS_PID=""

# 在脚本退出时清理后台运行的 Vite 开发进程。
cleanup() {
  if [[ -n "${CANVAS_PID}" ]] && kill -0 "${CANVAS_PID}" >/dev/null 2>&1; then
    kill "${CANVAS_PID}" >/dev/null 2>&1 || true
  fi
}

# 启动画布 Vite 开发服务器并等待本地端口可访问。
start_canvas_dev_server() {
  echo "[INFO] 启动 Canvas Vite 开发服务：${CANVAS_DEV_URL}"
  pnpm --dir "${CANVAS_DIR}" dev --host "${CANVAS_HOST}" --port "${CANVAS_PORT}" &
  CANVAS_PID=$!

  local attempt=0
  while [[ ${attempt} -lt ${WAIT_RETRIES} ]]; do
    if curl -sSf "${CANVAS_DEV_URL}" >/dev/null 2>&1; then
      echo "[INFO] Canvas Vite 开发服务已就绪。"
      return 0
    fi
    attempt=$((attempt + 1))
    sleep "${WAIT_INTERVAL_SECONDS}"
  done
  echo "[WARN] 未在预期时间内探测到 ${CANVAS_DEV_URL}，继续执行联调启动。"
}

# 启动 macOS Debug 可执行目标并注入画布开发地址环境变量。
start_macos_debug() {
  echo "[INFO] 启动 macOS Debug 联调进程（SMARTDESKTOP_DEV_URL=${CANVAS_DEV_URL}）..."
  SMARTDESKTOP_DEV_URL="${CANVAS_DEV_URL}" swift run --package-path "${MACOS_DIR}"
}

# 协调画布开发服务与原生调试壳的联合启动流程。
main() {
  trap cleanup EXIT INT TERM
  local has_canvas=0
  local has_macos=0
  [[ -f "${CANVAS_DIR}/package.json" ]] && has_canvas=1
  [[ -f "${MACOS_DIR}/Package.swift" ]] && has_macos=1

  if [[ ${has_canvas} -eq 0 && ${has_macos} -eq 0 ]]; then
    echo "[INFO] canvas/package.json 与 macos/Package.swift 均尚未初始化（将在 M0 阶段创建）。"
    echo "[INFO] 初始化完成后直接运行 ./scripts/dev.sh 即可启动全链路联调。"
    return 1
  fi

  if [[ ${has_canvas} -eq 1 ]]; then
    start_canvas_dev_server
  else
    echo "[INFO] canvas/package.json 尚未初始化，仅启动 macOS Debug 进程。"
  fi

  if [[ ${has_macos} -eq 1 ]]; then
    start_macos_debug
  else
    echo "[INFO] macos/Package.swift 尚未初始化，当前仅保留 Canvas Vite 开发服务运行（Ctrl+C 退出）。"
    wait "${CANVAS_PID}"
  fi
}

main "$@"
