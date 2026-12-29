# ADR-0005：美化终检自动生图替换不搭配桌面壁纸架构

- **状态**：已采纳（Accepted）
- **日期**：2026-12-29
- **决策角色**：`smartdesktop-architect`（系统架构师）
- **关联文档**：[01-product-design.md](../01-product-design.md) · [02-architecture.md](../02-architecture.md) · [03-code-structure-and-standards.md](../03-code-structure-and-standards.md) · [06-liquid-glass-design-spec.md](../06-liquid-glass-design-spec.md) · [ADR-0001](./ADR-0001-hybrid-swift-webview-architecture.md) · [ADR-0002](./ADR-0002-subscription-cli-and-local-llm-providers.md) · [ADR-0003](./ADR-0003-visual-verified-ai-layout-and-bento-widgets.md) · [ADR-0004](./ADR-0004-conversational-desktop-agent-and-tool-calling.md)

---

## 1. 背景与核心问题

在 [ADR-0003](./ADR-0003-visual-verified-ai-layout-and-bento-widgets.md) 与 [ADR-0004](./ADR-0004-conversational-desktop-agent-and-tool-calling.md) 建立「双层可视化验证」与「对话式桌面 Agent」后，美化桌面管线已能保障 Bento 轨道对齐、零重叠与零 DOM 溢出裁切。但在真实 macOS 桌面场景下，影响整体视觉融合度的最后一环仍存在三类缺口：

1. **离屏可视化终检缺少真实壁纸上下文**：`OffscreenVisualVerifier` 此前以通用底色/渐变渲染离屏画布，无法真实反映当前 macOS 桌面壁纸与 Apple Liquid Glass 小组件在明暗对比度、色彩和谐度及中央视觉焦点上的实际搭配效果。
2. **壁纸与小组件冲突时缺乏闭环修复能力**：当终检发现当前壁纸过于杂乱、高饱和抢眼或与浅/深色毛玻璃可读性冲突时，系统无法自动调用生图模型生成 16:9 适配壁纸并完成安全替换、主题重采样与可回滚保护。
3. **三类生图通道的实机执行协议差异显著**：本机零费订阅 CLI（Antigravity `agy` 的 `image-generator` / Nano Banana 3、Codex `codex` 的 `image_gen__imagegen` / GPT Image 2）与云端 REST API（Google AI Studio Gemini Nano Banana）在沙箱隔离、产物落盘路径及容量受限故障表现上截然不同，必须沉淀统一强类型抽象与单边界校验，同时严守跨端协议最小化（YAGNI）、模块单向依赖与「生图失败绝不阻断布局落盘」的韧性红线。

---

## 2. 备选方案对比与 YAGNI 权衡

| 维度 | 方案 A：新增多组壁纸 Bridge RPC（`wallpaper.generate` / `apply` / `restore`）与 `wallpaper.updated` 事件 | 方案 B：仅在回复文案中建议用户手动更换壁纸 | 方案 C（采纳）：复用既有事件通道 + 仅扩第 13 工具 `generate_and_apply_wallpaper` + 终检自动闭环 |
| :--- | :--- | :--- | :--- |
| **跨端协议收敛度（YAGNI）** | 破坏既有 15 RPC / 6 事件精简边界，增加双端编解码、Mock 与契约维护面 | 协议零变动，但无法自动化闭环修复视觉冲突 | **100% 向后兼容、零新增 RPC/事件**：复用既有 `theme.updated`、`planner.status`、`assistant.progress`，仅在单一真源 `AssistantToolName` 增量扩展第 13 个工具 |
| **原生与 Web 融合一致性** | 壁纸状态在 Web 侧形成第二份事实源，易与系统 `AppearanceMonitor` 脱节 | 依赖人工切换 | 壁纸替换或恢复后由 `DesktopWallpaperManager` 将实际目标壁纸 `URL` 直传至 `AppearanceMonitor.refreshAndEmitIfNeeded(overrideWallpaperURL:)`，消除 `WallpaperAgent` IPC 异步竞态并经既有 `theme.updated` 毫秒级驱动画布 Liquid Glass 自适应参数；原生设置页直连 `WallpaperManaging`，无需绕行 Web Bridge |
| **模块单向依赖与可测性** | 易将 `NSWorkspace` 逻辑泄漏至核心或桥接层 | 无新依赖但体验断层 | `SmartDesktopCore` 仅声明纯领域 `WallpaperManaging` 外部 I/O 协议与 `WallpaperImageValidator`（零 AppKit/WebKit）；`SmartDesktopLLM` 仅声明 `ImageGeneratingProvider`（零 AppKit/WebKit）；`SmartDesktopApp` 实现 `DesktopWallpaperManager` 并在装配根注入 |
| **回滚安全性与故障韧性** | 多端状态回滚难以原子对齐 | 无自动变更 | 对话入口仅在生图成功、即将应用壁纸前记录 `DesktopCheckpoint.previousWallpaperPath`（首次写入锁死初始原壁纸，生图失败不产生伪撤销），纳入 `assistant.undoTurn` 一键原子回滚；直接美化在布局立即返回后以可取消后台异步任务执行换壁纸，任意故障优雅降级绝不阻断布局落盘 |

---

## 3. 架构决策

### 3.1 跨端协议最小增量契约（100% 向后兼容）

严格遵循 Contract-First 与 YAGNI 原则，**不新增任何 RPC 方法（维持 15 个 RPC），不新增任何事件主题（维持 6 个事件）**：

1. **`shared/protocol/events.schema.json`（唯一真源枚举扩展）**：
   - 在 `$defs/AssistantToolName` 枚举中增量新增第 13 个正交原子工具：`"generate_and_apply_wallpaper"`；
   - 更新 `$defs/AssistantToolName.description` 为 13 个正交原子工具说明。
