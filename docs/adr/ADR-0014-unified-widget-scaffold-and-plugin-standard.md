# ADR-0014：统一小组件与 Rust 插件脚手架标准架构

- **状态**：已采纳（Accepted）
- **日期**：2027-01-02
- **决策角色**：`smartdesktop-architect`（系统架构师）
- **关联文档**：[02-architecture.md](../02-architecture.md) · [03-code-structure-and-standards.md](../03-code-structure-and-standards.md) · [06-liquid-glass-design-spec.md](../06-liquid-glass-design-spec.md) · [07-widget-scaffold-standard.md](../07-widget-scaffold-standard.md) · [ADR-0007](./ADR-0007-rust-plugin-extension-system-and-ai-compiler.md) · [ADR-0009](./ADR-0009-rust-plugin-sdk-bidirectional-rpc-and-contract-first-ai.md) · [ADR-0011](./ADR-0011-widget-appearance-system-and-blurred-backdrop-architecture.md) · [widget-scaffold.schema.json](../../shared/widget-schema/widget-scaffold.schema.json) · [widget-scaffold.fixture.json](../../shared/fixtures/widget-scaffold.fixture.json)

---

## 1. 背景与核心痛点

随着 SmartDesktop 演进为同时支持「内置 Schema 组件」「AI 生成沙箱微组件」与「双向 NDJSON-RPC v2 Rust 插件小组件」（[ADR-0009](./ADR-0009-rust-plugin-sdk-bidirectional-rpc-and-contract-first-ai.md)、[ADR-0011](./ADR-0011-widget-appearance-system-and-blurred-backdrop-architecture.md)）的开放桌面平台，两类高频生产者——**运行时 AI 生成/编辑 Agent**（`WidgetGenerationService` / `RustPluginGenerationService` / `DesktopAgentService`）与**仓库内编码 Agent 及人类开发者**——在编写小组件与 Rust 插件时暴露出五类重复性工程碎片化痛点：

1. **HTML/CSS 骨架自由发挥，易破版与视觉漂移**：尽管注入了 11 项基础原语（`.sd-btn`、`.sd-row` 等）和 `.sd-widget-root`/`.sd-scroll`，但缺少统一的头部/主体/底部/加载/错误/横幅标准槽位类，AI 每次重新发明 Flex 布局与内边距，导致溢出裁剪、按钮挤压、深浅壁纸对比度不齐或违规嵌套 `backdrop-filter`。
2. **前端交互胶水与持久化结构零散**：每个沙箱组件手写 `DOMContentLoaded`、`subscribe` 取消清理、按钮点击防重入、`storage.get()`/`set()` 裸对象与 `plugin.invoke()` 异常捕获，代码冗长且缺乏 `schemaVersion` 字段，后续结构迭代容易因旧数据形态不兼容而运行期报错。
3. **Rust 插件指令响应与 KV 存储格式不统一**：`sd_plugin_sdk` 已统一 NDJSON-RPC v2 传输帧，但业务层 `on_command` 返回值五花八门（有的返回 `{"ok": true}`、有的返回裸数组或自定义字段），`kv_set` 缺少版本号与 `updatedAt` 时间戳，且没有约定的通用 `"refresh"` 刷新指令。
4. **缺少一键脚手架与静态结构校验**：新增小组件或 Rust 插件时，需要手动拼接 manifest、HTML 槽位、SDK 脚本与单测骨架，容易漏配 `capabilities` 或违反四铁律与契约红线。
5. **双端测试写法各自为战**：Rust 插件缺乏免进程、纯内存的 `Context` 测试替身导致 `on_tick`/`on_command`/`kv` 难以秒级单测；沙箱小组件缺乏统一的 Vitest 契约测试套件来自动断言槽位合规、零二次模糊与生命周期无异常。

---

## 2. 备选方案对比与 YAGNI 权衡

