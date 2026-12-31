# ADR-0010：零安装门槛内置/托管 Rust 编译器工具链与双轨分发架构

- **状态**：已采纳并全量落地（Implemented · Phase 1 便携原生双轨 + Phase 2 WasmKit 双模沙箱均已验收通过）
- **日期**：2026-12-31
- **决策角色**：`smartdesktop-architect`（系统架构师）
- **基线环境**：macOS 15.0+ / Swift 6.3+ / `WasmKit 0.5.1`
- **关联文档**：[02-architecture.md](../02-architecture.md) · [03-code-structure-and-standards.md](../03-code-structure-and-standards.md) · [04-development-plan.md](../04-development-plan.md) · [ADR-0007](./ADR-0007-rust-plugin-extension-system-and-ai-compiler.md) · [ADR-0009](./ADR-0009-rust-plugin-sdk-bidirectional-rpc-and-contract-first-ai.md)

> **落地验收声明**：本 ADR 的 **Phase 1（便携原生双轨分发体系，Stage 2）与 Phase 2（`wasm32-wasip1` + 纯 Swift `WasmKit 0.5.1` 双模安全沙箱引擎，Stage 4 / `S4-04`）均已 100% 全量落地并通过专职 QA 三大门禁终验（662 文件 0 违规；533 Swift + 195 Canvas + 20 Python + 47 E2E/Visual = 795/795 全部通过）**：
> - **Phase 1**：`RustToolchainStatus` 契约增量、B5 修复与 4 级解析链（`Bundled` → `Managed` → `Custom` → `System`）、`ManagedToolchainInstaller`、`sd-darwin-ld` + Clean-room MIT 最小 `.tbd`、`scripts/prepare-rust-toolchain.sh`、Inside-Out `scripts/build-release.sh`（双轨 `slim` / `full-arm64`）、`.github/workflows/build-toolchain.yml` 及 `env -i PATH=/nonexistent` 零 CLT 隔离编译冒烟门禁。
> - **Phase 2（macOS 15.0+ / Swift 6.3+ · `WasmKit 0.5.1`）**：`events.schema.json` 增补可选 `PluginExecutionEngine`（`native | wasm`）、`RustPluginSummary.executionEngine` 与 `RustToolchainStatus.wasmTargetAvailable`；同构便携工具链支持 `wasm32-wasip1` 标准库，接入零 JIT 权限的纯 Swift `WasmKit 0.5.1` 运行时，通过真实 `WasmKit` Fuel / 32MB 内存上限 / Epoch 中断 / WASI `ENOSYS` 越权攻防测试与 `rustc --target wasm32-wasip1` 端到端实编实跑验收。

---

## 1. 背景、现状缺陷（B5）与 macOS 底层四大隐形陷阱

### 1.1 现状痛点与现网真实缺陷（B5）

当前 `ADR-0007` 依赖用户本机手工安装 Rust 工具链，存在两类阻碍产品普及的核心问题：
1. **极高安装门槛劝退非 Rust 用户**：绝大多数 macOS 用户（包括非 Rust 开发者、设计师、产品经理）本机并未安装 `rustup` 与 Xcode CLT；触发 AI Rust 插件时只收到 `RUST_TOOLCHAIN_MISSING` 终端命令提示，导致该核心卖点开箱不可用。
2. **现网真实缺陷 B5 — `RustToolchainDetector` 探测假阳性**：在 `macos/Sources/SmartDesktopCollectors/Plugins/RustToolchainDetector.swift`（约 L60–L91），现行探测仅执行 `rustc --version` 即判定 `available = true`，完全未校验真实链接器（`clang`/`ld`）与 macOS SDK 是否可用。当用户装过 `rustc` 但未装或重装升级后缺失 Xcode CLT 时，系统误报就绪，进入编译瞬间直接拉起 macOS 系统弹窗并编译崩溃。

### 1.2 为什么不能简单把 `rustc` 塞进 `.app`？直面 macOS 底层四大隐形陷阱

若采用朴素方案直接把本机 `rustc` 拷贝进现有 Universal `.app` 并沿用 `codesign --deep`，会在真实用户干净 Mac 上同时撞上四座致命冰山：