2. **`shared/protocol/methods.schema.json`（零修改、零重复定义）**：
   - `AssistantToolCallSummary.tool` 已通过 `$ref: "./events.schema.json#/$defs/AssistantToolName"` 引用唯一真源，自动获得第 13 个工具合法性校验。
3. **既有事件通道复用约定**：
   - **`theme.updated`**：壁纸替换或恢复后由 `DesktopWallpaperManager` 回调将实际生效/恢复的目标壁纸 `URL` 直接透传至 `AppearanceMonitor.refreshAndEmitIfNeeded(overrideWallpaperURL:)`，直接基于该 `URL` 采样新壁纸 `wallpaperTone` 与 `wallpaperLuminance` 并推送给 Web 画布与设置页实时预览，彻底消除 macOS `WallpaperAgent` IPC 异步生效竞态，零冗余事件主题；
   - **`planner.status`**：直接美化管线原子提交最优布局并立即返回最新快照后，在可取消的后台异步换壁纸任务中沿用 `targetWidgetId: "layout-plan"`、`state: "generating"` 广播生图与替换进度，终态汇总于 `state: "ready"`（200 字符内）；
   - **`assistant.progress`**：对话 Agent 调度第 13 工具时，沿用既定 `tool_running` / `tool_done` / `tool_error` 阶段携带 `tool: "generate_and_apply_wallpaper"` 推送实时进度。
4. **工具安全边界**：
   - `generate_and_apply_wallpaper` 仅负责按提示词生成栅格图片、落盘至受控应用目录并替换桌面壁纸，不触碰任何小组件坐标、内容或锁态，因此**不纳入 `LockedWidgetGuard` 的 4 类涉锁拦截集合**（`archive` / `delete` / `move_resize` / `arrange_layout`）；
   - 严禁接受任意外部 URL 下载、任意 Shell 参数或任意路径覆写。

---

### 3.2 双美化入口端到端闭环

```mermaid
flowchart TD
    subgraph Entry1["入口 1：对话式桌面 Agent (DesktopAgentService)"]
        A1["capture_desktop_snapshot\n(含真实桌面壁纸离屏合成)"]
        A2["视觉搭配判断 / 用户显式请求\n(受 autoReplaceWallpaperOnBeautify 约束)"]
        A3["调用第 13 工具\ngenerate_and_apply_wallpaper"]
        A4["仅在生图成功、即将应用壁纸前记录\nDesktopCheckpoint.previousWallpaperPath\n(首次锁死初始壁纸 · 失败不产生伪撤销)"]
        A1 --> A2 --> A3 --> A4
    end

    subgraph Entry2["入口 2：直接美化布局管线 (AILayoutDesignService)"]
        B1["最多 2 轮布局生成 + 离屏渲染\n(真实壁纸合成) + VisualCritiqueService"]
        B2["产出 WallpaperHarmonyAssessment\n(score / mismatch / reason / recommendedPrompt)"]
        B3["原子落盘最优布局并立即返回快照\n(彻底避免阻塞 240s RPC)"]
        B4["mismatch == true || score < 72 且开关开启?\n可取消后台异步生图替换\n(planner.status + theme.updated · 失败仅记诊断)"]
        B1 --> B2 --> B3 --> B4
    end

    subgraph Shared["统一生图与原生壁纸闭环"]
        GW["LLMGateway.generateImage\n(.llmUnavailable / .llmInvalidOutput / 意外 I/O 均切换)"]
        VAL["路径安全门禁 (realpath/常规文件/白名单/预读上限)\n+ WallpaperImageValidator (魔数 1KB..32MB)"]
        MGR["DesktopWallpaperManager\n(唯一文件名 · 保留 12 张 · NSWorkspace · 透传 URL)"]
        MON["AppearanceMonitor.refreshAndEmitIfNeeded(\noverrideWallpaperURL:) -> theme.updated"]
        GW --> VAL --> MGR --> MON
    end

    A3 --> GW
    B4 --> GW
```

#### 入口 1：对话式桌面 Agent（`DesktopAgentService`）
1. **真实壁纸离屏合成**：`OffscreenVisualVerifier` 在离屏捕获整桌画布时，读取当前屏幕真实 macOS 桌面壁纸并生成低内存缩略图合成为离屏画布背景层；在无头测试环境或壁纸不可读时，自动平滑回退至基于 `ThemeState` 的渐变背景。
2. **视觉感知与触发条件**：Agent 调用 `capture_desktop_snapshot` 即可同时检视真实壁纸与 Liquid Glass 组件的对比度、色调与 4-4-4 中央视觉留白效果。当满足以下任一条件时，可调用第 13 个原子工具 `generate_and_apply_wallpaper`：
   - 审校发现当前壁纸与组件风格/对比度明显不搭配，且 `UserPreferences.autoReplaceWallpaperOnBeautify == true`；
   - 用户在对话中显式要求生成或更换一张适配桌面壁纸。
3. **工具入参与原子撤销**：
   - `AgentToolArguments` 新增 `.generateAndApplyWallpaper(prompt: String, styleHint: String?, aspectRatio: String?)`（`aspectRatio` 缺省 `"16:9"`），经 `AgentStepCodec` 单信任边界校验长度与合法性；
   - **`DesktopCheckpoint.previousWallpaperPath` 精准记录契约**：仅在 `generate_and_apply_wallpaper` **生图成功、即将应用新壁纸前**写入本轮检查点（若该轮因纯小组件编辑已存在检查点且 `previousWallpaperPath == nil`，则补录应用前当前原壁纸路径；若同轮多次换壁纸，**首次写入即锁死本轮初始原壁纸**，避免覆盖为中间产物）。纯小组件编辑场景下 `previousWallpaperPath` 始终保持 `nil`；生图失败或通道不可用时**绝不提前写入或创建空检查点**，彻底杜绝产生伪可撤销状态；
   - 用户调用 `assistant.undoTurn` 时，连同 `activeWidgets` / `archivedWidgets` 与 `previousWallpaperPath` 一并原子回滚，并由 `DesktopWallpaperManager` 透传被恢复壁纸 `URL` 触发 `AppearanceMonitor.refreshAndEmitIfNeeded(overrideWallpaperURL:)` 同步画布主题。

