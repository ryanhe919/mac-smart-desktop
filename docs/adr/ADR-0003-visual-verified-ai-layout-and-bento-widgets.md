# ADR-0003：视觉闭环自校验的 AI 桌面布局设计与 4-4-4 黄金 Bento 排版架构

- **状态**：已采纳（Accepted）
- **日期**：2026-12-29
- **决策角色**：`smartdesktop-architect`（系统架构师）
- **关联文档**：[01-product-design.md](../01-product-design.md) · [02-architecture.md](../02-architecture.md) · [03-code-structure-and-standards.md](../03-code-structure-and-standards.md) · [06-liquid-glass-design-spec.md](../06-liquid-glass-design-spec.md) · [ADR-0001](./ADR-0001-hybrid-swift-webview-architecture.md) · [ADR-0002](./ADR-0002-subscription-cli-and-local-llm-providers.md)

---

## 1. 背景与核心问题

随着 M1–M3 核心链路与四通道 `LLMGateway` 落成，桌面排布与 AI 组件生成暴露出三类影响观感与体验上限的架构瓶颈：

1. **初始布局与确定性求解缺乏 Bento 美学约束**：原初始夹具（右侧 `3×2` / `3×2` / `2×2` 与左侧 `4×3` / 空两行 / `4×2`）存在明显锯齿边缘与碎裂断档；现有 `LayoutSolver` 仅按逐格边缘权重打分，未评估轨道对齐、视觉重心均衡与 Bento 紧凑节奏。
2. **LLM「盲排」导致坐标漂移与渲染裁切**：纯文本 LLM 仅靠 JSON 猜测坐标与组件形态时，无法感知组件在真实 macOS Liquid Glass 画布下的实际渲染效果，容易出现文字溢出裁切、空白渲染、卡片比例失衡或遮挡壁纸中央视觉焦点等问题。
3. **跨端协议膨胀与模块依赖污染风险**：若为 AI 布局设计单独新增多组 Bridge RPC 方法、或在 `SmartDesktopCore` / `SmartDesktopLLM` 中直接引入 `WebKit` 做离屏截图，将同时违背 YAGNI 原则与「`SmartDesktopCore` / `SmartDesktopLLM` 零 UI 框架依赖」的单向依赖红线。

---

## 2. 备选方案对比与 YAGNI 权衡

| 维度 | 方案 A：新增独立 Bridge RPC（`layout.design` / `layout.verify`）并由前端分流 | 方案 B：仅靠纯文本规则打分，不做真实离屏截图与 Vision 审校 | 方案 C（采纳）：复用 `widget.submitPrompt` 原生路由 + 双层可视化验证闭环 |
| :--- | :--- | :--- | :--- |
| **跨端协议复杂度（YAGNI）** | 需修改 `methods.schema.json`、Bridge 编解码与双端分发器，且将意图识别分裂到 TS 侧 | 协议零变动，但无法发现真实 DOM 裁切、空白渲染与整体视觉失衡 | **协议 100% 向后兼容**：复用 `widget.submitPrompt`、`WidgetSubmitPromptResult` 与 `planner.status`，零新增 RPC 方法 |
| **模块单向依赖红线** | 易在前端或核心层引入多余中转态 | 纯领域无 UI 依赖，但视觉校验能力不足 | **严格单向依赖**：Layer 1 美学评分器沉淀在 `SmartDesktopCore`；Layer 2 通过 `VisualVerifying` 协议由 `SmartDesktopApp` 注入，核心与网关层保持零 `AppKit`/`WebKit` |
| **真实视觉质量与可观测性** | 缺少统一审校闭环 | 只能算几何指标，看不见渲染溢出与壁纸观感 | **双层互补**：毫秒级 5 维确定性美学评分 + 真实离屏 `WKWebView` DOM 体检与多模态 Vision 审校（最多 2 轮择优提交），审校指标直入 `DiagnosticsRecorder` |

---

## 3. 架构决策

### 3.1 统一入口意图路由（复用 `widget.submitPrompt`，协议 100% 向后兼容）

