# SmartDesktop 本地研发、发布打包与运维排障手册

> 面向开发者与发布维护者的日常联调、独立打包、权限排障与手动压力测试操作指南。

---

## 1. 环境前置依赖

| 类别 | 依赖项 | 版本 / 说明 |
| :--- | :--- | :--- |
| 操作系统 | macOS | 最低 **macOS 15.0+**（对齐 `WasmKit 0.5.1`）；**macOS 26+** 自动启用原生 `NSGlassEffectView` Liquid Glass 材质，旧版本自动回退 `NSVisualEffectView` |
| 原生工具链 | Swift | **Swift 6.3+**（`swift-tools-version: 6.3`，支持纯 Swift 零 JIT `WasmKit` 依赖） |
| 前端与脚本 | Node.js / pnpm / Python | **Node.js 24**、**pnpm 10+**、系统 `python3`（用于规范巡检与跨端共享契约校验） |
| 可选静态检查 | `swiftlint` / `swiftformat` | 通过 `brew install swiftlint swiftformat` 安装；未安装时 `./scripts/check-standards.sh` 会自动提示并跳过 |
| 可选 AI 通道 | `agy` / `codex` / `ollama` / Gemini | 零 API Key 即可运行：支持订阅 CLI（Antigravity `agy`、Codex `codex`）、本地离线模型（`ollama`，默认 `http://127.0.0.1:11434` 与 `qwen2.5-coder:7b`）及 Google AI Studio（Gemini） |

### 首次环境初始化

```bash
# 安装 Web 画布依赖（React 19 + Vite + Vitest + Biome + Playwright）
pnpm --dir canvas install

# 如需运行 E2E、视觉基线回归或手动 Web 压力测试，安装 Playwright Chromium 内核
pnpm --dir canvas exec playwright install chromium
```

---

## 2. 本地联调

### 2.1 全栈热更新联调（推荐）

```bash
./scripts/dev.sh
```

- 自动在 `http://127.0.0.1:5173` 启动 Canvas Vite 开发服务器；
- 向原生壳注入环境变量 `SMARTDESKTOP_DEV_URL=http://127.0.0.1:5173`，并执行 `swift run --package-path macos` 启动 Debug 原生应用；
- 按全局快捷键 `⌥Space`（可在设置中切换为 `⌃Space` / `⌥⇧Space` / `⌘⇧Space`）切换 **Desktop Mode ↔ HUD Mode**；按 `Ctrl+C` 退出脚本时会自动清理后台 Vite 进程。

### 2.2 浏览器独立 Mock 预览（纯前端开发）

```bash
pnpm --dir canvas dev
```

- 浏览器访问 `http://127.0.0.1:5173`；
- 未检测到 `window.webkit` 时，画布自动启用内置 Browser Mock Harness（基于 `shared/fixtures/` 确定性快照），支持独立调试 Apple Liquid Glass 视觉、Schema 组件、沙箱宿主与交互流程，无需启动 Swift 原生壳。

---

## 3. 应用图标生成、发布打包、Tag CD 与自动更新

### 3.1 使用 Nano Banana 3 重新生成或替换应用图标

仓库提供零外部 Python 依赖的图标生成与 `.icns` 打包工具链（`scripts/generate-app-icon.sh`），默认调用 Google AI Studio 的 Nano Banana 3 模型（`gemini-nano-banana-3`）生成符合 Apple Liquid Glass 视觉规范的应用图标，并通过 macOS `sips` + `iconutil` 编译标准 10 档分辨率 `.icns`：

```bash
# 预检生效模型、接口端点、鉴权来源与输出路径（不发网络请求、不写盘）
./scripts/generate-app-icon.sh --dry-run

# 调用 Nano Banana 3 生成 AppIcon.png 并自动编译 AppIcon.icns
GEMINI_API_KEY="your-api-key" ./scripts/generate-app-icon.sh

# 覆写模型名或自定义图标提示词（亦支持 NANO_BANANA_MODEL 环境变量）
./scripts/generate-app-icon.sh --model gemini-nano-banana-3 --prompt "Custom Apple Liquid Glass macOS icon..."

# 已有高清源图时直接编译 AppIcon.icns（无需 API Key）
./scripts/generate-app-icon.sh --from-image path/to/highres-icon.png
```