#### 入口 2：直接美化布局管线（`AILayoutDesignService` + `VisualCritiqueService`）
1. **多模态壁纸搭配评估模型（`WallpaperHarmonyAssessment`）**：
   - 在 `SmartDesktopCore` 定义强类型 `WallpaperHarmonyAssessment: Codable, Sendable, Equatable` 并作为可选属性 `wallpaperHarmony: WallpaperHarmonyAssessment?` 扩展 `VisualCritiqueReport`（默认 `nil`，100% 兼容既有调用与离线纯几何降级模式）：
     - `score: Int`（`0...100`，单边界钳制）
     - `mismatch: Bool`（是否与当前 Liquid Glass 小组件风格、明暗对比度或构图明显不搭配）
     - `reason: String?`（中文简短不搭配原因）
     - `recommendedPrompt: String?`（结合当前 `ThemeState` 外观/强调色与中央净空 Bento 构图给出的英文/中文壁纸生图提示词）
   - `VisualCritiqueService` 的多模态 Vision 提示词与 JSON Schema 同步包含 `wallpaperHarmony` 对象；当本地纯文本模型或无离屏截图降级时，`wallpaperHarmony` 为 `nil`，不误触发替换。
2. **终检后条件自动替换与非阻断后台异步闭环**：
   - **触发口径（单一真源）**：`AILayoutDesignService.shouldReplaceWallpaper` 判定条件统一为 `wallpaperHarmony.mismatch == true || wallpaperHarmony.score < 72`（阈值引用 `CoreConstants.wallpaperHarmonyMinScore`），且需同时满足用户偏好 `autoReplaceWallpaperOnBeautify == true` 及已注入 `WallpaperManaging`；
   - **非阻断异步语义（彻底避免阻塞 240s RPC）**：`AILayoutDesignService` 在完成最多 2 轮可视化验证并**先原子落盘最优布局**后，**立即向画布返回最新 `StateSnapshot`**，完成 `widget.submitPrompt` RPC；命中触发条件时，将不搭配壁纸的生图与替换调度至**可取消的后台异步任务**（新一次美化触发或服务终止时取消前序未完成任务），在后台通过既有 `planner.status`（`targetWidgetId: "layout-plan"`，`state: .generating` → 终态 `.ready`）广播进度与结果；调用 `LLMGateway.generateImage`（`recommendedPrompt` 缺省回退至结合当前 `ThemeState` 构造的确定性 Liquid Glass 适配提示词）并经 `WallpaperManaging.applyGeneratedWallpaper` 应用壁纸，随后经 `DesktopWallpaperManager` 回调透传实际目标壁纸 `URL` 至 `AppearanceMonitor.refreshAndEmitIfNeeded(overrideWallpaperURL:)` 推送 `theme.updated`；
   - **零阻断降级硬红线**：后台生图全通道不可用、超时、被取消、返回空路径/非法字节或 `NSWorkspace` 替换失败时，仅记录脱敏诊断日志与警告并推送终态说明，**绝不影响、阻塞或回滚已提交返回给画布的桌面布局结果**。

---

### 3.3 经实机验证的三通道生图契约与网关路由

在 `SmartDesktopLLM` 中新增：
- 任务类型：`LLMTaskKind.wallpaperImageGen = "wallpaper_image_gen"`（共 7 类任务，统一接入 `DiagnosticsRecorder` 路由日志统计）；
- 独立生图协议：`ImageGeneratingProvider: Sendable`（接口隔离，仅由支持生图的三通道实现，不强迫纯文本 `LocalLLMProvider` 伪实现）；
- 强类型载荷：`LLMImageGenerationRequest`（`prompt`, `aspectRatio`, `appearance`, `timeoutSeconds`, `preferredModel?`）与 `LLMImageGenerationResponse`（`providerId`, `modelName`, `imageData: Data`, `mimeType: String`, `summary: String?`, `latencyMs: Int`）。

#### 三条经实机验证的生图通道契约

