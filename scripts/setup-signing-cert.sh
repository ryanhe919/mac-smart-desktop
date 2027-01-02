#!/usr/bin/env bash
# 一键生成固定自签名代码签名证书或校验 Developer ID 证书，并可选上传 GitHub Actions 签名 Secrets。
set -euo pipefail

readonly MODE_SELF_SIGNED="self-signed" # 自建固定自签名代码签名证书模式标识
readonly MODE_DEVELOPER_ID="developer-id" # Apple Developer ID 证书配置模式标识
readonly DEFAULT_CERT_NAME="SmartDesktop Release Signing" # 默认自签名证书通用名称（CN）
readonly DEFAULT_CERT_YEARS="10" # 默认自签名证书有效年数
readonly DEFAULT_OUTPUT_DIR=".signing-out" # 默认本地证书输出目录路径
readonly P12_FILENAME="SmartDesktop-Signing.p12" # 导出 PKCS#12 证书包文件名
readonly CER_FILENAME="SmartDesktop-Signing.cer" # 导出 DER 证书文件名
readonly PASSWORD_FILENAME="p12-password.txt" # 自动生成密码时的本地受保护保存文件名
readonly RSA_KEY_BITS="4096" # 自签名代码签名私钥 RSA 密钥长度
readonly DAYS_PER_YEAR="365" # 证书有效年数折算天数乘数
readonly DEVELOPER_ID_PREFIX="Developer ID Application:" # Apple Developer ID Application 证书名称前缀
readonly SECRET_NAME_P12="MACOS_SIGNING_CERT_P12" # GitHub Secret 键名：Base64 编码的 .p12 证书
readonly SECRET_NAME_PASSWORD="MACOS_SIGNING_CERT_PASSWORD" # GitHub Secret 键名：.p12 导入密码
readonly SECRET_NAME_IDENTITY="MACOS_CODESIGN_IDENTITY" # GitHub Secret 键名：代码签名身份名称

SETUP_MODE="" # 用户选择的证书配置模式（self-signed / developer-id）
CERT_NAME="${DEFAULT_CERT_NAME}" # 自签名证书 CN 名称
CERT_YEARS="${DEFAULT_CERT_YEARS}" # 自签名证书有效年数
OUTPUT_DIR="${DEFAULT_OUTPUT_DIR}" # 自签名证书输出目录
P12_INPUT_PATH="" # developer-id 模式下用户提供的 .p12 文件路径
CERT_PASSWORD="" # .p12 导入与导出密码（绝不打印至日志）
CERT_IDENTITY="" # 显式指定的签名证书身份名称
UPLOAD_SECRETS="false" # 是否自动调用 gh secret set 上传 GitHub Secrets
PASSWORD_FILE_PATH="" # 自动生成随机密码时写入的 0600 权限文件路径
WORK_TMP_DIR="" # 脚本执行期间的临时工作目录路径

# 在脚本退出时清理临时私钥与配置文件目录。
cleanup_work_dir() {
  if [[ -n "${WORK_TMP_DIR}" && -d "${WORK_TMP_DIR}" ]]; then
    rm -rf "${WORK_TMP_DIR}"
  fi
}

# 打印证书配置脚本用法与两种模式的完整参数说明。
print_usage() {
  cat <<'EOF'
用法:
  ./scripts/setup-signing-cert.sh --mode self-signed [选项]
  ./scripts/setup-signing-cert.sh --mode developer-id --p12 <path> [选项]

通用选项:
  --mode <self-signed|developer-id>  必选，选择证书配置模式
  --password <pwd>                   .p12 导出或导入密码（self-signed 留空将自动生成高强度随机密码）
  --upload-secrets                   自动调用 gh secret set 写入 GitHub Secrets（不打印明文密码）
  -h, --help                         显示本帮助信息

self-signed 模式选项:
  --name <cn>                        证书 CN 名称（默认: "SmartDesktop Release Signing"）
  --years <int>                      证书有效期年数（默认: 10）
  --output-dir <dir>                 产物输出目录（默认: .signing-out）

developer-id 模式选项:
  --p12 <path>                       必选，从钥匙串导出的 Developer ID Application .p12 路径
  --identity <name>                  可选，显式指定签名身份（留空则自动从 .p12 叶证书 CN 解析）
EOF
}

