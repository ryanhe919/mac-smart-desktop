# ADR-0007：通用 Rust 插件扩展体系与 AI 自动编写编译小组件架构

- **状态**：已采纳（Accepted）
- **日期**：2026-12-30
- **决策角色**：`smartdesktop-architect`（系统架构师）
- **关联文档**：[01-product-design.md](../01-product-design.md) · [02-architecture.md](../02-architecture.md) · [03-code-structure-and-standards.md](../03-code-structure-and-standards.md) · [06-liquid-glass-design-spec.md](../06-liquid-glass-design-spec.md) · [ADR-0001](./ADR-0001-hybrid-swift-webview-architecture.md) · [ADR-0002](./ADR-0002-subscription-cli-and-local-llm-providers.md) · [ADR-0004](./ADR-0004-conversational-desktop-agent-and-tool-calling.md)

---

## 1. 背景与核心问题

在 SmartDesktop 既有架构中，内置采集层（`SmartDesktopCollectors`）仅提供 6 个强类型只读信号主题（`projects.recent`、`ports.listening`、`context.brief`、`inbox.recent`、`chrome.recent`、`system.time`），前端微组件运行在零网络、零同源权限的隔离 `iframe` 沙箱中。这一边界保障了高安全性，但也带来两类演进需求：

1. **高阶用户希望无限扩展本地数据源**：例如实时监控本机 CPU/内存/电池健康、Apple Silicon 功耗温度、Docker 容器状态、Kubernetes 上下文、特定日志文件尾部指标、本地磁盘空间或本地开发服务健康度等，且希望以极低内存与 CPU 占用的原生性能运行。
2. **自然语言即时生成「原生采集 + 液态玻璃呈现」一体化小组件**：当用户通过 Smart Prompt Bar 或对话式桌面助手提出「做一个实时监控本机内存、磁盘剩余和电池温度的桌面小组件」等超出 6 个内置信号范围的需求时，系统应能够由 AI 自动编写 Rust 采集代码、完成静态安全审计与本机编译，并自动配套 Apple Liquid Glass 沙箱展示组件，同时守住「默认先审计后人工授权、绝不静默执行未授权原生二进制」的安全底线。

---

## 2. 备选方案对比与 YAGNI 权衡

| 维度 | 方案 A：Rust 编译为 `.dylib` 并经 C-ABI FFI 注入宿主进程 | 方案 B：引入 WASM 运行时（wasmtime/wasmer）执行 WASI 插件 | 方案 C（采纳）：独立 Rust 子进程 + NDJSON over stdio + Liquid Glass 沙箱 UI |
| :--- | :--- | :--- | :--- |
| **进程崩溃与内存隔离** | 插件 panic/内存越界直接导致整个 SmartDesktop App 崩溃 | 隔离好，但引入重型运行时与 Swift 绑定维护成本 | **OS 级进程隔离**：单插件崩溃/OOM 仅触发宿主熔断与状态卡片提示，绝不影响宿主与其余组件 |
| **本地系统感知能力** | 完整本地能力 | WASI 沙箱对 macOS 原生系统指标与工具链支持受限，难以采集本机状态 | **完整原生性能与能力**：配合静态安全审计与人工授权门禁，既能采集丰富本机指标又可控可审 |
| **构建速度与离线可用性（YAGNI）** | 需维护稳定 C-ABI 头文件与跨架构符号表 | 需预装 `wasm32-wasip1` target，额外安装门槛高 | **零额外依赖秒级编译**：AI 默认走单文件 `rustc_single`（`rustc --edition 2021 -O`，离线秒编），同时兼容本地标准 `cargo` 项目 |
| **UI 一致性与开发成本** | 若用 Rust 写 UI 将破坏 Apple Liquid Glass 视觉统一 | 同左，需重复造 UI 渲染桥 | **前后端彻底解耦**：Rust 只负责轻量数据采集与 NDJSON 推送；UI 100% 复用现有 Apple Liquid Glass 沙箱与 `--sd-*` Token |

> **YAGNI 原则落地**：不造插件应用商店、不造多语言 ABI 注册中心、不为不存在的远程热更新引入签名基础设施；先聚焦「本地插件目录 + 双构建形态 + 单一信任边界子进程宿主 + AI 编译自修正 + 授权门禁」的最精简正交闭环。

---

## 3. 架构决策

### 3.1 插件目录规范与双构建形态

