# SmartDesktop 技术架构设计文档

> **文档状态**：已采纳并落地基线版（Implemented：ADR-0001 / ADR-0002 / ADR-0003 / ADR-0004 / ADR-0005 / ADR-0007 / ADR-0008 / ADR-0009 / ADR-0010 Phase 1 & Phase 2 / ADR-0011 全部全量落地，662 文件 0 违规、795/795 终验通过；架构演进对齐：ADR-0012 实时思考流与 7 类 LLM/CLI 协议扩展、ADR-0013 `.sdpreset` 跨设备小组件方案导出/导入与统一本地方案库、ADR-0014 统一小组件与 Rust 插件脚手架标准）  
> **技术栈**：Swift 原生壳（macOS 15.0+ / Swift 6.3+ · AppKit + SwiftUI + WKWebView）+ Web 画布（TypeScript + React + Tailwind + Vite）+ 通用 Rust 插件双模扩展（纯 `std` `sd_plugin_sdk` + Bidirectional NDJSON-RPC v2 + 便携内置/托管双轨 Rust 工具链 + 纯 Swift `WasmKit 0.5.1` `wasm32-wasip1` WASI 安全沙箱）  
> **AI 引擎（V0.4+）**：四通道统一网关（`AIProviderChoice` 固定 4 通道：Antigravity CLI / Codex CLI 零费订阅 + 本地/兼容模型 4 协议 `ollama`/`openai_compatible`/`openai_responses`/`anthropic_compatible` + Google AI Studio Gemini API，覆盖全部 7 类接口/CLI 流式思考提取与降级、分任务推理力度与差异化温度、多模态 Vision 审校、创造型对话式 ReAct Agent 17 工具调用（含 `save_user_preference`、`style_widget` 与 `edit_rust_plugin_widget`）、实时脱敏思考流与步进执行轨迹 `steps`、一键创意提案 `suggestions` 及 Contract-First AI 联合生成 Rust 插件小组件；其中 Antigravity / Codex / Gemini 三通道支持壁纸与组件氛围底图生图）  
> **本地存储**：SQLite（Migration v1–v4，含 `user_memories`、`plugins` 与 `widgets.appearance_json`）+ macOS Keychain + `~/Library/Application Support/SmartDesktop/{Plugins,WidgetAssets,Toolchain,Presets}/`

---

## 1. 架构总览与核心设计原则

### 1.1 分层架构图

```mermaid
flowchart TD
    subgraph WebCanvas["Web 画布层 (内置 WKWebView · React + TS + Tailwind)"]
        Grid["锚点感知网格引擎 (Anchor-Aware Grid)"]
        SchemaRenderer["Schema 声明式组件渲染器"]
        SandboxHost["沙箱微组件宿主 (Isolated iframe + CSS Tokens)"]
        PromptBar["Smart Prompt Bar / 对话式桌面助手 & 历史抽屉"]
    end

    subgraph Bridge["Native ↔ Web 通信桥接"]
        MsgHandler["WKScriptMessageHandler (RPC / Event Push)"]
        Scheme["自定义 WKURLSchemeHandler (smartdesktop://)"]
    end

    subgraph NativeCore["Swift 原生壳与后台内核 (AppKit + Swift Concurrency)"]
        WinCtrl["DesktopWindowController (桌面层 / HUD / 点击穿透)"]
        StatusBar["StatusBar & SwiftUI Settings"]
        subgraph Collectors["本地感知采集层 (Collectors)"]
            C1["ProjectGitCollector (FSEvents + git)"]
            C2["DevPortCollector (lsof + cwd)"]
            C3["ITerm2Collector (AppleScript)"]
            C4["ChromeCollector (AppleScript, 可选)"]
            C5["Inbox & ActiveApp Collector"]
            C6["RustPluginHost & RustPluginCompiler (NDJSON 子进程宿主)"]
        end
        Bus["SignalBus (AsyncStream 事件总线)"]
        Memory["ContextStore (SQLite v3 含 user_memories)"]
        Planner["AutoPlanner / LayoutSolver & LayoutAestheticEvaluator"]
        LLM["LLMGateway / DesktopAgentService (17工具 + 创意提案) & RustPluginGenerationService"]
        Verifier["OffscreenVisualVerifier (真实壁纸合成离屏截图 + DOM/沙箱运行期体检)"]
        WallpaperMgr["DesktopWallpaperManager (唯一落盘 + NSWorkspace + 主题重采样)"]
        Executor["SafeActionExecutor (白名单动作执行器)"]
        Keychain["macOS Keychain (API Key 隔离)"]
    end

    WebCanvas <--> MsgHandler
    WebCanvas -. "静态资源加载" .-> Scheme
    Verifier -. "复用真实画布资源" .-> Scheme
    MsgHandler <--> WinCtrl
    MsgHandler <--> Planner
    MsgHandler <--> Executor
    Collectors --> Bus
    Bus --> Memory
    Bus -- "实时数据推送" --> MsgHandler
    Memory <--> Planner
    Planner <--> LLM
    LLM -. "VisualVerifying 协议注入" .-> Verifier
    LLM -. "WallpaperManaging 协议注入" .-> WallpaperMgr
    LLM -. "读取凭据" .-> Keychain
```

#### SwiftPM 模块单向依赖红线（含双层可视化验证）

```mermaid
flowchart LR
    Core["SmartDesktopCore\n(纯领域 · 零 AppKit/WebKit)\nLayoutSolver / LayoutAestheticEvaluator\n«protocol» VisualVerifying & WallpaperManaging\n«protocol» RustPluginHosting & RustPluginCompiling\nPluginModels / UserMemoryRepository (SQLite v3) / DOMVisualIssueKind(+sandboxRuntimeError)"]
    LLM["SmartDesktopLLM\n(仅依赖 SmartDesktopCore · 零 WebKit)\nLLMGateway (+ 分档推理/温度 & 三通道生图)\nDesktopAgentService (17工具 + 锁守卫 + suggestions + 沙箱自愈)\nWidgetGenerationService (沙箱优先) / RustPluginGenerationService / ContextBriefService\nRustCodeAuditor / SandboxCodeAuditor / PrivacyRedactor / AILayoutDesignService"]
    Collectors["SmartDesktopCollectors\n(仅依赖 SmartDesktopCore)\nBuilt-in Collectors + SignalBus\nRustToolchainDetector / RustPluginCompiler / RustPluginHost"]
    Actions["SmartDesktopActions\n(仅依赖 SmartDesktopCore)"]
    App["SmartDesktopApp\n(薄 UI 壳 · AppKit/SwiftUI/WebKit)\nOffscreenVisualVerifier (含 sd:sandbox:health) / DesktopWallpaperManager\nDesktopWindowController / SettingsView (含 Rust 插件与 AI 记忆管理)"]

    LLM --> Core
    Collectors --> Core
    Actions --> Core
    App --> Core
    App --> LLM
    App --> Collectors
    App --> Actions
```

> **依赖红线核查**：`SmartDesktopCore` 严格保持零 `AppKit`/`SwiftUI`/`WebKit` 依赖；`SmartDesktopLLM` 仅依赖 `SmartDesktopCore`；所有涉及真实 `WKWebView` 离屏渲染的 `OffscreenVisualVerifier` 与涉及 `NSWorkspace` 壁纸替换的 `DesktopWallpaperManager` 完全隔离在 `SmartDesktopApp`，在应用装配根（`AppDelegate`）分别通过 `VisualVerifying` 与 `WallpaperManaging` 协议注入（测试时可直接注入 Mock）。

### 1.2 五条架构铁律
1. **单向权威状态（Single Source of Truth）**：所有组件元数据、锁定状态、坐标、本地信号与上下文记忆均由 Swift 原生侧唯一权威状态服务 `DesktopStateService`（SQLite + 内存状态机；历史 `M0SnapshotStore` 与 `SnapshotStoring` 已退役收口）统一持有；Web 画布是声明式视图与交互前端，崩溃重启可秒级无损还原。
2. **零外露本地服务**：生产模式下 Web 画布编译产物打包进 `.app/Contents/Resources/canvas/`，通过自定义 `WKURLSchemeHandler` 加载，不在本机开启额外 HTTP 端口。
3. **刷新与推理彻底解耦**：LLM 只负责生成/更新 `WidgetRecipe` 与上下文摘要；组件日常数据刷新完全走 `Collectors → SignalBus → WebView` 本地推送链路，零大模型开销。
4. **安全隔离前置**：API Key 仅存于 Keychain，绝不进入 WebView；AI 生成代码运行在零网络/零同源权限的隔离 `iframe` 中，只能通过能力声明的白名单 SDK 与宿主交互。
5. **锁定硬约束下沉到内核**：组件 `locked` 状态不仅控制前端 UI，更直接作为后端 `AutoPlanner` 与 `LayoutSolver` 的不可变硬约束。

---

## 2. macOS 原生外壳核心机制（Swift / AppKit）

### 2.1 双态窗口架构（`DesktopWindowController`）
应用启动后创建一个覆盖目标显示器可用工作区的无边框透明 `DesktopCanvasWindow: NSWindow`：

- **通用窗口属性**：
  - `styleMask = [.borderless, .fullSizeContentView]`
  - `isOpaque = false`，`backgroundColor = .clear`，`hasShadow = false`
  - `collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]`
- **静默桌面态（Desktop Mode）**：
  - `level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)`：稳稳位于壁纸与系统桌面层之上、所有普通应用窗口之下。
  - 鼠标事件默认穿透（`ignoresMouseEvents = true`），仅当鼠标进入活跃小组件区域时瞬间切换为可交互（见 2.2）。
- **一键浮现态（HUD / Quick Peek Mode）**：
  - 通过全局热键（Carbon `RegisterEventHotKey` / `KeyboardShortcuts`）、菜单栏或画布主动发起 `canvas.enterHUD`（如桌面态点击顶部可交互 AI 状态/待确认胶囊或空桌面恢复入口）触发。
  - 记录切换前的 `previousActiveApp` → 将窗口 `level` 提升至 `.floating` → `ignoresMouseEvents = false` → Web 画布展现轻度毛玻璃背板与 Smart Prompt Bar → 强制前台激活输入焦点；打开任意原生系统窗口（设置、首次引导、方案导入/导出、检查更新）前先自动退出 HUD 避免全屏浮动层遮挡。
  - **9 级 `Escape` 退出权归还 WebView**：原生侧绝不拦截非画布窗口（`NSOpenPanel`、设置、引导等）的 `Esc`；当 `DesktopCanvasWindow` 为焦点窗口且 WebView 就绪时，不再于 HUD 态无条件抢吞 `Esc`，而是放行至 Web 画布按 9 级统一退出栈逐级消费（Level 0 IME/原生控件 → 1 右键菜单 → 2 样式工坊 → 3 插件审查/检查器/卡背 → 4 历史抽屉 → 5 收起对话面板 → 6 桌面微调条 → 7 编辑态 → 8 末级调用 `canvas.dismissHUD` 退回桌面层并交还焦点给 `previousActiveApp`）；仅在 WebView 尚未就绪或内容进程异常时由原生兜底执行 `exitHUDMode()`。再次触发热键或点击空白遮罩同样恢复 Desktop Mode 并交还焦点。
- **多显示器策略**：
  - 桌面层按配置固定在主显示器或用户指定的已连接显示器（指定外接屏断开时自动回退至主显示器）；
  - HUD 呼出时支持自动跟随当前鼠标所在显示器展示并重算安全区域，退出 HUD 后自动还原至桌面目标显示器。
- **全局一键隐身与外接镜像投屏自动隐身**：
  - 支持全局一键隐身快捷键与菜单栏切换，即时隐藏桌面层与 HUD（后台仍维持低频状态感知），再次触发即可恢复；
  - 监听系统屏幕拓扑变更，检测到外接显示器处于镜像投屏（Display Mirroring）时自动隐身，避免演示与投屏遮挡；断开镜像后，若非用户手动保持隐藏，则自动恢复可见。
- **受控 WebView 导航隔离（`WKWebViewHost` / `SEC-H1`）**：
  - `WKNavigationDelegate` 对所有导航实施严格白名单拦截——主框架仅允许 `smartdesktop://app`（Debug 态额外允许本机环回开发源），子框架仅允许 `about:srcdoc` 与 `about:blank` 沙箱文档，彻底阻断沙箱 `iframe` 外跳、协议探测与新窗口导航。

