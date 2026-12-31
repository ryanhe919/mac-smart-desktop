# ADR-0009：Rust 插件内置微 SDK、双向 NDJSON-RPC v2 与契约先行 AI 联合生成架构

- **状态**：已采纳并落地（Implemented · Stage 1 & Stage 4 已全量验收）
- **日期**：2026-12-31
- **决策角色**：`smartdesktop-architect`（系统架构师）
- **关联文档**：[02-architecture.md](../02-architecture.md) · [03-code-structure-and-standards.md](../03-code-structure-and-standards.md) · [04-development-plan.md](../04-development-plan.md) · [06-liquid-glass-design-spec.md](../06-liquid-glass-design-spec.md) · [ADR-0007](./ADR-0007-rust-plugin-extension-system-and-ai-compiler.md) · [ADR-0008](./ADR-0008-creative-agent-intelligence-and-memory.md) · [ADR-0010](./ADR-0010-embedded-rust-toolchain-and-dual-track-distribution.md) · [ADR-0011](./ADR-0011-widget-appearance-system-and-blurred-backdrop-architecture.md)

> **落地验收声明**：本 ADR 规划的 Stage 1（B1–B4 修复、纯 `std` `sd_plugin_sdk` 与 `.rlib` 缓存、SQLite Migration v4 `plugins` 表 / KV / 轮转日志 / 3 版本原子回滚、Contract-First 6 项跨端校验 + 词法审计 + `rustc JSON` 锁 HTML 修 Rust + `samplePayloads` 实景离屏视觉门禁）与 Stage 4（`shared/` 26 RPC / 19 错误码 / `capabilities.pluginCommands` 契约、Bidirectional NDJSON-RPC v2 运行时、沙箱 `SmartDesktop.plugin.*` SDK、Mock 预览授权门禁、3D Flip Inspector 与 M1–M7 微动效）**已全部落地并通过专职 QA 复验（649 文件 0 违规；522 Swift + 192 Canvas + 20 Python + 47 E2E/视觉 = 781/781 全绿）**。

---

## 1. 背景、现状审计与核心问题

基于对当前主干代码（`macos/Sources/`、`canvas/src/`、`shared/`）的逐行审计，既有单向 Rust 插件运行时与 AI 编译管线不仅存在 4 处已潜伏的真实代码缺陷，还暴露出 4 大体系级瓶颈。

### 1.1 现网审计定位的真实代码缺陷（优先作为 Stage 1 Phase 0 修复）

| 缺陷编号 | 缺陷现象 | 精准代码位置 | 根因与生产风险 |
| :---: | :--- | :--- | :--- |
| **B1** | **Prompt Bar 微调插件组件会丢失 `pluginId`** | `macos/Sources/SmartDesktopLLM/Gateway/WidgetGenerationService.swift`（`assembleTweakedWidget`） | `AgentWidgetAssembler` 已正确保留 `pluginId`，但 `assembleTweakedWidget` 遗漏拷贝 `pluginId: existing.pluginId`；用户经 Smart Prompt Bar 微调插件小组件后，组件与底层 Rust 插件生命周期彻底脱钩。 |
| **B2** | **插件崩溃熔断器可被死循环绕过** | `macos/Sources/SmartDesktopCollectors/Plugins/RustPluginHost+Lifecycle.swift` | 收到任意 **1 帧** 合法信号即立刻清零 `restartCountsById`；若插件吐出 1 帧后立刻 panic，将永远绕过 3 次崩溃熔断阈值，形成无限重启死循环消耗 CPU。 |
| **B3** | **快速重启存在旧进程误删新 Runner 竞态** | `macos/Sources/SmartDesktopCollectors/Plugins/RustPluginHost+Lifecycle.swift` | `handlePluginExit` 直接移除 `runnersById[id]` 而未校验 Runner 实例 `generation`；用户或热更触发快速重启时，旧进程异步到达的退出回调可能误删新启动的 Runner 句柄，导致孤儿进程失控。 |
| **B4** | **代码审计器误杀/漏杀 + 非法 NDJSON 静默黑盒丢弃** | `macos/Sources/SmartDesktopLLM/Prompts/RustCodeAuditor.swift`、`SandboxCodeAuditor.swift`、`RustPluginProcessRunner.swift` | ① `RustCodeAuditor` 未剥离注释与字符串字面量，导致 `"set "` 误杀注释或标识符 `offset`；未防 `use std::process::Command as C` 别名绕过与元组 `TcpStream::connect(("1.2.3.4", 80))` 漏杀；<br>② `SandboxCodeAuditor` 尚未拦截沙箱 CSS 中非 `none` 的嵌套 `backdrop-filter`；<br>③ `RustPluginProcessRunner.parseLine` 解析失败时静默丢帧，缺少结构化告警日志，难以排障。 |

### 1.2 四大体系级架构瓶颈

