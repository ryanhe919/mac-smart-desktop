<div align="center">

<img src="macos/Sources/SmartDesktopApp/Resources/AppIcon.png" alt="SmartDesktop App Icon" width="128" height="128" />

# SmartDesktop

**面向 macOS 的上下文感知智能活桌面系统**  
*Context-Aware Living Desktop for macOS — Native Swift Shell · Apple Liquid Glass · Conversational AI Agent · Rust/WASI Plugins*

[![macOS](https://img.shields.io/badge/macOS-15.0%2B%20(Liquid%20Glass%2026%2B)-000000?logo=apple&logoColor=white)](docs/runbooks/local-dev-and-release.md)
[![Swift](https://img.shields.io/badge/Swift-6.3%2B-F05138?logo=swift&logoColor=white)](macos/Package.swift)
[![React](https://img.shields.io/badge/Canvas-React%2019%20%2B%20TS%20%2B%20Tailwind%204-61DAFB?logo=react&logoColor=black)](canvas/package.json)
[![WasmKit](https://img.shields.io/badge/Sandbox-WasmKit%20WASI%20%2B%20Rust-DEA584?logo=rust&logoColor=black)](docs/adr/ADR-0010-embedded-rust-toolchain-and-dual-track-distribution.md)
[![Version](https://img.shields.io/badge/Version-v0.6.1-0A84FF)](https://github.com/timestone-org/mac-smart-desktop/releases)
[![CI](https://github.com/timestone-org/mac-smart-desktop/actions/workflows/ci.yml/badge.svg)](https://github.com/timestone-org/mac-smart-desktop/actions/workflows/ci.yml)

[核心特性](#核心特性) · [视觉预览](#视觉预览) · [快速开始](#快速开始) · [系统架构](#系统架构) · [插件与方案生态](#插件与方案生态) · [开发与测试](#开发测试与发版) · [隐私与安全](#隐私权限与安全模型) · [文档索引](#文档与架构决策索引)

</div>

---

## 项目简介

传统 macOS 桌面本质上是「静态壁纸 + 散落的快捷方式 + 僵化的固定小组件」：切换项目时要手动找目录、切编辑器、在 iTerm2 里 `cd`、再去 Chrome 翻本地端口和文档；桌面截图与下载文件越堆越乱。

**SmartDesktop** 将 macOS 桌面重塑为**感知工作流的智能活工作台（Living Workbench）**：

- **默认全自动规划（Autopilot by Default）**：后台持续感知本地 Git 项目、监听端口、近期下载/截图与终端/浏览器上下文，自动将最需要的信息与高频入口排布在屏幕黄金边缘区（默认覆盖率 ≤ 38%，保留壁纸呼吸感）。
- **一句话实时定制（One-Line Intent）**：随时唤出 HUD 态的 **Smart Prompt Bar / 对话式 AI 桌面助手**，一句自然语言即可生成定制小组件、编写并编译 Rust/WASI 采集插件、重排桌面布局、换肤或生成适配壁纸。
- **「🔒 锁定」即绝对锚点（Strict Lock Contract）**：拖拽即自动锁定，已锁定组件在后端 `LayoutSolver` 与 Agent 代码边界中均为不可逾越的硬锚点——位置绝不移动、绝不自动移除、形态绝不擅自改写。
- **AI 造配方与壳，本地引擎喂实时数据**：大模型只在理解需求、生成/微调组件与周期摘要时介入；组件生成后日常刷新 100% 由原生本地采集器实时推送，**零延迟、零额外 Token 消耗、断网可用**。

---

## 视觉预览

### Apple Liquid Glass 深色 / 浅色桌面与壁纸自适应

| 深色模式（Dark Liquid Glass） | 浅色模式（Light Liquid Glass） |
| :---: | :---: |
| ![SmartDesktop Dark Liquid Glass](tests/visual/baselines/desktop-dark-wave.png) | ![SmartDesktop Light Liquid Glass](tests/visual/baselines/desktop-light-warm.png) |

### 对话式 AI 桌面助手（实时思考流 + 步进轨迹）与自定义沙箱微组件

| 对话式 AI 桌面助手与步进执行轨迹 | AI 一句话生成的隔离沙箱微组件 |
| :---: | :---: |
| ![SmartDesktop AI Desktop Assistant](tests/visual/baselines/desktop-assistant-thread-dark.png) | ![SmartDesktop Custom Sandbox Micro-Widget](tests/visual/baselines/desktop-sandbox-dark.png) |

---

## 核心特性

### 1. 双态一体桌面与精准点击穿透
- **静默桌面态（Desktop Layer）**：无边框透明画布稳居壁纸之上、所有普通应用窗口之下（`desktopIconWindow + 1`）；画布实时上报交互热区 `HitRegion`，**空白区域 100% 点击穿透**，不影响原生桌面操作。
- **一键浮现态（Quick Peek / HUD）**：全局热键（默认 `⌥Space`，支持自定义）在 ~150ms 内将整块画布浮现到全屏应用顶层，看状态、点项目、提需求后按 `Esc` 瞬回底层并归还前台应用焦点。
- **多屏与投屏保护**：支持固定目标显示器、HUD 自动跟随鼠标所在屏；支持**一键全局隐身**热键，并在检测到外接显示器镜像投屏（Display Mirroring）时自动隐身保护隐私。

### 2. Apple Liquid Glass 视觉体系与组件样式工坊
- **原生与 Web 融合液态玻璃**：在 **macOS 26+** 上通过双层视图合成在每个组件正下方精准同步原生 `NSGlassEffectView` 折射底座（**macOS 15** 自动平滑回退 `NSVisualEffectView`），上层透明 `WKWebView` 叠合镜面高光描边（Specular Rim）、同心圆角、SF Pro / SF Mono 等宽数字与悬浮同频缩放。
- **系统联动与无障碍降级**：实时同步深/浅色外观、系统强调色、桌面壁纸主色与亮度；开启系统「降低透明度」或「减弱动态效果」时自动切换至高对比度磨砂实面（WCAG AA/AAA 可读性保障）与温和淡入淡出。
- **7 套组件外观预设 & 模糊氛围底图（样式工坊）**：支持 `liquid_glass`、`frosted_photo`、`aurora_mesh`、`tinted_frost`、`editorial_mono`、`warm_paper`、`neon_telemetry` 七套预设；支持本地选图、**Finder 拖图即用**与 AI 生氛围底图，经 CoreImage 离线预烘焙并由主色 WCAG AA 护盾与 `data-card-ink` 自动翻转文字极性，严守零嵌套 `backdrop-filter` 性能红线。

### 3. 开箱即用的本地感知与内置开发者组件
- **5+1 本地实时采集器**：
  - `ProjectGitCollector`：`FSEvents` 监听授权项目目录，异步采集分支、未提交/未推送数、近期 Commit 与衰减热度；
  - `DevPortCollector`：轻量探测本机监听 TCP 端口与进程工作目录，自动归属项目并推断 9 类常见开发框架；
  - `InboxCollector`：监听 `~/Downloads` 与系统截图目录，告别桌面文件堆积；
  - `ActiveAppCollector`：纯事件驱动感知应用切换节奏；
  - `ITerm2Collector` & `ChromeCollector`（**默认关闭、按需开启**）：可选联动 iTerm2 会话与 Chrome 关联仓库/文档标签页（内置 19 项隐私域名黑名单）。
- **核心内置 Schema 组件**：**活跃项目舱**（一键进编辑器 / iTerm2 / Chrome / Finder）、**本地服务雷达**、**实时上下文简报**、**临时收件浮岛**（Quick Look 预览 / 一键复制路径）、**快捷便签**与 **8 类通用声明式积木**；支持 S / M / L / XL 尺寸与无硬上限自定义大尺寸组件。
- **锚点感知排版与历史抽屉**：`LayoutSolver` 严守锁定锚点不可变约束与防抖动保位；溢出的未锁定组件自动柔和收纳至历史抽屉，随时一键恢复或永久删除。

### 4. 四通道零 API Key 友好 AI 引擎与 17 工具对话式 Agent
- **四通道统一网关（零费用起步）**：
  | 通道 | 说明 | 计费 / 隐私特性 |
  | :--- | :--- | :--- |
  | **Antigravity CLI** (`agy`) | 复用本机订阅 CLI（`--sandbox` 隔离），支持流式思考与 Nano Banana 3 生图 | 零额外 API 费用 |
  | **Codex CLI** (`codex`) | 复用本机订阅 CLI（`-s read-only --ephemeral` 隔离），支持推理摘要与 GPT Image 2 生图 | 零额外 API 费用 |
  | **本地 / 兼容模型** | 原生支持 **4 种协议**：`ollama`、OpenAI Chat Completions (`openai_compatible`)、OpenAI Responses (`openai_responses`)、Anthropic Messages (`anthropic_compatible`) | 100% 离线可控，数据不出本机 |
  | **Google AI Studio (Gemini)** | Flash / Pro 双档模型 + Gemini Image 生图，API Key 存于 macOS Keychain | 可选云端高性能 |
- **4 种路由模式**：`hybrid`（默认混合降级）、`cli_only`、`local_only`（离线零出境）、`cloud_only`。
- **17 个原子工具的对话式桌面 Agent**：
  - 覆盖感知与离屏视觉取图（4）、生命周期管理（4）、空间排布（2）、组件设计与美化（2）、Rust 插件联合生成与迭代修改（2）、组件外观换肤 `style_widget`（1）、壁纸生成替换 `generate_and_apply_wallpaper`（1）、本地偏好记忆 `save_user_preference`（1）；
  - **实时脱敏思考流 + 可折叠执行轨迹**：原生适配全部 7 类 LLM/CLI 思考协议，流式推送脱敏 `thinking_delta` 与子步骤日志，完成后保留完整可折叠 `steps` 时间线；
  - **离屏真实渲染视觉审校闭环**：AI 生成/美化组件与布局时在离屏真实壁纸合成视图下进行 DOM/沙箱运行期体检与多模态审校精修；
  - **安全护栏与原子撤销**：代码级 `LockedWidgetGuard`（触及锁定组件强制二次确认）、**10 轮桌面/外观/壁纸原子撤销栈**、协作式取消与原生设置页可管理的 SQLite `user_memories` 偏好记忆。

### 5. 双形态小组件 + Rust / WASI 双模插件扩展
- **双形态小组件运行时**：内置声明式 **Schema 组件** + 严格断网隔离 `iframe` 的 **Generative 沙箱微组件**（`sandbox="allow-scripts"` + `default-src 'none'; connect-src 'none'` + 自动注入 `--sd-*` Liquid Glass Token 与冻结版 `window.SmartDesktop` SDK）。
- **通用 Rust 插件系统与 AI 联合编译**：
  - 内置纯 `std` 零外部依赖的 `sd_plugin_sdk`（`tools/sd-plugin-sdk/`）与双向 **NDJSON-RPC v2** 协议（支持前端调用插件指令、热更新配置、滚动日志与 3 版本零编译原子回滚）；
  - **免 Xcode CLT 便携工具链**：自研 `sd-darwin-ld` + Clean-room MIT Darwin `.tbd` 桩库，支持随 App 离线内置（`full-arm64`）或按需 SHA-256 验签托管安装；
  - **WASM + Native 双模调度**：内置纯 Swift 零 JIT 的 `WasmKit 0.5.1`（`wasm32-wasip1`）硬沙箱运行时（32MB 内存上限 + Fuel 步数限流 + Epoch 中断 + WASI `ENOSYS` 阻断），80% 安全类插件自动走 WASM 沙箱，高阶系统类插件经静态词法审计与人工审核后走原生 Mach-O；
  - **内置完整示例插件**：[examples/plugins/agent-office](examples/plugins/agent-office/README.md) —— 将本机运行的 Orca / Claude Code / Codex 会话实时可视化为一座 Liquid Glass 现代办公空间。

### 6. 跨设备 `.sdpreset` 方案分享与本地方案库
- 注册 macOS 原生 `.sdpreset` 文档类型（UTI `com.smartdesktop.preset`），支持 **Finder 双击导入**、菜单栏一键导出整套桌面或右键导出单张小组件，以及原生设置页「方案管理」多方案切换。
- 基于纯 Swift + 系统 `zlib`（零第三方 ZIP 依赖）实现 **5 步零信任导入安检**（解压炸弹/路径穿越/symlink/二进制拦截 → SHA-256 核对 → 本地重跑沙箱与 Rust 静态安全审计 → 预览与冲突决策 → 原子落盘 + 一键撤销）。
- **严格隐私默认边界**：永不导出 Keychain API Key、AI 模型配置、工作区路径、项目历史、AI 记忆或任何可执行二进制；便签私有状态与桌面壁纸默认不打包，须显式勾选并经过隐私风险提示。

---

## 系统架构

### 分层架构总览

```mermaid
flowchart TD
    subgraph WebCanvas["Web 画布层 (内置 WKWebView · React 19 + TypeScript + Tailwind 4)"]
        Grid["锚点感知网格画布 & 3D 微动效"]
        Schema["Schema 声明式组件 (BaseWidgetTemplate + Registry)"]
        Sandbox["隔离沙箱宿主 (CSP iframe + Liquid Glass Tokens + SDK)"]
        Assistant["Smart Prompt Bar / 对话式 AI 助手 / 样式工坊 / 历史抽屉"]
    end

    subgraph Bridge["Native ↔ Web 契约桥接 (shared/ JSON Schema · 28 RPC · 9 Events)"]
        RPC["WKScriptMessageHandler (双向异步 RPC + 事件推送)"]
        Scheme["自定义 WKURLSchemeHandler (smartdesktop://app & assets)"]
        Glass["NativeGlassBackdropManager (NSGlassEffectView 同步底座)"]
    end

    subgraph NativeCore["Swift 原生内核 (macOS 15.0+ · Swift 6.3 · SwiftPM 单向分层)"]
        AppShell["SmartDesktopApp (双态窗口 / 点击穿透 / 菜单栏 / SwiftUI 设置 / 离屏审校)"]
        Core["SmartDesktopCore (纯领域 · 零 AppKit/WebKit: LayoutSolver / AutoPlanner / SQLite WAL / PresetZip)"]
        LLM["SmartDesktopLLM (4 通道网关 / 7 类思考流 / 17 工具 Agent / 审计器 / 生图)"]
        Collectors["SmartDesktopCollectors (Git / Port / Inbox / iTerm2 / Chrome / Rust+WasmKit 插件宿主)"]
        Actions["SmartDesktopActions (路径/URL 守卫 + 6 类白名单原生动作)"]
    end

    WebCanvas <--> RPC
    WebCanvas -. 零端口静态资源 & 预模糊资产 .-> Scheme
    WebCanvas -. HitRegion 几何/材质同步 .-> Glass
    RPC <--> AppShell
    AppShell --> Core
    AppShell --> LLM
    AppShell --> Collectors
    AppShell --> Actions
    LLM --> Core
    Collectors --> Core
    Actions --> Core
```

### 核心技术栈与模块边界

| 层级 | 技术选型 | 核心职责与工程铁律 |
| :--- | :--- | :--- |
| **共享契约层 (`shared/`)** | JSON Schema Draft 2020-12 | 跨端唯一事实源（28 RPC、9 事件主题、21 错误码、组件规格、7 风格外观、`.sdpreset` v1） |
| **纯领域内核 (`SmartDesktopCore`)** | Swift 6.3 · 系统 SQLite3 (WAL) · Darwin `zlib` | **严禁 import `AppKit`/`SwiftUI`/`WebKit`**；承载 `LayoutSolver`、`AutoPlanner`、SQLite v1–v4 存储、`PresetZipArchive` |
| **AI 引擎 (`SmartDesktopLLM`)** | Swift Concurrency · `CryptoKit` · `Security` Keychain | 4 通道统一网关、7 协议流式思考解析、17 工具 ReAct Agent、沙箱/Rust 静态安全审计、`PrivacyRedactor` |
| **采集与插件 (`SmartDesktopCollectors`)** | `FSEvents` · `WasmKit 0.5.1` (`WasmKitWASI`) · `sd_plugin_sdk` | 实时信号总线、5+1 开发者采集器、便携 Rust 编译器、原生 Mach-O + WASM 双模插件宿主 |
| **安全动作 (`SmartDesktopActions`)** | `NSWorkspace` · `QuickLook` · `NSPasteboard` | 路径/symlink/URL 协议单一守卫 + 6 类安全动作，严禁任意 Shell 执行 |
| **原生薄壳 (`SmartDesktopApp`)** | AppKit · SwiftUI · WebKit · CoreImage · Carbon HotKey | 双态透明窗口、点击穿透、`NSGlassEffectView` 同步、离屏视觉审校、应用内 SHA-256 自动更新 |
| **Web 画布 (`canvas/`)** | React 19 · TypeScript 5.9 (`strict`) · Tailwind 4 · Vite 8 | 声明式画布与 Liquid Glass 交互层；生产态内嵌 `.app`，通过 `smartdesktop://` 加载，**本机零暴露 HTTP 端口** |

---

## 快速开始

### 环境要求

| 类别 | 要求 |
| :--- | :--- |
| **操作系统** | **macOS 15.0+**（Apple Silicon 优先，兼容 Intel）；**macOS 26+** 自动启用原生 `NSGlassEffectView` Liquid Glass 材质 |
| **从源码构建** | **Swift 6.3+**（Xcode / Swift 工具链）、**Node.js 24+**、**pnpm 10+**、**Python 3** |
| **可选静态检查** | `brew install swiftlint swiftformat` |
| **可选 AI 通道** | 本机已安装的 `agy` / `codex` CLI、`ollama`（或任意 OpenAI/Anthropic 兼容本地服务）、或 Google AI Studio API Key（**不配置任何模型也能完整使用本地感知与内置组件**） |

### 方式一：直接下载预编译发行版（推荐日常使用）

1. 前往 [GitHub Releases](https://github.com/timestone-org/mac-smart-desktop/releases) 下载最新版安装包：
   - **标准轻装版（`SmartDesktop-<version>-macos-universal.dmg` / `.zip`）**：~22 MB，Apple Silicon + Intel 通用，需编译 Rust 插件时可在设置页一键按需托管安装工具链；
   - **ARM64 全量离线版（`full-arm64`）**：内嵌完整便携 Rust + `wasm32-wasip1` 工具链，免安装 Xcode CLT 即可离线生成与运行 Rust/WASM 插件。
2. 拖入 `/Applications/SmartDesktop.app` 并启动（菜单栏常驻，不占 Dock 图标）。
3. 跟随首次启动 3 步向导：选择你的代码项目目录 → 选择 AI 通道（或跳过）→ 按需开启 iTerm2 / Chrome 权限。
4. 按 **`⌥Space`** 呼出/收起 HUD，或在菜单栏管理桌面、历史抽屉、方案导入导出与设置。

### 方式二：从源码本地联调

```bash
# 1. 克隆仓库
git clone https://github.com/timestone-org/mac-smart-desktop.git
cd mac-smart-desktop

# 2. 安装 Web 画布依赖
pnpm --dir canvas install

# 3. 启动全栈热更新联调（Vite HMR 127.0.0.1:5173 + macOS Debug 原生壳）
./scripts/dev.sh
```

**纯前端独立预览（无需启动 macOS 原生壳）**：

```bash
pnpm --dir canvas dev
# 浏览器打开 http://127.0.0.1:5173
# 未检测到 WKWebView 时自动启用内置 Browser Mock Harness 与确定性夹具数据
```

---

## 插件与方案生态

### 1. Rust + WASI 双模插件
你既可以在对话助手中直接说 *「帮我写一个监控本机 CPU 温度与风扇转速的 Rust 小组件」* 让 AI 自动完成契约设计、源码生成、词法审计、编译自愈与离屏视觉验收，也可以参考仓库内置示例手动开发插件：

- 示例插件目录：[examples/plugins/agent-office/](examples/plugins/agent-office/README.md)（实时可视化本机 Orca / Claude Code / Codex Agent 工位）
- 纯 `std` 内置微 SDK：[tools/sd-plugin-sdk/](tools/sd-plugin-sdk/)
- 详细架构规范：[ADR-0009](docs/adr/ADR-0009-rust-plugin-sdk-bidirectional-rpc-and-contract-first-ai.md) · [ADR-0010](docs/adr/ADR-0010-embedded-rust-toolchain-and-dual-track-distribution.md)

### 2. `.sdpreset` 桌面方案导入与分享
- **导出**：菜单栏点击「导出桌面方案…」（整套桌面），或右键任意小组件选择「导出小组件方案…」（单卡）；
- **导入**：在 Finder 中直接**双击任意 `.sdpreset` 文件**，或在菜单栏/设置页「方案管理」导入，系统自动执行 5 步零信任安全审计并弹出预览对比窗口，支持替换/合并与一键撤销；
- 详细格式规范：[shared/preset-schema/preset-bundle.schema.json](shared/preset-schema/preset-bundle.schema.json) · [ADR-0013](docs/adr/ADR-0013-widget-preset-sharing-and-local-library.md)

---

## 目录结构

```text
SmartDesktop/
├── docs/                          # 权威设计文档（01–06）、13 份 ADR 与运维手册
│   ├── 01-product-design.md       # 产品方案与锁定硬契约（PRD）
│   ├── 02-architecture.md         # 系统分层架构、Bridge、LLM、插件与数据流
│   ├── 03-code-structure-and-standards.md  # Monorepo 目录、四条代码红线与五层测试规范
│   ├── 04-development-plan.md     # P0 → M0–M3 → Stage 1–4 里程碑与演进计划
│   ├── 05-team-and-workflow.md    # 多角色 Agent Team 协作体系
│   ├── 06-liquid-glass-design-spec.md      # Apple Liquid Glass 量化视觉规范与 7 套外观预设
│   ├── adr/                       # 架构决策记录（ADR-0001 ~ ADR-0013）
│   └── runbooks/                  # 本地调试、签名公证、工具链打包与排障手册
├── shared/                        # 跨端唯一共享契约层（零运行时依赖）
│   ├── protocol/                  # Bridge RPC / Event / Envelope JSON Schema
│   ├── widget-schema/             # Widget 规格、能力白名单与 Liquid Glass Token Schema
│   ├── preset-schema/             # .sdpreset v1 方案包 Schema
│   └── fixtures/                  # 前后端与视觉回归共享的确定性测试夹具
├── macos/                         # SwiftPM 多模块原生工程（Swift 6.3 / macOS 15.0+）
│   ├── Package.swift
│   ├── Sources/
│   │   ├── SmartDesktopCore/      # 纯领域内核（零 AppKit/WebKit）
│   │   ├── SmartDesktopLLM/       # 四通道 LLM 网关、17 工具 Agent、安全审计与生图
│   │   ├── SmartDesktopCollectors/# 本地感知采集器、SignalBus、Rust+WasmKit 宿主
│   │   ├── SmartDesktopActions/   # 路径/URL 守卫与白名单原生动作执行器
│   │   └── SmartDesktopApp/       # AppKit/SwiftUI/WKWebView 薄壳、离屏视觉审校与更新器
│   └── Tests/                     # 各模块 Swift 单元测试、集成测试与 App UI 冒烟测试
├── canvas/                        # Web 画布工程（React 19 + TypeScript + Tailwind 4 + Vite）
│   ├── src/
│   │   ├── bridge/                # Native↔Web 双向 RPC、单一入站校验与 Browser Mock
│   │   ├── design-system/         # Apple Liquid Glass 语义 Token 与玻璃材质原语
│   │   ├── layout/                # 弹性网格、拖拽自锁、缩放、微动效与 HitRegion 上报
│   │   ├── widgets/               # BaseWidgetTemplate + 内置 Schema 组件 + 隔离沙箱宿主
│   │   └── features/              # Smart Prompt Bar、对话式助手、样式工坊、历史抽屉与插件检视器
│   └── tests/                     # Vitest 单元测试与集成测试
├── tools/                         # Rust 便携插件基础设施
│   ├── sd-plugin-sdk/             # 纯 std 零外部依赖 Rust 插件微 SDK
│   ├── sd-darwin-ld/              # 免 Xcode CLT Darwin 链接器包装（内置 ad-hoc 签名）
│   └── darwin-sysroot/            # Clean-room MIT 最小 Darwin .tbd 桩库
├── examples/plugins/              # 官方示例插件（含 agent-office）
├── tests/                         # 跨端高级测试套件
│   ├── contract/                  # Swift ↔ TS 共享 Schema 契约一致性与门禁自测
│   ├── e2e/                       # Playwright 业务全链路 E2E 测试
│   ├── visual/                    # Apple Liquid Glass 多主题/多分辨率视觉回归与基线
│   └── stress/                    # [物理隔离] 仅手动触发的高并发与内存稳定性压测套件
├── scripts/                       # 联调、规范巡检、测试、工具链组装、签名与发布脚本
└── .github/workflows/             # CI、Release CD、便携工具链构建与手动压测工作流
```

---

## 开发、测试与发版

### 日常命令速查

| 命令 | 作用说明 |
| :--- | :--- |
| `./scripts/dev.sh` | 启动 Vite HMR + macOS Debug 全栈联调 |
| `pnpm --dir canvas dev` | 启动纯浏览器 Mock 画布预览 |
| `./scripts/check-standards.sh` | 运行规范巡检（注释/常量四铁律、文件行数上限、跨层 `import` 禁令、压测隔离、SwiftLint/SwiftFormat/Biome） |
| `./scripts/test-fast.sh` | 极速验证门禁（规范巡检 + 共享契约校验 + Swift 测试 + Canvas Vitest） |
| `./scripts/test-e2e-visual.sh` | 运行 Playwright 业务全链路 E2E + Apple Liquid Glass 多分辨率视觉基线回归（首次需 `pnpm --dir canvas exec playwright install chromium`） |
| `./scripts/build-release.sh` | 构建自包含 `dist/SmartDesktop.app`（支持 `--variant slim\|full-arm64`、`--arch native\|universal`、`--package`、`--allow-adhoc`） |
| `./scripts/prepare-rust-toolchain.sh` | 离线/官方锁定版本组装便携 Rust + `wasm32-wasip1` 工具链并执行 `env -i` 隔离冒烟 |
| `./scripts/generate-app-icon.sh` | 使用 Nano Banana 3 或自定义高清图生成 10 档 `.icns` 应用图标 |
| `./scripts/tag-release.sh <ver>` | 校验 SemVer、同步版本号并打 Tag 触发 GitHub Actions Release CD |

### 五层测试体系与压测隔离红线

1. **单元测试（Unit）**：Swift Testing / XCTest + Vitest；
2. **集成与契约测试（Integration & Contract）**：真实 SQLite WAL、真实临时 Git 仓库、Mock LLM 协议与降级、`tests/contract/` 双端 Schema 一致性校验；
3. **业务全链路 E2E**：Playwright 覆盖冷启动、对话造组件、锁定不漂移、沙箱攻防拦截、3D Flip Inspector 与抽屉恢复；
4. **可视化回归（Visual Regression）**：暗/亮主题 × 深/浅壁纸 × 3 分辨率 × 降低透明度降级态 × 7 套预设基线逐像素比对；
5. **压力测试（Stress · 严格手动隔离）**：`tests/stress/` 与 `./scripts/test-stress-manual.sh`（及 `.github/workflows/stress-manual.yml`）**严禁接入**日常开发脚本、Pre-commit Hook 或默认 PR CI，仅在显式手动确认后运行：
   ```bash
   ./scripts/test-stress-manual.sh
   ```

> 更多关于**固定证书签名（Developer ID / 自签名免更新重授权）**、Apple 公证、便携工具链构建与系统日志排查，请查阅完整手册：[docs/runbooks/local-dev-and-release.md](docs/runbooks/local-dev-and-release.md)。

---

## 隐私、权限与安全模型

SmartDesktop 深入本地开发工作流，将隐私主权与最小权限作为底层架构红线：

1. **Local-First 数据主权**：所有上下文、活动事件（默认 14 天自动滚动清理）、组件与偏好记忆仅存储于本机 `~/Library/Application Support/SmartDesktop/state.db`；API Key 仅存于 macOS Keychain，绝不明文落盘、绝不下发 WebView。
2. **双向隐私脱敏（`PrivacyRedactor`）**：外发至任意 LLM 通道的上下文、以及全部 7 类模型/CLI 产出的实时思考流，在离开 `SmartDesktopLLM` 前统一经 `PrivacyRedactor` 脱敏（主目录替换为 `~`、掩码密钥/Bearer Token、过滤 19 类银行/密码管理器隐私域名）。
3. **最小权限与独立开关**：工作区目录由用户主动授权，绝不全盘静默扫描；iTerm2 / Chrome 自动化、Downloads / 截图监听与屏幕录制均提供独立开关，关闭即彻底停止采集。
4. **多层沙箱与白名单执行**：
   - 动作执行器仅开放 6 类安全白名单动作，**严禁 AI 静默执行任意 Shell 命令**；
   - AI 生成的微组件运行在零网络、零同源权限的隔离 `iframe`（`sandbox="allow-scripts"` + `default-src 'none'; connect-src 'none'`），须经静态安全审计器校验；
   - Rust 插件支持零 JIT 的 `WasmKit` WASI 硬沙箱（32MB 内存 / Fuel / Epoch / `ENOSYS`），原生插件强制经过词法安全审计与用户显式审核。

---

## 文档与架构决策索引

### 核心设计文档
- [01-product-design.md](docs/01-product-design.md) — 产品愿景、双态桌面、锁定硬契约与路线图
- [02-architecture.md](docs/02-architecture.md) — 技术分层架构、Bridge 协议、SQLite、LLM 网关、Agent 与插件系统
- [03-code-structure-and-standards.md](docs/03-code-structure-and-standards.md) — Monorepo 目录索引、四条代码红线、反腐化铁律与五层测试体系
- [04-development-plan.md](docs/04-development-plan.md) — 阶段里程碑（P0 → M0–M3 → Stage 1–4）与演进池
- [05-team-and-workflow.md](docs/05-team-and-workflow.md) — 多角色协作职责与 6 步流转规范
- [06-liquid-glass-design-spec.md](docs/06-liquid-glass-design-spec.md) — Apple Liquid Glass 量化视觉规范、Token 数值表与 7 套外观预设
- [docs/runbooks/local-dev-and-release.md](docs/runbooks/local-dev-and-release.md) — 本地联调、图标生成、固定证书签名、Release CD 与排障手册
- [AGENTS.md](AGENTS.md) — AI Agent 协作总纲与代码规范红线

### 架构决策记录（ADRs）

| 编号 | 决策主题 |
| :--- | :--- |
| [ADR-0001](docs/adr/ADR-0001-hybrid-swift-webview-architecture.md) | Swift 原生壳 + WKWebView 混合桌面架构与 `smartdesktop://` 零端口承载 |
| [ADR-0002](docs/adr/ADR-0002-subscription-cli-and-local-llm-providers.md) | 订阅 CLI（Antigravity / Codex）与本地模型四通道 LLM 网关 |
| [ADR-0003](docs/adr/ADR-0003-visual-verified-ai-layout-and-bento-widgets.md) | 双层可视化验证管线与 AI Bento 桌面布局设计 |
| [ADR-0004](docs/adr/ADR-0004-conversational-desktop-agent-and-tool-calling.md) | 对话式桌面 Agent、结构化工具调用、锁定二次确认与 10 轮撤销栈 |
| [ADR-0005](docs/adr/ADR-0005-visual-verified-ai-wallpaper-generation.md) | 三通道视觉校验适配桌面壁纸生成与原子回滚 |
| [ADR-0006](docs/adr/ADR-0006-cd-release-icon-and-auto-update.md) | GitHub Release CD、Nano Banana 3 图标流水线与 SHA-256 应用内自动更新 |
| [ADR-0007](docs/adr/ADR-0007-rust-plugin-extension-system-and-ai-compiler.md) | 通用 Rust 插件扩展体系与 AI 编译自愈 |
| [ADR-0008](docs/adr/ADR-0008-creative-agent-intelligence-and-memory.md) | 创造型桌面 Agent 能力升级、分档推理温度与本地脱敏偏好记忆 |
| [ADR-0009](docs/adr/ADR-0009-rust-plugin-sdk-bidirectional-rpc-and-contract-first-ai.md) | 纯 `std` `sd_plugin_sdk`、双向 NDJSON-RPC v2 与 Contract-First AI 闭环 |
| [ADR-0010](docs/adr/ADR-0010-embedded-rust-toolchain-and-dual-track-distribution.md) | 免安装内置/托管 Rust 工具链、Inside-Out 签名与 `WasmKit` WASM 双模引擎 |
| [ADR-0011](docs/adr/ADR-0011-widget-appearance-system-and-blurred-backdrop-architecture.md) | 组件级 7 风格预设、CoreImage 模糊底图资产通道与 `style_widget` |
| [ADR-0012](docs/adr/ADR-0012-assistant-thinking-stream-and-multi-format-llm-trace.md) | 实时脱敏思考流、步进执行轨迹与 7 类 LLM/CLI 流式协议扩展 |
| [ADR-0013](docs/adr/ADR-0013-widget-preset-sharing-and-local-library.md) | 跨设备 `.sdpreset` 方案导出/导入、零信任 5 步安检与统一本地方案库 |

---

## 路线图（Roadmap）

- [x] **V0.1 – V0.3**：原生双态桌面壳、点击穿透、Apple Liquid Glass、本地 5+1 采集器、锁定排版引擎、四通道 LLM 网关、对话式 Agent 与视觉审校闭环、自动更新
- [x] **V0.4 – V0.5**：纯 `std` `sd_plugin_sdk` & NDJSON-RPC v2、免 CLT 便携 Rust 工具链 + `WasmKit` WASM 双模安全沙箱、7 套组件外观预设与样式工坊、实时思考流与 7 协议流式扩展、跨设备 `.sdpreset` 方案分享与本地方案库、XL 与自由大尺寸组件
- [ ] **Post-MVP 演进方向**：
  - 一键恢复完整工作现场（Workspace Resume：编辑器 + iTerm2 会话 + Chrome 页面组联动）
  - Chrome 跨标签任务聚合卡（PR / Issue / 设计稿 / 文档智能归拢）
  - 时空与情境自动切换（工作日 / 下班 / 周末自动切换未锁定区域）
  - 代码 `TODO/FIXME` 与未推送分支低打扰雷达
  - 更多官方与社区插件（EventKit 日历、Obsidian 笔记、GitHub PR 通知等）

---

## 参与贡献

欢迎通过 Issue 反馈问题、提出创意，或提交 Pull Request 参与共建！

### 提交前检查清单
1. **遵循项目代码规范**：阅读 [docs/03-code-structure-and-standards.md](docs/03-code-structure-and-standards.md) 与 [AGENTS.md](AGENTS.md)，特别注意：
   - 跨端字段变更须遵循 **Contract-First**（先更新 `shared/` Schema，再同步 Swift 与 TypeScript）；
   - 遵守四条注释与常量红线（文件头一句功能注释、类/函数一句功能注释、函数体内零注释、常量统一收口至模块唯一 `Constants.swift` / `constants.ts`）；
   - 严守 `SmartDesktopCore` 零 UI 依赖与单一信任边界原则；
2. **使用 Conventional Commits**：例如 `feat(layout): ...`、`fix(window): ...`、`docs(readme): ...`；
3. **运行本地质量门禁**：
   ```bash
   ./scripts/check-standards.sh
   ./scripts/test-fast.sh
   # 若改动 UI、交互或 Bridge 协议，请同时运行：
   ./scripts/test-e2e-visual.sh
   ```

---

## 许可证（License）

- 本项目仓库根目录暂未添加全局 `LICENSE` 文件，正式对外开源分发前请维护者确认并补充对应的开源许可证（如 MIT / Apache-2.0）。
- [tools/darwin-sysroot/](tools/darwin-sysroot/) 中的 Clean-room Darwin `.tbd` 桩库采用 MIT 协议分发，详见 [tools/darwin-sysroot/LICENSE-MIT](tools/darwin-sysroot/LICENSE-MIT)。