### 2.2 空白区点击穿透机制（Hit-Test Click-Through）
桌面层应用最核心的原生体验细节在于「点小组件能交互，点空白处能正常操作底层桌面」：
1. Web 画布通过 `ResizeObserver` / 布局变化实时计算所有可见小组件及悬浮控件的屏幕矩形集合 `HitRegion[]`（CSS 像素坐标），防抖 50ms 同步至原生侧：`canvas.updateHitRegions(rects)`。
2. 在 Desktop Mode 下，原生侧监听全局鼠标移动事件（`NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged])`）与本地移动事件：
   - 当光标落入任一 `HitRegion` 时，设置 `window.ignoresMouseEvents = false`；
   - 当光标离开所有 `HitRegion`（且当前不在拖拽操作中）时，立即设置 `window.ignoresMouseEvents = true`。
3. 结果：极低 CPU 占用，鼠标移到任意小组件上即可悬浮、滚动、点击、拖拽，移出组件边缘即刻还原为原生桌面穿透手感。

### 2.3 菜单栏与原生设置面板
- `StatusBarController`（`NSStatusItem`）：提供一键呼出 HUD、一键隐身/恢复桌面（菜单项展示当前隐身热键，隐身态下菜单栏图标切换为 `eye.slash`）、直达历史收纳抽屉与进入桌面布局编辑模式（经 Bridge 推送 `canvas.command` 事件驱动画布响应）、**导出桌面方案… / 导入方案…**（`.sdpreset`，详见 ADR-0013）、暂停/恢复自动感知以及打开设置窗口。
- `SettingsWindow`（SwiftUI）：采用 macOS 原生 Liquid Glass 材质样式，管理开机自启（基于 `SMAppService.mainApp`）、多显示器目标屏与 HUD 跟随策略、全局快捷键（HUD 呼出与一键隐身）、工作区目录授权、AI Provider 与路由模式（含 Keychain 凭据隔离及本地模型连通性测试）、**「AI 记忆与偏好」**（直连本地 SQLite `user_memories` 查看/单条删除/一键清空，零多余 Web RPC）、Rust 工具链与插件管理、**「方案管理」**（统一基于 `Presets/<id>.sdpreset` 的本地方案保存/切换应用/重命名/导出分享/导入入库/删除与撤销最近导入，详见 ADR-0013）、隐私开关（Chrome/iTerm2/Downloads）与默认代码编辑器。

### 2.4 Apple Liquid Glass 原生与 Web 融合渲染机制
为使透明 `WKWebView` 画布与 macOS 桌面壁纸及原生系统风格无缝融合，采用 **「原生感知 + 原生 `NSGlassEffectView` 同步底座 + Web 镜面高光与交互层」** 方案：
1. **原生系统外观与环境采样（`AppearanceMonitor`）**：
   - 监听 macOS 深/浅外观切换（`effectiveAppearance`）、系统强调色变更（`NSColor.controlAccentColor`）、辅助功能状态（`accessibilityDisplayShouldReduceTransparency` / `accessibilityDisplayShouldReduceMotion`），以及桌面壁纸低频亮度/主色调采样；
   - 状态变化时通过 Bridge 推送 `theme.updated` 事件，驱动前端毫秒级切换玻璃明暗参数与系统强调色。
2. **原生 `NSGlassEffectView` 同步底座机制（双层内容视图合成）**：
   - **突破 WebKit 平台限制**：透明 `WKWebView` 内的 CSS `backdrop-filter` 仅作用于 WebView 自身渲染树，无法实时模糊或折射窗口背后的真实 macOS 桌面壁纸。为此，`DesktopCanvasWindow` 内容层拆分为 **下层原生玻璃承载视图** + **上层全透明 `WKWebView` 交互层**，主窗口底板保持全透明以透出真实壁纸。
   - **像素级热区驱动同步**：复用 `canvas.updateHitRegions` 上报的 `HitRegion`（除几何 `x/y/width/height` 外携带可选 `id`、`cornerRadius`、`glassStyle`、`tintColor`、`isHovered`），由原生 `NativeGlassBackdropManager` 实时驱动下层视图：
     - `glassStyle` 为 `"clear"` / `"regular"` 时，在对应组件、右键菜单或胶囊正下方精准挂载并同步 `NSGlassEffectView`（macOS 26+，对应 `.clear` / `.regular` 样式与 `cornerRadius`，如小组件 `22`、右键菜单 `14`、胶囊 `height/2`），在旧版 macOS（14/15）平滑回退至 `NSVisualEffectView`（`.hudWindow` / `.behindWindow`）；
     - `glassStyle` 为 `"none"` 或省略时，仅作为点击拦截热区，不挂载原生玻璃底座；
     - 携带可选 `tintColor`（6 位 sRGB 十六进制色值，如 `#0A84FF`）时，原生层按低透明度微染至 `NSGlassEffectView.tintColor`（省略时保持无染色透明液态玻璃）；
     - 悬浮同频微放大：Web 侧由**外层未缩放宿主容器**上报基础未缩放矩形与 `isHovered: true`（避免上报已被 CSS 缩放的矩形引发双重缩放）；原生层在非拖拽（`isDragging == false`）且未开启减弱动效（`reducedMotion == false`）时，围绕该基础矩形中心对原生玻璃底座平滑缩放 `1.02×`，与 Web 内层卡片悬浮动画 100% 同频对齐；
     - 借助稳定 `HitRegion.id` 复用已有原生玻璃视图实例，在拖拽/缩放帧中仅更新几何 `frame` 与圆角，杜绝频繁创建与销毁；
     - **语义分层排序（`NativeGlassBackdropView`）**：原生玻璃底座按稳定语义层级显式排序，彻底解耦 Web DOM 插入顺序，与画布统一 `z-index` 严格对齐——退场 `.clear`（10）→ 活跃桌面组件 `.clear`（20）→ 底部 Dock 与顶部状态/编辑胶囊 `.regular`（30）→ 拖拽提升态组件 `.regular`（35）→ 历史抽屉（42）→ 样式工坊与插件 Popover（48）→ 右键菜单（55，绝对最顶层）；退场玻璃保留在原语义层完成动画，避免跳层遮挡高层菜单或浮层；
   - SwiftUI 设置页与原生弹窗在 macOS 26+ 上同样优先使用系统原生 `NSGlassEffectView` / `.glassEffect()`，旧版平滑回退至 `NSVisualEffectView`。
3. **Web 画布镜面高光与语义表面层**：
   - 上层全透明 `WKWebView` 负责渲染交互内容、**壁纸亮度自适应轻度玻璃染色层**、**镜面高光渐变描边（Specular Rim，左上迎光/右下收光）与微弱内发光斜角**以及**柔和多层环境投影**，与下层原生玻璃折射底座严丝合缝叠合（独立浏览器开发/视觉测试态下自动以 CSS `backdrop-filter` 近似回退）；
   - 当原生下发 `reducedTransparency == true` 时，下层底座与上层 Web 表面同步切换为高对比度实感磨砂表面，确保无障碍可读性。

---

## 3. Native ↔ Web 通信协议（Bridge Protocol）

### 3.1 通道封装
- **Web → Native（RPC 请求）**：调用 `window.webkit.messageHandlers.smartDesktop.postMessage(payload)`。
  - **入站来源强校验（`SEC-C1` / `SEC-H1`）**：`BridgeRouter` 的 `WKScriptMessageHandler` 在信任边界强制核验 `message.frameInfo.isMainFrame == true` 且来源协议与主机为 `smartdesktop://app`（Debug 态额外允许本机环回开发源），直接丢弃任何子框架 `iframe` 或非受信任源投递的脚本消息，与 `WKWebViewHost` 的子框架 `about:srcdoc`/`about:blank` 导航隔离形成纵深防御。
- **Native → Web（RPC 响应与事件推送）**：原生通过 `webView.evaluateJavaScript` 回调 `window.__SD_BRIDGE__.receive(envelope)`。
  - **单遍强类型 JSON 线缆封包（`DF-07`）**：`BridgeRouter` 出站统一采用 `BridgeTypedResponse` / `BridgeTypedEvent` 单遍直编 UTF-8 JSON，高频 `canvas.updateHitRegions` 入站走单遍泛型解码（`BridgeTypedRequest`），消除中间 `JSONValue` AST 往返分配。

```ts
// 统一消息封包
type BridgeRequest = {
  kind: "request";
  id: string;
  method: string;
  params?: Record<string, unknown>;
};

type BridgeResponse = {
  kind: "response";
  id: string;
  ok: boolean;
  result?: unknown;
  error?: { code: string; message: string };
};

type BridgeEvent = {
  kind: "event";
  topic: string;
  payload: unknown;
  ts: number;
};
```

### 3.2 核心接口清单