所有 Rust 插件统一存放在原生应用数据目录 `~/Library/Application Support/SmartDesktop/Plugins/<pluginId>/`（`<pluginId>` 严格匹配 `^[a-z][a-z0-9_-]{1,31}$`）：

```text
~/Library/Application Support/SmartDesktop/Plugins/<pluginId>/
├── manifest.json          # 插件元数据、构建形态、声明主题与权限清单（唯一真源）
├── source.sha256          # 最近一次通过审计的源码 SHA-256 哈希（启动前强校验防篡改）
├── src/
│   └── main.rs            # rustc_single 形态的零外部依赖单文件源码（或 cargo 项目入口）
├── Cargo.toml             # 仅 buildKind == "cargo" 时存在
└── bin/
    └── <pluginId>         # 编译产物可执行文件（由 RustPluginCompiler 原子落盘）
```

**`manifest.json` 核心字段**：
- `id`（`PluginId`）、`name`、`description`、`version`（SemVer）
- `buildKind`：`rustc_single`（AI 自动生成默认首选：直接调用 `rustc --edition 2021 -O src/main.rs -o bin/<pluginId>`，零 crates.io 外网依赖，离线秒级编译）或 `cargo`（本地开发者手动放入的标准 Cargo 项目：调用 `cargo build --release` 并将目标二进制复制至 `bin/<pluginId>`）
- `source`：`ai_generated` 或 `local`
- `topics`：非空唯一 `PluginSignalTopic[]`（每项必须严格以 `plugin.<pluginId>.` 开头）
- `permissions`：`PluginPermissions`（`readSystemMetrics`、`readFilesystemPaths`、`networkLocalhost`、`spawnSubprocess`）
- `intervalMs`：`500...3600000`（名义采样间隔，单位毫秒，供限流与诊断使用）

### 3.2 工具链无侵入探测（`RustToolchainDetector`）

- 运行时按固定安全路径顺序探测 `rustc` 与 `cargo`：`PATH`、`~/.cargo/bin`、`/opt/homebrew/bin`、`/usr/local/bin`（兼容 macOS `.app` 脱离终端启动时 `PATH` 缺失场景）。
- 探测仅执行只读 `--version`，将结构化结果 `RustToolchainStatus`（`available`、`rustcPath`、`rustcVersion`、`cargoPath`、`cargoVersion`、`installHint`、`checkedAt`）同步至 `StateSnapshot.rustToolchain`。
- **绝对无侵入红线**：当本机未安装 Rust 工具链时，返回结构化 `available: false` 与标准 `rustup` 安装指引（`curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh`），AI 生成请求返回明确错误码 `RUST_TOOLCHAIN_MISSING`，**绝不私自下载安装或引发宿主崩溃**。

### 3.3 NDJSON over stdio 协议与 `RustPluginHost` 单一信任边界

每个已批准且启用的插件由 `RustPluginHost` 作为独立子进程启动（不通过 Shell，直接执行 `bin/<pluginId>`），插件按约定间隔向 `stdout` 逐行输出 **NDJSON**（每行一个完整 JSON 对象，以 `\n` 结尾）：

```json
{"topic":"plugin.gpu-thermal.metrics","data":{"tempC":54.2,"powerW":8.1},"ts":1798516805000}
```

**`RustPluginHost` 是全链路唯一的插件运行时信任边界**，对每一行 `stdout` 与进程生命周期执行一次性硬校验：
1. **启动前源码哈希防篡改校验**：启动 `bin/<pluginId>` 前重新计算源码目录 SHA-256 并与 `source.sha256` 比对；若本地文件被静默修改，则拒绝启动、将 `approvalState` 重置为 `pending`、`status` 置为 `pending_approval` 并推送 `plugin.stateChanged`。
2. **行长度与 JSON 结构校验**：单行硬上限 **64 KB**（超限丢弃并记录诊断告警）；必须解析为合法 JSON 对象，含必填 `topic`（匹配 `PluginSignalTopic` 正则）、`data`（JSON Object）与 `ts`（`TimestampMs` 非负整数毫秒；若合法直接透传，零单位换算）。
3. **主题前缀与声明白名单校验**：`topic` 必须严格以 `plugin.<pluginId>.` 开头**且**位于该插件 `manifest.json` 声明的 `topics` 列表中，严禁跨插件伪造或覆盖内置 6 主题。
4. **频率限流（Token Bucket）**：按 `max(intervalMs, 500ms)` 约束最小推送间隔（允许小突发，持续高频刷屏直接丢弃限流，防止拖拽 WebView/主线程掉帧）。
5. **崩溃熔断与系统生命周期联动**：记录 `stderr` 最近 500 字符脱敏摘要写入 `lastError`；异常退出时按指数退避最多自动重启 **3 次**，连续失败达到阈值后熔断进入 `runtime_error`；监听 macOS 休眠/唤醒通知与宿主退出事件，休眠自动暂停、App 退出时按 `SIGTERM → 2s 等待 → SIGKILL` 清理全部插件子进程，绝不留存孤儿进程。

