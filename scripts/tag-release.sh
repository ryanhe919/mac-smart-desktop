#!/usr/bin/env bash
# 校验版本号、同步原生壳版本号并创建带说明的 Git 发布 Tag（可选自动推送触发 Release CD）。
set -euo pipefail

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" # 当前工程脚本目录路径
readonly REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)" # 仓库根目录路径
readonly INFO_PLIST_REL="macos/Sources/SmartDesktopApp/Resources/Info.plist" # 原生壳 Info.plist 相对路径
readonly INFO_PLIST_PATH="${REPO_ROOT}/${INFO_PLIST_REL}" # 原生壳 Info.plist 绝对路径
readonly PLIST_BUDDY="/usr/libexec/PlistBuddy" # macOS 系统 PlistBuddy 工具路径
readonly SEMVER_PATTERN='^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$' # 允许的语义化版本号正则

RAW_VERSION="" # 用户传入的原始版本字符串
CLEAN_VERSION="" # 去除前导 v 后的纯语义化版本号
TAG_NAME="" # 归一化后的发布 Tag 名称（v<version>）
SHOULD_PUSH="false" # 是否自动推送当前分支与 Tag 到 origin
ALLOW_DIRTY="false" # 是否允许在存在未提交改动的工作区执行

# 打印脚本用法与参数说明。
print_usage() {
  cat <<'EOF'
用法: ./scripts/tag-release.sh <version> [--push] [--allow-dirty]

参数:
  <version>       语义化版本号，支持 0.2.0、v0.2.0 或 0.2.0-rc.1 等格式
  --push          创建完成后自动推送当前分支与 Tag 到 origin 触发 GitHub Release CD
  --allow-dirty   允许工作区存在未提交改动时继续打 Tag
  -h, --help      显示本帮助信息
EOF
}

# 解析命令行参数并校验必填版本号与选项。
parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --push)
        SHOULD_PUSH="true"
        shift
        ;;
      --allow-dirty)
        ALLOW_DIRTY="true"
        shift
        ;;
      -h|--help)
        print_usage
        exit 0
        ;;
      -*)
        echo "[ERROR] 未知选项：$1" >&2
        print_usage >&2
        return 1
        ;;
      *)
        if [[ -n "${RAW_VERSION}" ]]; then
          echo "[ERROR] 仅接受一个版本号参数，多余参数：$1" >&2
          return 1
        fi
        RAW_VERSION="$1"
        shift
        ;;
    esac
  done

  if [[ -z "${RAW_VERSION}" ]]; then
    echo "[ERROR] 缺少必填版本号参数。" >&2
    print_usage >&2
    return 1
  fi
}

# 归一化并校验目标版本号符合 SemVer 规范。
normalize_and_validate_version() {
  CLEAN_VERSION="${RAW_VERSION#v}"
  if [[ ! "${CLEAN_VERSION}" =~ ${SEMVER_PATTERN} ]]; then
    echo "[ERROR] 版本号不符合 SemVer 格式：${RAW_VERSION}（示例：0.2.0 或 v0.2.0-beta.1）" >&2
    return 1
  fi
  TAG_NAME="v${CLEAN_VERSION}"
}

# 校验 Git 工作区干净且目标发布 Tag 尚未存在。
verify_git_state() {
  if [[ "${ALLOW_DIRTY}" != "true" ]]; then
    local dirty_status
    dirty_status="$(git -C "${REPO_ROOT}" status --porcelain)"
    if [[ -n "${dirty_status}" ]]; then
      echo "[ERROR] Git 工作区存在未提交改动，请先提交或清理后再打 Tag（或显式传入 --allow-dirty）。" >&2
      return 1
    fi
  fi

  if git -C "${REPO_ROOT}" rev-parse -q --verify "refs/tags/${TAG_NAME}" >/dev/null 2>&1; then
    echo "[ERROR] 本地已存在目标 Tag：${TAG_NAME}" >&2
    return 1
  fi

  if [[ "${SHOULD_PUSH}" == "true" ]] && git -C "${REPO_ROOT}" remote get-url origin >/dev/null 2>&1; then
    local remote_tag
    remote_tag="$(git -C "${REPO_ROOT}" ls-remote --tags origin "refs/tags/${TAG_NAME}")"
    if [[ -n "${remote_tag}" ]]; then
      echo "[ERROR] 远端 origin 已存在目标 Tag：${TAG_NAME}" >&2
      return 1
    fi
  fi
}

