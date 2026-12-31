# ADR-0008：全链路创造型智能体系升级（L1+L2+L3+L4）与本地偏好记忆架构

- **状态**：已采纳（Accepted）
- **日期**：2026-12-31
- **决策角色**：`smartdesktop-architect`（系统架构师）
- **关联文档**：[01-product-design.md](../01-product-design.md) · [02-architecture.md](../02-architecture.md) · [03-code-structure-and-standards.md](../03-code-structure-and-standards.md) · [06-liquid-glass-design-spec.md](../06-liquid-glass-design-spec.md) · [ADR-0002](./ADR-0002-subscription-cli-and-local-llm-providers.md) · [ADR-0003](./ADR-0003-visual-verified-ai-layout-and-bento-widgets.md) · [ADR-0004](./ADR-0004-conversational-desktop-agent-and-tool-calling.md) · [ADR-0005](./ADR-0005-visual-verified-ai-wallpaper-generation.md) · [ADR-0007](./ADR-0007-rust-plugin-extension-system-and-ai-compiler.md)

---

## 1. 背景与核心问题

在 [ADR-0004](./ADR-0004-conversational-desktop-agent-and-tool-calling.md)（对话式桌面 Agent 与原子工具调用）、[ADR-0005](./ADR-0005-visual-verified-ai-wallpaper-generation.md)（视觉验证壁纸生图）与 [ADR-0007](./ADR-0007-rust-plugin-extension-system-and-ai-compiler.md)（通用 Rust 插件体系）落地之后，SmartDesktop 已具备完整的多通道推理、离屏视觉审校与原生扩展底座。但在真实高频创作与日常工作流使用中，全链路智能体验仍暴露出五个层面的结构性短板：

1. **L1 创造力受限、生成器视野残缺与能力透传缺陷**：
   - `DesktopAgentService` 仍偏向被动「排版管理员」定位，面对开放或场景化需求（如「帮我打造一个专注研发的桌面」）往往仅做保守重排或纯文本答复，未能主动创造 1–2 个高价值互补组件并给出可一键落地的跟进提案；
   - `WidgetGenerationService` 存在对静态 `blocks` 的过度偏见，压制了交互型与活数据沙箱微组件的创造力；同时未向生成器完整注入 6 信号 JSON 结构契约、6 安全动作精确参数与 `SmartDesktop.storage` API 签名，易出现字段名幻觉；
   - 全部任务共用过保守的统一温度与默认低推理力度，且沙箱软体积目标过紧，不利于生成高质量交互微组件与零依赖 Rust 代码；
   - `GeneratedWidgetDraft.deduplicatedCapabilities` 存在真实缺陷——在去重构造新 `WidgetCapabilities` 时丢失了 `pluginSubscriptions`，导致依赖 Rust 插件信号的 AI 生成/美化草稿在落盘前断链；
   - Agent 与生成器上下文缺少 `chrome.recent`、`plugins`、`rustToolchain`、`theme` 与 `userMemories` 全局视野，无法做出贴合当前环境与本机能力的精准判断。
2. **L2 沙箱交互原语不足、运行期黑盒与 Rust 插件前端能力受限**：
   - 沙箱已注入 19 项 Liquid Glass Token 与 Bento 展示类，但缺乏按钮、分段切换、输入框与列表行等统一 Liquid Glass 交互原语，导致 AI 手写样式风格漂移或误用高开销 `backdrop-filter`；
   - `iframe` 严格运行在 `sandbox="allow-scripts"` 下，宿主无法直接探测子文档内部 JS 运行期报错（`window.onerror` / `unhandledrejection`）、白屏或溢出，导致部分语法合法但运行期抛错的沙箱组件被直接交付至桌面；
   - `RustPluginGenerationService` 过度限制配套沙箱前端，未放开按需组合安全内置订阅（`SignalTopic`）、安全动作（`ActionType`）与私有持久化（`storage`）。
3. **L3 入口创意建议静态僵化与上下文简报缺乏跨源洞察**：
   - HUD 快捷建议为固定静态文案，未结合桌面实时信号、布局空缺与本机工具链状态动态推荐创意场景；
   - 对话助手回复仅返回纯文本，咨询类问答无法一步点击转化为创造执行；
   - `ContextBriefService` 倾向于按来源平铺罗列事实，缺乏跨 Git 项目、本地端口、Chrome 参考页与收件箱的「断点洞察 + 下一步焦点」关联提炼。
4. **L4 缺乏跨会话本地偏好记忆**：
   - 用户反复表达的审美取向、组件密度偏好、工作流重点或默认习惯在会话重置后即丢失，无法跨会话持续演进个性化桌面体验。
5. **单组件视觉审核容易停在 50–65 分且缺乏严格准入拦截**：
   - 单组件自检仿真未模拟局部轻推导致假 `dom_overlap`、未透传 `targetWidgetId` 截取特写且错用整桌轨道标尺、精修不回喂实渲染截图、沙箱默认浏览器边距触发假 `overflow_clipping`，同时缺乏硬性准入底线，导致低质半成品仍可能被静默推上桌面。

---

## 2. 备选方案对比与 YAGNI 权衡

| 维度 | 方案 A：引入重型向量记忆库 + 新增多套 RPC + 放宽 iframe 沙箱同源限制 | 方案 B：仅改写 System Prompt，不补契约、不建自愈闭环与记忆存储 | 方案 C（采纳）：L1–L4 四层最小增量正交升级（契约极简 + 零降权自愈 + 本地 KV 记忆） |
| :--- | :--- | :--- | :--- |
| **跨端协议复杂度（YAGNI）** | 新增 `memory.*`、`suggestions.*` 等 5+ RPC 与事件，双端维护成本飙升 | 零协议变更，但无法在气泡内渲染结构化一键提案、无法持久化记忆 | **极简 100% 向后兼容增量**：仅在 `events.schema.json` 追加第 15 号工具 `save_user_preference`，在 `methods.schema.json` 新增可选 `suggestions`（0..3 项）；既有 20 RPC、9 事件与 `StateSnapshot` 夹具零破坏 |
| **沙箱安全边界** | 给 `iframe` 添加 `allow-same-origin` 以便宿主直读 DOM，严重破坏隔离防线 | 保持隔离，但运行期 JS 报错成黑盒，坏组件直出桌面 | **零安全降权闭环**：严守 `sandbox="allow-scripts"` 与 `strict_no_network`，复用已有 `channelToken` 签名通道上报 `sd:sandbox:health`，经 `OffscreenVisualVerifier` 暴露为 `DOMVisualIssueKind.sandboxRuntimeError`（P0）驱动自动精修 |
| **HUD 建议性能与可靠性** | 每次呼出 HUD 调用 LLM 生成建议，增加秒级延迟与 Token 开销 | 静态写死文案，与桌面真实状态脱节 | **前端纯函数零延迟推导**：直接消费权威 `StateSnapshot` 实时信号、空缺与 `rustToolchain`，零额外 RPC、零延迟、100% 确定性 |
| **偏好记忆体量与隐私** | 引入本地 Embedding 模型 + 向量检索索引，内存与包体激增 | 无跨会话记忆 | **轻量 SQLite v3 表（上限 16 条）+ 双向脱敏**：写入与注入前全量经 `PrivacyRedactor` 脱敏，通过原生 SwiftUI 设置页「AI 记忆与偏好」查看/删除/清空，无需多余 Web RPC |

