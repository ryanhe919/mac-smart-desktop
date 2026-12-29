# ADR-0001：采用 Swift 原生壳 + 内置 WKWebView 画布 + WKURLSchemeHandler + 双态窗口架构

- **状态**：已采纳（Accepted）
- **日期**：2026-12-29
- **决策角色**：`smartdesktop-architect`（系统架构师）
- **关联文档**：[01-product-design.md](../01-product-design.md) · [02-architecture.md](../02-architecture.md) · [03-code-structure-and-standards.md](../03-code-structure-and-standards.md)

---

## 1. 背景与核心约束

SmartDesktop 需要同时满足五项强约束：
1. **桌面底层常驻 + 空白区点击穿透**：画布需贴在壁纸上方、普通窗口下方，且空白区域必须无感穿透至 Finder 与系统桌面，不能妨碍正常桌面交互。
2. **全屏应用下的秒级 HUD 浮现**：在全屏 IDE/浏览器工作时，按全局热键 ~150ms 浮现画布，按 `Esc` 归还前序活跃应用焦点并瞬回桌面层。
3. **动态生成与安全隔离 AI 微组件**：除了内置声明式小组件外，还要安全运行 AI 一句话生成的自定义 HTML/CSS/JS 微组件，且严禁网络外联与宿主状态泄漏。
4. **原生级 Apple Liquid Glass 视觉质感**：与 macOS 深/浅模式、系统强调色、壁纸明暗度和辅助功能（降低透明度/减弱动效）实时联动。
5. **Local-First 与零端口暴露**：所有系统感知（FSEvents、Git、lsof、AppleScript、Keychain、SQLite）在本地静默低耗运行，生产态不监听本机 HTTP 端口。

---

## 2. 备选方案对比

| 维度 | 方案 A：纯 SwiftUI / AppKit 全原生渲染 | 方案 B：Electron / Tauri 桌面外壳 | 方案 C（采纳）：Swift 原生壳 + WKWebView 画布 + WKURLSchemeHandler |
| :--- | :--- | :--- | :--- |
| **桌面层级与点击穿透控制** | 极强（直接操控 `NSWindow` 层级与 `ignoresMouseEvents`） | 弱/需大量原生插件 hack，多屏与全屏 Space 行为不稳定 | **极强**（完全原生 `AppKit` 控制 `DesktopCanvasWindow` 双态切换与全局鼠标热区穿透） |
| **AI 动态微组件与沙箱隔离** | 极难（无法安全执行动态 UI 代码，仍需引入 WebView） | 原生支持 Web，但 Chromium 内存开销大（常驻 250–400MB+） | **强且轻量**（系统自带 WebKit 进程 + `iframe sandbox="allow-scripts"` + 严苛 CSP 隔离） |
| **本地系统采集与 Keychain/SQLite** | 原生最优（Swift Concurrency + GRDB + Keychain） | 需跨 Node/Rust IPC 再桥接 macOS API，链路冗余 | **原生最优**（Swift 直接运行 `SmartDesktopCore` / `Collectors` / `LLM` / `Actions`） |
| **视觉开发效率与 Liquid Glass** | 动画与原生质感极佳，但自定义布局/动态积木/Web 视觉基线成本高 | CSS 表达力强，但偏离 macOS 系统融合度 | **平衡最优**（设置页用原生 SwiftUI Liquid Glass；画布用 React + Liquid Glass Token + 原生 `AppearanceMonitor` 实时同步） |
| **零端口本地加载** | 天然满足 | Electron 常需本地服务或自定义协议 | **天然满足**（`WKURLSchemeHandler` 提供 `smartdesktop://app/` 直接读取 `.app` 内静态资源） |

---

## 3. 架构决策

1. **Swift 原生壳承担系统内核与权威状态（Single Source of Truth）**：
   - 使用 SwiftPM 拆分为 `SmartDesktopCore`（纯领域，禁 import UI 框架）、`SmartDesktopLLM`、`SmartDesktopCollectors`、`SmartDesktopActions` 与薄 UI 壳 `SmartDesktopApp`。
   - SQLite（GRDB.swift）存储组件、锁定锚点、项目与上下文记忆；Keychain 隔离 API Key，绝不进入 WebView。
2. **双态透明窗口（`DesktopCanvasWindow`）**：
   - **Desktop Mode**：窗口置于 `CGWindowLevelForKey(.desktopIconWindow) + 1`，由 Web 画布防抖上报 `HitRegion[]` 与 `isDragging` 状态，原生监听光标进出动态切换 `ignoresMouseEvents`。
   - **HUD Mode**：全局热键触发，记录 `previousActiveApp`，将窗口提升至 `.floating` 并捕获焦点，退出时归还焦点。
3. **内置 `WKWebView` 画布 + `WKURLSchemeHandler`**：
   - 生产态通过 `smartdesktop://app/` 从应用包内直接加载编译后的 React + TypeScript + Tailwind 静态资源，零本地监听端口；开发态通过环境变量切换至 Vite HMR 提升迭代速度。
   - 跨端通信统一走 `WKScriptMessageHandler`（RPC）与 `evaluateJavaScript`（事件推送），协议由 `shared/` JSON Schema 唯一定义。
4. **双模式组件运行时**：
   - 高频标准化组件走 Schema 声明式渲染器（Mode A）；个性化创意组件走隔离 `iframe` 沙箱（Mode B，`sandbox="allow-scripts"` + `connect-src 'none'`），由宿主统一注入 Apple Liquid Glass CSS Tokens 与能力白名单 SDK。

---

## 4. 后果与风险缓解

### 正向收益
- **零妥协原生桌面体验**：精准点击穿透、全屏 Space 行为、系统外观与辅助功能监听均可直接调用 AppKit 底层能力。
- **显著更低的常驻资源占用**：复用 macOS 系统 WebKit 与原生 Swift 采集器，远优于打包独立 Chromium 的方案。
- **清晰的安全边界**：API Key 留在原生 Keychain；AI 生成代码被锁死在无网络、无同源权限的隔离 `iframe` 中，仅能调用 6 个白名单安全动作。

### 成本与缓解措施
- **双语言与跨端契约漂移风险**：
  - *缓解*：贯彻 Contract-First，所有 Bridge 消息、事件与 Widget 规格在 `shared/` 以 JSON Schema Draft 2020-12 唯一定义，并由 `tests/contract/` 在 CI 中自动检验双端编解码一致性。
- **透明 `WKWebView` 下多层 `backdrop-filter` 的 GPU 合成开销**：
  - *缓解*：在视觉规范与代码审查中设立硬红线——外层 Liquid Glass 卡片只使用单层 `backdrop-filter`，内部子块禁止嵌套高半径模糊；尊重系统 `reducedTransparency` 自动切至高对比度磨砂实面。
- **Web 拖拽与原生点击穿透的状态竞争**：
  - *缓解*：`canvas.updateHitRegions` 协议显式携带 `isDragging` 布尔态，拖拽期间原生侧锁定 `ignoresMouseEvents = false` 直至释放，消除快速拖动脱手问题。