# 解析并校验全部命令行参数与模式必填项。
parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --mode) SETUP_MODE="${2:-}"; shift 2 ;;
      --name) CERT_NAME="${2:-}"; shift 2 ;;
      --years) CERT_YEARS="${2:-}"; shift 2 ;;
      --output-dir) OUTPUT_DIR="${2:-}"; shift 2 ;;
      --p12) P12_INPUT_PATH="${2:-}"; shift 2 ;;
      --password) CERT_PASSWORD="${2:-}"; shift 2 ;;
      --identity) CERT_IDENTITY="${2:-}"; shift 2 ;;
      --upload-secrets) UPLOAD_SECRETS="true"; shift ;;
      -h|--help) print_usage; exit 0 ;;
      *) echo "[ERROR] 未知参数：$1" >&2; print_usage >&2; return 1 ;;
    esac
  done

  if [[ "${SETUP_MODE}" != "${MODE_SELF_SIGNED}" && "${SETUP_MODE}" != "${MODE_DEVELOPER_ID}" ]]; then
    echo "[ERROR] 必须通过 --mode 指定 ${MODE_SELF_SIGNED} 或 ${MODE_DEVELOPER_ID}。" >&2
    print_usage >&2
    return 1
  fi
  if [[ "${SETUP_MODE}" == "${MODE_SELF_SIGNED}" ]]; then
    if [[ ! "${CERT_YEARS}" =~ ^[1-9][0-9]*$ ]]; then
      echo "[ERROR] --years 必须为正整数：${CERT_YEARS}" >&2
      return 1
    fi
    if [[ -z "${CERT_NAME}" ]]; then
      echo "[ERROR] --name 不能为空。" >&2
      return 1
    fi
    if [[ "${CERT_NAME}" == *$'\n'* || "${CERT_NAME}" == *$'\r'* || "${CERT_NAME}" =~ [[:cntrl:]] ]]; then
      echo "[ERROR] --name 禁止包含换行符、回车符或控制字符。" >&2
      return 1
    fi
  elif [[ -z "${P12_INPUT_PATH}" ]]; then
    echo "[ERROR] developer-id 模式必须通过 --p12 指定 .p12 证书路径。" >&2
    return 1
  fi
}

# 检测当前 openssl 命令是否支持 pkcs12 的 -legacy 选项。
openssl_supports_legacy() {
  openssl pkcs12 -help 2>&1 | grep -q -- "-legacy"
}

# 将私钥与 X.509 PEM 证书导出为兼容 macOS security import 的 PKCS#12 文件。
export_compatible_p12() {
  local key_path="$1"
  local cert_pem_path="$2"
  local p12_out_path="$3"

  if openssl_supports_legacy; then
    if SD_P12_PASS="${CERT_PASSWORD}" openssl pkcs12 -export -legacy \
      -out "${p12_out_path}" \
      -inkey "${key_path}" \
      -in "${cert_pem_path}" \
      -name "${CERT_NAME}" \
      -passout env:SD_P12_PASS 2>/dev/null; then
      return 0
    fi
    SD_P12_PASS="${CERT_PASSWORD}" openssl pkcs12 -export \
      -keypbe PBE-SHA1-3DES \
      -certpbe PBE-SHA1-3DES \
      -macalg sha1 \
      -out "${p12_out_path}" \
      -inkey "${key_path}" \
      -in "${cert_pem_path}" \
      -name "${CERT_NAME}" \
      -passout env:SD_P12_PASS
    return 0
  fi

  SD_P12_PASS="${CERT_PASSWORD}" openssl pkcs12 -export \
    -out "${p12_out_path}" \
    -inkey "${key_path}" \
    -in "${cert_pem_path}" \
    -name "${CERT_NAME}" \
    -passout env:SD_P12_PASS
}

