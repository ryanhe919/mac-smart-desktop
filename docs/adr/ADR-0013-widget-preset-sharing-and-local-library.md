# ADR-0013：跨设备小组件方案导出/导入（`.sdpreset`）与统一本地方案库架构

- **状态**：已采纳（Accepted）
- **日期**：2027-01-01
- **决策角色**：`smartdesktop-architect`（系统架构师）
- **关联文档**：[01-product-design.md](../01-product-design.md) · [02-architecture.md](../02-architecture.md) · [03-code-structure-and-standards.md](../03-code-structure-and-standards.md) · [06-liquid-glass-design-spec.md](../06-liquid-glass-design-spec.md) · [ADR-0005](./ADR-0005-visual-verified-ai-wallpaper-generation.md) · [ADR-0007](./ADR-0007-rust-plugin-extension-system-and-ai-compiler.md) · [ADR-0009](./ADR-0009-rust-plugin-sdk-bidirectional-rpc-and-contract-first-ai.md) · [ADR-0010](./ADR-0010-embedded-rust-toolchain-and-dual-track-distribution.md) · [ADR-0011](./ADR-0011-widget-appearance-system-and-blurred-backdrop-architecture.md) · [preset-bundle.schema.json](../../shared/preset-schema/preset-bundle.schema.json)

---

## 1. 背景与核心产品需求

在 SmartDesktop 落地双模式小组件（Schema + Sandbox）、多风格外观与预模糊氛围背景图（[ADR-0011](./ADR-0011-widget-appearance-system-and-blurred-backdrop-architecture.md)）、以及通用 Rust 插件 SDK v2 与便携双模工具链（[ADR-0009](./ADR-0009-rust-plugin-sdk-bidirectional-rpc-and-contract-first-ai.md)、[ADR-0010](./ADR-0010-embedded-rust-toolchain-and-dual-track-distribution.md)）后，用户经常会在一台 Mac 上精心打磨出一整套桌面方案（工作台布局、AI 沙箱卡片、朦胧氛围底图、绑定 Rust 遥测插件及适配壁纸），或在多台 Mac / 团队成员之间复用与切换不同场景的工作台方案（如「深度开发」「写作专注」「投屏极简」）。但当前系统缺乏可移植的方案打包、零信任导入与本地多方案切换能力：

1. **跨设备迁移与分享断层**：桌面组件存于 SQLite `widgets` 表、模糊底图存于 `WidgetAssets/`（含 `.raw-<sha16>.png`）、Rust 插件源码存于 `Plugins/<pluginId>/`、默认外观存于 `user_preferences`，用户无法一键导出为单文件并在另一台 Mac 上双击还原。
2. **默认隐私与安全防线缺口**：桌面状态紧邻本机隐私数据（Keychain API Key、AI 模型配置、`workspaceRoots`、`projects`、`activity_events`、`user_memories`、便签私有内容）与可执行代码（沙箱 HTML、Rust 源码/Mach-O 二进制），若直接拷贝数据库或打包编译产物，将引发凭据泄露、架构不兼容（arm64/x86_64）与供应链恶意代码执行风险。
3. **缺少轻量级本地方案库与可逆切换体验**：用户希望像切换桌面主题包一样在本地保存多套方案并随时切换，且切换或导入外部方案时既不能粗暴销毁现有组件，又必须提供一键撤销保护。

---

## 2. 备选格式对比与 YAGNI 权衡

| 维度 | 方案 A：单文件纯 JSON（图片/壁纸/源码全量 Base64 内联） | 方案 B：新增 SQLite `presets` 表 + 引入第三方 ZIP 依赖 + Web 端全套管理 RPC | 方案 C（采纳）：标准 ZIP 单文件 `.sdpreset` + 纯 Swift `zlib` 零依赖引擎 + 统一文件式本地方案库 |
| :--- | :--- | :--- | :--- |
| **体积与解析性能** | 图片与壁纸经 Base64 膨胀约 33%，8 MB 壁纸单 JSON 解析瞬间峰值内存高且阻塞主线程 | SQLite 存 BLOB 导致 `state.db` 膨胀、WAL 体积剧增，且导出时仍需二次转包 | **零膨胀、按需读取**：二进制图片/壁纸原样存储；扫描本地方案库仅在内存解压读取轻量 `preset.json`（单文件 < 2 ms） |
| **依赖与安全可控性** | 缺少条目级边界，难以在解析前拦截超大单文件 | 引入第三方 SwiftPM ZIP 库扩大供应链与审计面 | **纯 Swift + 系统 Darwin `zlib` + `Foundation`（零第三方依赖）**：内存级完全掌控 ZIP Central Directory、CRC-32、流式解压字节上限、symlink 与路径穿越拦截 |
| **存储与分享统一性（YAGNI）** | 本地存储与外部分享格式割裂 | 需新增 SQLite Migration v5 + 5~6 个新 Bridge RPC + 前后端双写 UI | **零 SQLite 迁移、一份格式通吃**：本地方案库直接存于 `~/Library/Application Support/SmartDesktop/Presets/<id>.sdpreset`；「分享/导出」直接复制该文件，「导入外部方案并入库」直接校验后落盘复用 |
| **跨端协议增量** | 需额外处理 Web 大文件传输 | 新增 6+ 个 RPC 与多套事件推送 | **最小增量（仅 +1 RPC / +2 错误码 / 0 新事件）**：导出表、导入审校预览表与本地方案库全部采用原生 SwiftUI；Web 仅增右键单卡入口 `preset.exportWidgets` |