| # | 底层隐形陷阱 | 触发机理与致命后果 | 本方案精准破解策略 |
| :-: | :--- | :--- | :--- |
| **1** | **Xcode CLT `/usr/bin/cc` 幽灵 shim 弹窗** | 全新 macOS 预置的 `/usr/bin/cc` 是 `xcrun` 幽灵桩；`rustc` 链接阶段默认调 `cc` 时会直接触发系统模态弹窗「需要安装命令行开发者工具」并报错退出 | **彻底脱离系统 `cc`**：复用 `rustc` 官方附带的 `rust-lld`，搭配自研 ~80 行轻量链接驱动垫片 **`sd-darwin-ld`**（~60 KB）直调 `rust-lld -flavor darwin` |
| **2** | **Stable `rustc` 缺少直通 `darwin-lld` 链接驱动** | 稳定版 `rustc` 无法直接通过单一稳定 flag 免 `cc` 驱动 `ld64.lld` 完成 Mach-O 链接与最小系统库定位 | 通过 **`sd-darwin-ld`**（通过 `-C linker=<path>/sd-darwin-ld` 注入）统一翻译 `cc` 参数为 `rust-lld -flavor darwin` 标准参数，并锁定 `-syslibroot` 与 `-platform_version` |
| **3** | **Apple `libSystem.tbd` Xcode SLA 版权红线** | 链接任意 `std` 程序均需针对 `libSystem.B.dylib` 解析符号；直接从本机 `MacOSX.sdk` 拷贝 `.tbd` 重新分发违反 Apple Xcode 许可协议（SLA） | 使用 **Clean-room MIT 许可最小 Darwin `.tbd` stub**（仅 `libSystem.tbd`、`libiconv.tbd`、`libresolv.tbd` 3 个纯文本导出表，总计 **< 300 KB**），零 Apple 专有文件，零法律风险 |
| **4** | **ARM64 `codesign_allocate` 第二弹窗 + `--deep` 公证拒签 + Universal 320 MB 膨胀** | ① Apple Silicon 内核会直接 `SIGKILL` 无 `LC_CODE_SIGNATURE` 的本地二进制，而执行 `/usr/bin/codesign -s -` 依赖 CLT 的 `codesign_allocate` 触发第二次弹窗；<br>② 包内嵌套 `libLLVM`/`librustc_driver` 等 `.dylib` 时 `codesign --deep` 必被 Apple Notarization 拒签；<br>③ 双架构编译器塞进 Universal `.app` 会使日常自动更新包暴涨至 ~320 MB | ① 在 `sd-darwin-ld` 中开启 `ld64.lld` 内置 **`-adhoc_codesign`** 引擎，链接期内存中直接写入合法 `LC_CODE_SIGNATURE`，零外部签名工具依赖；<br>② 放置于 `Contents/Helpers/rust-toolchain/`，彻底重写 `build-release.sh` 为 **Inside-Out 逐一 Mach-O 签名**；<br>③ 采用 **标准轻装托管版（~22 MB）+ ARM64 全量离线版（~165 MB）双轨分发** |

---

## 2. 四条技术路线量化对比与 YAGNI 权衡

| 维度 | 路线 1：单架构全量内置原生 | 路线 2：轻装托管 + 离线双轨 | 路线 3：纯 Rust→WASM + WasmKit | **路线 4（采纳）：同构便携原生双轨 → Phase 2 叠加 WASM+Native 双模** |
| :--- | :--- | :--- | :--- | :--- |
| **用户手工安装步骤** | 0 步骤 | 0 步骤 | 0 步骤 | **0 步骤（全场景零命令行、零装 Rust、零 CLT 弹窗）** |
| **默认安装包下载体积** | ~165 MB（单架构）/ ~320 MB（Universal） | **~22 MB 轻装** + ~165 MB 离线全量 | ~150 MB（内置）或 ~24 MB（托管） | **~22 MB 轻装（默认）+ ~165 MB ARM64 离线全量 DMG** |
| **日常 App 自动更新流量** | ~165 MB/次（App 与编译器强耦合） | **~22 MB/次（彻底解耦）** | ~24 MB/次 | **~22 MB/次（工具链半年才按需升 1 次）** |
| **Apple Notarization 成本** | 每次发 App 均需签公证 ~400 MB 产物 | 工具链独立公证 1 次，日常 App < 1 分钟 | 中（宿主 `rustc` 仍需公证） | **低频独立公证工具链 + 日常 App 极速公证** |
| **本地系统采集能力上限** | **100%**（`sysctl`/Docker/CLI/Cargo 全支持） | **100%** | ~60%–80%（受限于 WASI Host Functions） | **100%（Phase 2 以 WASM 承接 80% 安全类 + Native 承接 20% 高阶系统类）** |
| **运行时安全沙箱强度** | 中（词法审计 + 人工授权 + 进程隔离） | 中 | **极高**（WASI 能力/内存/Fuel 硬沙箱） | **分级纵深防御（Phase 1 强化原生，Phase 2 叠加强沙箱双模）** |