1. **零协议膨胀设计**：
   - 不新增 `shared/protocol/methods.schema.json` 中的 RPC 方法或 `events.schema.json` 中的事件主题。
   - 用户在 Smart Prompt Bar 输入任意自然语言指令，前端统一发送 `widget.submitPrompt { prompt, targetWidgetId? }`。
2. **原生单点意图路由（`WidgetGenerationService` 入口）**：
   - 当 `targetWidgetId != nil`：固定进入**单组件原地微调管线**（保留原坐标、锁态与私有状态）。
   - 当 `targetWidgetId == nil`：由 Native 在 `WidgetGenerationService` 入口执行轻量确定性意图判定：
     - 命中桌面排版/整理/重排/Bento 布局意图 → 路由至 **`AILayoutDesignService`**（AI 桌面布局设计管线）；
     - 其余新建小工具需求 → 路由至既有**单组件生成管线**。
3. **返回结果与阶段进度契约**：
   - 布局设计结果通过现有 `WidgetSubmitPromptResult` 返回更新后的权威 `StateSnapshot`，其中 `widgetId` 使用稳定哨兵标识 **`"layout-plan"`**（满足现有 Schema `minLength: 1`）。
   - 视觉闭环各阶段进度通过现有 `planner.status`（`PlannerStatusPayload`）实时广播，`targetWidgetId` 同样填 `"layout-plan"`，`message` 严格控制在 200 字符以内：
     - `thinking`：正在生成候选 Bento 布局方案；
     - `generating`：第 `N/2` 轮离屏渲染 DOM 体检与多模态视觉审校 / 针对缺陷自精修；
     - `ready`：已择优提交最高分布局并展示最终视觉综合评分（如 `"桌面布局已优化（视觉评分 92/100）"`）；
     - `error`：透传强类型 `BridgeErrorCode` 与中文可操作提示。

### 3.2 锁定契约（Lock Contract）与 `applyAILayout` 语义

**核心产品不变量：「由 AI 放置的小组件，默认不锁定（`locked: false`）」**。
首次系统默认种入的组件、AI 新建落位的组件一律默认不锁定（`locked: false`）；仅当用户手动拖拽移动、调整尺寸或显式右键锁定时，组件才进入 `locked: true`（用户锚点）。

| 触发场景 | `locked == true` 锚点行为 | 落位后 `locked` 状态 | 内容 / 状态变更权限 |
| :--- | :--- | :--- | :--- |
| 首次系统默认种入 / AI 新建落位 | 新组件自动绕开既有锁定锚点落位，不触碰已有锚点 | 新种入 / 新建落位组件一律默认 **`locked: false`**（仅用户后续手动拖拽/缩放或右键锁定后才变为 `true`） | 严禁篡改其他组件内容与状态 |
| 后台 `AutoPlanner` 自动规划 | **绝对不可移动、不可修改、不可归档** | 100% 保持原 `locked == true` | 仅允许操作未锁定组件 |
| 用户默认 AI 排版（`allowMovingLocked: false`，未指明重排全桌且存在未锁定组件） | **严格 100% 保护全部 `locked == true` 锚点绝不移动**，仅重排未锁定组件绕锁对齐 | 全部已锁定锚点 100% 保持 **`locked == true`**；被 AI 重排的未锁定组件保持 `locked: false` | 严禁篡改任意组件内容、私有 `state` 与 `userPrompt` |
| **用户显式全桌重排**（`allowMovingLocked: true`，仅用户明确要求重排「整个桌面/全部组件」，或当前全部活跃组件均已锁定时触发） | 允许将全部活跃组件交由 AI 重新放置以达成整体 Bento 美学对齐 | **凡由 AI 重新放置的组件默认置为 `locked: false`**（交由用户后续按需重新锁定） | 仅调整 `grid` 坐标（及变更项的 `sizeHint`/`version`/`updatedAt` 与锁态复位），**内容（`title`/`spec`/`sandbox`/`capabilities`）、私有 `state` 与 `userPrompt` 保持 100% 不变**，亦不静默删除组件 |

