# ADR-0006：CD 自动化发布、Nano Banana 3 应用图标与零依赖自动更新架构

- **状态**：已采纳（Accepted）
- **日期**：2026-12-30
- **决策角色**：`smartdesktop-architect`（系统架构师）
- **关联文档**：[01-product-design.md](../01-product-design.md) · [02-architecture.md](../02-architecture.md) · [03-code-structure-and-standards.md](../03-code-structure-and-standards.md) · [04-development-plan.md](../04-development-plan.md) · [05-team-and-workflow.md](../05-team-and-workflow.md) · [06-liquid-glass-design-spec.md](../06-liquid-glass-design-spec.md) · [ADR-0001](./ADR-0001-hybrid-swift-webview-architecture.md) · [ADR-0002](./ADR-0002-subscription-cli-and-local-llm-providers.md) · [ADR-0003](./ADR-0003-visual-verified-ai-layout-and-bento-widgets.md) · [ADR-0004](./ADR-0004-conversational-desktop-agent-and-tool-calling.md) · [ADR-0005](./ADR-0005-visual-verified-ai-wallpaper-generation.md)

---

## 1. 背景与核心问题

在完成 P0–M3 核心能力、双层可视化验证（[ADR-0003](./ADR-0003-visual-verified-ai-layout-and-bento-widgets.md)）、对话式桌面 Agent（[ADR-0004](./ADR-0004-conversational-desktop-agent-and-tool-calling.md)）及美化终检壁纸生图闭环（[ADR-0005](./ADR-0005-visual-verified-ai-wallpaper-generation.md)）后，SmartDesktop 已具备完整可用的桌面产品能力，但在「工程交付、品牌资产与应用内版本演进」最后一公里仍存在三类架构缺口：

1. **缺乏可复现的 Universal macOS CD 发布流水线**：现有 `scripts/build-release.sh` 仅支持在本地单架构构建裸 `SmartDesktop.app`，缺乏由语义化 Git Tag（`vX.Y.Z`）或人工 `workflow_dispatch` 触发的 GitHub Actions CD 流水线，无法自动产出同时支持 Apple Silicon（`arm64`）与 Intel（`x86_64`）的 Universal `.app`、`.zip`、`.dmg` 与 `SHA256SUMS.txt` 并发布至 `ryanhe919/mac-smart-desktop` GitHub Releases。
2. **应用包缺少统一 Liquid Glass 风格的原生图标资产与生成工具链**：`macos/Sources/SmartDesktopApp/Resources/Info.plist` 尚未声明 `CFBundleIconFile`，应用包内缺少多分辨率 `AppIcon.icns`，导致在访达、应用程序目录、设置窗口与系统弹窗中均显示 macOS 默认占位图标；亟需建立基于 Google Nano Banana 3（`gemini-nano-banana-3`）的图标生成与 `.icns` 打包工具链，并将确定性产物嵌入 `.app`。
3. **缺少原生零依赖自动更新闭环**：作为常驻 macOS 桌面层的独立分发应用，用户当前无法在应用内自动识别 GitHub Releases 新版本、完成加密级完整性校验并安全替换重启；同时又必须严守 SwiftPM 零外部二进制依赖、单一信任边界、无证书开源分发兼容以及不污染 `shared/` 跨端桥接协议的架构红线。

---

## 2. 备选方案对比与 YAGNI 权衡

### 2.1 应用内自动更新架构选型

| 维度 | 方案 A：引入 Sparkle 2 (`Sparkle.xcframework`) | 方案 B：仅保留「打开 GitHub Releases」静态外链 | 方案 C（采纳）：自研原生零依赖 GitHub Releases + `CryptoKit` SHA-256 + `ditto` 原子替换更新器 |
| :--- | :--- | :--- | :--- |
| **依赖复杂度与 SwiftPM 哲学** | 必须引入大型第三方二进制 `xcframework` 与外部 SwiftPM 依赖，破坏仓库原生零第三方依赖基线 | 零依赖，但无完整更新闭环 | **零外部依赖**：完全基于 macOS 系统内建 `Foundation`、`CryptoKit`、`AppKit`/`SwiftUI`、`/usr/bin/ditto`、`/bin/sh` 与 `/usr/bin/open` |
| **签名与密钥基础设施成本** | 依赖 XPC Services 嵌套签名、`appcast.xml` 托管与预先配置 `SPARKLE_EDDSA_KEY` 私钥 Secret，与当前无付费 Apple Developer ID 证书的开源直接分发场景严重冲突 | 无额外密钥负担，但缺乏自动化校验 | **直接以 GitHub Releases API + `SHA256SUMS.txt` / Asset `digest` 为单一发布真源**，无需维护独立 `appcast.xml` 服务器或 EdDSA 密钥体系，无证书开源发布零门槛开箱即用 |
| **更新体验与安全性** | 自动下载解压体验成熟，但黑盒 XPC 排障成本高 | 用户需手工核对架构、验证哈希、解压拖拽覆盖并重启 | 应用内一键检查、进度下载、`CryptoKit.SHA256` 强制核验、Bundle 身份与版本校验、带备份回滚的原子替换与自动重启；只读卷/调试态自动优雅降级至 GitHub Release 页面 |
| **可测试性与模块边界** | 紧耦合 AppKit/XPC，难以在纯单元测试中覆盖核心解析与安全拦截 | 几乎无领域逻辑 | 解析与安全规则完全下沉至 `SmartDesktopCore/Update/`（零 AppKit/WebKit），外部网络/下载/安装通过最小协议注入，单测 100% 确定性覆盖 |