### 3.4 跨端共享契约增量设计（100% 向后兼容）

严格遵循 **Contract-First** 与 **零重复枚举 / 零断链 / 零死字段 / 统一 `TimestampMs`** 铁律，全部修改保持既有 6 个内置 `SignalTopic`、6 个 `ActionType`、既有 15 个 RPC 与 7 个事件 100% 兼容：

1. **`shared/protocol/bridge-envelope.schema.json`**：
   - `BridgeErrorCode` 增量补充 4 个错误码（共 15 个）：`RUST_TOOLCHAIN_MISSING`、`PLUGIN_COMPILE_FAILED`、`PLUGIN_AUDIT_FAILED`、`PLUGIN_NOT_FOUND`。
2. **`shared/widget-schema/capabilities.schema.json`**：
   - 保持既有 6 个 `SignalTopic` 与 6 个 `ActionType` 原封不动；
   - 新增唯一真源定义 `PluginId`（`^[a-z][a-z0-9_-]{1,31}$`）、`PluginSignalTopic`（`^plugin\.[a-z][a-z0-9_-]{1,31}\.[a-z][a-z0-9_-]{1,31}$`）与 `PluginPermissions`（`readSystemMetrics`、`readFilesystemPaths`、`networkLocalhost`、`spawnSubprocess`）；
   - 在 `WidgetCapabilities` 中新增**可选字段** `pluginSubscriptions`（`uniqueItems: true`，元素引用 `#/$defs/PluginSignalTopic`）。
3. **`shared/widget-schema/widget-spec.schema.json`**：
   - 在 `WidgetBaseProperties` 中新增**可选字段** `pluginId`（`["string", "null"]`，当为字符串时满足 `^[a-z][a-z0-9_-]{1,31}$`），将桌面组件与背后 Rust 插件绑定，供画布渲染待授权卡片、编译错误卡片与运行状态徽章。
4. **`shared/protocol/events.schema.json`**：
   - 新增枚举：`PluginBuildKind`（`rustc_single | cargo`）、`PluginSource`（`ai_generated | local`）、`PluginApprovalState`（`pending | approved | rejected`）、`PluginRuntimeStatus`（`pending_approval | running | stopped | compile_error | runtime_error`）；
   - 新增对象：`RustToolchainStatus`、`RustPluginSummary`、`PluginSignalData`（`{ topic, data, ts }`）、`PluginSignalsMap`（键满足 `PluginSignalTopic`，值引用 `PluginSignalData`）；
   - 在 `StateSnapshot` 中新增必填字段：`plugins`（`RustPluginSummary[]`）、`pluginSignals`（`PluginSignalsMap`）、`rustToolchain`（`RustToolchainStatus`）；
   - 新增 2 个事件（总计 **9 个事件**）：
     - `plugin.signalUpdated`（`payload: PluginSignalData`）
     - `plugin.stateChanged`（`payload: { plugins, rustToolchain }`）
   - 在 `AssistantToolName` 中新增第 **14** 个正交原子工具：`design_rust_plugin_widget`。
5. **`shared/protocol/methods.schema.json`**：
   - 增量新增 5 个正交 RPC（总计 **20 个 RPC**），所有跨文件类型均使用 `$ref` 单一真源：
     - `plugin.list`（`{}`）→ `{ plugins, rustToolchain }`
     - `plugin.approve`（`{ pluginId }`）→ `{ plugin, snapshot }`
     - `plugin.setEnabled`（`{ pluginId, enabled }`）→ `{ plugin, snapshot }`
     - `plugin.remove`（`{ pluginId }`）→ `{ snapshot }`
     - `plugin.scanLocal`（`{}`）→ `{ plugins, rustToolchain, snapshot }`

