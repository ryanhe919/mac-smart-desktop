# ADR-0004：对话式桌面 Agent 与 12 工具调用架构

- **状态**：已采纳（Accepted）
- **日期**：2026-12-29
- **决策角色**：`smartdesktop-architect`（系统架构师）
- **关联文档**：[01-product-design.md](../01-product-design.md) · [02-architecture.md](../02-architecture.md) · [03-code-structure-and-standards.md](../03-code-structure-and-standards.md) · [06-liquid-glass-design-spec.md](../06-liquid-glass-design-spec.md) · [ADR-0001](./ADR-0001-hybrid-swift-webview-architecture.md) · [ADR-0002](./ADR-0002-subscription-cli-and-local-llm-providers.md) · [ADR-0003](./ADR-0003-visual-verified-ai-layout-and-bento-widgets.md)

---

## 1. 背景与核心问题

在 [ADR-0003](./ADR-0003-visual-verified-ai-layout-and-bento-widgets.md) 中，我们通过复用 `widget.submitPrompt` 实现了单轮自然语言新建/微调组件与双层视觉验证 Bento 排版。随着真实桌面高频交互场景深化，单轮硬编码意图分流架构暴露出四类结构性瓶颈：

1. **无法编排多步复合指令**：当用户提出「把过期便签收起来、帮我重排桌面，再把活跃项目卡改宽并美化」这类复合请求时，二选一的静态路由无法在同一轮内按序执行感知、生命周期变更、重排与美化。
2. **缺乏多轮上下文、按需单组件看图与整轮撤销**：用户无法针对某个特定卡片先查看真实渲染图并连续多轮精调，也无法在 AI 执行多步批量改动后一键将整个桌面回滚至操作前快照。
3. **锁定组件防护缺乏跨轮确认闭环**：仅凭单轮自然语言启发式判断是否允许动锁存在误判风险；用户需要「首轮先保护已锁定组件、明确列出受影响锁定项、待显式确认后再执行」的刚性安全保障。
4. **四通道原生 Tool Calling 协议高度异构**：`AntigravityCLIProvider`（`agy`）、`CodexCLIProvider`（`codex`）、`LocalLLMProvider`（Ollama / OpenAI 兼容本地小模型）与 `GeminiAPIProvider` 并不共享统一原生 Function Calling 契约（CLI 与轻量本地模型甚至无原生 tool_calls 协议），直接做四套厂商工具协议将带来严重的维护膨胀。

---

## 2. 备选方案对比与 YAGNI 权衡

| 维度 | 方案 A：四通道分别对接厂商原生 Function Calling API | 方案 B：继续在 `widget.submitPrompt` 内堆砌正则意图分支 | 方案 C（采纳）：增量会话契约 + 统一 Structured JSON Step ReAct + 12 原子工具 |
| :--- | :--- | :--- | :--- |
| **四通道兼容性** | CLI 通道（`agy`/`codex`）无原生多轮 tool_call 回传，本地小模型工具调用不稳定 | 四通道兼容，但只能做单步静态路由 | **100% 统一兼容四通道**：复用既有 `LLMGateway` 结构化 JSON 输出与多模态附件能力，零厂商协议分叉 |
| **契约兼容性与收敛度（YAGNI）** | 需引入复杂跨端工具协议同步 | 无多轮会话 ID、无工具进度、无 `pendingConfirmation` 与 `undoTurn` | **100% 向后兼容**：保留既有 12 个 RPC（含 `widget.submitPrompt`）与 5 个事件，仅最小增量新增 3 个 `assistant.*` RPC 与 1 个 `assistant.progress` 事件 |
| **锁定安全与可撤销性** | 依赖模型自觉遵守系统提示词，存在同轮先解锁再删除的绕过风险 | 缺少跨轮状态机，难以支持二次确认与撤销栈 | **代码边界强守卫**：锁定二次确认、反同轮解锁绕过与 10 轮 `TurnCheckpoint` 撤销栈全部由 Swift 原生内核刚性执行 |
| **上下文成本与代码质量** | 主对话混入大段 HTML/CSS/JS 与多帧截图，Token 与延迟迅速膨胀 | 单次调用可控但不可编排 | **两级分工 + 截图即用即释**：主 Agent 只控编排，`design_widget`/`beautify_or_edit_widget` 委派专职生成器（含 `SandboxCodeAuditor` 自修正），截图仅存活至紧邻下一步推理结束 |

---

## 3. 架构决策