### 2.2 跨端协议 `shared/` 零变更决策（YAGNI 与单一边界）

| 维度 | 方案 A：新增 `app.checkUpdate` / `app.installUpdate` RPC 与 `update.status` 事件推给 Web 画布 | 方案 B（采纳）：`shared/` 零变更，更新能力完全收敛于 macOS 原生壳 |
| :--- | :--- | :--- |
| **协议收敛度** | 扩大跨端 `shared/protocol/` 契约、TS/Swift 编解码器与契约测试维护面 | **`shared/` 100% 零变更**：严格维持当前既有 **15 个 RPC 方法与 7 个事件主题**（注：`ADR-0005` 时期为 6 事件，后续既有架构已增补 `canvas.command` 为第 7 事件，本次决策对现有 `shared/protocol/` 与 `shared/widget-schema/` 零修改、零扩展） |
| **领域内聚性** | 桌面画布只负责小组件与工作流交互，承载系统软件更新属于职责越界 | 软件更新与 `LaunchAtLoginService`、`SystemPermissionService` 同属纯 macOS 宿主生命周期能力，由 `SmartDesktopCore/Update/` + `SmartDesktopApp/Update/` + `StatusBarController` 菜单项 + 原生设置页（`GeneralSettingsView`）直接闭环，**零冗余 Web Bridge 透传** |

---

## 3. 架构决策

### 3.1 CD 自动化发布流水线与资产命名契约

#### 1. 触发与发布目标
- **工作流文件**：`.github/workflows/release.yml`（由 `smartdesktop-infra-dev` 落地）。
- **受控触发机制**：
  - **Git Tag 触发**：推送语义化版本标签（`v*.*.*`，流水线内经正则 `^v[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$` 严格校验，含连字符的预发布标签自动标记为 GitHub Pre-release，稳定自动更新通道则自动过滤之；并配套 `scripts/tag-release.sh` 辅助本地同步 `Info.plist` 版本号、校验干净工作区并安全打 Tag），杜绝日常分支提交误发版；
  - **人工手动触发**：支持 `workflow_dispatch`（提供 `tag`、`prerelease` 与默认关闭的 `regenerate_icon` 三个受控输入参数），便于紧急补发、预发布验证或显式重生成图标。
- **两阶段门禁与发布目标**：
  - **Stage 1（`verify-release-gate`，Linux）**：执行 `./scripts/check-standards.sh`、契约一致性与规范自测（`tests/contract/`）以及 `pnpm --dir canvas build` 与 `pnpm --dir canvas test`；
  - **Stage 2（`build-and-publish-macos`，macOS）**：依赖 Stage 1 通过后执行 `swift test`、`./scripts/build-release.sh --version <ver> --build-number <run_number> --arch universal --package`，随后校验 `shasum -a 256 -c SHA256SUMS.txt` 并以 `lipo -info` 断言同时包含 `arm64` 与 `x86_64` 切片，最终通过 `gh release create`（或已存在时幂等 `gh release upload --clobber`）原子发布至 `ryanhe919/mac-smart-desktop` GitHub Releases（`permissions: contents: write`）。

#### 2. Universal (`arm64` + `x86_64`) 构建与组装链路
`scripts/build-release.sh` 升级为本地开发打包与 CD 流水线的单一构建入口，支持通过架构参数/环境变量选择 `universal`（CD 默认）、`arm64` 或 `x86_64`：
1. **画布产物内嵌**：执行 `pnpm --dir canvas build`，将 `canvas/dist/` 完整复制至 `SmartDesktop.app/Contents/Resources/canvas/`；
2. **双架构编译与合并**：在 macOS Runner 上分别以 `swift build -c release --arch arm64` 与 `swift build -c release --arch x86_64` 编译原生可执行文件，并通过 `/usr/bin/lipo -create` 合成 Universal 二进制写入 `SmartDesktop.app/Contents/MacOS/SmartDesktop`，同时使用 `lipo -info` 断言包含 `arm64` 与 `x86_64` 双切片；
3. **图标与版本元信息注入**：
   - 将仓内确定性资产 `macos/Sources/SmartDesktopApp/Resources/AppIcon.icns` 复制至 `SmartDesktop.app/Contents/Resources/AppIcon.icns`；
   - 将 `Info.plist` 复制至 `SmartDesktop.app/Contents/Info.plist`，校验并写入 `CFBundleIconFile = AppIcon`、`CFBundleShortVersionString = <X.Y.Z>` 与 `CFBundleVersion = <buildNumber>`（保持 `CFBundleIdentifier = com.smartdesktop.app` 恒定不变）；
