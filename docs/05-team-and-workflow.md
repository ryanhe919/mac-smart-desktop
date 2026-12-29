# SmartDesktop 团队角色与企业级协作流转规范

> **文档状态**：定稿基线（与根目录 [AGENTS.md](../AGENTS.md) 配套生效）  
> **核心理念**：严格分角色、清晰权责红线、契约先于实现、测试与研发物理分离，杜绝单一 Agent 上下文污染与「既当运动员又当裁判」。

---

## 1. 团队角色体系与职责红线

SmartDesktop 采用 **「1 名统筹协调者（主进程）+ 6 名专职专家角色」** 的企业级分权协作模型。每个角色仅加载自身职责相关上下文，严格遵守 `owns` 与 `forbidden` 目录红线：

| 角色 | 标识（`name` / `subagent_type`） | 角色定义文件 | 负责目录 / 产出（`owns`） | 严格禁碰红线（`forbidden`） |
| :--- | :--- | :--- | :--- | :--- |
| **统筹协调者** | 主进程（Coordinator，不另拉 lead） | 本文档 + `AGENTS.md` | 读文档、拆任务、派单、拍板跨层契约、检查完整数据流、驱动 QA 验收、清场与汇报 | **严禁亲自编写业务实现代码与测试代码**（除非用户明确指示主进程直改） |
| **系统架构师** | `smartdesktop-architect` | `.agents/roles/smartdesktop-architect.md` | `AGENTS.md`、`docs/02`、`docs/03`、`docs/05`、`docs/adr/`、`.agents/roles/`、`shared/protocol/`、`shared/widget-schema/widget-spec.schema.json`、`capabilities.schema.json`、`shared/fixtures/` | 禁写 Swift/React 业务实现、禁写测试代码、禁改 `scripts/` / `.github/` / `theme-tokens.schema.json` |
| **UI/UX 设计师** | `smartdesktop-designer` | `.agents/roles/smartdesktop-designer.md` | `docs/06-liquid-glass-design-spec.md`、`shared/widget-schema/theme-tokens.schema.json` | 禁写任何 Swift/React 业务代码、禁写测试与 CI 脚本、禁改非主题类协议 Schema |
| **原生开发工程师** | `smartdesktop-native-dev` | `.agents/roles/smartdesktop-native-dev.md` | `macos/Sources/`（`Core` / `LLM` / `Collectors` / `Actions` / `App`） | 禁改 `canvas/`、`shared/`、`macos/Tests/`、`tests/`、`scripts/`、`.github/`；不兼任最终 QA |
| **前端 / UIUX 工程师** | `smartdesktop-canvas-dev` | `.agents/roles/smartdesktop-canvas-dev.md` | `canvas/src/`（设计系统原语、Bridge、Store、Layout、Schema 组件、Sandbox 宿主、交互特性） | 禁改 `macos/`、`shared/`、`canvas/tests/`、`tests/`、`scripts/`、`.github/`；不兼任最终 QA |
| **工程基建工程师** | `smartdesktop-infra-dev` | `.agents/roles/smartdesktop-infra-dev.md` | `.gitignore`、`macos/.swiftlint.yml`、`macos/.swiftformat`、`scripts/`、`.github/`、`macos/Package.swift`、`canvas/` 工程配置（含 `tsconfig.base.json`）、`docs/runbooks/` | 禁写业务源码、禁写自动化测试用例、禁改 `shared/` 契约与产品/设计文档 |
| **专职测试工程师** | `smartdesktop-qa` | `.agents/roles/smartdesktop-qa.md` | `macos/Tests/`、`canvas/tests/`、`tests/contract/`、`tests/e2e/`、`tests/visual/`、`tests/stress/` | **严禁直接修改任何业务/基建/契约源码**；发现缺陷必须退回对应角色修复后复验 |

> **关键治理原则**：
> 1. **研发与测试绝对解耦**：开发角色只管写高质量实现，正式五层测试与质量验收一律由 `smartdesktop-qa` 独立完成；QA 发现问题只出缺陷单与复现用例，绝不越界代改源码。
> 2. **跨端修改必经契约**：任何涉及 Native ↔ Web 字段、事件、动作或主题参数的变更，先由架构师（或设计师就 `theme-tokens`）更新 `shared/`，再由主进程同步派发给 `native-dev` 与 `canvas-dev`。

---

## 2. 何时必须开团队 vs 何时允许单进程

严格对齐全局 skill `agent-team-workflow` 并结合 SmartDesktop 仓库边界执行：