| 维度 | 方案 A：仅靠 Prompt 文本规范（无 Schema / 无运行时 / 无测试底座） | 方案 B：引入重型组件框架（Web Components 编译链 + 独立 CLI 包 + 运行时 JSON Schema 验证器） | 方案 C（采纳）：契约先行轻量脚手架标准（`widget-scaffold.schema.json` + 零依赖双端微扩展 + 单脚本脚手架） |
| :--- | :--- | :--- | :--- |
| **生成一致性与校验强度** | 弱；AI 仍会漂移槽位命名与信封结构，无法静态拦截 | 强，但构建链与依赖树膨胀，拖慢离线编译与沙箱加载 | **强且零外网依赖**：`widget-scaffold.schema.json` 唯一事实源 + `./scripts/scaffold-widget.sh --validate` + `tests/contract/` 自动护航 |
| **运行时体积与性能** | 零增量 | 沙箱首帧注入体积暴涨，增加 WKWebView 内存开销 | **极简轻量**：仅在既有 `sandboxInteractiveStyles.ts`、`sandboxSdkScript.ts`、`sd_plugin_sdk` 上做纯内聚增量扩展（< 200 行级），零第三方依赖 |
| **Bridge / 数据库影响** | 零变更 | 需扩展 Bridge RPC 与 SQLite Schema | **0 新 Bridge RPC / 0 SQLite 迁移**：复用既有 `storage.set`、NDJSON-RPC v2 `kv.set`/`response` 与 `WidgetInstance.state` |
| **AI 填写成本** | 仍需生成大量样板事件绑定与状态守卫 | AI 需掌握复杂框架生命周期与编译配置 | **最小样板、只填业务**：HTML 按标准槽位填空，JS 仅写 `SmartDesktop.defineWidget({...})`，Rust 仅写 `Plugin` 四段式 |

> **YAGNI 原则落地**：不引入 React/Vue/Web Components 编译管线进入沙箱、不新建跨端 Bridge RPC、不做 SQLite 表迁移、不造通用插件包管理器；全部能力收敛在 1 份 Schema 契约 + 5 个精准小模块增量 + 1 份速查手册中。

---

## 3. 五大支柱架构决策

### 3.1 支柱一：统一 Liquid Glass 布局槽位与状态区规范

在 `shared/widget-schema/widget-scaffold.schema.json` 中固化 **15 个闭环标准槽位类**（`WidgetScaffoldSlotClass`），并由 `canvas/src/widgets/sandbox/sandboxInteractiveStyles.ts` 统一注入样式，**强制声明 `backdrop-filter: none; -webkit-backdrop-filter: none`** 以死守单层模糊 GPU 红线：

- **三段式骨架**：`.sd-widget-root`（全高 Flex 纵向容器，承载 `overflow: hidden`）下严格划分：
  - 顶栏 `.sd-w-header`：左侧 `.sd-w-title-group`（`.sd-w-title` + 可选 `.sd-w-subtitle`），右侧 `.sd-w-status`（实时状态胶囊/指示灯）与紧凑图标按钮；
  - 主体 `.sd-w-body`（`flex: 1 1 auto; min-height: 0`）：内部承载 `.sd-w-section` 分组块或 `.sd-scroll` 内部滚动列表；
  - 底栏 `.sd-w-footer`：固定贴底元数据与 `.sd-w-actions` 按钮操作条。
- **四类标准反馈槽位**：`.sd-w-loading`（加载态骨架/提示）、`.sd-w-error`（可恢复错误卡片）、`.sd-w-banner`（轻量顶部提示/告警横幅）、`.sd-empty`（标准空态占位）。
- **视觉继承保证**：所有槽位全部消费 `--sd-*` 语义 Token，自动响应 `data-appearance`、`data-card-ink`、`data-has-backdrop`、`data-density`、`data-reduced-transparency` 与 `data-reduced-motion`，杜绝硬编码实色与自定义容器阴影。

### 3.2 支柱二：统一前端 `SmartDesktop.defineWidget` 运行时与版本化存储信封

在 `canvas/src/widgets/sandbox/sandboxSdkScript.ts` 注入的冻结全局对象 `window.SmartDesktop` 上增量扩展以下三组极简原语（100% 保留原有 `subscribe` / `storage.get` / `storage.set` / `action` / `plugin.*`）：

