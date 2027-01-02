# SmartDesktop 代码结构与代码规范文档

> **文档状态**：定稿基线（Agent 与人类开发者共同遵循的单一事实源）  
> **适用范围**：SmartDesktop 全仓库（Swift 原生模块、Web 画布模块、共享协议、测试套件与工程脚本）  
> **阅读建议**：任何开发者或 AI Agent 在修改代码前，应先通过第 1、2 节定位目标模块，再严格按第 3–7 节规范编码与验证。

---

## 1. 企业级目录规划（Monorepo 全景）

仓库遵循 **Clean / Modular Layered Architecture（模块化分层架构）**，将「契约层」「无 UI 领域内核」「系统适配层」「UI 呈现层」「五层测试套件」「工程脚本」「架构文档」清晰隔离，确保任意子模块均可独立定位、独立编译与独立测试。

```text
SmartDesktop/
├── docs/                                   # 全量设计文档与架构决策记录
│   ├── 01-product-design.md                # 产品方案文档（PRD）
│   ├── 02-architecture.md                  # 技术架构设计文档
│   ├── 03-code-structure-and-standards.md  # 代码结构与开发规范（本文档）
│   ├── 07-widget-scaffold-standard.md      # 统一小组件与 Rust 插件脚手架标准手册（ADR-0014）
│   ├── adr/                                # 架构决策记录（ADR-0001-*.md）
│   └── runbooks/                           # 本地调试、发布打包、压测与排障手册
│
├── shared/                                 # Native 与 Web 唯一共享契约层（零运行时依赖）
│   ├── protocol/                           # Bridge RPC / Event JSON Schema 定义
│   │   ├── bridge-envelope.schema.json
│   │   ├── methods.schema.json
│   │   └── events.schema.json
│   ├── widget-schema/                      # Schema 组件、沙箱能力白名单、脚手架与视觉 Token JSON Schema
│   │   ├── widget-spec.schema.json
│   │   ├── capabilities.schema.json
│   │   ├── widget-scaffold.schema.json
│   │   └── theme-tokens.schema.json
│   └── fixtures/                           # 跨端共享的确定性测试夹具数据
│
├── macos/                                  # Swift 原生工程（SwiftPM 模块化 + macOS App 壳）
│   ├── Package.swift                       # SwiftPM 根配置（定义各独立模块 Target）
│   ├── Sources/
│   │   ├── SmartDesktopCore/               # [纯领域内核：禁 import AppKit/WebKit，可无头秒级单测]
│   │   │   ├── Constants.swift             # 模块唯一常量文件
│   │   │   ├── Domain/                     # 领域模型（Widget / Project / Signal / Error）
│   │   │   ├── Storage/                    # SQLite (GRDB) Repository 与 Migration
│   │   │   ├── Layout/                     # Anchor-Aware LayoutSolver（锁定锚点排版算法）
│   │   │   ├── Planner/                    # AutoPlanner、热度衰减模型、触发节律控制
│   │   │   └── Protocol/                   # 依赖注入协议（Clock / FileSystem / ProcessRunner）
│   │   ├── SmartDesktopLLM/                # [双模型网关模块]
│   │   │   ├── Constants.swift             # 模块唯一常量文件（端点/超时/重试/默认模型）
│   │   │   ├── Gateway/                    # LLMGateway 与三模式 TaskRouter
│   │   │   ├── Providers/                  # GeminiProvider / LocalLLMProvider (Ollama & OpenAI兼容)
│   │   │   ├── Prompts/                    # 结构化 Prompt 模板与输出校验器
│   │   │   └── Security/                   # Keychain 凭据存储与脱敏器
│   │   ├── SmartDesktopCollectors/         # [本地信号采集模块]
│   │   │   ├── Constants.swift             # 模块唯一常量文件（去抖/轮询间隔/黑名单域）
│   │   │   ├── Bus/                        # SignalBus (AsyncStream 事件总线)
│   │   │   ├── ProjectGit/                 # FSEvents + Git 状态采集器
│   │   │   ├── DevPort/                    # 本机监听端口与进程 cwd 关联采集器
│   │   │   ├── ITerm2/                     # iTerm2 会话状态采集器
│   │   │   ├── Chrome/                     # Chrome 标签感知采集器（可选）
│   │   │   └── System/                     # InboxCollector (Downloads/截图) + ActiveAppCollector
│   │   ├── SmartDesktopActions/            # [受控安全动作执行模块]
│   │   │   ├── Constants.swift             # 模块唯一常量文件（白名单协议/编辑器标识）
│   │   │   ├── Guard/                      # 路径越界校验与 URL 安全守卫
│   │   │   └── Executors/                  # Editor / iTerm2 / Chrome / Finder / QuickLook / Clipboard
│   │   └── SmartDesktopApp/                # [薄 UI 外壳：AppKit + SwiftUI + WKWebView]
│   │       ├── Constants.swift             # 模块唯一常量文件（窗口层级/热区防抖/快捷键默认）
│   │       ├── App/                        # 应用生命周期、依赖组装（Composition Root）
│   │       ├── Window/                     # DesktopWindowController、点击穿透、全局热键 HUD
│   │       ├── Bridge/                     # WKWebViewHost、WKURLSchemeHandler、MessageRouter
│   │       ├── StatusBar/                  # 菜单栏常驻控制
│   │       └── Settings/                   # SwiftUI 原生设置界面与诊断面板
│   └── Tests/
│       ├── SmartDesktopCoreTests/          # Core 单元测试（含排版锁定约束、热度衰减）
│       ├── SmartDesktopLLMTests/           # LLM 路由、Mock HTTP 集成测试
│       ├── SmartDesktopCollectorsTests/    # 采集器单测 + 临时真 Git 仓库集成测试
│       ├── SmartDesktopActionsTests/       # 安全白名单与越界拦截单测
│       └── SmartDesktopAppUITests/         # macOS XCUITest 窗口双态与冒烟 E2E
│
├── canvas/                                 # Web 画布工程（TypeScript + React + Tailwind + Vite）
│   ├── package.json
│   ├── tsconfig.json
│   ├── vite.config.ts
│   ├── src/
│   │   ├── main.tsx                        # 画布入口
│   │   ├── constants.ts                    # 画布全局常量文件
│   │   ├── bridge/                         # Native↔Web 双向 RPC 与 Mock Harness
│   │   │   ├── constants.ts                # 桥接模块常量（消息通道名/超时时间）
│   │   │   └── ...
│   │   ├── store/                          # 画布状态管理（同步原生权威快照与增量事件）
│   │   │   ├── constants.ts
│   │   │   └── ...
│   │   ├── layout/                         # 弹性网格视图、拖拽交互、HitRegion 同步上报
│   │   │   ├── constants.ts
│   │   │   └── ...
│   │   ├── widgets/
│   │   │   ├── core/                       # 通用小组件模板抽象基类（BaseWidgetTemplate）与注册中心（WidgetRegistry）
│   │   │   │   ├── constants.ts
│   │   │   │   └── ...
│   │   │   ├── schema/                     # 内置 Schema 积木与核心开发者组件
│   │   │   │   ├── constants.ts
│   │   │   │   └── ...
│   │   │   └── sandbox/                    # iframe 沙箱宿主、CSP 组装、Token 与 SDK 注入
│   │   │       ├── constants.ts
│   │   │       └── ...
│   │   ├── features/
│   │   │   ├── prompt-bar/                 # Smart Prompt Bar 一句话需求与微调入口
│   │   │   │   ├── constants.ts
│   │   │   │   └── ...
│   │   │   └── drawer/                     # 历史收纳抽屉与一键恢复
│   │   │       ├── constants.ts
│   │   │       └── ...
│   │   └── design-system/                  # Apple Liquid Glass 主题变量、玻璃材质原语与图标
│   │       ├── constants.ts
│   │       └── ...
│   └── tests/
│       ├── unit/                           # Vitest 单元测试（与 src 结构镜像）
│       └── integration/                    # Bridge 契约与 Store 集成测试
│
├── tests/                                  # 跨端/全链路高级测试套件
│   ├── contract/                           # Swift ↔ TS 共享 Schema 契约一致性测试
│   ├── e2e/                                # Playwright 业务全链路 E2E 测试
│   ├── visual/                             # 可视化验收与截图回归测试
│   │   ├── fixtures/                       # 深/浅壁纸与暗/亮主题验收场景
│   │   ├── specs/                          # *.visual.spec.ts
│   │   └── baselines/                      # 经人工确认的视觉截图基线
│   └── stress/                             # [隔离目录] 手动触发的压力与长时稳定性测试
│       ├── swift/                          # FSEvents 风暴、LayoutSolver 万次压测、SQLite 压测
│       └── web/                            # 沙箱高频创建销毁与内存泄漏压测
│
├── scripts/                                # 统一工程脚本（开发/检查/测试/打包）
│   ├── dev.sh                              # 启动联调环境（Vite HMR + macOS Debug）
│   ├── scaffold-widget.sh                  # 统一小组件与 Rust 插件脚手架生成/校验脚本（ADR-0014）
│   ├── build-release.sh                    # 编译 canvas 并打包嵌入 macOS App
│   ├── check-standards.sh                  # 规范自动巡检（注释红线/常量归口/文件行数/依赖）
│   ├── test-fast.sh                        # 日常开发极速验证（Lint + 单测 + 集成测试）
│   ├── test-e2e-visual.sh                  # 业务 E2E + 可视化验收测试
│   └── test-stress-manual.sh               # [仅手动执行] 压力测试入口（不接入日常流与默认 CI）
│
└── .github/
    └── workflows/                          # CI 门禁配置（ci.yml 不含压测；stress-manual.yml 仅 workflow_dispatch）
```