---

## 3. 架构决策

### 3.1 L1：创造型 Agent 大脑、SDK 完整契约与分档推理调优

#### 1. Agent 角色重塑与行为准则（`DesktopAgentService`）
将 `DesktopAgentService` 从被动「桌面排版管理员」升级为主动「创造型桌面产品设计师」：
- **开放/场景化需求直接创造落地**：当用户表达工作流场景或开放式愿望（如「进入深度编码模式」「给我做一个发版监控区」）时，在严格遵守锁定二次确认守卫（`LockedWidgetGuard`）与覆盖率预算前提下，主动创造 **1–2 个**高价值互补小组件（优先活数据/交互型，必要时经 `design_rust_plugin_widget` 补足本机指标）并自动排布整齐；每轮首写自动压入既有 **10 轮 `TurnCheckpoint` 内存撤销栈**，支持一键原子回滚。
- **咨询/探索类回复附带一键提案**：当用户提问、探讨构想或查询桌面状态时，给出凝练专业的产品建议，并通过 `AssistantSendMessageResult.suggestions` 返回 **1–3 枚**可直接点击执行的创意提案（`label` ≤ 40 字，`prompt` ≤ 300 字）。

#### 2. 反转静态 `blocks` 偏见与 SDK 完整契约注入（`WidgetGenerationService`）
- **交互/活数据沙箱优先**：更新 `PromptTemplateBuilder` 的模式路由准则——凡涉及实时订阅联动、交互控件（筛选/切换/计时/勾选/本地状态记录）、自定义数据可视化或复合微工具，**优先选用 `sandbox` 模式**；标准内置数据源面板沿用对应内置模板（`project_pods` / `dev_ports` / `context_brief` / `inbox_dock` / `quick_note`）；仅纯静态、极简只读展示卡片才使用 `blocks`。
- **完整契约注入（消除字段与 API 幻觉）**：在生成器提示词中完整注入三份权威契约摘要：
  1. **6 个内置 `SignalTopic` 精确 JSON 字段契约**：`projects.recent`、`ports.listening`、`context.brief`、`inbox.recent`、`chrome.recent`、`system.time`（与 `events.schema.json#/$defs/SignalsMap` 字段名、可空性与 `TimestampMs` 毫秒单位 100% 对齐）；
  2. **6 个 `SafeAction` 精确入参契约**：`open_project_editor`、`open_in_iterm2`、`open_in_chrome`、`reveal_in_finder`、`quick_look_file`、`copy_text`（与 `capabilities.schema.json#/$defs/SafeAction` 一致，严禁任何 Shell 动作）；
  3. **`window.SmartDesktop` 受控 SDK 精确 API 签名**：`subscribe(topic, cb) -> unsubscribe`（支持内置 6 主题与声明的 `plugin.<pluginId>.<metric>`）、`storage.get() -> Record<string, unknown>`、`storage.set(patch) -> void`、`action(typeOrAction, payload?) -> void`。

#### 3. 分任务推理力度、差异化温度与沙箱软体积上调
在 `LLMRequest` 中引入面向四通道的可选推理控制参数（`reasoningEffort` 与 `temperature`，不支持对应参数的通道自动静默忽略，零破坏兼容），并调整生成预算：

| 任务分类 | 对应 `LLMTaskKind` | 推理力度（Reasoning Effort） | 建议温度（Temperature） | 设计目的 |
| :--- | :--- | :---: | :---: | :--- |
| **高创意代码合成** | `widgetSandboxCodeGen`、`rustPluginCodeGen` | `medium` | `0.55` | 解锁完整交互设计、视觉排版细节与零依赖 Rust 标准库编码能力 |
| **多步规划与跨源洞察** | `agentStep`、`contextSummarize` | `medium`（复杂编排）/ 默认 | `0.35` | 兼顾创造性方案联想、跨源因果洞察与 JSON Step 稳定性 |
| **确定性结构与几何审校** | `layoutPlan`、`widgetSchemaGen`、`visualReview` | 默认 / 轻量 | `0.20` | 确保网格几何零冲突、Schema 严格合规与视觉评分稳定可复现 |

- **沙箱软体积目标上调至 `16 KB`**：`shared/widget-schema/widget-spec.schema.json` 中 `SandboxMetadata.html.maxLength` 硬上限保持 `65536`（64 KB）不变；将生成提示词中的沙箱推荐软体积上限放宽至 **16 KB**，为高质量交互逻辑、清晰 Liquid Glass 分层布局与完备空态处理提供充足空间。

#### 4. 关键缺陷修复与全局上下文视野补全
- **修复 `GeneratedWidgetDraft` 丢失 `pluginSubscriptions` 的 Bug**：修正 `GeneratedWidgetDraft.deduplicatedCapabilities(_:)`，在保留既有 `subscriptions` 与 `actions` 按序去重的基础上，对可选 `pluginSubscriptions` 执行同等按序去重并完整回传至 `WidgetCapabilities`（确保经 `design_widget` / `beautify_or_edit_widget` 生成或修改的 Rust 插件绑定组件不再丢订阅）。
- **补全全局上下文视野**：向 `DesktopAgentService` 与 `WidgetGenerationService` 统一补全 5 维运行时上下文（全部外发文本经 `PrivacyRedactor` 脱敏）：
  1. `chrome.recent`：近期活跃浏览器标签摘要（已过滤黑名单隐私域名并剥离查询串）；
  2. `plugins`：已注册 Rust 插件列表（`id`、`status`、`approvalState`、`topics`），避免重复造轮子并支持复用现有插件信号；
  3. `rustToolchain`：`available` 与版本状态，指导 Agent 在工具链就绪时合理选用 `design_rust_plugin_widget`，缺失时透明告知而非盲目触发失败；
  4. `theme`：当前 `ThemeState`（`appearance`、`accentColor`、`wallpaperTone`、`wallpaperLuminance`、`reducedTransparency`、`reducedMotion`），指导视觉设计与壁纸搭配决策；
  5. `userMemories`：本地 `user_memories` 中最多 16 条已脱敏长期用户偏好。

