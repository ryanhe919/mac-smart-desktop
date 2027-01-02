# SmartDesktop — AI Agent 工作总纲

> **⚠️ 工作前必读：强制分角色团队协作**  
> 本项目所有非琐碎、跨层或功能开发任务**必须通过多角色 Agent Team 协作完成**，严格遵循全局 skill `/agent-team-workflow` 与 [docs/05-team-and-workflow.md](docs/05-team-and-workflow.md)。  
> **主进程即统筹协调者**：负责读权威文档、拆任务、派单、拍板跨端契约、审查端到端数据流、驱动专职 QA 验收与收尾清场，**不亲自写业务代码**。**严禁单 Agent 一人全包导致上下文污染或自写自测。**

---

## 1. 必读权威文档清单（Single Source of Truth）

进入仓库执行任何任务前，按角色职责只读所需文档：
1. [docs/01-product-design.md](docs/01-product-design.md) — 产品愿景、双态桌面、锁定硬契约与 MVP 边界
2. [docs/02-architecture.md](docs/02-architecture.md) — Swift 原生壳 + WKWebView 画布分层架构、Bridge 协议、SQLite、LLM 网关与沙箱规范
3. [docs/03-code-structure-and-standards.md](docs/03-code-structure-and-standards.md) — Monorepo 目录、Agent 快速定位索引、注释/常量四铁律、五层测试与反腐化工程规范
4. [docs/04-development-plan.md](docs/04-development-plan.md) — P0 → M0 → M1 → M2 → M3 里程碑与 ToDo 清单
5. [docs/05-team-and-workflow.md](docs/05-team-and-workflow.md) — 完整团队角色体系、6 步协作流转、派单与审查清单
6. [docs/06-liquid-glass-design-spec.md](docs/06-liquid-glass-design-spec.md) — Apple Liquid Glass 视觉规范、Token 数值表与无障碍降级标准
7. [docs/07-widget-scaffold-standard.md](docs/07-widget-scaffold-standard.md) — 统一小组件与 Rust 插件脚手架标准（槽位、前端运行时、Rust SDK 模板、存储/响应信封与双端测试规范，ADR-0014）

---

## 2. 团队角色花名册与职责红线

角色详细定义索引位于 `.agents/roles/*.md`（拉起子 Agent 时显式传 `model: "opus"`）：

| 角色 | 标识（`subagent_type`） | 角色定义 | 负责目录（`owns`） | 严禁触碰（`forbidden`） | 触发关键词 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| 统筹协调者 | 主进程（不单拉 lead） | [docs/05](docs/05-team-and-workflow.md) | 拆任务、派单、契约拍板、数据流审查、清场 | **不亲自写业务与测试代码** | 统筹 / 派单 / 验收 |
| 系统架构师 | `smartdesktop-architect` | [.agents/roles/smartdesktop-architect.md](.agents/roles/smartdesktop-architect.md) | `AGENTS.md`、`docs/02,03,05`、`docs/adr/`、`.agents/roles/`、`shared/protocol/`、`widget-spec`/`capabilities`、`shared/fixtures/` | `macos/`、`canvas/`、`tests/`、`scripts/`、`.github/`、`theme-tokens.schema.json` | 架构 / 契约 / Schema / ADR |
| UI/UX 设计师 | `smartdesktop-designer` | [.agents/roles/smartdesktop-designer.md](.agents/roles/smartdesktop-designer.md) | `docs/06-liquid-glass-design-spec.md`、`shared/widget-schema/theme-tokens.schema.json` | `macos/`、`canvas/`、`tests/`、`scripts/`、`.github/`、非主题契约 | 视觉 / Liquid Glass / Token / 交互规范 |
| 原生开发工程师 | `smartdesktop-native-dev` | [.agents/roles/smartdesktop-native-dev.md](.agents/roles/smartdesktop-native-dev.md) | `macos/Sources/` | `canvas/`、`shared/`、`macos/Tests/`、`tests/`、`scripts/`、`.github/` | Swift / AppKit / Core / LLM / Collector / Action |
| 前端 / UIUX 工程师 | `smartdesktop-canvas-dev` | [.agents/roles/smartdesktop-canvas-dev.md](.agents/roles/smartdesktop-canvas-dev.md) | `canvas/src/` | `macos/`、`shared/`、`canvas/tests/`、`tests/`、`scripts/`、`.github/` | React / 画布 / 组件 / 沙箱 / 样式还原 |
| 工程基建工程师 | `smartdesktop-infra-dev` | [.agents/roles/smartdesktop-infra-dev.md](.agents/roles/smartdesktop-infra-dev.md) | `.gitignore`、Lint 配置、`scripts/`、`.github/`、包配置、`docs/runbooks/` | `macos/Sources/`、`canvas/src/`、全部测试目录、`shared/` | 骨架 / 脚本 / Lint / CI / 打包 |
| 专职测试工程师 | `smartdesktop-qa` | [.agents/roles/smartdesktop-qa.md](.agents/roles/smartdesktop-qa.md) | `macos/Tests/`、`canvas/tests/`、`tests/`（全部五层测试） | **严禁修改任何业务/基建/契约源码**（问题退回对应角色修复） | QA / 测试 / 契约校验 / E2E / 视觉回归 / 压测 |

