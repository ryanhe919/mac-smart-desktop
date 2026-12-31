# ADR-0012：对话窗口实时思考流、步进执行轨迹与全格式 LLM/CLI 协议扩展

- **状态**：已采纳（Accepted）
- **日期**：2026-12-31
- **决策角色**：`smartdesktop-architect`（系统架构师）
- **关联文档**：[01-product-design.md](../01-product-design.md) · [02-architecture.md](../02-architecture.md) · [03-code-structure-and-standards.md](../03-code-structure-and-standards.md) · [06-liquid-glass-design-spec.md](../06-liquid-glass-design-spec.md) · [ADR-0002](./ADR-0002-subscription-cli-and-local-llm-providers.md) · [ADR-0004](./ADR-0004-conversational-desktop-agent-and-tool-calling.md) · [ADR-0008](./ADR-0008-creative-agent-intelligence-and-memory.md) · [ADR-0009](./ADR-0009-rust-plugin-sdk-bidirectional-rpc-and-contract-first-ai.md) · [ADR-0010](./ADR-0010-embedded-rust-toolchain-and-dual-track-distribution.md) · [ADR-0011](./ADR-0011-widget-appearance-system-and-blurred-backdrop-architecture.md)

---

## 1. 背景与核心问题

在 [ADR-0004](./ADR-0004-conversational-desktop-agent-and-tool-calling.md)、[ADR-0008](./ADR-0008-creative-agent-intelligence-and-memory.md) 及 v0.4.0 基线（[ADR-0009](./ADR-0009-rust-plugin-sdk-bidirectional-rpc-and-contract-first-ai.md) Rust 插件 SDK v2、[ADR-0010](./ADR-0010-embedded-rust-toolchain-and-dual-track-distribution.md) 双轨内置工具链与 WasmKit `wasm32-wasip1` 双模沙箱、[ADR-0011](./ADR-0011-widget-appearance-system-and-blurred-backdrop-architecture.md) 组件外观工作室与模糊底图）落地后，`DesktopAgentService` 已具备 **16 个正交原子工具**编排（含 `save_user_preference` 与 `style_widget`）、三轮带实图精修与 85+/80 严格视觉准入闭环，单轮复杂任务可能跨越数步推理与数十秒的离屏渲染/精修、氛围底图生图或 Rust/WASI 插件编译。但当前对话体验与底层通道能力仍存在三类突出短板：

1. **执行黑盒与完成态轨迹缺失**：
   - `assistant.progress` 仅支持粗粒度阶段切换（`thinking` / `tool_running` / `tool_done` 等），用户在模型深度推理或长耗时工具（沙箱生成、48px 离屏审校评分、第 2–3 轮看图精修、`style_widget` 氛围底图生图、Rust/WASM 插件编译）期间只能看到静态占位文案，无法实时感知模型当前在思考什么、执行到哪一子步骤；
   - 轮次完成后，`AssistantSendMessageResult` 仅返回扁平的 `toolCalls`，丢失了按时间线组织的步骤标题、每步完整思考摘要、子步骤日志与单步耗时，用户无法事后折叠回看「AI 为什么这么做」。
2. **协议与流式思考提取覆盖不全**：
   - 现有 `LLMProvider` 仅提供非流式 `complete(_:)`，无法边推理边产出思考片段；
   - `LocalLLMProtocol` 仅支持 `ollama` 与 `openai_compatible`（`/v1/chat/completions`）两种 HTTP 协议，尚未原生覆盖主流的 **OpenAI Responses API（`/v1/responses`）** 与 **Anthropic Messages API（`/v1/messages`）**，也未统一适配 7 类常用模型接口与 CLI 的流式推理事件及降级兼容。
3. **推理内容隐私脱敏边界亟需显式锁死**：
   - 模型的原生思考链（chain-of-thought / reasoning summary / `<think>` 块）可能复述本机工作区路径、敏感域名或凭据片段；若未经统一脱敏直接推送到前端 WebView 或持久化进对话历史，将破坏既有隐私隔离承诺。

---

## 2. 备选方案对比与 YAGNI 权衡