# 读取原生壳 Info.plist 中当前的短版本号。
read_current_plist_version() {
  if [[ -x "${PLIST_BUDDY}" ]]; then
    "${PLIST_BUDDY}" -c "Print :CFBundleShortVersionString" "${INFO_PLIST_PATH}"
    return 0
  fi
  python3 -c 'import plistlib, sys; print(plistlib.load(open(sys.argv[1], "rb"))["CFBundleShortVersionString"])' "${INFO_PLIST_PATH}"
}

# 同步更新原生壳 Info.plist 的 CFBundleShortVersionString 并在有变更时提交。
sync_info_plist_version() {
  if [[ ! -f "${INFO_PLIST_PATH}" ]]; then
    echo "[ERROR] 未找到 Info.plist：${INFO_PLIST_PATH}" >&2
    return 1
  fi

  local current_version
  current_version="$(read_current_plist_version)"
  if [[ "${current_version}" == "${CLEAN_VERSION}" ]]; then
    echo "[INFO] Info.plist 版本号已是 ${CLEAN_VERSION}，无需额外版本提交。"
    return 0
  fi

  echo "[INFO] 同步 Info.plist CFBundleShortVersionString：${current_version} -> ${CLEAN_VERSION}"
  if [[ -x "${PLIST_BUDDY}" ]]; then
    "${PLIST_BUDDY}" -c "Set :CFBundleShortVersionString ${CLEAN_VERSION}" "${INFO_PLIST_PATH}"
  else
    python3 -c 'import plistlib, sys; p=sys.argv[1]; d=plistlib.load(open(p,"rb")); d["CFBundleShortVersionString"]=sys.argv[2]; plistlib.dump(d, open(p,"wb"))' "${INFO_PLIST_PATH}" "${CLEAN_VERSION}"
  fi

  git -C "${REPO_ROOT}" add "${INFO_PLIST_REL}"
  if ! git -C "${REPO_ROOT}" diff --cached --quiet -- "${INFO_PLIST_REL}"; then
    git -C "${REPO_ROOT}" commit -m "chore(release): bump version to ${TAG_NAME}" -- "${INFO_PLIST_REL}"
    echo "[INFO] 已提交版本号更新：chore(release): bump version to ${TAG_NAME}"
  fi
}

# 创建带说明的 annotated tag 并按参数决定是否推送远端。
create_and_optionally_push_tag() {
  git -C "${REPO_ROOT}" tag -a "${TAG_NAME}" -m "Release ${TAG_NAME}"
  echo "[PASS] 已创建本地发布 Tag：${TAG_NAME}"

  local current_branch
  current_branch="$(git -C "${REPO_ROOT}" symbolic-ref --short HEAD 2>/dev/null || true)"

  if [[ "${SHOULD_PUSH}" == "true" ]]; then
    if [[ -n "${current_branch}" ]]; then
      echo "[INFO] 推送分支 ${current_branch} 到 origin..."
      git -C "${REPO_ROOT}" push origin "${current_branch}"
    fi
    echo "[INFO] 推送发布 Tag ${TAG_NAME} 到 origin..."
    git -C "${REPO_ROOT}" push origin "${TAG_NAME}"
    echo "[PASS] 已推送 ${TAG_NAME}，GitHub Release CD 流水线已触发。"
    return 0
  fi

  echo "[INFO] 默认未自动推送。确认无误后可执行以下命令触发 GitHub Release CD："
  if [[ -n "${current_branch}" ]]; then
    echo "  git push origin ${current_branch} && git push origin ${TAG_NAME}"
  else
    echo "  git push origin ${TAG_NAME}"
  fi
}

# 执行版本校验、清单同步与发布 Tag 创建主流程。
main() {
  parse_args "$@"
  normalize_and_validate_version
  verify_git_state
  sync_info_plist_version
  create_and_optionally_push_tag
}

main "$@"