### 3.1 跨端协议增量契约（100% 向后兼容）

严格遵守 Contract-First 原则，在 `shared/protocol/` 中保持既有 **12 个 RPC 方法**（含 `widget.submitPrompt`）与 **5 个事件主题**完全不变，最小化新增对话式 Agent 契约：

1. **`shared/protocol/events.schema.json`（新增 1 个事件与 1 个单一真源枚举，共 6 个事件）**：
   - `$defs/AssistantToolName`：**12 个正交原子工具的唯一真源枚举**，由 `methods.schema.json` 通过 `$ref: "./events.schema.json#/$defs/AssistantToolName"` 引用，杜绝跨文件重复定义；
   - `$defs/AssistantProgressPhase`：`["thinking", "tool_running", "tool_done", "tool_skipped", "tool_error", "ready", "error"]`；
   - `$defs/AssistantProgressPayload`：必填且禁止额外字段（`additionalProperties: false`），包含 `sessionId`（1..128）、`turnId`（1..128）、`phase`、`stepIndex`（0..20）、`tool`（`AssistantToolName | null`）、`callId`（`string(1..64) | null`）、`message`（1..200）、`errorCode`（`BridgeErrorCode | null`）；
   - `$defs/AssistantProgressEvent`：`topic: "assistant.progress"`，加入顶层 `oneOf`。
   - *职责分离*：`assistant.progress` 承载对话 Agent 的步级/工具级实时进度；原有 `planner.status` 继续服务后台 `AutoPlanner` 与传统 `widget.submitPrompt` 快捷路径，互不干扰。

2. **`shared/protocol/methods.schema.json`（新增 3 个 RPC，共 15 个 RPC）**：
   - **`assistant.sendMessage`**：
     - `Params`：必填 `sessionId`（1..128）、`message`（1..1000）；可选 `focusedWidgetId`（1..128，当前聚焦组件上下文提示）、`confirmLockedIds`（非空唯一字符串数组，显式确认上一轮待确认锁定项）；
     - `Result`：必填 `sessionId`、`turnId`、`reply`（1..2000）、`toolCalls`（`AssistantToolCallSummary[]`，含 `callId`、`tool`、`status: completed | skipped_locked | failed`、`summary`、`affectedWidgetIds`）、`canUndo`（boolean）、`visualScore`（`0..100 | null`）、`pendingConfirmation`（`AssistantLockedConfirmation | null`，含 `operation`、`widgetIds`、`widgetTitles`、`promptText`）、`snapshot`（`$ref: StateSnapshot`）。
   - **`assistant.undoTurn`**：
     - `Params`：必填 `sessionId`，可选 `turnId`（省略时默认撤回本会话最近一次产生变更的轮次）；
     - `Result`：必填 `sessionId`、`undoneTurnId`、`reply`（1..240）、`canUndo`、`snapshot`。
   - **`assistant.resetSession`**：
     - `Params`：必填 `sessionId`；
     - `Result`：必填 `sessionId`、`cleared: true`（清空服务端对话上下文、待确认锁定态与内存撤销栈）。

---

### 3.2 12 个正交原子工具体系（`AssistantToolName`）

工具集合严格遵循**正交、原子、最小权限**设计，严禁暴露任意 Shell、文件系统或越权网络能力：