### 1.1 模块依赖方向红线（严禁循环依赖与跨层渗透）

```mermaid
flowchart LR
    Shared["shared/ 契约层"]
    Core["SmartDesktopCore (纯领域)"]
    LLM["SmartDesktopLLM"]
    Collectors["SmartDesktopCollectors"]
    Actions["SmartDesktopActions"]
    App["SmartDesktopApp (AppKit/WKWebView)"]
    Canvas["canvas/ (React Web 画布)"]

    Core --> Shared
    LLM --> Core
    Collectors --> Core
    Actions --> Core
    App --> Core
    App --> LLM
    App --> Collectors
    App --> Actions
    Canvas --> Shared
```

- **铁律 1**：`SmartDesktopCore` 严禁 `import AppKit`、`import SwiftUI` 或 `import WebKit`，确保核心领域与算法可无头高速测试。
- **铁律 2**：`SmartDesktopLLM`、`SmartDesktopCollectors`、`SmartDesktopActions` 之间互相解耦，只能依赖 `SmartDesktopCore` 的协议与领域模型，统一在 `SmartDesktopApp/App/` 组装。
- **铁律 3**：`canvas/` 中的任意业务组件禁止直接操作 `window.webkit`，必须通过 `canvas/src/bridge/` 统一调用。
- **铁律 4**：跨端修改字段或消息格式时，必须**先更新 `shared/` 契约 Schema**，再同步更新 `macos/` 与 `canvas/`。