1. **纯单向推流，无法双向操控与热调参**：当前子进程 `stdin` 被绑定至 `/dev/null`，小组件只能被动消费定时指标，无法向 Rust 插件发起交互指令（如重启 Docker 容器、切专注倒计时状态、即时刷新采样）或在运行期热修改过滤条件与采样频率。
2. **缺少内置微 SDK，AI 每次手写脆弱样板代码**：在 `rustc_single` 零外部 crate 约束下，AI 每次需手拼 60–100 行 JSON 字符串转义、`SystemTime` 时间戳和 `thread::sleep` 死循环；不仅容易因特殊字符或浮点 `NaN`/`Infinity` 输出非法 NDJSON，还会在休眠或退出时阻塞 `sleep` 长达 2s。
3. **AI 盲写无跨端契约、编译修复重吐全包 HTML**：`RustPluginGenerationService` 缺少显式 `dataContract`/`samplePayloads` 约束，易出现 Rust 推送字段名与前端 HTML 读取键名不一致；编译报错时整包重生成 14KB HTML + Rust，单次自愈高达 45–80s。
4. **Rust 插件组件绕过离屏视觉审校门禁**：因新生成插件默认 `pending_approval`（不能提前执行未授权二进制），现网直接跳过了 `SingleWidgetVisualRefiner` 离屏视觉审校，导致首次授权后可能出现空屏、布局溢出或对比度失衡。

---

## 2. 备选方案对比与 YAGNI 权衡

| 维度 | 方案 A：重型协议栈（gRPC / Unix Socket + `serde` + 完整 JSON Schema 引擎） | 方案 B：仅优化 Prompt，维持单向 `stdout` 推流与分散 JSON 文件 | 方案 C（采纳）：纯 `std` 微 SDK（`sd_plugin_sdk`）+ Bidirectional NDJSON-RPC v2 + 契约先行管线 |
| :--- | :--- | :--- | :--- |
| **编译速度与离线能力** | 引入 `serde`/`tokio`/`tonic` 依赖树，首次编译需外网且耗分钟级 | 快，但仍反复手写脆弱 JSON 与 `sleep` 循环 | **离线 0.4–0.8s 秒编**：~500 行纯 `std` SDK 预编译为 `.rlib`，`rustc --extern` 直链，零 crates.io 外网依赖 |
| **双向交互与兼容性** | 需维护独立本地 Socket 权限与双向连接管理 | 无法支持前端按钮指令与参数热更新 | **零新端口、100% 兼容 v1**：复用子进程 `stdin`/`stdout` 多路复用 NDJSON-RPC v2，无 `v` 字段自动回退 v1 只读插件 |
| **契约校验复杂度（YAGNI）** | 在 Swift 侧引入重型 JSON Schema Draft 2020-12 运行时验证器 | 无声明式配置，无法渲染可视化 Inspector | **极简 `PluginFieldSpec`（校验 < 50 行）**：用同一套 6 类型轻量描述同时驱动 `commands` 参数校验与 `configSchema` 动态表单渲染 |
| **AI 稳定性与视觉质量** | 无跨端对齐守卫与实景门禁 | 仍存在字段错位、修 1 行 Rust 重吐 14KB HTML、视觉盲审 | **0ms 6 项确定性跨端校验 + 锁 HTML 仅修 Rust + `samplePayloads` 实景 3 轮离屏门禁**，修编耗时从 45–80s 降至 **8–15s** |

> **YAGNI 原则落地**：不造跨语言插件市场、不造分布式 RPC 框架、不引入完整 JSON Schema 验证库、不开放插件直接写盘权限；全部演进收敛在「纯 `std` 微 SDK + `stdin`/`stdout` v2 帧 + 宿主托管 KV/日志/3 版本快照 + Contract-First 静态校验」的最精简正交闭环。

---

## 3. 架构决策

### 3.1 统一纯 `std` 内置微 SDK（`sd_plugin_sdk`）与 `.rlib` 缓存机制

在仓库新建独立纯标准库 crate `tools/sd-plugin-sdk/src/lib.rs`（体积严格控制在 **~450–550 行纯 `std`、零第三方 crate**），作为全部 AI 生成插件与本地 Rust 插件的统一运行时底座：

```rust
use sd_plugin_sdk::{json, Context, JsonValue, Plugin, PluginError};

struct DockerMonitor {
    show_stopped: bool,
    filter: String,
}

impl Plugin for DockerMonitor {
    fn init(ctx: &mut Context) -> Result<Self, PluginError> {
        let show_stopped = ctx.config().get_bool("showStopped").unwrap_or(false);
        let filter = ctx.config().get_str("filter").unwrap_or("").to_string();
        Ok(Self { show_stopped, filter })
    }

    fn on_tick(&mut self, ctx: &mut Context) -> Result<(), PluginError> {
        let out = ctx.run_cmd_readonly("docker", &["ps", "--format", "{{json .}}"])?;
        ctx.emit("plugin.docker-monitor.containers", json!({ "rawLines": out.lines().count() }))
    }

    fn on_command(&mut self, cmd: &str, params: &JsonValue, ctx: &mut Context) -> Result<JsonValue, PluginError> {
        match cmd {
            "refresh" => { self.on_tick(ctx)?; Ok(json!({ "ok": true })) }
            _ => Err(PluginError::unknown_command(cmd)),
        }
    }

    fn on_config_change(&mut self, cfg: &JsonValue, _ctx: &mut Context) -> Result<(), PluginError> {
        self.show_stopped = cfg.get_bool("showStopped").unwrap_or(self.show_stopped);
        Ok(())
    }
}

sd_plugin_sdk::run!(DockerMonitor);
```

