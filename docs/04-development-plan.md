# SmartDesktop 开发计划与执行 ToDo List

> **文档状态**：执行基线（V0.1 MVP & V0.4 全量演进 Stage 1–4 已全部落地验收：ADR-0009 / ADR-0010 Phase 1 & Phase 2 / ADR-0011；662 文件规范 0 违规，795/795 全量验收通过）  
> **关联文档**：[01-product-design.md](./01-product-design.md) · [02-architecture.md](./02-architecture.md) · [03-code-structure-and-standards.md](./03-code-structure-and-standards.md) · [05-team-and-workflow.md](./05-team-and-workflow.md) · [06-liquid-glass-design-spec.md](./06-liquid-glass-design-spec.md)  
> **跟踪方式**：每完成一项任务即勾选 `- [x]`；所有开发任务严格遵循 `AGENTS.md` 分角色协作流与 `03-code-structure-and-standards.md` 的四条注释与常量红线，日常开发严禁自动触发压力测试。

---

## 阶段总览与里程碑节奏

| 阶段 | 目标摘要 | 核心验收门禁 | 状态 |
| :--- | :--- | :--- | :--- |
| **P0：工程基座与规范门禁** | 团队角色治理、`AGENTS.md`、Monorepo 骨架、共享 Schema & Liquid Glass 契约、Lint/规范巡检、契约验证与 CI | `check-standards.sh`、`test-fast.sh`（契约+门禁回归 15/15）与 QA 验收全绿 | ✅ 已完成 |
| **M0：原生桌面壳与通信骨架** | 桌面层透明窗口、精准点击穿透、HUD 全局热键、菜单栏、Native↔Web Bridge、Apple Liquid Glass 视觉底座 | 75 文件规范 0 违规、54/54 快速测试全绿、`SmartDesktop.app` 打包与启动冒烟通过 | ✅ 已完成 |
| **M1：本地感知 + 锁定排版 + 4 大内置组件** | 原生 SQLite3 WAL 持久化、Anchor-Aware `LayoutSolver`、5 大实时采集器、安全执行器、历史收纳抽屉与 M1 设置页 | 155 文件规范 0 违规、138/138 全量测试与 3 分辨率 10 张视觉回归零漂移、`state.db` 真机落盘通过 | ✅ 已完成 |
| **M2：四通道 LLM 网关 + 一句话造沙箱微组件** | Keychain、Antigravity/Codex CLI + 本地 Ollama + Gemini 四通道路由、Smart Prompt Bar、严苛 CSP 隔离沙箱 + Token 注入 | 188 文件规范 0 违规、174/174 全量测试与 13 张视觉回归零漂移、零 API Key 真机可一句话造组件 | ✅ 已完成 |
| **M3：全自动上下文大脑与发版打磨** | Chrome 关联、自动规划与热度衰减归档、AI 上下文简报、诊断面板、首次引导、交付手册与隔离压测 | 209 文件规范 0 违规、170/170 快速测试 + 27/27 E2E/视觉零漂移、4/4 手动压测全达标、`SmartDesktop.app` 独立打包运行 | ✅ 已完成 |
| **Stage 1（P0）：Rust 底座加固、内置 SDK 与 AI 契约先行闭环** | 修复 B1–B4 隐患；落地纯 `std` `sd_plugin_sdk` + `.rlib` 缓存；`CrossContractVerifier` + 词法审计 + `rustc JSON` 锁 HTML 修 Rust + 实景离屏视觉门禁；SQLite v4 `plugins` 表 / KV / 日志 / 3 版本快照（`ADR-0009`） | 567 文件规范 0 违规、476 Swift + 172 Canvas + 20 Python 全部通过（B1–B4 回归、`sd_plugin_sdk` & 跨端 6 项校验、SQLite v4 & 3 版本回滚全绿） | ✅ 已完成 |
| **Stage 2（P0/P1）：免安装内置/托管 Rust 工具链与 Inside-Out 打包** | 修复 B5；落地 `sd-darwin-ld` + Clean-room MIT `.tbd` + `prepare-rust-toolchain.sh`；重写 `build-release.sh` Inside-Out 签名 + `build-toolchain.yml`；4 级探测链 + `ManagedToolchainInstaller` + ARM64 Full 离线 DMG（`ADR-0010`） | 575 文件规范 0 违规、490 Swift + 173 Canvas + 20 Python 通过，且本机 `env -i PATH=/nonexistent` 零 CLT 隔离编译冒烟通过 | ✅ 已完成 |
| **Stage 3（P1）：组件级多风格预设、模糊背景图与样式工坊** | `WidgetAppearance` 契约与 7 套预设 Token（`docs/06` 第 10–12 节）；`WidgetAssetStore` CoreImage 预烘焙 + `p90Luminance` 主色护盾；双 Host `smartdesktop://assets/`；`WidgetHost` 五层合成 + `data-card-ink` 沙箱适配 + 样式工坊 + 拖图即用 + 第 16 号工具 `style_widget`（`ADR-0011`） | 613 文件规范 0 违规、510 Swift + 181 Canvas + 20 Python 全部通过（`scrimOpacityFloor >= 0.20`、2 新 RPC、16 工具、资产路径穿越/symlink 攻防、7 套预设 × 亮系统暗图 `data-card-ink` & 零嵌套模糊全绿） | ✅ 已完成 |
| **Stage 4（P1/P2）：双向 Rust 交互闭环、高级微动效与 WASM 双模演进** | 打开 `stdin` 落地 NDJSON-RPC v2（`SmartDesktop.plugin.{invoke,getConfig,onConfigChange}` + 4 新 RPC）；桌面骨架锻造卡、Mock 预览授权门禁、3D Flip Inspector 与 AI 一键诊断修复；M1–M7 微动效与 Haptics 全映射；进阶叠加 `wasm32-wasip1` + 纯 Swift `WasmKit 0.5.1` 双模安全沙箱引擎（`ADR-0009` / `ADR-0010`） | 662 文件规范 0 违规、533 Swift + 195 Canvas + 20 Python + 47 E2E/Visual 共 **795/795** 全量验收通过（含 26 RPC / 19 错误码、NDJSON-RPC v2、Mock 预览授权与 3D Flip Inspector、M1–M7 & Haptics，以及 `wasm32-wasip1` + `WasmKit 0.5.1` Fuel/32MB 内存/Epoch/WASI `ENOSYS` 双模安全沙箱实编实跑） | ✅ 已完成 |

---

## P0：工程基座、共享契约与质量门禁

> 目标：在写第一行业务代码前，把角色治理、目录规范、协议契约、自动化巡检和测试隔离机制一次建稳，确保后续人类或 Agent 协作零腐化。