4. **签名与打包**：
   - 开源默认采用 ad-hoc 深度签名（`codesign --force --deep --sign -`），保障 Apple Silicon 上可执行一致性，同时兼容未来按环境变量注入 Developer ID 证书与公证流程（不作为当前发布前置硬门槛）；
   - 使用 `/usr/bin/ditto -c -k --sequesterRsrc --keepParent SmartDesktop.app <zipPath>` 生成无损保留符号链接与扩展属性的 `.zip` 归档（严禁使用破坏 macOS 资源属性的标准 `zip`）；
   - 使用 `/usr/bin/hdiutil create` 生成包含 `SmartDesktop.app` 与 `/Applications` 快捷替身的压缩 `.dmg` 磁盘镜像；
   - 使用 `shasum -a 256` 为当次发布的 `.zip` 与 `.dmg` 生成标准 `SHA256SUMS.txt`（每行 `<64位小写hex>  <filename>`）。

#### 3. 资产命名契约（CD 与原生更新器单一真源）

| 发布产物 | 强制命名规范 | 消费方与用途 |
| :--- | :--- | :--- |
| **应用更新压缩包** | `SmartDesktop-<version>-macos-<arch>.zip`（CD 默认 `SmartDesktop-<version>-macos-universal.zip`，兼容 `arm64` / `x86_64`） | 原生 `GitHubReleaseParser` 与 `MacOSBundleUpdateInstaller` 自动更新核心输入；同步供终端/脚本用户下载 |
| **磁盘镜像安装包** | `SmartDesktop-<version>-macos-<arch>.dmg`（CD 默认 `SmartDesktop-<version>-macos-universal.dmg`） | 面向首次安装用户的访达拖拽安装载体（原生自动更新器不拉取 `.dmg`） |
| **加密校验和清单** | `SHA256SUMS.txt` | 覆盖同次 Release 全部 `.zip` 与 `.dmg` 的 SHA-256 真源；作为 GitHub Release Asset `digest` 的标准回退与公开可审计清单 |

#### 4. 压测手动隔离红线（不可逾越）
- `.github/workflows/release.yml` **严禁**引用、执行或触发 `tests/stress/`、`./scripts/test-stress-manual.sh` 或 `.github/workflows/stress-manual.yml`；
- 压力测试继续严格限定为人工显式触发，与日常 CI 及 CD 发布流水线物理隔离。

---

### 3.2 Google Nano Banana 3 应用图标生成与 `.icns` 打包工具链

为保证应用图标符合 [docs/06-liquid-glass-design-spec.md](../06-liquid-glass-design-spec.md) 的 Apple Liquid Glass 视觉语言，并杜绝发布流水线对外部在线生图服务的非确定性耦合，图标生成与打包采用 **「按需离线生成入仓 + 确定性编译嵌入」** 架构：

1. **工具链职责分层**：
   - **`scripts/generate-app-icon.sh`**（Bash 入口编排器）：校验运行参数、Python 环境与 `sips` / `iconutil` 系统工具可用性 → 调用 `scripts/lib/generate_app_icon.py` 生成 1024×1024 母版 PNG → 使用 macOS 原生 `sips` 生成完整 `AppIcon.iconset`（覆盖标准 10 档像素：`16x16`、`16x16@2x`、`32x32`、`32x32@2x`、`128x128`、`128x128@2x`、`256x256`、`256x256@2x`、`512x512`、`512x512@2x`）→ 通过 `iconutil -c icns` 编译输出至 `macos/Sources/SmartDesktopApp/Resources/AppIcon.icns`，并清理临时工作目录。
   - **`scripts/lib/generate_app_icon.py`**（Python 生图模块）：调用 Google Nano Banana 3（模型标识 `gemini-nano-banana-3`）生成 1:1 高分辨率透明/圆角方标适配母版图标；API 凭据仅从进程环境变量按需读取，严禁明文落盘或提交进仓库；落盘前执行 PNG 魔数与尺寸合法性校验。
2. **应用包嵌入契约**：
   - `macos/Sources/SmartDesktopApp/Resources/AppIcon.icns` 提交至版本库作为确定性静态资源；
   - `macos/Sources/SmartDesktopApp/Resources/Info.plist` 声明 `<key>CFBundleIconFile</key><string>AppIcon</string>`；
   - `macos/Package.swift` 在 `SmartDesktopApp` 目标中将 `Resources/AppIcon.icns` 与 `Resources/Info.plist` 统一管理（避免 SwiftPM 误报未处理资源警告），并由 `scripts/build-release.sh` 统一组装至 `SmartDesktop.app/Contents/Resources/AppIcon.icns`；
   - **CI/CD 默认确定性零外联原则**：标准 Tag 发布默认直接消费仓内既有的 `AppIcon.icns`，绝不隐式调用外部生图 API；仅当维护者在 `workflow_dispatch` 中显式勾选 `regenerate_icon: true` 且仓库已配置 `GEMINI_API_KEY` Secret 时才按需触发 `./scripts/generate-app-icon.sh`（缺 Secret 时安全跳过并继续使用仓内现有图标），确保常规发版完全可复现、无外部 API 凭据硬耦合。