| 通道 Provider | 生图引擎与凭据 | 零 Shell 拼接调用契约与产物定位规则 | 实机验证关键行为、安全边界与故障切换 |
| :--- | :--- | :--- | :--- |
| **`AntigravityCLIProvider`** (`agy`) | **Nano Banana 3**（内置 `image-generator` 子代理，复用本机订阅零 API 费） | `agy --output-format json --json-schema <schemaJSON> --disable-slash-commands --sandbox --effort low --print-timeout <sec>s [--model <m>] --print <prompt>`；在独立空临时目录运行，`defer` 清理。提示词明确指示调用内置 `image-generator` 子代理生成 16:9 宽屏 macOS Liquid Glass 适配壁纸，并返回 `{"imagePath":"<绝对路径>","summary":"..."}` | **实机已验证**：`--sandbox` 下可正常调用 `image-generator`；上游容量受限（如 `503 UNAVAILABLE`）时，外层 JSON 可能仍返回成功态而 `structured_output.imagePath` 为 `""`。**安全与降级契约**：读盘前必须通过符号链接解析、常规文件检查、允许根目录白名单（仅限 `tempDir`、系统临时目录及受控 Antigravity/Gemini 产物目录）与预读体积上限（`1KB...32MB`）；凡 `imagePath` 为空、越界、非常规文件、超限或不可读，均转为 `SmartDesktopError.llmUnavailable` 触发故障切换 |
| **`CodexCLIProvider`** (`codex`) | **GPT Image 2**（内置 `image_gen__imagegen` 工具，复用 Codex 订阅无需 `OPENAI_API_KEY`） | `codex exec -C <emptyTempDir> --ephemeral --skip-git-repo-check -s read-only --ignore-user-config --ignore-rules --no-subagents --effort low --enable image_generation --json --output-schema <schemaFile> -o <outputFile> <prompt>`；保持 `-s read-only` 零 Shell 执行，并保留旧版 CLI 不支持隔离参数时自动去掉隔离参数降级重试的兼容路径；`defer` 清理 `emptyTempDir` | **实机已验证**：`codex exec --json` 首行输出 `{"type":"thread.started","thread_id":"<id>"}`，内置 `image_gen__imagegen` 将 PNG 落盘于 `$CODEX_HOME/generated_images/<thread_id>/exec-*.png`（默认 `~/.codex/generated_images/<thread_id>/`）。**安全定位优先级**：`thread_id` 仅接受安全单段标识（`^[A-Za-z0-9._-]+$`，禁 `/`、`\`、`..`），并在 realpath 上二次前缀校验位于 `generated_images` 根目录内；① 该线程目录最新合法栅格图 → ② `outputFile` JSON 中 `imagePath` → ③ `emptyTempDir` 最新合法栅格图；所有读盘前均须通过 `tempDir` / `$CODEX_HOME/generated_images/<thread_id>` 白名单、符号链接解析、常规文件与预读体积上限（`1KB...32MB`）校验，未命中抛出 `SmartDesktopError.llmUnavailable` 触发故障切换 |
| **`GeminiAPIProvider`**（Google AI Studio） | **Nano Banana REST API**（云端/兜底通道，默认 `gemini-2.5-flash-image`，可在 `AIProviderPreferences.geminiImageModel` 覆写） | `POST {baseURL}/{geminiImageModel}:generateContent`；发请求前先校验 `geminiImageModel` 路径段合法性，API Key 严格从 macOS Keychain 读取并仅经 `x-goog-api-key` 请求头传递；请求体携带 `generationConfig: { responseModalities: ["IMAGE", "TEXT"], imageConfig: { aspectRatio: <mappedRatio> } }` | **宽高比兼容与载荷保护**：对 `"16:10"` 等 Gemini `imageConfig.aspectRatio` 不支持的比值安全映射为 `"16:9"`；解码响应 `candidates[0].content.parts[*].inlineData.data` 前先校验 Base64 预解码长度上限（按 `32MB` 原始图像对应上限拦截），防止畸形超大响应引发解码 OOM；未配置 Key、非法模型名、HTTP 401/403/429/5xx 或缺少合法图像分片均映射为 `SmartDesktopError.llmUnavailable` |

#### CLI 产物路径读取与云端参数安全边界
为杜绝模型输出受控路径篡改造成的任意本地文件读取（LFI）、符号链接逃逸以及读取 `/dev/zero`/FIFO/超大文件引发的 OOM 或设备挂起 DoS，三通道在调用 `Data(contentsOf:)` 或 Base64 解码前强制执行以下单边界守卫：
1. **CLI 产物安全读盘四重门禁**：
   - **符号链接解析**：先对候选文件路径与允许根目录执行 `resolvingSymlinksInPath()`，杜绝经符号链接跳出白名单目录；
   - **常规文件检查**：校验解析后目标为常规文件（`isRegularFile == true`），明确拒绝目录、字符/块设备、FIFO 命名管道及符号链接逃逸；
   - **受控允许根目录白名单校验**：仅允许真实路径严格落于受控目录内——`CodexCLIProvider` 仅限 `tempDir` 与 `$CODEX_HOME/generated_images/<thread_id>`；`AntigravityCLIProvider` 仅限 `tempDir`、系统临时目录及受控 Antigravity/Gemini 产物目录；
   - **预读文件体积上限**：在将文件读入内存前先经文件属性校验大小处于 `1KB...32MB`（`1_024...33_554_432` 字节），超限或不足直接拒绝读取。
2. **Codex `thread_id` 路径遍历防护**：
   - `CodexCLIProvider.extractThreadId` 仅接受匹配安全单段标识符 `^[A-Za-z0-9._-]+$` 的 `thread_id`（严格禁止 `/`、`\`、`..`），并在拼接 `$CODEX_HOME/generated_images/<thread_id>` 后对 `resolvingSymlinksInPath()` 结果执行二次前缀校验，确保目录严格位于 `generated_images` 根目录之内。
3. **Gemini REST 兼容与防注入/防 OOM 守卫**：
   - 校验 `geminiImageModel` 为单一合法路径段（禁止 `/`、`..`、`?`、`#` 与空白字符）；
   - 将 `"16:10"` 等 Gemini 不支持的画幅比值安全映射为 `"16:9"` 后再发请求；
   - 对 `inlineData.data` 执行 Base64 预解码长度上限校验，超限即拒绝解码并回落为 `SmartDesktopError.llmUnavailable`。

#### `LLMGateway.generateImage` 路由矩阵与故障切换契约

- **全故障安全切换语义**：在有序候选降级链中，凡单通道抛出 `SmartDesktopError.llmUnavailable`、`SmartDesktopError.llmInvalidOutput`（如上游产出坏图/截断图未通过 `WallpaperImageValidator`）或单通道意外 I/O 异常（非 `CancellationError`），`LLMGateway.generateImage` 均向 `DiagnosticsRecorder` 记录本次路由失败诊断，并**自动故障切换至下一候选通道**；仅当外层任务被取消时立即透传取消，或全候选耗尽后统一抛出 `SmartDesktopError.llmUnavailable`。

