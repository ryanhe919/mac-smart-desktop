#!/usr/bin/env bash
# 组装、裁剪、可选 Inside-Out 签名并隔离冒烟验证 SmartDesktop 便携 Rust 工具链。
set -euo pipefail

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" # 当前脚本目录路径
readonly REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)" # 仓库根目录路径
readonly LINKER_SRC="${REPO_ROOT}/tools/sd-darwin-ld/sd-darwin-ld.c" # 轻量 Darwin 链接驱动源码路径
readonly SYSROOT_SRC="${REPO_ROOT}/tools/darwin-sysroot" # Clean-room MIT Darwin TBD stub 根目录
readonly SDK_SRC="${REPO_ROOT}/tools/sd-plugin-sdk/src/lib.rs" # 纯 std 微 SDK 源码路径
readonly DEFAULT_RUST_VERSION="1.85.0" # 默认锁定的官方 Rust 稳定版本
readonly RUST_DIST_BASE_URL="https://static.rust-lang.org/dist" # Rust 官方 standalone 分发镜像地址
readonly WASM_RUST_TRIPLE="wasm32-wasip1" # 便携工具链 WASM 目标三元组
readonly MIN_MACOS_VERSION="14.0" # sd-darwin-ld 编译目标最低 macOS 版本
readonly DEVELOPER_ID_PREFIX="Developer ID Application:" # Apple Developer ID 证书前缀

readonly PINNED_SHA256_RUSTC_ARM64="2a03e227b57a49d80b43473b6fa2d56ad661ece0d8ffd81f639cd31600d3823e" # Rust 1.85.0 rustc arm64 校验和
readonly PINNED_SHA256_RUSTC_X86_64="19bb6d9608d415779b85100eab92544b0e96d6b84b85b7c3eb4a15df9db1656f" # Rust 1.85.0 rustc x86_64 校验和
readonly PINNED_SHA256_STD_ARM64="7da1367209de00e3fb315c0e76658e3605ee2559892d29851a3159ae7ea1ddc5" # Rust 1.85.0 rust-std arm64 校验和
readonly PINNED_SHA256_STD_X86_64="eefbc63670d44c3825962f7fdf8e00f256ff1f02e22504aba3562e25cea519ec" # Rust 1.85.0 rust-std x86_64 校验和
readonly PINNED_SHA256_STD_WASM32_WASIP1="fa1fad886c3abd76734deeeec3943d173548ac49aff9e7f3be5a9ed8754638e4" # Rust 1.85.0 rust-std wasm32-wasip1 校验和
readonly PINNED_SHA256_CARGO_ARM64="d67766fb2e62214b3ee3faf01dcddddcb48e8d0483c2bb3475a16cb96210afed" # Rust 1.85.0 cargo arm64 校验和
readonly PINNED_SHA256_CARGO_X86_64="97cc257fe6a0c547e51b86011f0059a1904ac5e7abdf8f603ed86ec93cc4a9ac" # Rust 1.85.0 cargo x86_64 校验和

FROM_LOCAL_RUSTC="false" # 是否离线复用本机 rustc sysroot 组装便携工具链
LOCAL_RUSTC_BIN="" # 显式指定的本机 rustc 可执行路径
RUST_VERSION="${DEFAULT_RUST_VERSION}" # 在线模式目标 Rust 版本号
TARGET_ARCH="native" # 目标架构（native / arm64 / x86_64）
OUTPUT_DIR="" # 输出便携工具链目录路径
OUTPUT_ARCHIVE="" # 可选归档输出路径（.tar.zst 或 .tar.gz）
INCLUDE_CARGO="true" # 是否随便携工具链包含 cargo 二进制
WASM_MODE="auto" # wasm32-wasip1 纳入策略（auto / include / exclude）
WASM_TARGET_AVAILABLE="false" # 当前便携工具链是否已成功纳入 wasm32-wasip1 目标与预编译 SDK
RUN_SMOKE_TEST="false" # 是否执行 env -i PATH=/nonexistent 隔离冒烟门禁
SHOULD_SIGN="false" # 是否对工具链内全部 Mach-O 执行 Inside-Out 签名
SIGN_IDENTITY="${CODESIGN_IDENTITY:-}" # Inside-Out 签名身份名称
SIGN_KEYCHAIN="${CODESIGN_KEYCHAIN:-}" # 可选签名临时钥匙串路径

DARWIN_ARCH="" # 规范化后的 Darwin 架构名（arm64 / x86_64）
RUST_TRIPLE="" # 规范化后的 Rust Target Triple
WORK_TMP_DIR="" # 脚本执行期间的临时目录（退出时自动清理）
TOOLCHAIN_VERSION="" # 便携 rustc 实际版本号
TOOLCHAIN_COMMIT_HASH="" # 便携 rustc 实际 commit-hash
SDK_SHA256="" # sd-sdk/src/lib.rs 的 SHA-256 哈希

# 在脚本退出时彻底清理临时下载与冒烟目录。
cleanup_work_dir() {
  if [[ -n "${WORK_TMP_DIR}" && -d "${WORK_TMP_DIR}" ]]; then
    rm -rf "${WORK_TMP_DIR}"
  fi
}