| 维度 | 方案 A：新增独立流式通道与独立 Trace RPC/表 | 方案 B：仅在前端拼接临时进度日志，不扩契约与流式通道 | 方案 C（采纳）：最小向后兼容协议增量 + 四通道固定/本地四协议流式统一 |
| :--- | :--- | :--- | :--- |
| **跨端协议复杂度（YAGNI）** | 新增 `assistant.thinkingStream` 事件、`assistant.getTurnTrace` RPC 及 SQLite `turn_traces` 表，双端状态同步复杂 | 零协议变更，但无法推送实时推理流，轮次结束后思考与子步骤日志立即丢失 | **零新增 RPC / 零新增事件主题 / 零死字段**：在 v0.4.0 既有 26 RPC 与 9 事件主题上，仅向 `AssistantProgressPhase` 追加 `"thinking_delta"`、向 `AssistantProgressPayload` 追加可选 `thinking`，向 `AssistantSendMessageResult` 追加可选 `steps: AssistantExecutionStep[]`；不增加多余 `detail` 字段（`thinking` + 既有 `message`/`stepIndex`/`tool`/`callId`/`phase` 已 100% 闭合） |
| **通道配置模型** | 将 `AIProviderChoice` 拆分为 7+ 个顶层通道，破坏已有设置持久化与 UI 架构 | 仅改造 Gemini，忽略本地代理、Anthropic 兼容端点与 CLI | **保持 `AIProviderChoice` 4 固定通道不变**（`antigravity` / `codex` / `local` / `gemini`），仅将 `LocalLLMProtocol` 扩展为 4 项（`ollama` / `openai_compatible` / `openai_responses` / `anthropic_compatible`），存量配置 100% 兼容 |
| **长耗时工具可观测性** | 为每个工具单独定义事件结构 | 工具运行中全程无反馈 | 复用 `assistant.progress(phase: .toolRunning, stepIndex, tool, callId, message)` 推送子步骤实时日志，同时汇聚写入对应 `AssistantExecutionStep.logs`（≤ 20 条） |

---

## 3. 架构决策

### 3.1 跨端协议契约增量（Contract-First · 100% 向后兼容）

1. **`shared/protocol/events.schema.json`**：
   - `$defs.AssistantProgressPhase.enum` 在 `"thinking"` 后新增 `"thinking_delta"`（共 8 项枚举：`thinking`、`thinking_delta`、`tool_running`、`tool_done`、`tool_skipped`、`tool_error`、`ready`、`error`），专门用于实时推送流式思考/推理片段或步骤决策思考文本；
   - `$defs.AssistantProgressPayload.properties` 新增**可选**字段（**不加入 `required`**，保留 `additionalProperties: false`）：
     - `thinking`：`{ "type": "string", "minLength": 1, "maxLength": 4000 }`，承载经 `PrivacyRedactor` 脱敏后的推理增量或步骤思考文本；
   - 完整保留 v0.4.0 的全部 16 项 `AssistantToolName`（含 `save_user_preference` 与 `style_widget`）及 Stage 4 插件双模引擎契约（`PluginExecutionEngine`、`RustToolchainStatus.source`/`diagnostic`/`wasmTargetAvailable`、`RustPluginSummary.executionEngine` 等）；
   - **零死字段审查**：明确**不新增** `detail` 字段；流式思考由 `thinking` 承载，工具开始/长耗时子步骤进度日志（如「沙箱代码生成中」「第 2 轮离屏审校 88 分」）/终态摘要统一复用既有 `message`（`1..200`）与 `stepIndex`/`tool`/`callId`/`phase`，无任何冗余占位字段。