- **鉴权优先级**：优先读取 `GEMINI_API_KEY` 环境变量；若未设置且在 macOS 本机运行，自动尝试从登录钥匙串读取 `com.smartdesktop.app.llm` / `google_ai_studio_api_key`。
- **产物落盘路径**：默认输出至 `macos/Sources/SmartDesktopApp/Resources/AppIcon.png` 与 `macos/Sources/SmartDesktopApp/Resources/AppIcon.icns`（均已在 `macos/Package.swift` 中配置 `exclude`，避免 SwiftPM 资源告警）。

### 3.2 打包独立自包含 `SmartDesktop.app` 与分发安装包

```bash
# 默认本机架构打包：自动探测本机固定发布证书（Developer ID 或 SmartDesktop Release Signing），禁止静默 ad-hoc
./scripts/build-release.sh

# 完整 Universal（Apple Silicon + Intel）正式发布打包（含 .zip、.dmg 与 SHA256SUMS.txt）
./scripts/build-release.sh --version 0.2.0 --build-number 42 --arch universal --package

# 复用已编译的 canvas/dist 加速重新组装
./scripts/build-release.sh --skip-canvas --arch native --package

# 仅限一次性临时调试且不安装到 /Applications 时，显式允许回退至 ad-hoc 签名
./scripts/build-release.sh --allow-adhoc
```

打包流水线自动完成以下步骤：
1. 编译 `canvas/dist`（传入 `--skip-canvas` 时跳过并直接校验现有产物）；
2. 自动解析版本号与单调递增构建号（`--build-number` 与 `GITHUB_RUN_NUMBER` 均留空时，默认使用 `git rev-list --count HEAD`，避免 `CFBundleVersion` 永远停留在 `1`）；
3. 按 `--arch`（`native` / `universal` / `arm64` / `x86_64`）编译 macOS Release 二进制；
4. 组装 `dist/SmartDesktop.app`，内嵌 `Contents/Resources/canvas/`，通过 `PlistBuddy` 仅向产物 `Contents/Info.plist` 写入版本号、构建号与 `CFBundleIconFile=AppIcon`（不改源码目录 `Info.plist`）；
5. 自动嵌入 `AppIcon.icns`（若仅存在 `AppIcon.png` 且本机有 `iconutil`，自动编译后嵌入）；
6. 签名防呆与 Inside-Out 校验：
   - **自动探测本机固定发布证书**：未显式传入 `CODESIGN_IDENTITY` 且未启用 `--allow-adhoc` 时，自动扫描本机有效代码签名身份，优先匹配 `Developer ID Application:` 前缀，其次精确匹配 `SmartDesktop Release Signing`；**严禁**自动选中 `SmartDesktop Local Dev` 或 `Apple Development:`，避免与 Release CD 证书分裂导致权限互毁；
   - **禁止静默降级为 `ad-hoc`**：未探测到固定发布证书且未显式传入 `--allow-adhoc` 时直接报错退出；设置 `REQUIRE_FIXED_SIGNING=true` 时彻底禁止 `ad-hoc`；
   - **支持三种显式模式**：**Apple Developer ID Application**（Hardened Runtime `--options runtime` + 时间戳 + 自动注入 `scripts/SmartDesktop.entitlements` 权限声明 + 可选 Apple 公证与装订票据）、**固定自签名证书**（锁定固定叶证书 SHA-1 的 Designated Requirement，绝不退化为 `cdhash`）与显式 `--allow-adhoc` 临时调试模式；签后自动校验 0 个未签名 Mach-O、`codesign -d -r -`、Developer ID 权限声明、二进制、版本号、内嵌 `canvas/index.html` 与图标文件完整性；
7. 传入 `--package` 时额外生成 `dist/SmartDesktop-<version>-macos-<arch>.zip`、含 `/Applications` 快捷方式的拖拽安装镜像 `dist/SmartDesktop-<version>-macos-<arch>.dmg` 及仅含文件名的 `dist/SHA256SUMS.txt`；若启用 Apple 公证，会在装订票据后自动使用已装订的 `SmartDesktop.app` 重打包 `.zip` 并重算 `SHA256SUMS.txt`。

