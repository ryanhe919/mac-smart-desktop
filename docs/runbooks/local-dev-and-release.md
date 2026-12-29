# SmartDesktop 本地研发、发布打包与运维排障手册

> 面向开发者与发布维护者的日常联调、独立打包、权限排障与手动压力测试操作指南。

---

## 1. 环境前置依赖

| 类别 | 依赖项 | 版本 / 说明 |
| :--- | :--- | :--- |
| 操作系统 | macOS | 最低 **macOS 14.0+**；**macOS 26+** 自动启用原生 `NSGlassEffectView` Liquid Glass 材质，旧版本自动回退 `NSVisualEffectView` |
| 原生工具链 | Swift | **Swift 6**（`swift-tools-version: 6.0`，需 Xcode 16+ 或配套 Command Line Tools） |
| 前端与脚本 | Node.js / pnpm / Python | **Node.js 24**、**pnpm 10+**、系统 `python3`（用于规范巡检与跨端共享契约校验） |
| 可选静态检查 | `swiftlint` / `swiftformat` | 通过 `brew install swiftlint swiftformat` 安装；未安装时 `./scripts/check-standards.sh` 会自动提示并跳过 |
| 可选 AI 通道 | `agy` / `codex` / `ollama` / Gemini | 零 API Key 即可运行：支持订阅 CLI（Antigravity `agy`、Codex `codex`）、本地离线模型（`ollama`，默认 `http://127.0.0.1:11434` 与 `qwen2.5-coder:7b`）及 Google AI Studio（Gemini） |

### 首次环境初始化

```bash
# 安装 Web 画布依赖（React 19 + Vite + Vitest + Biome + Playwright）
pnpm --dir canvas install

# 如需运行 E2E、视觉基线回归或手动 Web 压力测试，安装 Playwright Chromium 内核
pnpm --dir canvas exec playwright install chromium
```

---

## 2. 本地联调

### 2.1 全栈热更新联调（推荐）

```bash
./scripts/dev.sh
```

- 自动在 `http://127.0.0.1:5173` 启动 Canvas Vite 开发服务器；
- 向原生壳注入环境变量 `SMARTDESKTOP_DEV_URL=http://127.0.0.1:5173`，并执行 `swift run --package-path macos` 启动 Debug 原生应用；
- 按全局快捷键 `⌥Space`（可在设置中切换为 `⌃Space` / `⌥⇧Space` / `⌘⇧Space`）切换 **Desktop Mode ↔ HUD Mode**；按 `Ctrl+C` 退出脚本时会自动清理后台 Vite 进程。

### 2.2 浏览器独立 Mock 预览（纯前端开发）

```bash
pnpm --dir canvas dev
```

- 浏览器访问 `http://127.0.0.1:5173`；
- 未检测到 `window.webkit` 时，画布自动启用内置 Browser Mock Harness（基于 `shared/fixtures/` 确定性快照），支持独立调试 Apple Liquid Glass 视觉、Schema 组件、沙箱宿主与交互流程，无需启动 Swift 原生壳。

---

## 3. 独立发布打包与运行日志排查

### 3.1 打包独立自包含 `SmartDesktop.app`

```bash
./scripts/build-release.sh
```

打包流水线自动完成以下步骤并输出 `dist/SmartDesktop.app`：
1. 执行 `pnpm --dir canvas build`（TypeScript 严格类型校验 + Vite 生产构建至 `canvas/dist`）；
2. 执行 `swift build -c release --package-path macos` 编译原生 Release 二进制；
3. 组装标准 App Bundle：将可执行文件写入 `Contents/MacOS/SmartDesktop`，将画布静态资源完整内嵌至 `Contents/Resources/canvas/`（运行态通过 `smartdesktop://app/` 零端口自定义 Scheme 加载），并复制 `Info.plist`。

### 3.2 安装、启动与本地数据目录

```bash
# 直接试跑当前构建产物
open dist/SmartDesktop.app

# 安装至本机「应用程序」目录
cp -R dist/SmartDesktop.app /Applications/
```

- **菜单栏常驻**：应用配置 `LSUIElement = true`，不占用 Dock 图标；可通过右上角菜单栏图标呼出/关闭 HUD、隐藏/显示画布、暂停/恢复自动感知、打开设置或退出应用。
- **SQLite 数据文件**：`~/Library/Application Support/SmartDesktop/state.db`（WAL 模式，运行时伴随 `state.db-wal` / `state.db-shm` 临时文件）。

### 3.3 运行日志排查

生产 Swift 代码严禁裸 `print()`，统一通过 `os.Logger` 写入系统日志（子系统固定为 `com.smartdesktop.app`）：

```bash
# 回溯最近 15 分钟的运行日志（含 info 与 debug 级别）
/usr/bin/log show --predicate 'subsystem == "com.smartdesktop.app"' --last 15m --info --debug

# 实时跟踪当前运行的 SmartDesktop 日志流
/usr/bin/log stream --predicate 'subsystem == "com.smartdesktop.app"' --level debug
```

此外，可在应用设置窗口的「诊断」面板中实时查看采集器状态、近期脱敏 Bridge 消息、LLM 路由耗时与排版求解记录。

---

## 4. macOS 权限与隐私排障