---

## 2. AI Agent 快速定位索引表

AI Agent 接到任务时，直接查下表即可在 1 步内定位到目标目录、常量文件和对应测试位置，无需全仓库盲扫：

| 你要做的事（任务意图） | 核心代码目录 | 常量文件位置 | 对应测试目录 |
| :--- | :--- | :--- | :--- |
| 修改桌面层级、点击穿透、HUD 全局热键 | `macos/Sources/SmartDesktopApp/Window/` | `SmartDesktopApp/Constants.swift` | `SmartDesktopAppUITests/` |
| 新增/修改 Native↔Web 协议字段 | `shared/protocol/` → `SmartDesktopApp/Bridge/` & `canvas/src/bridge/` | 两端各自 `Constants` | `tests/contract/` |
| 修改锁定契约、防抖动或自动排版网格算法 | `macos/Sources/SmartDesktopCore/Layout/` | `SmartDesktopCore/Constants.swift` | `SmartDesktopCoreTests/` |
| 修改自动规划触发时机或热度衰减评分 | `macos/Sources/SmartDesktopCore/Planner/` | `SmartDesktopCore/Constants.swift` | `SmartDesktopCoreTests/` |
| 修改 SQLite 表结构或本地读写 | `macos/Sources/SmartDesktopCore/Storage/` | `SmartDesktopCore/Constants.swift` | `SmartDesktopCoreTests/` |
| 修改 Gemini API / 本地模型接口或路由降级 | `macos/Sources/SmartDesktopLLM/` | `SmartDesktopLLM/Constants.swift` | `SmartDesktopLLMTests/` |
| 新增或调整本地感知器（Git/端口/iTerm2/Chrome/下载） | `macos/Sources/SmartDesktopCollectors/` | `SmartDesktopCollectors/Constants.swift` | `SmartDesktopCollectorsTests/` |
| 新增或收紧安全动作白名单（打开编辑器/iTerm2/Chrome） | `macos/Sources/SmartDesktopActions/` | `SmartDesktopActions/Constants.swift` | `SmartDesktopActionsTests/` |
| 新增或修改内置 Schema 小组件（项目舱/端口雷达/简报/浮岛） | `canvas/src/widgets/schema/` | `canvas/src/widgets/schema/constants.ts` | `canvas/tests/unit/` + `tests/visual/` |
| 修改沙箱 CSP 策略、CSS Token 注入或微组件 SDK | `canvas/src/widgets/sandbox/` | `canvas/src/widgets/sandbox/constants.ts` | `canvas/tests/integration/` + `tests/e2e/` |
| 修改拖拽、锁定按钮、Smart Prompt Bar 或历史抽屉 | `canvas/src/layout/` & `canvas/src/features/` | 对应模块 `constants.ts` | `tests/e2e/` + `tests/visual/` |
| 调整 Apple Liquid Glass 视觉主题、玻璃材质原语与暗/亮色样式 | `canvas/src/design-system/` | `canvas/src/design-system/constants.ts` | `tests/visual/` |
| 新增或校验统一小组件与 Rust 插件脚手架（ADR-0014） | `shared/widget-schema/widget-scaffold.schema.json` & `docs/07-widget-scaffold-standard.md` & `scripts/scaffold-widget.sh` | 对应模块 `Constants` / `constants.ts` | `tests/contract/` + `canvas/tests/` |
| 编写或运行压力测试（仅手动） | `tests/stress/` | 压测文件内模块级 `Constants` | `./scripts/test-stress-manual.sh` |

---

## 3. 代码注释与常量管理规范（硬性红线）

本项目对注释与常量执行**极简、克制、高度统一**的四条硬性规范，所有代码提交前均需严格满足（同时纳入静态检查脚本巡检）：

### 3.1 四条注释铁律
1. **文件头注释（必须）**：每一个代码文件开头必须有一句简短注释，**仅介绍本文件实现的功能，不描述实现细节**。
2. **类与函数注释（必须）**：每一个类、结构体、协议、枚举、接口、函数、方法、React 组件与 Hook 上方，必须有一句话注释，**只描述它实现的功能，不描述具体实现方法**。
3. **函数体零注释（强制）**：**函数/方法内部严禁编写任何注释**（包括单行注释、块注释、`TODO`/`FIXME` 注释）。若函数内部逻辑觉得“不写注释看不懂”，必须通过**拆分为语义清晰的小函数**和**自解释变量命名**来解决，而不是加注释。
4. **模块常数统一收口 + 行内注释（强制）**：每一个模块定义的常数必须统一编写在该模块唯一的常量文件（`Constants.swift` 或 `constants.ts`）中，本模块及其他文件一律引用，**禁止魔法数字与魔法字符串散落业务代码**；每一条常数使用**行内注释**简单描述该常数的作用。