---

### 3.2 L2：沙箱交互原语、零降权运行期自愈闭环与 Rust 插件能力解放

#### 1. Apple Liquid Glass 沙箱交互原语（严格零嵌套模糊）
在 `canvas/src/widgets/sandbox/sandboxDocument.ts` 既有 19 项 `--sd-*` Token、`.sd-glass-*` 与 8 个 Bento 展示类基础上，追加一组标准 Liquid Glass 交互原语类（如交互按钮、主强调按钮、分段控制器、紧凑输入框、可点击列表行、焦点环等）：
- 同步响应 `[data-appearance="light"]`、`[data-reduced-transparency="true"]` 与 `[data-reduced-motion="true"]`；
- **严格遵守单层模糊红线**：全部沙箱交互原语强制 `backdrop-filter: none; -webkit-backdrop-filter: none;`，所有玻璃折射继续由原生下层 `NSGlassEffectView` 底座单一承载，杜绝多层嵌套模糊导致 GPU 掉帧。

#### 2. 零降权 `sd:sandbox:health` 运行期上报与 `OffscreenVisualVerifier` 闭环
- **绝对不降低沙箱隔离级别**：`iframe` 继续锁死 `sandbox="allow-scripts"` 与 `strict_no_network` CSP（绝不授予 `allow-same-origin`）。
- **受 `channelToken` 认证的健康帧协议**：沙箱注入脚本自动挂接 `window.onerror`、`window.addEventListener("unhandledrejection")` 以及首次渲染后的布局自检（检测脚本运行时异常、DOM 可见内容完全为空或严重溢出），经既有随机 `channelToken` 签名通过 `window.parent.postMessage` 发送内部帧 `sd:sandbox:health`（含 `ok`、`errors[]`、`isBlank`、`hasOverflow`）。
- **单一信任边界验真与 DOM 体检暴露**：
  - `SandboxWidgetHost` 在 `postMessage` 边界严格校验 `event.source === iframe.contentWindow` 与 `msg.channelToken === expectedToken`，并将结构化健康摘要挂载至对应组件容器的只读观测属性；
  - `SmartDesktopCore` 的 `DOMVisualIssueKind` 新增第 5 项枚举值 `sandboxRuntimeError = "sandbox_runtime_error"`，定级为 **P0 硬缺陷**；
  - `OffscreenVisualVerifier` 执行离屏渲染与 DOM 体检时，统一采集上述健康标记并输出 `DOMVisualIssue(widgetId, kind: .sandboxRuntimeError, detail)`。
- **创建/美化后三轮多模态自愈精修与严格准入闭环（详见 3.5 节）**：
  - `AgentToolExecutor`（`design_widget` / `beautify_or_edit_widget`）与 `WidgetGenerationService`（`widget.submitPrompt` 单组件路径）在注入 `VisualVerifying` 时，先经 `LayoutSolver.resolvePlacementWithLocalReflow` 构造真实落位仿真快照并截取单组件特写图，随后在**最多 3 轮**（初稿 + 至多 2 轮带实图 PNG 回喂的多模态精修）闭环中持续修复 `sandboxRuntimeError`、`blank_render`、`overflow_clipping` 及视觉缺陷；
  - 严格执行 **85+ 早停 / ≥ 80 且零 P0 强制准入红线**——3 轮后仍 `< 80` 或残留任意 P0 缺陷一律**拒绝落盘**并返回诚实失败结果与缺陷详情，严禁将 50 分半成品静默塞上桌面。

#### 3. 解放 `RustPluginGenerationService` 复合能力声明
解除此前对 Rust 插件配套沙箱前端的过度约束：允许 AI 在生成 Rust 插件配套组件时，除订阅本插件动态主题 `plugin.<pluginId>.<metric>` 之外，按需组合声明：
- 安全内置订阅（`capabilities.subscriptions`，如将自采系统功耗与 `projects.recent` / `ports.listening` 关联展示）；
- 白名单安全原生动作（`capabilities.actions`，6 项 `ActionType` 白名单，绝不允许 `run_shell`）；
- 组件私有持久化（`capabilities.storage = true`，持久化阈值、显示单位、排序或开关状态至 SQLite）。
所有声明仍须经过既有 `SandboxCodeAuditor` 与 `WidgetCapabilities` 单一信任边界校验。

---

### 3.3 L3：上下文感知动态创意建议与跨源洞察简报

#### 1. 前端纯函数动态创意 HUD 建议（零 RPC · 零延迟 · 100% 确定性）
- 在 `canvas/src/features/prompt-bar/` 新增纯函数推导器，直接以权威 `StateSnapshot` 为唯一输入（考察 6 类实时信号、`widgets` 活跃类型与空缺、`plugins`、`rustToolchain.available`、`theme`），实时计算 **4 枚**最具当前场景价值的动态创意建议胶囊；
- 典型推导维度：
  - 若检测到活跃项目存在未提交变更（`dirtyCount > 0`）或监听开发端口，优先推荐「联调/发布状态监控微组件」或「工作区一键聚焦」；
  - 若检测到 `inbox.recent` 新增截图/下载文件，推荐「素材快速整理/预览舱」；
  - 若 `rustToolchain.available == true` 且尚未安装系统指标类插件，推荐「AI 编译零依赖 Rust 本机资源/温控监控组件」；
  - 始终结合桌面已有组件做去重，并保留美学/整理类兜底建议，确保任何空桌或满桌状态均稳定产出恰好 4 枚有效建议。
- **架构优势**：零额外 Bridge RPC、零模型等待延迟、纯函数 100% 可单元测试。

#### 2. 对话回复内 `suggestions` 一键点击发起创造
- 后端 `DesktopAgentService` 在结构化终结输出中可选生成 `0..3` 项 `AssistantSuggestedAction`（经 `AgentStepCodec` 单一信任边界按 `label(1..40)` / `prompt(1..300)` 裁剪与校验）；
- 前端 `canvas/src/bridge/assistantValidators.ts` 在唯一入站边界校验可选 `suggestions` 数组（`≤ 3` 项、禁止额外字段），`AssistantThreadPanel` 将其渲染为可一键点击的 Liquid Glass 胶囊；点击后直接携带 `suggestion.prompt` 发起下一轮 `assistant.sendMessage`。