| 分组 | 工具名 | 读写属性 | 锁定二次确认守卫 | 核心职责与上下文边界 |
| :--- | :--- | :---: | :---: | :--- |
| **感知与视觉取图** | `list_widgets` | 只读 | — | 返回活跃与归档组件的轻量目录（`id`、`title`、`locked`、`grid`、`renderMode`、`sizeHint`），不含大体积 HTML/状态 |
| **感知与视觉取图** | `get_widget_detail` | 只读 | — | 按 ID 读取单个组件的 `spec` / 沙箱摘要、`capabilities`、`state` 与 `userPrompt` |
| **感知与视觉取图** | `capture_widget_snapshot` | 只读 | — | 通过 `VisualVerifying` 捕获单个目标组件的离屏裁剪样式图与单组件 DOM 体检报告 |
| **感知与视觉取图** | `capture_desktop_snapshot` | 只读 | — | 通过 `VisualVerifying` + `LayoutAestheticEvaluator` 捕获整桌样式图、5 维美学分（0..100）与全桌 DOM 体检报告 |
| **生命周期管理** | `archive_widgets` | 写 | **强制守卫** | 安全移除首选：将目标组件移入历史抽屉（可随时恢复），首轮跳过已锁定项 |
| **生命周期管理** | `restore_widgets` | 写 | — | 将历史抽屉中的指定组件恢复至桌面活跃区并自动避锁落位 |
| **生命周期管理** | `delete_widgets` | 写 | **强制守卫** | 显式永久删除目标组件（仅当用户明确要求彻底删除时调用），首轮跳过已锁定项 |
| **生命周期管理** | `set_widget_lock` | 写 | **反同轮绕过守卫** | 显式锁定或解锁目标组件；本轮解锁的组件仍受本轮移除/移动拦截约束 |
| **空间排布** | `move_resize_widgets` | 写 | **强制守卫** | 精确修改一个或多个活跃组件的 `GridRect`（校验边界、零重叠与覆盖率），首轮跳过已锁定项 |
| **空间排布** | `arrange_desktop_layout` | 写 | **强制守卫** | 复用 `AILayoutDesignService` / `LayoutSolver` + `LayoutAestheticEvaluator` 执行 Bento 全局或局部重排，首轮跳过已锁定项 |
| **设计与美化** | `design_widget` | 写（委派） | — | 内部委派专职生成器（Schema / Sandbox + `SandboxCodeAuditor` 自修正）新建组件并避锁落位 |
| **设计与美化** | `beautify_or_edit_widget` | 写（委派） | 仅改内容/样式，不越权动锁与删卡 | 内部委派专职生成器对已有组件原地美化或功能改版，保留原坐标、锁态与私有状态，必要时结合单组件视觉/DOM 体检 |

> **关键设计约束**：`archive_widgets` 始终作为用户表达「去掉/收掉/移除某个组件」时的默认首选工具；`delete_widgets` 仅用于用户显式要求「永久/彻底删除」的场景。

---

### 3.3 锁定组件严格二次确认（代码边界强制守卫）

锁定契约的安全性绝不能寄托于提示词服从，必须在 Native 工具执行边界（`LockedWidgetGuard`）以确定性代码硬性强制执行：

1. **受保护操作集合（`AssistantLockedConfirmation.operation`）**：
   - `archive`（来自 `archive_widgets`）
   - `delete`（来自 `delete_widgets`）
   - `move_resize`（来自 `move_resize_widgets`）
   - `arrange_layout`（来自 `arrange_desktop_layout`）
2. **首轮行为（默认拦截 + 部分执行）**：
   - 若某次写工具调用的目标列表包含 `locked == true` 的组件，且不在本轮已验证通过的二次确认白名单中：
     - **未锁定项**按指令正常执行，记录 `status: "completed"`；
     - **已锁定项**强制跳过，绝不执行实际变更，记录工具摘要 `status: "skipped_locked"`；
     - 将被跳过的 `{ operation, widgetIds, widgetTitles }` 持久化到会话内存状态 `awaitingLockedConfirmation`，并写入本轮 `AssistantSendMessageResult.pendingConfirmation`（附带清晰的中文 `promptText` 供前端展示一键确认按钮或文本确认提示）。
3. **次轮放行条件（双通道强校验）**：
   - 仅当**紧邻的下一轮** `assistant.sendMessage` 满足以下任一确认触发且目标 ID 校验通过时放行：
     - **显式确认**：请求参数携带 `confirmLockedIds`，且 `confirmLockedIds` 与上一轮记录的 `awaitingLockedConfirmation.widgetIds` 存在合法交集（仅对交集内 ID 放行）；
     - **自然语言确认**：用户回复明确确认语义（如「确认」「好的，都移掉/一起重排」），且会话存在有效的 `awaitingLockedConfirmation`；
   - 对于 `move_resize` / `arrange_layout` 放行移动的已锁定组件，落位新坐标后**严格保持其原有 `locked == true` 标记不变**；
   - 一旦完成放行执行，或用户在下一轮转向了不相关的新话题，立即清除 `awaitingLockedConfirmation`，防止陈旧确认被跨轮误用。
4. **严禁同轮内 `set_widget_lock(false)` 绕过（反绕过铁律）**：
   - 每轮开始时，内核捕获 `initiallyLockedWidgetIds: Set<String>`（本轮开始前所有 `locked == true` 的组件 ID）。
   - 若 Agent 在同一 `turnId` 内先调用 `set_widget_lock(locked: false)` 解锁某组件 `X ∈ initiallyLockedWidgetIds`，随后又在同一轮内对 `X` 调用 `archive_widgets` / `delete_widgets` / `move_resize_widgets` / `arrange_desktop_layout`，`LockedWidgetGuard` 仍视 `X` 为受锁定保护对象并强制拦截返回 `skipped_locked`（同时可拒绝将其作为静默绕过路径），必须经过跨轮二次确认。