#### 核心设计要点
1. **安全 JSON 序列化与 RFC 8259 轻量解析**：内置 `JsonValue`、`json!` 宏与 RFC 8259 解析器，自动完成 UTF-8 与控制字符转义、将浮点 `NaN`/`Infinity` 自动降级为 `null`、强制 **32 层嵌套深度**与 **64 KB 单行上限**保护，从根源消灭非法 NDJSON 帧。
2. **单主线程所有权 + 独立 `stdin` 读线程事件循环**：
   - 独立轻线程阻塞读取宿主 `stdin` 帧并送入 `std::sync::mpsc::channel`；主线程以 `rx.recv_timeout(remaining)` 等待下一次 `on_tick` 到期或外部消息到达，实现**毫秒级响应 `command` / `config.updated` / `ping` / `shutdown`**，彻底消灭 `thread::sleep` 卡顿与 2s 关停延迟；
   - `stdin` 读到 EOF（宿主崩溃或主动关闭管道）立即发送退出信号并优雅终止，根除孤儿进程；
   - 每次 `on_command` / `on_tick` / `on_config_change` 均包裹 `std::panic::catch_unwind`，单次命令 panic 仅返回错误 `response` 帧并记录日志，不击穿整个插件进程。
3. **宿主代管 KV（零直接磁盘写权限）**：
   - 启动 `init` 帧将 `data/kv.json`（≤ 64 KB）一次性注入 SDK 内存表；`ctx.kv_get(key)` 走 O(1) 内存读取零阻塞；`ctx.kv_set(key, value)` / `ctx.kv_delete(key)` 异步向宿主输出 `kv.set` / `kv.delete` 帧，由 `RustPluginHost` 统一校验配额并防抖落盘；
   - 插件进程本身继续严守 `RustCodeAuditor` 禁止直接文件写入/删除的安全红线。
4. **安全只读命令辅助**：`ctx.run_cmd_readonly(bin, args)` 统一以无 Shell 直调方式执行外部只读诊断命令，做 `String::from_utf8_lossy` 有损解码与 **64 KB 输出裁剪**。
5. **按 `rustc` Commit Hash 缓存 `.rlib`（免疫 `E0514` ABI 错配）**：
   - 便携工具链包（见 [ADR-0010](./ADR-0010-embedded-rust-toolchain-and-dual-track-distribution.md)）随包预编译 `libsd_plugin_sdk.rlib` + `abi.json`（记录 `rustc -vV` 的 `commit-hash` 与 `sdkSha256`）；单文件编译直接追加 `--extern sd_plugin_sdk=<rlibPath>`，总耗时稳定 **0.4–0.8 秒**；
   - 若用户切换系统或自定义 `rustc` 导致 `commit-hash` 不匹配，编译器自动在 `Plugins/.sdk-cache/rlib/<sdkHash8>-<commit8>/` 使用随包 SDK 源码离屏自编译并缓存 `.rlib` 一次（~0.4s）；Cargo 形态插件经本地路径镜像（`Plugins/.sdk-cache/src/`）零外网引用。

---

### 3.2 Bidirectional NDJSON-RPC v2 通信协议与跨端契约增量

#### 1. 子进程 `stdin`/`stdout` 多路复用帧规范（100% 向下兼容 v1）

- **版本探测与兼容**：v2 帧均包含整型字段 `"v": 2` 与 `"type"`。若旧插件 `stdout` 帧缺失 `"v"` 字段但含 `{"topic","data","ts"}`，`RustPluginHost` 自动按 v1 只读信号帧处理，保障历史插件 100% 无缝运行。
- **Host → Plugin（`stdin` NDJSON）**：

| 帧 `type` | 核心负载字段 | 语义与约束 |
| :--- | :--- | :--- |
| `init` | `pluginId`, `intervalMs`, `config`, `kv` | 启动首帧下发当前配置与 KV 快照（≤ 64 KB） |
| `command` | `reqId`, `command`, `params`, `timeoutMs` | 触发插件 `on_command`，`timeoutMs` 硬上限 `30_000` ms |
| `cancel` | `reqId` | 命令超时后通知插件协作取消（设置 `ctx.is_cancelled(reqId)`） |
| `config.updated` | `config`, `intervalMs` | 用户在 Inspector 调参后实时热更新，免重启、免重编 |
| `ping` | `seq`, `ts` | 每 30s 周期假死心跳探测 |
| `shutdown` | `reason` (`app_exit` \| `system_sleep` \| `disabled` \| `restart`) | 退出或休眠前通知插件在 1s 内刷出最终状态并体面退出 |

- **Plugin → Host（`stdout` NDJSON）**：

| 帧 `type` | 核心负载字段 | 单一信任边界处理策略（`RustPluginHost`） |
| :--- | :--- | :--- |
| `ready` | `protocolVersion`, `capabilities` | 标记该 Runner 进入 v2 双向就绪态 |
| `signal` | `topic`, `data`, `ts` | 走**按主题独立令牌桶**限流（防单高频主题饿死同插件其他主题）→ `SignalBus` → `plugin.signalUpdated` |
| `response` | `reqId`, `ok`, `data` / `error` | **旁路遥测限流通道**，按 `reqId` 毫秒级直达挂起 Swift `CheckedContinuation` |
| `kv.set` / `kv.delete` | `key`, `value`（仅 `kv.set`） | 校验单键 ≤ 64B、总键数 ≤ 64、总序列化体积 ≤ 64 KB；500ms 防抖原子落盘至 `data/kv.json` |
| `log` | `level` (`debug`\|`info`\|`warn`\|`error`), `message`, `ts` | 限流 ≤ 20 行/秒，写入轮转文件 `logs/plugin.log`，绝不污染 WebView 内存 |
| `pong` | `seq`, `ts` | 刷新 Runner 最近心跳时间戳，连续 2 次超时触发重启诊断 |