| `LLMRouteMode` | 生图候选降级链 | 隐私与降级说明 |
| :--- | :--- | :--- |
| **`hybrid`**（默认） | 订阅 CLI 主备（按 `primaryCLI` 排 `agy ⇄ codex`）→ `GeminiAPIProvider` | 零费订阅优先，单通道遇 `.llmUnavailable`（含 `agy` 503 空 `imagePath`）、`.llmInvalidOutput`（坏图/截断图）或意外 I/O 异常均记录诊断并立即自动故障切换至下一通道 |
| **`cli_only`** | 订阅 CLI 互备（按 `primaryCLI` 排 `agy ⇄ codex`） | 不触碰云端 API，双 CLI 在不可用、坏图或意外 I/O 异常时自动互备 |
| **`cloud_only`** | `GeminiAPIProvider` | 直连 Google AI Studio Nano Banana 生图端点 |
| **`local_only`** | 无生图通道 → 直接抛出 `SmartDesktopError.llmUnavailable` | **恪守离线「数据零出境」承诺**：绝不偷发云端或外部 CLI 请求，由调用方优雅降级跳过换壁纸 |

---

### 3.4 模块单向依赖红线、纯领域校验与原生壁纸管理

严格遵守既有 SwiftPM 单向依赖铁律（`SmartDesktopCore` 零 `AppKit`/`SwiftUI`/`WebKit`；`SmartDesktopLLM` 仅依赖 `SmartDesktopCore`）：

```mermaid
flowchart LR
    subgraph Core["SmartDesktopCore（纯领域 · 零 AppKit/WebKit）"]
        WProto["«protocol» WallpaperManaging\n+ WallpaperApplyResult / WallpaperImageFormat"]
        WVal["WallpaperImageValidator\n(PNG/JPEG/WebP 魔数 + 1KB..32MB 单边界校验)"]
        WHarm["WallpaperHarmonyAssessment\n(扩展 VisualCritiqueReport)"]
        Prefs["UserPreferences (+ autoReplaceWallpaperOnBeautify)\nAIProviderPreferences (+ geminiImageModel)"]
        Chk["DesktopCheckpoint (+ previousWallpaperPath)\nAssistantToolName (13 工具)"]
    end

    subgraph LLM["SmartDesktopLLM（仅依赖 Core · 零 AppKit/WebKit）"]
        ImgProto["«protocol» ImageGeneratingProvider\n+ LLMTaskKind.wallpaperImageGen"]
        P3["AntigravityCLIProvider / CodexCLIProvider\n/ GeminiAPIProvider (生图实现)"]
        GW["LLMGateway.generateImage\n(hybrid / cli_only / cloud_only / local_only)"]
        Crit["VisualCritiqueService (+ WallpaperHarmonyAssessment)"]
        Layout["AILayoutDesignService\n(先返回布局 · 可取消后台异步换壁纸 · 失败降级)"]
        Agent["DesktopAgentService + AgentToolExecutor\n(第 13 工具 + 生图成功后延迟记壁纸 Checkpoint)"]
    end

    subgraph App["SmartDesktopApp（薄 UI 壳 · AppKit/SwiftUI/WebKit）"]
        WMgr["DesktopWallpaperManager (实现 WallpaperManaging)\n唯一文件名 · 保留 12 张 · NSWorkspace · 透传 URL"]
        Mon["AppearanceMonitor.refreshAndEmitIfNeeded(\noverrideWallpaperURL:) -> theme.updated"]
        Off["OffscreenVisualVerifier\n(合成真实桌面壁纸缩略图 · 不可用回退渐变)"]
        UI["AppearanceSettingsView (开关 + 恢复上一张壁纸)\nAISettingsView (可选 geminiImageModel)"]
    end

    LLM --> Core
    App --> Core
    App --> LLM
    P3 --> WVal
    GW --> P3
    Layout --> GW
    Layout --> Crit
    Layout -. "协议注入" .-> WProto
    Agent --> GW
    Agent -. "协议注入" .-> WProto
    WMgr -. "AppDelegate 注入" .-> WProto
    WMgr --> WVal
    WMgr --> Mon
    UI --> WMgr
    UI --> Prefs
```

#### 各层精准职责约定
1. **`SmartDesktopCore`（零 `AppKit`/`SwiftUI`/`WebKit`）**：
   - `WallpaperManaging: Sendable`：抽象最小外部 I/O 能力（读取当前壁纸路径、校验落盘并应用生成壁纸、按路径应用壁纸以支持 `DesktopCheckpoint` 回滚、恢复上一张壁纸、查询是否存在上一张壁纸）；
   - `WallpaperImageValidator`：纯字节单边界校验器，校验体积位于 `1_024 ... 33_554_432` 字节（`1KB ... 32MB`）闭区间且文件头魔数匹配 PNG（`89 50 4E 47 0D 0A 1A 0A`）、JPEG（`FF D8 FF`）或 WebP（`RIFF` + 4 字节 + `WEBP`），校验通过返回强类型 `ValidatedWallpaperImage`（含 `data`、`format`、`fileExtension`、`mimeType`）；
   - `UserPreferences.autoReplaceWallpaperOnBeautify: Bool`（默认 `true`，历史 JSON 缺省解码自动回填 `true`）；
   - `AIProviderPreferences.geminiImageModel: String`（默认 `"gemini-2.5-flash-image"`，历史 JSON 缺省解码自动回填默认值）；
   - `WallpaperHarmonyAssessment` 与 `CoreConstants.wallpaperHarmonyMinScore = 72`（统一直接美化终检壁纸替换门槛）；
   - `DesktopCheckpoint.previousWallpaperPath: String?`（默认 `nil`，纯小组件编辑保持 `nil`，仅在生图成功即将应用壁纸前首次锁死记录初始原壁纸）。