# 打印工具链构建脚本用法与全部命令行参数说明。
print_usage() {
  cat <<'EOF'
用法: ./scripts/prepare-rust-toolchain.sh [选项]

选项:
  --from-local-rustc               离线从本机已装 rustc sysroot 快速组装便携工具链
  --local-rustc <path>             指定本机 rustc 路径（自动启用 --from-local-rustc）
  --rust-version <semver>          指定官方 standalone Rust 版本（默认: 1.85.0）
  --arch <native|arm64|x86_64>     目标架构（默认: native）
  --output-dir <dir>               便携工具链输出目录（默认: dist/rust-toolchain-<arch>）
  --output-archive <path>          打包 .tar.zst（缺 zstd 时自动回退 .tar.gz）并生成 .sha256
  --no-cargo                       裁剪掉 cargo 二进制（仅保留 rustc 单文件编译能力）
  --include-wasm                   强制纳入 wasm32-wasip1 标准库与预编译 WASM SDK（官方拉取模式默认开启）
  --no-wasm                        禁用 wasm32-wasip1 目标（仅组装 macOS 原生目标）
  --sign                           对工具链内全部 Mach-O 执行 Inside-Out 签名（默认取 CODESIGN_IDENTITY 或 ad-hoc）
  --codesign-identity <id>         指定 Inside-Out 签名证书身份（自动启用 --sign）
  --codesign-keychain <path>       指定代码签名使用的钥匙串路径
  --smoke-test                     在 env -i PATH=/nonexistent 隔离环境中编译并运行 SDK 插件冒烟
  -h, --help                       显示本帮助信息
EOF
}

# 解析命令行参数并规范化架构、三元组与默认输出目录。
parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --from-local-rustc) FROM_LOCAL_RUSTC="true"; shift ;;
      --local-rustc) FROM_LOCAL_RUSTC="true"; LOCAL_RUSTC_BIN="${2:-}"; shift 2 ;;
      --rust-version) RUST_VERSION="${2:-}"; shift 2 ;;
      --arch) TARGET_ARCH="${2:-}"; shift 2 ;;
      --output-dir) OUTPUT_DIR="${2:-}"; shift 2 ;;
      --output-archive) OUTPUT_ARCHIVE="${2:-}"; shift 2 ;;
      --no-cargo) INCLUDE_CARGO="false"; shift ;;
      --include-wasm) WASM_MODE="include"; shift ;;
      --no-wasm) WASM_MODE="exclude"; shift ;;
      --sign) SHOULD_SIGN="true"; shift ;;
      --codesign-identity) SHOULD_SIGN="true"; SIGN_IDENTITY="${2:-}"; shift 2 ;;
      --codesign-keychain) SIGN_KEYCHAIN="${2:-}"; shift 2 ;;
      --smoke-test) RUN_SMOKE_TEST="true"; shift ;;
      -h|--help) print_usage; exit 0 ;;
      *) echo "[ERROR] 未知参数：$1" >&2; print_usage >&2; return 1 ;;
    esac
  done

  if [[ "${TARGET_ARCH}" == "native" ]]; then
    TARGET_ARCH="$(uname -m)"
  fi
  case "${TARGET_ARCH}" in
    arm64|aarch64)
      DARWIN_ARCH="arm64"
      RUST_TRIPLE="aarch64-apple-darwin"
      ;;
    x86_64)
      DARWIN_ARCH="x86_64"
      RUST_TRIPLE="x86_64-apple-darwin"
      ;;
    *)
      echo "[ERROR] 不支持的目标架构：${TARGET_ARCH}（仅支持 native / arm64 / x86_64）" >&2
      return 1
      ;;
  esac

  if [[ -z "${OUTPUT_DIR}" ]]; then
    OUTPUT_DIR="${REPO_ROOT}/dist/rust-toolchain-${DARWIN_ARCH}"
  fi
}

# 校验仓库内必需的驱动源码、Clean-room TBD stub 与微 SDK 源文件均存在。
verify_repo_inputs() {
  [[ -f "${LINKER_SRC}" ]] || { echo "[ERROR] 缺少链接驱动源码：${LINKER_SRC}" >&2; return 1; }
  [[ -f "${SYSROOT_SRC}/LICENSE-MIT" ]] || { echo "[ERROR] 缺少 Clean-room MIT 声明：${SYSROOT_SRC}/LICENSE-MIT" >&2; return 1; }
  [[ -f "${SYSROOT_SRC}/usr/lib/libSystem.tbd" ]] || { echo "[ERROR] 缺少 libSystem.tbd：${SYSROOT_SRC}/usr/lib/libSystem.tbd" >&2; return 1; }
  [[ -f "${SDK_SRC}" ]] || { echo "[ERROR] 缺少微 SDK 源码：${SDK_SRC}" >&2; return 1; }
  command -v cc >/dev/null 2>&1 || { echo "[ERROR] 缺少 C 编译器 cc，无法编译 sd-darwin-ld。" >&2; return 1; }
  command -v python3 >/dev/null 2>&1 || { echo "[ERROR] 缺少 python3，无法生成清单与校验 JSON。" >&2; return 1; }
}

# 查询内置锁定 Rust 版本的官方组件 SHA-256 校验和。
lookup_pinned_sha256() {
  local component="$1"
  local target_key="${2:-${DARWIN_ARCH}}"
  if [[ "${RUST_VERSION}" != "${DEFAULT_RUST_VERSION}" ]]; then
    echo ""
    return 0
  fi
  case "${component}:${target_key}" in
    rustc:arm64) echo "${PINNED_SHA256_RUSTC_ARM64}" ;;
    rustc:x86_64) echo "${PINNED_SHA256_RUSTC_X86_64}" ;;
    rust-std:arm64) echo "${PINNED_SHA256_STD_ARM64}" ;;
    rust-std:x86_64) echo "${PINNED_SHA256_STD_X86_64}" ;;
    rust-std:wasm32-wasip1) echo "${PINNED_SHA256_STD_WASM32_WASIP1}" ;;
    cargo:arm64) echo "${PINNED_SHA256_CARGO_ARM64}" ;;
    cargo:x86_64) echo "${PINNED_SHA256_CARGO_X86_64}" ;;
    *) echo "" ;;
  esac
}