| 权限 / 数据项 | 涉及模块与行为 | 常见排障与处理方式 |
| :--- | :--- | :--- |
| **工作区项目目录** | 默认自动扫描 `~/Documents/Projects`；支持在「设置 → 通用与感知 → 工作区项目目录」通过 `NSOpenPanel` 添加多个本地 Git 仓库目录 | 若项目状态不刷新，检查目录内是否存在 `.git`，并在「系统设置 → 隐私与安全性 → 文件与文件夹」确认已授权 |
| **`~/Downloads` 与桌面截图** | `InboxCollector` 监听 `~/Downloads` 与系统截图目录（默认 `~/Desktop`，自动读取 `com.apple.screencapture` 的 `location` 配置） | 首次访问触发 macOS 弹窗时请选择允许；若曾误拒，在「隐私与安全性 → 文件与文件夹」中为 SmartDesktop 勾选「下载文件夹」与「桌面文件夹」 |
| **iTerm2 / Chrome 自动化（可选）** | `ITerm2Collector` 与 `ChromeCollector` 默认关闭，仅在用户手动开启时通过 AppleScript 读取只读会话/标签；`Info.plist` 已声明 `NSAppleEventsUsageDescription` | 首次开启将弹出 Automation 授权框；若曾拒绝，前往「系统设置 → 隐私与安全性 → 自动化」重新勾选，或执行 `tccutil reset AppleEvents com.smartdesktop.app` 重置后重新授权 |
| **Keychain API Key 存储与清理** | Google AI Studio API Key 通过 macOS `Security` 框架加密存登录钥匙串（Service：`com.smartdesktop.app.llm`，Account：`google_ai_studio_api_key`），绝不落盘明文、绝不下发 WebView | 优先在「设置 → AI 模型」点击「清除」；亦可用命令行清理（见下方命令） |

### Keychain API Key 命令行核查与清理

```bash
# 检查钥匙串中是否存在已保存的 Gemini API Key（仅验证条目存在性）
security find-generic-password -s "com.smartdesktop.app.llm" -a "google_ai_studio_api_key" >/dev/null && echo "已配置" || echo "未配置"

# 从 macOS 登录钥匙串彻底删除已保存的 Gemini API Key
security delete-generic-password -s "com.smartdesktop.app.llm" -a "google_ai_studio_api_key"
```

### 隐私与沙箱安全边界
- 外发至任何 LLM 通道的上下文均先经 `PrivacyRedactor` 脱敏（用户主目录替换为 `~`、掩码 API Key / Bearer Token / 密码赋值及银行与密码管理器隐私域名黑名单）；
- 所有 AI 生成的沙箱微组件均运行在 `sandbox="allow-scripts"` 与 `default-src 'none'; connect-src 'none'` 断网 `iframe` 中，并经静态安全审计器拦截危险 API 与未声明能力调用。

---

## 5. 五层测试与手动压力测试隔离规范

### 5.1 日常开发与发布门禁命令

| 门禁命令 | 覆盖范围 | 适用时机 |
| :--- | :--- | :--- |
| `./scripts/check-standards.sh` | 四条注释/常量规范、单文件行数上限、跨层 `import` 禁令、压测隔离守卫、SwiftLint/SwiftFormat/Biome | 每次改码后必跑 |
| `./scripts/test-fast.sh` | 规范巡检 + `tests/contract/` 共享 Schema/Fixture 契约校验 + Swift 单测/集成测试 + Canvas Vitest 测试 | 日常迭代与提交前必跑 |
| `./scripts/test-e2e-visual.sh` | Playwright 业务全链路 E2E + Apple Liquid Glass 多分辨率视觉基线回归（独立端口 `5175`，配置：`canvas/playwright.config.ts`） | 涉及 UI、交互、Bridge 或发布前必跑 |

> 如视觉变更已确认符合设计预期，可按需运行 `./scripts/test-e2e-visual.sh --update-snapshots` 更新视觉基线并逐张人工复核。

### 5.2 手动压力测试物理隔离红线

压力测试套件执行高并发 FSEvents 写入风暴、1,000 次高密度排版求解、10 万行 SQLite 吞吐与 200 轮沙箱高频创建/销毁内存测算，**严格实行物理与流程双重隔离**：

- **独立 Swift 压测包**：`tests/stress/swift/Package.swift`（`SmartDesktopStress`）通过本地路径依赖 `../../../macos`，绝不混入 `macos/Package.swift`；
- **独立 Web 压测配置**：`tests/stress/web/playwright.stress.config.ts` 使用独立 Vite 端口 `5176`，并为 Chromium 启用 `--js-flags=--expose-gc` 供脚本主动触发 GC 测量堆净增，绝不被 `canvas/playwright.config.ts` 加载；
- **自动化隔离守卫**：`./scripts/check-standards.sh` 强制拦截 `test-fast.sh`、`test-e2e-visual.sh`、`check-standards.sh` 与 `.github/workflows/ci.yml` 中任何触发压力测试的引用，并确保 `.github/workflows/stress-manual.yml` 仅允许 `workflow_dispatch` 手动触发。

### 5.3 如何安全手动执行压力测试

**方式一：本机交互确认执行（推荐）**

```bash
./scripts/test-stress-manual.sh
# 按提示输入精确口令 YES 后开始执行 Swift 与 Web 隔离压测
```

**方式二：本机显式参数确认执行**

```bash
./scripts/test-stress-manual.sh --yes
```

**方式三：GitHub Actions 手动触发**
1. 打开仓库 **Actions** 页面，选择工作流 **Stress Tests (Manual Only)**（对应 `.github/workflows/stress-manual.yml`）；
2. 点击 **Run workflow**，填写本次触发原因（`reason`）后手动启动，等待 `macos-15` Runner 输出指标结果。