2. **`SmartDesktopLLM`（零 `AppKit`/`WebKit`）**：
   - 所有生图 Provider 在读盘前执行路径安全门禁（符号链接解析、常规文件检查、受控根目录白名单、预读体积上限、`thread_id` 安全单段标识与 realpath 二次前缀校验）及云端参数/Base64 上限保护，返回 `LLMImageGenerationResponse` 前经 `WallpaperImageValidator` 完成单边界校验，确保下游只消费合法栅格图像；
   - `AILayoutDesignService` 与 `DesktopAgentService` 通过可选 `wallpaperManager: (any WallpaperManaging)?` 构造注入，无头测试与单元测试可直接注入确定性 Mock。
3. **`SmartDesktopApp`（原生壳）**：
   - **`DesktopWallpaperManager`**：
     - 落盘目录：`~/Library/Application Support/SmartDesktop/Wallpapers/`；
     - **唯一文件名绕过系统缓存**：每次生成均写入 `wallpaper-<timestampMs>-<shortUUID>.<ext>`，彻底避免 macOS `NSWorkspace.setDesktopImageURL` 对相同路径 URL 命中旧图缓存而不刷新的系统坑；
     - **滚动配额清理**：目录内最多保留 **最近 12 张**生成壁纸（按修改时间降序），自动清理超出配额的历史文件，且清理时保护当前生效壁纸与待恢复的上一张壁纸；
     - **系统替换与无竞态主题联动**：记录原桌面壁纸路径后调用 `NSWorkspace.shared.setDesktopImageURL` 更新目标屏幕（主屏/多屏），并通过变更回调将**实际生效/恢复的目标壁纸 `URL` 直接透传至 `AppearanceMonitor.refreshAndEmitIfNeeded(overrideWallpaperURL:)`**，直接基于目标文件采样并推送 `theme.updated`，彻底消除 macOS `WallpaperAgent` IPC 异步生效导致的旧壁纸采样竞态；
   - **`OffscreenVisualVerifier`**：通过 `NSWorkspace.shared.desktopImageURL` + `CGImageSource` 生成适配离屏视口尺寸的缩略底图（不加载原图全分辨率以控制内存），经 Data URL 或离屏背景层合成为真实桌面底图；不可用时平滑回退至既有 `ThemeState` 渐变背景；
   - **原生设置页入口**：
     - 「外观与状态」（`AppearanceSettingsView`）：增加「美化终检自动替换不搭配壁纸」开关（写入 `UserPreferences.autoReplaceWallpaperOnBeautify`）与「恢复上一张壁纸」按钮（存在上一张壁纸时可点击，立即回滚并刷新实时预览卡与 `theme.updated`）；
     - 「AI 模型」（`AISettingsView`）：在 Google AI Studio 云端卡片中补充可选 `geminiImageModel` 文本框（占位符 `gemini-2.5-flash-image`）。

---

## 4. 端到端 7 步数据流闭环与单一信任边界核查

### 4.1 端到端 7 步数据流核对

| 步骤 | 入口 1：对话式桌面 Agent | 入口 2：直接美化布局管线 | 契约与边界保障 |
| :--- | :--- | :--- | :--- |
| **1. 触发** | Web 对话面板调用 `assistant.sendMessage`（或 `assistant.undoTurn`） | Web Smart Prompt Bar 调用 `widget.submitPrompt`（布局美化意图） | 复用既有 15 RPC，零新增接口 |
| **2. 采集 / 输入** | `OffscreenVisualVerifier` 读取真实壁纸缩略合成离屏画布，响应 `capture_desktop_snapshot` | `OffscreenVisualVerifier` 合成真实壁纸与候选 Bento 快照输出 PNG + DOM 体检 | 无头/不可读自动回退渐变底图 |
| **3. `shared/` 契约** | `events.schema.json#/$defs/AssistantToolName` 含第 13 工具 `generate_and_apply_wallpaper` | 复用既有 `planner.status` + `theme.updated`（`ThemeState` 单一真源） | 零重复枚举、零协议分叉 |
| **4. 核心处理 / 生图网关** | `DesktopAgentService` 调用 `LLMGateway.generateImage` 三通道路由（路径门禁 + `WallpaperImageValidator`）→ 仅生图成功且即将应用壁纸前首次锁死记录 `DesktopCheckpoint.previousWallpaperPath`（生图失败不产生伪撤销） | `VisualCritiqueService` 产出 `WallpaperHarmonyAssessment` → 最优布局先原子落盘并立即返回快照 → 命中 `shouldReplaceWallpaper`（`mismatch == true \|\| score < 72`）且开关开启时，在可取消后台异步任务触发 `LLMGateway.generateImage` → `WallpaperImageValidator` | 单通道 `.llmUnavailable` / `.llmInvalidOutput` / 意外 I/O 异常均记录诊断并自动切换；全失败或取消优雅降级绝不阻断布局 |
| **5. Bridge 同步** | `DesktopWallpaperManager` 写入唯一文件并调用 `NSWorkspace` → 回调直传生效壁纸 `URL` 至 `AppearanceMonitor.refreshAndEmitIfNeeded(overrideWallpaperURL:)` 推送 `theme.updated`；同步广播 `assistant.progress` 与 `AssistantSendMessageResult` | `WidgetSubmitPromptResult` 先立即返回最新布局快照（不阻塞 240s RPC）；后台任务替换壁纸后直传目标 `URL` 至 `AppearanceMonitor.refreshAndEmitIfNeeded(overrideWallpaperURL:)` 推送 `theme.updated`，并经 `planner.status`（`generating` → `ready`）推送进度与终态 | 唯一文件名绕过 macOS URL 缓存；直传 `URL` 消除 `WallpaperAgent` IPC 异步竞态；零额外事件主题 |
| **6. 画布渲染** | Web 画布消费 `theme.updated` 与 `StateSnapshot` 自动刷新 Liquid Glass 材质与对比度 Token，并在对话线程展示第 13 工具调用芯片 | Web 画布先凭 `WidgetSubmitPromptResult` 即时渲染最新 Bento 布局与原生 `NSGlassEffectView` 热区，随后异步消费 `planner.status` 与 `theme.updated` 刷新自适应玻璃色调 | 统一复用 `--sd-*` 语义 Token，零硬编码实色 |
| **7. 用户反馈 / 回写** | 点击撤销调用 `assistant.undoTurn` 原子恢复组件与 `previousWallpaperPath`；或在设置页点击「恢复上一张壁纸」 | 用户可在设置页「外观与状态」一键「恢复上一张壁纸」或随时关闭自动替换开关 | 回滚后同样直传恢复目标 `URL` 刷新 `AppearanceMonitor.refreshAndEmitIfNeeded(overrideWallpaperURL:)` 推送 `theme.updated` |