---

### 3.4 四通道统一结构化 ReAct Agent 与两级分工

#### 1. 统一 Structured JSON Step 协议（四通道零分叉）
在 `LLMTaskKind` 新增 `.agentStep`，复用既有四通道 `LLMGateway`（`agy` / `codex` / `LocalLLMProvider` / `GeminiAPIProvider`）与既定 `LLMRouteMode`（`hybrid` / `cli_only` / `local_only` / `cloud_only`）。每一步推理严格要求模型输出受 JSON Schema 约束的 `AgentStepDecision`：

```json
{
  "thoughtSummary": "简要步骤意图（不暴露思维链隐私）",
  "toolCalls": [
    { "callId": "c1", "tool": "archive_widgets", "arguments": { "widgetIds": ["w-quick-note"] } }
  ],
  "finishAfterTools": true,
  "finalReply": "已按要求处理，若有锁定项需您确认。"
}
```

- **单步批量 `toolCalls` + `finishAfterTools` 快路径**：
  - 允许模型在单步输出多个原子 `toolCalls`（例如同时归档 2 个组件并重排桌面）并置 `finishAfterTools: true`；
  - 若全部工具均成功且未触发需二次决策的异常或视觉取图，Native 执行完所有工具后直接收敛返回 `AssistantSendMessageResult`，省去额外一轮终结 LLM 调用，显著降低延迟与 Token 消耗；
  - 若执行中产生 `skipped_locked`、工具失败或调用了视觉取图工具（`capture_widget_snapshot` / `capture_desktop_snapshot`），自动忽略快路径或转入确定性汇总/下一推理步，确保结论与真实执行结果 100% 一致。
- **硬上限与熔断保护**：
  - 单轮最多执行 **6 步** ReAct 工具迭代（协议 `stepIndex` 范围 `0..20` 预留扩展，运行时常量锁定上限 `6`）；
  - **连续同类失败 2 次熔断**：同一 `(tool, errorKind)` 连续失败 2 次即刻熔断终止循环，避免局部故障或本地小模型参数幻觉导致无限重试。

#### 2. 两级分工（Orchestrator + Specialist Generator）
- **一级编排器（`DesktopAgentService`）**：负责多轮对话状态、工具调度、锁定守卫、进度推送与最终面向用户的中文回复。其上下文始终保持精简（最近 N 轮摘要 + 活跃组件精简索引 + 当前工具执行摘要），绝不塞入完整沙箱 HTML 代码或冗长系统组件模板规范。
- **二级专职生成器（委派执行）**：
  - `design_widget` 与 `beautify_or_edit_widget` 内部直接委派专职生成服务（复用既有 `WidgetGenerationService` 及其 `PromptTemplateBuilder` + `SandboxCodeAuditor` 静态安全审计与最多 2 轮自修正闭环）；
  - `arrange_desktop_layout` 内部复用既有 `AILayoutDesignService` / `LayoutSolver` + `LayoutAestheticEvaluator`；
  - 二级执行完成后，仅将紧凑结构化结果（影响 `widgetId`、新标题/坐标、美学分、DOM 缺陷计数与单句摘要）回传给主 Agent。

#### 3. 按需视觉取图与即用即释内存管理
- 视觉截图绝不在每轮对话默认开启，仅当 Agent 研判需要检视样式缺陷或美化前后对比时，按需调用 `capture_widget_snapshot` 或 `capture_desktop_snapshot`。
- 获取到的 PNG 字节封装为 `LLMImageAttachment` 仅附着于**紧邻的下一步 `.agentStep` 推理请求**；该步返回后立即置空并由 Provider `defer` 清理临时文件，**绝不写入会话历史、`TurnCheckpoint` 或 SQLite**，严控内存占用与磁盘隐私风险。

#### 4. 每轮自动 `TurnCheckpoint` 与 10 轮内存撤销栈
- 会话管理器（`AgentSessionStore`，按 `sessionId` 隔离）在每轮首次产生真实桌面变更前，自动保存变更前完整 `StateSnapshot` 元数据为 `TurnCheckpoint` 压入栈中，上限 **10 轮**（超出时 FIFO 淘汰最早检查点）。
- `assistant.undoTurn` 弹出目标 `TurnCheckpoint`（或指定 `turnId` 对应检查点），通过 `SnapshotStoring` 原子写回 SQLite 与内存状态并刷新 `canUndo`，保证用户对多步组合操作可一键无损回滚。