### 3.3 手动打 Tag 触发 GitHub Release CD 发布新版本

**方式一：使用发布辅助脚本（推荐）**

```bash
# 校验 SemVer、同步 Info.plist 版本号并创建本地 annotated tag（默认不自动推送）
./scripts/tag-release.sh 0.2.0

# 一步创建并推送分支与 Tag，立即触发 GitHub Actions Release CD
./scripts/tag-release.sh 0.2.0 --push
```

**方式二：原生 Git Tag 推送**

```bash
git tag -a v0.2.0 -m "Release v0.2.0"
git push origin v0.2.0
```

**方式三：GitHub Actions 手动调度（`workflow_dispatch`）**
- 打开仓库 **Actions → Release CD → Run workflow**，可按需指定 `tag`、`prerelease` 及 `regenerate_icon`（设为 `true` 且仓库已配置 `GEMINI_API_KEY` Secret 时，流水线自动调用 Nano Banana 3 重新生成 `AppIcon.icns`）。

**Release CD（`.github/workflows/release.yml`）执行链路：**
1. `verify-release-gate`（Linux）：运行 `./scripts/check-standards.sh`、跨端契约与规范自测、Canvas 生产构建及单测；
2. `build-and-publish-macos`（macOS）：校验 Tag 符合 SemVer、运行 `swift test --no-parallel`（严守压测物理隔离红线）、强制要求配置固定签名证书并将 `.p12` 导入随机密码隔离临时钥匙串（缺少签名 Secret 直接失败中止，严禁回退 `ad-hoc`）、在 `REQUIRE_FIXED_SIGNING=true` 硬门禁下执行 `./scripts/build-release.sh --arch universal --package`（自动适配 Developer ID + Entitlements + 可选 Apple 公证或固定自签名证书）、校验 `shasum -a 256 -c SHA256SUMS.txt`、`lipo -info` 双架构切片并硬断言签名产物不含 `Signature=adhoc` 与 `cdhash`、幂等创建/更新 GitHub Release，最后在 `if: always()` 步骤中彻底销毁临时钥匙串与残留文件。

### 3.4 应用内自动更新检查、SHA-256 校验与一键重启更新机制

- **版本探测**：SmartDesktop 支持自动周期检查与用户手动点击检查更新，向 GitHub Releases 查询最新稳定版本，使用语义化版本（SemVer）比对当前应用 `CFBundleShortVersionString`；发现更高版本后展示更新摘要与一键升级入口。
- **资产下载与 SHA-256 强校验**：触发更新后，应用并行/顺序拉取对应版本的 `SmartDesktop-<version>-macos-universal.zip` 与 `SHA256SUMS.txt`，在本地计算下载压缩包的 SHA-256 摘要并与清单严格核对；若摘要不匹配、清单缺失或网络中断，立即终止更新流程并保持当前版本不受影响。
- **安全替换与一键重启**：校验通过后在临时隔离目录解压并核验新版 `SmartDesktop.app` 结构与签名，随后通过后台替换流程原子替换当前 `.app` Bundle 并自动重新拉起新版本应用；升级过程全程保留 `~/Library/Application Support/SmartDesktop/state.db` 本地数据库与 macOS 钥匙串配置。

### 3.5 固定证书签名与更新免重复授权（Developer ID / 自签名双模式）

#### 为什么 ad-hoc 签名会导致每次更新都重新索要权限？
macOS 的 TCC 隐私数据库（文件与文件夹访问、自动化控制）与 Keychain ACL 并非仅按 Bundle ID 识别应用，而是按应用的 **Code Signing Designated Requirement（`csreq`）** 校验身份。使用 ad-hoc 签名（`codesign --sign -`）时，由于没有固定证书锚点，Designated Requirement 会退化为当前二进制的 **Code Directory Hash（`cdhash`）**——每次发版重新编译后 `cdhash` 必然变化，系统因此将新版本视作全新未知应用，强制再次弹出全部权限与钥匙串授权确认框。