#### 3. `ContextBriefService` 跨源关联洞察升级
- **保持 `ContextBriefData` 契约 100% 不变**（`summary`、`workstreams`、`sourceMode`、`generatedAt`），无需修改协议与前端消费结构；
- 将输入聚合层与提示词升级为「跨源关联推理」：综合 `projects.recent`（分支、未提交文件数、最后提交）、`ports.listening`（运行中服务及所属项目）、`chrome.recent`（脱敏后近期资料/文档/PR 域名与标题）、`inbox.recent`（近期下载/截图）与 `activity_events`（切换序列），要求模型提炼**「断点洞察（当前进行到哪一步、跨工具线索如何衔接）+ 下一步焦点动作」**，并在 `workstreams` 中精准绑定关联 `projectId` 与 `filePath`；
- 本地/云端模型不可用时继续无缝回退至确定性 `RuleContextBriefBuilder`。

---

### 3.4 L4：本地优先脱敏偏好记忆（SQLite Migration v3 + 第 15 号工具）

#### 1. SQLite Migration v3 数据模型
在 `macos/Sources/SmartDesktopCore/Storage/SQLiteSchema.swift` 中追加 `migrationV3Statements`（紧接既有 v1 核心表与 v2 `widgets.plugin_id` 迁移）：

```sql
CREATE TABLE IF NOT EXISTS user_memories (
    key        TEXT PRIMARY KEY,          -- 语义化偏好键，1..40 字符
    value      TEXT NOT NULL,             -- 经 PrivacyRedactor 脱敏的偏好值，1..160 字符
    updated_at INTEGER NOT NULL           -- Unix 毫秒时间戳 (TimestampMs)
);
CREATE INDEX IF NOT EXISTS idx_user_memories_updated ON user_memories(updated_at);
```

- **强容量与字段硬约束**：
  - 上限 **16 条**：插入新 `key` 超过 16 条时，按 `updated_at ASC` 自动淘汰最久未更新的记录；更新已有 `key` 时原位覆写并刷新 `updated_at`；
  - `key` 规范化后长度 `1..40` 字符，`value` 长度 `1..160` 字符；
  - `updated_at` 统一使用 `TimestampMs`（Unix 毫秒整数）。

#### 2. 双向 `PrivacyRedactor` 脱敏防线
- **写入前脱敏**：`save_user_preference` 工具执行器在落库前必须先调用 `PrivacyRedactor.redactText` 清洗 `key` 与 `value`；屏蔽主目录绝对路径、隐私黑名单域名与密钥/Token 模式；若清洗后为空字符串则拒绝写入并返回明确工具摘要。
- **注入前二次防御**：从 `user_memories` 读取拼装进 Agent / 生成器 Prompt 前，再次经由统一的 Prompt 脱敏通道处理，确保存量或外部导入数据绝不外泄敏感信息。

#### 3. 第 15 号原子工具与原生设置管理（严守 YAGNI）
- **写入通路（第 15 号工具 `save_user_preference`）**：
  - 追加至 `shared/protocol/events.schema.json#/$defs/AssistantToolName` 末尾（14 → 15 个正交原子工具，依然 100% 排除任意 shell 工具）；
  - 仅在用户明确表达长期审美、布局、工作流或工具习惯偏好时由 Agent 主动调用，不触发 `LockedWidgetGuard`，亦不进入桌面布局 `TurnCheckpoint` 撤销栈（避免撤回一次排版误删长期记忆）。
- **查看与清理通路（原生 SwiftUI 设置页，零 Web RPC）**：
  - 在 `SmartDesktopApp` 原生 SwiftUI `SettingsView` 新增 **「AI 记忆与偏好」** 区块，直连本地 `UserMemoryRepository` 提供全部已保存记忆的透明列表查看、单条删除与一键清空；
  - **YAGNI 决策**：偏好管理属于低频系统隐私控制，留在原生设置面板即可完整覆盖用户透明可控诉求，**不新增任何 `memory.*` Web Bridge RPC**，最小化跨端协议面。

---

### 3.5 单组件严格质量审核门禁（目标 85+ / 准入底线 ≥ 80）与三轮实图精修闭环

针对真实使用中「单组件审核经常停在 50–65 分、改稿盲修且半成品仍被静默放上桌面」的结构性缺陷，本节正式确立 6 项根因修复与强不变量。**遵守 YAGNI 零协议膨胀原则，本闭环全部收敛在原生内核、离屏验证器与沙箱样式注入层，无需修改任何 `shared/` JSON Schema 或新增跨端 RPC。**

#### 1. 修复仿真假重叠扣分（局部轻推同构落位）
- **根因**：此前 `buildSelfCheckCandidateSnapshot`（及新建单组件候选快照构造）在存在 `preferredGrid` 或邻居占位时直接拼接坐标，未执行真实落盘时的局部轻推，导致新组件与未锁定邻居触发假阳性 `dom_overlap`（P0）而被硬封顶在 50–65 分。
- **架构不变量**：`buildSelfCheckCandidateSnapshot`（以及 `WidgetGenerationService` 单组件候选快照构造）在模拟落位前，**必须先通过 `LayoutSolver.resolvePlacementWithLocalReflow` 计算真实局部轻推后的网格拓扑**（严格钉死 `locked == true` 锚点，仅轻推未锁定邻居），使离屏审校快照与真实落盘状态 100% 同构，彻底根除假 `dom_overlap` 与误封顶。

#### 2. 单组件特写捕获与专属五维 100 分评审标尺
- **根因**：此前 `VisualCritiqueService.critique(..., focusWidgetId:)` 调用离屏验证器时未透传 `targetWidgetId: focusWidgetId`，且误用整桌 4-4-4 轨道平衡标尺与 `0.45 / 0.55` 权重评审单个组件，导致优秀单组件因整桌均衡扣分被错杀。
- **架构不变量**：
  - **48px 真实壁纸特写透传**：`VisualCritiqueService.critique(..., focusWidgetId:)` 必须将 `targetWidgetId: focusWidgetId` 传入 `VisualVerifying.verify(snapshot:targetWidgetId:)`，由 `OffscreenVisualVerifier` 裁剪截取带 **48px** 真实桌面壁纸周边环境的单组件特写 PNG（`offscreenDesktopWidgetContextPaddingPx = 48`），并将原始 PNG 字节保留在 Swift 内存态报告字段 `VisualCritiqueReport.capturedPNGData`（即用即释、不经 Bridge 序列化，零 `shared/` 变更）；
  - **单组件专属五维 100 分评审标尺**（`focusWidgetId != nil` 启用独立单组件系统提示词，与整桌轨道平衡提示词彻底解耦）：