2. **`shared/protocol/methods.schema.json`**：
   - 完整保留 v0.4.0 全部 26 个 RPC（含 Stage 4 插件命令/配置/日志/回滚与外观工作室 `widget.updateAppearance`/`widget.pickBackdropAsset`）；
   - 新增 `$defs.AssistantExecutionStep`（`additionalProperties: false`）：
     - `required`：`["stepIndex", "status", "toolCalls"]`
     - `stepIndex`：`integer`（`0..20`），与 `AssistantProgressPayload.stepIndex` 范围一致
     - `title`（可选）：`string`（`1..200`），本步简明标题/意图摘要
     - `thinking`（可选）：`string`（`1..4000`），脱敏后的本步完整思考/推理文本
     - `status`：`enum ["completed", "skipped_locked", "failed"]`，与 `AssistantToolCallSummary.status` 完全一致
     - `durationMs`（可选）：`integer`（`0..600000`），本步执行耗时（单位：毫秒）
     - `toolCalls`：`AssistantToolCallSummary[]`（通过 `$ref: "#/$defs/AssistantToolCallSummary"` 复用，间接 `$ref` 唯一真源 `AssistantToolName`，覆盖全部 16 工具含 `style_widget`）
     - `logs`（可选）：`string[]`（`maxItems: 20`，单项 `1..200`），记录本步长耗时工具执行期间产生的子步骤进度日志
   - `$defs.AssistantSendMessageResult.properties` 新增**可选**字段（**不加入 `required`**，保留 `additionalProperties: false`）：
     - `steps`：`{ "type": "array", "maxItems": 20, "items": { "$ref": "#/$defs/AssistantExecutionStep" } }`，按时间顺序保存本轮每步思考与执行轨迹。
3. **`shared/fixtures/desktop-snapshot.fixture.json`**：无需变更（`StateSnapshot` 结构零变动）。

---

### 3.2 全部 7 类常用模型接口与 CLI 格式流式思考解析方案

在 `SmartDesktopLLM` 中为 `LLMProvider` 与底层传输层补充可选流式事件回调（`onThinkingDelta: (@Sendable (String) async -> Void)?`，默认缺省时回退非流式 `complete`，确保单测桩与现有调用点零破坏），并在单一 LLM 入口边界一次性完成流式解析、正文与思考分离以及旧版本兼容降级：

| # | 通道 / 接口格式 | 端点与调用形态 | 流式思考 / 推理提取规则 | 非流式与旧版降级策略 |
| :-: | :--- | :--- | :--- | :--- |
| **1** | **Antigravity CLI** | `agy --output-format stream-json --json-schema <schema> --disable-slash-commands --sandbox --print <prompt>` | 逐行消费 `stdout` NDJSON 事件，提取思考/推理片段事件（如 thinking/reasoning delta）实时回调 `onThinkingDelta`，并从终态结果帧提取 `structured_output` / 正文 | 当旧版 CLI 不支持 `stream-json` 参数报错时，自动无缝回退既有 `--output-format json` 单帧封包解析，隔离参数（`--sandbox` / `--disable-slash-commands` / 独立空临时目录）零放松 |
| **2** | **Codex CLI** | `codex exec -C <emptyTempDir> --ephemeral --skip-git-repo-check -s read-only --json --reasoning-summary auto --output-schema <file> -o <file> <prompt>` | 逐行消费 `stdout` JSONL 事件流，实时提取 reasoning summary / item 推理增量回调 `onThinkingDelta`，并从终态事件或 `-o <file>` 读取最终结构化 JSON | 若本机旧版 Codex CLI 不识别 `--reasoning-summary`（或缺少某隔离标志），按退出错误自动剔除不兼容选项回退至基础 `--json` 或非流式 `-o <file>` 模式，同时严守 `-s read-only` 零写仓库 |
| **3** | **Ollama Native API** | `POST /api/chat`（`stream: true` NDJSON；非流式 `stream: false` JSON） | 逐行解析 NDJSON 帧：优先提取原生 `message.thinking` 字段推送思考流；同时内置流式 `<think>...</think>` 标签状态机，自动剥离混入 `message.content` 中的思考标签内容（兼容 DeepSeek-R1 / QwQ / Qwen3 等模型），仅保留纯净正文参与 JSON 解码 | 流式连接或分帧异常时兼容解析非流式 JSON 响应，同样支持 `message.thinking` + `<think>` 标签分离 |
| **4** | **OpenAI Chat Completions** (`openai_compatible`) | `POST /v1/chat/completions`（`stream: true` SSE `data: {...}` / `[DONE]`；非流式 JSON） | 逐帧解析 SSE `choices[0].delta`：按统一优先级兼容全部主流推理方言字段——`reasoning_content`（DeepSeek/SiliconFlow/vLLM）、`reasoning`（OpenRouter/LM Studio）、`reasoning_details`（对象/数组摘要项）、`thinking`；叠加流式 `<think>...</think>` 标签剥离状态机，严格避免思考文本污染正文 JSON | 兼容非流式 `choices[0].message` 中上述 4 类字段与 `<think>` 标签分离 |
| **5** | **OpenAI Responses API** (`openai_responses`) | `POST /v1/responses`（`stream: true` SSE；非流式 JSON） | 监听标准 SSE 事件类型：`response.reasoning_summary_text.delta` 与 `response.reasoning_text.delta` 实时推送思考流；`response.output_text.delta` 汇聚正文；`response.completed` 校验终态完整性 | 非流式 JSON 响应中，遍历 `output[]` 数组：提取 `type == "reasoning"` 项的 `summary[]` / `content[]` 文本作为思考内容，提取 `type == "message"` 项的 `output_text` 作为正文 |
| **6** | **Anthropic Messages API** (`anthropic_compatible`) | `POST /v1/messages`（`stream: true` SSE；非流式 JSON，支持本地兼容网关/代理的 `anthropic-version` 与可选凭据头） | 监听 SSE `content_block_delta` 事件：`delta.type == "thinking_delta"`（取 `delta.thinking`）实时推送思考流，`delta.type == "text_delta"`（取 `delta.text`）汇聚正文；同时识别 `content_block_start` 中 `type == "thinking"` 块边界 | 非流式 JSON 响应中遍历 `content[]`：分离 `type == "thinking"`（取 `thinking` 字段）与 `type == "text"`（取 `text` 字段），零串扰 |
| **7** | **Google Gemini API** | `POST /v1beta/models/{model}:streamGenerateContent?alt=sse`（附 `generationConfig.thinkingConfig.includeThoughts = true`）与 `:generateContent` | 逐帧解析 SSE `candidates[0].content.parts[]`：**严格按 `part.thought == true` 分离**——`thought == true` 的 `part.text` 仅路由至思考流，`thought != true` 的 `part.text` 仅路由至结构化正文，确保 Structured Outputs JSON 绝对纯净 | 若目标模型不支持 `thinkingConfig` 导致 HTTP `400` 响应，自动剔除 `thinkingConfig` 重试一次并静默降级；同时兼容非流式 `:generateContent` 的同规则 `part.thought` 分离 |