1. **声明式生命周期 `SmartDesktop.defineWidget(spec)`**：
   - 统一托管 `storageSchemaVersion`、`defaultState`、`topics`、`onInit(ctx)`、`onSignal(topic, data, ctx)`、`onConfigChange(cfg, ctx)`、`onCommandSuccess(cmd, res, ctx)` 与 `render(ctx)`；
   - 自动在 `DOMContentLoaded` 后恢复版本化持久化状态、订阅 `topics`、缓存最新信号、注册统一事件委派，并自动包裹异常上报至既有 `sd:sandbox:health` 探针与 `.sd-w-error` 展示区；
   - 通过注入 `ctx.invoke(command, params, opts)` 提供带按钮防抖/禁用态与统一错误提示的插件调用包装。
2. **声明式事件委派与安全 UI 辅助 `SmartDesktop.ui`**：
   - 自动拦截容器内带 `data-sd-command="<cmd>"`（可选 `data-sd-params='<json>'`）与 `data-sd-action="<actionType>"` 的按钮点击，按能力白名单透传至 `plugin.invoke` 或 `action`，自动维护 `aria-busy` / `disabled` 防重入态；
   - 提供零依赖安全 DOM 构造与状态切换工具（`SmartDesktop.ui.setText` / `setState` / `showBanner` / `renderEmpty` / `escapeHtml`），杜绝手拼未转义 HTML 导致的 XSS 或运行期空指针。
3. **版本化存储信封 `SmartDesktop.storage.getEnvelope(schemaVersion, fallback)` / `setEnvelope(schemaVersion, data)`**：
   - 按 `WidgetStorageEnvelope` 契约读写：
     ```json
     { "schemaVersion": 1, "data": {}, "updatedAt": 1798516800000 }
     ```
   - 当底层 `state` 为空、非信封旧格式或 `schemaVersion` 不匹配时，自动按 `fallback` 安全回退（可选调用 `migrate(prevData, prevVersion)`），彻底消除历史数据升级崩溃。

### 3.3 支柱三：统一 Rust `sd_plugin_sdk` 脚手架与 KV/指令响应信封

在 `tools/sd-plugin-sdk/src/lib.rs` 保持零第三方依赖与纯 `std` 的前提下，增量提供 3 个契约级辅助方法，使所有 Rust 插件呈现统一的「四段式结构」：

1. **标准 `Plugin` 四段式约定**：`init`（读取配置与恢复 KV 信封）→ `on_tick`（采样并推送 camelCase 信号对象）→ `on_command`（强制支持保留指令 `"refresh"`，其余按白名单分发并返回标准成功信封）→ `on_config_change`（热更新内存参数并立即触发一次采样）。
2. **统一指令成功响应信封 `ctx.ok_response(data: Option<JsonValue>) -> JsonValue`**：
   - 严格生成符合 `PluginCommandSuccessEnvelope` 的 JSON 对象：
     - 带载荷：`{ "ok": true, "data": { ... }, "updatedAt": <TimestampMs> }`
     - 纯确认（`None`）：`{ "ok": true, "updatedAt": <TimestampMs> }`
   - 错误分支继续统一返回 `Err(PluginError::...)`，由既有 NDJSON-RPC v2 框架映射至 `BridgeErrorCode`（如 `INVALID_PARAMS`、`PLUGIN_COMMAND_FAILED`）。
3. **统一版本化 KV 信封 `ctx.kv_get_envelope(key, expected_version)` / `ctx.kv_set_envelope(key, schema_version, data)`**：
   - 严格读写符合 `PluginKVEnvelope` 的对象 `{ "schemaVersion": <u32>=1, "data": <any>, "updatedAt": <TimestampMs> }`；
   - 复用既有 `kv.set` 帧与 64 KB 配额守卫，无新增宿主协议帧。
4. **信号载荷命名铁律**：所有 `ctx.emit("plugin.<pluginId>.<metric>", json!({ ... }))` 推送的顶层对象键名强制采用 **camelCase**，时间戳统一为 Unix 毫秒整数 `TimestampMs`（`ctx.now_ms()`），做到跨 Rust → Swift → Web 零字段重命名映射。

### 3.4 支柱四：统一 CLI 脚手架生成与静态校验工具

由 `smartdesktop-infra-dev` 在 `scripts/scaffold-widget.sh` 提供统一工程脚本（不引入重型 Node 全局依赖）：