#### 2. 双向调用 7 步时序图

```mermaid
sequenceDiagram
    participant Iframe as Sandbox iframe
    participant Host as SandboxWidgetHost
    participant Bridge as Native BridgeRouter
    participant PluginHost as RustPluginHost
    participant Proc as Rust 子进程 (sd_plugin_sdk)

    Iframe->>Host: SmartDesktop.plugin.invoke(cmd, params)<br/>postMessage(channelToken, callId)
    Host->>Host: 校验 source/token + capabilities.pluginCommands 白名单
    Host->>Bridge: RPC plugin.invokeCommand
    Bridge->>PluginHost: 校验 widget 绑定 pluginId + timeoutMs <= 30s
    PluginHost->>PluginHost: 校验 running & v2 + manifest.commands + paramsSchema + 并发<=8
    PluginHost->>Proc: stdin: {"v":2,"type":"command","reqId":...}
    Proc->>Proc: stdin 线程唤醒主线程执行 on_command (catch_unwind)
    Proc-->>PluginHost: stdout: 可选 signal 帧 + response 帧(旁路限流)
    PluginHost-->>Bridge: 返回强类型结果 + 写入诊断耗时
    Bridge-->>Host: RPC Response
    Host-->>Iframe: postMessage(sd:plugin:result) → Promise resolve
```

#### 3. 轻量声明式契约 `PluginFieldSpec`（统一驱动 `commands` 与 `configSchema`）

在 `manifest.json` 增量引入两个可选字段 `commands` 与 `configSchema`，共享同一套极简字段定义 `PluginFieldSpec`（仅 6 种原子类型，Swift 校验代码 < 50 行）：
- **`PluginFieldSpec`**：`{ key, label, type: "string" | "integer" | "number" | "boolean" | "enum" | "path", required?, defaultValue?, min?, max?, options?, description? }`
- **`commands`**：`[{ name, label, description?, mutating: boolean, paramsSchema?: PluginFieldSpec[], timeoutMs?: number }]`（`mutating: true` 驱动前端原地 3 秒二次确认）
- **`configSchema`**：`PluginFieldSpec[]`（直接驱动前端卡片背面 3D Flip / 侧边 Inspector 自动表单渲染与 `plugin.updateConfig` 参数合法性校验）

#### 4. 沙箱 SDK 统一接口与跨端契约增量（已于 Stage 4 同步落地至 `shared/`）

- **沙箱受控 SDK 扩展（`canvas/src/widgets/sandbox/sandboxDocument.ts`）**：
  - `window.SmartDesktop.plugin.invoke(command: string, params?: Record<string, unknown>, opts?: { timeoutMs?: number }): Promise<unknown>`
  - `window.SmartDesktop.plugin.getConfig(): Record<string, unknown>`
  - `window.SmartDesktop.plugin.onConfigChange(cb: (config: Record<string, unknown>) => void): () => void`
- **增量共享契约规划（均向后兼容）**：
  1. `shared/widget-schema/capabilities.schema.json`：在 `WidgetCapabilities` 新增可选字段 `pluginCommands`（`string[]`, `uniqueItems: true`，元素匹配 `^[a-z][a-z0-9_-]{0,31}$`），限制沙箱仅可调用声明过的插件指令。
  2. `shared/protocol/bridge-envelope.schema.json`：`BridgeErrorCode` 增量补充 4 个错误码（15 → 19）：
     - `PLUGIN_NOT_RUNNING`（插件未批准、已停止或不支持 v2 双向协议）
     - `PLUGIN_COMMAND_TIMEOUT`（插件指令在 `timeoutMs` 内未返回）
     - `PLUGIN_COMMAND_FAILED`（未知指令、参数校验未通过或插件执行返回业务/panic 错误）
     - `PLUGIN_ROLLBACK_FAILED`（指定快照不存在或回滚校验失败）
  3. `shared/protocol/methods.schema.json`：增量新增 4 个正交插件 RPC（配合 ADR-0011 的 2 个外观 RPC，后续总计 20 → 26）：
     - `plugin.invokeCommand`（`{ widgetId, command, params?, timeoutMs? }`）→ `{ pluginId, command, data, durationMs }`
     - `plugin.updateConfig`（`{ pluginId, config, intervalMs? }`）→ `{ plugin, snapshot }`
     - `plugin.getLogs`（`{ pluginId, limit? }`）→ `{ pluginId, lines, truncated }`
     - `plugin.rollback`（`{ pluginId, snapshotId? }`）→ `{ plugin, snapshot }`
  4. `shared/protocol/events.schema.json`：`RustPluginSummary` 可选增补 `protocolVersion`（`1 | 2`）、`commands`、`configSchema`、`config`、`snapshotCount`，兼容既有消费端。

---

### 3.3 分层存储、SQLite Migration v4 与全生命周期加固

#### 1. SQLite Migration v4 与磁盘目录规范