---

### 3.3 `LocalLLMProtocol` 四协议扩展与 `AIProviderChoice` 四通道稳定不变

- **保持 `AIProviderChoice` 4 固定通道不变**：`antigravity`、`codex`、`local`、`gemini` 四个顶层枚举值、存储键与设置页四通道骨架保持 100% 稳定，避免概念膨胀。
- **扩展 `LocalLLMProtocol` 为 4 项**（位于 `macos/Sources/SmartDesktopCore/Storage/AIProviderPreferences.swift`）：
  1. `ollama`（rawValue: `"ollama"`）— Ollama 原生 `/api/chat`（NDJSON）
  2. `openai_compatible`（rawValue: `"openai_compatible"`）— OpenAI Chat Completions `/v1/chat/completions`（SSE/JSON，兼容 LM Studio / MLX-LM / vLLM / DeepSeek / OpenRouter 等）
  3. `openai_responses`（rawValue: `"openai_responses"`）— OpenAI Responses API `/v1/responses`（SSE/JSON）
  4. `anthropic_compatible`（rawValue: `"anthropic_compatible"`）— Anthropic Messages API `/v1/messages`（SSE/JSON，兼容本地 Claude 兼容代理、LiteLLM、Ollama Anthropic 端点等）
- **向后兼容**：既有持久化偏好中的 `"ollama"` 与 `"openai_compatible"` 100% 原样解码，未知历史值安全回退 `.ollama`；可选本地网关/代理 API Key 延续 macOS Keychain 隔离策略，绝不落盘明文、绝不进入 WebView。

---

### 3.4 隐私脱敏边界、推送节流与步进轨迹汇聚规则

1. **硬隐私脱敏边界（`SmartDesktopLLM` 出口唯一防线）**：
   - 无论来源是 CLI 流式事件、HTTP SSE 思考字段、`<think>` 标签内容还是 Agent 结构化步骤返回的 `thoughtSummary`，**所有思考文本在离开 `SmartDesktopLLM` 模块之前必须统一经 `PrivacyRedactor.redactText` 脱敏**（屏蔽用户主目录绝对路径、密钥/Token 模式与隐私黑名单域名）；
   - 脱敏并修剪后若为空字符串则静默丢弃（严禁发送空字符串触发 `minLength: 1` 违约）；超过 `4000` 字符时按安全截断策略保留有效尾部/摘要。