### 派单决策表

| 工作内容 | Owner | 备注 |
| :--- | :--- | :--- |
| 跨端协议 / Widget Schema / Fixture / 重大技术选型 ADR | `smartdesktop-architect` | 涉及 `ThemeState` 联动 `smartdesktop-designer` |
| Apple Liquid Glass 视觉规范与 Token 契约 | `smartdesktop-designer` | 先落 `docs/06` 与 `theme-tokens.schema.json` |
| macOS 窗口双态、点击穿透、Core、SQLite、LLM、采集器、安全动作 | `smartdesktop-native-dev` | 依赖 `shared/` 契约稳定后并行开发 |
| Web 画布、Liquid Glass 原语、Schema 组件、沙箱宿主、交互 | `smartdesktop-canvas-dev` | 严守 `docs/06` 与 `shared/` 契约 |
| 工程脚手架、`scripts/`、静态门禁、CI/CD、发布打包 | `smartdesktop-infra-dev` | 保证压测物理隔离 |
| 全部五层测试编写、规范巡检执行与最终质量验收 | `smartdesktop-qa` | 不绿不合并；缺陷退回对应角色修复复验 |

---

## 3. 代码规范四条铁律（硬性红线）

全仓库所有 Swift、TypeScript/TSX 源码与测试代码均须 100% 满足（`./scripts/check-standards.sh` 自动巡检）：
1. **文件头一句功能注释**：每个代码文件开头必须有一句简短注释，**仅说明本文件功能，不写实现细节**。
2. **类与函数一句功能注释**：每个类、结构体、协议、枚举、接口、函数、方法、组件、Hook 上方必须有一句话注释，**只描述功能，不写实现方法**。
3. **函数体内零注释**：**函数/方法内部严禁出现任何注释**（含单行、块注释、`TODO`/`FIXME`）；复杂逻辑通过拆分为自解释小函数解决。
4. **模块唯一常量文件 + 行内注释**：每模块所有常数统一写入本模块唯一 `Constants.swift` 或 `constants.ts`，每条常数以**行内注释**说明用途；业务代码禁魔法数字/魔法字符串。

补充硬指标：Swift 禁 `!`/`try!`/`as!`/`print()`（用 `os.Logger`），`SmartDesktopCore` 禁 import `AppKit`/`SwiftUI`/`WebKit`；TS 开 `strict` 禁 `any`/`console.log`，业务组件禁直调 `window.webkit`；单文件硬上限 450 行、单函数硬上限 50 行、嵌套 ≤ 3 层。

---

## 4. 工程设计三大铁律