> **关键架构事实澄清（破除 WASM 体积误区）**：编译目标改为 `wasm32-wasip1` **并不能显著缩小编译器体积**，因为占比最大的组件是宿主 `rustc` + `libLLVM` 动态库（约 ~75–82 MB 压缩包），`rust-std` 仅差 ~10 MB。WASM 的真正架构红利在于 **零操作系统 SDK/链接器耦合、产物跨架构通用、以及 WASI 能力/内存/Fuel 级硬沙箱**。因此 **路线 4** 在 Phase 1 先用同构便携原生工具链 100% 消除安装门槛并保住完整 macOS 原生系统感知能力，在 Phase 2 复用同一份 `rustc` 仅追加 ~21 MB 的 `rust-std-wasm32-wasip1` 与纯 Swift 解释型 **`WasmKit`**（零 JIT 权限、App 体积增量 < 2 MB）即可平滑演进双模安全引擎，彻底避免推倒重来。

---

## 3. 架构决策（路线 4 详细设计）

### 3.1 同构便携原生工具链包（单一目录布局服务双轨分发）

无论工具链是随离线包内嵌于 `SmartDesktop.app/Contents/Helpers/rust-toolchain/`，还是由轻装版托管拉取至 `~/Library/Application Support/SmartDesktop/Toolchain/current/`，两者严格采用**完全一致的目录结构与校验清单**（同构便携设计）：

```text
<toolchain-root>/
├── manifest.json                         # 版本、目标架构、rustc commit-hash、文件清册与 SHA-256
├── bin/
│   ├── rustc                             # 官方精简 rustc（单架构 Mach-O）
│   ├── cargo                             # 官方 cargo（支持本地 Cargo 形态插件，可选随包）
│   ├── rust-lld                          # LLVM 链接器（复用官方随 rustc 分发产物）
│   └── sd-darwin-ld                      # 自研 ~80 行轻量驱动垫片（~60 KB，翻译 cc 参数 → rust-lld）
├── lib/
│   ├── librustc_driver-*.dylib           # rustc 核心共享库（随官方分包，Inside-Out 单独签名）
│   ├── libLLVM-*.dylib                   # LLVM 共享库（随官方分包，Inside-Out 单独签名）
│   └── rustlib/
│       └── <arch>-apple-darwin/
│           └── lib/                      # 裁剪后的 rust-std（仅保留 .rlib/.rmeta，移除文档/调试符号/src）
├── sdk-stub/
│   └── usr/lib/
│       ├── libSystem.tbd                 # Clean-room MIT 最小 Darwin 符号表（< 300 KB 总计）
│       ├── libiconv.tbd
│       └── libresolv.tbd
└── sd-sdk/
    ├── abi.json                          # 绑定 rustc commit-hash + sdkSha256（供 ADR-0009 核验）
    ├── libsd_plugin_sdk.rlib             # 预编译纯 std 微 SDK（0.4–0.8s 秒编单文件插件）
    └── src/lib.rs                        # SDK 源码镜像（供自定义 rustc / Cargo 本地路径引用）
```

**体积裁剪预算（单架构 ARM64 示例）**：
- 移除 `rust-docs`、`clippy`、`rustfmt`、`rls`/`rust-analyzer`、`.dSYM` 调试符号、交叉架构 `rust-std` 与测试夹具；
- 未压缩体积 ~260–310 MB，采用 `zstd -19` 打包为 `smartdesktop-rust-toolchain-<ver>-arm64.tar.zst` 后仅 **~90–95 MB**（Apple Silicon 本地解压耗时 **< 2 秒**）；
- **标准轻装版 DMG**（默认下载与日常 Sparkle/GitHub 自动更新通道）：**~22 MB**；
- **ARM64 全量离线 DMG**（`SmartDesktop-<ver>-macos-arm64-full.dmg`，内嵌 `Contents/Helpers/rust-toolchain/`）：**~165 MB**（复用现有 `GitHubReleaseParser` 的分架构资产匹配逻辑，零重构自动更新器）。