> **内核层硬守卫（`SnapshotStoring.applyAILayout(placements:allowMovingLocked:updatedAtMs:)`）**：
> - `allowMovingLocked == false`：存储层严格 100% 保护全部 `locked == true` 锚点绝不移动且保持 `locked == true`，强制忽略任何指向锁定锚点的坐标变更。
> - `allowMovingLocked == true`：将组件交由 AI 重新放置后，凡由 AI 放置的组件默认置为 `locked: false`（交由用户后续按需锁定）。
> - 无论 `allowMovingLocked` 为何值，均严格保持所有组件的内容、私有 `state` 与 `userPrompt` 100% 不变，绝不静默删除组件。

### 3.3 4-4-4 黄金 Bento 基准布局（12×8 网格）

作为离线默认态、契约权威夹具（`shared/fixtures/desktop-snapshot.fixture.json`）与 AI 排版的黄金参考基准，5 个核心组件在 `12×8` 网格（`maxCoverageRatio: 0.38`，预算上限 36 格）上形成**左 4 列 — 中 4 列纯呼吸留白 — 右 4 列**无锯齿 Bento 结构（总计 `12 + 8 + 8 + 4 + 4 = 36` 格 = `37.5% ≤ 38%`，零重叠）：

| 组件 ID | 网格坐标 `(x, y, w, h)` | 语义档位 | 首次种入默认锁态 | 轨道角色 |
| :--- | :--- | :--- | :--- | :--- |
| `w-project-pods` | `(0, 0, 4, 3)` | `L` | `false` | 左轨主卡片（占列 `0..3`、行 `0..2`） |
| `w-context-brief` | `(0, 3, 4, 2)` | `M` | `false` | 左轨无缝衔接卡（占列 `0..3`、行 `3..4`，左右沿与主卡 100% 齐平） |
| *中央壁纸展示带* | *列 `4..7`，行 `0..7`* | — | — | **4 整列无遮挡中央视觉呼吸区** |
| `w-dev-ports` | `(8, 0, 4, 2)` | `M` | `false` | 右轨顶部宽卡（占列 `8..11`、行 `0..1`） |
| `w-inbox-dock` | `(8, 2, 2, 2)` | `S` | `false` | 右轨左半双拼小卡（占列 `8..9`、行 `2..3`，左沿对齐 `x=8`） |
| `w-quick-note` | `(10, 2, 2, 2)` | `S` | `false` | 右轨右半双拼小卡（占列 `10..11`、行 `2..3`，右沿对齐 `x=12`） |

> 注：首次系统默认种入的 5 个组件全员遵循 §3.2 不变量默认为 `locked: false`；契约夹具 `shared/fixtures/desktop-snapshot.fixture.json` 中保留 `w-project-pods` 与 `w-quick-note` 为 `locked: true`，仅用作覆盖混合锁态的协议校验与 UI 渲染样例。

### 3.4 双层可视化验证架构（严格遵守模块单向依赖红线）

```mermaid
flowchart LR
    subgraph Core["SmartDesktopCore（纯领域 · 零 AppKit/WebKit）"]
        Eval["LayoutAestheticEvaluator\n(Layer 1: 5维100分确定性评分)"]
        Solver["LayoutSolver\n(融入轨道对齐与Bento评分)"]
        VProto["«protocol» VisualVerifying\n+ VisualCaptureResult / DOMVisualIssue"]
        Diag["DiagnosticsRecorder\n(含 VisualReviewLogEntry)"]
    end

    subgraph LLM["SmartDesktopLLM（仅依赖 Core · 零 WebKit）"]
        Route["WidgetGenerationService\n(统一入口意图路由)"]
        LayoutSvc["AILayoutDesignService\n(最多2轮 生成→验证→精修→择优)"]
        GW["LLMGateway\n(+ LLMTaskKind.visualReview\n+ LLMImageAttachment)"]
        P4["4 通道多模态 Provider\n(agy / codex / Gemini / Local)"]
    end

    subgraph App["SmartDesktopApp（薄 UI 壳 · AppKit/WebKit）"]
        Offscreen["OffscreenVisualVerifier\n(隐藏 WKWebView + SchemeHandler\n+ JS DOM体检 + takeSnapshot PNG)"]
        DiagUI["Settings · DiagnosticsView\n(展示最近视觉审校记录)"]
    end

    Route --> LayoutSvc
    LayoutSvc --> Eval
    LayoutSvc --> Solver
    LayoutSvc --> GW
    LayoutSvc -. "协议依赖注入" .-> VProto
    LayoutSvc --> Diag
    GW --> P4
    Offscreen -. "实现并由 AppDelegate 注入" .-> VProto
    DiagUI --> Diag
```