# 从已有的 PKCS#12 文件提取叶证书 PEM（自动兼容新旧 PKCS#12 加密算法）。
extract_leaf_pem_from_p12() {
  local p12_path="$1"
  local out_pem_path="$2"

  if SD_P12_PASS="${CERT_PASSWORD}" openssl pkcs12 \
    -in "${p12_path}" -nokeys -clcerts \
    -passin env:SD_P12_PASS -out "${out_pem_path}" 2>/dev/null; then
    return 0
  fi
  if openssl_supports_legacy; then
    if SD_P12_PASS="${CERT_PASSWORD}" openssl pkcs12 -legacy \
      -in "${p12_path}" -nokeys -clcerts \
      -passin env:SD_P12_PASS -out "${out_pem_path}" 2>/dev/null; then
      return 0
    fi
  fi
  echo "[ERROR] 无法解析 .p12 证书（请确认文件路径与导入密码正确）：${p12_path}" >&2
  return 1
}

# 从 X.509 PEM 证书提取 Subject CN 字段。
extract_cert_cn() {
  local cert_pem_path="$1"
  openssl x509 -in "${cert_pem_path}" -noout -subject \
    | sed -n 's/.*CN[[:space:]]*=[[:space:]]*\([^,/]*\).*/\1/p' \
    | sed 's/[[:space:]]*$//'
}

# 从 X.509 PEM 证书提取 40 位小写十六进制 SHA-1 指纹。
extract_cert_sha1() {
  local cert_pem_path="$1"
  openssl x509 -in "${cert_pem_path}" -noout -fingerprint -sha1 \
    | sed 's/^[^=]*=//; s/://g' \
    | tr -d '[:space:]' \
    | tr '[:upper:]' '[:lower:]'
}

# 生成包含代码签名扩展属性的临时 OpenSSL 配置文件。
write_openssl_codesign_config() {
  local cfg_path="$1"
  cat > "${cfg_path}" <<EOF
[req]
default_bits = ${RSA_KEY_BITS}
prompt = no
default_md = sha256
distinguished_name = dn
x509_extensions = v3_codesign

[dn]
CN = ${CERT_NAME}

[v3_codesign]
basicConstraints = critical, CA:FALSE
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
subjectKeyIdentifier = hash
EOF
}

# 确保自签名模式具备非空导出密码，留空时自动生成并以 0600 权限落盘。
ensure_self_signed_password() {
  if [[ -n "${CERT_PASSWORD}" ]]; then
    return 0
  fi
  CERT_PASSWORD="$(openssl rand -base64 24 | tr -d '/+=' | head -c 24)"
  PASSWORD_FILE_PATH="${OUTPUT_DIR}/${PASSWORD_FILENAME}"
  umask 077
  printf '%s\n' "${CERT_PASSWORD}" > "${PASSWORD_FILE_PATH}"
  chmod 600 "${PASSWORD_FILE_PATH}"
}

# 确保 developer-id 模式具备 .p12 导入密码，交互终端下隐藏读取。
ensure_developer_id_password() {
  if [[ -n "${CERT_PASSWORD}" ]]; then
    return 0
  fi
  if [[ -t 0 ]]; then
    printf "请输入 .p12 证书导入密码（输入不回显）：" >&2
    read -r -s CERT_PASSWORD
    printf "\n" >&2
  fi
  if [[ -z "${CERT_PASSWORD}" ]]; then
    echo "[ERROR] 请通过 --password 提供 .p12 密码，或在交互终端运行后输入。" >&2
    return 1
  fi
}

# 通过标准输入管道将签名证书与身份安全上传至 GitHub Actions Secrets。
upload_github_secrets() {
  local p12_path="$1"
  local identity="$2"

  if ! command -v gh >/dev/null 2>&1; then
    echo "[ERROR] 未检测到 GitHub CLI（gh），无法执行 --upload-secrets，请先安装并登录 gh。" >&2
    return 1
  fi
  if ! gh auth status >/dev/null 2>&1; then
    echo "[ERROR] gh 尚未登录，请先执行 gh auth login。" >&2
    return 1
  fi

  echo "[INFO] 正在将固定签名配置安全写入 GitHub Secrets..."
  base64 < "${p12_path}" | tr -d '\r\n' | gh secret set "${SECRET_NAME_P12}"
  printf '%s' "${CERT_PASSWORD}" | gh secret set "${SECRET_NAME_PASSWORD}"
  printf '%s' "${identity}" | gh secret set "${SECRET_NAME_IDENTITY}"
  echo "[PASS] 已成功写入 GitHub Secrets：${SECRET_NAME_P12}、${SECRET_NAME_PASSWORD}、${SECRET_NAME_IDENTITY}。"
}