### 3.5 AI 自动编写编译管线（`RustPluginGenerationService`）与双审计自修正

Smart Prompt Bar（意图识别命中需要自定义原生采集指标）与对话式桌面 Agent（调用第 14 号工具 `design_rust_plugin_widget`）**共享同一专职生成服务 `RustPluginGenerationService`**（严禁双份逻辑），执行以下确定性闭环：

```text
[1] RustToolchainDetector 探测 rustc 可用性
      ├─ 不可用 → 立即返回 BridgeErrorCode.RUST_TOOLCHAIN_MISSING + installHint
      └─ 可用   ↓
[2] LLMGateway (.rustPluginCodeGen) 生成结构化方案：
      · pluginId / name / description / topics / permissions / intervalMs
      · 零依赖 Rust 源码 (src/main.rs, std-only, NDJSON over stdout)
      · Apple Liquid Glass 沙箱前端 HTML/CSS/JS（订阅 plugin.<id>.<metric>）
      ↓
[3] 双重静态安全审计（最多 2 轮带违规反馈自修正）：
      · RustCodeAuditor（SmartDesktopLLM/Security）：拦截 unsafe 块、原始 FFI、
        敏感目录读取（~/.ssh、~/.aws、Keychain、浏览器凭据库）、非回环外网连接、
        危险进程调用（rm/curl/sh/zsh/osascript 写操作）、文件写入/删除 API 等；
        校验代码实际使用的能力不超过声明的 permissions。
      · SandboxCodeAuditor（复用既有）：校验前端 HTML 零外联、零非法 API、符合 Liquid Glass Token。
      └─ 2 轮仍不通过 → 返回 BridgeErrorCode.PLUGIN_AUDIT_FAILED
      ↓
[4] RustPluginCompiler 落盘源码并编译（rustc --edition 2021 -O，最多 2 轮带 stderr 自修正）：
      · 校验编译超时（默认 30s），清理临时产物；
      · 编译失败时截断脱敏 stderr 反馈给模型修正 Rust 代码 → 重新过 RustCodeAuditor → 重编。
      └─ 2 轮仍失败 → 记录状态或返回 BridgeErrorCode.PLUGIN_COMPILE_FAILED
      ↓
[5] 写入 manifest.json + source.sha256 + bin/<pluginId> 并创建绑定 pluginId 的 SandboxWidgetInstance：
      · 默认进入 approvalState = "pending", enabled = false, status = "pending_approval"（绝不自动运行）
      · 若用户已在原生设置开启「自动批准并运行 AI 编译的 Rust 插件」（默认 false）：
        自动置为 approved + enabled = true，交由 RustPluginHost 立即拉起子进程
      · 通过 LayoutSolver 避锁落位桌面，推送 state.snapshot 与 plugin.stateChanged
```

### 3.6 安全授权门禁与桌面交互

- **默认严格门禁（`autoApproveAIPlugins = false`）**：AI 编译完成的新组件落位桌面后，只要关联插件处于 `pending_approval` 状态，画布 `WidgetCard`（或 `SandboxWidgetHost` 外层状态视图）拦截沙箱渲染，改为以 Apple Liquid Glass 卡片展示：
  - 插件名称、简介、来源徽章（`AI 编译` / `本地插件`）与构建形态（`rustc` / `cargo`）；
  - 声明的 `permissions` 权限胶囊（系统指标 / 文件路径 / 仅回环网络 / 只读诊断子进程）；
  - 可折叠的 `sourcePreview`（`SF Mono` 等宽字体）供用户审查源码；
  - 两个明确操作按钮：**「批准并运行」**（调用 `plugin.approve`）与 **「移除」**（调用 `plugin.remove`，同步清理插件目录与绑定组件或解除绑定）。
- **错误态透明反馈**：当插件处于 `compile_error` 或 `runtime_error` 时，绑定组件在桌面直接展示脱敏 `lastError` 与快捷操作（重新扫描/停用/移除），不呈现黑屏或空白卡片。
- **沙箱订阅透传契约**：当插件批准运行后，画布挂载 `SandboxWidgetHost`，扩展 `window.SmartDesktop.subscribe(topic, cb)` 同时支持 `SignalTopic`（内置 6 项）与 `PluginSignalTopic`（校验 `widget.capabilities.pluginSubscriptions` 白名单）。投递给沙箱回调 `cb(data)` 的入参直接为 `PluginSignalData.data` 对象，与内置 `SignalTopic` 保持一致的零包装体验。