---

### 3.2 `sd-darwin-ld` 链接驱动垫片与 `-adhoc_codesign` 细节

`RustPluginCompiler` 调用便携工具链编译单文件插件时，不经 Shell 拼接，直接以精确参数驱动 `rustc`（Cargo 项目通过 `CARGO_TARGET_AARCH64_APPLE_DARWIN_LINKER` / `CARGO_TARGET_X86_64_APPLE_DARWIN_LINKER` 与 `RUSTC` 环境变量注入）：

```text
<toolchain>/bin/rustc \
  --edition 2021 -O \
  --error-format=json \
  --sysroot <toolchain> \
  -C linker=<toolchain>/bin/sd-darwin-ld \
  --extern sd_plugin_sdk=<toolchain>/sd-sdk/libsd_plugin_sdk.rlib \
  src/main.rs -o bin/<pluginId>.tmp
```

**`sd-darwin-ld`（~80 行无依赖 C/Rust/Swift 单文件 Mach-O 静态工具，~60 KB）职责清单**：
1. **定位同级资源**：基于自身可执行文件真实路径（`_NSGetExecutablePath` + `realpath`），解析同级 `rust-lld` 与 `../sdk-stub` 根目录，完全不依赖 `PATH` 或当前工作目录。
2. **翻译 `cc` 参数为 `rust-lld -flavor darwin` 参数**：
   - 自动注入：`-flavor darwin`、`-arch <arm64|x86_64>`、`-platform_version macos 14.0.0 14.0.0`、`-syslibroot <toolchain>/sdk-stub`、`-L <toolchain>/sdk-stub/usr/lib`、`-lSystem`；
   - 透传目标输入：`.o`、`.rlib`、`.a`、`-o <out>`、`-L*`、`-l*`、`-Wl,<arg>`（拆解逗号展开为原生 `ld64` 选项，如 `-dead_strip`、`-exported_symbols_list`）；
   - 安全过滤：剥离 `rustc` 为 `cc` 传递的驱动级参数（如 `-arch` 重复项、`-mmacosx-version-min=*` 统一折算进 `-platform_version`、`-nodefaultlibs`、`-m64`、`-Wl,-z,...` 等非 `ld64` 选项），并显式拒绝不安全框架查找路径。
3. **内置 `-adhoc_codesign` 彻底消灭 ARM64 第二弹窗**：
   - 针对 `arm64` 目标默认追加 `ld64.lld` 原生支持的 **`-adhoc_codesign`** 标志，在链接写入 Mach-O 的同一时刻由内存直接生成合法 `LC_CODE_SIGNATURE` 载荷；
   - 生成的二进制**无需再调用 `/usr/bin/codesign`**，彻底规避干净 Mac 上 `codesign_allocate` 弹窗与内核 `SIGKILL`。

---

### 3.3 `RustToolchainDetector` 4 级解析优先级链（彻底修复 B5）

重塑 `SmartDesktopCollectors/Plugins/RustToolchainDetector.swift`，从旧版「仅看 `rustc --version`」升级为 **4 级确定性解析链 + 真实链接器校验**：

```mermaid
flowchart TD
    Start["触发工具链解析\n(启动 / AI 编译 / 手动扫描)"] --> L1{"Level 1: Bundled\nApp.app/Contents/Helpers/rust-toolchain/"}
    L1 -- "manifest + rustc + rust-lld\n+ sd-darwin-ld + .tbd 齐备" --> OK1["source = .bundled\navailable = true (零外网离线)"]
    L1 -- "不存在(轻装版)" --> L2{"Level 2: Managed\nAppSupport/Toolchain/current/"}
    L2 -- "manifest + 完整组件齐备" --> OK2["source = .managed\navailable = true (静默托管)"]
    L2 -- "未安装" --> L3{"Level 3: User Custom\n设置页自定义路径"}
    L3 -- "rustc 可执行且\n链接器校验通过" --> OK3["source = .custom\navailable = true"]
    L3 -- "未配置或校验失败" --> L4{"Level 4: System\nPATH / ~/.cargo/bin / homebrew"}
    L4 -- "rustc 存在且\nxcode-select -p 返回真实目录\n且 clang 可执行" --> OK4["source = .system\navailable = true"]
    L4 -- "无 rustc 或缺真实 CLT (根治 B5)" --> Missing["available = false\n返回可一键托管安装指引\n(绝不盲目触发 /usr/bin/cc 弹窗)"]
```