| 评审维度 | 满分权重 | 核心核查项 |
| :--- | :---: | :--- |
| **1. 渲染完整性与零溢出** | **25** | 零文字/控件裁切溢出（`overflow_clipping`）、零空白坍塌（`blank_render`）、零运行期报错（`sandbox_runtime_error`） |
| **2. Liquid Glass 质感与对比度** | **25** | 48px 真实壁纸环境下的液态玻璃通透度、正文/图标对比度（≥ WCAG AA）、严禁自带实色不透明硬框或嵌套高模糊 |
| **3. 视觉层次与排版** | **20** | 主次层级清晰、合理留白呼吸、数字指标采用 `SF Mono` + `tabular-nums`、零宿主与沙箱重复顶标 |
| **4. 实用性与交互完成度** | **20** | 真实信号/存储绑定有效、交互控件状态闭环、空态文案清晰且无死按钮 |
| **5. 尺寸适配** | **10** | 信息密度与当前网格 `w×h` 尺幅相称，既无拥挤堆砌也无大片无效留白 |

  - **视觉主导融合权重**：单组件审校采用 **几何 `0.20` + 视觉 `0.80`** 加权融合（整桌布局审校保持既有 **几何 `0.45` + 视觉 `0.55`**），确保单组件评审由真实渲染观感与 DOM 体检主导，不再被整桌轨道对称指标误伤。

#### 3. 三轮带实渲染截图的多模态精修（「看图改稿」）
- **轮次升级**：单组件生成/美化质量闭环由最多 2 轮升级为**最多 3 轮**（第 1 轮初稿审校 + 至多 2 轮多模态精修；整桌布局设计保持最多 2 轮不变）。
- **多模态实图回喂**：第 2、3 轮精修调用生成器时，必须将上一轮离屏渲染特写 PNG（`capturedPNGData` 封装为 `LLMImageAttachment`）+ 精确缺陷列表（含 `P0/P1/P2` 严重度、分类与修改建议）+ 当前网格尺寸（`w×h` 与 `sizeHint`）一并回喂，让模型真正「看图改稿」；纯文本本地通道自动忽略图像附件优雅降级为纯文本缺陷反馈。
- **持续溢出自动晋升尺寸档位**：若 `overflow_clipping` 在**第 2 轮结束后仍持续存在**，且调用方**未指定固定 `preferredGrid`**，第 3 轮自动尝试小幅晋升尺寸档位（**`S → M`**、**`M → L`**）并以升档后网格重新生成与审校，以合理空间余量彻底消除内容裁切（已达 `L` 或显式锁定 `preferredGrid` 时严禁越权改格）。

#### 4. 双阈值严格门禁（85 达标早停 + 80 强制准入红线）
单组件质量门禁与整桌布局通过线（`aestheticPassThreshold = 82`）解耦，在唯一常量文件中明确定义双阈值不变量：
- **目标达标早停线（`widgetQualityPassThreshold = 85`）**：任意轮次达到 **`overallScore ≥ 85` 且零 P0 缺陷**，立即判定通过并早停收敛，节省后续精修耗时与 Token；
- **强制准入底线红线（`widgetQualityMinAcceptScore = 80`）**：最多 3 轮全部完成后对单调择优产生的最高分候选执行最终准入裁决——
  - 仅当 **`overallScore ≥ 80` 且零 P0 缺陷** 时准予落盘推送桌面；
  - 若 3 轮后仍 **`< 80` 或残留任意 P0 缺陷**（含 `overflow_clipping`、`blank_render`、`dom_overlap`、`out_of_bounds`、`sandbox_runtime_error` 或视觉 P0），**一律拒绝落盘**：新建组件不写入 SQLite 亦不污染桌面，改造已有组件保持原组件状态毫发无损，并向 Agent / 前端返回诚实失败结果与完整缺陷明细，**严禁将 50 分半成品静默塞上桌面**。
- **无验证器降级边界**：仅当未注入 `VisualVerifying`（如无头纯单元测试桩）时跳过离屏门禁；生产装配根注入真实 `OffscreenVisualVerifier` 后双阈值红线始终强生效。

#### 5. 精修预算守卫与跨端 RPC 超时对齐

| 参数 / 常量 | 数值 | 语义与守卫规则 |
| :--- | :---: | :--- |
| **单组件 3 轮硬预算** (`widgetVisualRefineBudgetSeconds`) | `240s` | 累计耗时达到 `240s` 时不再发起新一轮精修，以已有最优候选进入 `≥ 80` 且零 P0 最终准入裁决 |
| **单组件条件软预算** (`widgetVisualRefineSoftBudgetSeconds`) | `120s` | **仅当当前最优候选已满足 `overallScore ≥ 80` 且零 P0 缺陷时**触发提前收口落盘；若当前 **`< 80` 或含任意 P0**，在 `240s` 硬预算内**绝不提前放弃精修** |
| **Web Bridge 长任务超时** (`PROMPT_RPC_TIMEOUT_MS`) | `300_000ms` | `canvas/src/bridge/constants.ts` 同步由 `240_000ms` 调升至 `300_000ms`，为单组件 `240s` 硬预算及 Agent 多步工具编排留足端到端超时裕量，防止前端先超时而原生孤儿落盘 |

#### 6. 沙箱排版防误报溢出（默认 Reset + 弹性满高容器）
- **根因**：隔离 `iframe` 中浏览器默认样式为 `h1..h4`、`p`、`ul`、`ol` 赋予非零外边距，在紧凑 Bento 网格卡片内极易撑出多余滚动高度触发假阳性 `overflow_clipping`（P0）。
- **架构不变量**：`canvas/src/widgets/sandbox/sandboxDocument.ts` 在基础样式注入中强制追加：
  - 默认元素外边距清零：`h1, h2, h3, h4, p, ul, ol { margin: 0; }`；
  - 满高弹性容器与内滚工具类：`.sd-widget-root`（满高纵向弹性容器、`min-height: 0`、`overflow: hidden`）与 `.sd-scroll`（自适应剩余空间且内部纵向滚动区、`min-height: 0`），严守 `backdrop-filter: none` 单层模糊红线，从源头消除浏览器默认边距导致的假 `overflow_clipping`。

---

### 3.6 跨端协议增量变更汇总（Contract-First）

