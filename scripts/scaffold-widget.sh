#!/usr/bin/env bash
# 生成与校验符合 ADR-0014 统一小组件与 Rust 插件脚手架标准的目录产物。
set -euo pipefail

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" # 当前工程脚本目录路径
readonly WIDGET_SCAFFOLD_PY="${SCRIPT_DIR}/lib/widget_scaffold.py" # Python 脚手架生成与校验入口模块路径

# 转发全部命令行参数至 Python 脚手架工具模块执行。
main() {
  exec python3 "${WIDGET_SCAFFOLD_PY}" "$@"
}

main "$@"