---

### 3.5 模块分层与单向依赖红线

严格延续既有 SwiftPM 单向依赖红线（`SmartDesktopCore` 零 `AppKit`/`SwiftUI`/`WebKit`；`SmartDesktopLLM` 仅依赖 `SmartDesktopCore`）：

```mermaid
flowchart LR
    subgraph Core["SmartDesktopCore（纯领域 · 零 AppKit/WebKit）"]
        Models["AssistantBridgeModels\n(12 ToolName / Progress / RPC Models)"]
        StoreProto["«protocol» SnapshotStoring\n(+ restoreSnapshotCheckpoint)"]
        VProto["«protocol» VisualVerifying\n(+ verify整桌 & captureWidget单组件)"]
        Eval["LayoutAestheticEvaluator / LayoutSolver"]
    end

    subgraph LLM["SmartDesktopLLM（仅依赖 Core · 零 WebKit）"]
        Agent["DesktopAgentService\n(Structured ReAct · ≤6步 · 2次熔断)"]
        Guard["LockedWidgetGuard\n(首轮跳锁 · 二次确认 · 反同轮解锁绕过)"]
        Session["AgentSessionStore\n(会话历史 · awaitingLockedConfirmation · 10轮Undo栈)"]
        Tools["AgentToolExecutor (12 原子工具分发)"]
        SubGen["WidgetGenerationService + SandboxCodeAuditor\nAILayoutDesignService"]
        GW["LLMGateway (+ LLMTaskKind.agentStep)\n4 通道统一结构化推理"]
    end

    subgraph App["SmartDesktopApp（薄 UI 壳 · AppKit/WebKit）"]
        Router["BridgeRouter\n(+ assistant.sendMessage / undoTurn / resetSession\n+ 推送 assistant.progress)"]
        Verifier["OffscreenVisualVerifier\n(实现整桌 + 单组件裁剪截图与 DOM 体检)"]
    end

    Router --> Agent
    Router --> Models
    Agent --> Guard
    Agent --> Session
    Agent --> Tools
    Agent --> GW
    Tools --> SubGen
    Tools --> StoreProto
    Tools -. "协议注入" .-> VProto
    Tools --> Eval
    SubGen --> GW
    Verifier -. "AppDelegate 注入" .-> VProto
```

---

## 4. 端到端 7 步数据流闭环与单一信任边界核查

### 4.1 端到端 7 步数据流

1. **触发与输入**：Web 画布对话面板或 HUD 发起 `assistant.sendMessage`（携带 `sessionId`、`message`、可选 `focusedWidgetId` / `confirmLockedIds`），或触发 `assistant.undoTurn` / `assistant.resetSession`。
2. **契约与入口校验【信任边界 1：`BridgeRouter`】**：一次性按 `shared/protocol/methods.schema.json` 校验字段类型、长度、`confirmLockedIds` 去重非空约束，解码为强类型 Swift RPC 参数（内部各层不再重复判空或校验字符串长度）。
3. **会话初始化与进度推送**：`DesktopAgentService` 读取该 `sessionId` 历史与 `awaitingLockedConfirmation`，快照本轮 `initiallyLockedWidgetIds`，向前端推送 `assistant.progress (phase: "thinking", stepIndex: 0)`。
4. **结构化推理与工具解码【信任边界 2：`AgentStepCodec`】**：`LLMGateway`（`.agentStep`，按需携带紧邻上一步视觉工具产出的 `LLMImageAttachment`）返回 JSON → 入口一次性校验工具名属于 12 个 `AssistantToolName`、参数符合对应工具定义并生成强类型 `AgentStepDecision`；紧邻截图随即释放。
5. **工具执行、锁定硬守卫与专职委派**：
   - `AgentToolExecutor` 广播 `assistant.progress (tool_running)`，经 `LockedWidgetGuard` 拦截未确认或同轮刚解锁的锁定项（广播 `tool_skipped` 并记入 `awaitingLockedConfirmation`）；
   - 首次写操作前保存 `TurnCheckpoint`（10 轮上限）；
   - 设计/美化委派专职生成器（**【信任边界 3】**Schema 校验与 `SandboxCodeAuditor` 静态审计）；视觉取图经 `VisualVerifying`（**【信任边界 4】**`OffscreenVisualVerifier` DOM 体检回包解码）；
   - 变更经 `SnapshotStoring` 原子持久化至 SQLite，广播 `tool_done` / `tool_error`；连续同类失败 2 次触发熔断。