与 [ADR-0011](./ADR-0011-widget-appearance-system-and-blurred-backdrop-architecture.md) 协同，将两份规划的数据库演进合并为单一原子 **SQLite Migration v4**（紧接既有 v1 核心表、v2 `widgets.plugin_id`、v3 `user_memories`），彻底替代分散的 `plugin-state.json`：

```sql
-- Migration v4 (ADR-0009): 统一插件状态真源表（替代分散的 plugin-state.json）
CREATE TABLE IF NOT EXISTS plugins (
    id                 TEXT PRIMARY KEY,
    approval_state     TEXT NOT NULL DEFAULT 'pending', -- 'pending' | 'approved' | 'rejected'
    enabled            INTEGER NOT NULL DEFAULT 0,
    config_json        TEXT NOT NULL DEFAULT '{}',      -- 用户在 Inspector 调整的持久化配置
    interval_override  INTEGER,                         -- 可选：覆盖 manifest.intervalMs
    approved_sha256    TEXT,                            -- 最近批准时的源码哈希
    active_snapshot_id TEXT,                            -- 当前激活的快照 ID
    last_error         TEXT,
    last_signal_at     INTEGER,                         -- TimestampMs
    created_at         INTEGER NOT NULL,                -- TimestampMs
    updated_at         INTEGER NOT NULL                 -- TimestampMs
);

-- Migration v4 (ADR-0011): 同步新增小组件外观配置列
ALTER TABLE widgets ADD COLUMN appearance_json TEXT;
```

> **存量迁移兼容**：首次执行 Migration v4 时，若磁盘存在历史 `Plugins/plugin-state.json`，一次性导入至 SQLite `plugins` 表并将旧文件重命名为 `plugin-state.json.migrated` 留底。

**插件分层磁盘布局**：
```text
~/Library/Application Support/SmartDesktop/
├── state.db                        # SQLite WAL（v4：含 plugins 表 + widgets.appearance_json）
└── Plugins/
    ├── .sdk-cache/                 # 可随时安全删除重建的 SDK 源码镜像与按 rustc commit 缓存的 .rlib
    └── <pluginId>/
        ├── manifest.json           # 静态契约唯一真源（topics / permissions / commands / configSchema）
        ├── source.sha256           # 源码防篡改校验摘要
        ├── src/main.rs             # 插件源码（Cargo 形态另含 Cargo.toml）
        ├── bin/<pluginId>          # 原子替换可执行产物（先 unlink 再 move，防 ARM64 vnode 签名缓存失效）
        ├── data/kv.json            # 宿主代管的插件持久化 KV（<= 64KB / 64 键）
        ├── logs/plugin.log         # 轮转运行日志（plugin.log + plugin.log.1，总上限 <= 512KB）
        └── snapshots/              # 最多保留最近 3 个已批准快照（manifest + src + sha256 + bin）
```

#### 2. 生命周期与运行安全加固（根治 B2 / B3 与进程隐患）
- **稳定窗口熔断（修复 B2）**：仅当插件子进程连续稳定运行满 **60 秒**（`pluginStableWindowSeconds = 60`）后才清零 `restartCountsById`；60 秒内异常退出触发指数退避重试 **`1s → 2s → 4s`**，连续 3 次失败后可靠熔断为 `runtime_error`。
- **单调递增 `generation` 防竞态（修复 B3）**：每个 `RustPluginProcessRunner` 实例分配单调递增 `generation: UInt64`；`handlePluginExit(pluginId:generation:)` 严格校验当前 `runnersById[pluginId]?.generation == generation`，若不匹配直接忽略旧进程晚到回调。
- **3 版本零编译原子回滚（`plugin.rollback`）**：每次插件批准或成功迭代升级前，将上一可用版本的 `manifest.json`、`src/`、`source.sha256`、`bin/<pluginId>` 硬链接/拷贝至 `snapshots/<timestampMs>/`（保留最新 3 份，FIFO 清理旧快照）；用户触发 `plugin.rollback` 时先验证快照哈希，再通过「先 `unlink` 目标路径再 `move`」原子替换二进制（避免 Apple Silicon 内核缓存旧 Mach-O `vnode` 签名引发 `SIGKILL`），实现零重编译秒级回滚。
- **子进程环境清洗与孤儿暂停**：拉起插件进程前清洗父进程环境，仅保留安全白名单环境变量（`PATH`、`HOME`、`USER`、`LANG`、`LC_ALL`、`TMPDIR`），剥离任意 `*_API_KEY` / `*_TOKEN` / `AWS_*` 敏感变量；当引用某 `ai_generated` 插件的最后一个桌面组件被删除/归档且无其他组件引用时，自动暂停该孤儿插件以节电；系统休眠前发 `shutdown(reason: "system_sleep")` 给插件 1s 刷盘 KV，唤醒后重新校验 `source.sha256` 自动恢复运行。

---

### 3.4 Contract-First AI 联合生成管线与实景离屏视觉门禁

全面重构 `RustPluginGenerationService`，根治字段错位、编译修编慢与视觉盲审：