| 契约文件 | 变更项 | 兼容性与单一真源核查 |
| :--- | :--- | :--- |
| `shared/protocol/events.schema.json` | `#/$defs/AssistantToolName.enum` 末尾追加 `"save_user_preference"`（14 → 15 项）；同步更新 `description` | 唯一真源；零 Shell 工具；既有 9 事件主题与 `StateSnapshot` 必选字段不变 |
| `shared/protocol/methods.schema.json` | 新增 `#/$defs/AssistantSuggestedAction`（`label: 1..40`, `prompt: 1..300`, `additionalProperties: false`）；在 `AssistantSendMessageResult.properties` 新增**可选** `suggestions`（`array`, `maxItems: 3`, `$ref: #/$defs/AssistantSuggestedAction`） | **100% 向后兼容**（`suggestions` 不加入 `required`，`additionalProperties: false` 不变）；`AssistantToolCallSummary.tool` 继续通过 `$ref: "./events.schema.json#/$defs/AssistantToolName"` 引用唯一真源，零重复枚举；既有 20 RPC 方法名不变 |
| `shared/fixtures/desktop-snapshot.fixture.json` | **无需修改** | `StateSnapshot` 结构无破坏性变更，既有桌面快照夹具 100% 有效 |
| 单组件 85+/80 严格门禁与三轮实图精修闭环 | **无需修改任何 `shared/` Schema（YAGNI 零协议膨胀）** | `capturedPNGData` 仅在 Swift 内存态流转即用即释；拒绝落盘复用既有错误与工具观测通道，零新增 RPC 或事件 |

---

### 3.7 模块分层与单向依赖核查

严格延续既有 SwiftPM 单向依赖红线（`SmartDesktopCore` 零 `AppKit`/`SwiftUI`/`WebKit`；`SmartDesktopLLM` 仅依赖 `SmartDesktopCore`）：

```mermaid
flowchart LR
    subgraph Core["SmartDesktopCore（纯领域 · 零 AppKit/WebKit）"]
        Models["AssistantToolName (15工具)\nAssistantSuggestedAction\nDOMVisualIssueKind (+sandboxRuntimeError)"]
        MemRepo["SQLiteMigrations (v3: user_memories)\nUserMemory / «protocol» UserMemoryStoring"]
        VProto["«protocol» VisualVerifying"]
    end

    subgraph LLM["SmartDesktopLLM（仅依赖 Core · 零 WebKit）"]
        Agent["DesktopAgentService (创造型设计师)\nAgentToolExecutor (15工具 + 局部轻推仿真 + 3轮85+/80门禁)"]
        Gen["WidgetGenerationService (沙箱优先 + 全SDK契约 + 3轮带图精修\n修复 pluginSubscriptions 丢失)\nVisualCritiqueService (48px特写 + 单组件5维0.20/0.80)\nRustPluginGenerationService (复合能力解放)"]
        Brief["ContextBriefService (跨源断点洞察 + 下一步焦点)"]
        Redactor["PrivacyRedactor (记忆落库/注入双脱敏)"]
        GW["LLMGateway (+ 分任务 reasoningEffort / temperature)"]
    end

    subgraph App["SmartDesktopApp（薄 UI 壳 · 装配根）"]
        Verifier["OffscreenVisualVerifier\n(48px 真实壁纸特写 + sd:sandbox:health → sandboxRuntimeError P0)"]
        Settings["SettingsView (「AI 记忆与偏好」查看/删除/清空)"]
        Router["BridgeRouter (透传可选 suggestions)"]
    end

    subgraph Canvas["canvas/src（Web 画布）"]
        Sandbox["sandboxDocument.ts (交互原语 + margin:0/.sd-widget-root/.sd-scroll)\nSandboxWidgetHost (channelToken 校验 sd:sandbox:health)"]
        PromptUI["SmartPromptBar (纯函数动态 4 创意建议 · 300s RPC超时)\nAssistantThreadPanel (suggestions 一键点击发起)"]
    end

    LLM --> Core
    App --> Core
    App --> LLM
    Verifier -. "协议注入" .-> VProto
    Router <--> Canvas
```

---

## 4. 完整 7 步端到端数据流闭环核查

### 链路 A：L1 + L3 创造型对话、动态创意建议与 `suggestions` 一键落地

| 步骤 | 环节 | 关键模型 / 契约 / 边界校验 |
| :--- | :--- | :--- |
| **1. 触发** | 用户呼出 HUD 点击纯函数推导的 4 枚动态建议之一，或直接输入开放/咨询需求 | `StateSnapshot` 纯函数推导（零额外 RPC） |
| **2. 输入与边界校验** | 前端发起 `assistant.sendMessage` → **【信任边界 1：`BridgeRouter`】** 按 `methods.schema.json` 一次性解码强类型参数 | `AssistantSendMessageParams` |
| **3. 上下文聚合与脱敏** | `DesktopAgentService` 聚合活跃/归档组件、6 信号（补全 `chrome.recent`）、`plugins`、`rustToolchain`、`theme` 与经 `PrivacyRedactor` 脱敏的 `userMemories` | 统一原始 `SignalTopic` 键名 + `TimestampMs` |
| **4. 分档推理与工具执行** | `LLMGateway(.agentStep, temp=0.35)` 规划步骤 → **【信任边界 2：`AgentStepCodec`】** 校验 15 工具白名单与 `suggestions(0..3)`；开放需求委派 `design_widget`（`temp=0.55`, `medium`, 16KB 软上限，保留 `pluginSubscriptions`）并落位，首次写变更压入 10 轮撤销栈 | `AssistantToolName`（15 项）、`GeneratedWidgetDraft`、`AssistantSuggestedAction` |
| **5. Bridge 同步** | `BridgeRouter` 推送 `assistant.progress` 并返回 `AssistantSendMessageResult`（含权威 `StateSnapshot` 与可选 `suggestions`） | `AssistantSendMessageResult` |
| **6. 画布渲染** | **【信任边界 3：`assistantValidators.ts`】** 一次性校验入站结果（含可选 `suggestions` ≤ 3 项与字段长度）；画布更新组件并渲染回复气泡与提案胶囊 | `AssistantThreadPanel` |
| **7. 用户反馈与闭环** | 用户点击提案胶囊直接以 `suggestion.prompt` 发起下一轮 `assistant.sendMessage`，或点击撤销触发 `assistant.undoTurn` 原子回滚 | 零死字段、零断链 |

### 链路 B：L2 沙箱 `sd:sandbox:health` 零降权上报与单组件 85+/80 三轮实图精修闭环