6. **Bridge 同步与画布渲染**：收敛后推送终态 `assistant.progress (ready/error)` 并返回 `AssistantSendMessageResult`（含权威 `StateSnapshot`、`toolCalls`、`visualScore`、`canUndo`、`pendingConfirmation`）；Web 画布刷新组件与对话消息气泡，同步 `canvas.updateHitRegions` 驱动原生 `NSGlassEffectView` 底座更新。
7. **用户反馈与状态回写**：若存在 `pendingConfirmation`，画布渲染确认操作条，用户点击确认（显式带 `confirmLockedIds`）或自然语言确认触发次轮放行；点击撤销触发 `assistant.undoTurn` 原子恢复桌面；点击重置触发 `assistant.resetSession` 清空会话。

### 4.2 一致性与反腐化核查结论
- **零断链 / 零死字段**：`AssistantProgressPayload`、`AssistantToolCallSummary`、`AssistantLockedConfirmation`、`AssistantSendMessageResult` 的每个字段均直接对应原生守卫逻辑与前端对话 UI 呈现，无冗余透传或占位字段。
- **零重复枚举**：12 个工具名仅在 `shared/protocol/events.schema.json#/$defs/AssistantToolName` 定义一次，`methods.schema.json` 以 `$ref` 引用；所有 RPC 名与事件主题名均满足 `^[a-z]+\.[a-zA-Z0-9]+$`。
- **零单位错配**：全部事件时间戳复用 `TimestampMs`（Unix 毫秒），视觉评分统一整型 `0..100`（未测量为 `null`），网格坐标统一整型 `GridRect`。

---

## 5. 后果、风险缓解与上下游衔接

### 正向收益
- **从单轮指令升级为完整桌面协作智能体**：用户可通过自然语言多轮对话完成查询、看图体检、批量收纳、锁定管理、精准排布、组件新建与视觉美化，并随时一键撤回。
- **零厂商绑定与全本地可用**：统一 Structured JSON Step 协议天然适配 `agy` / `codex` / Ollama & OpenAI 本地模型 / Gemini API 四通道。
- **锁态与安全防线刚性可控**：锁定组件二次确认、反同轮解锁绕过与沙箱代码审计全部落在 Native 确定性代码边界。

### 成本与缓解
- **多步 ReAct 可能增加单轮耗时**：通过单步批量 `toolCalls` + `finishAfterTools` 快路径、硬上限 6 步、同类失败 2 次熔断，以及按需视觉取图（非默认全开）把常规指令控制在 1–2 次模型调用内，并用 `assistant.progress` 提供逐工具实时反馈。
- **单组件裁剪截图在无头测试或离屏异常时不可用**：`VisualVerifying` 维持可注入外部 I/O 协议，离屏不可用时返回降级空图 + 确定性元数据，不阻断对话与工具执行。

### 上下游角色衔接点
- **`smartdesktop-native-dev`**：在 `SmartDesktopCore` 新增对话 Bridge 强类型模型与 `VisualVerifying` / `SnapshotStoring` 窄扩展；在 `SmartDesktopLLM` 落地 `DesktopAgentService`、`AgentToolExecutor`（12 工具）、`LockedWidgetGuard`、`AgentSessionStore` 与 `LLMTaskKind.agentStep`；在 `SmartDesktopApp` 接入 3 个 RPC 路由、`assistant.progress` 推送及 `OffscreenVisualVerifier` 单组件裁剪捕获。
- **`smartdesktop-canvas-dev`**：在 `canvas/src/bridge/` 扩展 3 个 RPC 与 `assistant.progress` 校验解码及 Mock 支持；升级对话式助手交互面板，承接实时工具步骤进度、`pendingConfirmation` 快捷确认、`visualScore` 徽标与 `undoTurn` / `resetSession` 控制。
- **`smartdesktop-qa`**：同步更新 `tests/contract/constants.py` 与 `tests/contract/dataflow_checks.py`（升级期望至 15 RPC、6 事件及 `AssistantToolName` 跨文件引用闭环校验与新负例），并补齐锁定二次确认、反同轮绕过、6 步上限、2 次熔断与 10 轮撤销栈的自动化测试。