```text
[1] 意图分流与动态 1-Shot 黄金蓝图注入（RustPluginArchetypes）
      · 确定性命中 1 套 <=35 行 sd_plugin_sdk 黄金范例：
        system_metrics / localhost_http / readonly_cli / interactive_timer
      ↓
[2] Contract-First 联合草案生成（RustPluginGenerationDraft）
      · 强制先声明 dataContract（全员 camelCase 字段/类型）、samplePayloads 与 commandContract
      · 再据此联合产出 manifest + rustSource (使用 sd_plugin_sdk) + Liquid Glass html
      ↓
[3] 本地 0ms 双重静态守卫（CrossContractVerifier 6 项 + 词法级审计）
      · CrossContractVerifier（6 项确定性校验）：
        (1) Topic 双向全闭合：manifest.topics == Rust emit == HTML subscribe == capabilities.pluginSubscriptions
        (2) dataContract 字段 ↔ Rust json! 键字面量对齐
        (3) dataContract 字段 ↔ HTML 消费键名对齐
        (4) samplePayloads 结构/类型 ↔ dataContract 100% 验真
        (5) commandContract ↔ Rust on_command match 分支对齐
        (6) commandContract ↔ HTML SmartDesktop.plugin.invoke + capabilities.pluginCommands 对齐
      · 词法级 RustCodeAuditor + 升级版 SandboxCodeAuditor（拦截非 none backdrop-filter）
      · 未通过 → 带精确结构化差异反馈给 LLM 自修正（最多 2 轮）
      ↓
[4] 增量编译与「锁 HTML 仅修 Rust」（rustc --error-format=json）
      · 编译启用 --extern sd_plugin_sdk=... + --error-format=json
      · 编译失败时结构化提取前 6 条错误（file/line/col/code/suggested_replacement）
      · 锁定已过审的 manifest、dataContract 与 html 不变，仅用极轻 RustSourceRepairDraft 修 ~60 行 Rust（最多 2 轮）
      · 自愈耗时从 45–80s 压缩至 8–15s
      ↓
[5] 实景 samplePayloads 驱动的 3 轮离屏视觉门禁（SingleWidgetVisualRefiner）
      · 绝不提前执行未授权原生二进制！
      · 在内存仿真快照中将插件状态临时置为 running，并把已验真的 samplePayloads 注入 pluginSignals
      · 接入 ADR-0008 单组件 3 轮看图精修门禁（48px 壁纸特写、五维 0.20/0.80 权重、85+ 早停 / >=80 且零 P0）
      · 精修轮次仅改 html，严格锁定已编译通过的 Rust 二进制与 manifest
      ↓
[6] 落盘快照（默认 pending_approval，保留 samplePayloads 供桌面 Mock 预览透明授权）
```

#### 词法级 `RustCodeAuditor` 与 `SandboxCodeAuditor` 升级细节（修复 B4）
- **40 行词法预处理器**：在静态规则扫描前剥离 Rust `//` 行注释、`/* ... */` 嵌套块注释，并将字符串字面量独立提取为字符串池，彻底根除注释中的 `"set "` 或标识符 `offset` 被误杀；
- **别名与非常量绕过拦截**：解析 `use ... as <Alias>` 映射表并展开还原，阻断 `use std::process::Command as C` / `use std::fs as f` 别名绕过；校验 `TcpStream::connect` 的参数表达式（含 `("1.2.3.4", 80)` 元组写法与变量间接传参），仅当声明 `networkLocalhost == true` 且目标字面量严格为 `127.0.0.1` / `localhost` / `::1` 时放行；
- **`osascript` 写操作精准扫描**：仅检查传给 `osascript` 调用的相邻参数字符串池，不再全文件粗暴匹配 `"set "`；
- **`SandboxCodeAuditor` 防嵌套模糊**：解析 `<style>` 与内联样式中的 `backdrop-filter` / `-webkit-backdrop-filter` 声明，拦截一切非 `none` 取值，从源头捍卫 Apple Liquid Glass 单层模糊 GPU 红线；
- **`RustPluginProcessRunner` 告警可观测**：`parseLine` 解析失败或超长丢帧时通过 `os.Logger` 记入结构化告警并写入该插件 `logs/plugin.log`（受限流保护），彻底消除黑盒静默丢帧。

---

### 3.5 SwiftPM 模块单向依赖核查

严格遵守 `SmartDesktopCore` 零 `AppKit`/`SwiftUI`/`WebKit`、`SmartDesktopLLM` 仅依赖 `SmartDesktopCore` 红线：

```mermaid
flowchart LR
    subgraph Core["SmartDesktopCore（纯领域 · 零 AppKit/WebKit）"]
        Models["PluginFieldSpec / PluginCommandSpec\nRustPluginSummary (+v2, commands, configSchema)\nWidgetCapabilities (+pluginCommands)\nBridgeErrorCode (+4 项)"]
        DB["SQLiteMigrations (v4: plugins 表)\nPluginRepository"]
        Protos["«protocol» RustPluginHosting (+invokeCommand/updateConfig/getLogs/rollback)\n«protocol» RustPluginCompiling (+sdkRlib 缓存 & JSON 诊断)"]
    end

    subgraph LLM["SmartDesktopLLM（仅依赖 Core · 零 WebKit）"]
        Gen["RustPluginGenerationService (Contract-First + 锁HTML修Rust + 实景视觉门禁)\nRustPluginArchetypes (4 套 1-Shot 黄金范例)\nCrossContractVerifier (6 项确定性跨端校验)"]
        Audit["RustCodeAuditor (词法级剥注释/防别名)\nSandboxCodeAuditor (+禁嵌套 backdrop-filter)\nWidgetGenerationService (修复 B1 保留 pluginId)"]
    end

    subgraph Collectors["SmartDesktopCollectors（仅依赖 Core）"]
        SDK["EmbeddedRustSDKManager (.rlib 按 commit 缓存)"]
        Comp["RustPluginCompiler (--extern sd_plugin_sdk + --error-format=json)"]
        Host["RustPluginHost (NDJSON-RPC v2 + 旁路响应 + 60s 熔断 B2 + generation B3\n+ KV 代管 + 轮转日志 + 3 版本回滚 + 环境清洗 + 孤儿暂停)"]
    end

    subgraph App["SmartDesktopApp（薄 UI 壳 · 装配根）"]
        Router["BridgeRouter (+4 个 plugin.* RPC)"]
        Verifier["OffscreenVisualVerifier (samplePayloads 内存仿真渲染)"]
    end

    LLM --> Core
    Collectors --> Core
    App --> Core
    App --> LLM
    App --> Collectors
```