### 4.2 单一信任边界清单（零内部重复校验）

全链路仅在以下 4 处外部入口各执行一次合法性校验，进入内部后全部流转强类型模型，严禁重复判空或二次魔数解析：
1. **Native Bridge 入口（`BridgeRouter`）**：沿用既有 15 RPC 入参一次性校验；
2. **LLM 输出解析入口（`AgentStepCodec` / `VisualCritiqueService`）**：一次性校验工具名属于 13 个 `AssistantToolName`、工具参数长度及 `WallpaperHarmonyAssessment.score` 钳制至 `0...100`；
3. **生图产物与云端载荷入口（CLI 路径守卫 / `GeminiAPIProvider` / `WallpaperImageValidator`）**：
   - **CLI 产物路径安全门禁（读盘前一次校验）**：先经 `resolvingSymlinksInPath()` 解析符号链接，执行常规文件检查（拒绝目录/设备/FIFO/符号链接逃逸）、受控允许根目录白名单校验（Codex 仅限 `tempDir` 与 `$CODEX_HOME/generated_images/<thread_id>`；Antigravity 仅限 `tempDir`、系统临时目录及受控 Antigravity/Gemini 产物目录）及预读文件体积上限（`1KB...32MB`），杜绝任意本地文件读取与 OOM/设备挂起 DoS；Codex `thread_id` 仅接受安全单段标识符（`^[A-Za-z0-9._-]+$`，禁止 `/`、`\`、`..`），并在 realpath 上二次前缀校验严格位于 `generated_images` 根目录内；
   - **Gemini 云端参数与响应守卫（发请求与解码前一次校验）**：校验 `geminiImageModel` 路径段合法性，将 `"16:10"` 等 Gemini 不支持比值安全映射为 `"16:9"`，并在 Base64 解码前执行编码长度上限校验；
   - **栅格图像单边界校验（`WallpaperImageValidator`）**：一次性校验三通道原始字节的 PNG/JPEG/WebP 魔数与 `1KB...32MB` 体积边界，输出强类型 `ValidatedWallpaperImage`；
4. **Web Bridge 入站入口（`canvas/src/bridge/assistantValidators.ts`）**：一次性校验 13 个 `AssistantToolName` 与既有 `theme.updated`（`ThemeState`）载荷。

### 4.3 反腐化核查结论
- **零断链 / 零死字段**：`WallpaperHarmonyAssessment` 的 4 个字段（`score`/`mismatch`/`reason`/`recommendedPrompt`）、`DesktopCheckpoint.previousWallpaperPath`、`UserPreferences.autoReplaceWallpaperOnBeautify`、`AIProviderPreferences.geminiImageModel` 均有明确读写消费方，无占位死字段。
- **零单位错配**：时间戳统一 `Int64` Unix 毫秒（`TimestampMs`）、评分统一整型 `0...100`、图像字节体积统一整型字节数（`1_024...33_554_432`）、宽高比统一标准比值字符串（默认 `"16:9"`）。

---

## 5. 后果、风险缓解与上下游衔接

### 正向收益
- **美化闭环真正完整**：从「只排卡片不管背景」进化为「看见真实壁纸 → 布局与组件调优 → 自动生成并替换不搭配壁纸 → 实时重采样液态玻璃参数」全自动视觉闭环。
- **零额外费用优先 + 云端可兜底**：优先复用本机已登录订阅的 Antigravity Nano Banana 3 与 Codex GPT Image 2，上游 503 空路径自动故障切换，可选 Google AI Studio Nano Banana API 兜底。
- **可逆、安全、低侵入**：唯一文件名避坑、最多 12 张滚动磁盘配额、对话一键原子回滚、设置页随时恢复上一张壁纸与一键关闭自动替换。

### 成本与风险缓解
- **生图耗时高于纯文本推理（约 15–60 秒）与 240s RPC 超时风险**：
  - *缓解*：为 `.wallpaperImageGen` 配置独立宽松超时（不与文本推理共用短超时）；`AILayoutDesignService` 原子落盘最优布局后立即返回最新快照给画布，将不搭配壁纸生图替换放入可取消的后台异步任务执行，并通过 `planner.status` + `theme.updated` 异步推送进度与主题刷新，彻底避免阻塞 240s RPC；超时、取消或失败绝不回滚已提交布局；
- **单通道容量受限、坏图/截断图与意外 I/O 异常**：
  - *缓解*：Antigravity 503 空 `imagePath` 等错误映射为 `SmartDesktopError.llmUnavailable`，且 `LLMGateway.generateImage` 对 `.llmUnavailable`、`.llmInvalidOutput`（如坏图/截断图）与单通道意外 I/O 异常均记录诊断并自动无缝切换至下一通道（Codex GPT Image 2 或 Gemini Nano Banana）；
- **CLI 产物路径逃逸、任意文件读取与设备/大文件 DoS**：
  - *缓解*：读盘前强制串联符号链接解析（`resolvingSymlinksInPath()`）、常规文件检查（拒绝目录/设备/FIFO/符号链接逃逸）、受控允许根目录白名单校验与预读文件体积上限（`1KB...32MB`）；Codex `thread_id` 限定 `^[A-Za-z0-9._-]+$` 并在 realpath 上二次前缀校验位于 `generated_images` 根目录内；Gemini 侧强制校验 `geminiImageModel` 路径段合法性、安全映射 `"16:10"` → `"16:9"` 并限制 Base64 预解码长度上限；
- **macOS `WallpaperAgent` IPC 异步竞态与伪可撤销检查点**：
  - *缓解*：`DesktopWallpaperManager` 回调将实际生效/恢复的目标壁纸 `URL` 直接透传至 `AppearanceMonitor.refreshAndEmitIfNeeded(overrideWallpaperURL:)` 消除采样竞态；`DesktopCheckpoint.previousWallpaperPath` 延迟至 `generate_and_apply_wallpaper` 生图成功、即将应用壁纸前首次锁死写入，纯小组件编辑保持 `nil`，生图失败绝不产生伪可撤销状态；
- **`local_only` 离线隐私场景**：
  - *缓解*：`LLMGateway.generateImage` 直接返回 `llmUnavailable`，零外部网络请求，上层优雅降级；
- **macOS 壁纸缓存与磁盘膨胀**：
  - *缓解*：`wallpaper-<ts>-<id>.<ext>` 唯一命名绕过 `NSWorkspace` 缓存，目录硬限制保留最近 12 张并保护当前与上一张待回滚壁纸。

### 上下游角色衔接点
- **`smartdesktop-native-dev`**：
  - `SmartDesktopCore`：新增 `WallpaperManaging`、`WallpaperApplyResult`、`WallpaperImageFormat`、`WallpaperImageValidator`、`WallpaperHarmonyAssessment`（扩展 `VisualCritiqueReport`）与 `CoreConstants.wallpaperHarmonyMinScore`（`72`）；扩展 `AssistantToolName`（第 13 项 `generateAndApplyWallpaper`）、`DesktopCheckpoint.previousWallpaperPath`、`UserPreferences.autoReplaceWallpaperOnBeautify`、`AIProviderPreferences.geminiImageModel`；
  - `SmartDesktopLLM`：新增 `LLMTaskKind.wallpaperImageGen`、`ImageGeneratingProvider` 与三通道生图实现（`AntigravityCLIProvider` / `CodexCLIProvider` / `GeminiAPIProvider`，含 CLI 路径安全四重门禁、Codex `thread_id` 正则与 realpath 二次前缀校验、Gemini `"16:10"` → `"16:9"` 映射、`geminiImageModel` 路径段校验与 Base64 预解码上限）；实现 `LLMGateway.generateImage`（对 `.llmUnavailable`、`.llmInvalidOutput` 及单通道意外 I/O 异常均记诊断并自动故障切换）；扩展 `VisualCritiqueService`、`AILayoutDesignService`（`shouldReplaceWallpaper` 统一为 `mismatch || score < 72`，提交最优布局后立即返回快照并于可取消后台异步任务执行换壁纸）与 `DesktopAgentService` / `AgentToolExecutor`（第 13 工具在生图成功、即将应用壁纸前首次锁死记录 `previousWallpaperPath`，失败不留伪撤销）；
  - `SmartDesktopApp`：实现 `DesktopWallpaperManager`（回调直接透传实际生效/恢复目标壁纸 `URL` 至 `AppearanceMonitor.refreshAndEmitIfNeeded(overrideWallpaperURL:)`）并在 `AppDelegate` 装配注入；增强 `OffscreenVisualVerifier` 真实桌面壁纸缩略图合成；在 `AppearanceSettingsView` 增加自动替换开关与「恢复上一张壁纸」按钮，在 `AISettingsView` 云端卡片增加可选 `geminiImageModel` 配置。
- **`smartdesktop-canvas-dev`**：
  - 在 `canvas/src/bridge/types.ts`、`canvas/src/bridge/constants.ts` 与 `canvas/src/bridge/assistantValidators.ts` 同步扩展第 13 个 `AssistantToolName`（`"generate_and_apply_wallpaper"`）；
  - 在 `canvas/src/features/prompt-bar/AssistantToolChips.tsx`（及 Mock 场景辅助）补充 `"generate_and_apply_wallpaper"` 的中文工具标签与视觉图标映射，确保对话进度与历史工具芯片完整展示。
- **`smartdesktop-qa`**：
  - 同步更新 `tests/contract/constants.py` 与 `tests/contract/dataflow_checks.py`（将 `EXPECTED_ASSISTANT_TOOLS` 升级为 13 工具并保持 `15 RPC` / `6 事件` 与 `AssistantToolName` 单一真源跨文件 `$ref` 校验）；
  - 补齐 `WallpaperImageValidator` 魔数与体积边界单测、CLI 路径安全门禁（符号链接逃逸、目录/设备/FIFO、越界根目录、超大文件预读拦截、`thread_id` 遍历拦截）单测、Gemini `"16:10"` → `"16:9"` 映射 / `geminiImageModel` 路径段 / Base64 长度上限单测、`LLMGateway.generateImage` 四路由与 `.llmUnavailable`/`.llmInvalidOutput`/意外 I/O 异常切换单测、`AILayoutDesignService` 立即返回快照 + `mismatch || score < 72` 后台可取消异步替换测试、对话第 13 工具生图失败不产生伪撤销及 `undoTurn` 首次锁死原壁纸原子回滚测试，以及 `DesktopWallpaperManager` 透传 `overrideWallpaperURL:` 消除竞态测试。