### 3.7 SwiftPM 模块单向依赖图

严格遵守 `SmartDesktopCore` 零 `AppKit`/`SwiftUI`/`WebKit`、`SmartDesktopLLM` 仅依赖 `SmartDesktopCore` 的依赖红线：

```mermaid
flowchart LR
    Core["SmartDesktopCore\n(纯领域 · 零 AppKit/WebKit)\nPluginModels (RustPluginSummary / RustToolchainStatus / PluginSignalData)\n«protocol» RustPluginHosting & RustPluginCompiling\nWidgetCapabilities (+ pluginSubscriptions) / WidgetInstance (+ pluginId)"]
    LLM["SmartDesktopLLM\n(仅依赖 SmartDesktopCore)\nRustCodeAuditor / RustPluginGenerationService\nLLMTaskKind.rustPluginCodeGen\nDesktopAgentService (+ design_rust_plugin_widget 共14工具)"]
    Collectors["SmartDesktopCollectors\n(仅依赖 SmartDesktopCore)\nRustToolchainDetector / RustPluginCompiler\nRustPluginHost (子进程管理 + NDJSON 单一信任边界)\nSignalBus (+ pluginSignalUpdated)"]
    Actions["SmartDesktopActions\n(仅依赖 SmartDesktopCore)"]
    App["SmartDesktopApp\n(薄 UI 壳 · 装配根)\nBridgeRouter (+ 5个 plugin.* RPC & 2个事件)\nSettingsView (Rust 工具链状态 + 插件管理 + 自动批准开关)"]

    LLM --> Core
    Collectors --> Core
    Actions --> Core
    App --> Core
    App --> LLM
    App --> Collectors
    App --> Actions
```

> **依赖解耦关键点**：`SmartDesktopLLM` 中的 `RustPluginGenerationService` 不直接依赖 `SmartDesktopCollectors`，而是通过定义在 `SmartDesktopCore` 中的轻量协议 `RustPluginCompiling` / `RustPluginHosting` 注入；`AppDelegate` 在装配根将 `SmartDesktopCollectors` 的真实实现注入 `SmartDesktopLLM` 与 `BridgeRouter`，测试可直接注入 Mock 编译器与 Mock 宿主。

---

## 4. 完整端到端 7 步数据流核对

### 链路 A：AI 自动编写、审计、编译与人工授权运行

| 步骤 | 环节 | 关键模型 / 契约 / 边界校验 |
| :--- | :--- | :--- |
| **1. 触发** | 用户在 Smart Prompt Bar 输入需求（`widget.submitPrompt`）或在对话助手中提出需求（`assistant.sendMessage` → 工具 `design_rust_plugin_widget`） | `WidgetSubmitPromptParams` / `AssistantToolName.design_rust_plugin_widget` |
| **2. 探测与输入** | `RustPluginGenerationService` 调用 `RustToolchainDetector` 探测 `rustc`；缺失立即中止返回 `RUST_TOOLCHAIN_MISSING` | `RustToolchainStatus`（`checkedAt: TimestampMs`） |
| **3. 生成与审计** | `LLMGateway(.rustPluginCodeGen)` 输出 `main.rs` + `permissions` + `html`；唯一信任边界执行 `RustCodeAuditor` + `SandboxCodeAuditor`（最多 2 轮自修正） | `PluginPermissions`、`PluginSignalTopic`、`SandboxMetadata` |
| **4. 编译与落盘** | `RustPluginCompiler` 编译 `rustc --edition 2021 -O`（失败带 `stderr` 最多 2 轮自修正），写入 `manifest.json`、`source.sha256`、`bin/<pluginId>`，并在 `DesktopStateService` 避锁创建绑定 `pluginId` 的 `SandboxWidgetInstance` | `RustPluginSummary`（默认 `pending_approval`）、`WidgetInstance.pluginId`、`WidgetCapabilities.pluginSubscriptions` |
| **5. Bridge 同步** | `BridgeRouter` 推送 `state.snapshot` 与 `plugin.stateChanged`，返回 RPC 响应 | `StateSnapshot`（含 `plugins`、`pluginSignals`、`rustToolchain`） |
| **6. 画布渲染** | `useDesktopState` 更新状态；桌面组件检测到绑定插件为 `pending_approval`，渲染 Liquid Glass 待授权审查卡（摘要、权限胶囊、可折叠 `sourcePreview`） | `RustPluginSummary.permissions`、`sourcePreview`、`status` |
| **7. 授权回写** | 用户点击「批准并运行」调用 `plugin.approve({ pluginId })` → Native 校验 `source.sha256` 置为 `approved` + `enabled: true` → `RustPluginHost` 启动子进程 → 返回 `{ plugin, snapshot }` 并广播 `plugin.stateChanged` → 画布切换至正常沙箱渲染 | `PluginApproveParams` / `PluginApproveResult` / `PluginStateChangedEvent` |