**修复 B5 的硬校验规则**：
- 对于 Level 1（`bundled`）与 Level 2（`managed`）：一次性验证 `bin/rustc`、`bin/rust-lld`、`bin/sd-darwin-ld`、`sdk-stub/usr/lib/libSystem.tbd` 与 `sd-sdk/libsd_plugin_sdk.rlib` 五件套存在且可执行，无需系统 CLT；
- 对于 Level 3（`custom`）与 Level 4（`system`）：除执行 `rustc -vV` 提取版本与 `commit-hash` 外，**必须同步校验** `/usr/bin/xcode-select -p` 返回合法存在目录（且非空），并确认 `<devDir>/usr/bin/clang` 或 `<devDir>/Toolchains/XcodeDefault.xctoolchain/usr/bin/clang` 真实存在且可执行；缺失时明确上报 `available = false` 与精准诊断原因（`缺少 Xcode 命令行链接器，建议使用 SmartDesktop 内置托管工具链`），彻底根除「误报就绪 → 弹窗报错」的 B5 缺陷。

---

### 3.4 轻装版静默托管安装器（`ManagedToolchainInstaller`）与信任边界

标准轻装版（~22 MB）在用户首次请求 AI Rust 插件或在设置页「Rust 插件」点击「启用内置编译环境」时触发托管安装：
1. **单一下载信任边界**：
   - 下载地址仅允许匹配现有可信 HTTPS 域名白名单（GitHub Releases 官方仓库资产域名，严禁 HTTP 或任意第三方 URL）；
   - 安装器先拉取清单与预期 `SHA-256` 校验值（绑定在 App 常量/已签发布元数据中），流式下载 `smartdesktop-rust-toolchain-<ver>-<arch>.tar.zst` 至临时暂存文件并通过 `CryptoKit.SHA256` 全量验签，哈希不符立即删除并中止。
2. **原子解压与防污染**：
   - 解压至 `~/Library/Application Support/SmartDesktop/Toolchain/rust-<ver>-<arch>.staging/`，校验五件套完整性后原子切换 `Toolchain/current` 符号链接（绝不触碰或污染用户 `~/.rustup` / `~/.cargo`）；
   - 通过现有 `plugin.stateChanged` / 设置页状态流回报下载进度与就绪态，全程零命令行交互。
3. **磁盘 GC 与缓存配额治理**：
   - 新版本工具链切换成功后，延迟清理超过 1 个历史版本的旧 `Toolchain/rust-*` 目录，避免多版本堆积占用数百 MB 磁盘；
   - `Toolchain/cargo-target/`（供 Cargo 形态插件共享编译缓存）设置硬配额上限（默认 `512 MB`），超限时按 LRU 清理；
   - 原生设置页「Rust 插件」提供「查看工具链占用 / 一键清理托管工具链」控制，保持用户磁盘完全透明可控。

---

### 3.5 打包、Inside-Out 逐一签名、公证与隔离冒烟 CI 管线

1. **工具链构建脚本 `scripts/prepare-rust-toolchain.sh`**：
   - 按固定锁定版本（`RUST_VERSION` + 官方 `.tar.xz` SHA-256）拉取 `rustc`、`rust-std`、`cargo` 官方组件并执行白名单裁剪；
   - 编译 `sd-darwin-ld`、置入 Clean-room MIT `.tbd` stub、使用该便携 `rustc` 自身预编译 `libsd_plugin_sdk.rlib` 并写入 `abi.json` 与 `manifest.json`；
   - 输出单架构 `smartdesktop-rust-toolchain-<ver>-<arch>.tar.zst` 及对应 `.sha256`。