- [x] **P0-01｜建立 Agent 入口、团队角色体系与仓库基础配置**
  - 创建 `docs/05-team-and-workflow.md`、`.agents/roles/*.md`（6 专职角色定义）与根目录 `AGENTS.md`（强制分角色协作、四条注释/常量红线、数据流/反过度架构/单一边界校验铁律、压测手动隔离规则）
  - 创建 `docs/06-liquid-glass-design-spec.md`（Apple Liquid Glass 量化视觉与交互规格书）
  - 创建 `.gitignore`（排除 `.build/`、`node_modules/`、`dist/`、`.DS_Store`、SQLite 临时文件、本地密钥文件）
  - 完成基线文档的初次 Git 提交
- [x] **P0-02｜初始化 Monorepo 标准目录结构**
  - 按 `03-code-structure-and-standards.md` 创建 `shared/`、`macos/`、`canvas/`、`tests/`、`scripts/`、`docs/adr/`、`docs/runbooks/`
- [x] **P0-03｜定义首版跨端共享契约（`shared/`）**
  - 编写 `shared/protocol/bridge-envelope.schema.json`、`methods.schema.json`、`events.schema.json`
  - 编写 `shared/widget-schema/widget-spec.schema.json`、`capabilities.schema.json`、`theme-tokens.schema.json`
  - 编写 `shared/fixtures/desktop-snapshot.fixture.json` 确定性测试数据（用于前端独立开发、契约测试与视觉基线测试）
- [x] **P0-04｜配置代码风格、静态检查与定制巡检脚本**
  - 配置 Swift `macos/.swiftlint.yml` 与 `macos/.swiftformat`（禁 `!`/`try!`/`print`，开启行数与复杂度限制）
  - 配置 `canvas/tsconfig.base.json`（strict + 路径别名）与 `canvas/biome.json`（禁 `any`/`console.log`）
  - 编写 `./scripts/check-standards.sh` 与 `scripts/lib/` 巡检模块（自动巡检：文件头一句注释、函数体内零注释、跨层 `import` 禁令、文件行数上限、压测隔离守卫）
- [x] **P0-05｜建立统一开发/测试/构建脚本、契约测试与 CI 配置**
  - 编写 `./scripts/dev.sh`、`./scripts/test-fast.sh`、`./scripts/test-e2e-visual.sh`、`./scripts/test-stress-manual.sh`、`./scripts/build-release.sh`
  - 编写 `.github/workflows/ci.yml`（仅跑规范巡检 + 单测 + 集成 + E2E/视觉，**严禁含压测**）与 `.github/workflows/stress-manual.yml`（仅 `workflow_dispatch` 手动触发）
  - 由专职 QA 编写 `tests/contract/` 跨端契约校验与规范巡检回归套件（15 项用例）
  - 记录首份架构决策 `docs/adr/ADR-0001-hybrid-swift-webview-architecture.md`
- [x] **P0 阶段验收**：专职 QA 两轮复验 `PASS`；`./scripts/check-standards.sh`（0 违规）、`./scripts/test-fast.sh`（6 Schema + 夹具 + 数据流闭环 + 15/15 自测全绿）与 `./scripts/test-e2e-visual.sh` 全部通过。

---

## M0：原生桌面壳、点击穿透、HUD 双态与通信骨架

> 目标：先把 macOS 桌面级窗口体验和双端通信彻底打通，尽早在真机桌面上感受到“贴桌面 + 穿透 + 秒呼 HUD”的手感。

- [x] **M0-01｜搭建 SwiftPM 模块化工程骨架（`macos/Package.swift`）**
  - 创建 5 个目标：`SmartDesktopCore`、`SmartDesktopLLM`、`SmartDesktopCollectors`、`SmartDesktopActions`、`SmartDesktopApp`
  - 为每个 Swift 模块创建唯一 `Constants.swift` 并配置单向依赖（验证 `SmartDesktopCore` 零 AppKit/WebKit 依赖）
  - 搭建统一日志封装（`os.Logger`）与领域错误枚举 `SmartDesktopError`
- [x] **M0-02｜实现桌面层透明窗口与双态切换（`SmartDesktopApp/Window/`）**
  - 实现 `DesktopCanvasWindow`（无边框、透明、贴合 `desktopIconWindow + 1` 层级、`canJoinAllSpaces + stationary`）
  - 实现 `DesktopWindowController`（Desktop Mode ↔ HUD Mode 切换、记录并归还 `previousActiveApp` 焦点、多显示器工作区适配）
  - 接入全局热键（默认 `⌥Space`）与 `Esc` 退出 HUD
- [x] **M0-03｜实现空白区精准点击穿透（Hit-Test Click-Through）**
  - 原生侧维护 `HitRegion` 列表，结合全局鼠标移动监听与 `HitRegionEvaluator` 坐标系转换动态切换 `window.ignoresMouseEvents`
  - 处理拖拽小组件期间的锁态保护（`isDragging == true` 强制捕获，拖拽过程中不误触发穿透中断）
- [x] **M0-04｜实现菜单栏常驻控制（`SmartDesktopApp/StatusBar/`）**
  - `StatusBarController` 提供：呼出/关闭 HUD、隐藏/显示桌面画布、暂停/恢复感知、打开设置窗口、退出应用
- [x] **M0-05｜实现 WKWebView 宿主、系统外观同步与双向异步 Bridge（`SmartDesktopApp/Bridge/`）**
  - 实现 `WKURLSchemeHandler`（生产态加载 `smartdesktop://app/` 零端口静态资源并拦截路径穿越；开发态支持 `SMARTDESKTOP_DEV_URL` 切换 Vite HMR）
  - 实现 `WKScriptMessageHandler` 异步 RPC 路由与 Native→Web 事件推送通道
  - 实现 `AppearanceMonitor`：监听 macOS 深/浅模式、系统强调色、壁纸明暗采样及「降低透明度/减弱动态效果」开关，通过 `theme.updated` 实时推送画布
- [x] **M0-06｜初始化 Web 画布工程与 Apple Liquid Glass 视觉底座（`canvas/`）**
  - 初始化 React 19 + TypeScript + Tailwind 4 + Vite + Vitest + Biome 工程及各模块 `constants.ts`
  - 建立 `canvas/src/design-system/`：实现 **Apple Liquid Glass** 完整 19 项 `--sd-*` 主题 Token（三层玻璃材质、镜面高光描边、同心圆角、SF 字体阶梯、系统强调色与无障碍降级态）及 `GlassSurface` / `GlassPill` / `GlassInset` 基础原语
  - 实现 `canvas/src/bridge/`（原生 WKWebView 适配器 + 浏览器独立运行的 Mock Harness）
  - 实现 `canvas/src/layout/hitRegionSync.ts`（常驻容器防抖收集交互热区并上报原生层）与 M0 Liquid Glass 测试验证卡片