### 必须分角色团队协作（Agent Team）
- 任意新功能模块、子系统或里程碑阶段开发（P0 / M0 / M1 / M2 / M3 及后续迭代）
- 跨层或跨端变更（例如 `shared/` 契约 + `macos/` 原生 + `canvas/` 前端 + `tests/`）
- 架构重构、接口契约调整、权限/安全模型或视觉设计系统变更
- 影响超过 2 个文件的缺陷修复或需要完整 QA 验收闭环的改动
- 用户明确要求「开团队」「多人协作」「派单」「拆任务」

### 允许单进程直接完成
- 单文件 typo 修正、单行文案/常量调整（不涉及跨端契约与逻辑流变更）
- 纯问答、代码解释、阅读文档汇报、运行单条只读诊断命令
- 一次性 ≤ 2 个文件、局限于单一模块且不跨层的极小修复
- 非架构/非规范类的普通文案文档润色

---

## 3. 六步标准协作流转

```mermaid
flowchart LR
    S1["1. TeamCreate\n创建团队"] --> S2["2. 读权威文档\n拆任务与派单"]
    S2 --> S3["3. 拉起专职角色\n(全员 opus 并行/按序)"]
    S3 --> S4["4. 契约先行 + 编码\n主进程统筹对齐"]
    S4 --> S5["5. 专职 QA 验收\n不绿退回修复复验"]
    S5 --> S6["6. shutdown & TeamDelete\n清场并向用户汇报"]
```

### Step 1：创建团队（`TeamCreate`）
- 主进程直接承担统筹协调者角色，不额外设立 lead 中转层。
- 若存在上次异常中断残留的团队状态，先 `TeamDelete()` 清场再重新 `TeamCreate()`。

### Step 2：主进程读权威文档 + 拆任务派单
- 派单前主进程必须先读清相关权威文档（`docs/01`–`06` 与 `AGENTS.md`），梳理本次目标的完整端到端数据流。
- 用 `TaskCreate` 拆解原子子任务，按第 4 节「派单决策表」指定唯一 `owner`，用 `addBlockedBy` 声明串行依赖（如契约任务阻塞原生/前端任务，研发任务阻塞 QA 任务）；**同一任务不重复派给多个成员**。

### Step 3：拉起专职专家成员
- 按 `.agents/roles/<role>.md` 角色规范拉起所需专家；无依赖的任务并行拉起，有前置依赖的任务在前置完成后拉起。
- **全员模型纪律**：调用子 Agent 时显式使用 `model: "opus"`，避免隐性降级导致跨层契约或边界遗漏（仅在用户明确指定省钱模式时例外）。

### Step 4：协作执行与数据流对齐
- 架构师/设计师先落契约与规范 → 主进程核查端到端数据流闭环并拍板 → `native-dev` / `canvas-dev` / `infra-dev` 按各自目录红线并行交付。
- 主进程负责跨角色消息同步与契约拍板，**不亲自写业务代码**。

### Step 5：专职 QA 门禁验收（缺陷回流闭环）
- 所有开发子任务完成后，由 `smartdesktop-qa` 编写/补齐对应层级测试，并依次执行：
  1. `./scripts/check-standards.sh`（注释/常量/依赖/行数硬门禁）
  2. `./scripts/test-fast.sh`（Lint + 单元 + 集成 + 契约）
  3. `./scripts/test-e2e-visual.sh`（涉及主流程或 UI 时必跑）
- **压测隔离红线**：日常验收**严禁**执行 `./scripts/test-stress-manual.sh`，仅在明确接到手动压测任务时触发。
- 若 QA 发现缺陷或门禁失败：QA 给出复现路径与归属角色 → 主进程退回对应开发角色修复 → QA 复验直至全绿放行。

### Step 6：清场（`TeamDelete`）与用户汇报
- 向所有成员发送 `shutdown_request` 确认退出后，主进程必须执行 `TeamDelete()` 彻底清场。
- 向用户输出简洁汇报（交付物、端到端验证结果、QA 门禁结论与遗留项）。

---

## 4. 派单决策表

主进程拆分任何工程任务时，按此表直接确定 `owner`、前置协作者与 QA 验收层级：