---

### 3.3 原生零依赖自动更新分层与单向依赖红线

严格遵循 SwiftPM 单向依赖铁律（`SmartDesktopCore` 零 `AppKit`/`SwiftUI`/`WebKit` 依赖；`SmartDesktopApp` 作为薄原生壳承接网络下载、加密校验、进程/文件系统替换与 UI 呈现）：

```mermaid
flowchart LR
    subgraph Core["SmartDesktopCore/Update（纯领域 · 零 AppKit/SwiftUI/WebKit）"]
        SemVer["SemanticVersion\n(SemVer 2.0.0 解析与比较)"]
        Models["AppUpdateModels\n(UpdateArchitecture / AppReleaseInfo\nAppUpdateStatus / UpdateCheckResult)"]
        Parser["GitHubReleaseParser\n(单一信任边界 #1：HTTPS/域名白名单\n≤500MB / 过滤 draft&prerelease / digest&SHA256SUMS)"]
        Consts["Constants+Update\n(白名单域名 / 500MB 上限 / 校验和长度常量)"]
    end

    subgraph App["SmartDesktopApp/Update（原生壳 · AppKit/SwiftUI/CryptoKit）"]
        Client["GitHubReleaseClient / 网络下载层\n(URLSession + 重定向白名单校验 + 流式下载进度)"]
        Installer["MacOSBundleUpdateInstaller\n(单一信任边界 #2：CryptoKit.SHA256\nditto -xk / Info.plist 身份校验 / /bin/sh 原子替换回滚)"]
        Coord["AppUpdateService / Coordinator (@MainActor)\n(启动延迟静默检查 / 手动检查 / 状态编排)"]
    end

    subgraph NativeUI["SmartDesktopApp 原生入口（零 Web Bridge 透传）"]
        StatusBar["StatusBarController\n(菜单栏「检查更新…」与新版本徽标文案)"]
        Settings["GeneralSettingsView & SettingsViewModel\n(版本卡「检查更新 / 下载并安装 / 前往发布页」)"]
        Delegate["AppDelegate\n(装配根依赖注入 · 同 LaunchAtLoginService)"]
    end

    App --> Core
    Client --> Parser
    Client --> Consts
    Installer --> Models
    Installer --> Consts
    Coord --> Client
    Coord --> Installer
    Coord --> Models
    Delegate --> Coord
    StatusBar --> Coord
    Settings --> Coord
```

#### 各层精准职责边界
1. **`SmartDesktopCore/Update/`（纯领域层，零 `AppKit`/`SwiftUI`/`WebKit`）**：
   - `SemanticVersion`：纯值类型，解析与比较 SemVer 2.0.0（规范化去除可选前导 `v`），严格按 `major` → `minor` → `patch` 整数与预发布段规范比较，稳定更新路径自动过滤预发布 Release；
   - `AppUpdateModels`：定义强类型 `UpdateArchitecture`（`arm64` / `x86_64`）、`AppReleaseInfo`（`tagName`、`version`、`title`、`releaseNotes`、`htmlURL`、`assetName`、`downloadURL`、`assetSizeBytes`、`checksumURL`、`expectedSHA256`、`publishedAt`）、`AppUpdateStatus`（`.idle` / `.checking` / `.upToDate(checkedAtMs:)` / `.available` / `.downloading(release:progress:)` / `.verifying` / `.readyToInstall(release:stagedAppPath:)` / `.installing` / `.failed(message:)`）及 `UpdateCheckResult`（`.upToDate` / `.updateAvailable(AppReleaseInfo)`）；
   - `GitHubReleaseParser`：唯一入站解析与校验入口，提供 `parseLatestRelease`、`parseChecksum`、`isTrustedUpdateURL` 与 `isValidSHA256Hex`，集中完成 JSON 解码、`SHA256SUMS.txt` 解析、HTTPS 与域名白名单、500MB 体积上限、draft/prerelease 过滤、资产架构匹配及校验和强绑定；
   - `Constants+Update.swift`：集中声明更新白名单域名、500MB 字节上限、64 位 SHA-256 长度、资产命名模式与架构标识词常量，业务代码零魔法字符串/数字。