### 3.2 Swift 规范正反示例

#### ✅ 正确示例 — 模块常量文件（`SmartDesktopCore/Constants.swift`）
```swift
// 定义核心领域模块使用的全局常量与默认阈值。
import Foundation

/// 排版引擎与自动规划核心常量集合。
public enum CoreConstants {
    public static let defaultMaxCoverageRatio: Double = 0.38 // 桌面自动组件最大屏幕覆盖比例
    public static let stabilityPriorityBonus: Double = 0.15 // 已有未锁定组件的防抖动保位加分
    public static let defaultGridColumns: Int = 12 // 标准屏幕默认横向网格列数
    public static let activityRetentionDays: Int = 14 // 本地活动事件滚动保留天数
    public static let autoPlanCooldownSeconds: TimeInterval = 1800 // 自动规划两次触发的最小冷却秒数
}
```

#### ✅ 正确示例 — 业务代码文件（`SmartDesktopCore/Layout/LayoutSolver.swift`）
```swift
// 实现基于锁定锚点约束的桌面网格自动排版求解器。
import Foundation

/// 负责在保留锁定组件的前提下为桌面组件计算网格坐标。
public final class LayoutSolver: Sendable {
    /// 根据当前画布网格和候选组件计算最终排版结果。
    public func solve(grid: GridSpec, widgets: [WidgetRecord]) -> LayoutPlan {
        var occupied = makeOccupiedMatrix(grid: grid)
        let lockedWidgets = widgets.filter { $0.isActive && $0.locked }
        markLockedWidgets(lockedWidgets, on: &occupied)

        let remainingBudget = computeRemainingBudget(grid: grid, occupied: occupied)
        let candidates = sortCandidates(widgets.filter { $0.isActive && !$0.locked })
        return placeCandidates(candidates, grid: grid, budget: remainingBudget, occupied: &occupied)
    }

    /// 计算扣除已锁定组件面积后剩余可用于自动排版的网格预算。
    private func computeRemainingBudget(grid: GridSpec, occupied: [[Bool]]) -> Int {
        let totalBudget = Int(Double(grid.totalCells) * CoreConstants.defaultMaxCoverageRatio)
        let lockedCount = occupied.flatMap { $0 }.filter { $0 }.count
        return max(0, totalBudget - lockedCount)
    }
}
```

#### ❌ 错误示例（严禁出现）
```swift
// 本文件使用二维布尔数组贪心扫描来计算网格布局，时间复杂度 O(N*W*H)  <-- 错误：描述了实现细节
func solve(grid: GridSpec, widgets: [WidgetRecord]) -> LayoutPlan {
    // 先把锁定的组件标成 true，防止覆盖                           <-- 错误：函数内部禁止写任何注释
    let budget = Int(Double(grid.totalCells) * 0.38)              // <-- 错误：魔法数字未归口到 Constants.swift
    ...
}
```

### 3.3 TypeScript 规范正反示例

#### ✅ 正确示例 — 模块常量文件（`canvas/src/layout/constants.ts`）
```ts
// 定义桌面画布网格与交互热区模块使用的统一常量。

/** 画布网格布局与拖拽交互常量集合。 */
export const LAYOUT_CONSTANTS = {
  HIT_REGION_DEBOUNCE_MS: 50, // 热区矩形同步给原生层的防抖毫秒数
  GRID_GAP_PX: 14, // 桌面相邻小组件之间的网格间距像素值
  SAFE_EDGE_PADDING_PX: 24, // 画布四周安全留白边距像素值
  DRAG_AUTO_LOCK_TOAST_MS: 1800, // 拖拽自动锁定轻提示显示时长毫秒数
} as const;
```

#### ✅ 正确示例 — 业务代码文件（`canvas/src/layout/hitRegionSync.ts`）
```ts
// 采集画布中所有活跃交互元素的边界矩形并同步给原生点击穿透层。
import { LAYOUT_CONSTANTS } from "./constants";

/** 表示同步给原生窗口的屏幕交互矩形区域。 */
export interface HitRegion {
  x: number;
  y: number;
  width: number;
  height: number;
}

/** 从指定容器收集所有带交互标记元素的屏幕边界矩形。 */
export function collectHitRegions(container: HTMLElement): HitRegion[] {
  const elements = container.querySelectorAll<HTMLElement>("[data-hit-region='true']");
  return Array.from(elements).map((element) => {
    const rect = element.getBoundingClientRect();
    return { x: rect.x, y: rect.y, width: rect.width, height: rect.height };
  });
}

/** 创建带防抖能力的交互热区上报调度器。 */
export function createHitRegionReporter(onReport: (regions: HitRegion[]) => void): (container: HTMLElement) => void {
  let timerId: number | undefined;
  return (container: HTMLElement) => {
    window.clearTimeout(timerId);
    timerId = window.setTimeout(() => {
      onReport(collectHitRegions(container));
    }, LAYOUT_CONSTANTS.HIT_REGION_DEBOUNCE_MS);
  };
}
```