- **生成模式**：`./scripts/scaffold-widget.sh --kind sandbox|rust-plugin|schema --id <id> --title "<title>" [--size S|M|L|XL] [--out <dir>]`
  - 一次性产出符合 `widget-scaffold.schema.json` 的清单文件（`scaffold.json`）、标准槽位 HTML/TSX、使用 `defineWidget` / `sd_plugin_sdk` 的业务模板与双端测试骨架，开发者与编码 Agent 仅需填入核心功能代码。
- **静态校验模式**：`./scripts/scaffold-widget.sh --validate <path>`
  - 校验 `scaffold.json` 严格通过 `widget-scaffold.schema.json`；
  - 核验 HTML 槽位仅使用标准类且不含嵌套 `backdrop-filter`、Rust 代码符合四段式与 `"refresh"` 约定、且满足仓库代码规范四铁律。

### 3.5 支柱五：统一双端测试格式

1. **Rust 插件测试底座（`sd_plugin_sdk::testing::TestContext`）**：
   - 在 `tools/sd-plugin-sdk/src/lib.rs` 中提供纯内存 `testing::TestContext`（零子进程、零真实 stdin/stdout I/O），支持注入 `config` 与初始 `kv`、固定/推进模拟时钟 `now_ms`、捕获 `emitted_signals()` / `kv_entries()` / `logs()`；
   - 所有 Rust 插件遵循统一的 `#[cfg(test)] mod tests` 格式，必测 4 项基线：`init` 初始化、`on_tick` 推送合法 camelCase 信号、`on_command("refresh", ...)` 返回合法 `PluginCommandSuccessEnvelope`、KV 信封读写与未知命令报错。
2. **前端沙箱契约测试助手（`describeSandboxWidgetContract`）**：
   - 在 `canvas/tests/` 测试基础设施层提供统一的 Vitest 辅助函数 `describeSandboxWidgetContract(options)`；
   - 自动挂载沙箱文档并断言：存在 `.sd-widget-root` 与声明的标准槽位类、无嵌套 `backdrop-filter`、`defineWidget` 初始化零未捕获错误、信号注入后 UI 正常更新、`storage.setEnvelope` 输出合法 `WidgetStorageEnvelope`、以及 `data-sd-command` 按钮正确派发带防重入态的 `plugin.invoke`。

---

## 4. 7 步端到端数据流闭环核查

严格按工程铁律核查「统一脚手架小组件 + Rust 插件」完整数据链路，确认**零断链、零死字段、零单位错配、零多余中转映射**：

| 阶段 | 责任模块 | 流转数据与契约约束 | 闭环核验要点 |
| :---: | :--- | :--- | :--- |
| **1. 触发** | 用户交互 / 定时器 / AI Agent | `data-sd-command` 点击、插件 `intervalMs` 定时 tick、或 CLI/AI 按 `WidgetScaffoldSpec` 生成 | 触发源清晰；保留指令名 `"refresh"` 贯穿全链 |
| **2. 采集/输入** | Rust 插件 (`sd_plugin_sdk`) / 沙箱表单 | `on_tick` 采集系统/本地只读数据；前端读取用户输入或按钮 `data-sd-params` | 只读采样；不绕过 `RustCodeAuditor` 安全红线 |
| **3. `shared/` 契约** | `widget-scaffold.schema.json` + `capabilities.schema.json` + `bridge-envelope.schema.json` | `WidgetScaffoldSpec`、`WidgetStorageEnvelope`、`PluginKVEnvelope`、`PluginCommandSuccessEnvelope`、`TimestampMs` | 全部跨文件 `$ref` 可被 `schema_validator.py` 唯一解析，无重复定义 |
| **4. 核心处理/存储** | `RustPluginHost` + `ContextStore` (SQLite) | 插件 `kv_set_envelope` → 宿主 `kv.json`（≤ 64 KB）；前端 `storage.setEnvelope` → `widgets.state` JSON | 复用既有存储层，零新表、零新 RPC；统一 `schemaVersion` + `updatedAt` (ms) |
| **5. Bridge 同步** | `MessageRouter` ↔ `SandboxWidgetHost` | 信号保持原始 `plugin.<pluginId>.<metric>` 与 camelCase 键名；命令响应原样回传 `PluginCommandSuccessEnvelope` | 零字段重命名、零秒/毫秒单位换算 |
| **6. 画布渲染** | 沙箱 `SmartDesktop.defineWidget` + 标准 CSS 槽位 | `onSignal` 驱动 `.sd-w-body` / `.sd-w-status` 渲染；异常自动回退 `.sd-w-error`；空数据渲染 `.sd-empty` | 15 个槽位类强制 `backdrop-filter: none`，自动联动主题与无障碍 |
| **7. 用户反馈/状态回写** | 按钮忙态 / 横幅 / 持久化信封 | `ctx.invoke` 完成后清除忙态、刷新状态胶囊或展示 `.sd-w-banner`；用户偏好通过 `storage.setEnvelope` 落库 | 崩溃或重启画布后按 `schemaVersion` 无损还原状态 |