---

## 4. 完整 7 步端到端数据流核对

### 链路 A：沙箱小组件向运行中 Rust 插件发起双向指令（`SmartDesktop.plugin.invoke`）

| 步骤 | 环节 | 关键模型 / 契约 / 单一信任边界校验 |
| :--- | :--- | :--- |
| **1. 触发** | 用户点击沙箱组件内按钮（如重启容器/切换模式），组件调用 `await window.SmartDesktop.plugin.invoke("restart", { id })` | `SmartDesktop.plugin.invoke` |
| **2. 沙箱边界校验** | 沙箱脚手架经 `channelToken` 发送 `postMessage` → **【信任边界 1：`SandboxWidgetHost`】** 校验 `event.source`、`channelToken` 与 `widget.capabilities.pluginCommands` 白名单 | `WidgetCapabilities.pluginCommands` |
| **3. Bridge RPC 转发** | 前端 `BridgeClient` 发起 `plugin.invokeCommand({ widgetId, command, params, timeoutMs })` → **【信任边界 2：`BridgeRouter`】** 一次性解码校验 `timeoutMs <= 30_000` 并反查该 `widgetId` 权威绑定的 `pluginId` | `PluginInvokeCommandParams` |
| **4. 宿主调度与派发** | `RustPluginHost` 校验插件处于 `running` & v2 就绪、`command` 在 `manifest.commands` 白名单内、`params` 满足 `PluginFieldSpec` 且单插件并发在途 ≤ 8；生成 `reqId` 写入子进程 `stdin` 并挂起 `Continuation` | `{"v":2,"type":"command","reqId":...}` |
| **5. 插件执行与旁路回包** | `sd_plugin_sdk` 的 `stdin` 线程即时唤醒主线程执行 `on_command`（含 `catch_unwind`）；通过 `stdout` 发出可选 `signal` 帧与 `response` 帧 | `{"v":2,"type":"response","reqId":...}` |
| **6. 响应解包与可观测** | **【信任边界 3：`RustPluginProcessRunner`】** 校验 JSON 与 64 KB 上限，`response` 帧**旁路信号限流**直达对应 `Continuation`（超时发 `cancel` 帧并返回 `PLUGIN_COMMAND_TIMEOUT`），耗时记录入诊断缓冲 | `PluginInvokeCommandResult`（`durationMs` 毫秒） |
| **7. 画布反馈与闭环** | `SandboxWidgetHost` 收到 RPC 响应后通过 `sd:plugin:result` 回传 `iframe` resolve/reject Promise；前端按交互规范完成乐观态收敛或失败轻颤回滚 | 零断链、零死字段、统一毫秒单位 |

### 链路 B：Contract-First AI 联合生成、增量编译修复与实景视觉审校

| 步骤 | 环节 | 关键模型 / 契约 / 单一信任边界校验 |
| :--- | :--- | :--- |
| **1. 触发** | 用户通过 Smart Prompt Bar 或 Agent 工具 `design_rust_plugin_widget` 请求新原生插件小组件 | `AssistantToolName.design_rust_plugin_widget` |
| **2. 蓝图注入与联合生成** | `RustPluginGenerationService` 探测工具链（见 ADR-0010）并命中 1 套 `RustPluginArchetypes` 1-Shot 范例，调用 `LLMGateway(.rustPluginCodeGen)` 产出含 `dataContract`、`samplePayloads`、`commandContract`、`rustSource`、`html` 的联合草案 | `RustPluginGenerationDraft` |
| **3. 0ms 跨端与词法静态守卫** | **【信任边界：`CrossContractVerifier` + 词法 `RustCodeAuditor` + `SandboxCodeAuditor`】** 一次性执行 6 项跨端对齐校验、安全审计与零嵌套 `backdrop-filter` 校验；违规携带精确差错反馈最多自修正 2 轮 | 零外网、0ms 确定性校验 |
| **4. `.rlib` 编译与锁 HTML 修 Rust** | `RustPluginCompiler` 以 `--extern sd_plugin_sdk=<cached.rlib> --error-format=json` 编译；报错提取前 6 条 JSON 诊断，**锁定 `manifest`/`dataContract`/`html`** 仅经 `RustSourceRepairDraft` 修复 Rust 源码（最多 2 轮） | `RustPluginCompileDiagnostic` |
| **5. 实景 `samplePayloads` 离屏审校** | 绝不运行未授权二进制；在内存仿真快照临时置插件 `running` 并注入已验真 `samplePayloads` 到 `pluginSignals`，经 `SingleWidgetVisualRefiner` 执行至多 3 轮只改 `html` 的看图精修（`≥ 85` 早停 / `≥ 80` 且零 P0 准入） | `VisualCritiqueReport`（复用 ADR-0008 双阈值） |
| **6. 分层落盘与桌面推送** | 原子写入 `manifest.json`、`source.sha256`、`src/main.rs`、`bin/<id>`（先 `unlink` 再 `move`），写入 SQLite v4 `plugins` 表（默认 `pending_approval`）并推送 `state.snapshot` + `plugin.stateChanged` | SQLite Migration v4 |
| **7. Mock 预览与透明授权** | 画布用 `samplePayloads` 先展示真实小组件预览 + 顶部「模拟预览 · 待授权运行」浮带；用户点击「审查并启用」确认权限/源码后调用 `plugin.approve`，宿主校验 `source.sha256` 启动 v2 子进程并无缝切入真实信号流 | `PluginApproveParams` → `running` |