| 任务类型 | 主责 Owner | 前置 / 协同角色 | QA 必跑门禁 |
| :--- | :--- | :--- | :--- |
| 跨端协议 / Widget Schema / 共享 Fixture 变更 | `smartdesktop-architect` | 涉及 `ThemeState` 时协同 `smartdesktop-designer` | `check-standards.sh` + 契约测试 |
| Apple Liquid Glass 视觉规范 / Token 调整 | `smartdesktop-designer` | 涉及 `ThemeState` 时协同 `smartdesktop-architect` | 视觉走查基线核对 |
| 窗口双态、点击穿透、HUD 热键、菜单栏、原生设置 | `smartdesktop-native-dev` | 契约变更先经 `smartdesktop-architect` | `check-standards.sh` + `test-fast.sh` + XCUITest |
| 排版求解器、锁定契约、自动规划、SQLite 存储 | `smartdesktop-native-dev` | 数据流复杂变更先经 `smartdesktop-architect` 评审 | `check-standards.sh` + `test-fast.sh` |
| 双模型 LLM 网关、采集器、白名单安全动作执行器 | `smartdesktop-native-dev` | 动作白名单扩张须经 `smartdesktop-architect` + ADR | `check-standards.sh` + `test-fast.sh` |
| Web 画布、Liquid Glass 原语、Schema 组件、沙箱宿主 | `smartdesktop-canvas-dev` | 遵循 `docs/06` 与 `shared/` 契约 | `check-standards.sh` + `test-fast.sh` + `test-e2e-visual.sh` |
| 目录骨架、Lint/巡检脚本、构建打包脚本、CI/CD | `smartdesktop-infra-dev` | 门禁规则对齐 `docs/03` | `check-standards.sh` + 脚本实跑验证 |
| 单元 / 集成 / 契约 / E2E / 视觉验收测试编写与门禁 | `smartdesktop-qa` | 缺陷退回对应开发角色修复 | 全量对应层级测试套件 |
| 独立压力与长时稳定性测试（仅手动指令） | `smartdesktop-qa` | 性能瓶颈退回 `native-dev` / `canvas-dev` 优化 | `./scripts/test-stress-manual.sh`（手动） |

---

## 5. 端到端数据流审查清单

在架构评审、任务派单及合并前验收时，主进程与架构师必须对每个核心功能逐项核对以下 7 步链路：

- [ ] **1. 触发入口明确**：用户交互、系统事件、热键或定时器如何触发该功能，是否存在防抖/冷却节律约束？
- [ ] **2. 采集/输入干净**：外部信号或用户输入只在唯一入口清洗，脱敏规则与权限开关是否闭合？
- [ ] **3. 跨端契约唯一**：请求、响应、事件与 Widget 规格是否先落于 `shared/` JSON Schema？字段名、类型、枚举值、单位（如 Unix 毫秒时间戳 `TimestampMs`、0-based `GridRect`）是否两端完全一致？
- [ ] **4. 核心处理与存储无死字段**：Swift 领域模型、SQLite 表字段与 `LayoutSolver` 锁定约束是否全部被真实消费？是否存在未使用的幽灵字段或重复冗余副本？
- [ ] **5. Bridge 同步无竞态**：推送事件（`state.snapshot` / `signal.updated` / `theme.updated` / `planner.status` / `window.modeChanged`）与 RPC 返回值是否职责清晰，避免双份覆盖竞态？
- [ ] **6. 画布渲染直达**：Web Store 与组件是否直接消费契约字段，零无意义字段重命名映射表，且严格遵守 Liquid Glass Token 与沙箱权限边界？
- [ ] **7. 反馈与状态回写闭合**：用户的锁定、拖拽、收纳、恢复、微调、便签编辑或安全动作点击，是否全部回写至原生单一权威状态并正确反馈进度/错误码？

---

## 6. 反过度架构（YAGNI）与反重复校验审查清单

架构师评审、开发自检与 QA 规范审查均须核验以下清单，任一项命中「否」即要求简化重构：

### 反过度架构（YAGNI）
- [ ] 是否**没有**为假想的未来需求提前引入空壳接口、策略工厂、通用插件总线或无用配置项？
- [ ] 所有新增 Swift `protocol` / TS `interface` 抽象是否仅用于「外部 I/O 依赖注入」或「当前已真实存在 ≥ 2 个并行实现」？
- [ ] 调用链路中是否**没有**只做原样透传的冗余中转层（如 `Controller → Service → Manager → Helper` 空壳嵌套）？
- [ ] 能否用纯函数 + 不可变值类型直接表达逻辑，而不是堆叠复杂继承或设计模式？

### 反过度判断与单一信任边界校验
- [ ] 外部不可信输入（Bridge 入口、LLM 输出、系统采集器/SQLite 反序列化、Sandbox `postMessage`）是否只在对应唯一信任边界校验一次并转换为内部强类型模型？
- [ ] 进入内部强类型流转后，下游函数/组件是否**没有**对同一合法性条件（如已校验 URL 协议、非空字符串、合法枚举、已存在字段）做重复判断？
- [ ] 是否**没有**为类型系统、JSON Schema 或前置架构约束已保证不可能发生的分支编写死代码防御逻辑？
- [ ] 所有模块常量是否全部收口至该模块唯一 `Constants.swift` / `constants.ts`（带行内注释），且函数体内保持零注释？