> **YAGNI 原则落地**：不建设云同步账号系统、不做 SQLite v5 迁移、不引入第三方 ZIP 依赖、不为原生设置可独立闭环的方案库增设多余 Web Bridge RPC；统一 `.sdpreset` 格式同时服务于跨设备分享与本地方案快照管理。

---

## 3. 架构决策

### 3.1 `.sdpreset` 标准 ZIP 归档规范、macOS UTI 与纯 Swift 安全上限

#### 1. `.sdpreset` 内部目录结构（闭合白名单路径）

```text
<name>.sdpreset (Standard ZIP: Store / Deflate, UTF-8 Entry Names)
├── preset.json                               # 唯一事实源，严格遵循 shared/preset-schema/preset-bundle.schema.json (v1)
├── assets/                                   # 可选：引用的 WidgetAssets 自定义背景图（排除 builtin 与 plugin_signal）
│   ├── <sha16>_b<blur>.webp                  # 预烘焙模糊背景图（正则 ^[a-z0-9_-]{8,64}\.(png|jpg|jpeg|webp)$）
│   └── .raw-<sha16>.png                      # 可选：同前缀低清未模糊原图缓存，便于接收端无损重调模糊滑块
├── plugins/                                  # 可选：绑定 Rust 插件的纯文本源码与清单（绝无编译产物与运行态数据）
│   └── <pluginId>/
│       ├── manifest.json                     # RustPluginManifest 静态元数据
│       ├── src/main.rs                       # 纯文本 Rust 源码（cargo 模式可含 Cargo.toml / Cargo.lock / src/**/*.rs）
│       └── ...                               # 严禁 bin/、target/、data/kv.json、logs/、snapshots/、*.wasm、Mach-O
└── wallpaper/                                # 可选：仅当 metadata.includesWallpaper == true 时存在
    └── desktop.<png|jpg|jpeg|webp>           # 受限 <= 8 MB 的桌面壁纸原图
```

#### 2. macOS UTI 注册与 Finder 双击导入

在 `macos/Sources/SmartDesktopApp/Resources/Info.plist` 注册导出类型与文档关联：
- **`UTExportedTypeDeclarations`**：
  - `UTTypeIdentifier`：`com.smartdesktop.preset`
  - `UTTypeConformsTo`：`["public.zip-archive", "public.data"]`
  - `UTTypeDescription`：`SmartDesktop 桌面方案`
  - `UTTypeTagSpecification`：`public.filename-extension = ["sdpreset"]`、`public.mime-type = ["application/vnd.smartdesktop.preset+zip"]`
- **`CFBundleDocumentTypes`**：
  - `CFBundleTypeRole`：`Editor`、`LSHandlerRank`：`Owner`、`LSItemContentTypes`：`["com.smartdesktop.preset"]`
- **拉起链路**：`AppDelegate.application(_:open:)` 接收 Finder 双击或拖入 Dock/应用图标的 `.sdpreset` 文件 URL，校验扩展名后直接路由至原生 `PresetCoordinator.openImportPreview(from:)` 打开零信任安检与导入预览弹窗。

#### 3. 纯 Swift 安全 ZIP 引擎（`PresetZipArchive`，位于 `SmartDesktopCore`）

仅依赖 `Foundation` 与系统 Darwin `zlib`（`inflateInit2_` / `deflateInit2_` / `crc32`），零第三方依赖、零 `AppKit`/`WebKit` 依赖，在**全内存读取与校验阶段即完成全部安全拦截，未通过安检前绝不向磁盘写入任何文件**：

