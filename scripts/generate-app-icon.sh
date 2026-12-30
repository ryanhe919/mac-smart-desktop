#!/usr/bin/env bash
# 调用 Nano Banana 3 或本地高清源图生成 SmartDesktop 应用图标与 macOS .icns 图标包。
set -euo pipefail

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" # 当前工程脚本目录路径
readonly ICON_GENERATOR_PY="${SCRIPT_DIR}/lib/generate_app_icon.py" # Python 图标生成与编译入口模块路径

# 转发全部参数至 Python 图标工具脚本执行。
main() {
  exec python3 "${ICON_GENERATOR_PY}" "$@"
}

main "$@"