# 打印自签名证书本机一次性信任步骤与 GitHub Secrets 配置指引。
print_self_signed_guidance() {
  local p12_path="$1"
  local cer_path="$2"
  local cert_sha1="$3"

  echo ""
  echo "==================== 固定自签名代码签名证书摘要 ===================="
  echo "证书 CN    : ${CERT_NAME}"
  echo "SHA-1 指纹 : ${cert_sha1}"
  echo "PKCS#12 包 : ${p12_path}（请妥善离线备份，严禁提交至 Git）"
  echo "DER 证书   : ${cer_path}（用于本机一次性设为始终信任）"
  if [[ -n "${PASSWORD_FILE_PATH}" ]]; then
    echo "自动密码   : 已以 0600 权限保存至 ${PASSWORD_FILE_PATH}（上传完成后建议妥善保管并清理）"
  fi
  echo ""
  echo "[步骤 1] 在本机执行一次性信任（二选一）："
  echo "  方式 A（命令行）："
  echo "    sudo security add-trusted-cert -d -r trustRoot -p codeSign -k /Library/Keychains/System.keychain \"${cer_path}\""
  echo "  方式 B（图形界面）："
  echo "    双击 \"${cer_path}\" 导入「钥匙串访问」→ 双击该证书 → 展开「信任」→ 将「代码签名」设为「始终信任」。"
  if [[ "${UPLOAD_SECRETS}" != "true" ]]; then
    echo ""
    echo "[步骤 2] 配置 GitHub Actions Release CD Secrets："
    echo "  base64 < \"${p12_path}\" | tr -d '\\r\\n' | gh secret set ${SECRET_NAME_P12}"
    if [[ -n "${PASSWORD_FILE_PATH}" ]]; then
      echo "  tr -d '\\r\\n' < \"${PASSWORD_FILE_PATH}\" | gh secret set ${SECRET_NAME_PASSWORD}"
    else
      echo "  gh secret set ${SECRET_NAME_PASSWORD}"
    fi
    echo "  printf '%s' \"${CERT_NAME}\" | gh secret set ${SECRET_NAME_IDENTITY}"
  fi
  echo "===================================================================="
}

# 打印 Developer ID 证书信息、签名 Secrets 配置命令与可选 Apple 公证提示。
print_developer_id_guidance() {
  local p12_path="$1"
  local identity="$2"
  local cert_sha1="$3"

  echo ""
  echo "==================== Developer ID 签名配置摘要 ===================="
  echo "签名身份   : ${identity}"
  echo "SHA-1 指纹 : ${cert_sha1}"
  echo "PKCS#12 包 : ${p12_path}"
  if [[ "${UPLOAD_SECRETS}" != "true" ]]; then
    echo ""
    echo "[步骤 1] 配置 GitHub Actions 签名 Secrets："
    echo "  base64 < \"${p12_path}\" | tr -d '\\r\\n' | gh secret set ${SECRET_NAME_P12}"
    echo "  gh secret set ${SECRET_NAME_PASSWORD}"
    echo "  printf '%s' \"${identity}\" | gh secret set ${SECRET_NAME_IDENTITY}"
  fi
  echo ""
  echo "[可选] 如需启用 Apple 自动公证（Notarization + Stapler），请额外配置以下 3 个 Secrets："
  echo "  - APPLE_ID                      （Apple Developer 账号邮箱）"
  echo "  - APPLE_APP_SPECIFIC_PASSWORD   （appleid.apple.com 生成的 App 专用密码）"
  echo "  - APPLE_TEAM_ID                 （10 位 Apple Developer Team ID）"
  echo "==================================================================="
}

