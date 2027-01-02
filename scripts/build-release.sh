#!/usr/bin/env bash
# 编译 Web 画布与 macOS Release 应用，支持双轨变体组装、Inside-Out 逐一签名、可选公证与安装包生成。
set -euo pipefail

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" # 当前工程脚本目录路径
readonly REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)" # 仓库根目录路径
readonly CANVAS_DIR="${REPO_ROOT}/canvas" # Web 画布工程目录路径
readonly CANVAS_DIST_DIR="${CANVAS_DIR}/dist" # Web 画布生产构建产物目录路径
readonly MACOS_DIR="${REPO_ROOT}/macos" # macOS Swift 工程目录路径
readonly APP_NAME="SmartDesktop" # 发布产物应用与可执行文件名称
readonly APP_BUNDLE_ID="com.smartdesktop.app" # 应用固定 Bundle Identifier
readonly APP_ICON_NAME="AppIcon" # Info.plist 中声明的应用图标文件基名
readonly OUTPUT_ROOT="${REPO_ROOT}/dist" # 发布构建统一输出根目录路径
readonly APP_BUNDLE_DIR="${OUTPUT_ROOT}/${APP_NAME}.app" # 组装后的 macOS App Bundle 路径
readonly APP_CONTENTS_DIR="${APP_BUNDLE_DIR}/Contents" # App Bundle Contents 根目录路径
readonly APP_MACOS_DIR="${APP_CONTENTS_DIR}/MacOS" # App Bundle 二进制存放目录路径
readonly APP_HELPERS_DIR="${APP_CONTENTS_DIR}/Helpers" # App Bundle 嵌套辅助工具存放目录路径
readonly APP_TOOLCHAIN_DIR="${APP_HELPERS_DIR}/rust-toolchain" # App Bundle 内嵌便携 Rust 工具链路径
readonly APP_RESOURCES_DIR="${APP_CONTENTS_DIR}/Resources" # App Bundle 资源根目录路径
readonly APP_CANVAS_RESOURCES_DIR="${APP_RESOURCES_DIR}/canvas" # App Bundle 内嵌画布静态资源目录路径
readonly RUST_SDK_SRC_DIR="${REPO_ROOT}/tools/sd-plugin-sdk" # 仓库内内置 Rust 微 SDK 源码根目录路径
readonly RUST_SDK_LIB_SRC="${RUST_SDK_SRC_DIR}/src/lib.rs" # 内置 Rust 微 SDK 核心源码文件路径
readonly RUST_SDK_CARGO_SRC="${RUST_SDK_SRC_DIR}/Cargo.toml" # 内置 Rust 微 SDK Cargo 清单文件路径
readonly APP_RUST_SDK_RESOURCES_DIR="${APP_RESOURCES_DIR}/rust-sdk/sd_plugin_sdk" # App Bundle 内嵌 Rust 微 SDK 源码目录路径
readonly APP_INFO_PLIST_SRC="${MACOS_DIR}/Sources/SmartDesktopApp/Resources/Info.plist" # 原生壳 Info.plist 源文件路径
readonly APP_INFO_PLIST_DEST="${APP_CONTENTS_DIR}/Info.plist" # 产物内 Info.plist 目标路径
readonly APP_ICON_ICNS_SRC="${MACOS_DIR}/Sources/SmartDesktopApp/Resources/AppIcon.icns" # 源应用 .icns 图标路径
readonly APP_ICON_PNG_SRC="${MACOS_DIR}/Sources/SmartDesktopApp/Resources/AppIcon.png" # 源应用高清 PNG 图标路径
readonly APP_ICON_DEST="${APP_RESOURCES_DIR}/AppIcon.icns" # 产物内应用 .icns 图标目标路径
readonly ICON_GENERATOR_SCRIPT="${SCRIPT_DIR}/generate-app-icon.sh" # 图标生成与编译辅助脚本路径
readonly PLIST_BUDDY="/usr/libexec/PlistBuddy" # macOS 系统 PlistBuddy 工具路径
readonly SHA256_SUMS_NAME="SHA256SUMS.txt" # 发布产物校验和清单文件名
readonly DEVELOPER_ID_PREFIX="Developer ID Application:" # Apple Developer ID Application 证书前缀
readonly DEFAULT_RELEASE_CERT_NAME="SmartDesktop Release Signing" # 默认自动探测的固定自签名发布证书名称
readonly APP_ENTITLEMENTS_PATH="${SCRIPT_DIR}/SmartDesktop.entitlements" # Developer ID Hardened Runtime 权限声明文件路径
readonly APPLE_EVENTS_ENTITLEMENT="com.apple.security.automation.apple-events" # Hardened Runtime 自动化 Apple Events 权限键名
readonly SIGNING_MODE_DEVELOPER_ID="developer-id" # Developer ID 正式签名模式标识
readonly SIGNING_MODE_SELF_SIGNED="self-signed" # 固定自签名证书签名模式标识
readonly SIGNING_MODE_ADHOC="ad-hoc" # 本地临时 ad-hoc 签名模式标识
readonly VARIANT_SLIM="slim" # 标准轻装版分发变体（不内置 Rust 工具链）
readonly VARIANT_FULL_ARM64="full-arm64" # ARM64 全量离线版分发变体（内置便携 Rust 工具链）
readonly SEMVER_REGEX='^[0-9]+\.[0-9]+\.[0-9]+([.-][0-9A-Za-z.-]+)?$' # 发布版本号 SemVer 校验正则
readonly BUILD_NUMBER_REGEX='^[0-9]+$' # 发布构建号纯数字校验正则