2. **思考流节流与步骤生命周期汇聚（`DesktopAgentService`）**：
   - **节流合批**：模型高频吐出逐 token 思考片段时，在 `DesktopAgentService` 内部按轻量时间窗口（建议 `80ms–120ms`）或换行边界合并缓冲后再调用 `onProgress` 推送 `assistant.progress(phase: .thinkingDelta, thinking: chunk)`，避免高频 `evaluateJavaScript` 阻塞主线程与 WebView 渲染帧；
   - **子步骤进度日志透传**：长耗时工具执行器（`design_widget`、`beautify_or_edit_widget`、`arrange_desktop_layout`、`design_rust_plugin_widget`、`generate_and_apply_wallpaper`、`style_widget`）通过进度回调发送简洁中文子步骤日志（≤ 200 字，如「正在生成 Liquid Glass 沙箱代码…」「第 1 轮离屏审校 76 分，发现文字溢出，启动看图精修…」「第 2 轮离屏审校 89 分，达标准入」），实时经 `assistant.progress(phase: .toolRunning, stepIndex, tool, callId, message)` 推送前端，同时去重追加到当前步 `AssistantExecutionStep.logs`（上限 20 条）；
   - **单步轨迹持久化**：每步结束时计算 `durationMs`（`max(0, min(600_000, endMs - startMs))`），汇总本步 `stepIndex`、`title`、脱敏完整 `thinking`（优先融合原生流式思考与步骤 `thoughtSummary`，上限 4000 字）、`status`、`toolCalls` 与 `logs`，构建 `AssistantExecutionStep` 列表随 `AssistantSendMessageResult.steps` 返回（上限 20 步）。
3. **前端实时流式展示、完成态保留与撤销一致性（Canvas）**：
   - **单一入站信任边界**：`canvas/src/bridge/assistantValidators.ts` 一次性校验 `thinking_delta`、`thinking`（`1..4000`）、`AssistantExecutionStep` 与 `steps`（`≤ 20`）；
   - **运行期实时流式视图**：接收 `assistant.progress` 时按 `stepIndex` 增量归组渲染——`thinking_delta` 增量拼接至当前步思考面板，`tool_running` / `tool_done` / `tool_skipped` / `tool_error` 实时更新工具徽章与子步骤日志时间线，遵守 Apple Liquid Glass 材质规范（内层玻璃面板强制 `backdrop-filter: none` 恪守单层模糊红线，耗时采用 `SF Mono` + `tabular-nums`）；
   - **完成态保留与交互折叠**：收到 `AssistantSendMessageResult` 后，将权威 `result.steps` 绑定至该条助手回复消息持久化展示（默认在完成态提供紧凑可折叠摘要条如「已完成 N 步 · 耗时 Xs」，用户可随时展开查看每步思考、子步骤日志与工具结果）；若旧端或简单回复省略 `steps`，平滑兼容退化为既有 `toolCalls` 展示；
   - **撤销一致性**：执行 `assistant.undoTurn` 时，原子回滚桌面组件、外观与壁纸快照并更新对话区撤销状态标记，不破坏已完成消息的可折叠执行轨迹展示，也不污染后续轮次撤销栈。

---

## 4. 完整 7 步端到端数据流闭环核查

