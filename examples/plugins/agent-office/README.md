# AI Agent Office — SmartDesktop Rust + Liquid Glass Plugin

> 将本机运行的 AI Agent 会话实时映射为一座 **Apple Liquid Glass 现代建筑办公室**：每个任务是一间独立办公房间，每位主控 Agent 与 Subagent 都是坐在工位前实时敲代码、思考、喝咖啡或打卡完工的小人。  
> Visualizes live local AI Agent sessions as an **Apple Liquid Glass architectural office floorplan**: each task is a room interior, and each coordinator / subagent is an animated character working at a desk workstation.

---

## 1. 插件架构 / Plugin Architecture

```text
examples/plugins/agent-office/
├── manifest.json   # 插件清单、最小权限声明、双向指令与样本载荷
├── src/main.rs     # 零外部依赖 Rust 采集器（只读扫描本机 Agent 会话）
├── widget.html     # 隔离沙箱 Liquid Glass + SVG 动画办公室微组件
└── README.md       # 本文档
```

- **后端采集器 (`src/main.rs`)**：通过 `sd_plugin_sdk`（`rustc_single`）以 `2500ms` 间隔只读巡检本机 AI Agent 会话状态，汇总后推送至 `plugin.agent-office.rooms`，并响应前端的 `refresh_now` / `inspect_room` 双向指令。
- **前端微组件 (`widget.html`)**：运行在 SmartDesktop 严格隔离的 `iframe` 沙箱中，100% 复用注入的 `--sd-*` Liquid Glass 语义 Token（零嵌套 `backdrop-filter`、零外部资源、零溢出），自适应暗色 / 亮色外观、降低透明度与减弱动态效果。

---

## 2. 监控的本地数据源与权限 / Monitored Data Sources & Permissions

| 数据源 | 只读路径 / 来源 | 识别内容 |
| :--- | :--- | :--- |
| **Orca / Antigravity** (`orca`) | `~/Library/Application Support/orca`（`agy-sessions` 与只读进程元数据） | 主控任务房间、Subagent 工位、活跃状态与最近活动 |
| **Claude Code** (`claude`) | `~/.claude` | 本地项目会话、工具/思考状态与工作区路径 |
| **Codex** (`codex`) | `~/.codex` | 本地任务会话、运行状态与工作区路径 |

**最小权限声明 (`manifest.json`)**：
- `readSystemMetrics`: `true`
- `readFilesystemPaths`: `["~/.claude", "~/.codex", "~/Library/Application Support/orca"]`（仅只读，零写入）
- `networkLocalhost`: `false`（纯离线零网络）
- `spawnSubprocess`: `true`（只读查看本机进程活跃态）

---

## 3. 跨端数据与指令契约 / Cross-End Contract

### 订阅主题 / Subscribed Signal Topic
- **`plugin.agent-office.rooms`**（`window.SmartDesktop.subscribe('plugin.agent-office.rooms', ...)`）

| 顶层字段 (`camelCase`) | 类型 | 说明 |
| :--- | :--- | :--- |
| `rooms` | `Room[]` | 办公房间列表（每个房间含 `id`, `title`, `repo`, `source`, `status`, `workspace`, `updatedAgoSec`, `agents[]`） |
| `totalRooms` | `number` | 扫描到的总房间数 |
| `activeRooms` | `number` | `working` 或 `thinking` 状态的活跃房间数 |
| `totalAgents` | `number` | 全部房间内工位 Agent 总数 |
| `workingAgents` | `number` | 正在编码 (`working`) 的 Agent 数 |
| `sources` | `{ orca, claude, codex }` | 按数据源统计的房间分布 |
| `scannedAtMs` | `number` | 最近一次扫描的 Unix 毫秒时间戳 |

每个工位对象 (`agents[]`) 包含：`id`, `name`, `role`, `status` (`"working" | "thinking" | "idle" | "done"`), `activity`, `isSubagent`。

### 双向指令与安全动作 / Commands & Safe Action
- `window.SmartDesktop.plugin.invoke('refresh_now', {})` — 点击刷新按钮立即重扫并推送最新房间快照。
- `window.SmartDesktop.plugin.invoke('inspect_room', { roomId })` — 点击任意房间或工位，拉取房间详情并聚焦底部内联检查栏。
- `window.SmartDesktop.action('copy_text', { text })` — 在底部检查栏一键复制当前房间的工作区路径。

---

## 4. 视觉与交互特性 / Visual & Interactive Highlights

- **建筑感玻璃隔断房间**：内置 SVG 地板网格、按提供方微染的顶灯环境光（Orca 天蓝 / Claude 琥珀金 / Codex 翡翠绿）、底部推门弧线与角落绿植。
- **动态 1–6 工位排布**：按每个房间的 `agents.length` 自动排版，主控 Agent 配备双屏 + 金冠徽标，Subagent 配备单屏 + 角色色耳机。
- **四态 CSS 动画**：
  - `working`：双臂交替敲键盘 + 头部轻点 + 屏幕代码条闪烁 + 绿色工位灯呼吸；
  - `thinking`：轻柔摇摆 + 浮动 `•••` 思考气泡 + 柔和紫光屏幕；
  - `idle`：静息呼吸 + 桌面咖啡杯袅袅热气；
  - `done`：屏幕与侧边对勾完成徽章。
- **无障碍与零溢出**：支持 `All / Active` 过滤、多房间分页、`reducedTransparency` 实面高对比降级，以及 `prefers-reduced-motion` + `[data-reduced-motion="true"]` 实时停动效。

---

## 5. 在 SmartDesktop 中加载与验证 / Loading & Testing

1. **在 SmartDesktop 设置中导入插件**：打开 SmartDesktop 菜单栏设置 → **插件（Rust Plugins）** → 选择 `examples/plugins/agent-office` 目录并授权只读路径权限。
2. **添加桌面小组件**：推荐尺寸 `4×3`（2 列房间）或 `6×4` / `6×5`（3 列全景办公室）。
3. **验证交互与无障碍**：
   - 点击右上角刷新按钮触发 `refresh_now`；
   - 点击不同房间与工位小人触发 `inspect_room` 并在底部查看 Subagent 活动与切换标签；
   - 点击检查栏 `Copy` 按钮通过 `copy_text` 复制工作区路径；
   - 切换 macOS 浅色/深色外观、降低透明度与减弱动态效果，确认无文字截断与布局溢出。