BUILD_VERSION="" # 本次构建写入产物的语义化版本号
BUILD_NUMBER="" # 本次构建写入产物的整数构建号
BUILD_ARCH="native" # 本次编译目标架构（native/universal/arm64/x86_64）
ARCH_EXPLICIT="false" # 用户是否显式通过 --arch 指定了目标架构
BUILD_VARIANT="${VARIANT_SLIM}" # 发布构建变体（slim / full-arm64）
TOOLCHAIN_DIR="" # full-arm64 变体待嵌入的便携 Rust 工具链源目录
SHOULD_PACKAGE="false" # 是否生成 zip、dmg 与 SHA256SUMS 发布包
SKIP_CANVAS="false" # 是否跳过 Canvas 前端编译步骤
ALLOW_ADHOC="false" # 是否显式允许在缺少固定证书时回退为临时 ad-hoc 签名
ICON_EXPECTED="false" # 源目录存在可用图标时标记产物必须包含图标文件
ACTIVE_SIGNING_MODE="" # 本次实际执行的签名模式
ACTIVE_SELF_SIGNED_SHA1="" # 自签名模式下已校验的叶证书 SHA-1 指纹
DMG_STAGING_DIR="" # 打包 .dmg 期间使用的临时暂存目录路径

# 打印构建脚本用法与可选参数说明。
print_usage() {
  cat <<'EOF'
用法: ./scripts/build-release.sh [选项]

选项:
  --version <semver>                     指定发布版本号（默认读取源 Info.plist）
  --build-number <int>                   指定 CFBundleVersion（默认优先 GITHUB_RUN_NUMBER，其次 Git 提交计数，最后回退源 Info.plist）
  --arch <native|universal|arm64|x86_64> 指定编译架构（默认: native；full-arm64 变体默认 arm64）
  --variant <slim|full-arm64>            指定发布变体（默认: slim；full-arm64 内嵌便携 Rust 工具链）
  --toolchain-dir <dir>                  full-arm64 变体必选，指定便携 Rust 工具链目录路径
  --package                              组装后生成 .zip、.dmg 与 SHA256SUMS.txt 发布产物
  --skip-canvas                          跳过 Canvas 编译（复用已有 canvas/dist）
  --allow-adhoc                          仅限一次性临时调试（不安装到 /Applications），允许在无固定证书时回退 ad-hoc 签名
  -h, --help                             显示本帮助信息

签名与公证环境变量:
  CODESIGN_IDENTITY / CODESIGN_MODE / CODESIGN_KEYCHAIN / CODESIGN_CERT_SHA1 / REQUIRE_FIXED_SIGNING
  APPLE_NOTARY_KEYCHAIN_PROFILE / APPLE_NOTARY_KEYCHAIN（推荐，避免命令行参数暴露公证密码）
  APPLE_ID / APPLE_APP_SPECIFIC_PASSWORD / APPLE_TEAM_ID（Developer ID + --package 可选公证回退）
EOF
}

# 解析命令行选项并校验目标架构、变体与便携工具链参数合法性。
parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --version) BUILD_VERSION="${2:-}"; shift 2 ;;
      --build-number) BUILD_NUMBER="${2:-}"; shift 2 ;;
      --arch) BUILD_ARCH="${2:-}"; ARCH_EXPLICIT="true"; shift 2 ;;
      --variant) BUILD_VARIANT="${2:-}"; shift 2 ;;
      --toolchain-dir) TOOLCHAIN_DIR="${2:-}"; shift 2 ;;
      --package) SHOULD_PACKAGE="true"; shift ;;
      --skip-canvas) SKIP_CANVAS="true"; shift ;;
      --allow-adhoc) ALLOW_ADHOC="true"; shift ;;
      -h|--help) print_usage; exit 0 ;;
      *) echo "[ERROR] 未知参数：$1" >&2; print_usage >&2; return 1 ;;
    esac
  done

  case "${BUILD_VARIANT}" in
    "${VARIANT_SLIM}"|"${VARIANT_FULL_ARM64}") ;;
    *) echo "[ERROR] 不支持的 --variant 参数：${BUILD_VARIANT}（仅支持 slim / full-arm64）" >&2; return 1 ;;
  esac

  if [[ "${BUILD_VARIANT}" == "${VARIANT_FULL_ARM64}" ]]; then
    if [[ -z "${TOOLCHAIN_DIR}" || ! -d "${TOOLCHAIN_DIR}" ]]; then
      echo "[ERROR] --variant full-arm64 必须通过 --toolchain-dir 指定有效便携工具链目录。" >&2
      return 1
    fi
    if [[ "${ARCH_EXPLICIT}" != "true" ]]; then
      BUILD_ARCH="arm64"
    elif [[ "${BUILD_ARCH}" != "arm64" ]]; then
      echo "[ERROR] --variant full-arm64 仅支持 --arch arm64（收到：${BUILD_ARCH}）。" >&2
      return 1
    fi
  elif [[ -n "${TOOLCHAIN_DIR}" ]]; then
    echo "[ERROR] --toolchain-dir 仅允许与 --variant full-arm64 配合使用。" >&2
    return 1
  fi

  case "${BUILD_ARCH}" in
    native|universal|arm64|x86_64) ;;
    *) echo "[ERROR] 不支持的 --arch 参数：${BUILD_ARCH}" >&2; return 1 ;;
  esac
}

# 从指定 plist 文件读取顶层字符串键值。
read_plist_value() {
  "${PLIST_BUDDY}" -c "Print :$2" "$1" 2>/dev/null || true
}

# 向指定 plist 文件写入或新增顶层字符串键值。
set_plist_string() {
  if "${PLIST_BUDDY}" -c "Set :$2 $3" "$1" >/dev/null 2>&1; then
    return 0
  fi
  "${PLIST_BUDDY}" -c "Add :$2 string $3" "$1" >/dev/null
}

# 校验便携 Rust 工具链目录内五件套核心文件与元数据均完备。
verify_portable_toolchain_dir() {
  local dir="$1"
  local rel=""
  local -a required_execs=("bin/rustc" "bin/rust-lld" "bin/sd-darwin-ld")
  local -a required_files=("manifest.json" "sdk-stub/usr/lib/libSystem.tbd" "sd-sdk/libsd_plugin_sdk.rlib" "sd-sdk/abi.json")

  for rel in "${required_execs[@]}"; do
    [[ -x "${dir}/${rel}" ]] || { echo "[ERROR] 便携工具链缺少可执行文件：${dir}/${rel}" >&2; return 1; }
  done
  for rel in "${required_files[@]}"; do
    [[ -f "${dir}/${rel}" ]] || { echo "[ERROR] 便携工具链缺少关键文件：${dir}/${rel}" >&2; return 1; }
  done
}

