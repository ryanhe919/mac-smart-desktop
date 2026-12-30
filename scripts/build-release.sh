#!/usr/bin/env bash
# 编译 Web 画布与 macOS Release 应用，支持多架构构建、三模式签名、可选公证与安装包生成。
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
readonly APP_MACOS_DIR="${APP_BUNDLE_DIR}/Contents/MacOS" # App Bundle 二进制存放目录路径
readonly APP_RESOURCES_DIR="${APP_BUNDLE_DIR}/Contents/Resources" # App Bundle 资源根目录路径
readonly APP_CANVAS_RESOURCES_DIR="${APP_RESOURCES_DIR}/canvas" # App Bundle 内嵌画布静态资源目录路径
readonly APP_INFO_PLIST_SRC="${MACOS_DIR}/Sources/SmartDesktopApp/Resources/Info.plist" # 原生壳 Info.plist 源文件路径
readonly APP_INFO_PLIST_DEST="${APP_BUNDLE_DIR}/Contents/Info.plist" # 产物内 Info.plist 目标路径
readonly APP_ICON_ICNS_SRC="${MACOS_DIR}/Sources/SmartDesktopApp/Resources/AppIcon.icns" # 源应用 .icns 图标路径
readonly APP_ICON_PNG_SRC="${MACOS_DIR}/Sources/SmartDesktopApp/Resources/AppIcon.png" # 源应用高清 PNG 图标路径
readonly APP_ICON_DEST="${APP_RESOURCES_DIR}/AppIcon.icns" # 产物内应用 .icns 图标目标路径
readonly ICON_GENERATOR_SCRIPT="${SCRIPT_DIR}/generate-app-icon.sh" # 图标生成与编译辅助脚本路径
readonly PLIST_BUDDY="/usr/libexec/PlistBuddy" # macOS 系统 PlistBuddy 工具路径
readonly SHA256_SUMS_NAME="SHA256SUMS.txt" # 发布产物校验和清单文件名
readonly DEVELOPER_ID_PREFIX="Developer ID Application:" # Apple Developer ID Application 证书前缀
readonly SIGNING_MODE_DEVELOPER_ID="developer-id" # Developer ID 正式签名模式标识
readonly SIGNING_MODE_SELF_SIGNED="self-signed" # 固定自签名证书签名模式标识
readonly SIGNING_MODE_ADHOC="ad-hoc" # 本地临时 ad-hoc 签名模式标识

BUILD_VERSION="" # 本次构建写入产物的语义化版本号
BUILD_NUMBER="" # 本次构建写入产物的整数构建号
BUILD_ARCH="native" # 本次编译目标架构（native/universal/arm64/x86_64）
SHOULD_PACKAGE="false" # 是否生成 zip、dmg 与 SHA256SUMS 发布包
SKIP_CANVAS="false" # 是否跳过 Canvas 前端编译步骤
ICON_EXPECTED="false" # 源目录存在可用图标时标记产物必须包含图标文件
ACTIVE_SIGNING_MODE="" # 本次实际执行的签名模式

# 打印构建脚本用法与可选参数说明。
print_usage() {
  cat <<'EOF'
用法: ./scripts/build-release.sh [选项]

选项:
  --version <semver>                     指定发布版本号（默认读取源 Info.plist）
  --build-number <int>                   指定 CFBundleVersion（默认读取 GITHUB_RUN_NUMBER 或源 Info.plist）
  --arch <native|universal|arm64|x86_64> 指定编译架构（默认: native）
  --package                              组装后生成 .zip、.dmg 与 SHA256SUMS.txt 发布产物
  --skip-canvas                          跳过 Canvas 编译（复用已有 canvas/dist）
  -h, --help                             显示本帮助信息

签名与公证环境变量:
  CODESIGN_IDENTITY / CODESIGN_MODE / CODESIGN_KEYCHAIN / CODESIGN_CERT_SHA1 / REQUIRE_FIXED_SIGNING
  APPLE_ID / APPLE_APP_SPECIFIC_PASSWORD / APPLE_TEAM_ID（Developer ID + --package 可选公证）
EOF
}