### 链路 B：运行中 Rust 插件 NDJSON 实时推送至 Liquid Glass 沙箱

| 步骤 | 环节 | 关键模型 / 契约 / 边界校验 |
| :--- | :--- | :--- |
| **1. 触发** | 已批准且启用的插件子进程按 `intervalMs` 采集本地指标 | `bin/<pluginId>` 独立子进程 |
| **2. 采集/输出** | 子进程向 `stdout` 写入单行 NDJSON：`{"topic":"plugin.<id>.<metric>","data":{...},"ts":<ms>}` | 原始 `PluginSignalTopic` 键名 + `TimestampMs` |
| **3. 单一信任边界** | `RustPluginHost` 一次性校验：行长 ≤ 64KB、合法 JSON Object、`topic` 前缀与 `manifest.topics` 白名单、令牌桶限流 | 转化为强类型 `PluginSignalData` |
| **4. 核心处理/存储** | 更新插件 `lastSignalAt`，缓存至 `DesktopStateService` 内存 `pluginSignals[topic]`，经 `SignalBus` 广播（不频繁写盘 SQLite） | `PluginSignalsMap`（零多余字段映射） |
| **5. Bridge 同步** | `BridgeRouter` 推送 `plugin.signalUpdated`（`payload: PluginSignalData`，`ts: TimestampMs`） | `PluginSignalUpdatedEvent` |
| **6. 画布渲染** | `canvas/src/bridge/validators.ts` 边界校验入站事件 → `useDesktopState` 更新 `pluginSignals[topic]` → `SandboxWidgetHost` 核验 `capabilities.pluginSubscriptions` 白名单后经 `postMessage` 投递 `data` 给沙箱 | `window.SmartDesktop.subscribe("plugin.<id>.<metric>", cb)` |
| **7. 异常/停用反馈** | 若子进程异常退出触发熔断或用户调用 `plugin.setEnabled(false)`，`RustPluginHost` 推送 `plugin.stateChanged`（`runtime_error` / `stopped`），桌面组件与设置页实时回显状态 | `PluginSetEnabledParams` / `PluginStateChangedEvent` |

> **零断链 / 零死字段 / 零单位错配核验**：全链路统一 Unix 毫秒 `TimestampMs`（`ts`、`checkedAt`、`lastSignalAt`、`createdAt`、`updatedAt`、`intervalMs`）；`PluginSignalTopic` 从 Rust `stdout` → `SignalBus` → `plugin.signalUpdated` → `StateSnapshot.pluginSignals` → `WidgetCapabilities.pluginSubscriptions` → `window.SmartDesktop.subscribe` 全程使用完全一致的原始键名，无任何中间重命名。

---

## 5. 风险与缓解措施

| 风险 | 缓解措施 |
| :--- | :--- |
| AI 生成恶意或越权 Rust 代码 | `RustCodeAuditor` 强拦截 `unsafe`/敏感路径/外网/写删文件/危险命令；默认强制 `pending_approval` 人工预览源码后方可运行；`source.sha256` 阻止运行前篡改 |
| 插件死循环、高频刷屏或内存泄漏 | `RustPluginHost` 强制 64KB 单行上限、令牌桶限流、崩溃 3 次熔断、系统休眠暂停、App 退出 SIGTERM→SIGKILL 全量回收 |
| 本机未安装 Rust 工具链导致主流程崩溃 | `RustToolchainDetector` 非侵入探测，缺失仅返回 `available: false` 与 `installHint`，其余桌面能力 100% 正常运行 |
| 历史旧组件或现有契约测试被破坏 | `WidgetCapabilities.pluginSubscriptions` 与 `WidgetBaseProperties.pluginId` 均为可选字段；既有 6 个 `SignalTopic`、6 个 `ActionType` 与桌面视觉夹具零漂移 |