# 校验画布工程、原生工程、Info.plist、内置 Rust 微 SDK 源码及可选便携工具链均已就绪。
verify_projects_initialized() {
  [[ -f "${CANVAS_DIR}/package.json" ]] || { echo "[ERROR] 缺少 canvas/package.json。" >&2; return 1; }
  [[ -f "${MACOS_DIR}/Package.swift" ]] || { echo "[ERROR] 缺少 macos/Package.swift。" >&2; return 1; }
  [[ -f "${APP_INFO_PLIST_SRC}" ]] || { echo "[ERROR] 缺少原生壳 Info.plist：${APP_INFO_PLIST_SRC}" >&2; return 1; }
  [[ -f "${RUST_SDK_LIB_SRC}" ]] || { echo "[ERROR] 缺少内置 Rust 微 SDK 源码：${RUST_SDK_LIB_SRC}" >&2; return 1; }
  [[ -f "${RUST_SDK_CARGO_SRC}" ]] || { echo "[ERROR] 缺少内置 Rust 微 SDK Cargo.toml：${RUST_SDK_CARGO_SRC}" >&2; return 1; }
  if [[ "${BUILD_VARIANT}" == "${VARIANT_FULL_ARM64}" ]]; then
    verify_portable_toolchain_dir "${TOOLCHAIN_DIR}"
  fi
}

# 补齐默认版本号与单调递增构建号元数据。
resolve_version_metadata() {
  local git_build_number=""

  BUILD_VERSION="${BUILD_VERSION:-$(read_plist_value "${APP_INFO_PLIST_SRC}" "CFBundleShortVersionString")}"
  if [[ -z "${BUILD_NUMBER}" ]]; then
    if [[ -n "${GITHUB_RUN_NUMBER:-}" ]]; then
      BUILD_NUMBER="${GITHUB_RUN_NUMBER}"
    else
      git_build_number="$(git -C "${REPO_ROOT}" rev-list --count HEAD 2>/dev/null || true)"
      if [[ "${git_build_number}" =~ ^[0-9]+$ ]]; then
        BUILD_NUMBER="${git_build_number}"
      else
        BUILD_NUMBER="$(read_plist_value "${APP_INFO_PLIST_SRC}" "CFBundleVersion")"
      fi
    fi
  fi
  if [[ -z "${BUILD_VERSION}" || -z "${BUILD_NUMBER}" ]]; then
    echo "[ERROR] 无法解析发布版本号或构建号，请通过 --version 与 --build-number 显式传入。" >&2
    return 1
  fi
  if [[ ! "${BUILD_VERSION}" =~ ${SEMVER_REGEX} ]]; then
    echo "[ERROR] --version 不符合 SemVer 规范：${BUILD_VERSION}（期望匹配 ${SEMVER_REGEX}）" >&2
    return 1
  fi
  if [[ ! "${BUILD_NUMBER}" =~ ${BUILD_NUMBER_REGEX} ]]; then
    echo "[ERROR] --build-number 必须为纯数字：${BUILD_NUMBER}（期望匹配 ${BUILD_NUMBER_REGEX}）" >&2
    return 1
  fi
  echo "[INFO] 目标版本：v${BUILD_VERSION} (build ${BUILD_NUMBER})，变体：${BUILD_VARIANT}，架构：${BUILD_ARCH}"
}

# 按需编译 Web 画布生产静态产物并校验输出目录。
build_canvas_assets() {
  if [[ "${SKIP_CANVAS}" == "true" ]]; then
    echo "[INFO] 已启用 --skip-canvas，跳过 Canvas 编译并复用 ${CANVAS_DIST_DIR}..."
  else
    echo "[INFO] 编译 Canvas 生产静态产物..."
    pnpm --dir "${CANVAS_DIR}" build
  fi
  [[ -f "${CANVAS_DIST_DIR}/index.html" ]] || { echo "[ERROR] Canvas 构建产物缺少 index.html。" >&2; return 1; }
}

# 按指定架构编译 macOS Release 可执行文件并返回产物所在目录。
build_macos_binary() {
  local -a arch_flags=()
  echo "[INFO] 编译 macOS Release 二进制（arch=${BUILD_ARCH}）..." >&2
  case "${BUILD_ARCH}" in
    universal) arch_flags=(--arch arm64 --arch x86_64) ;;
    arm64) arch_flags=(--arch arm64) ;;
    x86_64) arch_flags=(--arch x86_64) ;;
  esac
  swift build -c release ${arch_flags[@]+"${arch_flags[@]}"} --package-path "${MACOS_DIR}" >&2
  swift build -c release ${arch_flags[@]+"${arch_flags[@]}"} --show-bin-path --package-path "${MACOS_DIR}"
}

# 将现有 .icns 或由高清 PNG 编译生成的图标嵌入 App Bundle。
embed_app_icon() {
  if [[ -f "${APP_ICON_ICNS_SRC}" ]]; then
    cp "${APP_ICON_ICNS_SRC}" "${APP_ICON_DEST}"
    ICON_EXPECTED="true"
    echo "[INFO] 已嵌入应用图标：${APP_ICON_ICNS_SRC}"
    return 0
  fi
  if [[ -f "${APP_ICON_PNG_SRC}" ]] && command -v iconutil >/dev/null 2>&1; then
    echo "[INFO] 未找到预编译 AppIcon.icns，正从 AppIcon.png 自动编译..."
    "${ICON_GENERATOR_SCRIPT}" --from-image "${APP_ICON_PNG_SRC}" --icns-output "${APP_ICON_DEST}"
    ICON_EXPECTED="true"
    return 0
  fi
  echo "[WARN] 未检测到 AppIcon.icns 或可编译的 AppIcon.png，跳过自定义图标嵌入。"
}

# 将内置 Rust 微 SDK 源码与 Cargo.toml 嵌入 App Bundle Resources 目录。
embed_rust_sdk_sources() {
  mkdir -p "${APP_RUST_SDK_RESOURCES_DIR}/src"
  cp "${RUST_SDK_LIB_SRC}" "${APP_RUST_SDK_RESOURCES_DIR}/src/lib.rs"
  cp "${RUST_SDK_CARGO_SRC}" "${APP_RUST_SDK_RESOURCES_DIR}/Cargo.toml"
  echo "[INFO] 已将内置 Rust 微 SDK 源码嵌入至 ${APP_RUST_SDK_RESOURCES_DIR}"
}