#### Layer 1：纯领域确定性美学评分器（`SmartDesktopCore/Layout/LayoutAestheticEvaluator`）
- **位置与约束**：位于 `SmartDesktopCore/Layout/`，零 `AppKit`/`SwiftUI`/`WebKit` 依赖，纯函数毫秒级执行，可完全无头单测。
- **5 维 100 分评价体系**：
  1. **边缘轨道对齐（25 分）**：校验外缘贴合画布左右边缘与标准轨道列边界，严惩同侧相邻卡片宽度参差造成的锯齿边缘。
  2. **中央呼吸留白（20 分）**：评估中央壁纸焦点区（默认 12 列中的中间 4 列）无遮挡程度。
  3. **视觉重心均衡（20 分）**：评估左右半区占用面积与视觉质心的平衡度，避免卡片单边倾倒。
  4. **Bento 紧凑节奏（20 分）**：评估同轨卡片紧密咬合度，惩罚孤立悬空与碎裂 1 行/1 列断档缝隙。
  5. **比例与覆盖率（15 分）**：评估整体覆盖率是否控制在 `maxCoverageRatio`（默认 38%）的舒适密度区间，且各卡片宽高比与其内容密度/语义档位匹配。
- **反哺离线确定性排版**：将轨道对齐、紧邻无断档与中央留白评分直接融入 `LayoutSolver` 候选取位逻辑，确保无 LLM 离线状态、后台 `AutoPlanner` 与新组件自动落位同样具备齐平 Bento 质感。

#### Layer 2：原生离屏真实渲染与多模态 Vision 闭环
1. **轻量协议抽象（遵循外部 I/O 依赖注入原则）**：
   - 在 `SmartDesktopCore/Protocol/VisualVerifying.swift` 定义唯一外部 I/O 协议 `VisualVerifying`（单个窄方法 `func verify(snapshot: StateSnapshot) async -> VisualCaptureResult`），返回 `pngData: Data?`、`domIssues: [DOMVisualIssue]`、`viewportSize` 与 `captureDurationMs`。单元测试与无头集成测试可直接注入确定性 Mock。
   - 在 `SmartDesktopLLM/Providers/LLMProvider.swift` 扩展 `LLMImageAttachment`（`data: Data`, `mimeType: String`, `filename: String`）与 `LLMRequest.attachments: [LLMImageAttachment] = []`（全量向后兼容纯文本调用方），并在 `LLMTaskKind` 新增 `.visualReview` 以便路由与诊断区分。
2. **原生离屏渲染与 DOM 体检（`SmartDesktopApp/VisualVerification/OffscreenVisualVerifier`）**：
   - 持有隐藏可复用离屏 `WKWebView`（绝不挂载到可见窗口，用户桌面零闪烁），复用 `SmartDesktopSchemeHandler` 加载真实 `smartdesktop://app/index.html` 与当前 `ThemeState`。
   - 通过既有 `window.__SD_BRIDGE__.receive` 注入候选 `StateSnapshot`（零平行渲染协议，验证的正是真实 React + Liquid Glass + 沙箱画布）。
   - 等待布局稳定后执行隔离 JS DOM 视觉体检，检测三类硬缺陷：
     - **溢出裁切（`overflow_clipping`）**：卡片内部内容区 `scrollHeight > clientHeight + tolerance` 或 `scrollWidth > clientWidth + tolerance`；
     - **空白渲染（`blank_render`）**：卡片尺寸坍塌或内容主区为空/沙箱未渲染；
     - **像素坐标碰撞或越界（`dom_overlap` / `out_of_bounds`）**：基于 `[data-widget-id]` 真实 `getBoundingClientRect()` 校验卡片像素级重叠或越出画布边界。
   - 调用 `WKWebView.takeSnapshot(with:)` 截取真实渲染 PNG（按需缩放至平衡分辨率以控制多模态耗时与 Token 开销）。
   - 若离屏渲染不可用或超时，安全返回 `pngData: nil` 而不阻塞布局提交，自动退回 Layer 1 + DOM 体检闭环。