- [x] **M0-07｜M0 测试与真机验收**
  - 由专职 QA 编写 `SmartDesktopCoreTests`（16 用例）、`SmartDesktopAppUITests`（6 用例）、`canvas/tests/unit` + `integration`（17 用例），叠加 `tests/contract/`（15 用例 + 6 Schema 夹具闭环）
  - 运行 `./scripts/check-standards.sh`（75 文件 0 违规 + Biome 0 告警）、`./scripts/test-fast.sh`（54/54 全绿）、`./scripts/build-release.sh`（成功生成内嵌画布资源的 `dist/SmartDesktop.app`）及原生进程启动/退出冒烟全绿通过（可随时运行 `open dist/SmartDesktop.app` 或 `./scripts/dev.sh` 进行人工桌面手感体验）

---

## M1：本地感知核心、锁定排版引擎、安全执行器与 4 大内置组件

> 目标：让 SmartDesktop 变成一个**每天已经真能用起来**的开发者智能桌面——看得见真实项目与运行端口，一键进 iTerm2 / Chrome / 编辑器，且锁定锚点稳如磐石。

### 1.1 纯领域内核与存储（`SmartDesktopCore`）
- [x] **M1-01｜实现核心领域模型与依赖注入协议**
  - 定义 `ProjectRecord`、`WidgetInstance`、`CollectorSignal`、`ContextSnapshot`、`GridConfig`、`LayoutPlan`、`UserPreferences`
  - 定义 `ClockProtocol`、`FileSystemProtocol`、`ProcessRunnerProtocol` 注入接口及本地实现
- [x] **M1-02｜实现原生 SQLite3 WAL 持久化层**
  - 基于系统内置 `SQLite3`（零第三方 SPM 依赖）实现并发安全数据库连接、WAL 模式配置与 `PRAGMA user_version` Migration v1（`projects`、`activity_events`、`widgets`、`context_snapshots`、`user_preferences`）
  - 实现 `ProjectRepository`、`WidgetRepository`、`ActivityRepository`（含 14 天滚动清理）、`PreferencesRepository` 与 `DesktopStateService`
- [x] **M1-03｜实现锚点感知排版引擎（`LayoutSolver`）**
  - 实现 Step 1 锁定锚点硬障碍占位（绝不移动、覆盖、挤压或移除任何 `locked == true` 组件）
  - 实现 Step 2 屏幕覆盖率留白预算（默认 ≤ 38%）与边缘视觉偏好/中央 `4...7 × 2...5` 留白权重矩阵
  - 实现 Step 3 防抖动保位加权（Anti-Jitter）、溢出未锁定组件自动转入 `archived` 及 `findPlacement` 抽屉恢复寻位

### 1.2 本地感知采集器与安全动作执行器
- [x] **M1-04｜实现事件总线与核心开发者采集器（`SmartDesktopCollectors`）**
  - 实现 `SignalBus`（多订阅广播、暂停/恢复控制）与 `DirectoryWatcher`（`FSEventStreamCreate` 去抖）
  - 实现 `ProjectGitCollector`（`FSEvents` 3s 去抖 + 休眠唤醒刷新 + `/usr/bin/git` 增量 `status`/`log` 采集与衰减热度）
  - 实现 `DevPortCollector`（8s 轮询 + 息屏自动停跑 + `/usr/sbin/lsof` 监听端口与进程 `cwd` 项目最长前缀归属 + 9 类框架推断）
  - 实现 `InboxCollector`（1s 去抖监听 `~/Downloads` 与系统截图目录新增文件/中英文截图）
  - 实现 `ActiveAppCollector`（`NSWorkspace` 前台应用切换监听）
  - 实现 `ITerm2Collector`（默认关闭的可选开关：感知 iTerm2 活跃会话目录）
- [x] **M1-05｜实现白名单安全动作执行器（`SmartDesktopActions`）**
  - 实现 `ActionPathGuard` 路径规范化、符号链接越界拦截与 `http`/`https` URL 协议守卫
  - 实现 6 个安全动作：`open_project_editor`（优先用户默认编辑器偏好）、`open_in_iterm2`（`NSWorkspace` 直开零弹窗）、`open_in_chrome`、`reveal_in_finder`（目录直开 / 文件定位）、`quick_look_file`、`copy_text`

### 1.3 画布交互、4 大核心 Schema 组件与原生设置页
- [x] **M1-06｜实现弹性网格画布、锁定交互与历史抽屉（`canvas/`）**
  - 实现基于 `BaseWidgetTemplate` + `WidgetRegistry` 模板基类体系的自适应网格、编辑态 60fps 拖拽自锁、右下角 90° 圆弧缩放手柄、右键原生 Liquid Glass 上下文菜单与 `Escape` 分层退出链
  - 实现 `canvas/src/features/drawer/HistoryDrawer.tsx` 历史收纳抽屉（浏览已收纳组件、一键恢复/锁定恢复/永久删除、`LAYOUT_NO_SPACE` 提示）
  - 实现 `canvas/src/store/` 接收全量快照 `state.snapshot` 与增量推送 `signal.updated`
- [x] **M1-07｜实现 4 个核心内置 Schema 组件与通用积木渲染器（`canvas/src/widgets/schema/`）**
  - `ProjectPodsWidget`（活跃项目舱：彩色蓝文件夹单击进 Finder、分支、未提交/未推送数、`:5173` 运行端口徽章直开 Chrome、iTerm2 活跃绿点与右键进编辑器）
  - `DevPortsWidget`（本地服务雷达：呼吸绿点、彩色框架微标签、一键 Chrome 打开/复制地址/右键进 iTerm2）
  - `ContextBriefWidget`（实时上下文简报卡：规则引擎断点摘要与可跳转主线）
  - `InboxDockWidget`（临时收件浮岛：按类型彩色图标芯片、Quick Look 预览、Finder 定位、复制路径）
  - `QuickNoteWidget`（暖琥珀金内联编辑落盘便签）与 `BlocksWidget`（完整 8 类通用积木树渲染器）
- [x] **M1-08｜实现原生 SwiftUI 设置面板可用版（`SmartDesktopApp/Settings/`）**
  - 支持 `NSOpenPanel` 添加/移除多个工作区项目目录、选择默认代码编辑器、独立开关 5 项采集器权限、即时重注册 HUD 全局快捷键（`⌥Space`/`⌃Space`/`⌥⇧Space`/`⌘⇧Space`）与实时外观摘要