# 在 full-arm64 变体下将便携 Rust 工具链嵌入 Contents/Helpers/rust-toolchain/。
embed_rust_toolchain() {
  if [[ "${BUILD_VARIANT}" != "${VARIANT_FULL_ARM64}" ]]; then
    return 0
  fi
  mkdir -p "${APP_TOOLCHAIN_DIR}"
  ditto "${TOOLCHAIN_DIR}" "${APP_TOOLCHAIN_DIR}"
  echo "[INFO] 已将便携 Rust 工具链嵌入至 ${APP_TOOLCHAIN_DIR}"
}

# 组装标准 macOS App Bundle 并向产物 Info.plist 写入版本与图标元数据。
assemble_macos_app_bundle() {
  local bin_dir
  bin_dir="$(build_macos_binary)"

  rm -rf "${APP_BUNDLE_DIR}"
  mkdir -p "${APP_MACOS_DIR}" "${APP_CANVAS_RESOURCES_DIR}"

  if [[ -f "${bin_dir}/${APP_NAME}" ]]; then
    cp "${bin_dir}/${APP_NAME}" "${APP_MACOS_DIR}/${APP_NAME}"
  elif [[ -f "${bin_dir}/${APP_NAME}App" ]]; then
    cp "${bin_dir}/${APP_NAME}App" "${APP_MACOS_DIR}/${APP_NAME}"
  else
    echo "[ERROR] 未在 ${bin_dir} 中找到 ${APP_NAME} 或 ${APP_NAME}App 可执行文件。" >&2
    return 1
  fi
  chmod +x "${APP_MACOS_DIR}/${APP_NAME}"

  cp -R "${CANVAS_DIST_DIR}/." "${APP_CANVAS_RESOURCES_DIR}/"
  cp "${APP_INFO_PLIST_SRC}" "${APP_INFO_PLIST_DEST}"
  set_plist_string "${APP_INFO_PLIST_DEST}" "CFBundleShortVersionString" "${BUILD_VERSION}"
  set_plist_string "${APP_INFO_PLIST_DEST}" "CFBundleVersion" "${BUILD_NUMBER}"
  set_plist_string "${APP_INFO_PLIST_DEST}" "CFBundleIconFile" "${APP_ICON_NAME}"
  embed_app_icon
  embed_rust_sdk_sources
  embed_rust_toolchain
}

# 在未显式指定签名身份且未启用 ad-hoc 时自动探测本机固定发布证书。
autodetect_fixed_signing_identity() {
  if [[ -n "${CODESIGN_IDENTITY:-}" || "${CODESIGN_MODE:-}" == "${SIGNING_MODE_ADHOC}" || "${ALLOW_ADHOC}" == "true" ]]; then
    return 0
  fi

  local find_output=""
  local line=""
  local identity_name=""
  local dev_id_match=""
  local release_cert_match=""

  if [[ -n "${CODESIGN_KEYCHAIN:-}" ]]; then
    find_output="$(security find-identity -v -p codesigning "${CODESIGN_KEYCHAIN}" 2>/dev/null || true)"
  else
    find_output="$(security find-identity -v -p codesigning 2>/dev/null || true)"
  fi

  while IFS= read -r line; do
    identity_name="$(printf '%s\n' "${line}" | sed -n 's/^[[:space:]]*[0-9][0-9]*)[[:space:]]*[0-9A-Fa-f]\{40\}[[:space:]]*"\([^"]*\)".*/\1/p')"
    [[ -n "${identity_name}" ]] || continue
    if [[ -z "${dev_id_match}" && "${identity_name}" == "${DEVELOPER_ID_PREFIX}"* ]]; then
      dev_id_match="${identity_name}"
    elif [[ -z "${release_cert_match}" && "${identity_name}" == "${DEFAULT_RELEASE_CERT_NAME}" ]]; then
      release_cert_match="${identity_name}"
    fi
  done <<< "${find_output}"

  if [[ -n "${dev_id_match}" ]]; then
    CODESIGN_IDENTITY="${dev_id_match}"
    echo "[INFO] 已自动探测到本机固定发布证书（Developer ID）：${CODESIGN_IDENTITY}"
  elif [[ -n "${release_cert_match}" ]]; then
    CODESIGN_IDENTITY="${release_cert_match}"
    echo "[INFO] 已自动探测到本机固定发布证书：${CODESIGN_IDENTITY}"
  fi
}

# 输出缺少固定签名证书时的防呆阻断错误与操作指引。
print_missing_fixed_signing_error() {
  cat <<EOF
[ERROR] 未检测到固定发布签名证书（Developer ID Application 或 "${DEFAULT_RELEASE_CERT_NAME}"），已中止构建以禁止静默降级为 ad-hoc 签名。
[ERROR] 静默 ad-hoc 签名会产生临时 cdhash，导致每次更新后 macOS TCC 隐私授权（文件/自动化）与钥匙串权限全部丢失。
[HINT]  请按以下任一方式处理：
  1) 将与 Release CD 同一份 SmartDesktop-Signing.p12 导入本机登录钥匙串，或通过环境变量 CODESIGN_IDENTITY 指定固定发布证书；
  2) 仅在一次性不安装到 /Applications 的临时调试场景下，显式传入 --allow-adhoc 允许临时 ad-hoc 签名。
EOF
}