| 步骤 | 环节 | 关键模块 / 契约 / 边界不变量 |
| :--- | :--- | :--- |
| **1. 触发** | 用户在对话面板发送指令或点击创意提案胶囊，前端发起 `assistant.sendMessage` 并初始化本轮运行中步骤时间线 | `AssistantSendMessageParams`；信任边界 1：`BridgeRouter` 一次性解码 |
| **2. 流式 LLM/CLI 采集** | `LLMGateway` 调度当前固定单选通道（Antigravity CLI / Codex CLI / Local 4 协议 / Gemini SSE），按 7 类格式流式解析推理片段与正文，不支持流式或旧参数时自动回退非流式 | `LLMProvider` 流式思考回调；信任边界 2：各 Provider 单一解析入口，严格隔离 `thought` 与正文 JSON |
| **3. `shared/protocol` 契约** | `events.schema.json` 规范 `AssistantProgressPhase`（含 `"thinking_delta"`，共 8 项）、16 项 `AssistantToolName`（含 `style_widget`）与可选 `thinking(1..4000)`；`methods.schema.json` 规范 `AssistantExecutionStep` 与可选 `steps(≤20)` | 100% 向后兼容；`additionalProperties: false`；零死字段（无 `detail`）；统一毫秒单位 `durationMs` |
| **4. 脱敏、节流与步进持久化** | 所有原生思考片段与 `thoughtSummary` 在离开 `SmartDesktopLLM` 前统一经 `PrivacyRedactor` 脱敏；`DesktopAgentService` 节流合批推送思考增量，收集工具子步骤日志、单步 `durationMs` 与 `toolCalls` 组装为 `AssistantExecutionStep[]` | 硬安全边界：零未脱敏推理文本越出 `SmartDesktopLLM`；`stepIndex` `0..20`、`logs` `≤20` |
| **5. Bridge 双通道同步** | `BridgeRouter` 在执行期间实时推送 `assistant.progress`（`thinking` / `thinking_delta` / `tool_running` 子步骤日志 / `tool_done` 等），轮次结束通过 `assistant.sendMessage` 返回含 `steps` 与权威 `StateSnapshot` 的完整响应 | 复用 v0.4.0 既有 26 RPC 与 9 事件主题，零协议面膨胀 |
| **6. Canvas 实时渲染与完成态保留** | **信任边界 3：`assistantValidators.ts`** 一次性校验入站事件与响应；`AssistantThreadPanel` 实时流式展示当前步思考与执行进度，轮次完成后切由权威 `result.steps` 持久化保留展示 | 遵循 Apple Liquid Glass 单层模糊红线与 `SF Mono` `tabular-nums` 规范 |
| **7. 交互折叠与撤销一致性** | 用户可随时展开/折叠任意已完成轮次的思考过程与每步工具日志；点击撤销触发 `assistant.undoTurn` 原子回滚桌面、外观与壁纸快照，同时保持对话记录与撤销态一致 | 零断链、零死字段、零单位错配 |

### 反腐化核查结论
- **零死字段**：新增的 `"thinking_delta"`、`AssistantProgressPayload.thinking`、`AssistantExecutionStep`（`stepIndex`、`title`、`thinking`、`status`、`durationMs`、`toolCalls`、`logs`）及 `AssistantSendMessageResult.steps` 每一项均有明确生产者、唯一入站校验与前端渲染消费点。
- **零重复枚举**：`AssistantExecutionStep.toolCalls` 复用 `#/$defs/AssistantToolCallSummary`，继续通过跨文件 `$ref` 指向 `events.schema.json#/$defs/AssistantToolName` 唯一真源（16 工具，含 `style_widget`）。
- **零单位错配**：`durationMs` 与全仓 `TimestampMs` 统一使用毫秒整数（`0..600000`）；`stepIndex` 上界 `20` 与 `steps.maxItems = 20` 严格对齐。

---

## 5. 风险与缓解措施

| 风险 | 缓解措施 |
| :--- | :--- |
| 高频流式 token 推送导致 `WKWebView.evaluateJavaScript` 洪峰卡顿 | 在 `DesktopAgentService` 内实施 `80ms–120ms` 节流合批与单次 `4000` 字符上限，前端按 `stepIndex` 增量追加避免整树重排 |
| 部分模型将 `<think>` 标签直接混入 JSON 正文导致 `AgentStepCodec` 解码失败 | Ollama 与 OpenAI Chat Completions 通道内置流式 `<think>...</think>` 状态机，Gemini 严格按 `part.thought == true` 剥离，保证交给 JSON 解码器的内容纯净无污染 |
| 旧版 `agy` / `codex` CLI 或不支持 `thinkingConfig` 的 Gemini 模型报错中断对话 | 各通道内置确定性降级：CLI 自动回退非流式参数、Gemini 遇 HTTP `400` 剔除 `thinkingConfig` 重试一次，确保永不因思考流特性阻断核心任务 |
| 模型思考内容泄露用户目录路径、Token 或敏感域名 | 强制所有思考文本与 `thoughtSummary` 在离开 `SmartDesktopLLM` 前统一经 `PrivacyRedactor.redactText` 脱敏，并由单元测试覆盖敏感样本拦截 |
| 历史单测或旧版消费者未传入可选字段 `thinking` / `steps` | `thinking` 与 `steps` 均声明为可选字段（不加入 `required`），确保现有全部契约测试与夹具 100% 向后兼容 |