3. **四通道多模态 Vision 支持**：

| Provider | 多模态图像传递机制 | 隔离与降级保障 |
| :--- | :--- | :--- |
| **`AntigravityCLIProvider`** | 将 PNG 写入本次调用独立空临时目录 `tempDir`，附加 `--add-dir <tempDir>` 并在 prompt 引用沙箱内图片路径 | 仍强制 `--sandbox --disable-slash-commands --print`，`defer` 立即删除 `tempDir` 与图片，零触碰业务仓库 |
| **`CodexCLIProvider`** | 将 PNG 写入本次 `tempDir`，通过原生 `-i <pngPath>` 参数传给 `codex exec` | 仍强制 `-C <tempDir> --ephemeral --skip-git-repo-check -s read-only -o <out>`，`defer` 彻底清理 |
| **`GeminiAPIProvider`** | 将图片编码为 `inlineData: { mimeType: "image/png", data: "<base64>" }` part 随文本提交 `generateContent` | 凭据仍仅由 Keychain 经 `x-goog-api-key` 头发送，不落盘明文 |
| **`LocalLLMProvider`** | Ollama `/api/chat` 走 user message `images: ["<base64>"]`；OpenAI 兼容 `/v1/chat/completions` 走 `image_url` data URI | **纯文本模型自动优雅降级**：服务端返回不支持图像错误时自动回退至 Layer 1 确定性评分 + Layer 2 DOM 体检结果，绝不导致排版失败 |

4. **最多 2 轮闭环自精修与择优提交（`AILayoutDesignService`）**：
   - **第 1 轮**：生成候选布局 v1 → 边界校验 → Layer 1 评分 → Layer 2 离屏截图与 DOM 体检 → 多模态 Vision 审校（或优雅降级）→ 计算综合分 `compositeScore`（0..100）。若 `compositeScore >= 85` 且 `domIssues` 为空则提前收敛结束，省时省额度。
   - **第 2 轮（仅当第 1 轮未达收敛阈值）**：将第 1 轮坐标、Layer 1 缺陷项、DOM 溢出/空白/碰撞列表与 Vision 改进建议反馈给模型生成候选 v2，再次执行完整 Layer 1 + Layer 2 验证评分。
   - **择优单调提交**：对比各有效候选综合分，**严格提交最高分版本**（绝不因第 2 轮发挥失常而劣化）；若全部 AI 候选均不合法，回退至确定性 `LayoutSolver` 方案。
   - **诊断可观测性**：每次视觉审校闭环结束向 `DiagnosticsRecorder` 写入脱敏 `VisualReviewLogEntry`（含轮次、Layer 1 分、Vision 分、综合分、DOM 缺陷计数、降级标记、耗时与摘要；不含 PNG 字节与敏感正文），在设置页 **「诊断」Tab（`DiagnosticsView`）** 及导出排查摘要中实时可见。

---

## 4. 端到端数据流核对与单一信任边界审查

### 4.1 完整端到端数据流闭环