---

## 4. 企业级五层测试体系

项目建立完整的五层测试金字塔，各层职责不重叠、触发节奏清晰分明：

| 测试层级 | 核心验证目标 | 技术工具 | 存放位置 | 触发时机 | 耗时目标 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **1. 单元测试 (Unit)** | 纯领域逻辑、算法边界、锁定约束、安全拦截、前端纯函数与状态流转 | Swift Testing / XCTest + Vitest | `macos/Tests/*Tests/` & `canvas/tests/unit/` | 每次修改自动跑 + Pre-commit + CI 必过 | < 10s |
| **2. 集成测试 (Integration)** | SQLite 真实读写与迁移、真实临时 Git 仓库采集、Mock HTTP 验证 Gemini/本地模型协议与降级、Swift↔TS 契约一致性 | Swift Testing + Vitest + JSON Schema Validator | `macos/Tests/*Tests/` + `canvas/tests/integration/` + `tests/contract/` | 每次功能开发完成 + CI 必过 | < 30s |
| **3. 业务测试 E2E** | 真实用户业务闭环（冷启动渲染、提小需求造组件、锁定后多轮自动重排零位移、拖拽自锁、抽屉恢复、沙箱逃逸拦截、窗口双态切换） | Playwright（Web 画布 + 确定性 Native Harness）+ XCUITest（原生壳冒烟） | `tests/e2e/` & `macos/Tests/SmartDesktopAppUITests/` | 功能验收 + PR 合并前 CI 必过 | < 2min |
| **4. 可视化验收测试 (Visual)** | Apple Liquid Glass 镜面高光与暗/亮材质一致性、深/浅壁纸下文字可读性、降低透明度降级态、多分辨率排版留白、无截断/重叠、沙箱注入组件玻璃质感一致性 | Playwright Visual Comparisons（`toHaveScreenshot`）+ 视觉基线库 | `tests/visual/`（基线存 `tests/visual/baselines/`） | UI / 样式 / 排版改动验收 + PR 门禁 | < 2min |
| **5. 压力测试 (Stress)** | 高频文件风暴 CPU/内存稳定、WKWebView 沙箱长时无泄漏、万次排版求解性能、10 万行 SQLite 性能 | 独立 Swift 压测套件 + Playwright 内存压测脚本 | `tests/stress/` | **仅手动触发**（`./scripts/test-stress-manual.sh` 或 CI 手动 `workflow_dispatch`） | 5–15min |

### 4.1 压力测试强制隔离原则（重要）
- **绝不加入开发循环**：默认测试命令（`./scripts/test-fast.sh`、`swift test`、`pnpm test`）、Git Pre-commit Hook 以及普通 PR CI **严禁触发任何压力测试**，保证日常开发反馈始终在秒级。
- **物理与标签双重隔离**：压测代码独立放在 `tests/stress/`；Swift 侧若通过 Package 编译，不挂载在默认 TestPlan 中，仅在显式执行 `./scripts/test-stress-manual.sh` 时运行。
- **压测核心量化红线（手动验收参考标准）**：
  1. **FSEvents 写入风暴**：模拟 10 秒内 3,000 次仓库文件变更，采集进程平均 CPU < 5%，无队列积压崩溃；
  2. **排版求解压测**：随机组合 50 组高密度锁定锚点 + 候选项连续求解 1,000 次，单次 P99 耗时 < 5ms，锁定违规率 = 0%，重叠率 = 0%；
  3. **沙箱生命周期压测**：连续创建、刷新、销毁 200 个沙箱微组件并切换 HUD 100 次，结束 GC 后 WebView 内存增长 < 30MB；
  4. **数据库规模压测**：10 万条 `activity_events` 下查询近 7 天活跃项目 < 20ms，清理任务不阻塞主线程。

### 4.2 视觉验收测试基线规范
- 覆盖标准矩阵：**2 套主题（暗色/亮色） × 2 种典型壁纸背景（深色渐变/明亮风景） × 3 种分辨率（1440×900 / 1728×1117 / 2560×1440）**，外加「系统降低透明度（Reduced Transparency）」降级态专项快照。
- 验收核查重点：Liquid Glass 镜面高光描边无锯齿、暗/亮壁纸下主文本对比度清晰可读、内外同心圆角对齐、以及沙箱注入的 AI 微组件与内置 Schema 组件视觉融合一致。
- 所有视觉用例必须使用确定性时间与固定 Fixture 数据（关闭动画抖动与随机值），像素容差阈值统一由 `tests/visual/constants.ts` 管理。
- 禁止盲目覆盖基线：只有当 UI 变更为有意设计更新时，才可运行更新基线命令，并在提交中说明视觉变更点。

---

## 5. 提升代码质量的进阶企业级工程要求

除目录、注释与测试外，以下 10 项规范作为项目长期高质量演进的护城河：

### 5.1 契约优先开发（Contract-First）
- Native 与 Web 的全部 Bridge 请求/响应、事件 Payload、Schema 组件规格均在 `shared/` 以 JSON Schema 唯一定义。
- 任何协议改动必须同时通过 `tests/contract/` 的双端编解码一致性校验，彻底杜绝「Swift 改了字段名、前端静默拿 `undefined`」的跨端低级故障。