| 步骤 | 环节 | 关键模型 / 契约 / 边界校验 |
| :--- | :--- | :--- |
| **1. 触发与局部轻推仿真** | `AgentToolExecutor`（`design_widget` / `beautify_or_edit_widget`）或 `WidgetGenerationService` 生成单组件初稿，先经 `LayoutSolver.resolvePlacementWithLocalReflow` 构造真实局部轻推候选快照，消除假 `dom_overlap` | `VerifiedWidgetDraft`（已过 `SandboxCodeAuditor`） |
| **2. 离屏特写挂载与排版防误报** | `VisualCritiqueService.critique(..., focusWidgetId:)` 透传 `targetWidgetId: focusWidgetId` 调起 `OffscreenVisualVerifier` 离屏渲染；`SandboxWidgetHost` 注入零 `backdrop-filter` 交互原语、默认 `h1..h4, p, ul, ol { margin: 0 }` 与 `.sd-widget-root` / `.sd-scroll` 容器类及随机 `channelToken` | `iframe sandbox="allow-scripts"` + `strict_no_network`（零降权） |
| **3. 沙箱自检与 48px 特写捕获** | 沙箱内捕获 `window.onerror` / `unhandledrejection` 及空屏/溢出并签名上报 `sd:sandbox:health`；离屏验证器同步裁剪带 48px 真实壁纸环境的单组件特写 PNG | 隔离通道签名防伪造；`offscreenDesktopWidgetContextPaddingPx = 48` |
| **4. 专属五维评审与视觉主导融合** | **【信任边界：`SandboxWidgetHost` `postMessage` 入口】** 验真健康帧并映射 `DOMVisualIssueKind.sandboxRuntimeError`（P0）；`VisualCritiqueService` 启用单组件五维 100 分评审标尺与 **几何 0.20 + 视觉 0.80** 权重评分，保留内存态 `capturedPNGData` | `VisualCritiqueReport`（含内存态 `capturedPNGData`） |
| **5. 三轮看图精修与升档策略** | 若未达标（`< 85` 或含 P0）且未触及 `240s` 硬预算（`120s` 软预算仅在已 `≥ 80` 且零 P0 时提前收口），携带上一轮特写 PNG + 精确缺陷列表 + 网格尺寸回喂生成器执行至多 2 轮精修（共 ≤ 3 轮）；第 2 轮后仍 `overflow_clipping` 且未指定固定 `preferredGrid` 时，第 3 轮自动升档 `S→M` / `M→L` | 复过 `SandboxCodeAuditor` 与离屏复检；单调择优 |
| **6. 严格 80 分准入裁决与同步** | 达到 `≥ 85` 且零 P0 立即早停收敛，或 3 轮后最优候选满足 `≥ 80` 且零 P0 才原子落盘 SQLite 并推送 `StateSnapshot`；否则**一律拒绝落盘**（保留原桌面毫发无损）并返回诚实失败结果与缺陷详情 | `widgetQualityPassThreshold = 85` / `widgetQualityMinAcceptScore = 80` |
| **7. 超时对齐与运行期兜底** | Web Bridge `PROMPT_RPC_TIMEOUT_MS = 300_000ms` 完整兜底原生 `240s` 硬预算；日常运行若遇异常信号边界导致沙箱错误，宿主凭 `sd:sandbox:health` 持续可观测诊断 | 零断链、零 50 分半成品上桌 |

### 链路 C：L4 本地脱敏偏好记忆写入、注入与原生管理

| 步骤 | 环节 | 关键模型 / 契约 / 边界校验 |
| :--- | :--- | :--- |
| **1. 触发** | 用户在对话中明确表达长期习惯（如「我喜欢极简深色高信息密度组件」「默认优先用 Cursor」） | `assistant.sendMessage` |
| **2. 工具调度** | Agent 调用第 15 号原子工具 `save_user_preference({ key, value })` | `events.schema.json#/$defs/AssistantToolName` |
| **3. 单一信任边界校验与脱敏** | 执行器一次性校验 `key(1..40)` / `value(1..160)` 并调用 `PrivacyRedactor.redactText` 脱敏路径/域名/凭据；清洗为空则拒绝落盘 | `PrivacyRedactor` |
| **4. 持久化存储** | `UserMemoryRepository` 在 SQLite v3 `user_memories` 执行 upsert，写入 `updated_at: TimestampMs`，超过 16 条按 `updated_at ASC` 淘汰最旧项 | SQLite Migration v3 |
| **5. 后续上下文注入** | 新会话或后续轮次启动时读取 `user_memories`（二次脱敏确认），注入 `DesktopAgentService` 与 `WidgetGenerationService` 系统上下文 | 跨会话稳定个性化 |
| **6. 透明反馈** | Agent 在 `toolCalls` 与回复中明确告知已记住该偏好 | `AssistantToolCallSummary(tool: "save_user_preference")` |
| **7. 用户可控清理** | 用户在原生 SwiftUI 设置页「AI 记忆与偏好」直接查看全部条目、单条删除或一键清空，立即从 SQLite 移除（零多余 Web RPC） | 原生闭环、严守 YAGNI |

### 反腐化与一致性核查结论
- **零断链 / 零死字段**：新增枚举项 `"save_user_preference"` 与可选结构 `AssistantSuggestedAction`（`label` / `prompt`）均有明确的生产者、唯一校验边界与消费者，无占位字段；单组件质量门禁与三轮实图精修闭环零新增 `shared/` 协议字段。
- **零重复枚举**：`AssistantToolName`（15 项）依然唯一声明于 `shared/protocol/events.schema.json`，`methods.schema.json` 通过 `$ref` 复用。
- **零单位错配**：`user_memories.updated_at` 统一使用 Unix 毫秒 `TimestampMs`，沙箱体积硬/软阈值统一字节（`65536` / `16384`），单组件精修硬/软预算统一秒（`240s` / `120s`）与 Web Bridge 长超时毫秒（`300_000ms`）严格对齐，单组件特写环境边距统一像素（`48px`），融合权重（`0.20` / `0.80`）与质量阈值（`85` / `80`）全部收敛至各模块唯一 `Constants.swift` / `constants.ts`。

---

## 5. 风险与缓解措施