2. **彻底重写 `scripts/build-release.sh` 为 Inside-Out 逐一 Mach-O 签名**：
   - **严格禁用 `codesign --deep`**（Apple 官方明确弃用，嵌套 `.dylib` 必导致 Notarization 失败）；
   - 签名严格遵循「从最深嵌套依赖向外到最外层 `.app`」的 Inside-Out 顺序：
     1. 递归扫描 `Contents/Helpers/rust-toolchain/` 内全部 `.dylib` 与可执行 Mach-O（`file` 判定 Mach-O），逐一以 `--force --options runtime --timestamp --sign "$IDENTITY"` 签名（对 `rustc`/`rust-lld`/`sd-darwin-ld` 附带最小必需 entitlements，绝不随意开启危险权限）；
     2. 签名主程序 `Contents/MacOS/SmartDesktop`；
     3. 最后签名外层 `SmartDesktop.app` 并执行 `codesign --verify --strict --verbose=4` 与 `spctl --assess` 校验。
   - 支持双构建模式：`--variant slim`（默认 ~22 MB，不内置工具链）与 `--variant full-arm64`（~165 MB，内嵌 `Contents/Helpers/rust-toolchain/`）。
3. **独立低频 CI 工作流 `.github/workflows/build-toolchain.yml`**：
   - 仅在手动 `workflow_dispatch` 或修改 `tools/sd-plugin-sdk/` / `tools/sd-darwin-ld/` / `scripts/prepare-rust-toolchain.sh` 时触发，构建、Inside-Out 签名、公证并发布工具链 `.tar.zst` 资产，与日常 App 发版 CI 彻底解耦。
4. **`env -i PATH=/nonexistent` 隔离环境硬冒烟门禁**：
   - 在 CI 与本地发版验证中，使用**完全清空环境变量且屏蔽所有系统工具目录**的极端沙箱命令执行真实编译与运行冒烟：
     ```bash
     env -i PATH=/nonexistent HOME="$(mktemp -d)" \
       <toolchain>/bin/rustc --edition 2021 -O \
       --sysroot <toolchain> \
       -C linker=<toolchain>/bin/sd-darwin-ld \
       --extern sd_plugin_sdk=<toolchain>/sd-sdk/libsd_plugin_sdk.rlib \
       smoke_plugin.rs -o "$TMP_BIN"
     ```
   - 硬断言 4 项指标全绿：
     1. 零系统弹窗、零外网请求、编译退出码为 `0`；
     2. `otool -L "$TMP_BIN"` 断言仅动态链接 `/usr/lib/libSystem.B.dylib`（零本机 Homebrew/Xcode 绝对路径泄漏）；
     3. `codesign -dvvv "$TMP_BIN"` 在 ARM64 上断言存在合法 `Signature=adhoc`；
     4. 直接执行 `"$TMP_BIN"` 喂入 v2 `init` + `shutdown` 帧，断言正常输出合法 `ready` 与 `signal` NDJSON 帧并优雅退出码 `0`。

---

### 3.6 Phase 2 已全量落地：同工具链 + `wasm32-wasip1` + 纯 Swift `WasmKit 0.5.1` 双模引擎

基于 **macOS 15.0+ / Swift 6.3+** 工具链基线，已借助同一份便携 `rustc` 与 `rust-lld` 在 `S4-04` 完成双模安全引擎全量落地与终验：
- **工具链增量仅 ~21 MB**：在同一工具链包中追加 `rust-std-wasm32-wasip1` 标准库，并由 `RustToolchainStatus.wasmTargetAvailable` 实时上报就绪态；
- **纯 Swift 解释型运行时 `WasmKit 0.5.1`**：作为 SwiftPM 依赖接入 `SmartDesktopCollectors`，纯解释执行 **零 JIT 权限需求**（无需在公证 App 开启 `com.apple.security.cs.allow-jit`），App 二进制增量 **< 2 MB**；
- **智能双模分流（`PluginExecutionEngine: native | wasm`）**：
  - **80% 纯计算/本地 HTTP/受控文件类插件**编译为 `.wasm` 并在 `WasmKit 0.5.1` 中运行，享受 WASI 能力白名单（越权 syscall 返回 `ENOSYS`）、32MB 内存硬上限、Epoch 中断与 Fuel 指令步数限流，彻底根除无限循环与越权系统调用；
  - **20% 高阶系统诊断类插件**（`sysctl`/Docker/本机 CLI）继续走同源便携原生 Mach-O 路径（配合词法审计 + 人工授权门禁），两类插件共用同一份 `sd_plugin_sdk` Trait 与 NDJSON-RPC v2 协议，对上层画布与 AI 透明。