| 方向 | 方法 / 主题 | 说明 |
| :--- | :--- | :--- |
| Web → Native | `canvas.ready` | 画布初始化完成，请求全量状态快照（返回 `StateSnapshot`） |
| Web → Native | `canvas.updateHitRegions` | 同步活跃组件矩形热区 `regions`（含可选 `id`/`cornerRadius`/`glassStyle`/`tintColor`/`isHovered`）与拖拽态 `isDragging`（驱动空白穿透、拖拽保护与原生 `NSGlassEffectView` 底座同步） |
| Web → Native | `canvas.enterHUD` | 请求原生从桌面态平滑切入 HUD 态（如点击桌面顶部可交互 AI 状态/待确认胶囊或空桌面恢复入口，参数与结果均为 `EmptyObject`） |
| Web → Native | `canvas.dismissHUD` | 请求退出 HUD 态回归桌面层 |
| Web → Native | `canvas.clearPlannerStatus` | 画布关闭规划错误或美学评分横幅时，同步将原生 `DesktopStateService` 权威 `plannerStatus` 重置为 `idle`，防止后续 `state.snapshot` 推送复活旧状态 |
| Web → Native | `canvas.reportLog` | 上报画布结构化诊断与异常日志（`level` / `scope` / `message` / 可选 `detail`），在 Bridge 单一信任边界校验长度上限后写入统一持久化 `AppLogger`（`.canvas` 分类），返回 `{ recorded }` |
| Web → Native | `widget.submitPrompt` | 提交用户一句话需求（指定 `targetWidgetId` 微调单组件；`targetWidgetId == nil` 时由 Native 自动意图路由至单组件生成或 AI 桌面布局设计，布局结果以稳定 `widgetId: "layout-plan"` 返回权威 `StateSnapshot`） |
| Web → Native | `widget.updatePlacement` | 拖拽/缩放后提交新网格坐标 `grid` 与 `locked` 状态 |
| Web → Native | `widget.setLocked` | 锁定或解锁指定小组件 |
| Web → Native | `widget.updateState` | 持久化指定组件的私有 JSON 状态（如 `quick_note` 文本或沙箱 `SmartDesktop.storage`）回写 SQLite |
| Web → Native | `widget.updateAppearance` | 更新单组件/全部组件或默认的外观配置（`WidgetAppearance`，详见 ADR-0011）并原子回写 SQLite `widgets.appearance_json` |
| Web → Native | `widget.pickBackdropAsset` | 经原生 `NSOpenPanel` 选图（`file_picker`）、三通道 AI 生成（`ai_generate`）或 Finder 拖图直达字节流（`inline_data`，附带单信任边界校验的可选 `imageDataBase64` 与 `fileName`）摄入组件氛围底图，经 CoreImage 预烘焙为 `WidgetAssets/<sha16>.webp` 并返回色度采样（ADR-0011） |
| Web → Native | `widget.archive` / `widget.restore` / `widget.delete` | 收纳至历史抽屉、恢复（指定 `locked`）或永久删除 |
| Web → Native | `signal.refresh` | 手动触发指定 `topics`（或全部已启用采集器与上下文简报）立即刷新 |
| Web → Native | `action.invoke` | 携带 `widgetId` 与强类型 `SafeAction` 触发白名单原生动作（打开编辑器 / iTerm2 / Chrome / Finder / Quick Look / 剪贴板） |
| Web → Native | `assistant.sendMessage` | 向对话式桌面 Agent 发送消息（携带 `sessionId`、`message`、可选 `focusedWidgetId` 与次轮显式确认 `confirmLockedIds`），返回 `reply`、`toolCalls`、`canUndo`、`visualScore`、`pendingConfirmation`、可选 `suggestions`（`0..3` 枚一键创意提案 `AssistantSuggestedAction`）、可选 `steps`（`≤20` 步按时间序持久化的 `AssistantExecutionStep` 思考与执行轨迹）与权威 `StateSnapshot` |
| Web → Native | `assistant.undoTurn` | 按 `sessionId`（及可选 `turnId`）从内存 10 轮撤销栈弹出 `TurnCheckpoint` 原子回滚桌面快照 |
| Web → Native | `assistant.resetSession` | 清空指定 `sessionId` 的对话历史、待确认锁定态与内存撤销栈 |
| Web → Native | `plugin.list` | 查询全部已注册 Rust 插件摘要与本地 Rust 工具链状态（返回 `{ plugins, rustToolchain }`） |
| Web → Native | `plugin.approve` | 人工审核通过指定 `pluginId`（含导入后延迟编译触发、核验源码与编译产物双哈希 `<sourceSHA256>:<artifactSHA256>` 并落库 SQLite `plugins.approved_sha256`）并启动插件运行，返回 `{ plugin, snapshot }` |
| Web → Native | `plugin.setEnabled` | 启用或停用已批准的指定 `pluginId` 插件进程，返回 `{ plugin, snapshot }` |
| Web → Native | `plugin.remove` | 停止并移除指定 `pluginId` 插件（含磁盘目录与绑定状态清理），返回 `{ snapshot }` |
| Web → Native | `plugin.scanLocal` | 重新探测本机 Rust 工具链并扫描本地 `Plugins/` 目录中的插件清单与源码哈希，返回 `{ plugins, rustToolchain, snapshot }` |
| Web → Native | `plugin.invokeCommand` | 经 Bidirectional NDJSON-RPC v2 调用已启用插件声明的双向命令（参数经 `PluginFieldSpec` 校验，支持超时与取消，ADR-0009） |
| Web → Native | `plugin.updateConfig` | 更新插件运行配置与可选采样周期覆盖并即时热推送至插件进程，返回 `{ plugin, snapshot }`（ADR-0009） |
| Web → Native | `plugin.getLogs` | 读取指定插件轮转日志 `logs/plugin.log(.1)` 的最新脱敏日志行（ADR-0009） |
| Web → Native | `plugin.rollback` | 零编译回滚指定插件至历史已批准快照版本并刷新状态快照（ADR-0009） |
| Web → Native | `preset.exportWidgets` | 唤起原生 `.sdpreset` 导出面板（省略 `widgetIds` 导出整套活跃桌面方案；传入 `widgetIds` 导出选定/右键单卡小组件，返回 `{ opened: true }`，ADR-0013） |
| Native → Web | `state.snapshot` | 推送完整桌面态（网格配置、窗口模式、主题、规划器状态、活跃组件列表、抽屉列表、内置信号快照、Rust 插件列表、`pluginSignals` 与 `rustToolchain`） |
| Native → Web | `signal.updated` | 增量推送某个内置数据源更新（`signal` + 强类型 `data`，键名统一沿用 6 个内置 `SignalTopic`） |
| Native → Web | `planner.status` | 推送后台 `AutoPlanner` 与传统 `widget.submitPrompt` 的规划/生成进度（`idle` / `thinking` / `generating` / `ready` / `error`） |
| Native → Web | `window.modeChanged` | 通知画布当前处于 `desktop` 还是 `hud` 模式 |
| Native → Web | `theme.updated` | 推送系统深/浅外观、强调色、壁纸色调与亮度及降低透明度/减弱动效无障碍状态（`ThemeState`） |
| Native → Web | `assistant.progress` | 推送对话式 Agent 步级/工具级实时进度（`thinking` / `thinking_delta` / `tool_running` / `tool_done` / `tool_skipped` / `tool_error` / `ready` / `error`，携带 `sessionId`、`turnId`、协议钳制于 `0...20` 的 `stepIndex`、17 工具枚举 `AssistantToolName`、`callId`、子步骤进度 `message`、可选经脱敏的流式思考 `thinking` 与错误码） |
| Native → Web | `canvas.command` | 推送原生菜单栏触发的画布 UI 指令（`payload.command` 为闭合枚举 `open_drawer` / `enter_edit_mode`，分别打开历史收纳抽屉与进入桌面布局编辑模式） |
| Native → Web | `plugin.signalUpdated` | 增量推送经 `RustPluginHost` 单一信任边界校验后的插件 NDJSON 指标帧（`payload: PluginSignalData`，含 `topic`、`data`、`ts`） |
| Native → Web | `plugin.stateChanged` | 推送 Rust 插件注册表或工具链状态变更（`payload: { plugins, rustToolchain }`） |

---

## 4. 本地感知采集层（Collectors Pipeline）

所有采集器遵循统一协议 `SignalCollector`，运行在后台非阻塞 `Task` 中，事件先经去抖（Debounce）与合并，再发布至 `SignalBus`：

```swift
protocol SignalCollector: AnyObject, Sendable {
    var collectorId: String { get }
    var isEnabled: Bool { get }
    func start(emit: @escaping @Sendable (SignalEvent) -> Void) async
    func stop() async
    func refreshNow() async
}
```

### 4.1 首批核心采集器实现细节

| 采集器 | 实现机制 | 采集频次 / 触发 | 所需权限 |
| :--- | :--- | :--- | :--- |
| **`ProjectGitCollector`** | `FSEvents` 监听用户授权的项目根目录（默认忽略 `.git/objects`, `node_modules`, `.build`, `DerivedData`）；检测到变更时，对对应仓库异步执行 `git status --porcelain=v2 --branch` 与 `git log -n 5 --format=...` | 事件驱动（去抖 3s）+ 启动扫描 + 休眠唤醒刷新 | 用户通过 `NSOpenPanel` 显式授权目录（Security-Scoped Bookmark 持久化） |
| **`DevPortCollector`** | 后台调用 `lsof -iTCP -sTCP:LISTEN -P -n -F pcn` 获取本机监听 TCP 端口与 PID，再解析对应进程工作目录 `cwd`（`lsof -a -p <pid> -d cwd -Fn`）并关联到已发现的 `projects` | 轻量周期轮询（每 8s；息屏/休眠自动暂停） | 无额外特殊权限（仅读取当前用户进程） |
| **`ITerm2Collector`** | 通过 AppleScript 读取 iTerm2 当前各窗口/Tab 的 `session` 名称与工作目录（`path` 变量或 tty 对应进程 cwd），用于判断项目是否已有打开终端与高频活跃度 | 事件触发（切入/切出 iTerm2 时）+ 低频周期（30s） | macOS Automation 权限（iTerm2，可选开关） |
| **`ChromeCollector`** | 通过 AppleScript 读取 Chrome 当前窗口及近期活跃 Tab 的 `title` 与 `URL`；内置隐私域名过滤黑名单（银行、密码管理器、隐私页等默认忽略且不入库） | 切入/切出 Chrome 时去抖采集（≥10s 间隔） | macOS Automation 权限（Google Chrome，可选开关） |
| **`InboxCollector`** | `FSEvents` 监听 `~/Downloads` 与系统配置的截图保存路径（读取 `com.apple.screencapture location`，默认 `~/Desktop`），识别新增文件/截图并提取基础元信息与缩略图路径 | 事件驱动（去抖 1s） | 目录读写权限（Downloads / Desktop，可选开关） |
| **`ActiveAppCollector`** | 监听 `NSWorkspace.didActivateApplicationNotification`，统计各 App 的活跃时段与切换序列，辅助识别用户当前工作模式 | 纯事件驱动（零轮询开销） | 无需特殊权限 |

---

## 5. 本地存储与上下文数据模型（SQLite）

使用 **SQLite + GRDB.swift**（WAL 模式，支持并发读与低开销事务），数据库位于 `~/Library/Application Support/SmartDesktop/state.db`。

### 5.1 核心表结构概览

```sql
-- 1. 感知到的代码项目画像
CREATE TABLE projects (
    id              TEXT PRIMARY KEY,          -- 规范化路径哈希
    name            TEXT NOT NULL,
    root_path       TEXT NOT NULL UNIQUE,
    git_branch      TEXT,
    dirty_count     INTEGER DEFAULT 0,
    ahead_count     INTEGER DEFAULT 0,
    last_commit_msg TEXT,
    last_commit_at  INTEGER,
    last_active_at  INTEGER NOT NULL,
    heat_score      REAL DEFAULT 0,            -- 结合时效与交互频次的衰减热度
    preferred_ide   TEXT,                      -- 可选：覆盖全局默认编辑器
    linked_urls_json TEXT DEFAULT '[]'         -- 关联的 Chrome/文档/GitHub URL
);

-- 2. 滚动保留的轻量活动事件（默认仅保留 14 天，定时清理）
CREATE TABLE activity_events (
    id              INTEGER PRIMARY KEY AUTOINCREMENT,
    source          TEXT NOT NULL,             -- git / app / iterm2 / chrome / inbox / widget_click
    entity_key      TEXT,                      -- 关联项目 ID 或域名
    summary         TEXT NOT NULL,             -- 脱敏后的极简结构化摘要 JSON
    created_at      INTEGER NOT NULL
);
CREATE INDEX idx_activity_created ON activity_events(created_at);

-- 3. 桌面小组件实例与配方（权威状态源）
CREATE TABLE widgets (
    id              TEXT PRIMARY KEY,
    title           TEXT NOT NULL,
    render_mode     TEXT NOT NULL,             -- 'schema' | 'sandbox'
    source          TEXT NOT NULL,             -- 'auto' | 'user_prompt'
    status          TEXT NOT NULL,             -- 'active' | 'archived'
    locked          INTEGER NOT NULL DEFAULT 0,-- 1 = 位置/内容/形态绝对锁定
    size_hint       TEXT NOT NULL DEFAULT 'M', -- 'S' | 'M' | 'L' | 'XL' 语义尺寸预设档位
    grid_x          INTEGER NOT NULL,
    grid_y          INTEGER NOT NULL,
    grid_w          INTEGER NOT NULL,
    grid_h          INTEGER NOT NULL,
    priority_score  REAL NOT NULL DEFAULT 0.5,
    user_prompt     TEXT,                      -- 若由用户一句话生成，保留原始意图便于微调
    capabilities_json TEXT NOT NULL DEFAULT '{"subscriptions":[],"actions":[],"storage":false}', -- 统一能力声明（订阅/动作/存储单一真源）
    state_json      TEXT NOT NULL DEFAULT '{}',-- 组件私有持久化状态 JSON（如 quick_note / 沙箱 storage）
    spec_json       TEXT,                      -- Schema 模式配置 JSON（SchemaSpec）
    sandbox_bundle  TEXT,                      -- Sandbox 模式元数据与自包含 HTML/CSS/JS JSON（SandboxMetadata）
    plugin_id       TEXT,                      -- Migration v2：绑定的 Rust 插件标识（可选）
    version         INTEGER NOT NULL DEFAULT 1,
    created_at      INTEGER NOT NULL,
    updated_at      INTEGER NOT NULL,
    last_interacted_at INTEGER NOT NULL
);

-- 4. 工作流上下文摘要快照（供简报组件与规划器复用）
CREATE TABLE context_snapshots (
    id              INTEGER PRIMARY KEY AUTOINCREMENT,
    summary_text    TEXT NOT NULL,
    workstreams_json TEXT NOT NULL,            -- 聚类出的当前主要事项
    model_used      TEXT NOT NULL,
    created_at      INTEGER NOT NULL
);

-- 5. 本地优先脱敏偏好记忆（Migration v3，上限 16 条 LRU，详见 ADR-0008）
CREATE TABLE user_memories (
    key             TEXT PRIMARY KEY,          -- 语义化偏好键（1..40 字符）
    value           TEXT NOT NULL,             -- 经 PrivacyRedactor 脱敏后的偏好值（1..160 字符）
    updated_at      INTEGER NOT NULL           -- Unix 毫秒时间戳 (TimestampMs)
);
CREATE INDEX idx_user_memories_updated ON user_memories(updated_at);
```

---

## 6. 统一 LLM Gateway 与规划引擎

### 6.1 统一 Provider 抽象