# 下载指定官方 standalone Rust 组件并执行严格 SHA-256 校验后解压返回目录。
download_and_verify_component() {
  local component="$1"
  local target_triple="${2:-${RUST_TRIPLE}}"
  local pin_key="${3:-${DARWIN_ARCH}}"
  local tarball_name="${component}-${RUST_VERSION}-${target_triple}.tar.xz"
  local tarball_url="${RUST_DIST_BASE_URL}/${tarball_name}"
  local tarball_path="${WORK_TMP_DIR}/${tarball_name}"
  local extract_dir="${WORK_TMP_DIR}/extract-${component}-${target_triple}"
  local expected_sha=""
  local actual_sha=""

  expected_sha="$(lookup_pinned_sha256 "${component}" "${pin_key}")"
  if [[ -z "${expected_sha}" ]]; then
    echo "[INFO] 正在拉取官方校验和：${tarball_name}.sha256" >&2
    expected_sha="$(curl -fsSL "${tarball_url}.sha256" | awk '{print $1}')"
  fi
  if [[ ! "${expected_sha}" =~ ^[0-9a-f]{64}$ ]]; then
    echo "[ERROR] 无法获取合法 SHA-256 校验和：${tarball_name}" >&2
    return 1
  fi

  echo "[INFO] 正在下载 ${tarball_name}..." >&2
  curl -fsSL --retry 3 --retry-delay 2 "${tarball_url}" -o "${tarball_path}"
  actual_sha="$(shasum -a 256 "${tarball_path}" | awk '{print $1}')"
  if [[ "${actual_sha}" != "${expected_sha}" ]]; then
    echo "[ERROR] ${tarball_name} SHA-256 校验失败：期望 ${expected_sha}，实际 ${actual_sha}" >&2
    return 1
  fi
  echo "[INFO] SHA-256 校验通过：${tarball_name}" >&2

  mkdir -p "${extract_dir}"
  tar -xJf "${tarball_path}" -C "${extract_dir}"
  echo "${extract_dir}/${component}-${RUST_VERSION}-${target_triple}"
}