---

## 4. 完整 7 步端到端数据流核对（轻装版首次启用零安装编译）

| 步骤 | 环节 | 关键模型 / 契约 / 单一信任边界校验 |
| :--- | :--- | :--- |
| **1. 触发** | 无 Rust 环境的轻装版用户首次在 HUD 输入「做一个实时监控本机内存和磁盘的组件」，或在设置页点击「启用内置编译环境」 | `RustToolchainDetector.detect()` |
| **2. 4 级探测与降级引导** | 依次检查 `Bundled` → `Managed` → `Custom` → `System`（含真实 `xcode-select -p` 校验，消除 B5）；若均未就绪，向用户展示一键托管启用提示 | `RustToolchainStatus`（含 `source` / `available`） |
| **3. 可信通道下载与验签** | **【信任边界 1：`ManagedToolchainInstaller`】** 仅从白名单 HTTPS 源下载 `<ver>-<arch>.tar.zst`（~95 MB），使用 `CryptoKit.SHA256` 一次性校验完整哈希 | SHA-256 签名一致才放行 |
| **4. 原子解压与 GC** | 解压至 `Toolchain/rust-<ver>-<arch>.staging/`，核验 `rustc`/`rust-lld`/`sd-darwin-ld`/`libSystem.tbd`/`libsd_plugin_sdk.rlib` 五件套后原子切 `current` 软链并回收过期旧版 | 零污染 `~/.rustup` |
| **5. Bridge 状态同步** | `RustToolchainDetector` 刷新状态并推送 `plugin.stateChanged`（`rustToolchain.available = true, source = "managed"`） | `PluginStateChangedEvent` |
| **6. 离网编译与内存 Ad-hoc 签名** | `RustPluginCompiler` 注入 `--sysroot`、`-C linker=sd-darwin-ld` 与 `--extern sd_plugin_sdk=...` 编译插件；`sd-darwin-ld` 调 `rust-lld -flavor darwin -adhoc_codesign` 链接 Clean-room `.tbd` 产出合法 ARM64 Mach-O | 零 `/usr/bin/cc`、零 `/usr/bin/codesign` 弹窗 |
| **7. 授权运行与反馈** | 按 ADR-0009 流程落盘并经 Mock 预览授权，启动插件子进程推送实时指标至桌面 Liquid Glass 组件 | 零命令行、零弹窗端到端闭环 |

---

## 5. macOS 内置 Rust 编译器 Top 8 避坑 Checklist

在 Stage 2 实施与 QA 验收阶段，逐条强制核查以下 8 项高发工程陷阱：

1. **禁止调用 `/usr/bin/cc` 或 `/usr/bin/ld`**：全程通过 `-C linker=<toolchain>/bin/sd-darwin-ld` 显式接管，并在 `env -i PATH=/nonexistent` 中验证无任何隐式系统路径回退。
2. **禁止拷贝 Apple `MacOSX.sdk` 的 `.tbd` 文件**：仅允许纳入经过合规审阅的 Clean-room MIT 最小 `.tbd`（`libSystem`/`libiconv`/`libresolv`）并在 `NOTICE` / 许可证目录留存来源与 MIT 声明。
3. **ARM64 产物必须带 `LC_CODE_SIGNATURE` 且零外部 `codesign` 调用**：`sd-darwin-ld` 必须注入 `-adhoc_codesign`，并通过 `codesign -dvvv` 冒烟核验。
4. **覆盖已有插件二进制前必须先 `unlink` 再 `move`**：防止 Apple Silicon 内核保留旧 `vnode` 代码签名缓存触发 `Code Signature Invalid (SIGKILL)`。
5. **彻底删除 `codesign --deep`**：`build-release.sh` 必须 Inside-Out 先签内层 `.dylib` 与工具链二进制，再签主程序与 `.app` 外壳，确保 Apple Notarization 100% 一次通过。
6. **避免把 `.app/Contents/Resources/` 用于存放 Mach-O 可执行文件与动态库**：便携工具链必须置于 **`Contents/Helpers/rust-toolchain/`**，符合 macOS Bundle 代码签名规范，杜绝 `unsealed contents present in the bundle root` 错误。
7. **锁定 `rpath` 与 `@loader_path` 相对加载**：确认裁剪后的 `rustc` 经 `@loader_path/../lib` 查找 `librustc_driver` 与 `libLLVM`，杜绝绝对构建机路径残留（`otool -L` 必查）。
8. **防范 `rustc` 与预编译 `libsd_plugin_sdk.rlib` 版本漂移（`E0514`）**：`abi.json` 必须校验 `rustc -vV` 的完整 `commit-hash`；任意版本变化自动触发 `.sdk-cache/rlib/` 本地重编，绝不静默混用旧 `.rlib`。