```swift
enum LLMTaskKind: String, Sendable {
    case contextSummarize     // 活动聚类与简报摘要（高频、偏向隐私与低成本）
    case layoutPlan           // 决定未锁定区域应增删/排序组件或生成候选 Bento 桌面布局
    case widgetSchemaGen      // 生成/修改声明式 Schema 组件
    case widgetSandboxCodeGen // 生成/修改自定义 HTML/CSS/JS 沙箱微组件
    case rustPluginCodeGen    // 生成零依赖 Rust 采集源码、权限清单与配套 Liquid Glass 沙箱前端
    case visualReview         // 多模态 Vision 审校候选布局离屏真实截图、DOM 体检与壁纸搭配度
    case agentStep            // 对话式桌面 Agent 单步结构化 ReAct 规划与工具调用决策
    case wallpaperImageGen    // 美化终检不搭配或对话显式请求触发的 16:9 适配桌面壁纸生图
}

enum LLMRouteMode: String, Codable, Sendable {
    case hybrid     // 默认混合：零费订阅 CLI 与本地模型优先，按需回退云端 API
    case cliOnly = "cli_only"     // 仅本机订阅 CLI（agy / codex 互备）
    case localOnly = "local_only" // 仅本地离线模型（数据零出境）
    case cloudOnly = "cloud_only" // 仅 Google AI Studio 云端 API
}

protocol LLMProvider: Sendable {
    var id: String { get }
    func complete(_ request: LLMRequest) async throws -> LLMResponse
    func healthCheck() async -> ProviderHealth
}

protocol ImageGeneratingProvider: Sendable {
    var id: String { get }
    var displayName: String { get }
    func generateImage(_ request: LLMImageGenerationRequest) async throws -> LLMImageGenerationResponse
}
```

#### 四个统一 Provider、7 类流式思考解析与三通道生图实现（详见 [ADR-0002](./adr/ADR-0002-subscription-cli-and-local-llm-providers.md)、[ADR-0003](./adr/ADR-0003-visual-verified-ai-layout-and-bento-widgets.md)、[ADR-0005](./adr/ADR-0005-visual-verified-ai-wallpaper-generation.md) 与 [ADR-0012](./adr/ADR-0012-assistant-thinking-stream-and-multi-format-llm-trace.md)）：
1. **`AntigravityCLIProvider`（本机订阅 Antigravity CLI，零 API 费，支持流式思考与生图）**：
   - 经 `ProcessRunnerProtocol`（零 Shell 拼接）在独立空临时目录中优先直调 `agy --output-format stream-json --json-schema <schemaJSON> --disable-slash-commands --sandbox --print <prompt>` 逐行提取实时思考事件与 `structured_output`，旧版 CLI 不支持 `stream-json` 时自动回退 `--output-format json`；携带 `LLMImageAttachment` 时将 PNG 写入该独立临时目录并附加 `--add-dir <tempDir>` 供模型沙箱读图；
   - 实现 `ImageGeneratingProvider`：在 `--sandbox` 下调用内置 `image-generator` 子代理（Nano Banana 3）生成 16:9 适配壁纸并返回 `imagePath`；上游容量受限（如 503）返回空 `imagePath` 时统一映射为 `SmartDesktopError.llmUnavailable` 触发网关自动故障切换；
   - 强制开启 `--sandbox` 与 `--disable-slash-commands`，不触碰业务仓库、不污染会话历史，`defer` 清理临时目录与图片；`.app` 独立探测 `~/.local/bin` 与 `/opt/homebrew/bin`。
2. **`CodexCLIProvider`（本机订阅 Codex CLI，零 API 费，支持流式思考与生图）**：
   - 在独立空临时目录中直调 `codex exec -C <emptyTempDir> --ephemeral --skip-git-repo-check -s read-only --json --reasoning-summary auto --output-schema <file> -o <file> <prompt>` 逐行提取 JSONL 推理摘要增量并读取结构化内容，旧版不支持 `--reasoning-summary` 或流式选项时自动降级回退；携带多模态图像时附加原生 `-i <pngPath>` 参数，并在 `defer` 中清理临时目录、图片与输出文件；
   - 实现 `ImageGeneratingProvider`：启用 `--enable image_generation --json` 调度内置 `image_gen__imagegen`（GPT Image 2，复用 Codex 订阅无需 `OPENAI_API_KEY`），保持 `-s read-only` 零 Shell 执行，按首行 `thread.started.thread_id` 从 `$CODEX_HOME/generated_images/<thread_id>/` 读取生成图片（兼容 `outputFile` 与临时目录回退）；
   - 强制 `-s read-only`、`--ephemeral` 与 `--skip-git-repo-check`，只读隔离、不污染业务仓库与会话历史；`.app` 独立探测 `~/.local/bin` 与 `/opt/homebrew/bin`。
3. **`LocalLLMProvider`（本地/兼容模型，保持 `AIProviderChoice` 4 固定通道，支持 4 项 `LocalLLMProtocol`）**：
   - 支持四种标准 HTTP 协议切换（均支持流式与非流式推理提取）：
     - **`ollama`（Ollama 原生接口）**：`POST /api/chat`（NDJSON 流式与非流式），提取 `message.thinking` 并兼容剥离 `<think>` 标签；
     - **`openai_compatible`（OpenAI Chat Completions）**：`POST /v1/chat/completions`（SSE 与 JSON，兼容 LM Studio / MLX-LM / llama.cpp / vLLM 等），提取 `reasoning_content` / `reasoning` / `reasoning_details` / `thinking` 并剥离 `<think>` 标签；
     - **`openai_responses`（OpenAI Responses API）**：`POST /v1/responses`（SSE 与 JSON），提取 `response.reasoning_summary_text.delta` / `response.reasoning_text.delta` 及非流式 `output[type="reasoning"]`；
     - **`anthropic_compatible`（Anthropic Messages API）**：`POST /v1/messages`（SSE 与 JSON），提取 `thinking_delta` / `content[type="thinking"]` 与 `text_delta`；
   - 自动检测本地服务在线状态与可用模型列表；当本地运行纯文本模型不支持多模态输入时，视觉审校自动优雅降级至确定性美学评分与 DOM 体检；在 `local_only` 模式下壁纸生图直接优雅降级不可用，恪守离线数据零出境承诺。
4. **`GeminiAPIProvider`（Google AI Studio，可选云端 API，支持 SSE 流式思考与生图）**：
   - 流式 Endpoint：`https://generativelanguage.googleapis.com/v1beta/models/{model}:streamGenerateContent?alt=sse`（兼容非流式 `:generateContent`）；默认开启 `thinkingConfig.includeThoughts = true`（遇 HTTP `400` 不支持时自动剔除降级），严格分离 `part.thought == true`（思考流）与正文字段（防污染 JSON）；
   - API Key 从 macOS Keychain 动态读取，通过 `x-goog-api-key` 请求头传递（绝不落盘明文、绝不进入 WebView）；
   - 对规划、Schema 生成与视觉审校启用 Structured Outputs（`responseMimeType: "application/json"` + `responseSchema`），多模态图像通过 `inlineData`（base64 PNG）part 提交；
   - 支持配置双档文本模型（快速轻量模型 `gemini-2.5-flash` + 高质量生成模型 `gemini-2.5-pro`）及可选生图模型 `geminiImageModel`（默认 `gemini-2.5-flash-image`，经 `responseModalities: ["IMAGE", "TEXT"]` 与 `imageConfig.aspectRatio: "16:9"` 从 `inlineData` 解码壁纸字节）。

> **思考流隐私脱敏边界（[ADR-0012](./adr/ADR-0012-assistant-thinking-stream-and-multi-format-llm-trace.md)）**：全部 7 类接口/CLI 产出的原生推理内容与 `thoughtSummary` 在离开 `SmartDesktopLLM` 前，均须统一经过 `PrivacyRedactor` 脱敏，零未脱敏推理文本进入 Bridge 或 WebView。

### 6.2 任务路由与降级策略

| 任务类型 | `hybrid`（默认混合） | `cli_only` | `local_only` | `cloud_only` | 异常降级策略 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `contextSummarize` | Local（优先）→ 订阅 CLI（`agy` / `codex`）→ Gemini Flash | `agy` ⇄ `codex` | Local | Gemini Flash | 可用 Provider 均失败时，降级为本地确定性规则引擎简报（`RuleContextBriefBuilder`） |
| `layoutPlan` | 订阅 CLI（`agy` / `codex`）→ Local → Gemini Flash | `agy` ⇄ `codex` | Local | Gemini Flash | 超时/限流/不可用时降级为纯本地确定性 `LayoutSolver` 排版规则 |
| `widgetSchemaGen` | 订阅 CLI（`agy` / `codex`）→ Gemini Flash → Local | `agy` ⇄ `codex` | Local | Gemini Flash | 结构化解析失败自动重试 1 次（附带 Schema 校验错误提示）；主选不可用按模式链路顺延 |
| `widgetSandboxCodeGen` | 订阅 CLI（`agy` / `codex`）→ Gemini Pro / Flash → Local | `agy` ⇄ `codex` | Local | Gemini Pro / Flash | 静态安全审计不通过时将违规项反馈给模型自修正（最多 2 轮）；主选不可用按模式链路顺延 |
| `rustPluginCodeGen` | 订阅 CLI（`agy` / `codex`）→ Gemini Pro / Flash → Local | `agy` ⇄ `codex` | Local | Gemini Pro / Flash | 缺失 `rustc` 直接返回 `RUST_TOOLCHAIN_MISSING`；`RustCodeAuditor` 审计或 `rustc` 编译失败各支持最多 2 轮带反馈自修正，失败返回 `PLUGIN_AUDIT_FAILED` / `PLUGIN_COMPILE_FAILED` |
| `visualReview` | 订阅 CLI（`agy` / `codex`）→ Gemini Flash → Local | `agy` ⇄ `codex` | Local | Gemini Flash | 纯文本模型或视觉通道不可用时优雅降级至 Layer 1 确定性美学评分 + Layer 2 DOM 视觉体检，绝不阻断排版 |
| `agentStep` | 订阅 CLI（`agy` / `codex`）→ Gemini Flash → Local | `agy` ⇄ `codex` | Local | Gemini Flash | 无硬性步数上限与连续失败自动熔断，依托协作取消（`Task.isCancelled` / `CancellationError`）收敛；工具错误经 `PrivacyRedactor` 脱敏后以去重观察反馈模型自主决策重试、切换路径或诚实中止 |
| `wallpaperImageGen` | 订阅 CLI（`agy` ⇄ `codex`）→ Gemini Image | `agy` ⇄ `codex` | 不可用（零出境优雅降级） | Gemini Image | 上游 503/空路径自动故障切换下一生图通道；全失败或 `local_only` 优雅降级跳过换壁纸，绝不阻断布局落盘 |

> **单一信任边界、分档推理与差异化温度（详见 [ADR-0008](./adr/ADR-0008-creative-agent-intelligence-and-memory.md)）**：`LLMGateway` 自动跳过未安装、未配置凭据或 `healthCheck()` 异常的 Provider，并按任务类型动态调度推理力度（解锁 `medium` 档位）与差异化温度——高创意代码合成（`widgetSandboxCodeGen` / `rustPluginCodeGen`）采用 `medium` 推理与 `0.55` 温度、沙箱软体积上调至 `16 KB`；多步规划与跨源洞察（`agentStep` / `contextSummarize`）采用 `0.35` 温度（其中 `ContextBriefService` 升级为跨 Git/端口/Chrome/收件箱关联的「断点洞察 + 下一步焦点」简报）；结构化几何与视觉审校（`layoutPlan` / `widgetSchemaGen` / `visualReview`）保持 `0.20` 低温度稳定输出。全部外部文本响应仅在 `SmartDesktopLLM` 入口做一次性 JSON Schema 解码校验与沙箱静态安全审计，全部生图字节仅经 `WallpaperImageValidator` 做一次性 PNG/JPEG/WebP 魔数与 `1KB...32MB` 体积校验，合法后以强类型模型向下游流转。

### 6.3 自动规划触发节律（低打扰、省 Token）
`AutoPlanner` 绝不高频轮询调用大模型，仅在以下明确节点评估是否需要调整桌面：
1. **即时触发**：用户在 Smart Prompt Bar 或对话式助手提交自然语言指令；
2. **唤醒/开机触发**：系统启动或休眠超过 2 小时唤醒后，生成最新上下文简报并微调未锁定自动组件；
3. **上下文显著变化触发**：本地规则计算发现活跃 Top 项目切换且稳定持续 ≥ 5 分钟，同时距离上次自动规划已超过冷却窗口（默认 30 分钟）。