使用同一张固定签名证书后，不同版本的 `SmartDesktop.app` 始终具备**字节级完全一致的 Designated Requirement**，macOS 在原地更新后能够无缝延续既有的 TCC 权限与 Keychain 访问授权。

#### GitHub Actions Release CD Secrets 一览

| Secret 名称 | 方案 A（Developer ID） | 方案 B（固定自签名） | 说明 |
| :--- | :---: | :---: | :--- |
| `MACOS_SIGNING_CERT_P12` | 必填 | 必填 | Base64 编码的 `.p12` 证书与私钥（单行无换行） |
| `MACOS_SIGNING_CERT_PASSWORD` | 必填 | 必填 | 导入 `.p12` 所需的密码 |
| `MACOS_CODESIGN_IDENTITY` | 可选（推荐） | 可选（推荐） | 证书 CN 名称；留空时 CI 自动从临时钥匙串探测 |
| `APPLE_ID` | 可选（公证） | 不适用 | Apple Developer 账号邮箱 |
| `APPLE_APP_SPECIFIC_PASSWORD` | 可选（公证） | 不适用 | Apple ID App 专用密码 |
| `APPLE_TEAM_ID` | 可选（公证） | 不适用 | 10 位 Apple Developer Team ID |

> 敏感证书产物目录 `.signing-out/` 及 `*.p12`、`*.cer`、`*.key`、`*.pem` 均已加入 `.gitignore`，严禁将私钥或证书提交至 Git 仓库。

#### 方案 A：Apple Developer ID Application + 可选 Apple 公证（推荐对外公开发行）
1. 在 Apple Developer 后台签发 **Developer ID Application** 证书，在本地「钥匙串访问」中将其与私钥一起导出为 `.p12`；
2. 运行配置脚本校验 `.p12` 并写入 GitHub Secrets：
   ```bash
   # 仅校验并打印 gh secret set 配置指引
   ./scripts/setup-signing-cert.sh --mode developer-id --p12 /path/to/DeveloperID.p12

   # 或直接一步安全上传 3 个签名 Secrets（不打印明文密码）
   ./scripts/setup-signing-cert.sh --mode developer-id --p12 /path/to/DeveloperID.p12 --upload-secrets
   ```
3. 如需开启 Apple 公证（消除 Gatekeeper 首次拦截弹窗），在仓库额外配置 `APPLE_ID`、`APPLE_APP_SPECIFIC_PASSWORD`、`APPLE_TEAM_ID` 三个 Secrets。CI 会在打包 `.dmg` 后自动执行 `xcrun notarytool submit --wait`、`xcrun stapler staple` 装订票据至 `.app` 与 `.dmg`，并用已装订票据的 `SmartDesktop.app` 重新打包 `.zip` 与重算 `SHA256SUMS.txt`。
4. **Hardened Runtime 与 `scripts/SmartDesktop.entitlements`**：Developer ID 签名必须启用 Hardened Runtime（`codesign --options runtime`），macOS 在该模式下默认拦截未显式声明权限的 Apple Events 自动化调用。`scripts/build-release.sh` 在 `developer-id` 模式下会自动为 `Contents/MacOS/SmartDesktop` 与外层 `SmartDesktop.app` 注入 `scripts/SmartDesktop.entitlements`（声明 `com.apple.security.automation.apple-events = true`），并在签后通过 `codesign -d --entitlements -` 校验该权限已生效，确保 iTerm2、Google Chrome、Finder 与 System Events 自动化不被系统静默拦截。

#### 方案 B：免费固定自签名证书 + 本机一次性信任（零 Apple Developer 年费，适合个人与团队自用）
1. 一键生成 10 年有效期的 RSA-4096 固定代码签名证书（输出 `.signing-out/SmartDesktop-Signing.p12` 与 `.cer`）：
   ```bash
   # 生成证书并打印本机信任命令与 Secrets 配置命令
   ./scripts/setup-signing-cert.sh --mode self-signed

   # 或生成后直接自动上传 GitHub Secrets
   ./scripts/setup-signing-cert.sh --mode self-signed --upload-secrets
   ```