### 1.4 M1 配套测试与验收
- [x] **M1-09｜补齐 M1 单元测试与集成测试**
  - `SmartDesktopCoreTests`（35/35）：LayoutSolver 锁定硬约束/边界碰撞/高密度溢出/防抖动、磁盘 SQLite WAL + 重启恢复集成测试
  - `SmartDesktopCollectorsTests`（8/8）：真实临时 Git 仓库采集集成测试、端口解析与框架推断、`Inbox` 中英文截图与 `SignalBus` 测试
  - `SmartDesktopActionsTests`（5/5）：相对路径/符号链接逃逸/非法 URL 协议拦截与默认编辑器优先级测试
  - `SmartDesktopAppUITests`（20/20）+ `canvas/tests/`（37/37）：Store 增量合并、拖拽自锁、历史抽屉恢复/删除/分层 `Escape` 与 4 大组件空态/真实数据单测集成测试
- [x] **M1-10｜建立全量多分辨率可视化验收基线（`tests/visual/`）**
  - 建立暗/亮主题 × 深/浅壁纸 × 3 分辨率（`1440×900` / `1728×1117` / `2560×1440`）× 降低透明度降级态 × 悬浮态 × 右键菜单 × 编辑态 × 历史抽屉共 10 张截图基线并逐张审阅 100% 零像素漂移
- [x] **M1 阶段验收**：`./scripts/check-standards.sh`（155 文件 0 违规）、`./scripts/test-fast.sh`（120/120）、`./scripts/test-e2e-visual.sh`（18/18）与 `./scripts/build-release.sh` 全部通过；真机 `SmartDesktop.app` 已启动并完成 `state.db` WAL 落盘与实时采集运行。

---

## M2：四通道 LLM 网关、一句话定制与沙箱化生成式微组件

> 目标：注入 AI 灵魂——接入本机订阅 CLI（Antigravity `agy` / Codex `codex`）、本地模型（Ollama / OpenAI 兼容）与可选 Google AI Studio（Gemini），跑通「一句话提小需求 → 自动造组件并绕开锁定锚点落位 → 顺手一键锁定」的完整核心闭环。

### 2.1 四通道 LLM 网关与安全存储（`SmartDesktopLLM`）
- [x] **M2-01｜实现 Keychain 凭据存储与隐私脱敏器**
  - 实现 `KeychainCredentialStore`（macOS `Security` 框架安全存 Google AI Studio API Key，绝不落盘明文、绝不下发 WebView）
  - 实现 `PrivacyRedactor` 外发上下文脱敏器（主目录替换为 `~`、屏蔽 API Key/Bearer/密码模式与隐私域名黑名单）
- [x] **M2-02｜实现四类统一 `LLMProvider`（`AntigravityCLI` / `CodexCLI` / `LocalLLM` / `GeminiAPI`）**
  - `AntigravityCLIProvider`：独立空临时目录沙箱直调 `agy --output-format json --json-schema ... --print`，零 API Key 复用订阅
  - `CodexCLIProvider`：独立空临时目录只读沙箱直调 `codex exec --ephemeral -s read-only --output-schema ... -o ...`，零 API Key 复用订阅
  - `LocalLLMProvider`：支持 Ollama `/api/chat` + `/api/tags` 与 OpenAI 兼容 `/v1/chat/completions` + `/v1/models`，含健康检测与模型拉取
  - `GeminiAPIProvider`：直连 Google AI Studio REST API（`x-goog-api-key` + Structured Outputs + Flash/Pro 双档）
- [x] **M2-03｜实现四模式任务路由与容错降级（`LLMGateway`）**
  - 支持 `hybrid`（默认零费混合）、`cli_only`、`local_only`、`cloud_only` 四模式动态热切换与自动降级链
  - 实现结构化输出与沙箱审计失败最多 2 轮带错自修正重试机制
- [x] **M2-04｜完善 Prompt 模板与安全静态审计器（`SmartDesktopLLM/Prompts/`）**
  - 实现 `WidgetGenerationModels`、`PromptTemplateBuilder`（强约束复用 19 项 `--sd-*` Liquid Glass Tokens 与 `window.SmartDesktop` SDK）
  - 实现 `SandboxCodeAuditor` 静态安全审计器（拦截 22 类外链/网络/`eval`/宿主逃逸/`run_shell`/越权动作与订阅）及 `CryptoKit.SHA256` 签名
- [x] **M2-05｜扩展 SwiftUI 设置面板「AI 模型」配置页**
  - 分段 Tab（「通用与感知」+「AI 模型」），支持路由模式、首选订阅 CLI + 自动路径探测、本地模型 URL/拉取模型列表、Keychain `SecureField` 密钥管理与一键「测试连接」实时健康面板

### 2.2 沙箱微组件运行时与 Smart Prompt Bar（`canvas/`）
- [x] **M2-06｜实现隔离沙箱微组件宿主（`canvas/src/widgets/sandbox/`）**
  - `sandboxDocument.ts` & `SandboxWidgetHost.tsx`：严格 `sandbox="allow-scripts"` + `default-src 'none'; connect-src 'none'` CSP `<meta>` 挂载隔离 `iframe`
  - 自动注入全量 19 项 `--sd-*` Apple Liquid Glass Token 与工具类，收到 `theme.updated` 免重载实时热更新
  - 注入冻结版 `window.SmartDesktop` SDK，在宿主唯一信任边界执行 `event.source` + `channelToken` + `capabilities` 双重白名单校验
- [x] **M2-07｜实现 Smart Prompt Bar 与组件对话微调（`canvas/src/features/prompt-bar/`）**
  - 桌面常态保持零杂讯；HUD 底部展示 Apple Floating Pill Glass `SmartPromptBar`（自动聚焦、建议芯片、实时 `thinking`/`generating` 扫光进度与错误重试），专用 90s 长超时适配 CLI 推理
  - 支持右键任意小组件点击「微调需求…」，保留 `userPrompt` 上下文增量原位更新（严格保持原坐标与 `locked` 状态不动），落实 `Escape` 五层关闭优先级链

### 2.3 M2 配套测试与验收
- [x] **M2-08｜补齐四通道 LLM 集成测试与沙箱安全攻防测试**
  - `SmartDesktopLLMTests`（16/16）+ `BridgePromptRoutingTests`（3/3）：Mock 进程/HTTP/Keychain 覆盖全部 4 类 Provider、`PrivacyRedactor`、22 类沙箱攻击向量、4 模式路由/降级/2 轮自修正与绕锁落位
  - `sandboxDocument.test.ts`（3/3）+ `sandboxAndPromptBar.test.tsx`（5/5）：覆盖伪造 `source`/`channelToken`/越权订阅/未声明 `storage`/`run_shell` 攻防拦截、免重载换肤与五层 `Escape` 链