### 6.4 创造型对话式桌面 Agent 与 17 工具调用架构（`DesktopAgentService`）
完整决策与端到端数据流见 [ADR-0004](./adr/ADR-0004-conversational-desktop-agent-and-tool-calling.md)、[ADR-0005](./adr/ADR-0005-visual-verified-ai-wallpaper-generation.md)、[ADR-0007](./adr/ADR-0007-rust-plugin-extension-system-and-ai-compiler.md)、[ADR-0008](./adr/ADR-0008-creative-agent-intelligence-and-memory.md)、[ADR-0011](./adr/ADR-0011-widget-appearance-system-and-blurred-backdrop-architecture.md) 与 [ADR-0012](./adr/ADR-0012-assistant-thinking-stream-and-multi-format-llm-trace.md)。在保留既有 `widget.submitPrompt` 快捷路径的前提下，对话式桌面管理与创意工作流由 `SmartDesktopLLM/DesktopAgentService` 统一编排：

1. **创造型桌面产品设计师定位与统一四通道 Structured JSON Step ReAct 引擎**：
   - 通过 `LLMTaskKind.agentStep` 复用四通道（`agy` / `codex` / Ollama & OpenAI 本地 / Gemini API）的结构化 JSON 输出与多模态附件能力，零厂商 Function Calling 协议分叉；
   - **主动创造 + 一键跟进提案**：面对开放或场景化需求直接创造 **1–2 个**高价值互补小组件并自动排布（配合 10 轮撤销栈安心试错）；面对咨询/探索问答返回可选 `suggestions`（`0..3` 枚 `AssistantSuggestedAction { label(1..40), prompt(1..300) }`），供前端气泡内一键点击发起创造；同时前端 HUD 基于权威 `StateSnapshot` 零延迟纯函数推导 4 枚动态创意建议（零额外 RPC）；
   - **全局 5 维上下文视野补全**：除活跃/归档组件与内置核心信号外，统一向 Agent 与生成器补全脱敏 `chrome.recent`、`plugins`、`rustToolchain`、`theme` 与 `userMemories`（最多 16 条本地脱敏长期偏好）；
   - **协作取消驱动的无硬上限编排**：不设人工步数硬上限、默认墙钟截断或连续同类失败熔断器，ReAct 循环完全依据模型自主决策收敛，全程响应 Swift Concurrency 协作取消（`Task.isCancelled` / `CancellationError`）；工具错误经 `PrivacyRedactor` 脱敏去重后直传模型由其自主判断调整重试或诚实中止；线上传输轨迹摘要严格有界（`AssistantProgressPayload.stepIndex` 钳制于 `0...20`，`AssistantSendMessageResult.steps` 截断为 `≤ 20` 步 `AssistantExecutionStep`）；支持单步批量 `toolCalls` + `finishAfterTools` 快路径以压缩常规指令延迟；视觉截图严格按需触发、即用即释。
2. **17 个正交原子工具与两级分工**（唯一真源定义于 `shared/protocol/events.schema.json#/$defs/AssistantToolName`，严禁任何 Shell 工具）：
   - **感知与视觉取图（4）**：`list_widgets`、`get_widget_detail`（返回沙箱源码，若组件绑定 `pluginId` 同时返回对应 Rust 插件清单摘要与 `src/main.rs` 源码）、`capture_widget_snapshot`（单组件裁剪样式图 + DOM/沙箱运行期体检）、`capture_desktop_snapshot`（合成真实壁纸底图的整桌样式图 + 5 维美学分 + 全桌 DOM 体检）；
   - **生命周期管理（4）**：`archive_widgets`（安全移除首选）、`restore_widgets`、`delete_widgets`（显式永久删除）、`set_widget_lock`；
   - **空间排布（2）**：`move_resize_widgets`、`arrange_desktop_layout`；
   - **设计与美化（4，两级分工委派 + 三轮实图 85+/80 门禁闭环）**：`design_widget`、`beautify_or_edit_widget` 内部委派专职生成器（沙箱交互/活数据优先、完整注入 6 信号/6 动作/`SmartDesktop.storage` 精确契约、修复 `GeneratedWidgetDraft` 丢失 `pluginSubscriptions` 缺陷、含 `SandboxCodeAuditor` 静态审计、局部轻推仿真落位、`sd:sandbox:health` 运行期体检以及三轮带实图 PNG 回喂的 **85+ 早停 / ≥ 80 且零 P0 强制准入红线**，未达标一律拒绝落盘）；`design_rust_plugin_widget` 委派 `RustPluginGenerationService` 完成新 Rust 采集代码编写、静态安全审计、本机编译与配套 Liquid Glass 沙箱组装；`edit_rust_plugin_widget` 委派 `RustPluginGenerationService.editExisting` 基于既有插件 `src/main.rs`、清单、数据/命令契约及绑定小组件前端原地增量修改与重编（锁定原有 `pluginId`，支持可选 `targetGrid` 锁定二次确认守卫与 `TurnCheckpoint` 延迟检查点，重编后默认仍受人工批准门禁保护）；
   - **组件外观与氛围底图（1，轻量秒级换肤，详见 ADR-0011）**：`style_widget` 负责调整组件外观预设（7 套预设）、模糊半径/暗角与复用三通道 `LLMGateway.generateImage` 按网格比例生氛围底图，自带 `TurnCheckpoint` 原子撤销；
   - **壁纸生成与替换（1，按需/终检搭配）**：`generate_and_apply_wallpaper` 经 `LLMGateway.generateImage`（三通道自动故障切换）与 `WallpaperManaging` 生成并替换 16:9 适配壁纸，即时刷新 `AppearanceMonitor` 推送 `theme.updated`；
   - **本地偏好记忆维护（1，L4 本地优先）**：`save_user_preference` 经 `PrivacyRedactor` 脱敏后写入 SQLite v3 `user_memories` 表（上限 16 条 LRU，key ≤ 40 / value ≤ 160），供跨会话个性化决策并可在原生 SwiftUI 设置页「AI 记忆与偏好」随时查看、单删或清空。
3. **代码边界锁定二次确认守卫（`LockedWidgetGuard`）与 10 轮撤销栈**：
   - 凡涉及 `locked == true` 组件的 `archive_widgets` / `delete_widgets` / `move_resize_widgets` / `arrange_desktop_layout`，首轮强制跳过锁定项（未锁定项可先执行），记入会话 `awaitingLockedConfirmation` 并返回 `pendingConfirmation`；
   - 仅在次轮用户显式确认（`confirmLockedIds` 或自然语言确认）且目标 ID 属于上一轮记录的待确认集合时才放行，且**严禁同轮内 `set_widget_lock(false)` + 移除/移动绕过**；
   - 每轮首次写变更前自动记录 `DesktopCheckpoint`（含组件快照与替换前 `previousWallpaperPath`）压入会话内存撤销栈（上限 **10 轮**），通过 `assistant.undoTurn` 一键连同组件与桌面壁纸原子回滚，`assistant.resetSession` 重置会话。
4. **实时脱敏思考流、子步骤进度日志与步进轨迹持久化（[ADR-0012](./adr/ADR-0012-assistant-thinking-stream-and-multi-format-llm-trace.md)）**：
   - 执行期间，所有底层流式推理与 `thoughtSummary` 在离开 `SmartDesktopLLM` 前统一经 `PrivacyRedactor` 脱敏并经节流合批，通过 `assistant.progress`（`phase: "thinking_delta"` 携带可选 `thinking`）实时推送至对话面板；长耗时工具（沙箱生成、离屏审校评分、精修轮次、Rust 编译等）同步经 `assistant.progress(phase: "tool_running", message)` 上报子步骤进度日志；
   - 每步结束汇总 `stepIndex`、`title`、脱敏完整 `thinking`、`status`、`durationMs`、`toolCalls` 与 `logs`（≤ 20 条）构造 `AssistantExecutionStep`，随 `AssistantSendMessageResult.steps`（≤ 20 步）持久化返回，供前端完成态可折叠回看且与 `assistant.undoTurn` 状态保持一致。

---

## 7. 锚点感知自动排版引擎与双层可视化验证管线

默认与后台桌面排版采用**确定性原生算法 + 4-4-4 黄金 Bento 基准**，而用户通过 Smart Prompt Bar 发起的自然语言排版指令由 **AI 桌面布局设计管线（`AILayoutDesignService`）** 经「生成 → 真实离屏截图与 DOM 体检 → 多模态 Vision 审校 → 缺陷反馈自精修」闭环择优落地（完整权衡见 [ADR-0003](./adr/ADR-0003-visual-verified-ai-layout-and-bento-widgets.md)）。

### 7.1 网格坐标系与 4-4-4 黄金 Bento 基准
- 根据显示器可用区域（`screen.visibleFrame`，自动扣除顶部 Menu Bar 与 Dock 区域）及安全边距（默认 `24pt`），划分为自适应网格（例如典型 14"/16" 屏幕为 **12 列 × 8 行**，默认 `maxCoverageRatio = 0.38`，即预算上限 36 格）。
- **4-4-4 黄金 Bento 对齐布局**（权威夹具与默认种子基准，共 36 格 = 37.5% ≤ 38%，零重叠、零锯齿）：左 4 列轨（`w-project-pods` `0,0,4,3` + `w-context-brief` `0,3,4,2`）、中央 4 列纯壁纸留白带（列 `4..7`）、右 4 列轨（`w-dev-ports` `8,0,4,2` + `w-inbox-dock` `8,2,2,2` + `w-quick-note` `10,2,2,2`）。
- 标准语义尺寸预设档位（`SizeHint`）：
  - `S`：`2×2`（收件浮岛/快捷状态/小便签）
  - `M`：`4×2`（本地服务雷达/上下文简报/单项目卡）
  - `L`：`4×3`（活跃项目舱/多列综合看板）
  - `XL`：`6×4`（大型多栏仪表盘/跨栏工作台/沉浸式综合面板）
- **无上限大型组件支持**：`SizeHint` 仅为快速语义预设档位，实际网格 `GridRect` **不设最大尺寸上限**；无论手动拖拽缩放还是 AI 生成/重塑，均可自由使用直至满画布（`grid.columns × grid.rows`，例如 12×8）的任意合法网格尺寸。其中，**用户显式创建或缩放的大型组件不受后台自动规划 38%（`maxCoverageRatio`）覆盖率预算截断**，仅受画布边界与防重叠约束；后台 `AutoPlanner` 自动规划的新增投放仍严格遵守 `maxCoverageRatio` 留白纪律与 4-4-4 默认基准。

### 7.2 确定性求解流程（硬保障锁定契约）

```text
Step 1 [锁定锚点钉死]
  初始化网格占用矩阵 Occupied[cols][rows] = false
  遍历所有 locked == true 且 status == 'active' 的组件：
    将其占用的格子全部标为 true（不可移动、不可覆盖、不可挤压）

Step 2 [密度与留白预算]
  总允许自动覆盖格子数 Budget = floor(cols * rows * maxCoverageRatio)  // 默认 maxCoverageRatio = 0.38
  已锁定占用格子数 LockedArea = count(Occupied == true)
  剩余可自动分配面积 RemainingBudget = max(0, Budget - LockedArea)

Step 3 [视觉呼吸感与 Bento 对齐评分]
  结合 Preference[x][y] 偏好矩阵与 Layer 1 LayoutAestheticEvaluator：
    · 左右 4 列轨道对齐、无锯齿衔接与紧邻无碎缝加权
    · 屏幕中央 4 列壁纸焦点区低权重保护（非必要不侵入）

Step 4 [防抖动保位 + 空位填充]
  待放置队列 Candidates 按优先级排序：
    1) 用户刚刚通过 Prompt 新建的组件（最高优先级）
    2) 当前已在桌面的未锁定组件（自带 +0.15 稳定性加权，避免频繁跳动）
    3) 本次规划新提议的自动组件
  逐一尝试放入：
    · 若原位置仍合法且不超预算，优先保留原位（Anti-Jitter）
    · 否则扫描 Occupied，寻找不冲突且综合偏好与轨道对齐分最高的合法矩形区域
    · 若超出 RemainingBudget 或无合法空位，且该组件为未锁定，则平滑转入 status = 'archived'（历史抽屉）
```

> **锁定契约与用户显式全桌重排边界**：后台 `AutoPlanner` 与默认 AI 排布 100% 锁定 `locked == true` 锚点绝不移动；仅当用户显式指令重排「整个桌面/全部组件」或全部活跃组件均已锁定时，允许重排全部活跃组件坐标并**完整保留原有 `locked` 标记与全部内容状态不变**。

### 7.3 双层可视化验证闭环（Layer 1 + Layer 2）