2. **在本机完成一次性信任**（每个使用该自签名发行版的设备仅需执行一次）：
   - **命令行方式**：
     ```bash
     sudo security add-trusted-cert -d -r trustRoot -p codeSign -k /Library/Keychains/System.keychain ".signing-out/SmartDesktop-Signing.cer"
     ```
   - **图形界面方式**：双击 `.signing-out/SmartDesktop-Signing.cer` 导入「钥匙串访问」→ 双击该证书 → 展开「信任」→ 将「代码签名」设为 **始终信任**。
3. **本地构建与 Release CD 统一证书（导入同一份 `SmartDesktop-Signing.p12`）**：
   - 如需在本地运行 `./scripts/build-release.sh` 并覆盖安装到 `/Applications/SmartDesktop.app`，请将与 GitHub Actions `MACOS_SIGNING_CERT_P12` **完全相同的 `SmartDesktop-Signing.p12`** 导入本机登录钥匙串：
     ```bash
     # 将同一份固定发布私钥与证书导入本机登录钥匙串（授权 codesign 访问）
     security import ".signing-out/SmartDesktop-Signing.p12" \
       -k "${HOME}/Library/Keychains/login.keychain-db" \
       -P "$(tr -d '\r\n' < .signing-out/p12-password.txt)" \
       -T /usr/bin/codesign \
       -T /usr/bin/security

     # 确认本机有效代码签名身份已出现 "SmartDesktop Release Signing"
     security find-identity -v -p codesigning
     ```
   - 导入后，直接运行 `./scripts/build-release.sh` 即可自动探测并命中 `SmartDesktop Release Signing`（或 `Developer ID Application:`），确保本地构建产物与 GitHub Release CD 产物的 `csreq` 字节级一致，交互覆盖安装零权限丢失。
4. 构建与 CI 流水线在自签名模式下会显式锁定固定 Designated Requirement：
   ```text
   designated => identifier "com.smartdesktop.app" and certificate leaf = H"<40位SHA-1>"
   ```
   并在签名后及 Release CD 校验步骤自动硬断言 `codesign -dv --verbose=2` 不含 `Signature=adhoc` 且 `codesign -d -r -` **不含 `cdhash`**，彻底杜绝回归；同时建议妥善离线备份 `.signing-out/SmartDesktop-Signing.p12`（丢失后重建证书将导致所有设备需要重新信任一次）。

#### 本地签名防坑守则（避免权限反复丢失）
- **严禁混用其他本地自签名证书**：切勿使用 `SmartDesktop Local Dev`、`Apple Development:` 或另建第二张自签名证书签出的 `.app` 覆盖安装到 `/Applications`。`scripts/build-release.sh` 默认拒绝自动选中这些证书并禁止静默降级为 `ad-hoc`；若仅做一次性本地验证且**绝不安装到 `/Applications`**，才可显式使用 `./scripts/build-release.sh --allow-adhoc`。
- **保持单副本安装，及时清理残留 `.app`**：若磁盘上同时存在 `/Applications/SmartDesktop.app`、`dist/SmartDesktop.app`、`~/Downloads/SmartDesktop.app` 或废纸篓里的旧副本，macOS LaunchServices 与 TCC 可能将权限条目绑定到不同副本而引起授权异常。可用以下命令排查并清理多余副本：
  ```bash
  mdfind "kMDItemCFBundleIdentifier == 'com.smartdesktop.app'"
  ```

#### 升级过渡说明（从 `v0.1.0` ad-hoc 版升级）
- 从早期 ad-hoc 签名的 `v0.1.0` 首次升级到固定证书签名版本时，由于应用身份由临时 `cdhash` 切换为固定证书锚点，macOS 会**最后一次**请求 TCC 隐私权限（文件与文件夹 / 自动化）及钥匙串授权；
- 完成这一次授权后，此后每一次基于同一固定证书签名的自动更新或覆盖安装都会命中完全一致的 `csreq`，**永久免重复授权**。

### 3.6 本地安装、启动与运行日志排查