2. **`SmartDesktopApp/Update/`（原生服务层，最小外部 I/O 协议仅用于单测依赖注入）**：
   - 网络与下载服务：调用 GitHub Releases API `https://api.github.com/repos/ryanhe919/mac-smart-desktop/releases/latest` 获取最新正式版；通过 `URLSessionTaskDelegate` 拦截并复核全部 HTTP 重定向目标仍处于 HTTPS 域名白名单内；流式下载 `.zip` 至应用受控临时目录，在接收过程中实时监控字节数，一旦超过 500MB 立即取消传输；
   - `MacOSBundleUpdateInstaller`：编排流式 `CryptoKit.SHA256` 校验、`/usr/bin/ditto -xk` 解压、提取 `.app` 三重身份校验、目标安装路径可写性检测、位置参数隔离的 `/bin/sh` 原子备份替换与 `open -n` 重启，以及非 `.app`/不可写场景优雅降级打开 GitHub Release 网页；
   - 更新协调服务（`@MainActor`）：持有唯一 `AppUpdateStatus` 状态机并暴露给 `StatusBarController` 与 `SettingsViewModel`；应用启动后延迟触发一次低打扰静默检查（失败仅记录脱敏 `os.Logger` 诊断日志，绝不弹窗干扰用户），用户从菜单栏或设置页主动触发时展示清晰进度、更新说明摘要与一键安装/重试操作。

---

### 3.4 双重安全边界硬契约

#### 边界 1：`GitHubReleaseParser`（网络入站单一信任边界）

所有来自 GitHub API 与 `SHA256SUMS.txt` 的非可信外部数据仅在此处执行一次性强校验，通过后转为不可变强类型 `AppReleaseInfo`：

| 安全规则 | 强制校验契约 | 拒绝行为 |
| :--- | :--- | :--- |
| **HTTPS 与域名白名单** | `html_url`、目标 `.zip` `browser_download_url`、`SHA256SUMS.txt` 下载 URL（及后续全部 HTTP 30x 重定向目标）必须满足 `scheme == "https"` 且小写 `host` 严格属于 `{"github.com", "objects.githubusercontent.com", "release-assets.githubusercontent.com"}` | 立即拒绝并抛出明确领域错误，禁止发起下载或外跳 |
| **单包体积上限** | 目标 `.zip` 资产 `size` 必须满足 `0 < size ≤ 524_288_000`（500 MB）；下载流实时累计写入字节，超限即中止任务并删临时文件 | 拒绝超限资产，防止畸形元数据或磁盘耗尽 DoS |
| **稳定性过滤** | 严格拒绝 `draft == true` 或 `prerelease == true` 的 Release；`tag_name` 必须可解析为无 prerelease 标识的标准 SemVer 2.0.0（`X.Y.Z` 或 `vX.Y.Z`） | 视为无可用稳定更新，不触发下载 |
| **资产命名与架构择优** | 仅匹配严格符合 `SmartDesktop-<version>-macos-<arch>.zip` 命名契约的资产：优先级 `universal` > 当前运行架构（`arm64` / `x86_64`）；忽略 `.dmg` 与其余任意附件 | 未命中合法 `.zip` 资产时拒绝自动安装 |
| **SHA-256 强制绑定** | 优先解析该 `.zip` 资产原生 `digest` 字段（`sha256:<64位小写hex>`），否则解析同次 Release 的 `SHA256SUMS.txt` 匹配精确文件名对应的 64 位小写十六进制摘要（`^[a-f0-9]{64}$`） | 两者皆缺或格式非法时**严禁绕过校验安装**，直接拒绝自动安装（允许用户手动跳转已白名单校验的 Release 页面） |

#### 边界 2：`MacOSBundleUpdateInstaller`（本地解包、身份校验与原子替换安全边界）

```mermaid
flowchart TD
    S1["1. 检查运行环境与目标可写性\n(标准 .app Bundle / 非只读卷 / 父目录可写)"]
    S1 -->|不满足| Fallback["优雅降级：清理临时文件\nNSWorkspace.open(已白名单校验的 htmlURL)"]
    S1 -->|满足| S2["2. CryptoKit.SHA256 流式校验\n下载的 .zip 严格匹配期望 64 位 hex"]
    S2 -->|不匹配| Abort["清理受控临时目录并报错中止"]
    S2 -->|通过| S3["3. /usr/bin/ditto -xk 解压至受控临时目录\n定位 SmartDesktop.app 并做 realpath 前缀校验"]
    S3 -->|越界或缺失| Abort
    S3 -->|通过| S4["4. 提取后 Bundle 三重核验\nCFBundleIdentifier == com.smartdesktop.app\nCFBundleShortVersionString == 目标版本\nContents/MacOS/<executable> 常规可执行文件存在"]
    S4 -->|不通过| Abort
    S4 -->|通过| S5["5. 启动独立 /bin/sh 静态脚本（位置参数 $1..$5）\n原 App 有序 terminate"]
    S5 --> S6["6. 事务替换：等待原 PID 退出 -> 原子 mv 旧版至备份\n-> 移入新版（失败自动 mv 备份回滚）\n-> /usr/bin/open -n 拉起新版 -> 清理备份与临时目录"]
```