---

## 6. 上下游角色衔接点

- **`smartdesktop-native-dev`**：
  - `SmartDesktopCore`：更新 `AssistantProgressPhase`（新增 `thinkingDelta = "thinking_delta"`，共 8 项）、`AssistantProgressPayload`（新增可选 `thinking: String?`）、新增 `AssistantExecutionStep` 与 `AssistantSendMessageResult.steps: [AssistantExecutionStep]?`；保持 16 项 `AssistantToolName`（含 `style_widget`）；将 `LocalLLMProtocol` 扩展为 4 项（`ollama` / `openai_compatible` / `openai_responses` / `anthropic_compatible`），保持 `AIProviderChoice` 4 固定通道不变。
  - `SmartDesktopLLM`：在 `LLMProvider` 与 `HTTPTransportProtocol` / `ProcessRunnerProtocol` 增加流式行/字节读取与思考回调支持，完整实现上述 7 类接口/CLI 的流式思考解析与兼容降级（含 `<think>` 剥离与 Gemini `400` 回退）；在 `SmartDesktopLLM` 出口强制经 `PrivacyRedactor` 脱敏所有原生推理与 `thoughtSummary`；在 `DesktopAgentService` 与长耗时工具执行器中实现思考节流推送、子步骤日志回调与每步 `AssistantExecutionStep` 汇聚持久化。
  - `SmartDesktopApp`：在 SwiftUI `SettingsView` 本地模型协议选择器补齐 4 项 `LocalLLMProtocol` 展示与连通性检查适配；`BridgeRouter` 透传扩展后的 `AssistantProgressPayload` 与 `AssistantSendMessageResult`。
- **`smartdesktop-canvas-dev`**：
  - `canvas/src/bridge/`：在 `types.ts`、`constants.ts` 与 `assistantValidators.ts` 同步 `"thinking_delta"`、`thinking`、`AssistantExecutionStep` 与可选 `steps` 的单一入站校验及 Mock 支持，同时完整保留 v0.4.0 的 16 工具（含 `style_widget`）、26 RPC 与外观/插件桥接定义。
  - `canvas/src/features/prompt-bar/`（对话线程面板与步骤渲染组件）：在严格遵守 `docs/06-liquid-glass-design-spec.md`（单层模糊红线、同心圆角、`SF Mono` + `tabular-nums`、无障碍降级）前提下，实现运行期实时思考流 + 步进工具/子步骤日志展示、完成态持久化可折叠轨迹视图，并保证与 `assistant.undoTurn` 状态一致。
- **`smartdesktop-qa`**：
  - 同步更新 `tests/contract/`：补充 `AssistantProgressPhase`（含 `"thinking_delta"`）、`AssistantProgressPayload.thinking`（正例/超 4000 字符/空串/额外字段负例）、`AssistantExecutionStep` 与 `AssistantSendMessageResult.steps`（正例/超 20 步/超 20 条 logs/非法 status/越界 durationMs/额外字段负例）及跨文件 `$ref` 闭环校验，确保与 v0.4.0 的 26 RPC / 16 工具契约 100% 兼容；
  - 补齐 7 类模型/CLI 格式流式与降级解析单测（Antigravity `stream-json`/回退、Codex `--json --reasoning-summary`/回退、Ollama `message.thinking`+`<think>`、OpenAI Chat 4 方言+`<think>`、OpenAI Responses SSE/JSON、Anthropic Messages SSE/JSON、Gemini SSE+`part.thought`+400 降级）、`PrivacyRedactor` 思考流脱敏单测、前端实时流式展示与完成态折叠回归测试，全绿通过 `./scripts/check-standards.sh`、`./scripts/test-fast.sh` 与 `./scripts/test-e2e-visual.sh`。