1. **触发与入口**：Web Smart Prompt Bar 发起 `widget.submitPrompt` → **【信任边界 1】`BridgeRouter`** 一次性校验 `prompt` 长度（1..1000）与可选 `targetWidgetId` 格式。
2. **意图分发**：`WidgetGenerationService` 对 `targetWidgetId == nil` 执行确定性意图路由，将布局指令交由 `AILayoutDesignService`；同步经 `planner.status`（`targetWidgetId: "layout-plan"`）实时广播进度。
3. **布局生成与边界校验**：`LLMGateway`（`.layoutPlan`）返回候选布局 JSON → **【信任边界 2】`AILayoutDesignService` 入口**一次性解码并校验：`widgetId` 归属合法、整数网格不越界、零重叠、满足 `maxCoverageRatio` 与锁定契约；通过后转为强类型 `[String: GridRect]`，下游零重复校验。
4. **双层视觉验证**：
   - `LayoutAestheticEvaluator` 纯领域计算 5 维 100 分（强类型输入，零冗余防御分支）；
   - `OffscreenVisualVerifier` 加载真实画布并注入候选 `StateSnapshot` → **【信任边界 3】`OffscreenVisualVerifier` JS 回包解码处**一次性校验 DOM 体检 JSON 转为强类型 `[DOMVisualIssue]`，并同步截取 PNG；
   - `LLMGateway`（`.visualReview` + `LLMImageAttachment`）返回 Vision 审校 JSON → **【信任边界 4】`AILayoutDesignService` 视觉解析处**一次性解码并将评分约束在 `0...100`，生成强类型 `VisualCritiqueResult`（纯文本/离线时平滑降级）。
5. **落盘与回传**：择优后调用 `SnapshotStoring.applyAILayout` 原子写入 SQLite（`allowMovingLocked: false` 时 100% 保护原 `locked == true` 锚点不动且锁态不变；`allowMovingLocked: true` 时凡由 AI 重新放置的组件默认置为 `locked: false`；所有组件内容、私有 `state` 与 `userPrompt` 保持 100% 不变，仅递增变更项的 `version` 与 `updatedAt` Unix 毫秒时间戳），写入 `DiagnosticsRecorder.recordVisualReview`，最后以 `WidgetSubmitPromptResult(widgetId: "layout-plan", snapshot: authoritativeSnapshot)` 返回 Web 画布，画布更新网格并经 `canvas.updateHitRegions` 同步原生 `NSGlassEffectView` 底座位置。

### 4.2 关键一致性核查结论
- **零死字段与零单位错配**：网格统一整型 `GridRect`，时间戳统一 `Int64` Unix 毫秒（`TimestampMs`），DOM 物理像素检测严格封装在 `OffscreenVisualVerifier` 内部不跨层混用。
- **契约与安全红线完整闭合**：`shared/fixtures/desktop-snapshot.fixture.json` 升级为 4-4-4 黄金 Bento 布局并通过 `python3 tests/contract/validate_contracts.py`（0 违规）；临时视觉截图仅存于 per-call 空临时目录并在 `defer` 删除，绝不持久化进 SQLite、诊断日志或仓库目录。

---

## 5. 后果与风险缓解

### 正向收益
- **告别「盲排」**：AI 真正基于真实 Liquid Glass 渲染画面与 DOM 溢出体检完成自精修，显著消除卡片文字裁切、空白渲染与参差不齐问题。
- **离线/在线一致的高级观感**：Layer 1 美学评分下沉至 `LayoutSolver` 且 4-4-4 黄金 Bento 成为默认基线，无模型或离线状态下桌面依然整齐通透。
- **零协议破坏与零架构腐化**：Bridge 协议 100% 向后兼容，SwiftPM 模块依赖单向整洁，外部 I/O 通过 `VisualVerifying` 解耦可全自动单测。

### 成本与缓解措施
- **离屏渲染 + 最多 2 轮 Vision 审校增加单次布局请求延迟**：
  - *缓解*：隐藏 `WKWebView` 复用不重复冷启动；第 1 轮综合分 ≥ 85 且零 DOM 缺陷即提前收敛；硬封顶最多 2 轮；全程通过 `planner.status` 透明反馈各阶段进度与分数。
- **本地小模型不支持多模态图像输入或无头测试环境无法加载画布包**：
  - *缓解*：任一环节不可用时无缝优雅降级至 Layer 1 确定性评分 + DOM 体检结果，确保主流程始终稳定产出合法 Bento 布局，并在诊断面板明确标注降级状态。
- **离屏 `WKWebView` 内存常驻开销**：
  - *缓解*：按需懒初始化、限定合理逻辑视口尺寸，单次验证完成后释放临时 PNG `Data` 与临时目录，不在内存环形缓冲中缓存图像字节。