| 安全维度 | 硬性上限 / 拦截规则 | 违约错误码 |
| :--- | :--- | :--- |
| 归档压缩总大小 | `<= 32 MB`（`33_554_432` bytes） | `PRESET_INVALID_ARCHIVE` |
| 归档累计解压总大小 | `<= 64 MB`（`67_108_864` bytes，流式解压实时计数，超限立即中止防解压炸弹） | `PRESET_INVALID_ARCHIVE` |
| 归档条目总数 | `<= 128`（含 `preset.json`、资产、插件文件与壁纸） | `PRESET_INVALID_ARCHIVE` |
| 单文件解压上限 | `<= 16 MB`（`16_777_216` bytes）；其中 `preset.json <= 4 MB`，壁纸 `1 KB .. 8 MB` | `PRESET_INVALID_ARCHIVE` |
| 路径穿越与非法字符 | 拒绝绝对路径（`/` 开头）、`..` 路径段、反斜杠 `\`、NUL `\0`、控制字符、重复条目名 | `PRESET_INVALID_ARCHIVE` |
| 符号链接与加密条目 | 拒绝 POSIX symlink 属性（`(externalAttrs >> 16) & 0o170000 == 0o120000`）与加密标志位 | `PRESET_INVALID_ARCHIVE` |
| 完整性与路径白名单 | 逐条目校验 CRC-32；拒绝任何不在 `preset.json` / `assets/` / `plugins/<id>/` / `wallpaper/` 白名单内的文件；扫描 `plugins/` 拒绝 Mach-O（`FEEDFACE`/`FEEDFACF`/`CAFEBABE`/`CEFAEDFE`/`CFFAEDFE`）及 WASM（`\0asm`）魔数 | `PRESET_INVALID_ARCHIVE` |

---

### 3.2 默认隐私边界矩阵

| 分类 | 字段 / 数据项 | 导出策略与脱敏处理 |
| :--- | :--- | :--- |
| **默认包含（安全可移植）** | 活跃小组件配置（`PresetWidgetEntry`：`presetWidgetKey`、`title`、`renderMode`、`source`、`status`、`locked`、`sizeHint`、`grid`、`priorityScore`、`userPrompt`、`pluginId?`、`capabilities`、`appearance?`、`spec` 或原始 `sandboxHtml`） | `state` 默认置空 `{}`；不导出本机 `id`、`version`、`createdAt`/`updatedAt`/`lastInteractedAt`、沙箱 `auditedAt`/`contentHash` |
| **默认包含（安全可移植）** | 桌面网格基线（`layout.grid: GridConfig`）与默认组件外观（`layout.defaultWidgetAppearance`） | 不含显示器像素分辨率与 `preferredDisplayId` |
| **默认包含（安全可移植）** | 被导出组件或 `defaultWidgetAppearance` 引用的自定义 `WidgetAssets` 背景图（`user_file` / `ai_generated`） | 打包预烘焙文件 `<assetRef>` 及同前缀低清未模糊原图 `.raw-<sha16>.png`（如存在）；不打包内置 `builtin` 与动态 `plugin_signal` |
| **默认包含（纯文本源码）** | 被导出组件 `pluginId` 绑定的 Rust 插件 | 仅打包 `manifest.json` + 白名单源码（`src/**/*.rs`、`Cargo.toml`、`Cargo.lock`）+ 经 `PrivacyRedactor` 脱敏的 `sanitizedConfig` + `samplePayloads` + `sourceSha256`；**绝不打包** `bin/`、`target/`、`data/kv.json`、`logs/`、`snapshots/`、授权态与启用态 |
| **显式可选（默认关闭）** | 组件私有持久化数据（`widget.state`，如 `quick_note` 文本或沙箱 `storage`） | 导出弹窗默认**不勾选**；用户显式勾选时，先通过 `PrivacyRedactor` 扫描 `state` 中是否含主目录路径、密钥令牌或隐私黑名单域名并在界面高亮提示风险，同时写入 `metadata.includesWidgetState = true` 透明披露 |
| **显式可选（默认关闭）** | 当前桌面壁纸图片 | 导出弹窗默认**不勾选**；用户显式勾选时校验体积 `<= 8 MB` 与 PNG/JPEG/WebP 魔数打包至 `wallpaper/desktop.<ext>` 并写入 `metadata.includesWallpaper = true`；导入时经 `DesktopWallpaperManager` 落盘应用并保留 `lastPreviousWallpaperPath` 支持一键恢复 |
| **绝对禁止（永不导出）** | Keychain API Key、AI 模型配置（`UserPreferences.ai`）、`workspaceRoots`、`projects`、`activity_events`、`context_snapshots`、`user_memories`、采集器开关与系统权限、显示器 ID（`preferredDisplayId`）、全局热键（HUD/隐身）、`autoApproveAIPlugins`、任何可执行二进制 | 物理隔离：导出器仅接收显式白名单数据投影，代码路径完全不读取 Keychain、AI 配置及上述数据库表 |

---

### 3.3 零信任 5 步安全导入管线（单一信任边界）

外部 `.sdpreset`（无论来自 Finder 双击、菜单栏导入还是设置页导入）与本地方案应用共享同一条单一信任边界校验管线，**绝不信任导出端声明的任何审计时间戳、哈希或授权状态**：

```mermaid
flowchart LR
    S1["Step 1: ZIP 结构安检\nPresetZipArchive (纯内存)\n上限 32M/64M/128/16M/8M\n路径/symlink/CRC32/二进制拦截"]
    S2["Step 2: 契约与哈希核对\nPresetBundleValidator\nSchema v1 + 互斥 + SafeAction\nassets/plugins/wallpaper SHA-256"]
    S3["Step 3: 零信任代码重审\nSandboxCodeAuditor 重算 hash\nRustCodeAuditor 词法全审\n违规项标红阻断(可跳过)"]
    S4["Step 4: 预览决策与冲突解决\nSwiftUI 导入预览弹窗\n勾选组件 / 替换或合并模式\n插件同哈希复用/保留/快照覆盖"]
    S5["Step 5: 内存快照与原子落盘\n拍取 PresetUndoSnapshot\n资产/插件/SQLite/壁纸落盘\n推送 state.snapshot + 支持撤销"]

    S1 --> S2 --> S3 --> S4 --> S5