1. **流式 `CryptoKit.SHA256` 强制校验**：以固定分块（如 `1 MB` 缓冲区）逐段馈入 `CryptoKit.SHA256`，杜绝大文件一次性读入内存导致 OOM；摘要不符立即删除临时目录并报错。
2. **受控临时目录与 `/usr/bin/ditto -xk` 解压**：在 `FileManager.default.temporaryDirectory` 下创建独占 UUID 暂存目录，通过 `Process` 参数数组直接调用 `/usr/bin/ditto -xk <zipPath> <extractDir>`（零 Shell 拼接）；定位解压出的 `SmartDesktop.app` 后经 `resolvingSymlinksInPath()` 校验其真实路径严格位于 `<extractDir>` 内，彻底阻断路径穿越攻击。
3. **提取应用包三重身份与可执行性核验**：
   - 解析 `SmartDesktop.app/Contents/Info.plist`，强制断言 `CFBundleIdentifier == "com.smartdesktop.app"`；
   - 强制断言 `CFBundleShortVersionString` 解析后的 `SemanticVersion` 与本次目标更新版本完全一致（防错包或降级包替换）；
   - 读取 `CFBundleExecutable`（且校验其为安全单段文件名，禁 `/` 与 `..`），断言 `Contents/MacOS/<executable>` 为真实存在的常规可执行文件（`isRegularFile == true` 且具执行权限）。
4. **运行环境可写性门禁与优雅降级**：
   - 若当前非标准 `.app` 运行（例如 `swift run` 本地开发调试态）、位于只读磁盘卷（例如直接从挂载的 `.dmg` 中启动或处于 macOS App Translocation 只读隔离路径），或对目标 `.app` 及其父目录无写权限，**严禁强行覆盖或发起危险提权**，而是直接清理临时文件并调用 `NSWorkspace.shared.open` 打开经白名单校验的 `release.htmlURL`，给出清晰原生提示引导用户手动替换。
5. **位置参数防注入的独立 `/bin/sh` 原子替换与带备份回滚重启**：
   - 独立替换进程以 `executableURL = /bin/sh`、参数 `["-c", staticScript, "_", parentPID, targetAppPath, stagedAppPath, backupAppPath, stagingRootDir]` 启动；
   - `staticScript` 为编译期静态常量字符串，**绝不将任何路径或版本号插值拼接到脚本源码中**，全部动态参数严格通过 `"$1"`..`"$5"` 双引号位置参数引用，彻底免疫含空格、引号或元字符的路径注入；
   - 替换阶段遵循「等原进程安全退出 → 同卷 `mv` 原 `.app` 至备份路径 → 将验证通过的新 `.app` 移入目标路径（优先同卷暂存实现原子重命名，失败则立即执行 `mv` 将备份完整回滚至原路径）→ `/usr/bin/open -n` 启动应用 → 清理备份与临时目录」的事务语义，确保任意中断都不致应用损坏消失。

---

## 4. 端到端 7 步数据流核查与反腐化核对

### 4.1 端到端 7 步数据流闭环审查

| 步骤 | 链路 A：CD 自动化发布与图标打包 | 链路 B：原生应用内自动更新闭环 | 零断链 / 契约与边界保障 |
| :--- | :--- | :--- | :--- |
| **1. 触发** | 维护者推送语义化 Tag `vX.Y.Z` 或在 GitHub Actions 手动触发 `workflow_dispatch`（图标更新时人工按需执行 `scripts/generate-app-icon.sh`） | 应用启动后延迟静默检查，或用户点击菜单栏「检查更新…」/ 设置页「检查更新」 | 发布零误触；更新零启动阻塞、零 Web Bridge 依赖 |
| **2. 采集 / 输入** | `release.yml` 检出代码、读取仓内确定性 `AppIcon.icns`、`Info.plist` 与 Canvas/Swift 源码 | `GitHubReleaseClient` 请求 `https://api.github.com/repos/ryanhe919/mac-smart-desktop/releases/latest` 及按需拉取 `SHA256SUMS.txt` | CD 不在发版时调外部生图 API；更新器请求头携带规范 `User-Agent` 与 `Accept` |
| **3. 契约校验** | `build-release.sh` 校验双架构切片（`arm64`+`x86_64`）、`CFBundleIdentifier`、版本号与资产命名契约 `SmartDesktop-<ver>-macos-universal.{zip,dmg}` + `SHA256SUMS.txt` | `GitHubReleaseParser` 单边界校验：HTTPS + 3 域名白名单、单包 `≤ 500MB`、过滤 `draft`/`prerelease`、SemVer 2.0.0 比较、资产择优与 `digest`/`SHA256SUMS.txt` 强制校验和 | 命名契约与 `CFBundleIdentifier` 双端 100% 对齐；`shared/` 维持 15 RPC / 7 事件零变更 |
| **4. 核心处理 / 存储** | `lipo` 合成 Universal 二进制、内嵌 `canvas/` 与 `AppIcon.icns`、ad-hoc 签名、`ditto` 打 `.zip`、`hdiutil` 打 `.dmg`、`shasum -a 256` 产出 `SHA256SUMS.txt` | `AppUpdateCoordinator` 比较当前 `Bundle.main` SemVer 与远端 SemVer，仅在 `remote > current` 且用户确认安装（或点击更新）时流式下载 `.zip` 至受控临时目录，经 `CryptoKit.SHA256` 强校验 | 下载阶段实时监控 500MB 上限；不匹配校验和直接清理并中止 |
| **5. 桥接 / 安装同步** | GitHub Actions 原子发布 `.zip`、`.dmg`、`SHA256SUMS.txt` 至 `ryanhe919/mac-smart-desktop` GitHub Releases（严禁执行 `tests/stress/`） | `MacOSBundleUpdateInstaller` 调用 `/usr/bin/ditto -xk` 解压、验证 `com.smartdesktop.app` + 版本号 + 可执行文件，随后通过位置参数拉起独立 `/bin/sh` 执行带备份回滚原子替换与 `open -n` 重启 | 非 `.app`/只读卷/无写权限自动优雅降级为打开经白名单校验的 Release 网页 |
| **6. 界面呈现** | GitHub Release 页面公开展示版本说明、Universal `.dmg`/`.zip` 下载入口与 `SHA256SUMS.txt` | 原生 `StatusBarController` 与 `GeneralSettingsView` 实时呈现检查中、已是最新、发现新版本（版本号与摘要）、下载进度条、校验与安装状态或可恢复错误提示 | 全程复用原生 SwiftUI 设置卡与 Liquid Glass 按钮原语，无 WebView 介入 |
| **7. 用户反馈 / 回写** | 用户首次安装拖拽 `.dmg`，老版本客户端于下次检查自动感知新 Release | 重启后新版本 `SmartDesktop.app` 读取更新后的 `CFBundleShortVersionString`，再次检查回到 `.upToDate` 状态，临时目录与旧备份自动清理完毕 | 失败自动回滚恢复原版本，用户可随时点击「前往 GitHub 发布页」手动兜底 |

