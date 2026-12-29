# ADR-0002：在 SmartDesktopLLM 中统一抽象 4 类 LLMProvider（订阅 CLI + 本地模型 + 云端 API）

- **状态**：已采纳（Accepted）
- **日期**：2026-12-29
- **决策角色**：`smartdesktop-architect`（系统架构师）
- **关联文档**：[01-product-design.md](../01-product-design.md) · [02-architecture.md](../02-architecture.md) · [ADR-0001-hybrid-swift-webview-architecture.md](./ADR-0001-hybrid-swift-webview-architecture.md)

---

## 1. 背景与核心问题

M2 阶段引入「一句话生成/微调小组件」与智能规划能力时，原 V1 设计仅提供 `GeminiAPIProvider`（原 `GeminiProvider`，依赖按量付费 API Key）与 `LocalLLMProvider`（依赖本机常驻 Ollama / OpenAI 兼容服务）。实际开发者环境存在两项突出痛点：

1. **零 API 费接入需求**：大量 macOS 开发者已订阅并使用本机 Antigravity CLI（`agy`）或 Codex CLI（`codex`），希望直接复用现有订阅额度获得一线模型的代码/Schema 生成质量，无需额外购买和配置按量计费 API Key。
2. **CLI 进程调用的工程风险**：本机 Agent CLI 默认具备读写工作目录与记录会话历史的能力，且独立打包后的 `.app` 进程不继承用户交互式 Shell 的 `PATH`。若缺少统一的结构化输出契约、沙箱隔离与二进制探测机制，会造成工作区仓库污染、会话记录膨胀、解析不稳定及 `.app` 启动找不到可执行文件等问题。

---

## 2. 备选方案对比

| 维度 | 方案 A：仅保留 API Key + 本地模型 | 方案 B：业务层按 HTTP 与 CLI 拆分两套调用链 | 方案 C（采纳）：统一 `LLMProvider` 协议承载 4 类平级实现 |
| :--- | :--- | :--- | :--- |
| **开箱门槛与成本** | 需额外申请付费 API Key 或部署大体积本地模型 | 零 API 费可用，但上层逻辑分裂 | **零 API 费开箱即用**，同时保留本地离线与云端 API 可选项 |
| **架构简洁性（YAGNI）** | 简洁但能力受限 | 在 `AutoPlanner` 产生重复路由与解析分支 | **单一协议、零多余抽象层**：4 个真实外部 I/O 实现平级接入 `LLMGateway` |
| **端到端一致性与校验边界** | 仅校验 HTTP 响应 | CLI 与 HTTP 各自做零散校验 | **单一信任边界**：4 类 Provider 在 `SmartDesktopLLM` 入口统一输出强类型模型并复用同一套 Schema 校验与沙箱静态审计 |

---

## 3. 架构决策

### 3.1 四类平级 `LLMProvider` 抽象

在 `SmartDesktopLLM` 中维持唯一核心协议 `LLMProvider`（`id`、`complete(_:)`、`healthCheck()`），由 `LLMGateway` 统一调度以下 4 类具体实现：

1. **`AntigravityCLIProvider`**：调用本机已登录的 Antigravity CLI（`agy`），零额外 API 费用。
2. **`CodexCLIProvider`**：调用本机已登录的 Codex CLI（`codex`），零额外 API 费用。
3. **`LocalLLMProvider`**：直连本机 Ollama（`/api/chat`）或 OpenAI 兼容本地端点（`/v1/chat/completions`，兼容 LM Studio / MLX-LM / llama.cpp），支持全离线低延迟推理。
4. **`GeminiAPIProvider`**：直连 Google AI Studio REST API（可选云端 API 通道，支持 Flash / Pro 双档模型），API Key 严格托管于 macOS Keychain（通过 `x-goog-api-key` 请求头发送，绝不落盘明文、绝不进入 `WKWebView`）。

### 3.2 经实机验证的 CLI 参数与结构化输出契约

两类 CLI Provider 均通过 `SmartDesktopCore` 的 `ProcessRunnerProtocol` 直接传递可执行文件绝对路径与参数数组（零 Shell 拼接），并强制采用机器可读的结构化输出契约：

| Provider | 经实机验证的调用模板 | 结构化输出提取方式 |
| :--- | :--- | :--- |
| **`AntigravityCLIProvider`** | `agy --output-format json --json-schema <schemaJSON> --disable-slash-commands --sandbox --print <prompt>` | 解析 `stdout` 外层 JSON 封包并读取 `structured_output` 字段作为结构化载荷（无 Schema 请求时读取文本结果字段） |
| **`CodexCLIProvider`** | `codex exec -C <emptyTempDir> --ephemeral --skip-git-repo-check -s read-only --output-schema <schemaFile> -o <outputFile> <prompt>` | 直接读取 `-o` 指定的 `<outputFile>` 内容作为结构化响应，彻底规避 `stdout` 诊断日志干扰 |