1. **统一入口路由（零协议膨胀）**：用户在 Smart Prompt Bar 发起请求仍走现有 `widget.submitPrompt`；当 `targetWidgetId == nil` 且原生入口判定为布局重排意图时，由 `WidgetGenerationService` 路由至 `AILayoutDesignService`，通过现有 `planner.status`（`targetWidgetId: "layout-plan"`）实时广播各阶段进度与得分，最终经 `WidgetSubmitPromptResult` 返回 `widgetId: "layout-plan"` 与权威 `StateSnapshot`。
2. **Layer 1 — 纯领域确定性美学评分（`SmartDesktopCore/Layout/LayoutAestheticEvaluator`）**：零 `AppKit`/`WebKit` 依赖，毫秒级评估 5 维 100 分（边缘轨道对齐 25 / 中央呼吸留白 20 / 视觉重心均衡 20 / Bento 紧凑节奏 20 / 比例与覆盖率 15），既服务于 AI 候选布局打分，也直接融入 `LayoutSolver` 提升离线自动排布品质。
3. **Layer 2 — 原生离屏真实渲染、多模态 Vision 闭环与终检壁纸自动替换（`OffscreenVisualVerifier` + `VisualCritiqueService` + `DesktopWallpaperManager`，详见 [ADR-0005](./adr/ADR-0005-visual-verified-ai-wallpaper-generation.md)）**：
   - 在 `SmartDesktopCore` 定义轻量外部 I/O 协议 `VisualVerifying` 与 `WallpaperManaging`，由 `SmartDesktopApp` 的 `OffscreenVisualVerifier` 与 `DesktopWallpaperManager` 实现并注入（测试可直注 Mock）；
   - 复用隐藏离屏 `WKWebView` 与 `SmartDesktopSchemeHandler` 加载真实 `smartdesktop://app/index.html` 与当前 `ThemeState`，将当前真实 macOS 桌面壁纸缩略合成为离屏背景（无头或不可用时自动回退渐变底图），注入候选 `StateSnapshot`，执行 JS DOM 视觉体检（溢出裁切、空白渲染、坐标碰撞）并调用 `WKWebView.takeSnapshot` 截取真实 PNG；
   - 经四通道 `LLMGateway`（`.visualReview` + `LLMImageAttachment`）进行多模态 Vision 审校并产出壁纸搭配评估 `WallpaperHarmonyAssessment`（`score` / `mismatch` / `reason` / `recommendedPrompt`；本地纯文本模型或无头环境自动优雅降级至 Layer 1 + DOM 体检）；
   - 最多执行 **2 轮**「生成 → 离屏截图与 DOM 体检 → Vision 审校 → 缺陷反馈自精修」闭环（首轮达标即提前收敛），严格择优提交最高分有效版本，并将脱敏审校记录写入 `DiagnosticsRecorder`（设置页 **「诊断」Tab** 可实时查看）；
   - **终检自动壁纸生图替换**：最优布局原子落盘后，若终检判定 `wallpaperHarmony.mismatch == true` 且用户偏好开启 `autoReplaceWallpaperOnBeautify`，则通过 `planner.status` 广播生图进度并调用 `LLMGateway.generateImage` 生成 16:9 Liquid Glass 适配壁纸，经 `WallpaperImageValidator` 校验后由 `DesktopWallpaperManager` 以唯一文件名写入 `~/Library/Application Support/SmartDesktop/Wallpapers/`（保留最近 12 张自动清理、绕过 macOS URL 缓存）、调用 `NSWorkspace.shared.setDesktopImageURL` 替换桌面壁纸并即时触发 `AppearanceMonitor.refreshAndEmitIfNeeded()` 推送 `theme.updated`；生图或替换异常时优雅降级，绝不阻断布局提交，且原生设置页「外观与状态」支持随时关闭开关或一键「恢复上一张壁纸」。
4. **单组件严格质量审核门禁与三轮实图精修闭环（85+ 早停 / ≥ 80 强制准入，详见 [ADR-0008](./adr/ADR-0008-creative-agent-intelligence-and-memory.md)）**：
   - **局部轻推仿真防假重叠**：单组件离屏自检快照构造（`buildSelfCheckCandidateSnapshot` 及单组件验证入口）必须先经 `LayoutSolver.resolvePlacementWithLocalReflow` 模拟真实局部轻推落位，杜绝假 `dom_overlap` 导致 50–65 分硬封顶；
   - **48px 真实壁纸特写、单组件专属标尺与大型组件免扣分**：`VisualCritiqueService.critique(..., focusWidgetId:)` 透传 `targetWidgetId: focusWidgetId` 截取带 **48px** 真实壁纸周边环境的单组件特写 PNG，并启用独立单组件五维 100 分评审标尺（渲染完整性与零溢出 25 / Liquid Glass 质感与对比度 25 / 视觉层次与排版 20 / 实用性与交互完成度 20 / 尺寸适配 10）与视觉主导融合权重（**几何 `0.20` + 视觉 `0.80`**），与整桌轨道平衡标尺彻底解耦；在单组件聚焦评估中，对**超出单侧 4 列轨道的刻意大型组件**（如 `XL` 及更宽的自定义/满画布尺寸）免除中央呼吸区侵入与宽屏长宽比例扣分，避免 4-4-4 侧栏规则误伤大型组件评分；
   - **三轮带实图 PNG 多模态精修与自动升档**：单组件闭环最多 **3 轮**（初稿 + 至多 2 轮精修），每轮精修将上一轮特写 PNG（内存态 `capturedPNGData`）+ 精确缺陷列表 + 网格尺寸一并回喂生成器实现「看图改稿」；若 `overflow_clipping` 在第 2 轮后仍持续且未指定固定 `preferredGrid`，第 3 轮自动尝试小幅晋升尺寸档位（`S→M`、`M→L`、`L→XL`）消除内容裁切；
   - **双阈值严格门禁与无硬超时协作取消执行**：`widgetQualityPassThreshold = 85`（`≥ 85` 且零 P0 立即达标早停），`widgetQualityMinAcceptScore = 80`（3 轮后仍 `< 80` 或残留任意 P0 缺陷一律**拒绝落盘**，返回诚实失败与缺陷详情，严禁半成品上桌）；Native AI 网关与精修管线默认采用无硬性超时的协作取消执行（`LLMConstants.noTimeoutSeconds`，全程传播 `Task.isCancelled` / `CancellationError`，仅在调用方显式传入外部 `deadlineMs` 时启用截止时间收敛），Web Bridge 同步配置 `PROMPT_RPC_IDLE_TIMEOUT_MS: null`（AI 对话与生成长任务不设空闲超时截断，短 RPC 与健康检查保留独立超时），全程零 `shared/` 协议膨胀。

---

## 8. 双模式组件运行时与沙箱安全规范

### 8.1 Schema 声明式组件规范（Mode A）
高复用组件与简单定制组件优先走 Schema 模式，直接由 Web 画布内置的 React 原生质感组件库渲染：

```json
{
  "schemaVersion": 1,
  "template": "project_pods",
  "config": {
    "maxItems": 4,
    "showGitDiff": true,
    "showPorts": true,
    "showITermBadge": true,
    "actions": ["open_project_editor", "open_in_iterm2", "open_in_chrome"]
  }
}
```
组件级元信息（`title`、`sizeHint`、`locked`、`source`、`status`、`grid`）与唯一能力声明 `capabilities`（含 `subscriptions`、`actions`、`storage`）统一定义在外层 `WidgetInstance` 上（权威契约见 `shared/widget-schema/widget-spec.schema.json` 与 `capabilities.schema.json`）。除内置复合模板（`project_pods`、`dev_ports`、`context_brief`、`inbox_dock`、`quick_note`）外，还支持通用声明式积木树（`stack`、`header`、`metric`、`list`、`badge`、`progress`、`button_row`、`markdown`），满足绝大多数轻量自定义需求。

### 8.2 沙箱化生成式微组件规范（Mode B）
当用户提出创意型、特殊可视化或交互型小需求时，AI 生成自包含的 HTML/CSS/JS 微组件，由宿主画布以隔离 `iframe` 挂载：

1. **浏览器级硬隔离**：
   - `iframe` 属性严格限定为 `sandbox="allow-scripts"`（**明确不授予** `allow-same-origin`、`allow-top-navigation`、`allow-popups`、`allow-modals`）；
   - 通过 `<meta http-equiv="Content-Security-Policy">`（`STRICT_CSP`）锁死权限：
     ```html
     default-src 'none';
     script-src 'unsafe-inline';
     style-src 'unsafe-inline';
     img-src data: blob:;
     font-src data:;
     connect-src 'none';
     form-action 'none';
     base-uri 'none';
     ```
     确保组件无法发起任意外部网络请求、无法通过表单外泄或劫持基准 URI（`form-action 'none'; base-uri 'none';`，`SEC-H1`）、无法窃取宿主状态、无法访问 Cookie/LocalStorage。
2. **统一视觉注入（Apple Liquid Glass Design Token Injection）**：
   - 宿主在组装 `srcdoc` 时，自动在 `<head>` 注入完整的 **Apple Liquid Glass** CSS 变量体系（随原生 `theme.updated` 实时同步系统暗/亮色、强调色、壁纸明暗自适应及 `reducedTransparency` 降级态）：
     - 材质与光影：`--sd-glass-bg`、`--sd-glass-bg-subtle`、`--sd-glass-bg-elevated`、`--sd-glass-blur`、`--sd-glass-saturate`、`--sd-glass-specular-border`、`--sd-glass-inner-glow`、`--sd-glass-shadow`
     - 色彩与语义：`--sd-text-primary`、`--sd-text-secondary`、`--sd-accent`（同步 macOS 系统强调色）、`--sd-success`、`--sd-warning`、`--sd-danger`
     - 几何与字体：`--sd-radius-outer`、`--sd-radius-inner`、`--sd-radius-pill`、`--sd-font-sans`（SF Pro）、`--sd-font-mono`（SF Mono）
   - 同时注入基础排版 reset（含默认元素外边距清零 `h1..h4, p, ul, ol { margin: 0 }` 与 `.sd-widget-root` / `.sd-scroll` 满高弹性容器类，消除默认浏览器边距引发的假 `overflow_clipping`）、`.sd-glass-card` / `.sd-glass-pill` / `.sd-glass-inset` 玻璃工具类、Bento 展示类以及 **Apple Liquid Glass 交互原语类**（按钮、分段切换、输入框、可点击行等，严格 `backdrop-filter: none` 恪守单层模糊红线并自适应亮/暗与无障碍降级），确保 AI 生成的任意交互微组件与原生组件视觉高度一致。
3. **受控微组件 SDK（`window.SmartDesktop`）与零降权运行期健康上报**：
   - 宿主注入一段极轻的桥接脚手架，基于 `channelToken` 签名的 `postMessage` 与外层画布通信；
   - 外层画布与原生侧双重校验该组件的 `capabilities` 白名单：
     - **只读数据订阅**：`SmartDesktop.subscribe("projects.recent", cb)`（仅能订阅声明过的内置 6 主题 `capabilities.subscriptions` 或 Rust 插件动态主题 `capabilities.pluginSubscriptions`，格式 `plugin.<pluginId>.<metric>`）；
     - **组件私有状态持久化**：`SmartDesktop.storage.get() / set(data)`（仅限该组件自身 ID 的小容量 JSON，例如便签文字、勾选状态，存回 SQLite）；
     - **白名单动作触发**：`SmartDesktop.action(type, payload)`。
   - **运行期自检与三轮严格准入闭环（详见 [ADR-0008](./adr/ADR-0008-creative-agent-intelligence-and-memory.md)）**：在保持 `sandbox="allow-scripts"` 零降权前提下，沙箱脚手架监听 JS 运行期错误（`window.onerror` / `unhandledrejection`）与首屏空白/溢出，经 `channelToken` 认证上报 `sd:sandbox:health` 消息给 `SandboxWidgetHost`；经 `OffscreenVisualVerifier` 采集映射为 `DOMVisualIssueKind.sandboxRuntimeError`（P0 硬缺陷），接入单组件三轮实图精修与 **85+ 早停 / ≥ 80 且零 P0 强制准入红线**（不达标一律拒绝落盘）。

### 8.3 安全动作执行器白名单（`SafeActionExecutor`）
原生侧仅允许执行预定义的强类型安全动作，所有路径参数均做规范化与越界校验：