- [x] **M2-09｜补齐核心业务 E2E 测试（`tests/e2e/`）与可视化回归（`tests/visual/`）**
  - `prompt-and-sandbox.e2e.spec.ts`（4/4）：覆盖 HUD 造 Schema & 沙箱倒计时组件、真 Chromium CSP/宿主隔离、多轮新需求下已锁定组件 100% 纹丝不动、右键微调原位保锁与纯净桌面红线
  - `sandbox-and-prompt.visual.spec.ts`（3/3）：新增 `desktop-hud-prompt-bar.png`、`desktop-sandbox-light.png`、`desktop-sandbox-dark.png` 并刷新 `desktop-context-menu.png`，13 张全量视觉基线 100% 像素零漂移
- [x] **M2 阶段验收**：`./scripts/check-standards.sh`（188 文件 0 违规）、`./scripts/test-fast.sh`（149/149）、`./scripts/test-e2e-visual.sh`（25/25）与 `./scripts/build-release.sh` 全部通过（全仓 174/174 全绿），真机 `SmartDesktop.app` 已启动运行。

---

## M3：全自动上下文大脑、Chrome 关联、诊断面板与发版打磨

> 目标：补全“全自动感知与静默流动”的最后一块拼图，完成可观测性、视觉抛光、独立发版打包，并手动执行一次全面压力测试验证长时稳定性。

- [x] **M3-01｜实现 Chrome 标签感知与项目关联（`SmartDesktopCollectors/Chrome/`）**
  - 实现可选开关的 `ChromeCollector`（仅在开关开启且 Chrome 运行时读取近期活跃 Tab，内置 19 项银行/支付/密码管理器/鉴权隐私域名黑名单与非 `http(s)` 拦截，三级项目匹配 + 12 条上限）
  - 将 GitHub Repo/PR、`localhost`、常用技术文档 URL 自动去重合并至项目记录（上限 4 条且不覆写），前端活跃项目舱渲染可点击外部域名胶囊（过滤 `localhost`）与右键「打开关联网页」
- [x] **M3-02｜实现完整全自动规划调度器（`SmartDesktopCore/Planner/AutoPlanner`）**
  - 实现项目与组件综合热度评分（融合近期编辑、iTerm2 活跃、运行端口、用户交互与指数时间衰减）
  - 实现低打扰触发节律（启动/手动、休眠唤醒 ≥ 2 小时、Top 项目稳定切换 ≥ 5 分钟 + 30 分钟冷却窗）
  - 接入 `ContextBriefService` AI 上下文简报自动生成（经 `PrivacyRedactor` 脱敏，按路由配置调用本地/订阅 CLI/云端，离线/超时/畸形输出无缝回退 `RuleContextBriefBuilder` 规则引擎）
  - 实现低热度未锁定组件自动平滑退入历史抽屉，且始终 100% 遵守锁定锚点不可变契约与防抖动保护
- [x] **M3-03｜实现开发者诊断面板（`SmartDesktopApp/Settings/DiagnosticsView`）**
  - 实现线程安全 `DiagnosticsRecorder` 环形缓冲（最近 50 条脱敏 Bridge 消息、30 条 LLM 路由与响应耗时、30 条 LayoutSolver 决策日志、采集器实时健康态与一键复制脱敏诊断报告）并在原生设置页新增「诊断」Tab
- [x] **M3-04｜Apple Liquid Glass 质感抛光、动效与权限引导**
  - 精调 Liquid Glass 镜面高光对比度、组件 180ms 弹性入场（`backwards` 不干扰悬浮/编辑形变）、HUD 150ms/130ms 浮现退场与抽屉 GPU 滑出，并完整覆盖 `reducedTransparency`/`reducedMotion` 无障碍降级
  - 实现 3 步原生 Liquid Glass 首次启动向导（`OnboardingWindowController` / `OnboardingView`：选择工作区目录、配置 AI 通道并测试连接、按需说明并开关 iTerm2/Chrome 权限），并支持从设置页随时重新打开
- [x] **M3-05｜完善独立应用打包与交付手册**
  - 跑通 `./scripts/build-release.sh` 生成自包含 `dist/SmartDesktop.app`（内置编译后 `canvas` 静态资源，零外部依赖）
  - 编写 `docs/runbooks/local-dev-and-release.md`（本地调试、独立打包、权限与 AI 排查、隔离压测运行指南）
- [x] **M3-06｜编写并【手动执行】隔离压力测试套件（`tests/stress/`）**
  - 编写独立 SwiftPM 压测包（`tests/stress/swift/`）：FSEvents 3,000 次写入风暴（实测 3 次合批、CPU 0.421% < 5%）、LayoutSolver 1,000 次高密度随机求解（P99 0.266ms < 5ms、锁定违规 0%、重叠 0%）、SQLite 10 万行近 7 天查询（0.119ms < 20ms）与 14 天清理（10.426ms）
  - 编写独立 Web 压测（`tests/stress/web/`）：200 次沙箱微组件高频创建/销毁 + 100 次 HUD 切换（GC 后 JS 堆内存净增 0.00MB < 30MB、零 `iframe` 泄漏）
  - 经显式授权**手动运行** `./scripts/test-stress-manual.sh --yes` 一次，4/4 指标全绿达标且核验**未接入任何日常测试/Pre-commit/默认 CI**
- [x] **M3 最终发布验收**：`./scripts/check-standards.sh`（209 文件 0 违规）、`./scripts/test-fast.sh`（170/170）、`./scripts/test-e2e-visual.sh`（27/27，13 张基线 100% 零像素漂移）与 `./scripts/build-release.sh` 全绿通过；最终 V0.1 `dist/SmartDesktop.app` 已于本机桌面启动运行。

---

## Post-MVP 演进池（Phase 2–3，不阻塞 V0.1 交付）

- [ ] **V2-01｜一键恢复完整工作现场（Workspace Resume）**：点一下同时恢复项目编辑器 + iTerm2 会话 + 关联 Chrome 页面组
- [ ] **V2-02｜Chrome 跨标签任务聚合卡**：将分散的 GitHub PR、设计稿与技术文档按「正在做的事」聚合成临时调研卡片
- [ ] **V2-03｜时空与情境自动切换（Context Modes）**：工作日白天 / 晚上 / 周末自动切换未锁定区域组件组合（已锁定组件恒定不动）
- [ ] **V2-04｜代码 `TODO/FIXME` 与未推送分支未竟事项雷达**
- [ ] **V2-05｜重复操作微型自动化提案 & 用户显式授权的快捷命令预设**
- [ ] **V2-06｜更多插件化数据源（EventKit 日历、Obsidian 笔记、GitHub PR 通知）与组件配方库（Widget Recipes）导入导出**