- **单一信任边界校验**：所有 Provider 返回的原始内容仅在 `SmartDesktopLLM` 入口做一次 JSON Schema 解码校验与沙箱 HTML/CSS/JS 静态安全审计；通过后转化为强类型领域模型向下游 `LayoutSolver` / SQLite / Bridge 流转，内部各层不再重复校验。
- **失败自修正**：Schema 解码失败自动带错误摘要重试最多 1 次；沙箱代码静态安全审计不通过自动反馈违规项自修正最多 2 轮。

### 3.3 安全隔离与 `.app` 运行环境保障

1. **独立空临时工作目录**：每次 CLI 调用动态创建独立空临时目录作为工作目录（`currentDirectoryURL` / `-C <emptyTempDir>`），严禁指向用户业务仓库或 `$HOME`；调用结束后在 `defer` 中立即清理临时目录与 Schema/输出文件。
2. **只读与沙箱硬约束**：
   - `agy` 强制携带 `--sandbox`、`--disable-slash-commands` 与 `--print`，禁止触发斜杠插件副作用或进入交互会话；
   - `codex` 强制携带 `-s read-only`、`--ephemeral` 与 `--skip-git-repo-check`，确保只读执行、不写入持久化会话历史、且无需伪造 Git 仓库。
3. **凭据隔离不变**：CLI Provider 仅复用用户在系统本机已完成的登录态，SmartDesktop 不读取、不复制也不向 WebView 暴露任何 CLI 令牌或 Keychain 凭据；所有发往外部 Provider 的上下文均先经脱敏器过滤敏感路径与黑名单域名。
4. **`.app` 独立二进制探测**：从 Finder / LaunchServices 启动的 macOS `.app` 默认仅拥有极简 `PATH`（`/usr/bin:/bin:/usr/sbin:/sbin`）。`SmartDesktopLLM` 在 `healthCheck()` 与执行前显式探测 `~/.local/bin` 与 `/opt/homebrew/bin`（同时兼容 `/usr/local/bin` 与设置页自定义绝对路径覆盖），校验文件存在且可执行后再直调，并在子进程环境中注入最小必要目录以保障 CLI 内部运行时可用。

### 3.4 路由与降级模式（`LLMRouteMode`）

`LLMGateway` 支持 4 种强类型路由模式，未安装、未登录、未配置 Key 或健康检查失败的 Provider 会被自动跳过：

| 路由模式 | 可用 Provider 集合与默认优先级 | 全失败兜底策略 |
| :--- | :--- | :--- |
| **`hybrid`**（默认） | 高频轻量摘要 `contextSummarize`：`LocalLLMProvider` → 订阅 CLI（`agy` / `codex`）→ `GeminiAPIProvider`；规划与组件生成：订阅 CLI（`agy` / `codex`）→ `GeminiAPIProvider` / `LocalLLMProvider`（规划优先本地，复杂生成优先已配云端再回本地） | 摘要降级为 `RuleContextBriefBuilder`，规划降级为本地确定性热度排序；组件生成返回明确可操作错误提示 |
| **`cli_only`** | 仅 `AntigravityCLIProvider` 与 `CodexCLIProvider` 按健康状态与用户偏好顺位互备 | 同上（绝不触发本地 HTTP 或付费云端 API） |
| **`local_only`** | 仅 `LocalLLMProvider`（Ollama / OpenAI 兼容本地服务），数据严格零出境 | 同上（纯离线运行） |
| **`cloud_only`** | 仅 `GeminiAPIProvider`（Keychain 凭据，Flash / Pro 双档） | 同上（断网或限流时规划/摘要退回本地规则引擎） |

---

## 4. 后果与风险缓解

### 正向收益
- **零门槛高质量生成**：已订阅 Antigravity 或 Codex 的开发者无需额外申请 API Key 即可体验高质量 Schema 与沙箱微组件生成。
- **端到端零污染与高安全**：独立空临时目录 + 只读/沙箱参数 + 零 Shell 拼接 + 出口脱敏，确保业务代码库与 CLI 会话历史零污染。
- **架构无膨胀**：4 类 Provider 共享单一协议、统一入口校验与统一降级表，上层 `AutoPlanner`、SQLite 与 Web 画布无需感知底层模型来源。

### 成本与缓解措施
- **CLI 子进程冷启动开销高于常驻 HTTP API**：
  - *缓解*：坚持「刷新与推理彻底解耦」铁律，仅在用户主动提交 Smart Prompt 或低频规划窗口触发；推送 `planner.status` 实时反馈进度，并配置合理超时保护与取消终止。
- **上游 CLI 参数或输出封包格式演化风险**：
  - *缓解*：将参数拼装与响应解包严格封装在各自 Provider 单文件内，并在 `SmartDesktopLLMTests` 中通过 Mock `ProcessRunnerProtocol` 覆盖 `structured_output` 与 `-o` 输出文件解析回归。
- **`.app` 环境下本机未安装或未登录 CLI**：
  - *缓解*：通过 `~/.local/bin` 与 `/opt/homebrew/bin` 独立探测并在原生设置页展示 4 类 Provider 的实时可用状态与一键连通性测试；`hybrid` 模式下自动平滑回退至其余可用 Provider 或本地规则引擎。