### 4.2 单一信任边界清单（零内部重复校验）

更新链路仅在以下 **2 处外部边界**执行一次性合法性校验，内部状态机与原生 UI 直接消费不可变强类型模型，严禁重复解析 URL、重复正则校验版本号或二次计算 SHA-256：
1. **入站网络元数据边界（`GitHubReleaseParser` + `GitHubReleaseClient` 重定向钩子）**：一次性完成 HTTPS 与 3 域名白名单校验、500MB 体积上限、草稿/预发布过滤、SemVer 2.0.0 解析、架构资产匹配及 64 位小写十六进制 SHA-256 提取；
2. **本地安装产物边界（`MacOSBundleUpdateInstaller`）**：一次性完成流式 `CryptoKit.SHA256` 比对、`/usr/bin/ditto -xk` 解压与 `realpath` 防穿越校验、`CFBundleIdentifier == com.smartdesktop.app` / 版本号 / 常规可执行文件三重校验及目标安装路径可写性检查。

### 4.3 反腐化核查结论
- **零断链**：CD 产出的 `SmartDesktop-<version>-macos-universal.zip`、`SHA256SUMS.txt`、`AppIcon.icns`、`CFBundleShortVersionString` 与原生更新器的解析、校验、替换及重启流程环环相扣，无断层假设。
- **零死字段**：`SemanticVersion`、`UpdateArchitecture`、`AppReleaseInfo`（`tagName` / `version` / `title` / `releaseNotes` / `htmlURL` / `assetName` / `downloadURL` / `assetSizeBytes` / `checksumURL` / `expectedSHA256` / `publishedAt`）与 `AppUpdateStatus` 全部字段均被真实消费，无占位死字段。
- **零单位错配**：文件体积统一整型字节数（上限 `524_288_000` 字节 = `500 * 1024 * 1024`）、时间戳统一 `Int64` Unix 毫秒（`TimestampMs`）、下载进度统一 `Double` 归一化区间 `0.0...1.0`、SHA-256 摘要统一 64 位小写十六进制字符串、版本号统一无 `v` 前缀的 SemVer 2.0.0。

---

## 5. 后果、风险缓解与上下游角色衔接

### 正向收益
- **全自动化可复现发布**：单条 `git tag vX.Y.Z && git push origin vX.Y.Z` 即可产出签名齐备的 Universal `.app`、`.zip`、`.dmg` 与 `SHA256SUMS.txt`，显著降低人工打包出错率。
- **品牌识别度统一**：基于 Google Nano Banana 3 生成并打包的多分辨率 `AppIcon.icns` 使 SmartDesktop 在访达、启动台、设置窗口与系统授权弹窗中具备一致的 Apple Liquid Glass 原生质感。
- **零依赖高安全更新**：不引入任何第三方框架或闭源二进制即可获得加密校验、身份核验、原子回滚与优雅降级兼备的生产级自动更新闭环。

### 成本与风险缓解
- **GitHub REST API 匿名速率限制（60 次/小时/IP）**：
  - *缓解*：启动检查采用冷却窗口与延迟触发（非高频轮询），并在 `HTTP 403/429` 限流时静默降级（启动态）或返回友好限流提示与 GitHub Release 页面直达链接（手动态）。
- **开源无 Developer ID 证书引发的首次 Gatekeeper 提示**：
  - *缓解*：`build-release.sh` 默认执行 ad-hoc 深度签名并保留证书签名环境变量扩展位；原生自动更新经 `ditto -xk` 解压后若未来升级正式签名可无缝平滑过渡，当前在 Release Notes 中清晰说明无签名开源版本首次打开步骤。