```bash
# 直接试跑当前构建产物
open dist/SmartDesktop.app

# 安装至本机「应用程序」目录
cp -R dist/SmartDesktop.app /Applications/
```

- **菜单栏常驻**：应用配置 `LSUIElement = true`，不占用 Dock 图标；可通过右上角菜单栏图标呼出/关闭 HUD、隐藏/显示画布、暂停/恢复自动感知、打开设置或退出应用。
- **SQLite 数据文件**：`~/Library/Application Support/SmartDesktop/state.db`（WAL 模式，运行时伴随 `state.db-wal` / `state.db-shm` 临时文件）。

生产 Swift 代码严禁裸 `print()`，统一通过 `os.Logger` 写入系统日志（子系统固定为 `com.smartdesktop.app`）：

```bash
# 回溯最近 15 分钟的运行日志（含 info 与 debug 级别）
/usr/bin/log show --predicate 'subsystem == "com.smartdesktop.app"' --last 15m --info --debug

# 实时跟踪当前运行的 SmartDesktop 日志流
/usr/bin/log stream --predicate 'subsystem == "com.smartdesktop.app"' --level debug
```

此外，可在应用设置窗口的「诊断」面板中实时查看采集器状态、近期脱敏 Bridge 消息、LLM 路由耗时与排版求解记录。

---

## 4. macOS 权限与隐私排障

| 权限 / 数据项 | 涉及模块与行为 | 常见排障与处理方式 |
| :--- | :--- | :--- |
| **工作区项目目录** | 默认自动扫描 `~/Documents/Projects`；支持在「设置 → 通用与感知 → 工作区项目目录」通过 `NSOpenPanel` 添加多个本地 Git 仓库目录 | 若项目状态不刷新，检查目录内是否存在 `.git`，并在「系统设置 → 隐私与安全性 → 文件与文件夹」确认已授权 |
| **`~/Downloads` 与桌面截图** | `InboxCollector` 监听 `~/Downloads` 与系统截图目录（默认 `~/Desktop`，自动读取 `com.apple.screencapture` 的 `location` 配置） | 首次访问触发 macOS 弹窗时请选择允许；若曾误拒，在「隐私与安全性 → 文件与文件夹」中为 SmartDesktop 勾选「下载文件夹」与「桌面文件夹」 |
| **iTerm2 / Chrome 自动化（可选）** | `ITerm2Collector` 与 `ChromeCollector` 默认关闭，仅在用户手动开启时通过 AppleScript 读取只读会话/标签；`Info.plist` 已声明 `NSAppleEventsUsageDescription` | 首次开启将弹出 Automation 授权框；若曾拒绝，前往「系统设置 → 隐私与安全性 → 自动化」重新勾选，或执行 `tccutil reset AppleEvents com.smartdesktop.app` 重置后重新授权 |
| **Keychain API Key 存储与清理** | Google AI Studio API Key 通过 macOS `Security` 框架加密存登录钥匙串（Service：`com.smartdesktop.app.llm`，Account：`google_ai_studio_api_key`），绝不落盘明文、绝不下发 WebView | 优先在「设置 → AI 模型」点击「清除」；亦可用命令行清理（见下方命令） |

### Keychain API Key 命令行核查与清理

```bash
# 检查钥匙串中是否存在已保存的 Gemini API Key（仅验证条目存在性）
security find-generic-password -s "com.smartdesktop.app.llm" -a "google_ai_studio_api_key" >/dev/null && echo "已配置" || echo "未配置"

# 从 macOS 登录钥匙串彻底删除已保存的 Gemini API Key
security delete-generic-password -s "com.smartdesktop.app.llm" -a "google_ai_studio_api_key"
```

### 隐私与沙箱安全边界
- 外发至任何 LLM 通道的上下文均先经 `PrivacyRedactor` 脱敏（用户主目录替换为 `~`、掩码 API Key / Bearer Token / 密码赋值及银行与密码管理器隐私域名黑名单）；
- 所有 AI 生成的沙箱微组件均运行在 `sandbox="allow-scripts"` 与 `default-src 'none'; connect-src 'none'` 断网 `iframe` 中，并经静态安全审计器拦截危险 API 与未声明能力调用。