# 解析并校验当前构建生效的签名模式（developer-id / self-signed / ad-hoc）。
resolve_signing_mode() {
  local identity="${CODESIGN_IDENTITY:-}"
  local explicit_mode="${CODESIGN_MODE:-}"
  local require_fixed="${REQUIRE_FIXED_SIGNING:-false}"

  if [[ -n "${explicit_mode}" ]]; then
    case "${explicit_mode}" in
      "${SIGNING_MODE_DEVELOPER_ID}"|"${SIGNING_MODE_SELF_SIGNED}")
        [[ -n "${identity}" ]] || { echo "[ERROR] CODESIGN_MODE=${explicit_mode} 需要提供 CODESIGN_IDENTITY。" >&2; return 1; }
        echo "${explicit_mode}"
        return 0
        ;;
      "${SIGNING_MODE_ADHOC}")
        [[ "${require_fixed}" != "true" ]] || { echo "[ERROR] REQUIRE_FIXED_SIGNING=true 禁止 ad-hoc 签名。" >&2; return 1; }
        if [[ "${ALLOW_ADHOC}" != "true" ]]; then
          echo "[ERROR] CODESIGN_MODE=ad-hoc 必须显式传入 --allow-adhoc 确认临时调试模式。" >&2
          return 1
        fi
        echo "${SIGNING_MODE_ADHOC}"
        return 0
        ;;
      *) echo "[ERROR] 不支持的 CODESIGN_MODE：${explicit_mode}" >&2; return 1 ;;
    esac
  fi

  if [[ -z "${identity}" ]]; then
    if [[ "${require_fixed}" == "true" ]]; then
      echo "[ERROR] REQUIRE_FIXED_SIGNING=true 但未提供或探测到固定签名证书（CODESIGN_IDENTITY）。" >&2
      return 1
    fi
    if [[ "${ALLOW_ADHOC}" != "true" ]]; then
      print_missing_fixed_signing_error >&2
      return 1
    fi
    echo "${SIGNING_MODE_ADHOC}"
  elif [[ "${identity}" == "${DEVELOPER_ID_PREFIX}"* ]]; then
    echo "${SIGNING_MODE_DEVELOPER_ID}"
  else
    echo "${SIGNING_MODE_SELF_SIGNED}"
  fi
}

# 在编译前预先完成固定证书探测、签名模式解析与必需文件及指纹校验。
prepare_signing_context() {
  autodetect_fixed_signing_identity
  ACTIVE_SIGNING_MODE="$(resolve_signing_mode)"
  if [[ "${ACTIVE_SIGNING_MODE}" == "${SIGNING_MODE_DEVELOPER_ID}" ]]; then
    [[ -f "${APP_ENTITLEMENTS_PATH}" ]] || { echo "[ERROR] 缺少 Developer ID 签名所需的 Entitlements 文件：${APP_ENTITLEMENTS_PATH}" >&2; return 1; }
  elif [[ "${ACTIVE_SIGNING_MODE}" == "${SIGNING_MODE_SELF_SIGNED}" ]]; then
    ACTIVE_SELF_SIGNED_SHA1="$(resolve_self_signed_cert_sha1)"
  fi
}

# 提取并严格校验固定自签名证书的 40 位十六进制叶节点 SHA-1 指纹。
resolve_self_signed_cert_sha1() {
  local raw_sha1="${CODESIGN_CERT_SHA1:-}"
  local cert_output=""

  if [[ -z "${raw_sha1}" ]]; then
    if [[ -n "${CODESIGN_KEYCHAIN:-}" ]]; then
      cert_output="$(security find-certificate -c "${CODESIGN_IDENTITY}" -Z "${CODESIGN_KEYCHAIN}" 2>/dev/null || true)"
    else
      cert_output="$(security find-certificate -c "${CODESIGN_IDENTITY}" -Z 2>/dev/null || true)"
    fi
    raw_sha1="$(printf '%s\n' "${cert_output}" | awk '/SHA-1 hash:/ {print $3; exit}')"
  fi

  raw_sha1="$(printf '%s' "${raw_sha1}" | tr -d '[:space:]:' | tr '[:upper:]' '[:lower:]')"
  if [[ ! "${raw_sha1}" =~ ^[0-9a-f]{40}$ ]]; then
    echo "[ERROR] 无法为固定自签名证书 '${CODESIGN_IDENTITY}' 提取有效 40 位 SHA-1 指纹，已中止以防退回 cdhash。" >&2
    return 1
  fi
  echo "${raw_sha1}"
}

# 按路径深度降序扫描目录内指定类别的文件（dylib / helper-exec / helper-data / all-macho）。
collect_bundle_files() {
  local search_root="$1"
  local kind="$2"
  local file_path=""
  local file_desc=""

  [[ -d "${search_root}" ]] || return 0
  while IFS= read -r -d '' file_path; do
    file_desc="$(file -b "${file_path}")"
    case "${kind}" in
      dylib)
        [[ "${file_desc}" == *"Mach-O"* && ( "${file_path}" == *.dylib || "${file_path}" == *.so ) ]] || continue
        ;;
      helper-exec)
        [[ "${file_desc}" == *"Mach-O"* && "${file_path}" != *.dylib && "${file_path}" != *.so ]] || continue
        ;;
      helper-data)
        [[ "${file_desc}" != *"Mach-O"* ]] || continue
        ;;
      all-macho)
        [[ "${file_desc}" == *"Mach-O"* ]] || continue
        ;;
    esac
    printf '%s\n' "${file_path}"
  done < <(find "${search_root}" -type f ! -type l -print0) \
    | awk -F/ '{print NF "\t" $0}' \
    | sort -rn -k1,1 \
    | cut -f2-
}

# 对单个 Mach-O 目标、Helpers 子文件或外层 App Bundle 执行无 --deep 的精确代码签名。
sign_single_target() {
  local target_path="$1"
  local target_role="$2"
  local -a keychain_args=()
  local -a entitlement_args=()
  local req_expr=""

  if [[ -n "${CODESIGN_KEYCHAIN:-}" ]]; then
    keychain_args=(--keychain "${CODESIGN_KEYCHAIN}")
  fi

  case "${ACTIVE_SIGNING_MODE}" in
    "${SIGNING_MODE_DEVELOPER_ID}")
      if [[ "${target_role}" == "bundle" || "${target_path}" == "${APP_MACOS_DIR}/${APP_NAME}" ]]; then
        [[ -f "${APP_ENTITLEMENTS_PATH}" ]] || { echo "[ERROR] 缺少 Developer ID 签名所需的 Entitlements 文件：${APP_ENTITLEMENTS_PATH}" >&2; return 1; }
        entitlement_args=(--entitlements "${APP_ENTITLEMENTS_PATH}")
      fi
      codesign --force --options runtime --timestamp \
        ${keychain_args[@]+"${keychain_args[@]}"} \
        ${entitlement_args[@]+"${entitlement_args[@]}"} \
        --sign "${CODESIGN_IDENTITY}" "${target_path}"
      ;;
    "${SIGNING_MODE_SELF_SIGNED}")
      if [[ "${target_role}" == "bundle" ]]; then
        req_expr="=designated => identifier \"${APP_BUNDLE_ID}\" and certificate leaf = H\"${ACTIVE_SELF_SIGNED_SHA1}\""
        codesign --force ${keychain_args[@]+"${keychain_args[@]}"} \
          --requirements "${req_expr}" --sign "${CODESIGN_IDENTITY}" "${target_path}"
      else
        codesign --force ${keychain_args[@]+"${keychain_args[@]}"} \
          --sign "${CODESIGN_IDENTITY}" "${target_path}"
      fi
      ;;
    "${SIGNING_MODE_ADHOC}")
      codesign --force --sign - "${target_path}"
      ;;
  esac
}