# 解析命令行选项并校验目标架构参数合法性。
parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --version) BUILD_VERSION="${2:-}"; shift 2 ;;
      --build-number) BUILD_NUMBER="${2:-}"; shift 2 ;;
      --arch) BUILD_ARCH="${2:-}"; shift 2 ;;
      --package) SHOULD_PACKAGE="true"; shift ;;
      --skip-canvas) SKIP_CANVAS="true"; shift ;;
      -h|--help) print_usage; exit 0 ;;
      *) echo "[ERROR] 未知参数：$1" >&2; print_usage >&2; return 1 ;;
    esac
  done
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

# 校验画布工程、原生工程与 Info.plist 均已完成初始化。
verify_projects_initialized() {
  [[ -f "${CANVAS_DIR}/package.json" ]] || { echo "[ERROR] 缺少 canvas/package.json。" >&2; return 1; }
  [[ -f "${MACOS_DIR}/Package.swift" ]] || { echo "[ERROR] 缺少 macos/Package.swift。" >&2; return 1; }
  [[ -f "${APP_INFO_PLIST_SRC}" ]] || { echo "[ERROR] 缺少原生壳 Info.plist：${APP_INFO_PLIST_SRC}" >&2; return 1; }
}

# 补齐默认版本号与构建号元数据。
resolve_version_metadata() {
  BUILD_VERSION="${BUILD_VERSION:-$(read_plist_value "${APP_INFO_PLIST_SRC}" "CFBundleShortVersionString")}"
  BUILD_NUMBER="${BUILD_NUMBER:-${GITHUB_RUN_NUMBER:-$(read_plist_value "${APP_INFO_PLIST_SRC}" "CFBundleVersion")}}"
  if [[ -z "${BUILD_VERSION}" || -z "${BUILD_NUMBER}" ]]; then
    echo "[ERROR] 无法解析发布版本号或构建号，请通过 --version 与 --build-number 显式传入。" >&2
    return 1
  fi
  echo "[INFO] 目标版本：v${BUILD_VERSION} (build ${BUILD_NUMBER})，架构：${BUILD_ARCH}"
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
        echo "${SIGNING_MODE_ADHOC}"
        return 0
        ;;
      *) echo "[ERROR] 不支持的 CODESIGN_MODE：${explicit_mode}" >&2; return 1 ;;
    esac
  fi

  if [[ -z "${identity}" ]]; then
    [[ "${require_fixed}" != "true" ]] || { echo "[ERROR] REQUIRE_FIXED_SIGNING=true 但未提供 CODESIGN_IDENTITY。" >&2; return 1; }
    echo "${SIGNING_MODE_ADHOC}"
  elif [[ "${identity}" == "${DEVELOPER_ID_PREFIX}"* ]]; then
    echo "${SIGNING_MODE_DEVELOPER_ID}"
  else
    echo "${SIGNING_MODE_SELF_SIGNED}"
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

# 按当前签名模式执行 App Bundle 代码签名并随后校验签名与 Designated Requirement。
sign_app_bundle() {
  local -a keychain_args=()
  local cert_sha1=""
  local req_expr=""

  ACTIVE_SIGNING_MODE="$(resolve_signing_mode)"
  if [[ -n "${CODESIGN_KEYCHAIN:-}" ]]; then
    keychain_args=(--keychain "${CODESIGN_KEYCHAIN}")
  fi

  case "${ACTIVE_SIGNING_MODE}" in
    "${SIGNING_MODE_DEVELOPER_ID}")
      echo "[INFO] 签名模式：Apple Developer ID Application（${CODESIGN_IDENTITY}）"
      codesign --force --deep --options runtime --timestamp \
        ${keychain_args[@]+"${keychain_args[@]}"} \
        --sign "${CODESIGN_IDENTITY}" "${APP_BUNDLE_DIR}"
      ;;
    "${SIGNING_MODE_SELF_SIGNED}")
      cert_sha1="$(resolve_self_signed_cert_sha1)"
      req_expr="=designated => identifier \"${APP_BUNDLE_ID}\" and certificate leaf = H\"${cert_sha1}\""
      echo "[INFO] 签名模式：固定自签名证书（${CODESIGN_IDENTITY}，SHA-1=${cert_sha1}）"
      codesign --force --deep ${keychain_args[@]+"${keychain_args[@]}"} \
        --requirements "${req_expr}" --sign "${CODESIGN_IDENTITY}" "${APP_BUNDLE_DIR}"
      ;;
    "${SIGNING_MODE_ADHOC}")
      echo "[WARN] 未配置固定签名证书，回退至本地 ad-hoc 签名；配置固定证书可消除每次更新后重新索要 TCC 与钥匙串授权。"
      codesign --force --deep --sign - "${APP_BUNDLE_DIR}"
      ;;
  esac

  verify_app_signature
}