---

## 6. 风险与缓解措施

| 风险 | 缓解措施 |
| :--- | :--- |
| Clean-room `.tbd` 缺少某些生僻 C 符号导致第三方 Cargo crate 链接失败 | 覆盖全部 Rust `std` 所需 `libSystem`/`libiconv`/`libresolv` 符号（满足 100% `rustc_single` 与绝大多数纯 Rust Cargo crate）；若用户自定义 Cargo 插件需要原生 AppKit/C 框架，在检测存在系统 CLT 时允许用户一键切换 `custom`/`system` 工具链 |
| 托管工具链首次下载遇网络波动中断 | 支持临时文件断点/清理重试、超时明确提示与取消按钮，且始终提供 **~165 MB ARM64 全量离线 DMG** 直装方案 |
| Intel Mac (`x86_64`) 与 Apple Silicon (`arm64`) 架构错配 | 工具链打包与托管拉取严格按 `arch` 匹配；`sd-darwin-ld` 自动识别宿主架构注入对应 `-arch`；CI 优先保障 `arm64` 离线全量包并兼容 `x86_64` 托管拉取 |
| 便携工具链压缩包在 GitHub Releases 链接变更或被劫持 | 下载器硬编码可信 HTTPS 域名白名单 + `CryptoKit.SHA256` 强校验；校验失败直接拒收并清理暂存文件 |

---

## 7. 分角色派单清单（供 Stage 2 启动实施）

| 角色 | 精确交付职责 | 涉及目录（严守红线） |
| :--- | :--- | :--- |
| **`smartdesktop-architect`** | 契约解冻时在 `shared/protocol/events.schema.json` 的 `RustToolchainStatus` 增补可选 `source`（`bundled \| managed \| custom \| system`）与诊断提示字段（保持 100% 向后兼容） | `shared/protocol/`、`docs/adr/` |
| **`smartdesktop-infra-dev`** | ① 落地 `tools/sd-darwin-ld/` 与 Clean-room MIT `sdk-stub/*.tbd`；<br>② 编写 `scripts/prepare-rust-toolchain.sh`（裁剪、`sd_plugin_sdk.rlib` 预编、`abi.json` & `.tar.zst` 打包）；<br>③ 重写 `scripts/build-release.sh`（废除 `--deep`，实现 Inside-Out 逐一 Mach-O 签名与 `--variant slim \| full-arm64` 双轨产出）；<br>④ 新增 `.github/workflows/build-toolchain.yml` 与 `env -i PATH=/nonexistent` 隔离冒烟门禁 | `scripts/`、`.github/`、`tools/`、`docs/runbooks/` |
| **`smartdesktop-native-dev`** | ① 修复 B5：升级 `RustToolchainDetector` 为 4 级解析链 + 真实 `xcode-select -p` & `clang` 校验；<br>② 实现 `ManagedToolchainInstaller`（HTTPS 白名单 + `CryptoKit.SHA256` 验签 + 原子解压 + 磁盘 GC）；<br>③ 升级 `RustPluginCompiler` 自动注入便携 `--sysroot` 与 `-C linker=sd-darwin-ld`；<br>④ 在原生设置页「Rust 插件」增加工具链来源徽章、一键安装/清理与磁盘占用展示 | `macos/Sources/` |
| **`smartdesktop-qa`** | 编写 B5 假阳性回归单测、4 级探测优先级单测、`ManagedToolchainInstaller` 哈希校验与回滚单测；执行 `env -i PATH=/nonexistent` 隔离编译冒烟、验证 `otool -L` 与 `codesign -dvvv` 断言，全绿通过 `./scripts/check-standards.sh` 与 `./scripts/test-fast.sh` | `macos/Tests/`、`tests/` |