# 在 full-arm64 变体 Inside-Out 签名后重算内嵌工具链 manifest.json 哈希并重签清单文件。
regenerate_bundled_toolchain_manifest() {
  if [[ "${BUILD_VARIANT}" != "${VARIANT_FULL_ARM64}" ]]; then
    return 0
  fi
  local manifest_path="${APP_TOOLCHAIN_DIR}/manifest.json"
  [[ -f "${manifest_path}" ]] || { echo "[ERROR] 缺少内嵌工具链清单：${manifest_path}" >&2; return 1; }
  command -v python3 >/dev/null 2>&1 || { echo "[ERROR] 缺少 python3，无法重算内嵌工具链 manifest.json。" >&2; return 1; }

  python3 - "${APP_TOOLCHAIN_DIR}" "${manifest_path}" <<'PY'
import datetime, hashlib, json, os, sys
root_dir, manifest_path = sys.argv[1:3]
with open(manifest_path, "r", encoding="utf-8") as fh:
    existing = json.load(fh)
entries = {}
for dirpath, _, filenames in os.walk(root_dir):
    for name in sorted(filenames):
        full_path = os.path.join(dirpath, name)
        rel_path = os.path.relpath(full_path, root_dir).replace(os.sep, "/")
        if rel_path == "manifest.json":
            continue
        h = hashlib.sha256()
        with open(full_path, "rb") as fh:
            for chunk in iter(lambda: fh.read(65536), b""):
                h.update(chunk)
        entries[rel_path] = {
            "sha256": h.hexdigest(),
            "size": os.path.getsize(full_path),
        }
payload = dict(existing)
payload["generatedAt"] = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
payload["fileCount"] = len(entries)
payload["files"] = dict(sorted(entries.items()))
with open(manifest_path, "w", encoding="utf-8") as fh:
    json.dump(payload, fh, indent=2)
    fh.write("\n")
PY
  sign_single_target "${manifest_path}" "nested"
  echo "[INFO] 已在 Inside-Out 重签后更新并重签内嵌工具链清单：${manifest_path}"
}

# 严格按 Inside-Out 顺序逐一签名全部动态库、Helpers 子文件与可执行 Mach-O、主程序与外层 .app（禁用 --deep）。
sign_app_bundle() {
  local target=""
  local dylib_count=0
  local helper_data_count=0
  local helper_exec_count=0

  if [[ -z "${ACTIVE_SIGNING_MODE}" ]]; then
    prepare_signing_context
  fi
  case "${ACTIVE_SIGNING_MODE}" in
    "${SIGNING_MODE_DEVELOPER_ID}")
      echo "[INFO] Inside-Out 签名模式：Apple Developer ID Application（${CODESIGN_IDENTITY}，Entitlements=${APP_ENTITLEMENTS_PATH}）"
      ;;
    "${SIGNING_MODE_SELF_SIGNED}")
      if [[ -z "${ACTIVE_SELF_SIGNED_SHA1}" ]]; then
        ACTIVE_SELF_SIGNED_SHA1="$(resolve_self_signed_cert_sha1)"
      fi
      echo "[INFO] Inside-Out 签名模式：固定自签名证书（${CODESIGN_IDENTITY}，SHA-1=${ACTIVE_SELF_SIGNED_SHA1}）"
      ;;
    "${SIGNING_MODE_ADHOC}")
      echo "[WARN] 已显式启用 --allow-adhoc，执行本地临时 Inside-Out ad-hoc 签名（请勿安装覆盖 /Applications，以免丢失 TCC 与钥匙串授权）。"
      ;;
  esac

  while IFS= read -r target; do
    [[ -n "${target}" ]] || continue
    sign_single_target "${target}" "nested"
    dylib_count=$((dylib_count + 1))
  done < <(collect_bundle_files "${APP_CONTENTS_DIR}" "dylib")

  while IFS= read -r target; do
    [[ -n "${target}" ]] || continue
    sign_single_target "${target}" "nested"
    helper_data_count=$((helper_data_count + 1))
  done < <(collect_bundle_files "${APP_HELPERS_DIR}" "helper-data")

  while IFS= read -r target; do
    [[ -n "${target}" ]] || continue
    sign_single_target "${target}" "nested"
    helper_exec_count=$((helper_exec_count + 1))
  done < <(collect_bundle_files "${APP_HELPERS_DIR}" "helper-exec")

  regenerate_bundled_toolchain_manifest
  sign_single_target "${APP_MACOS_DIR}/${APP_NAME}" "nested"
  sign_single_target "${APP_BUNDLE_DIR}" "bundle"

  echo "[INFO] Inside-Out 签名完成：${dylib_count} 个动态库 + ${helper_exec_count} 个 Helpers Mach-O + ${helper_data_count} 个 Helpers 附属文件 + 主程序 + 外层 .app。"
  verify_app_signature
}