---

## V0.4+ 演进实施 ToDo 清单（Stage 1 – Stage 4 · 对应 ADR-0009 / ADR-0010 / ADR-0011）

> **执行纪律**：每个 Stage 启动前由主进程按 `AGENTS.md` 角色红线派单，契约文件（`shared/`）由 `smartdesktop-architect`（及主题 Token 由 `smartdesktop-designer`）先行解冻定稿，随后并行推进原生/前端/基建开发，最终统一由专职 `smartdesktop-qa` 执行 `./scripts/check-standards.sh` + `./scripts/test-fast.sh` + `./scripts/test-e2e-visual.sh` 三重验收（不绿不合并；严禁将压测接入日常门禁）。

### Stage 1（P0）：Rust 底座加固、内置微 SDK 与 Contract-First AI 闭环（[ADR-0009](./adr/ADR-0009-rust-plugin-sdk-bidirectional-rpc-and-contract-first-ai.md)）

- [x] **S1-01｜Phase 0 修复现网真实代码隐患 B1–B4** — Owner：`smartdesktop-native-dev` · 模块：`SmartDesktopLLM`、`SmartDesktopCollectors`
  - 修复 **B1**：`WidgetGenerationService.assembleTweakedWidget` 完整保留 `pluginId: existing.pluginId`，防止 Prompt Bar 微调插件组件后脱钩
  - 修复 **B2**：`RustPluginHost+Lifecycle` 改为连续稳定运行满 `60s` 后才清零 `restartCountsById`，确保 1 帧后 panic 按 `1s → 2s → 4s` 退避 3 次可靠熔断
  - 修复 **B3**：`RustPluginProcessRunner` 分配单调递增 `generation`，`handlePluginExit` 校验 `generation` 防止快速重启旧回调误删新 Runner
  - 修复 **B4**：`RustCodeAuditor` 引入 ~40 行注释/字符串剥离器根除 `"set "`/`offset` 误杀，拦截 `use ... as` 别名与元组 `TcpStream::connect(("ip", port))` 漏杀，`osascript` 写关键词仅扫相邻参数；`SandboxCodeAuditor` 新增拦截非 `none` 的嵌套 `backdrop-filter`；`RustPluginProcessRunner.parseLine` 非法/超长 NDJSON 写入限流告警日志
- [x] **S1-02｜落地统一纯 `std` 内置微 SDK（`sd_plugin_sdk`）与 `.rlib` 按 Commit Hash 缓存** — Owner：`smartdesktop-native-dev` · 模块：`tools/sd-plugin-sdk/`、`SmartDesktopCollectors`
  - 编写 `tools/sd-plugin-sdk/src/lib.rs`（~450–550 行纯 `std` 零外部 crate）：`Plugin` Trait、`run!`、`json!`、RFC 8259 解析（`NaN`/`Infinity` → `null`、32 层/64KB 保护）、单主线程 + 独立 `stdin` 线程事件循环、`stdin` EOF 退防孤儿、`catch_unwind`、宿主代管 KV、安全只读命令 `run_cmd_readonly`
  - 实现 `EmbeddedRustSDKManager`：支持直链工具链预编译 `libsd_plugin_sdk.rlib` + `abi.json` 校验，以及 `commit-hash` 不匹配时自动缓存编译至 `Plugins/.sdk-cache/rlib/<sdkHash8>-<commit8>/`
- [x] **S1-03｜落地 SQLite Migration v4（`plugins` 表 + `widgets.appearance_json`）与插件分层存储治理** — Owner：`smartdesktop-native-dev` · 模块：`SmartDesktopCore`、`SmartDesktopCollectors`
  - 在 `SQLiteMigrations` 追加单一原子 `migrationV4Statements`：新建 `plugins` 表（兼容一次性导入历史 `plugin-state.json`）并预置 `widgets.appearance_json` 可空列
  - 在 `RustPluginHost` 落地宿主代管 `data/kv.json`（≤ 64KB / 64 键，500ms 防抖原子写）、轮转 `logs/plugin.log(.1)`（≤ 512KB）、3 版本零编译原子回滚 `snapshots/`（先 `unlink` 再 `move` 防 ARM64 `vnode` 签名失效）、子进程环境白名单清洗、孤儿插件自动暂停与休眠 `shutdown` 刷盘
- [x] **S1-04｜重构 Contract-First AI 联合生成管线与实景离屏视觉门禁** — Owner：`smartdesktop-native-dev` · 模块：`SmartDesktopLLM`、`SmartDesktopApp`
  - 落地 4 套 ≤ 35 行 1-Shot `RustPluginArchetypes`（`system_metrics` / `localhost_http` / `readonly_cli` / `interactive_timer`）
  - 升级 `RustPluginGenerationDraft` 强制输出 `dataContract`（`camelCase`）、`samplePayloads` 与 `commandContract`
  - 落地本地 0ms `CrossContractVerifier` 6 项确定性跨端校验（Topic 双向闭合、Rust/HTML 字段对齐、`samplePayloads` 验真、指令双端对齐）
  - 升级 `RustPluginCompiler` 启用 `--error-format=json` 提取前 6 条诊断，编译自愈锁定 `manifest`/`dataContract`/`html` 仅经 `RustSourceRepairDraft` 增量修 Rust（将自愈耗时从 45–80s 压至 8–15s）
  - 接入 `SingleWidgetVisualRefiner`：绝不提前运行未授权二进制，以内存仿真快照临时置 `running` + 验真 `samplePayloads` 驱动 3 轮仅改 `html` 的离屏视觉门禁（85+ 早停 / ≥ 80 且零 P0）
- [x] **S1-05｜Stage 1 专职 QA 验收** — Owner：`smartdesktop-qa` · 模块：`macos/Tests/`、`tests/`
  - 补齐 B1–B4 回归测试、`sd_plugin_sdk` 协议与 panic 隔离测试、`CrossContractVerifier` 6 项正负例、词法审计攻防测试、SQLite v4 迁移与 3 版本回滚测试；全绿通过 `./scripts/check-standards.sh`、`./scripts/test-fast.sh`、`./scripts/test-e2e-visual.sh`

---

### Stage 2（P0/P1）：免安装内置/托管 Rust 工具链与 Inside-Out 打包分发（[ADR-0010](./adr/ADR-0010-embedded-rust-toolchain-and-dual-track-distribution.md)）