# 执行自建固定自签名代码签名证书的生成、导出与可选上传流程。
run_self_signed_mode() {
  local days=$(( CERT_YEARS * DAYS_PER_YEAR ))
  local p12_path="${OUTPUT_DIR}/${P12_FILENAME}"
  local cer_path="${OUTPUT_DIR}/${CER_FILENAME}"
  local cfg_path="${WORK_TMP_DIR}/codesign.cnf"
  local key_path="${WORK_TMP_DIR}/signing.key"
  local cert_pem_path="${WORK_TMP_DIR}/signing.pem"
  local cert_sha1=""

  mkdir -p "${OUTPUT_DIR}"
  ensure_self_signed_password
  write_openssl_codesign_config "${cfg_path}"

  echo "[INFO] 正在生成 ${CERT_YEARS} 年有效期 RSA-${RSA_KEY_BITS} 代码签名证书（CN=${CERT_NAME}）..."
  openssl req -x509 -newkey "rsa:${RSA_KEY_BITS}" -nodes \
    -config "${cfg_path}" \
    -keyout "${key_path}" \
    -out "${cert_pem_path}" \
    -days "${days}" 2>/dev/null

  openssl x509 -in "${cert_pem_path}" -outform DER -out "${cer_path}"
  export_compatible_p12 "${key_path}" "${cert_pem_path}" "${p12_path}"
  chmod 600 "${p12_path}"

  cert_sha1="$(extract_cert_sha1 "${cert_pem_path}")"
  if [[ ! "${cert_sha1}" =~ ^[0-9a-f]{40}$ ]]; then
    echo "[ERROR] 生成证书后未能解析出合法 40 位 SHA-1 指纹。" >&2
    return 1
  fi

  if [[ "${UPLOAD_SECRETS}" == "true" ]]; then
    upload_github_secrets "${p12_path}" "${CERT_NAME}"
  fi
  print_self_signed_guidance "${p12_path}" "${cer_path}" "${cert_sha1}"
}

# 执行 Apple Developer ID .p12 证书校验、身份探测与可选上传流程。
run_developer_id_mode() {
  local cert_pem_path="${WORK_TMP_DIR}/leaf.pem"
  local detected_cn=""
  local resolved_identity=""
  local cert_sha1=""

  if [[ ! -f "${P12_INPUT_PATH}" ]]; then
    echo "[ERROR] 找不到指定的 .p12 文件：${P12_INPUT_PATH}" >&2
    return 1
  fi

  ensure_developer_id_password
  extract_leaf_pem_from_p12 "${P12_INPUT_PATH}" "${cert_pem_path}"

  detected_cn="$(extract_cert_cn "${cert_pem_path}")"
  cert_sha1="$(extract_cert_sha1 "${cert_pem_path}")"
  resolved_identity="${CERT_IDENTITY:-${detected_cn}}"

  if [[ -z "${resolved_identity}" ]]; then
    echo "[ERROR] 无法从 .p12 证书自动解析 CN，请通过 --identity 显式指定签名身份。" >&2
    return 1
  fi
  if [[ "${resolved_identity}" != "${DEVELOPER_ID_PREFIX}"* ]]; then
    echo "[WARN] 检测到签名身份 '${resolved_identity}' 不以 '${DEVELOPER_ID_PREFIX}' 开头，请确认是否为 Apple Developer ID Application 证书。" >&2
  fi

  if [[ "${UPLOAD_SECRETS}" == "true" ]]; then
    upload_github_secrets "${P12_INPUT_PATH}" "${resolved_identity}"
  fi
  print_developer_id_guidance "${P12_INPUT_PATH}" "${resolved_identity}" "${cert_sha1}"
}

# 解析参数、初始化临时工作目录并分发执行对应证书配置模式。
main() {
  parse_args "$@"
  WORK_TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/smartdesktop-cert.XXXXXX")"
  trap cleanup_work_dir EXIT

  if [[ "${SETUP_MODE}" == "${MODE_SELF_SIGNED}" ]]; then
    run_self_signed_mode
  else
    run_developer_id_mode
  fi
}

main "$@"