### 5.2 零妥协类型安全与并发安全
- **Swift**：开启 Swift 6 Strict Concurrency Checking；生产代码**禁止强制解包 `!`、`try!`、`as!`**（仅测试代码中的断言允许）；异步回调统一采用 `async/await` 与 `Actor` 隔离共享可变状态。
- **TypeScript**：开启 `strict: true`、`noUncheckedIndexedAccess: true`、`exactOptionalPropertyTypes: true`；**禁止 `any`** 与无校验的类型强转 `as`，跨边界输入（Bridge 返回、LLM JSON 输出）必须先经 Runtime Schema 校验（如 Zod）再进入业务层。

### 5.3 模块规模与复杂度红线（防面条代码）
- **单文件行数**：建议 ≤ 300 行，硬上限 450 行（超过必须按职责拆分子文件；自动生成的契约类型或静态 Fixture 除外）。
- **单函数行数**：建议 ≤ 35 行，硬上限 50 行；这与「函数内部禁止注释」相辅相成——小函数天然自解释。
- **控制流嵌套深度**：最大嵌套 ≤ 3 层，优先使用 Swift `guard let` 与 TS Early Return 扁平化逻辑。

### 5.4 依赖注入与 100% 确定性设计
- 凡涉及时间（`Date()`）、文件系统、Git 子进程、AppleScript、`lsof`、网络请求（Gemini/Ollama）、随机数或显示器尺寸的代码，**必须通过 Protocol / Interface 注入**，严禁在核心业务类内部直接硬编码单实例或系统全局调用。
- 这样任何核心业务（包括自动规划触发冷却、热度时间衰减、LLM 失败降级）都可在毫秒内完成 100% 可复现测试。

### 5.5 统一结构化日志、错误域与可观测性
- **禁用原生裸打印**：Swift 严禁 `print()`，统一使用 `os.Logger(subsystem: "com.smartdesktop.app", category: "<module>")`；TypeScript 严禁残留 `console.log`，统一走封装的 `canvasLogger`（可按级别上报到原生日志系统）。
- **统一错误码**：Swift 定义强类型 `SmartDesktopError` 枚举（附带机器可读错误码 `code` 与用户友好文案 `userMessage`），跨 Bridge 统一透传结构化错误对象，禁止吞异常（`try?` 静默忽略关键错误必须显式记录日志或降级处理）。
- **隐私脱敏红线**：任何日志、错误上报与诊断面板中，**严禁输出 API Key、完整文件内容、非白名单隐私域名或环境变量全量快照**。
- **内置诊断面板（Diagnostics）**：在设置页提供隐藏/开发者开关，可视化查看最近 Bridge 通信、各采集器状态、LLM 路由命中与延迟、LayoutSolver 决策日志，极大降低日常排障成本。

### 5.6 自动化静态门禁与规范自检脚本
- **Swift 工具链**：配置 `.swiftlint.yml` + `.swiftformat`，强制格式统一、禁止强制解包、禁止 `print`、行数告警。
- **TypeScript 工具链**：配置 `Biome`（或 `ESLint + Prettier`），强制严格类型、统一导入顺序、禁止跨层相对路径深钻（统一使用路径别名 `@bridge/*`、`@layout/*` 等）。
- **项目定制巡检脚本（`./scripts/check-standards.sh`）**：自动校验团队专属规范，包括：
  1. 每个源码文件是否包含合法的文件头一句功能注释；
  2. 函数/方法体内是否存在违规注释；
  3. 非 `Constants` 文件是否违规散落高风险魔法常量或越界 `import`（如 `SmartDesktopCore` 中出现 `import AppKit`）；
  4. 单文件行数是否触碰硬上限。

### 5.7 文件与标识符命名规范
- **Swift**：文件使用大驼峰 `UpperCamelCase.swift`；协议按能力命名（`SignalCollector`、`LLMProvider`）；实现类带角色后缀（`LayoutSolver`、`GeminiProvider`、`ProjectGitCollector`）；测试文件为 `<TargetName>Tests.swift`；模块常量统一为 `Constants.swift`。
- **TypeScript / React**：React 组件文件大驼峰 `WidgetCard.tsx`；纯逻辑/工具文件小驼峰 `hitRegionSync.ts`；Hook 以 `use` 开头 `useDesktopState.ts`；测试文件分别为 `*.test.ts`（单测/集成）、`*.e2e.spec.ts`（业务 E2E）、`*.visual.spec.ts`（视觉验收）、`*.stress.spec.ts`（手动压测）；模块常量统一为 `constants.ts`。

### 5.8 Git 协作、Commit 规范与 ADR 沉淀
- **Conventional Commits**：统一使用 `<type>(<scope>): <subject>` 格式，例如：
  - `feat(layout): enforce locked anchor constraints in layout solver`
  - `fix(window): restore click-through after exiting hud mode`
  - `test(visual): add dark and light glass theme baselines`
  - `docs(adr): record wkurlschemehandler decision for canvas hosting`