---

## 5. 五层测试与手动压力测试隔离规范

### 5.1 日常开发与发布门禁命令

| 门禁命令 | 覆盖范围 | 适用时机 |
| :--- | :--- | :--- |
| `./scripts/check-standards.sh` | 四条注释/常量规范、单文件行数上限、跨层 `import` 禁令、压测隔离守卫、SwiftLint/SwiftFormat/Biome | 每次改码后必跑 |
| `./scripts/test-fast.sh` | 规范巡检 + `tests/contract/` 共享 Schema/Fixture 契约校验 + Swift 单测/集成测试 + Canvas Vitest 测试 | 日常迭代与提交前必跑 |
| `./scripts/test-e2e-visual.sh` | Playwright 业务全链路 E2E + Apple Liquid Glass 多分辨率视觉基线回归（独立端口 `5175`，配置：`canvas/playwright.config.ts`） | 涉及 UI、交互、Bridge 或发布前必跑 |

> 如视觉变更已确认符合设计预期，可按需运行 `./scripts/test-e2e-visual.sh --update-snapshots` 更新视觉基线并逐张人工复核。

### 5.2 手动压力测试物理隔离红线

压力测试套件执行高并发 FSEvents 写入风暴、1,000 次高密度排版求解、10 万行 SQLite 吞吐与 200 轮沙箱高频创建/销毁内存测算，**严格实行物理与流程双重隔离**：

- **独立 Swift 压测包**：`tests/stress/swift/Package.swift`（`SmartDesktopStress`）通过本地路径依赖 `../../../macos`，绝不混入 `macos/Package.swift`；
- **独立 Web 压测配置**：`tests/stress/web/playwright.stress.config.ts` 使用独立 Vite 端口 `5176`，并为 Chromium 启用 `--js-flags=--expose-gc` 供脚本主动触发 GC 测量堆净增，绝不被 `canvas/playwright.config.ts` 加载；
- **自动化隔离守卫**：`./scripts/check-standards.sh` 强制拦截 `test-fast.sh`、`test-e2e-visual.sh`、`check-standards.sh` 与 `.github/workflows/ci.yml` 中任何触发压力测试的引用，并确保 `.github/workflows/stress-manual.yml` 仅允许 `workflow_dispatch` 手动触发。

### 5.3 如何安全手动执行压力测试

**方式一：本机交互确认执行（推荐）**

```bash
./scripts/test-stress-manual.sh
# 按提示输入精确口令 YES 后开始执行 Swift 与 Web 隔离压测
```

**方式二：本机显式参数确认执行**

```bash
./scripts/test-stress-manual.sh --yes
```

**方式三：GitHub Actions 手动触发**
1. 打开仓库 **Actions** 页面，选择工作流 **Stress Tests (Manual Only)**（对应 `.github/workflows/stress-manual.yml`）；
2. 点击 **Run workflow**，填写本次触发原因（`reason`）后手动启动，等待 `macos-15` Runner 输出指标结果。

---

## 6. 便携 Rust 工具链组装与双轨 Inside-Out 签名发布（ADR-0010）

SmartDesktop 支持免 Xcode CLT 的同构便携 Rust 工具链（`sd-darwin-ld` + Clean-room MIT Darwin `.tbd` stub + 预编译 `libsd_plugin_sdk.rlib`），并通过 `build-release.sh` 提供标准轻装版（`--variant slim`）与 ARM64 全量离线版（`--variant full-arm64`）双轨构建。

### 6.1 本机快速组装与 `env -i` 隔离冒烟

```bash
# 从本机已装 rustc 离线组装便携工具链并执行 env -i PATH=/nonexistent 隔离编译运行冒烟
./scripts/prepare-rust-toolchain.sh \
  --from-local-rustc \
  --output-dir dist/rust-toolchain-arm64 \
  --smoke-test

# 从官方锁定版本（带 SHA-256 校验）组装、Inside-Out 签名并打包 .tar.zst + .sha256
./scripts/prepare-rust-toolchain.sh \
  --rust-version 1.85.0 \
  --arch arm64 \
  --output-dir dist/rust-toolchain-arm64 \
  --output-archive dist/smartdesktop-rust-toolchain-1.85.0-arm64.tar.zst \
  --sign \
  --smoke-test
```