- [x] **S2-01｜契约增量登记与工具链来源枚举同步** — Owner：`smartdesktop-architect` · 模块：`shared/protocol/`
  - 在 `events.schema.json` 的 `RustToolchainStatus` 增补可选 `source`（`bundled | managed | custom | system`）与结构化诊断字段，保持 100% 向后兼容
- [x] **S2-02｜落地 `sd-darwin-ld`、Clean-room MIT `.tbd` 与工具链构建打包脚本** — Owner：`smartdesktop-infra-dev` · 模块：`tools/`、`scripts/`、`.github/`、`docs/runbooks/`
  - 落地 ~80 行 `tools/sd-darwin-ld/`（参数翻译至 `rust-lld -flavor darwin`、内置 `-adhoc_codesign` 消灭 ARM64 `codesign_allocate` 弹窗）与 Clean-room MIT 最小 Darwin `.tbd`（`libSystem` / `libiconv` / `libresolv`，< 300KB）
  - 编写 `scripts/prepare-rust-toolchain.sh`（锁定官方 `RUST_VERSION` 校验裁剪、预编 `libsd_plugin_sdk.rlib` + `abi.json` + `manifest.json`、输出 ~95MB `tar.zst` 与 `.sha256`）
  - 重写 `scripts/build-release.sh`：彻底删除 `codesign --deep`，实现 Inside-Out 逐一 Mach-O 签名（工具链置 `Contents/Helpers/rust-toolchain/`），支持 `--variant slim`（~22MB）与 `--variant full-arm64`（~165MB）双轨产出
  - 新增 `.github/workflows/build-toolchain.yml` 独立低频构建公证流水线，并集成 `env -i PATH=/nonexistent` 隔离编译运行硬冒烟门禁
- [x] **S2-03｜修复 B5、升级 4 级解析链与实现轻装静默托管安装器** — Owner：`smartdesktop-native-dev` · 模块：`SmartDesktopCollectors`、`SmartDesktopApp`
  - 修复 **B5**：升级 `RustToolchainDetector` 实现 `Bundled` → `Managed` → `User Custom` → `System`（校验 `xcode-select -p` 与真实 `clang` 存在可执行）4 级解析链
  - 实现 `ManagedToolchainInstaller`（可信 HTTPS 域名白名单 + `CryptoKit.SHA256` 验签 + 原子解压切换 `Toolchain/current` + 旧版本与 `cargo-target` 磁盘 GC）
  - 升级 `RustPluginCompiler` 注入便携 `--sysroot` 与 `-C linker=sd-darwin-ld`；在原生设置页「Rust 插件」增加工具链来源徽章、一键安装/清理与磁盘占用管理
- [x] **S2-04｜Stage 2 专职 QA 验收** — Owner：`smartdesktop-qa` · 模块：`macos/Tests/`、`tests/`
  - 补齐 B5 假阳性回归单测、4 级探测优先级单测、`ManagedToolchainInstaller` 哈希验签/失败清理单测；执行 `env -i PATH=/nonexistent` 隔离冒烟断言 `otool -L` 仅链接 `/usr/lib/libSystem.B.dylib` 且 ARM64 具备 `adhoc` 签名；核验 Inside-Out `codesign --verify --strict` 与 `check-standards.sh` / `test-fast.sh` 全绿

---

### Stage 3（P1）：组件级多风格预设、模糊背景图资产通道与第 16 号工具 `style_widget`（[ADR-0011](./adr/ADR-0011-widget-appearance-system-and-blurred-backdrop-architecture.md)）

- [x] **S3-01｜定稿多风格视觉规范与跨端外观契约** — Owner：`smartdesktop-designer` + `smartdesktop-architect` · 模块：`docs/06-liquid-glass-design-spec.md`、`shared/`
  - `smartdesktop-designer`：在 `docs/06-liquid-glass-design-spec.md` 补充第 10–12 节（7 套预设完整数值表、五层模糊底图光学配方、样式工坊 Popover 交互与视觉验收红线）
  - `smartdesktop-architect`：在 `widget-spec.schema.json` 新增可选 `appearance`（`WidgetAppearance`，含 `scrimOpacityFloor >= 0.20`），在 `methods.schema.json` 新增 `widget.updateAppearance` 与 `widget.pickBackdropAsset`，在 `events.schema.json` 追加第 16 号工具 `style_widget`，并更新契约夹具
- [x] **S3-02｜实现原生 `WidgetAssetStore`、双 Host 资产通道与第 16 号工具 `style_widget`** — Owner：`smartdesktop-native-dev` · 模块：`SmartDesktopCore`、`SmartDesktopLLM`、`SmartDesktopApp`
  - 落地 `WidgetAppearance` 强类型领域模型与 `widgets.appearance_json` 持久化（接入 `TurnCheckpoint` 10 轮撤销栈）
  - 实现 `WidgetAssetStore`（CoreImage `CIAffineClamp` + `CIGaussianBlur` + `256–320px` 降采样预烘焙 `WidgetAssets/<sha16>.webp`、一次性提取 `dominantColor` / `avgLuminance` / `p90Luminance`、孤儿资产 GC）
  - 扩展 `SmartDesktopSchemeHandler` 支持 `smartdesktop://assets/<assetId>`（单段正则 + `resolvingSymlinksInPath()` 防穿越 + `immutable` 缓存头），并双 Host 注入 `WKWebViewHost` 与 `OffscreenVisualVerifier`
  - 落地 `widget.updateAppearance`、`widget.pickBackdropAsset`（含原生 `NSOpenPanel` 与 Finder 拖图安全接管）与第 16 号工具 `style_widget`（复用三通道 `LLMGateway.generateImage` 按网格比例匹配画幅、`local_only` 优雅降级 `tinted_frost`）；更新 `NativeGlassBackdropManager` 响应 `cornerRadius` / 主色 `tintColor` / 实底切 `none`
- [x] **S3-03｜实现五层模糊底图合成、沙箱 `data-card-ink` 适配与「样式工坊 Popover」** — Owner：`smartdesktop-canvas-dev` · 模块：`canvas/src/`
  - 在外层 `WidgetHost` 落地 7 套风格预设、预模糊底图 `<img>`、主色确定性 WCAG AA 护盾 Scrim、3.5% Grain 与 `320ms` 封面交叉淡入淡出（严守零嵌套 `backdrop-filter` 与零 Sandbox CSP 降权）
  - 升级 `SandboxWidgetHost` 注入 `data-widget-preset`、`data-card-ink="light | dark"`、`data-density` 与 `--sd-card-*`，彻底解决亮系统配深色图文字发黑问题，并落实 `reducedTransparency` ≥ 7:1 实面降级
  - 实现右键「外观与风格…」/ 编辑态调色盘触发的「样式工坊 Popover」（`风格` · `背景图` · `微效`、内置 12–16 张精选氛围图、60fps 滑块瞬态 `filter` 预览 + 250ms 防抖落盘、AI 生图入口、批量应用 + 3 秒撤销）与 Finder 拖图即用交互