- **ADR（Architecture Decision Records）**：重大技术抉择（如选型变更、沙箱权限扩展、协议不兼容升级）必须在 `docs/adr/ADR-XXXX-title.md` 留档，避免后续开发或 Agent 反复推翻历史共识。
- **Pre-commit 极速防线**：仅运行「格式化校验 + Lint + `check-standards.sh` + 变更范围单测」，保证提交卡顿不超过 15 秒；完整集成/E2E/视觉验收交给 PR 合并前验证；压力测试永远保持独立手动触发。

### 5.9 前端视觉与 Apple Liquid Glass 实现规范
所有 `canvas/` 组件及 AI 生成的沙箱微组件必须严格遵循以下前端视觉纪律，保证整套桌面呈现原生级 Apple Liquid Glass 质感：
- **严禁硬编码实色背景与普通投影**：业务组件中禁止直接写死不透明十六进制背景（如 `#ffffff` / `#1c1c1e`）或杂乱 `box-shadow`，必须统一复用 `canvas/src/design-system/` 暴露的 `GlassSurface`、`GlassPill`、`GlassInset` 原语及 `--sd-glass-*` 语义 Token。
- **同心圆角纪律**：外层卡片与内部子卡片/按钮遵循同心圆角关系（`innerRadius = max(8px, outerRadius - innerPadding)`），操作标签与悬浮提示条统一采用全圆角胶囊（`9999px`）。
- **原生字体与等宽数字**：正文使用 `-apple-system, BlinkMacSystemFont, "SF Pro Text", sans-serif`；端口、Git 分支、路径与统计数字使用 `"SF Mono", ui-monospace, monospace` 并强制开启 `font-variant-numeric: tabular-nums` 防止实时刷新时数字抖动。
- **GPU 合成性能约束**：严禁在已启用 `backdrop-filter` 的外层 Liquid Glass 卡片内无限嵌套多层高半径 `backdrop-filter`（避免多卡同时渲染时合成帧率下降）；内部子块使用轻量半透明 tint + 细腻高光分割线表现层次。
- **系统融合与无障碍降级**：必须响应原生推送的 `theme.updated`（深/浅外观、系统强调色、壁纸明暗度、`reducedTransparency` 与 `reducedMotion`），在开启「降低透明度」时自动切至高对比度磨砂实面，在「减弱动态效果」时关闭弹簧形变改用柔和透明度渐变。

### 5.10 完整数据流审查、反过度架构与单一边界校验铁律

以下三条反腐化铁律是 SmartDesktop 的核心工程纪律，所有架构设计、编码实现与代码评审均须逐项核查：

#### 1. 完整端到端数据流审查（Zero Broken Links, Zero Dead Fields）
任何新增或变更的功能，必须从头到尾画通并核查完整 7 步链路：**触发入口 → 采集/输入 → 共享契约（`shared/`） → 核心处理/存储 → Bridge 同步 → 画布渲染 → 用户反馈/状态回写**：
- **字段、类型、单位全程一致**：时间戳统一使用 Unix Epoch 毫秒整型（`TimestampMs`）；网格坐标统一以 0-based `GridRect` 传递；信号键名统一沿用 `SignalTopic` 原始值（如 `"projects.recent"`），禁止跨层无意义重命名或二次映射表。
- **零死字段、零幽灵状态**：不允许提前在 Schema、SQLite 或 Store 里埋入「当前没有任何消费者」的字段，也不允许产生「前端能触发但后端未定义 RPC / 后端能下发但前端未消费」的断链。

| 坏味道（禁止） | 正确做法（遵循） |
| :--- | :--- |
| 后端在 `StateSnapshot` 里把 `projects.recent` 改名为 `recentProjects`，前端 Store 再写一张映射表转回 `projects.recent` 供沙箱订阅 | `StateSnapshot.signals`、`signal.updated` 与 `capabilities.subscriptions` 全部统一使用 `"projects.recent"`，零中转转换 |
| `WidgetRecord` 同时存 `subscriptions` 和 `capabilities.subscriptions` 两份数组，改一处漏一处 | 唯一真源收敛为 `capabilities.subscriptions`，跨端、存储、渲染共用同一字段 |

#### 2. 杜绝过度架构（YAGNI）
严禁为假想的未来需求提前引入抽象层、空壳接口、多层 Manager/Service/Helper 透传套壳或无意义设计模式：
- **抽象准入门槛**：仅当满足以下二者之一时，才允许新增 Protocol / Interface / 抽象基类：
  1. **外部 I/O 与非确定性边界的依赖注入**（如 `ClockProtocol`、`FileSystemProtocol`、`ProcessRunnerProtocol`、网络传输），以保障单测确定性；
  2. **当前版本已真实存在 ≥ 2 个并行实现**（如 `GeminiProvider` 与 `LocalLLMProvider` 共用 `LLMProvider`）。
- **扁平直达**：若调用链路出现 `Controller → Service → Manager → Helper → Repository` 而中间层仅做原样参数转发，必须直接删除中间空壳层。
- **小组件模板方法基类 + 注册表模式**：前端内置小组件（当前已存在 ≥ 2 个真实模板实现）统一采用 `canvas/src/widgets/core/` 的「模板方法基类（`BaseWidgetTemplate`）+ 注册中心（`WidgetRegistry`）」设计模式——将通用外壳能力收口至 `BaseWidgetTemplate`，新增小组件只需单层继承 `BaseWidgetTemplate` 并在 `WidgetRegistry` 注册即可，实现零重复壳代码，同时严禁构造超过 1 层的无意义深层继承树。