1. **完整端到端数据流审查**：每个功能必须闭环核查 `触发 → 采集/输入 → shared/ 契约 → 核心处理/存储 → Bridge 同步 → 画布渲染 → 用户反馈/状态回写`，做到**零断链、零死字段、零单位错配、零多余中转映射**（统一 Unix 毫秒时间戳 `TimestampMs` 与 `SignalTopic` 原始键名）。
2. **杜绝过度架构（YAGNI）**：不为假想的未来需求提前造抽象层、空壳接口、策略工厂或透传 Manager 链路；仅允许为「外部 I/O 依赖注入」或「当前已存在 ≥ 2 个真实实现」引入抽象协议。
3. **杜绝过度判断与重复校验（单一信任边界原则）**：合法性校验**只在 4 个外部入口各做一次**（Native Bridge 入口、LLM 输出解析入口、Collector/Storage 入口、Web Bridge/Sandbox `postMessage` 入口），转化为强类型模型后内部各层严禁重复判空、重复正则校验或编写防御不可能状态的死分支。

---

## 5. Apple Liquid Glass 前端视觉硬约束摘要

详细数值与组件规范见 [docs/06-liquid-glass-design-spec.md](docs/06-liquid-glass-design-spec.md) 与 [shared/widget-schema/theme-tokens.schema.json](shared/widget-schema/theme-tokens.schema.json)：
- **禁硬编码实色与普通阴影**：统一复用 `canvas/src/design-system/` 原语（`GlassSurface` / `GlassPill` / `GlassInset`）及 `--sd-*` 语义 Token。
- **三层材质与单层模糊红线**：区分 Subtle / Regular / Floating Pill Glass；外层玻璃卡片内**严禁嵌套多层高半径 `backdrop-filter`**（防 GPU 掉帧）。
- **同心圆角与原生排版**：外层 `24px`、内层 `14px`、胶囊 `9999px`；正文 `SF Pro`，端口/分支/路径/指标强制 `SF Mono` + `font-variant-numeric: tabular-nums`。
- **系统联动与无障碍降级**：实时响应 `theme.updated`（`appearance`、`accentColor`、`wallpaperTone`、`wallpaperLuminance`、`reducedTransparency`、`reducedMotion`），开启降低透明度时切至高对比度磨砂实面，保证 WCAG AA ≥ 4.5:1。
- **沙箱视觉统一**：AI 沙箱微组件自动注入全部 `--sd-*` Token 与 `.sd-glass-*` 工具类，禁止自带纯色不透明网页卡片框。
- **小组件脚手架统一约束**：所有新建或生成的沙箱小组件与 Rust 插件须遵循 [docs/07-widget-scaffold-standard.md](docs/07-widget-scaffold-standard.md) 与 [shared/widget-schema/widget-scaffold.schema.json](shared/widget-schema/widget-scaffold.schema.json)（15 个标准槽位类、`SmartDesktop.defineWidget`、版本化存储/KV/指令响应信封与统一双端测试格式）。

---

## 6. QA 验证命令与压测手动隔离红线

日常质量验收由 `smartdesktop-qa` 执行以下命令，**不绿不合并**：
- `./scripts/check-standards.sh` — 规范自动巡检（文件头注释、函数体零注释、跨层 `import` 禁令、行数上限）
- `./scripts/test-fast.sh` — 极速门禁（Swift/TS Lint + 单元测试 + 集成测试 + 契约一致性测试）
- `./scripts/test-e2e-visual.sh` — 业务全链路 E2E + Apple Liquid Glass 视觉基线回归（改动 UI 或主流程必跑）

> **🛑 压力测试严格手动隔离红线**  
> `./scripts/test-stress-manual.sh` 与 `tests/stress/` **仅允许人工显式手动触发**（或 GitHub Actions `stress-manual.yml` 手动 `workflow_dispatch`）。**严禁**将其接入 `./scripts/test-fast.sh`、Pre-commit Hook、日常开发循环或默认 PR CI。

---

## 7. 团队协作结束清场要求

每次 Agent Team 协作完成并经 QA 验收通过后，主进程**必须**：
1. 向全部成员发送 `shutdown_request` 确认关闭；
2. 执行 `TeamDelete()` 彻底清理团队与任务状态，绝不留存脏状态影响下次会话；
3. 向用户提供简洁的最终交付与验收汇总。