# 从已准备好的上游组件目录按白名单裁剪复制核心二进制、动态库与 rust-std。
copy_pruned_compiler_layout() {
  local rustc_root="$1"
  local std_lib_dir="$2"
  local cargo_bin_path="$3"
  local lld_src=""
  local dylib=""
  local std_file=""

  rm -rf "${OUTPUT_DIR}"
  mkdir -p "${OUTPUT_DIR}/bin" \
    "${OUTPUT_DIR}/lib/rustlib/${RUST_TRIPLE}/bin" \
    "${OUTPUT_DIR}/lib/rustlib/${RUST_TRIPLE}/lib" \
    "${OUTPUT_DIR}/sdk-stub/usr/lib" \
    "${OUTPUT_DIR}/sd-sdk/src"

  [[ -x "${rustc_root}/bin/rustc" ]] || { echo "[ERROR] 缺少 rustc 可执行文件：${rustc_root}/bin/rustc" >&2; return 1; }
  cp "${rustc_root}/bin/rustc" "${OUTPUT_DIR}/bin/rustc"
  chmod 755 "${OUTPUT_DIR}/bin/rustc"

  if [[ "${INCLUDE_CARGO}" == "true" && -n "${cargo_bin_path}" && -x "${cargo_bin_path}" ]]; then
    cp "${cargo_bin_path}" "${OUTPUT_DIR}/bin/cargo"
    chmod 755 "${OUTPUT_DIR}/bin/cargo"
  fi

  if [[ -x "${rustc_root}/lib/rustlib/${RUST_TRIPLE}/bin/rust-lld" ]]; then
    lld_src="${rustc_root}/lib/rustlib/${RUST_TRIPLE}/bin/rust-lld"
  elif [[ -x "${rustc_root}/bin/rust-lld" ]]; then
    lld_src="${rustc_root}/bin/rust-lld"
  else
    echo "[ERROR] 未找到 rust-lld（检查过 ${rustc_root}/lib/rustlib/${RUST_TRIPLE}/bin/rust-lld）" >&2
    return 1
  fi
  cp "${lld_src}" "${OUTPUT_DIR}/bin/rust-lld"
  chmod 755 "${OUTPUT_DIR}/bin/rust-lld"
  cp "${lld_src}" "${OUTPUT_DIR}/lib/rustlib/${RUST_TRIPLE}/bin/rust-lld"
  chmod 755 "${OUTPUT_DIR}/lib/rustlib/${RUST_TRIPLE}/bin/rust-lld"

  shopt -s nullglob
  for dylib in "${rustc_root}/lib"/librustc_driver*.dylib "${rustc_root}/lib"/libLLVM*.dylib; do
    cp "${dylib}" "${OUTPUT_DIR}/lib/"
    chmod 755 "${OUTPUT_DIR}/lib/$(basename "${dylib}")"
  done

  for std_file in "${std_lib_dir}"/*.rlib "${std_lib_dir}"/*.rmeta; do
    cp "${std_file}" "${OUTPUT_DIR}/lib/rustlib/${RUST_TRIPLE}/lib/"
  done
  shopt -u nullglob

  local copied_rlib_count
  copied_rlib_count="$(find "${OUTPUT_DIR}/lib/rustlib/${RUST_TRIPLE}/lib" -maxdepth 1 -name '*.rlib' | wc -l | tr -d ' ')"
  if [[ "${copied_rlib_count}" -eq 0 ]]; then
    echo "[ERROR] 未能复制任何 rust-std .rlib 文件（源目录：${std_lib_dir}）" >&2
    return 1
  fi
  echo "[INFO] 已按白名单裁剪复制 rustc、rust-lld、核心动态库与 ${copied_rlib_count} 个 rust-std .rlib。"
}

# 按白名单裁剪复制 wasm32-wasip1 标准库（仅保留 .rlib/.rmeta 与 self-contained/）。
copy_pruned_wasm_std() {
  local wasm_std_lib_dir="$1"
  local dest_dir="${OUTPUT_DIR}/lib/rustlib/${WASM_RUST_TRIPLE}/lib"
  local std_file=""
  local copied_rlib_count=0

  mkdir -p "${dest_dir}"
  shopt -s nullglob
  for std_file in "${wasm_std_lib_dir}"/*.rlib "${wasm_std_lib_dir}"/*.rmeta; do
    cp "${std_file}" "${dest_dir}/"
  done
  shopt -u nullglob

  if [[ -d "${wasm_std_lib_dir}/self-contained" ]]; then
    mkdir -p "${dest_dir}/self-contained"
    cp -R "${wasm_std_lib_dir}/self-contained/." "${dest_dir}/self-contained/"
  fi

  copied_rlib_count="$(find "${dest_dir}" -maxdepth 1 -name '*.rlib' | wc -l | tr -d ' ')"
  if [[ "${copied_rlib_count}" -eq 0 ]]; then
    echo "[ERROR] 未能复制任何 ${WASM_RUST_TRIPLE} rust-std .rlib 文件（源目录：${wasm_std_lib_dir}）" >&2
    return 1
  fi

  WASM_TARGET_AVAILABLE="true"
  echo "[INFO] 已按白名单裁剪复制 ${WASM_RUST_TRIPLE} 标准库（${copied_rlib_count} 个 .rlib 及 self-contained/）。"
}

# 从本机已安装 rustc sysroot 离线提取便携编译器组件（自动探测并纳入 wasm32-wasip1）。
assemble_from_local_rustc() {
  local rustc_bin="${LOCAL_RUSTC_BIN:-$(command -v rustc || true)}"
  if [[ -z "${rustc_bin}" || ! -x "${rustc_bin}" ]]; then
    echo "[ERROR] --from-local-rustc 模式未检测到可用 rustc，请先安装或通过 --local-rustc 指定路径。" >&2
    return 1
  fi

  local sysroot host_triple std_lib_dir cargo_bin wasm_std_lib_dir wasm_rlib_count
  sysroot="$("${rustc_bin}" --print sysroot)"
  host_triple="$("${rustc_bin}" -vV | awk '/^host:/ {print $2}')"
  if [[ "${host_triple}" != "${RUST_TRIPLE}" ]]; then
    echo "[ERROR] 本机 rustc host (${host_triple}) 与目标架构 (${RUST_TRIPLE}) 不一致。" >&2
    return 1
  fi

  std_lib_dir="${sysroot}/lib/rustlib/${RUST_TRIPLE}/lib"
  cargo_bin="${sysroot}/bin/cargo"
  echo "[INFO] 离线复用本机 rustc sysroot：${sysroot}"
  copy_pruned_compiler_layout "${sysroot}" "${std_lib_dir}" "${cargo_bin}"

  if [[ "${WASM_MODE}" == "exclude" ]]; then
    echo "[INFO] 已指定 --no-wasm，跳过 ${WASM_RUST_TRIPLE} 标准库提取。"
    return 0
  fi

  wasm_std_lib_dir="${sysroot}/lib/rustlib/${WASM_RUST_TRIPLE}/lib"
  wasm_rlib_count=0
  if [[ -d "${wasm_std_lib_dir}" ]]; then
    wasm_rlib_count="$(find "${wasm_std_lib_dir}" -maxdepth 1 -name '*.rlib' | wc -l | tr -d ' ')"
  fi

  if [[ "${wasm_rlib_count}" -gt 0 ]]; then
    copy_pruned_wasm_std "${wasm_std_lib_dir}"
  elif [[ "${WASM_MODE}" == "include" ]]; then
    echo "[ERROR] 已显式指定 --include-wasm，但本机 sysroot 缺少 ${WASM_RUST_TRIPLE} 标准库（${wasm_std_lib_dir}）；请执行 rustup target add ${WASM_RUST_TRIPLE} 或改用 --no-wasm。" >&2
    return 1
  else
    echo "[INFO] 本机 rustc sysroot 未检测到 ${WASM_RUST_TRIPLE}，仅组装原生目标（可执行 rustup target add ${WASM_RUST_TRIPLE} 启用 WASM 双模）。"
  fi
}

# 从官方 standalone .tar.xz 归档拉取并验证后组装便携编译器组件（默认含 wasm32-wasip1）。
assemble_from_official_dist() {
  local rustc_pkg std_pkg cargo_pkg wasm_std_pkg wasm_std_lib_dir="" cargo_bin=""
  rustc_pkg="$(download_and_verify_component "rustc")"
  std_pkg="$(download_and_verify_component "rust-std")"
  if [[ "${INCLUDE_CARGO}" == "true" ]]; then
    cargo_pkg="$(download_and_verify_component "cargo")"
    cargo_bin="${cargo_pkg}/cargo/bin/cargo"
  fi
  copy_pruned_compiler_layout \
    "${rustc_pkg}/rustc" \
    "${std_pkg}/rust-std-${RUST_TRIPLE}/lib/rustlib/${RUST_TRIPLE}/lib" \
    "${cargo_bin}"

  if [[ "${WASM_MODE}" == "exclude" ]]; then
    echo "[INFO] 已指定 --no-wasm，跳过官方 ${WASM_RUST_TRIPLE} 标准库下载。"
    return 0
  fi

  wasm_std_pkg="$(download_and_verify_component "rust-std" "${WASM_RUST_TRIPLE}" "${WASM_RUST_TRIPLE}")"
  if [[ -d "${wasm_std_pkg}/rust-std-${WASM_RUST_TRIPLE}/lib/rustlib/${WASM_RUST_TRIPLE}/lib" ]]; then
    wasm_std_lib_dir="${wasm_std_pkg}/rust-std-${WASM_RUST_TRIPLE}/lib/rustlib/${WASM_RUST_TRIPLE}/lib"
  elif [[ -d "${wasm_std_pkg}/lib/rustlib/${WASM_RUST_TRIPLE}/lib" ]]; then
    wasm_std_lib_dir="${wasm_std_pkg}/lib/rustlib/${WASM_RUST_TRIPLE}/lib"
  else
    echo "[ERROR] 官方 ${WASM_RUST_TRIPLE} 归档目录结构异常：${wasm_std_pkg}" >&2
    return 1
  fi
  copy_pruned_wasm_std "${wasm_std_lib_dir}"
}

# 编译轻量无依赖 sd-darwin-ld 链接驱动并校验仅依赖 libSystem.B.dylib。
build_sd_darwin_ld() {
  local out_bin="${OUTPUT_DIR}/bin/sd-darwin-ld"
  local extra_deps=""

  echo "[INFO] 编译 sd-darwin-ld（arch=${DARWIN_ARCH}）..."
  cc -O2 -Wall -Wextra -Werror \
    -arch "${DARWIN_ARCH}" \
    -mmacosx-version-min="${MIN_MACOS_VERSION}" \
    "${LINKER_SRC}" -o "${out_bin}"
  strip -x "${out_bin}"
  chmod 755 "${out_bin}"

  extra_deps="$(otool -L "${out_bin}" | tail -n +2 | awk '{print $1}' | grep -v '^/usr/lib/libSystem\.B\.dylib$' || true)"
  if [[ -n "${extra_deps}" ]]; then
    echo "[ERROR] sd-darwin-ld 存在非预期动态库依赖：${extra_deps}" >&2
    return 1
  fi
  echo "[INFO] sd-darwin-ld 编译完成（$(du -h "${out_bin}" | awk '{print $1}')）。"
}

# 复制 Clean-room MIT 最小 Darwin .tbd 存根与许可证声明至工具链。
install_cleanroom_sysroot() {
  cp "${SYSROOT_SRC}/LICENSE-MIT" "${OUTPUT_DIR}/sdk-stub/LICENSE-MIT"
  cp "${SYSROOT_SRC}/usr/lib/"*.tbd "${OUTPUT_DIR}/sdk-stub/usr/lib/"
  echo "[INFO] 已安装 Clean-room MIT Darwin .tbd 存根至 ${OUTPUT_DIR}/sdk-stub/usr/lib/。"
}

# 使用便携 rustc 隔离预编译原生与可选 WASM 版 sd_plugin_sdk rlib 并生成 sd-sdk/abi.json。
precompile_plugin_sdk() {
  local rustc_vv=""
  local sdk_dest="${OUTPUT_DIR}/sd-sdk/src/lib.rs"
  local rlib_dest="${OUTPUT_DIR}/sd-sdk/libsd_plugin_sdk.rlib"
  local wasm_rlib_dest="${OUTPUT_DIR}/sd-sdk/libsd_plugin_sdk_wasm32.rlib"
  local abi_dest="${OUTPUT_DIR}/sd-sdk/abi.json"
  local tmp_home="${WORK_TMP_DIR}/sdk-home"
  local rlib_sha256=""
  local wasm_rlib_sha256=""

  cp "${SDK_SRC}" "${sdk_dest}"
  mkdir -p "${tmp_home}"

  rustc_vv="$(env -i PATH=/nonexistent HOME="${tmp_home}" "${OUTPUT_DIR}/bin/rustc" -vV)"
  TOOLCHAIN_VERSION="$(printf '%s\n' "${rustc_vv}" | awk '/^release:/ {print $2}')"
  TOOLCHAIN_COMMIT_HASH="$(printf '%s\n' "${rustc_vv}" | awk '/^commit-hash:/ {print $2}')"
  if [[ -z "${TOOLCHAIN_VERSION}" || -z "${TOOLCHAIN_COMMIT_HASH}" ]]; then
    echo "[ERROR] 无法从便携 rustc -vV 提取版本或 commit-hash。" >&2
    return 1
  fi

  echo "[INFO] 正在使用便携 rustc (${TOOLCHAIN_VERSION}) 预编译 libsd_plugin_sdk.rlib..."
  env -i PATH=/nonexistent HOME="${tmp_home}" \
    "${OUTPUT_DIR}/bin/rustc" \
    --edition 2021 --crate-type rlib --crate-name sd_plugin_sdk -O \
    --sysroot "${OUTPUT_DIR}" \
    "${sdk_dest}" -o "${rlib_dest}"

  SDK_SHA256="$(shasum -a 256 "${sdk_dest}" | awk '{print $1}')"
  rlib_sha256="$(shasum -a 256 "${rlib_dest}" | awk '{print $1}')"

  if [[ "${WASM_TARGET_AVAILABLE}" == "true" ]]; then
    echo "[INFO] 正在使用便携 rustc (${TOOLCHAIN_VERSION}) 预编译 libsd_plugin_sdk_wasm32.rlib（${WASM_RUST_TRIPLE}）..."
    env -i PATH=/nonexistent HOME="${tmp_home}" \
      "${OUTPUT_DIR}/bin/rustc" \
      --edition 2021 --target "${WASM_RUST_TRIPLE}" \
      --crate-type rlib --crate-name sd_plugin_sdk -O \
      --sysroot "${OUTPUT_DIR}" \
      "${sdk_dest}" -o "${wasm_rlib_dest}"
    wasm_rlib_sha256="$(shasum -a 256 "${wasm_rlib_dest}" | awk '{print $1}')"
  fi

  python3 - "${abi_dest}" "${TOOLCHAIN_VERSION}" "${TOOLCHAIN_COMMIT_HASH}" "${RUST_TRIPLE}" "${SDK_SHA256}" "${rlib_sha256}" "${WASM_TARGET_AVAILABLE}" "${WASM_RUST_TRIPLE}" "${wasm_rlib_sha256}" <<'PY'
import json, sys
out_path, version, commit_hash, target, sdk_sha, rlib_sha, wasm_flag, wasm_target, wasm_rlib_sha = sys.argv[1:10]
wasm_available = wasm_flag == "true"
payload = {
    "schemaVersion": 1,
    "rustcVersion": version,
    "rustcCommitHash": commit_hash,
    "target": target,
    "sdkSha256": sdk_sha,
    "rlibSha256": rlib_sha,
    "wasmTargetAvailable": wasm_available,
}
if wasm_available:
    payload["wasmTarget"] = wasm_target
    payload["wasmRlibSha256"] = wasm_rlib_sha
with open(out_path, "w", encoding="utf-8") as fh:
    json.dump(payload, fh, indent=2)
    fh.write("\n")
PY
  echo "[INFO] 已生成预编译 SDK 与 abi.json（commit=${TOOLCHAIN_COMMIT_HASH}，wasmTargetAvailable=${WASM_TARGET_AVAILABLE}）。"
}

# 对便携工具链内全部 Mach-O 执行 Inside-Out 签名并断言零未签名产物。
sign_toolchain_inside_out() {
  if [[ "${SHOULD_SIGN}" != "true" ]]; then
    return 0
  fi

  local -a base_args=(--force)
  local -a dylibs=()
  local -a execs=()
  local file_path=""
  local file_desc=""
  local unsigned_count=0

  if [[ -n "${SIGN_IDENTITY}" ]]; then
    if [[ "${SIGN_IDENTITY}" == "${DEVELOPER_ID_PREFIX}"* ]]; then
      base_args+=(--options runtime --timestamp)
    fi
    if [[ -n "${SIGN_KEYCHAIN}" ]]; then
      base_args+=(--keychain "${SIGN_KEYCHAIN}")
    fi
    base_args+=(--sign "${SIGN_IDENTITY}")
    echo "[INFO] 工具链 Inside-Out 签名身份：${SIGN_IDENTITY}"
  else
    base_args+=(--sign -)
    echo "[INFO] 工具链 Inside-Out 签名身份：ad-hoc (-)"
  fi

  while IFS= read -r -d '' file_path; do
    file_desc="$(file -b "${file_path}")"
    if [[ "${file_desc}" == *"Mach-O"* ]]; then
      if [[ "${file_path}" == *.dylib || "${file_path}" == *.so ]]; then
        dylibs+=("${file_path}")
      else
        execs+=("${file_path}")
      fi
    fi
  done < <(find "${OUTPUT_DIR}" -type f ! -type l -print0)

  for file_path in "${dylibs[@]+"${dylibs[@]}"}"; do
    codesign "${base_args[@]}" "${file_path}"
  done
  for file_path in "${execs[@]+"${execs[@]}"}"; do
    codesign "${base_args[@]}" "${file_path}"
  done

  for file_path in "${dylibs[@]+"${dylibs[@]}"}" "${execs[@]+"${execs[@]}"}"; do
    if ! codesign --verify --strict "${file_path}" >/dev/null 2>&1; then
      echo "[ERROR] 工具链 Mach-O 签名校验失败：${file_path}" >&2
      unsigned_count=$((unsigned_count + 1))
    fi
  done
  if [[ "${unsigned_count}" -gt 0 ]]; then
    echo "[ERROR] 存在 ${unsigned_count} 个未通过签名校验的工具链 Mach-O 文件。" >&2
    return 1
  fi
  echo "[INFO] 工具链 Inside-Out 签名校验通过（${#dylibs[@]} 个动态库 + ${#execs[@]} 个可执行文件）。"
}

# 计算便携工具链全部文件哈希并写入根目录 manifest.json。
write_toolchain_manifest() {
  local manifest_dest="${OUTPUT_DIR}/manifest.json"
  python3 - "${OUTPUT_DIR}" "${manifest_dest}" "${TOOLCHAIN_VERSION}" "${DARWIN_ARCH}" "${RUST_TRIPLE}" "${TOOLCHAIN_COMMIT_HASH}" "${SDK_SHA256}" "${WASM_TARGET_AVAILABLE}" "${WASM_RUST_TRIPLE}" <<'PY'
import datetime, hashlib, json, os, sys
root_dir, manifest_path, version, arch, target, commit_hash, sdk_sha, wasm_flag, wasm_target = sys.argv[1:10]
wasm_available = wasm_flag == "true"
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
payload = {
    "schemaVersion": 1,
    "version": version,
    "arch": arch,
    "target": target,
    "rustcCommitHash": commit_hash,
    "sdkSha256": sdk_sha,
    "wasmTargetAvailable": wasm_available,
    "generatedAt": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    "fileCount": len(entries),
    "files": dict(sorted(entries.items())),
}
if wasm_available:
    payload["wasmTarget"] = wasm_target
with open(manifest_path, "w", encoding="utf-8") as fh:
    json.dump(payload, fh, indent=2)
    fh.write("\n")
PY
  echo "[INFO] 已生成工具链清单：${manifest_dest}（wasmTargetAvailable=${WASM_TARGET_AVAILABLE}）"
}

# 在 env -i PATH=/nonexistent 隔离环境下编译、校验并实跑 SDK 插件冒烟门禁。
run_isolated_smoke_test() {
  if [[ "${RUN_SMOKE_TEST}" != "true" ]]; then
    return 0
  fi

  local smoke_dir="${WORK_TMP_DIR}/smoke"
  local smoke_home="${smoke_dir}/home"
  local smoke_src="${smoke_dir}/smoke_plugin.rs"
  local smoke_bin="${smoke_dir}/smoke_plugin"
  local smoke_out="${smoke_dir}/stdout.ndjson"
  local otool_deps=""
  local codesign_info=""

  mkdir -p "${smoke_home}"
  cat > "${smoke_src}" <<'RS'
use sd_plugin_sdk::{Context, JsonValue, LogLevel, Plugin, PluginError, json};

struct SmokePlugin {
    ticks: i64,
}

impl Plugin for SmokePlugin {
    fn init(ctx: &mut Context) -> Result<Self, PluginError> {
        ctx.log(LogLevel::Info, "smoke plugin initialized");
        Ok(Self { ticks: 0 })
    }

    fn on_tick(&mut self, ctx: &mut Context) -> Result<(), PluginError> {
        self.ticks += 1;
        ctx.emit("heartbeat", json!({ "status": "ok", "ticks": self.ticks, "ts": ctx.now_ms() }))
    }

    fn on_command(&mut self, cmd: &str, params: &JsonValue, _ctx: &mut Context) -> Result<JsonValue, PluginError> {
        match cmd {
            "echo" => Ok(json!({ "echoed": params.clone(), "ticks": self.ticks })),
            _ => Err(PluginError::unknown_command(cmd)),
        }
    }
}

sd_plugin_sdk::run!(SmokePlugin);
RS

  echo "[INFO] 执行 env -i PATH=/nonexistent 隔离编译冒烟..."
  env -i PATH=/nonexistent HOME="${smoke_home}" SDKROOT="${OUTPUT_DIR}/sdk-stub" \
    "${OUTPUT_DIR}/bin/rustc" \
    --edition 2021 -O \
    --error-format=json \
    --sysroot "${OUTPUT_DIR}" \
    -C linker="${OUTPUT_DIR}/bin/sd-darwin-ld" \
    --extern "sd_plugin_sdk=${OUTPUT_DIR}/sd-sdk/libsd_plugin_sdk.rlib" \
    "${smoke_src}" -o "${smoke_bin}"

  otool_deps="$(otool -L "${smoke_bin}" | tail -n +2 | awk '{print $1}')"
  echo "[INFO] 冒烟产物动态库依赖："
  printf '  %s\n' "${otool_deps}"
  if [[ "${otool_deps}" != "/usr/lib/libSystem.B.dylib" ]]; then
    echo "[ERROR] 冒烟产物必须且仅依赖 /usr/lib/libSystem.B.dylib，实际：${otool_deps}" >&2
    return 1
  fi

  if [[ "${DARWIN_ARCH}" == "arm64" ]]; then
    codesign_info="$(codesign -dvvv "${smoke_bin}" 2>&1 || true)"
    if ! printf '%s\n' "${codesign_info}" | grep -q "Signature=adhoc"; then
      echo "[ERROR] ARM64 冒烟产物缺少 Signature=adhoc 链接期签名：" >&2
      printf '%s\n' "${codesign_info}" >&2
      return 1
    fi
    codesign --verify --strict "${smoke_bin}"
    echo "[INFO] ARM64 链接期 ad-hoc 签名校验通过（Signature=adhoc）。"
  fi

  echo "[INFO] 执行冒烟二进制 NDJSON-RPC v2 协议实跑校验..."
  printf '%s\n%s\n%s\n%s\n' \
    '{"v":2,"type":"init","pluginId":"smoke_test","intervalMs":500,"config":{},"kv":{}}' \
    '{"v":2,"type":"ping","seq":42}' \
    '{"v":2,"type":"command","reqId":"req-1","command":"echo","params":{"msg":"ok"}}' \
    '{"v":2,"type":"shutdown"}' \
    | env -i PATH=/nonexistent HOME="${smoke_home}" SD_PROTOCOL_VERSION=2 SD_PLUGIN_ID=smoke_test "${smoke_bin}" \
    > "${smoke_out}"

  python3 - "${smoke_out}" <<'PY'
import json, sys
lines = [line.strip() for line in open(sys.argv[1], encoding="utf-8") if line.strip()]
frames = [json.loads(line) for line in lines]
types = [f.get("type") for f in frames]
assert any(f.get("type") == "ready" and f.get("protocolVersion") == 2 for f in frames), f"missing ready frame: {frames}"
assert any(f.get("type") == "signal" and f.get("topic") == "plugin.smoke_test.heartbeat" for f in frames), f"missing signal frame: {frames}"
assert any(f.get("type") == "pong" and f.get("seq") == 42 for f in frames), f"missing pong frame: {frames}"
assert any(f.get("type") == "response" and f.get("reqId") == "req-1" and f.get("ok") is True for f in frames), f"missing response frame: {frames}"
print(f"[PASS] 隔离冒烟 NDJSON 帧校验通过（共 {len(frames)} 帧，类型={types}）。")
PY

  python3 - "${OUTPUT_DIR}/manifest.json" "${OUTPUT_DIR}/sd-sdk/abi.json" "${WASM_TARGET_AVAILABLE}" <<'PY'
import json, sys
manifest = json.load(open(sys.argv[1], encoding="utf-8"))
abi = json.load(open(sys.argv[2], encoding="utf-8"))
expected = sys.argv[3] == "true"
assert manifest.get("wasmTargetAvailable") is expected, f"manifest wasmTargetAvailable mismatch: {manifest.get('wasmTargetAvailable')}"
assert abi.get("wasmTargetAvailable") is expected, f"abi wasmTargetAvailable mismatch: {abi.get('wasmTargetAvailable')}"
PY

  if [[ "${WASM_TARGET_AVAILABLE}" == "true" && -f "${OUTPUT_DIR}/sd-sdk/libsd_plugin_sdk_wasm32.rlib" ]]; then
    local smoke_wasm="${smoke_dir}/smoke_plugin.wasm"
    echo "[INFO] 执行 env -i PATH=/nonexistent 隔离 ${WASM_RUST_TRIPLE} cdylib 编译冒烟..."
    env -i PATH=/nonexistent HOME="${smoke_home}" \
      "${OUTPUT_DIR}/bin/rustc" \
      --edition 2021 --target "${WASM_RUST_TRIPLE}" \
      --crate-type cdylib -O \
      --error-format=json \
      --sysroot "${OUTPUT_DIR}" \
      --extern "sd_plugin_sdk=${OUTPUT_DIR}/sd-sdk/libsd_plugin_sdk_wasm32.rlib" \
      "${smoke_src}" -o "${smoke_wasm}"

    python3 - "${smoke_wasm}" <<'PY'
import os, sys
wasm_path = sys.argv[1]
size = os.path.getsize(wasm_path)
with open(wasm_path, "rb") as fh:
    header = fh.read(8)
assert len(header) >= 8 and header[:4] == b"\x00asm", f"invalid wasm magic: {header!r}"
print(f"[PASS] 隔离 WASM 冒烟校验通过（{size} bytes，魔数 \\x00asm 合法）。")
PY
  fi
}

# 将便携工具链打包为 .tar.zst（或自动回退 .tar.gz）并写入同名 .sha256 文件。
package_toolchain_archive() {
  if [[ -z "${OUTPUT_ARCHIVE}" ]]; then
    return 0
  fi

  local final_archive="${OUTPUT_ARCHIVE}"
  local archive_dir=""
  local archive_name=""
  local sha_file=""

  mkdir -p "$(dirname "${final_archive}")"
  if [[ "${final_archive}" == *.tar.zst ]]; then
    if command -v zstd >/dev/null 2>&1; then
      echo "[INFO] 正在使用 zstd -19 打包工具链归档：${final_archive}"
      tar -C "${OUTPUT_DIR}" -cf - . | zstd -19 -T0 -f -q -o "${final_archive}"
    else
      final_archive="${final_archive%.tar.zst}.tar.gz"
      echo "[WARN] 未检测到 zstd，自动回退打包为 gzip：${final_archive}"
      tar -C "${OUTPUT_DIR}" -czf "${final_archive}" .
    fi
  else
    echo "[INFO] 正在打包工具链 gzip 归档：${final_archive}"
    tar -C "${OUTPUT_DIR}" -czf "${final_archive}" .
  fi

  archive_dir="$(cd "$(dirname "${final_archive}")" && pwd)"
  archive_name="$(basename "${final_archive}")"
  sha_file="${final_archive}.sha256"
  (cd "${archive_dir}" && shasum -a 256 "${archive_name}" > "${archive_name}.sha256")
  echo "[PASS] 工具链归档已生成：${final_archive}（$(du -h "${final_archive}" | awk '{print $1}')），校验文件：${sha_file}"
}

# 执行便携工具链组装、编译驱动、预编 SDK、可选签名、清单生成、冒烟与打包。
main() {
  parse_args "$@"
  verify_repo_inputs
  WORK_TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/smartdesktop-toolchain.XXXXXX")"
  trap cleanup_work_dir EXIT

  if [[ "${FROM_LOCAL_RUSTC}" == "true" ]]; then
    assemble_from_local_rustc
  else
    assemble_from_official_dist
  fi
  build_sd_darwin_ld
  install_cleanroom_sysroot
  precompile_plugin_sdk
  sign_toolchain_inside_out
  write_toolchain_manifest
  run_isolated_smoke_test
  package_toolchain_archive
  echo "[PASS] 便携 Rust 工具链准备完成：${OUTPUT_DIR}"
}

main "$@"