| 坏味道（禁止） | 正确做法（遵循） |
| :--- | :--- |
| 只有一套 `LayoutSolver`，却额外新建 `LayoutStrategyFactory` + `AbstractLayoutPipeline` + `LayoutContextBuilder` | 直接编写纯值输入/输出的 `LayoutSolver.solve(grid:widgets:)`，清晰直观、零套壳 |
| 前端只有一个 Bridge 通道，却造 `TransportAdapter` → `RpcDispatcher` → `ChannelProxy` → `BridgeClient` 四层透传 | `canvas/src/bridge/` 仅保留单一 `BridgeClient`（按环境注入原生 WKWebView 或 Mock 传输实现） |

#### 3. 杜绝过度判断与重复校验（单一信任边界原则）
合法性校验**只在外部不可信输入进入系统的唯一信任边界执行一次**，转化为内部强类型模型（或经过校验的值类型）后，内部各层严禁对同一前置条件反复判断，也严禁为类型系统或前置契约已保证不可能发生的场景编写多余防御分支。

SmartDesktop 的 **4 个唯一外部信任边界**：
1. **Native Bridge 入口**（`SmartDesktopApp/Bridge/`）：校验 Web 发来的 RPC 参数与 `capabilities` 权限，解析为强类型 Swift 命令对象后传入内核。
2. **LLM 输出解析入口**（`SmartDesktopLLM/Prompts/`）：校验模型返回的 JSON Schema 与沙箱代码静态安全规则，合法后才构造 `WidgetRecord`。
3. **系统采集器 / SQLite 反序列化入口**（`SmartDesktopCollectors/`、`Storage/`）：清洗原始子进程输出与持久化数据为合法领域值。
4. **Web Bridge / Sandbox `postMessage` 入口**（`canvas/src/bridge/`、`widgets/sandbox/`）：在入口用 Runtime Schema 校验一次后写入强类型 Store，渲染组件直接消费强类型数据。

| 坏味道（禁止） | 正确做法（遵循） |
| :--- | :--- |
| `ActionGuard` 已校验 `url` 为合法 `https://` 并构造 `ValidatedHttpURL`，下游 `ChromeActionExecutor` 又重新写正则校验 `url.hasPrefix("http")` 和 `guard !url.isEmpty` | 在 `SmartDesktopActions/Guard/` 边界校验一次并返回强类型 `ValidatedHttpURL`，`ChromeActionExecutor` 直接接收并使用，零重复判断 |
| TypeScript 组件已接收强类型 `WidgetInstance`（`renderMode: "schema"`），内部还反复写 `if (!widget \|\| !widget.grid \|\| typeof widget.locked !== "boolean") return null` | 仅在 `canvas/src/bridge/` 入口校验一次入站快照；内部组件完全信任强类型契约，删除防御性空判断 |

---

## 6. AI Agent 标准开发作业流程（SOP）

所有进入本仓库的 AI Agent 必须先阅读根目录 [AGENTS.md](../AGENTS.md) 与团队协作规范 [05-team-and-workflow.md](./05-team-and-workflow.md)。非琐碎、跨层或功能开发任务**必须通过多角色分权协作完成**（主进程统筹派单不亲自落码，禁止单 Agent 一把梭导致上下文污染）。

各专职角色在承接对应子任务时，严格遵循以下 6 步作业流：

1. **按角色边界与索引定位**：对照 `.agents/roles/<role>.md` 确认自身 `owns` 与 `forbidden` 红线，再查本文档第 2 节「快速定位索引表」只读目标模块与对应 `Constants` 文件。
2. **契约先行与数据流核查**：涉及跨端数据或动作变更时，由 `smartdesktop-architect` 先更新 `shared/` 契约并完成完整 7 步端到端数据流核查，再派发 `smartdesktop-native-dev` 与 `smartdesktop-canvas-dev` 并行实现。
3. **严守红线编码**：
   - 新增常量先写入本模块唯一 `Constants` 文件并加行内注释；
   - 文件头写一句功能注释、类与函数写一句功能注释、**函数体内零注释**；
   - 严守模块单向依赖、单文件/单函数行数上限，以及 5.10 节反过度架构与单一边界校验铁律。
4. **开发自检后移交专职 QA**：开发角色完成实现后可做最小编译/单测自查，随后移交 `smartdesktop-qa` 专职编写/补齐对应层级的测试（单元 / 集成 / E2E / 视觉），开发角色不兼任最终验收，QA 严禁直接修改业务/基建/契约源码。
5. **QA 门禁验收（严格隔离压测）**：由 `smartdesktop-qa` 执行 `./scripts/check-standards.sh`、`./scripts/test-fast.sh`（涉及 UI/主流程追加 `./scripts/test-e2e-visual.sh`）；发现缺陷退回对应开发角色修复并复验；**严禁在日常流程中调用 `./scripts/test-stress-manual.sh`**。
6. **最小影响交付与团队清场**：确认 `git diff` 严格落在自身职责目录内、无残留调试打印与临时文件后汇报主进程；任务全部验收通过后由主进程完成 `TeamDelete` 清场并向用户汇报。