- **从只读 `.dmg` 卷或 App Translocation 路径启动尝试更新**：
  - *缓解*：`MacOSBundleUpdateInstaller` 在下载安装前即检测目标 `.app` 及其父目录可写性与非只读属性，不满足时零破坏优雅降级打开经白名单校验的 GitHub Release 页面。
- **原子替换中途失败或磁盘空间不足**：
  - *缓解*：独立 `/bin/sh` 替换事务在移动现役 `.app` 至同卷备份后再置入新版，任一环节失败立即将备份回滚原位并重新拉起旧版；所有路径参数通过位置参数 `$1`..`$5` 传入，彻底消除 Shell 注入风险。
- **CI 发布受外部生图 API 波动影响**：
  - *缓解*：Nano Banana 3 图标生成工具链仅作为按需离线脚本运行，生成的 `AppIcon.icns` 提交入仓，`release.yml` 与 `build-release.sh` 零外部生图网络依赖。

### 上下游角色衔接点
- **`smartdesktop-infra-dev`**：
  - 新增 `scripts/generate-app-icon.sh`、`scripts/lib/generate_app_icon.py` 与 `scripts/lib/icon_constants.py`（基于 `gemini-nano-banana-3` 生成母版并经 `sips` + `iconutil` 输出 `macos/Sources/SmartDesktopApp/Resources/AppIcon.icns`）；
  - 新增 `scripts/tag-release.sh`（SemVer 校验、同步 `Info.plist` 版本号并安全打发布 Tag）；
  - 升级 `scripts/build-release.sh`：支持 Universal（`arm64` + `x86_64` via `lipo`）构建、内嵌 `AppIcon.icns` 与版本号注入、ad-hoc 签名、产出 `SmartDesktop-<version>-macos-<arch>.zip`（`ditto`）、`.dmg`（`hdiutil`）与 `SHA256SUMS.txt`；
  - 新增 `.github/workflows/release.yml`：支持 `v*.*.*` Tag 与 `workflow_dispatch`（`tag` / `prerelease` / `regenerate_icon`）触发，经 `verify-release-gate` 与 `build-and-publish-macos` 自动校验并发布至 `ryanhe919/mac-smart-desktop` GitHub Releases，**严禁引用或触发任何压测脚本/目录**；
  - 同步调整 `macos/Package.swift`（确保 `Resources/AppIcon.icns` 排除/管理无 SwiftPM 警告）。
- **`smartdesktop-native-dev`**：
  - `SmartDesktopCore/Update/`（零 AppKit/SwiftUI/WebKit）：实现 `SemanticVersion`、`AppUpdateModels`、`GitHubReleaseParser`（含 HTTPS + 3 域名白名单、`≤ 500MB`、`draft`/`prerelease` 过滤、架构择优、`digest` 与 `SHA256SUMS.txt` 解析）与 `Constants+Update.swift`；
  - `SmartDesktopApp/Update/`：实现 GitHub Releases 网络下载服务（含重定向域名白名单复核与流式下载 500MB 实时守卫）、`MacOSBundleUpdateInstaller`（流式 `CryptoKit.SHA256`、`ditto -xk`、三重 Bundle 校验、位置参数 `/bin/sh` 带回滚原子替换与 `open -n` 重启、不可写优雅降级）与 `@MainActor` 更新状态协调服务；
  - `SmartDesktopApp` 宿主集成：更新 `macos/Sources/SmartDesktopApp/Resources/Info.plist` 声明 `CFBundleIconFile = AppIcon`；在 `AppDelegate` 完成注入与启动延迟静默检查；在 `StatusBarController` 与 `GeneralSettingsView` / `SettingsViewModel` 接入检查更新、下载进度与安装重启交互。
- **`smartdesktop-canvas-dev`**：
  - **无需改动**：`shared/` 跨端协议（15 RPC / 7 事件）保持 100% 零变更。
- **`smartdesktop-qa`**：
  - 在 `macos/Tests/SmartDesktopCoreTests/` 补齐 `SemanticVersion` 与 `GitHubReleaseParser` 全边界单测（HTTPS/非白名单域名拦截、超 500MB 拦截、`draft`/`prerelease` 过滤、`universal` vs 当前架构择优、`digest` 优先与 `SHA256SUMS.txt` 回退、无校验和强制拒绝）；
  - 在 `macos/Tests/SmartDesktopAppUITests/`（或对应原生测试目标）补齐 `MacOSBundleUpdateInstaller` 安全测试（`CryptoKit.SHA256` 篡改拦截、错误 `CFBundleIdentifier` / 错误版本号 / 缺失可执行文件拦截、非 `.app` 或不可写目录优雅降级、含空格/元字符路径位置参数安全隔离）；
  - 运行 `./scripts/check-standards.sh` 与 `./scripts/test-fast.sh` 全绿验收，并专项核查 `.github/workflows/release.yml` 严守压测手动隔离红线且 `shared/` 契约零回归。