# 严格校验 Bundle 内零未签名 Mach-O、外层签名完整性与 Designated Requirement。
verify_app_signature() {
  local macho_path=""
  local total_macho=0
  local unsigned_count=0
  local req_output=""
  local entitlements_output=""

  while IFS= read -r macho_path; do
    [[ -n "${macho_path}" ]] || continue
    total_macho=$((total_macho + 1))
    if ! codesign --verify --strict "${macho_path}" >/dev/null 2>&1; then
      echo "[ERROR] 检测到未签名或签名损坏的 Mach-O：${macho_path}" >&2
      unsigned_count=$((unsigned_count + 1))
    fi
  done < <(collect_bundle_files "${APP_BUNDLE_DIR}" "all-macho")

  if [[ "${total_macho}" -eq 0 ]]; then
    echo "[ERROR] App Bundle 内未扫描到任何 Mach-O 文件。" >&2
    return 1
  fi
  if [[ "${unsigned_count}" -gt 0 ]]; then
    echo "[ERROR] 存在 ${unsigned_count} 个未通过签名校验的 Mach-O（共扫描 ${total_macho} 个）。" >&2
    return 1
  fi

  codesign --verify --strict --verbose=4 "${APP_BUNDLE_DIR}"
  req_output="$(codesign -d -r - "${APP_BUNDLE_DIR}" 2>&1)"
  echo "[INFO] 签名 Designated Requirement 校验输出："
  printf '%s\n' "${req_output}"

  if [[ "${ACTIVE_SIGNING_MODE}" != "${SIGNING_MODE_ADHOC}" ]]; then
    if printf '%s\n' "${req_output}" | grep -qi "cdhash"; then
      echo "[ERROR] 固定证书签名模式下 Designated Requirement 意外退化为 cdhash，已中止发布。" >&2
      return 1
    fi
  fi
  if [[ "${ACTIVE_SIGNING_MODE}" == "${SIGNING_MODE_SELF_SIGNED}" ]]; then
    if ! printf '%s\n' "${req_output}" | grep -q 'certificate leaf = H"'; then
      echo "[ERROR] 自签名模式 Designated Requirement 缺少固定叶证书指纹（certificate leaf = H\"...\"）。" >&2
      return 1
    fi
  fi
  if [[ "${ACTIVE_SIGNING_MODE}" == "${SIGNING_MODE_DEVELOPER_ID}" ]]; then
    entitlements_output="$(codesign -d --entitlements - "${APP_BUNDLE_DIR}" 2>&1 || true)"
    if ! printf '%s\n' "${entitlements_output}" | grep -q "${APPLE_EVENTS_ENTITLEMENT}"; then
      echo "[ERROR] Developer ID 签名产物缺少必需权限声明：${APPLE_EVENTS_ENTITLEMENT}" >&2
      return 1
    fi
  fi
  echo "[INFO] 代码签名校验通过（mode=${ACTIVE_SIGNING_MODE}，已逐一校验 ${total_macho} 个 Mach-O，0 个未签名）。"
}

# 校验产物可执行文件、Info.plist 版本号、内嵌画布、微 SDK 源码、图标与可选工具链完整性。
verify_app_bundle() {
  [[ -x "${APP_MACOS_DIR}/${APP_NAME}" ]] || { echo "[ERROR] 缺少可执行文件 ${APP_MACOS_DIR}/${APP_NAME}" >&2; return 1; }
  [[ -f "${APP_CANVAS_RESOURCES_DIR}/index.html" ]] || { echo "[ERROR] 缺少内嵌画布入口 index.html" >&2; return 1; }
  [[ -f "${APP_RUST_SDK_RESOURCES_DIR}/src/lib.rs" ]] || { echo "[ERROR] 缺少内嵌 Rust 微 SDK 源码：${APP_RUST_SDK_RESOURCES_DIR}/src/lib.rs" >&2; return 1; }
  [[ -f "${APP_RUST_SDK_RESOURCES_DIR}/Cargo.toml" ]] || { echo "[ERROR] 缺少内嵌 Rust 微 SDK Cargo.toml：${APP_RUST_SDK_RESOURCES_DIR}/Cargo.toml" >&2; return 1; }
  echo "[INFO] 内嵌 Rust 微 SDK 源码校验通过：${APP_RUST_SDK_RESOURCES_DIR}"

  local actual_version actual_build actual_icon
  actual_version="$(read_plist_value "${APP_INFO_PLIST_DEST}" "CFBundleShortVersionString")"
  actual_build="$(read_plist_value "${APP_INFO_PLIST_DEST}" "CFBundleVersion")"
  actual_icon="$(read_plist_value "${APP_INFO_PLIST_DEST}" "CFBundleIconFile")"

  [[ "${actual_version}" == "${BUILD_VERSION}" ]] || { echo "[ERROR] Info.plist 版本号不匹配：${actual_version}" >&2; return 1; }
  [[ "${actual_build}" == "${BUILD_NUMBER}" ]] || { echo "[ERROR] Info.plist 构建号不匹配：${actual_build}" >&2; return 1; }
  [[ "${actual_icon}" == "${APP_ICON_NAME}" ]] || { echo "[ERROR] Info.plist 图标名不匹配：${actual_icon}" >&2; return 1; }

  if [[ -f "${APP_ICON_DEST}" ]]; then
    echo "[INFO] 应用图标校验通过：${APP_ICON_DEST}"
  elif [[ "${ICON_EXPECTED}" == "true" ]]; then
    echo "[ERROR] 校验失败：缺少预期应用图标文件 ${APP_ICON_DEST}" >&2
    return 1
  fi

  if [[ "${BUILD_VARIANT}" == "${VARIANT_FULL_ARM64}" ]]; then
    verify_portable_toolchain_dir "${APP_TOOLCHAIN_DIR}"
    echo "[INFO] 内嵌便携 Rust 工具链完整性校验通过：${APP_TOOLCHAIN_DIR}"
  fi
  echo "[INFO] App Bundle 完整性校验通过。"
}

# 将当前 App Bundle 打包为标准分发 .zip 压缩包。
build_release_zip() {
  local zip_path="$1"
  rm -f "${zip_path}"
  echo "[INFO] 生成分发压缩包：${zip_path}"
  ditto -c -k --sequesterRsrc --keepParent "${APP_BUNDLE_DIR}" "${zip_path}"
}

# 清理打包 .dmg 期间创建的临时暂存目录。
cleanup_dmg_staging_dir() {
  if [[ -n "${DMG_STAGING_DIR}" && -d "${DMG_STAGING_DIR}" ]]; then
    rm -rf "${DMG_STAGING_DIR}"
    DMG_STAGING_DIR=""
  fi
}