| Action Type | 行为说明 | 安全边界 |
| :--- | :--- | :--- |
| `open_project_editor` | 使用默认/指定 IDE 打开项目目录 | 仅限已授权工作区下的合法目录；编辑器标识经 `ActionPathGuard.validateEditorId` 强制校验预设白名单键名、白名单 Bundle ID 或用户偏好默认编辑器（`SEC-H2`） |
| `open_in_iterm2` | 当用户已启用 iTerm2 自动化联动且目标应用运行中时，经静态 AppleScript + `osascript` `argv` 参数优先聚焦已匹配目录的 Tab/会话；未命中或未启用时无缝回退 `NSWorkspace` 打开目录 | 静态脚本与运行时目录经 `osascript` `argv` 传参实现零注入，禁止拼接用户/AI 提供的任意额外命令 |
| `open_in_chrome` | 当用户已启用 Chrome 自动化联动且目标应用运行中时，经静态 AppleScript + `osascript` `argv` 参数优先聚焦已打开同 URL（或同 localhost 端口）的 Tab；未命中或未启用时无缝回退 `NSWorkspace` 打开 | 仅允许 `http://` 与 `https://` 协议（禁止 `file://` / `javascript:`）；URL 经 `osascript` `argv` 传参实现零注入 |
| `reveal_in_finder` | 普通目录显式交由 Finder 打开进入，常规文件与 `.app`/Package Bundle 调用 `NSWorkspace.shared.activateFileViewerSelecting(...)` 在 Finder 中高亮定位 | 仅限授权目录内存在条目；通过 `.isPackageKey` 识别 `.app`/Package Bundle，严禁将其当作普通目录触发应用包启动执行（`SEC-H2`） |
| `quick_look_file` | 采用 macOS 原生 `QLPreviewPanel` 即时预览下载/截图文件 | 仅限授权目录内存在的文件，纯只读预览，无修改或执行权限 |
| `copy_text` | 将内容（如 URL、文件路径、命令文本）写入系统剪贴板 | 纯写入剪贴板，不自动执行 |

> **红线**：V1 严禁暴露任意 `run_shell` 动作给 AI 生成的小组件。即便用户要做一个“常用命令快捷卡”，默认点击行为也是「复制到剪贴板」或「粘贴到 iTerm2 输入框但不自动回车（或经用户显式勾选确认）」，彻底杜绝 Prompt 注入风险。

### 8.4 通用 Rust 插件扩展体系与 AI 自动编写编译管线
完整架构权衡与端到端 7 步数据流见 [ADR-0007](./adr/ADR-0007-rust-plugin-extension-system-and-ai-compiler.md)。当需求超出 6 个内置本地采集器覆盖范围时，SmartDesktop 提供轻量、安全隔离的原生 Rust 插件体系：
- **目录与双构建形态**：插件统一存于 `~/Library/Application Support/SmartDesktop/Plugins/<pluginId>/`（含 `manifest.json`、源码、`source.sha256` 与 `bin/<pluginId>`），兼容零依赖单文件 `rustc_single`（`rustc --edition 2021 -O`，AI 默认首选，离线秒编）与本地完整 `cargo` 项目（`cargo build --release`）。
- **NDJSON over stdio 与单一信任边界**：插件作为独立子进程或 WASI 沙箱运行并向 `stdout` 推送 `{"topic":"plugin.<pluginId>.<metric>","data":{...},"ts":<UnixMs>}`；`RustPluginHost` 一次性执行源码 + 编译产物双哈希防篡改校验（`<sourceSHA256>:<artifactSHA256>` 持久化于 SQLite `plugins.approved_sha256`，任一失配自动降级为 `pending_approval`，`SEC-M1`）、64KB 负载上限、JSON/主题前缀与 `manifest.topics` 白名单校验、令牌桶限流、3 次崩溃熔断以及休眠暂停与退出全量回收，再接入 `SignalBus → plugin.signalUpdated → 沙箱 SDK`。
- **AI 共享生成闭环、复合能力解放与授权门禁**：Smart Prompt Bar 与对话 Agent（`design_rust_plugin_widget` / `edit_rust_plugin_widget`）共用 `RustPluginGenerationService`：无侵入探测本机 `rustc`/`cargo` → LLM（`medium` 推理 / `0.55` 温度）生成或增量编辑 Rust 源码、权限声明与 Liquid Glass 沙箱前端（允许按需组合声明安全内置订阅 `SignalTopic`、白名单安全动作 `ActionType` 与组件私有 `storage`，详见 [ADR-0008](./adr/ADR-0008-creative-agent-intelligence-and-memory.md)）→ `RustCodeAuditor` + `SandboxCodeAuditor` 双静态安全审计（最多 2 轮自修正）→ `RustPluginCompiler` 编译（最多 2 轮带 `stderr` 自修正）。默认落盘为 `pending_approval`（不自动运行），在桌面组件内展示摘要、权限胶囊、可折叠源码预览与「批准并运行 / 移除」操作；原生设置页提供「自动批准并运行 AI 编译的 Rust 插件」开发者开关（默认关闭）。

---

## 9. 推荐仓库目录结构与构建流

> **完整企业级目录规划、模块依赖红线、Agent 快速定位索引、代码注释与常数规范及五层测试体系**，详见单一事实源文档：[03-code-structure-and-standards.md](./03-code-structure-and-standards.md)。

**顶层模块划分摘要**：
- `docs/`：产品方案、技术架构、代码规范、ADR 决策与排障手册
- `shared/`：Native 与 Web 共享的 Bridge 协议与 Widget JSON Schema 契约（零运行时依赖）
- `macos/`：SwiftPM 模块化原生工程（拆分为 `SmartDesktopCore`、`SmartDesktopLLM`、`SmartDesktopCollectors`、`SmartDesktopActions` 与薄 UI 外壳 `SmartDesktopApp`）
- `canvas/`：React + TS + Tailwind + Vite Web 画布与双模式组件运行时
- `tests/`：跨端契约测试、业务 E2E、可视化验收基线与手动触发的独立压力测试套件
- `scripts/`：联调、规范巡检、快速测试、E2E/视觉验收、手动压测与发布打包脚本

**开发与打包流**：
- **开发态**：通过 `./scripts/dev.sh` 启动 `canvas/` Vite Dev Server（支持 HMR），macOS Debug 构建通过环境变量直连 `localhost` 调试画布，同时原生侧调试采集器与窗口层；
- **发布态**：通过 `./scripts/build-release.sh` 编译 `canvas/` 静态产物并嵌入 `SmartDesktop.app/Contents/Resources/canvas/`，由 `WKURLSchemeHandler` 直接以 `smartdesktop://app/index.html` 加载运行。

---

## 10. 分阶段工程里程碑（MVP 实施顺序）

| 阶段 | 核心交付物 | 可验证验收标准 |
| :--- | :--- | :--- |
| **M0：原生桌面壳与通信骨架** | macOS 透明桌面层窗口、空白区精准点击穿透、全局热键 HUD 切换、菜单栏图标、Native↔Web 双向 Bridge | 在桌面上放一张测试卡片：点卡片有响应，点桌面空白处可正常操作 Finder；全屏应用下按热键秒呼出 HUD，按 Esc 秒退回底层 |
| **M1：本地采集器与核心 Schema 组件** | SQLite 存储、`ProjectGitCollector`、`DevPortCollector`、`InboxCollector`、`SafeActionExecutor`（iTerm2 / Chrome / 编辑器）及 4 个内置 Schema 组件 | 真实展示本机活跃 Git 项目与运行端口；点击一键跳转到 iTerm2 对应 Tab 或 Chrome 对应端口；支持拖拽、锁定、解锁、收纳与恢复 |
| **M2：双模型网关 + 一句话造小组件** | Keychain 安全存 Key、`GeminiProvider` + `LocalLLMProvider`、Smart Prompt Bar、沙箱微组件宿主、Anchor-Aware 排版求解器 | 输入一句小需求（如监控端口/便签/自定义卡片），几秒内绕开已锁定组件自动落位桌面；锁定后多次重排/新增绝不被移动、修改或删除 |
| **M3：全自动上下文调度与打磨** | 活动聚类引擎、上下文简报自动生成、热度衰减与自动归档抽屉、防抖动策略、Chrome 标签关联（可选开关）、暗/亮色毛玻璃视觉精调 | 连续日常使用一天，桌面随工作流静默流动更新、低资源占用、不干扰全屏开发、锁定组件稳如磐石 |

---

## 11. V0.4+ 架构演进落地总览（已全量落地：ADR-0009 / ADR-0010 Phase 1 & Phase 2 / ADR-0011）

> **落地状态声明**：本节登记的 [ADR-0009](./adr/ADR-0009-rust-plugin-sdk-bidirectional-rpc-and-contract-first-ai.md)、[ADR-0010](./adr/ADR-0010-embedded-rust-toolchain-and-dual-track-distribution.md)（**Phase 1 便携原生双轨 + Phase 2 `wasm32-wasip1` & 纯 Swift `WasmKit 0.5.1` 双模安全沙箱引擎**）与 [ADR-0011](./adr/ADR-0011-widget-appearance-system-and-blurred-backdrop-architecture.md) 已按 [04-development-plan.md](./04-development-plan.md) 的 Stage 1–4 里程碑 **100% 全量落地并通过专职 QA 三大门禁终验（662 文件规范 0 违规；533 Swift + 195 Canvas + 20 Python + 47 E2E/Visual = 795/795 全部通过**，含真实 `WasmKit 0.5.1` Fuel / 32MB 内存 / Epoch / WASI `ENOSYS` 攻防与 `rustc --target wasm32-wasip1` 端到端实编实跑）。

### 11.1 增量跨端契约（已同步至 `shared/` 并通过全量契约验收）

| 契约维度 | 历史基线（ADR-0001–0008） | V0.4–V0.6 全量已落地增量（ADR-0009–0014，100% 向后兼容） |
| :--- | :--- | :--- |
| **Bridge RPC（`methods.schema.json`）** | 20 个 RPC | **20 → 26 → 27 → 28 → 30（共 30 个正交 RPC）**：V0.4（ADR-0009/0011）+6（`plugin.invokeCommand`、`plugin.updateConfig`、`plugin.getLogs`、`plugin.rollback`、`widget.updateAppearance`、`widget.pickBackdropAsset`）；统一日志 +1（`canvas.reportLog`）；ADR-0013 +1（`preset.exportWidgets`）；UI/交互加固 +2（`canvas.enterHUD`、`canvas.clearPlannerStatus`） |
| **错误码（`bridge-envelope.schema.json`）** | 15 个 `BridgeErrorCode` | **15 → 19 → 21（共 21 个错误码）**：V0.4（ADR-0009）+4 插件双向/回滚错误码（`PLUGIN_NOT_RUNNING`、`PLUGIN_COMMAND_TIMEOUT`、`PLUGIN_COMMAND_FAILED`、`PLUGIN_ROLLBACK_FAILED`）；ADR-0013 +2 方案归档错误码（`PRESET_INVALID_ARCHIVE`、`PRESET_AUDIT_FAILED`） |
| **Agent 原子工具（`events.schema.json`）** | 15 个 `AssistantToolName` | **15 → 16 → 17（共 17 个原子工具）**：V0.4（ADR-0011）+1 第 16 号轻量外观工具 `style_widget`（秒级换肤、调模糊/暗角或复用三通道 `LLMGateway.generateImage` 按网格比例生氛围底图，自带 `TurnCheckpoint` 原子撤销）；后续 +1 第 17 号 `edit_rust_plugin_widget`（基于既有源码原地增量编辑、重编并同步更新绑定 Rust 插件小组件，锁定原 `pluginId`） |
| **组件能力与外观（`widget-schema/`）** | `WidgetCapabilities`（`subscriptions` / `actions` / `storage` / `pluginSubscriptions`）；`WidgetBaseProperties` 含可选 `pluginId` | `WidgetCapabilities` 新增可选 `pluginCommands?: string[]`；`WidgetBaseProperties` 新增可选 `appearance?: WidgetAppearance`（7 套预设：`liquid_glass` / `frosted_photo` / `aurora_mesh` / `tinted_frost` / `editorial_mono` / `warm_paper` / `neon_telemetry`，硬护栏 `scrimOpacityFloor >= 0.20`） |
| **事件与双模引擎契约（`events.schema.json`）** | `RustPluginSummary`、`RustToolchainStatus` | 增补可选 `PluginExecutionEngine`（`native \| wasm`）、`RustPluginSummary.executionEngine`、`RustToolchainStatus.source` / `diagnostic` / `wasmTargetAvailable`（ADR-0010 Phase 1 & Phase 2） |
| **沙箱 SDK（`window.SmartDesktop`）** | `subscribe` / `storage` / `action` | 增量扩展 `window.SmartDesktop.plugin.{invoke, getConfig, onConfigChange}`；同步注入 `data-widget-preset`、`data-card-ink`、`data-density` 与 `--sd-card-*` |