| 风险 | 缓解措施 |
| :--- | :--- |
| 放宽创造主动性与沙箱优先导致单轮耗时上升或生成低质卡片 | 开放需求限制单轮最多创造 1–2 个互补组件；L2 `sd:sandbox:health` + `OffscreenVisualVerifier` 创建后 P0 自愈闭环拦截运行期异常；保留 10 轮 `TurnCheckpoint` 一键原子撤销 |
| 沙箱内引入更多交互样式破坏 Apple Liquid Glass 单层模糊性能红线 | 所有注入交互原语硬性锁定 `backdrop-filter: none`，且受 `SandboxCodeAuditor` 静态审计与视觉回归基线双重把关 |
| `user_memories` 被注入敏感密钥、路径或噪声撑爆 Prompt 上下文 | 硬上限 16 条（LRU 淘汰）、`key ≤ 40` / `value ≤ 160` 截断限制；落库与注入前双经 `PrivacyRedactor` 脱敏；原生设置页随时可审可删可清空 |
| 部分 CLI 或轻量本地模型不支持自定义 `reasoningEffort` / `temperature` | 通道适配层按能力优雅降级忽略未支持参数，绝不因参数不支持导致调用失败 |
| `save_user_preference` 被滥用或绕过锁定安全防线 | `save_user_preference` 仅写 `user_memories` 表，不触碰任何组件状态；`LockedWidgetGuard` 与 6 项 `SafeAction` 白名单、零 Shell 红线保持 100% 不变 |
| 80 分强制准入红线与 3 轮看图精修增加耗时或偶发拒盘 | `≥ 85` 且零 P0 立即早停、`120s` 条件软预算仅在已 `≥ 80` 且零 P0 时提前收口、`240s` 硬预算封顶并同步 `PROMPT_RPC_TIMEOUT_MS = 300_000ms`；第 2 轮后持续 `overflow_clipping` 自动升档 `S→M` / `M→L` 提高收敛率；拒盘时向用户/Agent 诚实反馈具体缺陷且绝不破坏原有桌面组件 |

---

## 6. 上下游角色衔接点

- **`smartdesktop-native-dev`**：
  - `SmartDesktopCore`：更新 `AssistantToolName`（新增 `saveUserPreference = "save_user_preference"`）、新增 `AssistantSuggestedAction` 与 `AssistantSendMessageResult.suggestions`、扩展 `DOMVisualIssueKind.sandboxRuntimeError`、在 `VisualCritiqueReport` 保留内存态可选 `capturedPNGData: Data?`（不序列化出 Bridge）、落地 SQLite Migration v3 `user_memories` 表与 `UserMemoryRepository`（上限 16 条 LRU）。
  - `SmartDesktopLLM`：在 `LLMRequest` 与四通道适配分任务推理力度与差异化温度；重构 `DesktopAgentService` / `AgentPromptBuilder` / `AgentStepCodec` / `AgentToolExecutor`（15 工具、`suggestions`、全局 5 维视野）；落地 **单组件严格质量审核门禁与三轮实图精修闭环**：`buildSelfCheckCandidateSnapshot` / 候选快照接入 `LayoutSolver.resolvePlacementWithLocalReflow` 消除假 `dom_overlap`，`VisualCritiqueService.critique(..., focusWidgetId:)` 透传 `targetWidgetId: focusWidgetId` 启用 48px 特写 + 专属单组件五维 100 分评审标尺 + `0.20 / 0.80` 视觉主导权重，`WidgetGenerationService` / `AgentToolExecutor` 升级最多 3 轮带 `capturedPNGData` 看图改稿、第 2 轮后持续 `overflow_clipping` 且无固定 `preferredGrid` 时自动升档 `S→M` / `M→L`、强制 `widgetQualityPassThreshold = 85` 早停与 `widgetQualityMinAcceptScore = 80`（含零 P0）拒绝落盘门禁、以及 `240s` 硬预算 / `120s` 条件软预算守卫；修复 `GeneratedWidgetDraft.deduplicatedCapabilities` 丢失 `pluginSubscriptions` 的 Bug；解放 `RustPluginGenerationService` 复合能力声明；升级 `ContextBriefService` 为跨源断点洞察简报；接入 `PrivacyRedactor` 记忆双脱敏。
  - `SmartDesktopApp`：在 `OffscreenVisualVerifier` 支持按 `targetWidgetId` 裁剪 48px 真实壁纸特写并采集 `sd:sandbox:health` 映射为 `DOMVisualIssueKind.sandboxRuntimeError`；在 SwiftUI `SettingsView` 新增「AI 记忆与偏好」查看/删除/清空界面。
- **`smartdesktop-canvas-dev`**：
  - `canvas/src/bridge/`：在 `types.ts`、`constants.ts`（含 `PROMPT_RPC_TIMEOUT_MS = 300_000` 对齐原生 240s 单组件硬预算）与 `assistantValidators.ts` 同步第 15 号工具 `save_user_preference` 与可选 `suggestions` 的单一入口校验与 Mock 响应支持。
  - `canvas/src/widgets/sandbox/`：在 `sandboxDocument.ts` 注入零 `backdrop-filter` Liquid Glass 交互原语、默认元素外边距清零（`h1..h4, p, ul, ol { margin: 0 }`）、`.sd-widget-root` / `.sd-scroll` 满高弹性容器类与 `channelToken` 认证 `sd:sandbox:health` 上报脚本；在 `SandboxWidgetHost.tsx` / `sandboxBoundaryHandlers.ts` 验真健康帧并暴露给离屏 DOM 体检。
  - `canvas/src/features/prompt-bar/`：落地纯函数动态 4 创意 HUD 建议推导器，并在 `AssistantThreadPanel` 渲染 `suggestions` 一键点击发起创造。
- **`smartdesktop-qa`**：
  - 同步 `tests/contract/constants.py` 与 `tests/contract/dataflow_checks.py`（升级期望至 15 工具、补充 `AssistantSuggestedAction` 与 `suggestions` 正负例及跨文件 `$ref` 闭环校验）；
  - 补齐 `GeneratedWidgetDraft` 保留 `pluginSubscriptions`、`user_memories` Migration v3 / 16 条 LRU / `PrivacyRedactor` 脱敏、`sd:sandbox:health` → `sandboxRuntimeError` 链路、单组件严格 85+/80 门禁与三轮带图精修（含局部轻推防假重叠、特写透传与 `0.20/0.80` 权重、第 3 轮溢出升档、`< 80` 或 P0 拒绝落盘、`240s/120s` 预算守卫、沙箱 `margin:0` 与 `.sd-widget-root`/`.sd-scroll` 注入）及前端动态 4 创意建议的单元/集成测试，并全绿通过 `./scripts/check-standards.sh`、`./scripts/test-fast.sh` 与 `./scripts/test-e2e-visual.sh`。