# 将当前 App Bundle 打包为含 Applications 软链接的拖拽安装 .dmg。
build_release_dmg() {
  local dmg_path="$1"

  rm -f "${dmg_path}"
  echo "[INFO] 生成拖拽安装磁盘镜像：${dmg_path}"
  DMG_STAGING_DIR="$(mktemp -d "${TMPDIR:-/tmp}/smartdesktop-dmg.XXXXXX")"
  trap cleanup_dmg_staging_dir EXIT
  ditto "${APP_BUNDLE_DIR}" "${DMG_STAGING_DIR}/${APP_NAME}.app"
  ln -s /Applications "${DMG_STAGING_DIR}/Applications"
  hdiutil create -volname "${APP_NAME} ${BUILD_VERSION}" -srcfolder "${DMG_STAGING_DIR}" -ov -format UDZO "${dmg_path}" >/dev/null
  cleanup_dmg_staging_dir
  trap - EXIT
}

# 在输出根目录生成仅包含文件名的 SHA256SUMS.txt 清单。
write_sha256_sums() {
  local zip_name="$1"
  local dmg_name="$2"
  local sums_path="${OUTPUT_ROOT}/${SHA256_SUMS_NAME}"

  rm -f "${sums_path}"
  echo "[INFO] 生成 SHA-256 校验和文件：${sums_path}"
  (cd "${OUTPUT_ROOT}" && shasum -a 256 "${zip_name}" "${dmg_name}" > "${SHA256_SUMS_NAME}")
}

# 在 Developer ID 模式且公证凭据齐全时执行 Apple 公证、装订票据并重打包 .zip 与校验和。
notarize_and_staple_if_configured() {
  local zip_name="$1"
  local dmg_name="$2"
  local zip_path="${OUTPUT_ROOT}/${zip_name}"
  local dmg_path="${OUTPUT_ROOT}/${dmg_name}"
  local -a notary_args=()

  if [[ "${ACTIVE_SIGNING_MODE}" != "${SIGNING_MODE_DEVELOPER_ID}" ]]; then
    return 0
  fi

  if [[ -n "${APPLE_NOTARY_KEYCHAIN_PROFILE:-}" ]]; then
    notary_args=(--keychain-profile "${APPLE_NOTARY_KEYCHAIN_PROFILE}")
    if [[ -n "${APPLE_NOTARY_KEYCHAIN:-}" ]]; then
      notary_args+=(--keychain "${APPLE_NOTARY_KEYCHAIN}")
    fi
    echo "[INFO] 使用钥匙串公证配置（APPLE_NOTARY_KEYCHAIN_PROFILE）提交磁盘镜像至 Apple Notary Service：${dmg_path}"
  elif [[ -n "${APPLE_ID:-}" && -n "${APPLE_APP_SPECIFIC_PASSWORD:-}" && -n "${APPLE_TEAM_ID:-}" ]]; then
    echo "[WARN] 正在使用 APPLE_APP_SPECIFIC_PASSWORD 兼容回退提交公证，建议改用 APPLE_NOTARY_KEYCHAIN_PROFILE 以避免命令行参数暴露密码。"
    echo "[INFO] 提交磁盘镜像至 Apple Notary Service 进行公证：${dmg_path}"
    notary_args=(--apple-id "${APPLE_ID}" --password "${APPLE_APP_SPECIFIC_PASSWORD}" --team-id "${APPLE_TEAM_ID}")
  else
    echo "[INFO] 未配置完整 Apple 公证凭据（APPLE_NOTARY_KEYCHAIN_PROFILE 或 APPLE_ID/APPLE_APP_SPECIFIC_PASSWORD/APPLE_TEAM_ID），跳过可选公证。"
    return 0
  fi

  xcrun notarytool submit "${dmg_path}" "${notary_args[@]}" --wait

  echo "[INFO] 向 App Bundle 与 DMG 装订 Apple 公证票据..."
  xcrun stapler staple "${APP_BUNDLE_DIR}"
  xcrun stapler staple "${dmg_path}"

  echo "[INFO] 使用已装订票据的 App Bundle 重新打包 .zip 并重算 SHA256SUMS.txt..."
  build_release_zip "${zip_path}"
  write_sha256_sums "${zip_name}" "${dmg_name}"
}

# 将已签名的 App Bundle 打包为 .zip、拖拽安装 .dmg 与标准 SHA256SUMS.txt。
package_release_artifacts() {
  if [[ "${SHOULD_PACKAGE}" != "true" ]]; then
    return 0
  fi

  local artifact_suffix="${BUILD_ARCH}"
  if [[ "${BUILD_VARIANT}" == "${VARIANT_FULL_ARM64}" ]]; then
    artifact_suffix="arm64-full"
  fi

  local zip_name dmg_name zip_path dmg_path sums_path
  zip_name="${APP_NAME}-${BUILD_VERSION}-macos-${artifact_suffix}.zip"
  dmg_name="${APP_NAME}-${BUILD_VERSION}-macos-${artifact_suffix}.dmg"
  zip_path="${OUTPUT_ROOT}/${zip_name}"
  dmg_path="${OUTPUT_ROOT}/${dmg_name}"
  sums_path="${OUTPUT_ROOT}/${SHA256_SUMS_NAME}"

  build_release_zip "${zip_path}"
  build_release_dmg "${dmg_path}"
  write_sha256_sums "${zip_name}" "${dmg_name}"
  notarize_and_staple_if_configured "${zip_name}" "${dmg_name}"

  echo "[PASS] 分发安装包已生成："
  echo "  - ${zip_path}"
  echo "  - ${dmg_path}"
  echo "  - ${sums_path}"
}

# 执行端到端发布编译、Inside-Out 签名、校验与可选安装包生成流程。
main() {
  parse_args "$@"
  verify_projects_initialized
  resolve_version_metadata
  prepare_signing_context
  build_canvas_assets
  assemble_macos_app_bundle
  sign_app_bundle
  verify_app_bundle
  package_release_artifacts
  echo "[PASS] 发布产物已生成：${APP_BUNDLE_DIR}"
}

main "$@"