### 6.2 双轨变体与 Inside-Out 逐一 Mach-O 签名

`scripts/build-release.sh` 已彻底废除 `codesign --deep`，改为严格 Inside-Out 签名（全部 `.dylib` → `Contents/Helpers/` 内 Mach-O → `Contents/MacOS/SmartDesktop` → 外层 `.app`），并在签后逐一断言 0 个未签名 Mach-O：

```bash
# 1) 默认标准轻装版（~22 MB，不内嵌工具链）
./scripts/build-release.sh --variant slim --arch universal --package

# 2) ARM64 全量离线版（内嵌便携工具链至 Contents/Helpers/rust-toolchain/）
./scripts/build-release.sh \
  --variant full-arm64 \
  --toolchain-dir dist/rust-toolchain-arm64 \
  --package
```

### 6.3 WASM 双模工具链（`wasm32-wasip1` + 纯 Swift `WasmKit`）构建与冒烟

自 ADR-0010 Phase 2（`S4-04`）起，`macos/Package.swift` 在 `SmartDesktopCollectors` 模块接入纯 Swift 解释型运行时 `WasmKit` / `WasmKitWASI`（`>= 0.5.1`，零 JIT 权限需求，`SmartDesktopCore` 仍严格保持零外部依赖），同时便携工具链支持在同一份 `rustc` + `rust-lld` 上叠加 `wasm32-wasip1` 目标：

- **默认策略**：
  - 官方拉取模式默认开启 `--include-wasm`：额外下载并校验 `rust-std-<ver>-wasm32-wasip1.tar.xz`，仅保留 `lib/rustlib/wasm32-wasip1/lib/` 下的 `.rlib` / `.rmeta` 与 `self-contained/`，预编译 `sd-sdk/libsd_plugin_sdk_wasm32.rlib`，并在 `manifest.json` 与 `sd-sdk/abi.json` 写入 `"wasmTargetAvailable": true`；
  - `--from-local-rustc` 离线模式自动探测本机 `rustc` sysroot 是否已安装 `wasm32-wasip1`（存在即自动纳入，缺失时安全回退仅组装原生目标并写入 `"wasmTargetAvailable": false`）；显式传入 `--include-wasm` 则在缺失时报错中止，传入 `--no-wasm` 则强制跳过 WASM 目标；
  - `--smoke-test` 在 `wasmTargetAvailable == true` 时，额外在 `env -i PATH=/nonexistent` 下验证 `rustc --target wasm32-wasip1 --crate-type cdylib` 离线零报错产出合法 `.wasm`（断言 `\x00asm` 魔数）；
  - `.github/workflows/build-toolchain.yml` 默认启用 `--include-wasm`，并在 `workflow_dispatch` 中提供 `include_wasm` 布尔开关按需切换。

```bash
# 本机启用 WASM 双模离线组装与隔离冒烟（若本机尚未安装目标，先执行 rustup target add）
rustup target add wasm32-wasip1
./scripts/prepare-rust-toolchain.sh \
  --from-local-rustc \
  --include-wasm \
  --output-dir dist/rust-toolchain-arm64 \
  --smoke-test

# 显式仅组装原生目标（跳过 wasm32-wasip1，用于最小体积排障）
./scripts/prepare-rust-toolchain.sh \
  --from-local-rustc \
  --no-wasm \
  --output-dir dist/rust-toolchain-arm64-native-only \
  --smoke-test

# 官方锁定版本双模组装、Inside-Out 签名、隔离双模冒烟并打包 .tar.zst
./scripts/prepare-rust-toolchain.sh \
  --rust-version 1.85.0 \
  --arch arm64 \
  --include-wasm \
  --output-dir dist/rust-toolchain-arm64 \
  --output-archive dist/smartdesktop-rust-toolchain-1.85.0-arm64.tar.zst \
  --sign \
  --smoke-test
```