# 严格校验 App Bundle 签名有效性并输出 Designated Requirement 以防止退化为 cdhash。
verify_app_signature() {
  local req_output=""

  codesign --verify --deep --strict "${APP_BUNDLE_DIR}"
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
  echo "[INFO] 代码签名与 Designated Requirement 校验通过（mode=${ACTIVE_SIGNING_MODE}）。"
}

# 校验产物可执行文件、Info.plist 版本号、内嵌画布与图标文件完整性。
verify_app_bundle() {
  [[ -x "${APP_MACOS_DIR}/${APP_NAME}" ]] || { echo "[ERROR] 缺少可执行文件 ${APP_MACOS_DIR}/${APP_NAME}" >&2; return 1; }
  [[ -f "${APP_CANVAS_RESOURCES_DIR}/index.html" ]] || { echo "[ERROR] 缺少内嵌画布入口 index.html" >&2; return 1; }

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
  echo "[INFO] App Bundle 完整性校验通过。"
}

# 将当前 App Bundle 打包为标准分发 .zip 压缩包。
build_release_zip() {
  local zip_path="$1"
  rm -f "${zip_path}"
  echo "[INFO] 生成分发压缩包：${zip_path}"
  ditto -c -k --sequesterRsrc --keepParent "${APP_BUNDLE_DIR}" "${zip_path}"
}

# 将当前 App Bundle 打包为含 Applications 软链接的拖拽安装 .dmg。
build_release_dmg() {
  local dmg_path="$1"
  local staging_dir=""

  rm -f "${dmg_path}"
  echo "[INFO] 生成拖拽安装磁盘镜像：${dmg_path}"
  staging_dir="$(mktemp -d "${TMPDIR:-/tmp}/smartdesktop-dmg.XXXXXX")"
  trap 'rm -rf "${staging_dir:-}"' EXIT
  ditto "${APP_BUNDLE_DIR}" "${staging_dir}/${APP_NAME}.app"
  ln -s /Applications "${staging_dir}/Applications"
  hdiutil create -volname "${APP_NAME} ${BUILD_VERSION}" -srcfolder "${staging_dir}" -ov -format UDZO "${dmg_path}" >/dev/null
  rm -rf "${staging_dir}"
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

  if [[ "${ACTIVE_SIGNING_MODE}" != "${SIGNING_MODE_DEVELOPER_ID}" ]]; then
    return 0
  fi
  if [[ -z "${APPLE_ID:-}" || -z "${APPLE_APP_SPECIFIC_PASSWORD:-}" || -z "${APPLE_TEAM_ID:-}" ]]; then
    echo "[INFO] 未配置完整 Apple 公证凭据（APPLE_ID/APPLE_APP_SPECIFIC_PASSWORD/APPLE_TEAM_ID），跳过可选公证。"
    return 0
  fi

  echo "[INFO] 提交磁盘镜像至 Apple Notary Service 进行公证：${dmg_path}"
  xcrun notarytool submit "${dmg_path}" \
    --apple-id "${APPLE_ID}" \
    --password "${APPLE_APP_SPECIFIC_PASSWORD}" \
    --team-id "${APPLE_TEAM_ID}" \
    --wait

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

  local zip_name dmg_name zip_path dmg_path sums_path
  zip_name="${APP_NAME}-${BUILD_VERSION}-macos-${BUILD_ARCH}.zip"
  dmg_name="${APP_NAME}-${BUILD_VERSION}-macos-${BUILD_ARCH}.dmg"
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

# 执行端到端发布编译、签名、校验与可选安装包生成流程。
main() {
  parse_args "$@"
  verify_projects_initialized
  resolve_version_metadata
  build_canvas_assets
  assemble_macos_app_bundle
  sign_app_bundle
  verify_app_bundle
  package_release_artifacts
  echo "[PASS] 发布产物已生成：${APP_BUNDLE_DIR}"
}

main "$@"