```

1. **Step 1 — 归档与路径结构安检**：`PresetZipArchive.read(from:)` 在内存中一次性完成体积/条目/解压炸弹/路径白名单/symlink/CRC-32/插件目录二进制魔数检查；失败立即返回 `SmartDesktopError.presetInvalidArchive`（映射 `PRESET_INVALID_ARCHIVE`）。
2. **Step 2 — 契约解码与内容完整性核对**：`PresetBundleValidator` 解码 `preset.json`（`schemaVersion == 1`），校验：
   - `PresetWidgetEntry` 的 `spec` 与 `sandboxHtml` 严格互斥，禁止任何非法 `SafeAction`（`run_shell`/`javascript:`/`file:`）与低于 `0.20` 的 `scrimOpacityFloor`；
   - `assets[]` 每一项的 `archivePath`（及可选 `rawArchivePath`）在归档中存在、字节长度与 `sha256` 严格一致且通过图像魔数校验；
   - `plugins[]` 每一项的 `archiveDir/manifest.json` 与全部 `sourceFiles` 存在，按 `RustPluginCompiler.computeSourceHash` 同算法重算得到的 SHA-256 与 `sourceSha256` 完全一致；
   - `wallpaper` 非空时校验 `wallpaper/desktop.<ext>` 字节长度（`1 KB..8 MB`）、`sha256` 与 `WallpaperImageValidator` 魔数。
   - 任意核对失败均返回 `PRESET_INVALID_ARCHIVE`。
3. **Step 3 — 零信任本地静态安全重审**：
   - **沙箱微组件**：强制在接收端对每个 `PresetSandboxWidgetEntry` 调用 `SandboxCodeAuditor.audit(html:capabilities:auditedAtMs:)`，仅当审计 0 违规时本地重算 `contentHash` 与 `auditedAt` 生成强类型 `SandboxMetadata`；违规组件标记 `auditStatus = .blocked(violations)`，**不可勾选导入**，但允许用户跳过违规项继续导入合法组件；若整包全部组件均被审计拦截导致零合法可导入项，则返回 `PRESET_AUDIT_FAILED`。
   - **Rust 插件**：遍历每个 `PresetPluginEntry` 的全部 `.rs` 源码，强制在接收端调用 `RustCodeAuditor.audit(source:permissions:)`；任一文件违规即标记该插件 `blocked(violations)`，拒绝落盘，且受其绑定的组件在预览中显式标注插件未通过审计并默认禁用勾选（或允许用户跳过）。
4. **Step 4 — 用户预览、冲突决策与导入模式选择**：
   - **部分勾选**：展示每个组件标题、渲染模式、外观预设、隐私标记（`state` 是否非空）与安检徽章，支持按组件勾选导入；
   - **两种导入模式**：
     - **`replace_archive_existing`（替换当前桌面 · 整套方案默认）**：将当前全部活跃桌面组件安全收纳至历史抽屉（`status = .archived`，**绝不删除**），将选中的导入组件按目标机 `GridConfig` 做比例适配后经 `LayoutSolver` 排布上架，并按需更新 `defaultWidgetAppearance`；
     - **`merge_keep_existing`（合并保留现有 · 单卡/子集默认）**：保留当前全部活跃组件与所有 `locked == true` 锚点不动，为导入组件签发全新本地 `WidgetInstance.id`，经 `LayoutSolver` 寻找空位落位（放不下时平滑溢入历史抽屉）；
   - **Rust 插件冲突与强制门禁**：
     - 本地无同名 `pluginId` → 写入源码与 `manifest.json`，强制 `approvalState = .pending`、`enabled = false`（**明确忽略本地 `autoApproveAIPlugins` 开关**）；若本机工具链就绪则按需后台重编译为本机架构产物（`native` 或 `wasm`），若无工具链则保留源码 + `samplePayloads` 供组件安全预览；
     - 本地已有同名 `pluginId` 且 `sourceSha256` 相同 → **自动复用本地插件**（保留既有二进制与授权状态，避免重复编译与打扰）；
     - 本地已有同名 `pluginId` 且 `sourceSha256` 不同 → 在预览界面由用户显式二选一：**保留本地（`keep_local`）** 或 **覆盖本地（`overwrite_with_snapshot`）**；选择覆盖时必须先调用 `RustPluginCompiler.createSnapshotIfExisting` 备份当前版本以支持零编译回滚，覆盖后同样强制 `approvalState = .pending`、`enabled = false`；
   - **同步入库与壁纸选项**：导入外部 `.sdpreset` 时提供勾选「同时保存到本地方案库」；若包内含壁纸，提供独立勾选「同时应用方案壁纸」。
5. **Step 5 — 内存撤销快照与原子落盘**：
   - 执行任何状态写入前，在内存拍取 `PresetUndoSnapshot`（保存导入前的完整活跃与归档 `WidgetInstance[]`、旧 `UserPreferences.defaultWidgetAppearance`、导入前桌面壁纸路径 `previousWallpaperPath`、以及本次覆写插件对应的快照 ID 映射）；
   - 按顺序完成：① 受控资产落盘至 `WidgetAssets/`（同时还原 `<assetRef>` 与 `.raw-<sha16>.png`）；② 写入选定 Rust 插件源码并触发按需重编译；③ 原子提交 SQLite `widgets` 与 `user_preferences.defaultWidgetAppearance`；④ 若勾选壁纸则经 `DesktopWallpaperManager.applyGeneratedWallpaper` 落盘应用并触发 `AppearanceMonitor` 推送 `theme.updated`；⑤ 若勾选入库则将已校验归档原子复制到 `Presets/<presetId>.sdpreset`；⑥ 推送一次权威 `state.snapshot` 至 Web 画布；
   - 用户随时可在「方案管理」页或导入完成提示条点击 **「撤销本次导入」**：原子恢复旧组件集合、旧 `defaultWidgetAppearance`、调用 `DesktopWallpaperManager` 还原旧壁纸，并推送恢复后的 `state.snapshot`。

---

### 3.4 统一本地方案库架构（零 SQLite 迁移）

- **统一存储路径**：`~/Library/Application Support/SmartDesktop/Presets/<presetId>.sdpreset`（受控扁平目录，文件名严格匹配 `^[a-zA-Z0-9][a-zA-Z0-9_-]{0,63}\.sdpreset$`，并做 `resolvingSymlinksInPath()` 目录前缀防穿越校验）。
- **零 SQLite 迁移设计**：本地方案库不建新表，每个 `.sdpreset` 文件自身即完整快照单元；`LocalPresetLibraryStore` 枚举 `Presets/*.sdpreset`，仅从 ZIP 内存读取 `preset.json` 构建 `LocalPresetSummary` 列表（含 `presetId`、`name`、`description`、`widgetCount`、`pluginCount`、`hasWallpaper`、`includesWidgetState`、`fileSizeBytes`、`updatedAt`、`fileURL`），按 `updatedAt` 降序排序。
- **原生设置「方案管理」分页（`SettingsTab.presets`，7 → 8 分页）全量能力**：
  1. **保存当前桌面**：弹出轻量命名/隐私勾选面板，直接调用 `PresetExporter` 将当前桌面导出并落盘为 `Presets/<presetId>.sdpreset`；
  2. **切换应用**：点击本地方案卡片「应用」，复用同一零信任导入预览与 `PresetUndoSnapshot` 管线（支持 `replace_archive_existing` / `merge_keep_existing`）；
  3. **重命名**：在内存更新目标 `.sdpreset` 的 `preset.json`（`metadata.name` 与 `metadata.updatedAt`）并原子重写归档；
  4. **分享 / 导出 `.sdpreset`**：通过 `NSSavePanel` 将目标 `.sdpreset` 零重编直接复制导出（或实时导出当前桌面）；
  5. **导入外部 `.sdpreset`**：拉起 `NSOpenPanel`（限定 `UTType("com.smartdesktop.preset")`）进入零信任导入预览，支持勾选「同步保存到本地方案库」；
  6. **删除本地方案**：确认后安全移除 `Presets/<presetId>.sdpreset`（绝不影响当前桌面组件）；
  7. **撤销最近导入**：若内存中存在 `PresetUndoSnapshot`，在顶栏与横幅显式展示「撤销最近导入」按钮一键无损回退。

---

### 3.5 跨端共享契约增量（Contract-First · 最小变更面）

| 契约文件 | 变更摘要 | 兼容说明 |
| :--- | :--- | :--- |
| **`shared/preset-schema/preset-bundle.schema.json`**（新增） | Draft 2020-12，`$id: https://smartdesktop.local/schemas/preset-schema/preset-bundle.schema.json`，唯一定义 `PresetBundle` 及全部子 `$defs`（`PresetScope`、`PresetMetadata`、`PresetLayout`、`PresetWidgetEntry` / `PresetSchemaWidgetEntry` / `PresetSandboxWidgetEntry`、`PresetPluginEntry`、`PresetAssetEntry`、`PresetWallpaperEntry`），100% 复用 `bridge-envelope`/`events`/`widget-spec`/`capabilities`/`theme-tokens` 现有 `$defs`，`PresetWidgetEntry` 字段名与 `WidgetInstance` 零映射差异 | 全新正交契约，零重复定义 |
| **`shared/fixtures/preset-bundle.fixture.json`**（新增） | 确定性权威夹具，同时覆盖 Schema 卡片（`tinted_frost` / `aurora_mesh`）、Sandbox 卡片（`frosted_photo` + `WidgetAssets` 引用 + `gpu-thermal` Rust 插件绑定）、`plugins` 源码条目、`assets` 条目（含 `.raw-<sha16>.png`）与 `wallpaper` 元数据 | 100% 通过 `preset-bundle.schema.json` 校验 |
| **`shared/protocol/bridge-envelope.schema.json`**（更新） | `BridgeErrorCode` 枚举 **19 → 21**，新增 `PRESET_INVALID_ARCHIVE`、`PRESET_AUDIT_FAILED` | 向后兼容 |
| **`shared/protocol/methods.schema.json`**（更新） | RPC 方法 **27 → 28**，新增 `preset.exportWidgets`（`PresetExportWidgetsParams: { widgetIds?: string[] (1..64, uniqueItems) }`、`PresetExportWidgetsResult: { opened: true }`、`PresetExportWidgetsRequest`） | 向后兼容；全入口中仅画布小组件右键「导出此小组件…」需要经 Bridge 通知 Native |
| **`shared/protocol/events.schema.json`**（零变动） | 保持 9 事件主题与 17 工具枚举不变；导入/撤销完成后复用既有 `state.snapshot` 与 `theme.updated` 推送权威状态 | 零协议面膨胀 |

---

### 3.6 SwiftPM 模块单向依赖红线核查

```mermaid
flowchart LR
    subgraph Core["SmartDesktopCore（纯领域 · 零 AppKit/SwiftUI/WebKit）"]
        Models["PresetModels (PresetBundle / Entry / Mode / UndoSnapshot)\nBridgeErrorCode (+2) / PresetExportWidgetsParams & Result"]
        Zip["PresetZipArchive (Foundation + Darwin zlib · 零第三方依赖)"]
        Val["PresetBundleValidator (Schema/路径/SHA-256 单一信任边界)"]
        Lib["LocalPresetLibraryStore (Presets/<id>.sdpreset CRUD)"]
    end

    subgraph LLM["SmartDesktopLLM（仅依赖 Core）"]
        Auditors["复用现有 SandboxCodeAuditor / RustCodeAuditor / PrivacyRedactor"]
    end

    subgraph Collectors["SmartDesktopCollectors（仅依赖 Core）"]
        Plugins["复用现有 RustPluginHost / RustPluginCompiler (+createSnapshotIfExisting)"]
    end

    subgraph App["SmartDesktopApp（薄 UI 壳 · 装配编排）"]
        Coord["PresetCoordinator (编排导出/5步零信任导入/内存撤销/资产与壁纸衔接)"]
        UI["SettingsTab.presets「方案管理」+ ExportSheet + ImportPreviewSheet\nStatusBarController (+导出/导入) + AppDelegate (openURL) + BridgeRouter (+preset.exportWidgets)"]
    end

    subgraph Canvas["canvas/src（Web 画布）"]
        Menu["WidgetContextMenu (+「导出此小组件…」) -> bridge.call('preset.exportWidgets')"]
    end

    LLM --> Core
    Collectors --> Core
    App --> Core
    App --> LLM
    App --> Collectors
    UI <--> Menu
```

> **依赖红线结论**：`SmartDesktopCore` 严守零 `AppKit`/`SwiftUI`/`WebKit` 依赖；纯 Swift ZIP 引擎与结构校验下沉至 `SmartDesktopCore` 便于零 GUI 单元测试与攻防测试；审计器（`SmartDesktopLLM`）、插件编译宿主（`SmartDesktopCollectors`）及资产/壁纸/SwiftUI 面板（`SmartDesktopApp`）由 `SmartDesktopApp` 的 `PresetCoordinator` 单向编排，零循环依赖。

---

## 4. 完整 7 步端到端数据流核对

### 链路 A：画布右键「导出此小组件…」 / 菜单栏「导出桌面方案…」→ `.sdpreset`

| 步骤 | 环节 | 关键模型 / 契约 / 边界不变量 |
| :--- | :--- | :--- |
| **1. 触发** | 画布右键点击「导出此小组件…」发起 `preset.exportWidgets({ widgetIds: [id] })`；或菜单栏 / 设置「方案管理」直接触发全桌导出 | `PresetExportWidgetsParams`（信任边界 1：`BridgeRouter` 一次性解码校验 `widgetIds` 长度 `1..64`） |
| **2. 隐私投影与扫描** | `PresetCoordinator` 仅从活跃组件、`GridConfig`、`defaultWidgetAppearance`、引用 `WidgetAssets` 与绑定插件纯文本源码构建候选集合；若用户勾选 `includesWidgetState`，先经 `PrivacyRedactor` 扫描敏感文本并在导出面板高亮提示风险 | 物理阻断 Keychain / AI 配置 / `projects` / `user_memories` / 二进制进入导出投影 |
| **3. `shared/preset-schema` 契约** | 按 `preset-bundle.schema.json` 组装 `PresetBundle`（`schemaVersion: 1`，字段名 100% 对齐 `WidgetInstance`，沙箱仅写 `sandboxHtml`、插件仅写 `sourceFiles` + `sourceSha256`） | 零中间字段映射、统一 `TimestampMs` 与 0-based `GridRect` |
| **4. 归档打包与校验** | `PresetZipArchive.write(entries:)` 写入 `preset.json`、`assets/`（含 `.raw-<sha16>.png`）、`plugins/<id>/{manifest.json,src/...}` 与可选 `wallpaper/desktop.<ext>`，校验压缩总大小 `<= 32 MB`、壁纸 `<= 8 MB`、条目 `<= 128` | 纯 Swift + `zlib` 确定性生成标准 ZIP |
| **5. 持久化输出** | 用户选择「导出文件」经 `NSSavePanel` 原子落盘为 `*.sdpreset`；选择「保存为本地方案」原子落盘至 `Presets/<presetId>.sdpreset` | 同一 `.sdpreset` 格式通吃分享与本地方案库 |
| **6. 响应与 UI 反馈** | `preset.exportWidgets` 返回 `{ opened: true }`；原生面板展示导出成功提示并可选在 Finder 中定位，或即时刷新「方案管理」列表 | 零多余 Web 事件 |
| **7. 闭环一致性** | 导出的 `.sdpreset` 立即满足导入管线 Step 1–3 全量安检要求，支持跨机双击无损往返 | 零断链、零死字段、零单位错配 |

### 链路 B：Finder 双击 / 菜单栏 / 本地方案库导入 `.sdpreset` + 安全撤销

| 步骤 | 环节 | 关键模型 / 契约 / 边界不变量 |
| :--- | :--- | :--- |
| **1. 触发** | Finder 双击 `.sdpreset`（`AppDelegate.application(_:open:)`）、菜单栏「导入方案…」、或设置「方案管理」点击「应用/导入」 | 统一收口 `PresetCoordinator.openImportPreview(from:)` |
| **2. 零信任内存解压与安检** | **信任边界：`PresetZipArchive` + `PresetBundleValidator`** 拦截超大/解压炸弹/路径穿越/symlink/二进制伪装，校验 `preset.json` 与全部文件 `sha256` | 违约直接拦截并回报 `PRESET_INVALID_ARCHIVE`，零磁盘污染 |
| **3. 本地代码重审** | 对全部沙箱组件重跑 `SandboxCodeAuditor`（重算 `contentHash`/`auditedAt`）；对全部 Rust 插件重跑 `RustCodeAuditor`；标记违规项 `blocked` | 绝不信任外部审计标记；全违规回报 `PRESET_AUDIT_FAILED` |
| **4. 预览与冲突决策** | 原生 SwiftUI 导入预览页展示元数据、隐私标记、组件逐项勾选、`replace_archive_existing`/`merge_keep_existing` 模式、同名异源码插件「保留本地 / 快照覆盖」、壁纸与入库开关 | 外部插件强制 `approvalState = .pending`、`enabled = false`（忽略 `autoApproveAIPlugins`） |
| **5. 内存撤销快照与落盘** | 先拍取 `PresetUndoSnapshot`（旧组件 + 旧 `defaultWidgetAppearance` + 旧壁纸路径）；落盘资产（含 `.raw-<sha16>.png`）、插件源码（覆盖前自动建 snapshot 并按需本地重编译）、SQLite 组件（经 `LayoutSolver` 排布与溢出归档）与可选壁纸（`DesktopWallpaperManager`） | 替换模式原活跃组件全量归档至历史抽屉，永不误删 |
| **6. Bridge 同步与画布渲染** | Native 推送既有 `state.snapshot`（及应用壁纸时由 `AppearanceMonitor` 推送 `theme.updated`）；Web 画布无刷新渲染新组件、模糊背景图（经 `smartdesktop://assets/`）与待批准 Rust 插件审批卡片 | 零新事件契约；沙箱保持 `STRICT_CSP` 一字不改 |
| **7. 一键安全撤销闭环** | 用户点击「撤销最近导入」从 `PresetUndoSnapshot` 原子回滚 SQLite 组件集合、`defaultWidgetAppearance` 与系统桌面壁纸，并推送恢复后的 `state.snapshot` | 全链路可逆、状态完全一致 |

---

## 5. 风险与缓解措施

| 风险 | 缓解措施 |
| :--- | :--- |
| 恶意构造 `.sdpreset` 实施 ZIP 炸弹、路径穿越或 symlink 逃逸 | `PresetZipArchive` 纯内存流式解压计数（压缩 `<= 32 MB`、解压 `<= 64 MB`、条目 `<= 128`、单文件 `<= 16 MB`、壁纸 `<= 8 MB`），严格拦截 `/`、`..`、`\`、NUL、symlink 与非白名单路径，未过安检零磁盘落盘 |
| 攻击者在 `.sdpreset` 中伪造沙箱 `auditedAt`/`contentHash` 或夹带恶意 HTML/JS | `PresetSandboxWidgetEntry` 契约根本禁止携带 `auditedAt`/`contentHash`（`unevaluatedProperties: false`），接收端强制重跑 `SandboxCodeAuditor` 并重算哈希，违规组件强制禁用不可导入 |
| 攻击者在 `.sdpreset` 夹带恶意 Mach-O/WASM 二进制或利用 `autoApproveAIPlugins` 静默提权运行 Rust 插件 | 归档路径正则 + 魔数扫描物理封杀 `plugins/` 内任何二进制文件；接收端重算 `sourceSha256` + `RustCodeAuditor` 词法审计 + 本地重编译；外部导入插件强制 `approvalState = "pending"`、`enabled = false`，硬性忽略 `autoApproveAIPlugins` |
| 用户误将含敏感路径/密钥的便签 `state` 分享给他人 | `includesWidgetState` 默认关闭且 `state` 置空 `{}`；显式勾选时经 `PrivacyRedactor` 实时扫描敏感模式并在导出界面高亮告警提示 |
| 跨不同分辨率/网格尺寸的 Mac 导入导致组件越界或覆盖锁定锚点 | 导出携带源 `layout.grid` 基线；导入时将 `GridRect` 钳制/按比例映射至目标机 `GridConfig`，交由 `LayoutSolver` 严守 `locked == true` 锚点并平滑归档溢出组件 |
| 导入覆盖桌面或壁纸后用户后悔 | `replace_archive_existing` 将原活跃组件收纳至历史抽屉而非删除；导入前自动拍取内存 `PresetUndoSnapshot`（旧组件 + 旧 `defaultWidgetAppearance` + 旧壁纸），且 `DesktopWallpaperManager` 同步保留 `lastPreviousWallpaperPath`，支持一键完整回退 |

---

## 6. 上下游角色精确对接清单

| 角色 | 精确交付职责 | 涉及目录（严守红线） |
| :--- | :--- | :--- |
| **`smartdesktop-native-dev`** | ① `SmartDesktopCore`：新增 `PresetModels`、`PresetZipArchive`（纯 Swift + Darwin `zlib`）、`PresetBundleValidator`、`LocalPresetLibraryStore`；同步 `BridgeErrorCode`（+2：`presetInvalidArchive`、`presetAuditFailed`）与 `PresetExportWidgetsParams`/`Result`（28 RPC）；<br>② `SmartDesktopApp`：在 `Info.plist` 注册 UTI `com.smartdesktop.preset` 与文档类型，`AppDelegate` 接入 `application(_:open:)`；实现 `PresetCoordinator` 编排导出、5 步零信任导入（复用 `SandboxCodeAuditor` / `RustCodeAuditor` / `PrivacyRedactor` / `WidgetAssetStore` / `DesktopWallpaperManager` / `RustPluginHost` / `RustPluginCompiler` / `LayoutSolver`）与内存 `PresetUndoSnapshot` 撤销；`BridgeRouter` 注册 `preset.exportWidgets`；`StatusBarController` 新增导出/导入菜单项；`SettingsView` 左侧新增第 8 分页 **「方案管理」**（`SettingsTab.presets`）及导出/导入预览 SwiftUI 弹窗 | `macos/Sources/` |
| **`smartdesktop-canvas-dev`** | ① `canvas/src/bridge/`：在 `constants.ts`、`types.ts`、`validators.ts`、`nativeBridge.ts` 与 `mockBridge.ts` 同步新增第 28 个 RPC `preset.exportWidgets` 及 2 个新错误码 `PRESET_INVALID_ARCHIVE`、`PRESET_AUDIT_FAILED`；<br>② `canvas/src/features/context-menu/WidgetContextMenu.tsx`：新增「导出此小组件…」菜单项，点击调用 `bridge.call("preset.exportWidgets", { widgetIds: [widget.id] })` 唤起原生导出弹窗（遵循 Apple Liquid Glass 菜单视觉规范） | `canvas/src/` |
| **`smartdesktop-qa`** | ① `tests/contract/`：将 `shared/preset-schema/preset-bundle.schema.json`（第 7 个共享 Schema）与 `shared/fixtures/preset-bundle.fixture.json` 纳入全量校验；同步 `EXPECTED_RPC_METHODS`（27 → 28，含 `preset.exportWidgets`）与 `EXPECTED_BRIDGE_ERROR_CODES`（19 → 21，含 `PRESET_INVALID_ARCHIVE`、`PRESET_AUDIT_FAILED`）；新增正负例校验（`spec`/`sandboxHtml` 互斥、伪造 `auditedAt`/`contentHash` 拦截、插件路径穿越与二进制后缀拦截、壁纸超 8 MB 拦截、错误码与 RPC 参数边界）；<br>② `macos/Tests/`：编写 `PresetZipArchive` 攻防单测（ZIP 炸弹、路径穿越、symlink、CRC 损坏、Mach-O 夹带）、零信任 5 步管线单测（沙箱重审跳过违规项、Rust 插件强制 `pending`/`enabled=false` 忽略 `autoApproveAIPlugins`、同名同哈希复用、异源码快照覆盖、无工具链保留源码预览）、`replace_archive_existing`/`merge_keep_existing` 与 `PresetUndoSnapshot` 撤销测试、`LocalPresetLibraryStore` CRUD 测试；<br>③ `canvas/tests/` & `tests/e2e/`：补齐右键「导出此小组件…」RPC 触发测试与全量门禁验证（`./scripts/check-standards.sh`、`./scripts/test-fast.sh`、`./scripts/test-e2e-visual.sh`） | `macos/Tests/`、`canvas/tests/`、`tests/` |