---

## 5. 反过度架构（YAGNI）与单一信任边界说明

### 5.1 严守 YAGNI 红线
- **不造独立运行时框架**：`SmartDesktop.defineWidget` 与 `SmartDesktop.ui` 仅是注入脚本内的轻量工具函数集，不引入虚拟 DOM、状态机库或模块打包器。
- **不造冗余 Bridge 方法**：所有信封均封装在既有 `widgets.state`（`storage.set`）、`PluginKV`（`kv.set`）与 `plugin.invoke` 响应 `data` 字段内，不膨胀 `methods.schema.json` 或 `events.schema.json`。
- **不造无实现抽象**：`sd_plugin_sdk::testing::TestContext` 仅复用既有 `Context` 数据结构通过构造器切为内存捕获模式，不额外拆分两套平行 `ContextTrait`。

### 5.2 单一信任边界原则（4 入口各验一次）
1. **LLM / 脚手架生成入口**：`RustPluginGenerationService` / `WidgetGenerationService` 与 `./scripts/scaffold-widget.sh --validate` 校验 `WidgetScaffoldSpec`、标准槽位与代码审计红线。
2. **Native Bridge 入口**：`MessageRouter` 按既有白名单校验 `plugin.invoke` 命令名、参数与 `storage.set` 体积上限。
3. **Collector / Storage 入口**：`RustPluginProcessRunner` 校验 NDJSON-RPC v2 帧格式与 64 KB 配额；`Context::kv_get_envelope` 在读出边界检查 `schemaVersion` 一次。
4. **Web Bridge / Sandbox `postMessage` 入口**：`SandboxWidgetHost` 校验 `channelToken` 与能力白名单；`SmartDesktop.storage.getEnvelope` 在读取边界校验一次信封版本，通过后组件内部直接使用强类型状态，**严禁在渲染循环内重复做防御性判空或正则校验**。

---

## 6. 100% 向后兼容策略

1. **存量沙箱组件零破坏**：不调用 `SmartDesktop.defineWidget`、仍直接使用 `SmartDesktop.subscribe` / `storage.get` / `storage.set` / `plugin.invoke` 的历史小组件与预设（`.sdpreset`）100% 原样运行；新注入的 `.sd-w-*` 样式仅作用于显式声明对应类名的元素，零全局样式污染。
2. **存量存储平滑兼容**：当旧组件或迁移中的组件首次调用 `storage.getEnvelope(1, defaultData)` 遇到非信封裸对象时，返回 `defaultData`（或将旧裸对象交由可选 `migrate` 回调升级），不会抛出异常或丢失既有写入能力。
3. **存量 Rust 插件零破坏**：原有 `sd_plugin_sdk` v2 插件（未使用 `ok_response` 或 `kv_*_envelope`）与 v1 只读插件均可不经重编直接运行；新生成的插件与更新后的 Prompt 模板默认采用本标准。
4. **Schema 契约零破坏**：`widget-scaffold.schema.json` 为纯新增独立契约文件，仅以只读 `$ref` 引用 `bridge-envelope.schema.json`、`widget-spec.schema.json` 与 `capabilities.schema.json`，不改动任何既有必填字段或枚举值。