---

## 5. 风险与缓解措施

| 风险 | 缓解措施 |
| :--- | :--- |
| 双向命令通道被恶意沙箱脚本滥用执行未授权动作 | 双重白名单强拦截：前端校验 `widget.capabilities.pluginCommands`、原生校验 `manifest.commands` + `PluginFieldSpec` + 并发上限 ≤ 8 + 超时 ≤ 30s；`mutating: true` 指令强制 3 秒原地二次确认；`RustCodeAuditor` 仍严格限制插件进程本身权限 |
| 插件子进程在 `on_command` 中死循环或卡死阻塞心跳 | `timeoutMs` 到期由宿主自动发送 `cancel` 帧并向前端返回 `PLUGIN_COMMAND_TIMEOUT`；若连续 2 次 30s `ping` 无 `pong` 响应则判定假死触发重启与诊断告警 |
| SDK `.rlib` 与用户本机 `rustc` 版本不一致引发 `E0514` 编译失败 | `abi.json` 严格绑定 `rustc -vV` 的 `commit-hash`；不匹配时在 `Plugins/.sdk-cache/rlib/<sdkHash8>-<commit8>/` 自动使用随包源码离屏自编译缓存一次 |
| `plugin.rollback` 在 Apple Silicon 上覆盖二进制导致 `vnode` 代码签名缓存失效被 `SIGKILL` | 强制执行「先 `unlink` 旧 `bin/<pluginId>`，再原子 `move` 新二进制」落盘纪律，并复核 `source.sha256` |
| SQLite v4 迁移破坏存量用户已批准插件状态 | Migration v4 自动读取历史 `Plugins/plugin-state.json` 迁移入库 `plugins` 表，旧文件重命名留底且具备完整幂等性 |

---

## 6. 分角色派单清单（供 Stage 1 & Stage 4 启动实施）

| 角色 | 精确交付职责 | 涉及目录（严守红线） |
| :--- | :--- | :--- |
| **`smartdesktop-architect`** | Stage 1/4 契约解冻时更新 `shared/protocol/`（4 个新 RPC、4 个错误码、`RustPluginSummary` 可选字段）与 `shared/widget-schema/capabilities.schema.json`（`pluginCommands`），并补齐 `shared/fixtures/` 正负例 | `shared/protocol/`、`shared/widget-schema/`、`shared/fixtures/` |
| **`smartdesktop-native-dev`** | ① 优先修复 B1–B4；<br>② 落地 `tools/sd-plugin-sdk/src/lib.rs`、`EmbeddedRustSDKManager`、`RustPluginCompiler` JSON 诊断与 `.rlib` 挂载；<br>③ 落地 SQLite Migration v4 `plugins` 表、`RustPluginHost` NDJSON-RPC v2、KV 代管、轮转日志、3 版本回滚、60s 熔断、`generation` 竞态修复、环境清洗与孤儿暂停；<br>④ 落地 `CrossContractVerifier`（6 项）、词法 `RustCodeAuditor`、升级 `SandboxCodeAuditor`、`RustPluginArchetypes`、锁 HTML 仅修 Rust 与 `samplePayloads` 实景离屏门禁 | `macos/Sources/`、`tools/sd-plugin-sdk/` |
| **`smartdesktop-canvas-dev`** | 扩展 `sandboxDocument.ts` 与 `SandboxWidgetHost.tsx` 支持 `window.SmartDesktop.plugin.{invoke, getConfig, onConfigChange}`；实现桌面骨架锻造卡、Mock 预览授权门禁、3D Flip / 侧边 Inspector 配置表单、日志抽屉与一键诊断修复入口 | `canvas/src/` |
| **`smartdesktop-qa`** | 补齐 B1–B4 回归单测、`sd_plugin_sdk` 协议与 panic 隔离测试、NDJSON-RPC v2 双向并发/超时/v1 兼容测试、`CrossContractVerifier` 6 项正负例、词法审计器攻防测试、SQLite v4 迁移与 3 版本回滚测试，全绿通过 `./scripts/check-standards.sh`、`./scripts/test-fast.sh`、`./scripts/test-e2e-visual.sh` | `macos/Tests/`、`canvas/tests/`、`tests/` |