### 11.2 SQLite Migration v4 与分层磁盘存储演进

- **SQLite Migration v4（单一原子升级，紧接 v1–v3）**：
  - 新增 `plugins` 表替代分散的 `Plugins/plugin-state.json`（持久化批准状态、启用态、`config_json`、`interval_override`、双哈希完整性令牌 `approved_sha256`=`<sourceSHA256>:<artifactSHA256>`、`active_snapshot_id`、`last_error` 与 `last_signal_at`）；
  - `widgets` 表新增可空列 `appearance_json TEXT`，天然接入既有 10 轮 `TurnCheckpoint` 内存撤销栈。
- **应用数据目录演进（`~/Library/Application Support/SmartDesktop/`）**：
  - `Plugins/<pluginId>/` 增补宿主代管 `data/kv.json`（≤ 64 KB / 64 键）、轮转 `logs/plugin.log(.1)`（≤ 512 KB）与 3 版本零编译回滚 `snapshots/`；`.sdk-cache/` 按 `rustc` `commit-hash` 缓存预编译 `libsd_plugin_sdk.rlib`；
  - 新增 `WidgetAssets/<sha16>.webp` 扁平内容寻址资产池（CoreImage 离屏预降采样 `256–320px` 预烘焙模糊 WebP，附孤儿资产 GC）；
  - 新增 `Toolchain/current/` 托管便携 Rust 工具链目录与配额受控的 `cargo-target/` 共享缓存（绝不污染用户 `~/.rustup`）。

### 11.3 Rust 插件内置微 SDK、双向通信与 Contract-First AI 管线（ADR-0009）

- **统一纯 `std` 微 SDK（`tools/sd-plugin-sdk/src/lib.rs`）**：~450–550 行纯标准库，内置 `Plugin` Trait、`run!`、`json!`、RFC 8259 解析器、单主线程 + 独立 `stdin` 读线程事件循环（`mpsc` + `recv_timeout`）、`catch_unwind`、宿主代管 KV 与 `run_cmd_readonly`，编译直链 `.rlib`（0.4–0.8s）；
- **Bidirectional NDJSON-RPC v2**：打开子进程 `stdin` 支持 `init`/`command`/`cancel`/`config.updated`/`ping`/`shutdown`，`stdout` 支持 `ready`/`signal`（按主题独立令牌桶）/`response`（旁路限流）/`kv.set`/`kv.delete`/`log`/`pong`，100% 向下兼容 v1；`manifest.json` 用轻量 `PluginFieldSpec` 统一声明 `commands` 与 `configSchema`；
- **Contract-First AI 管线与 B1–B4 修复**：优先修复 B1–B4 现网缺陷（`assembleTweakedWidget` 保留 `pluginId`、60s 稳定窗口熔断、Runner `generation` 防竞态、词法级 `RustCodeAuditor` + 禁嵌套 `backdrop-filter` + 非法 NDJSON 告警）；联合生成强制 `dataContract`/`samplePayloads`/`commandContract`，接入 6 项 0ms `CrossContractVerifier`、4 套 1-Shot `RustPluginArchetypes`、`rustc --error-format=json` 锁 HTML 仅修 Rust（45–80s → 8–15s）及 `samplePayloads` 驱动的 3 轮离屏视觉门禁。

### 11.4 零安装内置/托管 Rust 工具链（路线 4，ADR-0010）

- **同构便携工具链**：由单架构 `rustc` + 裁剪 `rust-std` + `rust-lld` + 自研 ~80 行驱动垫片 **`sd-darwin-ld`**（内置 `-adhoc_codesign` 消灭 ARM64 `codesign_allocate` 弹窗）+ Clean-room MIT 最小 `.tbd`（`libSystem`/`libiconv`/`libresolv`，< 300 KB）+ 预编译 `libsd_plugin_sdk.rlib` & `abi.json` 组成；
- **双轨分发与 4 级解析**：
  - **标准轻装版（~22 MB，默认与日常更新）** 经 HTTPS 白名单 + `CryptoKit.SHA256` 首次按需静默拉取 ~95 MB `.tar.zst`；
  - **ARM64 全量离线版（~165 MB）** 内嵌同构工具链至 `Contents/Helpers/rust-toolchain/`；
  - `RustToolchainDetector` 升级 4 级优先级链（`Bundled` → `Managed` → `User Custom` → `System` 真实 `xcode-select -p` 校验，根治 B5）；
  - `scripts/build-release.sh` 废弃 `codesign --deep` 改为 Inside-Out 逐一 Mach-O 签名，`.github/workflows/build-toolchain.yml` 独立低频构建并在 `env -i PATH=/nonexistent` 下做硬冒烟门禁；
- **Phase 2 双模沙箱引擎（已全量落地验收）**：基于 macOS 15.0+ / Swift 6.3+ 复用同一便携工具链叠加 ~21 MB `rust-std-wasm32-wasip1` + 纯 Swift 解释型 **`WasmKit 0.5.1`**（零 JIT 权限），实现 80% 安全类插件走 WASI 硬沙箱（Fuel 步数限流、32MB 内存上限、Epoch 中断、WASI `ENOSYS` 越权拦截；并经 `WasmWASICapabilityPolicy.linkReadOnly` 强制只读 WASI 系统调用拦截——全部写/变更 syscall、非 stdio `fd_write` 及写权限 `path_open` 一律返回 `EROFS`——同时对预打开目录执行符号链接解析后的白名单校验，严格阻断 `~` 主目录根及敏感家目录/系统子路径，`SEC-C2`）+ 20% 高阶系统类插件走原生 Mach-O 的双模透明调度体系，并通过 `rustc --target wasm32-wasip1` 端到端实编实跑与 795/795 终验。

### 11.5 组件级模糊感背景图与双 Host 资产通道（ADR-0011）

- **双 Host `SmartDesktopSchemeHandler`**：新增 `smartdesktop://assets/<assetId>`（严格单段正则 `^[a-z0-9_-]{8,64}\.(png|jpg|jpeg|webp)$` + `resolvingSymlinksInPath()` 防穿越 + `Cache-Control: immutable`），同时注入生产态 `WKWebViewHost` 与离屏 `OffscreenVisualVerifier`；
- **五层零嵌套模糊光学合成**：AppKit `NativeGlassBackdropView`（`opacity >= 0.88` 或实面预设自动切 `none` 省 GPU）→ CoreImage 预烘焙模糊 `<img>` → 3.5% Grain + 基于 `p90Luminance` 的确定性主色 WCAG AA 护盾 Scrim → 透明内容层 / 零 CSP 降权沙箱 `<iframe>`（同步 `data-card-ink` 解决亮系统配暗图黑字）→ 1px 主色混融 Specular Rim。

### 11.6 跨设备小组件方案导出/导入（`.sdpreset`）与统一本地方案库（ADR-0013）

- **统一 `.sdpreset` 归档与零依赖安全 ZIP**：采用标准 ZIP 单文件归档（macOS 注册 UTI `com.smartdesktop.preset`，conforms to `public.zip-archive`，支持 Finder 双击直接导入），唯一契约定义于 [`shared/preset-schema/preset-bundle.schema.json`](../shared/preset-schema/preset-bundle.schema.json)（Schema v1，`PresetWidgetEntry` 字段名与 `WidgetInstance` 100% 对齐，沙箱仅存原始 `sandboxHtml` 且与 `spec` 严格 `oneOf` 互斥）；`SmartDesktopCore` 内置基于系统 `zlib` + `Foundation` 的零第三方依赖安全 ZIP 引擎，纯内存拦截绝对路径、`..`、反斜杠、NUL、symlink、二进制伪装及体积/解压炸弹上限（压缩 ≤ 32 MB、解压 ≤ 64 MB、条目 ≤ 128、单文件 ≤ 16 MB、壁纸 ≤ 8 MB）。
- **隐私边界与零信任 5 步导入管线**：默认仅导出活跃小组件配置（`state` 置空 `{}`）、网格基线、`defaultWidgetAppearance`、引用的 `WidgetAssets` 背景图（含 `.raw-<sha16>.png` 便于接收端重调模糊）及绑定 Rust 插件纯文本源码 + `manifest.json`（绝不导出 Keychain/AI 配置/`workspaceRoots`/`projects`/`activity_events`/`user_memories`/采集器权限/显示器 ID/热键或任何编译产物）；`state`（经 `PrivacyRedactor` 风险提示）与当前桌面壁纸（经 `DesktopWallpaperManager` 保留一键恢复）均默认关闭、显式勾选。导入端强制重跑 `SandboxCodeAuditor` 重算 `contentHash`/`auditedAt`、核对 `sourceSha256` 并经 `RustCodeAuditor`（含 `Cargo.toml` 审计）静态审查；**无论 `.cargo` 还是 `.rustcSingle` 插件均在导入阶段零编译，一律延迟至用户显式批准时才触发本地编译**（`SEC-H4`），批准后以 `<sourceSHA256>:<artifactSHA256>` 双哈希写入 `plugins.approved_sha256` 持续防篡改校验（`SEC-M1`）；外部导入插件强制 `approvalState = "pending"`、`enabled = false`（忽略 `autoApproveAIPlugins`），同名异源码支持「保留本地 / 覆盖（先自动建 snapshot）」。
- **两种清晰导入模式、安全撤销与零迁移本地方案库**：支持 `replace_archive_existing`（原活跃组件安全收纳至历史抽屉，不删除）与 `merge_keep_existing`（保留现有组件与锁定锚点，经 `LayoutSolver` 排布与溢出归档）及部分勾选；导入前自动拍取内存 `PresetUndoSnapshot`（旧组件 + 旧 `defaultWidgetAppearance` + 旧壁纸路径）支持一键撤销。本地方案库直接以 `~/Library/Application Support/SmartDesktop/Presets/<id>.sdpreset` 统一存储（零 SQLite 迁移），由原生设置左侧 **「方案管理」** 分页（第 8 分页）、菜单栏快捷项与 Finder 双击共同收口，跨端协议本阶段仅增 **+1 RPC（`preset.exportWidgets`，27 → 28；叠加后续 `canvas.enterHUD` 与 `canvas.clearPlannerStatus` 后当前全量 30 个 RPC）与 +2 错误码（`PRESET_INVALID_ARCHIVE`、`PRESET_AUDIT_FAILED`，19 → 21，当前全量 21 个错误码）**。

### 11.7 安全加固与数据流精简同步（Phase 1–3）

- **Bridge 来源校验与 WebView/沙箱导航收紧（`SEC-C1` / `SEC-H1`）**：原生 `WKScriptMessageHandler`（`BridgeRouter`）强制校验主框架与 `smartdesktop://app` 来源（Debug 仅额外允许本机环回），`WKNavigationDelegate`（`WKWebViewHost`）将子框架严格隔离在 `about:srcdoc` / `about:blank`，沙箱 `STRICT_CSP` 增补 `form-action 'none'; base-uri 'none';`。
- **WASI 只读文件系统与路径白名单加固（`SEC-C2`）**：`wasm32-wasip1` 运行器强制拦截全部写/变更 WASI 系统调用、非 stdio `fd_write` 与写权限 `path_open` 并返回 `EROFS`，预打开目录经符号链接解析后严格阻断 `~` 与敏感家目录/系统子路径。
- **插件延迟编译、双哈希完整性与动作边界加固（`SEC-H4` / `SEC-M1` / `SEC-H2`）**：`.sdpreset` 导入对 `.cargo` 与 `.rustcSingle` 两类 Rust 插件统一延迟至用户显式批准后再编译，插件完整性校验强制双哈希 `<sourceSHA256>:<artifactSHA256>` 持久化于 SQLite `plugins.approved_sha256`；`SafeActionExecutor` 在 `reveal_in_finder` 中经 `.isPackageKey` 拦截 `.app`/Package Bundle 执行并在 `open_project_editor` 强制编辑器 Bundle ID 白名单。
- **单遍线缆封包与权威状态服务收口（`DF-07`）**：`BridgeRouter` 采用单遍强类型 JSON 封包（`BridgeTypedResponse` / `BridgeTypedEvent`）消除中间 `JSONValue` AST 往返分配；原生状态层统一收口至唯一权威状态服务 `DesktopStateService`（旧版 `M0SnapshotStore` 与 `SnapshotStoring` 退役）。