- [x] **S3-04｜Stage 3 专职 QA 验收** — Owner：`smartdesktop-qa` · 模块：`macos/Tests/`、`canvas/tests/`、`tests/`
  - 补齐契约校验（2 新 RPC、16 工具、`WidgetAppearance` 正负例与 `scrimOpacityFloor >= 0.20`）、`WidgetAssetStore` CoreImage 预烘焙与孤儿 GC 测试、`SchemeHandler` 路径穿越/symlink 攻防测试、`style_widget` 撤销与离线降级测试、以及 7 套预设 × 亮系统暗图 `data-card-ink` × `reducedTransparency` 视觉回归基线；全绿通过三大验收脚本（613 文件 0 违规、510 Swift + 181 Canvas + 20 Python 全部通过）

---

### Stage 4（P1/P2）：双向 Rust 交互闭环、高级微动效与 WASM 双模演进（[ADR-0009](./adr/ADR-0009-rust-plugin-sdk-bidirectional-rpc-and-contract-first-ai.md) · [ADR-0010](./adr/ADR-0010-embedded-rust-toolchain-and-dual-track-distribution.md)）

- [x] **S4-01｜契约解冻：双向插件 RPC、错误码与 `capabilities.pluginCommands`** — Owner：`smartdesktop-architect` · 模块：`shared/`
  - 更新 `bridge-envelope.schema.json`（+4 错误码：`PLUGIN_NOT_RUNNING` / `PLUGIN_COMMAND_TIMEOUT` / `PLUGIN_COMMAND_FAILED` / `PLUGIN_ROLLBACK_FAILED`）、`capabilities.schema.json`（+可选 `pluginCommands`）、`methods.schema.json`（+4 RPC：`plugin.invokeCommand` / `plugin.updateConfig` / `plugin.getLogs` / `plugin.rollback`）与 `events.schema.json`（`RustPluginSummary` 可选 `protocolVersion`/`commands`/`configSchema`/`config`/`snapshotCount`/`samplePayloads`）
- [x] **S4-02｜打通原生 Bidirectional NDJSON-RPC v2 运行时与 Bridge 路由** — Owner：`smartdesktop-native-dev` · 模块：`SmartDesktopCore`、`SmartDesktopCollectors`、`SmartDesktopApp`
  - 解除子进程 `/dev/null` 锁定，全面打通 `stdin`/`stdout` v2 帧协议（`init`/`command`/`cancel`/`config.updated`/`ping`/`shutdown` 与 `ready`/`signal` 按主题独立令牌桶/`response` 旁路限流/`kv.set`/`kv.delete`/`log`/`pong`），保持 v1 插件 100% 向下兼容
  - 落地 `PluginFieldSpec`（< 50 行校验）、`BridgeRouter` 4 个新 RPC 路由与单插件并发 ≤ 8 / `timeoutMs <= 30s` 护栏；补齐 `NativeHapticFeedback` 全链路映射（M5）
- [x] **S4-03｜实现沙箱双向 SDK、锻造骨架卡、Mock 预览授权、3D Flip Inspector 与 M1–M7 微动效** — Owner：`smartdesktop-canvas-dev` · 模块：`canvas/src/`
  - 扩展 `sandboxDocument.ts` 与 `SandboxWidgetHost.tsx` 实现 `window.SmartDesktop.plugin.{invoke, getConfig, onConfigChange}`（0ms 乐观态 + 180ms 延迟微光 + `mutating: true` 3 秒原地二次确认 + 失败回滚轻颤）
  - 实现桌面「Ghost Forge Card 骨架锻造卡」、`pending_approval` 的 `samplePayloads` Mock 预览 + 「允许/严禁」权限对比矩阵 + Diff 视图、M/L 卡片原位 3D Fluid Flip / S 卡片侧边 Inspector 配置表单（300ms 防抖热更新 + 滚动日志）与异常卡片「AI 一键诊断修复」入口
  - 严格按防穿帮铁律落地 M1–M7 微动效（双层光标追光淡出、内层 ±2.0° 3D 磁吸视差、Odometer 数字滚动、拖拽惯性倾角、3D Flip `data-hit-untransformed` 冻结底座、Desktop ↔ HUD 聚光环）
- [x] **S4-04｜进阶演进（P2）：同工具链叠加 `wasm32-wasip1` + 纯 Swift `WasmKit 0.5.1` 双模安全引擎** — Owner：`smartdesktop-architect` + `smartdesktop-infra-dev` + `smartdesktop-native-dev` + `smartdesktop-canvas-dev` · 模块：`shared/protocol/`、`scripts/`、`SmartDesktopCollectors`、`canvas/src/`
  - 在 `events.schema.json` 增补可选 `PluginExecutionEngine`（`native | wasm`）、`RustPluginSummary.executionEngine` 与 `RustToolchainStatus.wasmTargetAvailable`（100% 向后兼容）
  - 在便携工具链包追加 ~21MB `rust-std-wasm32-wasip1`，接入零 JIT 权限的纯 Swift `WasmKit 0.5.1` 运行时（macOS 15.0+ / Swift 6.3+ 基线，WASI 能力白名单/`ENOSYS` 阻断 + 32MB 内存上限 + Fuel 步数限流 + Epoch 中断），实现 80% 安全类插件自动走 WASM 硬沙箱 + 20% 高阶系统类插件走原生 Mach-O 双模透明调度
- [x] **S4-05｜Stage 4 专职 QA 全量验收** — Owner：`smartdesktop-qa` · 模块：`macos/Tests/`、`canvas/tests/`、`tests/`
  - 补齐 26 RPC / 19 错误码契约测试、NDJSON-RPC v2 双向并发/超时/取消/v1 兼容集成测试、沙箱 `pluginCommands` 越权攻防测试、Mock 预览授权与 3D Flip Inspector E2E、M1–M7 `reducedMotion` 无障碍退化与零穿帮视觉回归，以及真实 `WasmKit 0.5.1` Fuel/32MB 内存/Epoch/WASI `ENOSYS` 攻防与 `rustc --target wasm32-wasip1` 端到端实编实跑测试；三大门禁 100% 全绿放行（662 文件 0 违规；`test-fast.sh` 533 Swift + 195 Canvas + 20 Python 全部通过；`test-e2e-visual.sh` 47/47 全绿，共 **795/795 零失败**）
