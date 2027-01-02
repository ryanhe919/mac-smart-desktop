# AI Agent Town — SmartDesktop Rust + Liquid Glass Plugin

> 将本机运行的 AI Agent 会话实时映射为一座 **2.5D Apple Liquid Glass AI Agent 小镇**：支持**小镇总览 ↔ 房间详情**双层浏览；每间办公室划分为 **Lead Office（主管办公区）/ Workstation Zone（工位协作区）/ Interactive Lounge（互动休闲区）** 三大功能区，并实时呈现工位动作类型、最近工具调用与 Agent 之间的消息/派单连线。  
> Visualizes live local AI Agent sessions as a **2.5D Apple Liquid Glass AI Agent Town** with **Town Overview ↔ Room Detail** navigation, three interior zones (**Lead Office**, **Workstation Zone**, **Interactive Lounge**), real-time action/tool badges, and live inter-agent interaction flows.

---

## 1. 插件架构 / Plugin Architecture

```text
examples/plugins/agent-office/
├── manifest.json   # 插件清单、最小权限声明、双向指令与 3 房间样本载荷
├── src/main.rs     # 纯 std + sd_plugin_sdk Rust 采集器（只读扫描 + 稳定排序 + 非阻塞 AI 命名）
├── widget.html     # 隔离沙箱 2.5D Liquid Glass Agent Town 微组件
└── README.md       # 本文档
```

- **后端采集器 (`src/main.rs`)**：通过 `sd_plugin_sdk`（`rustc_single`）以 `2500ms` 间隔只读巡检本机 Orca/Antigravity、Claude Code、Codex 会话；内置活跃房间与 Subagent **稳定排序** (`room_order` / `agent_order`)、Orca 元数据与只读 SQLite 名称索引 (`OrcaNameIndex`)、实时 `actionKind` / `tool` 推断、真实 `interactions[]` 提取，以及基于本机 `agy` CLI 的**非阻塞中文职位命名**（持久化缓存至 `ctx.kv_get`/`ctx.kv_set("ai_worker_names")`，并用 `[agent-town-namer]` 标记防自循环）。
- **前端微组件 (`widget.html`)**：运行在 SmartDesktop 严格隔离的 `iframe` 沙箱中，100% 复用注入的 `--sd-*` Liquid Glass 语义 Token（零嵌套 `backdrop-filter`、零外部资源、零溢出），自适应浅色/深色外观、降低透明度与减弱动态效果。

---

## 2. 监控的本地数据源与权限 / Monitored Data Sources & Permissions

| 数据源 | 只读路径 / 来源 | 识别内容 |
| :--- | :--- | :--- |
| **Orca / Antigravity** (`orca`) | `~/Library/Application Support/orca`（`agy-sessions`、只读 JSON/SQLite 元数据与 `orca agent list --json`） | 主控房间、Subagent 工位、工具调用、派单/`send_message` 互动边与语义职位名 |
| **Claude Code** (`claude`) | `~/.claude` | 本地项目会话、Subagent 文件、工具调用 (`Edit`/`Read` 等) 与协作关系 |
| **Codex** (`codex`) | `~/.codex` | 本地 `rollout-*.jsonl` 会话、工具调用 (`apply_patch` 等) 与完工状态 |

**最小权限声明 (`manifest.json`)**：
- `readSystemMetrics`: `true`
- `readFilesystemPaths`: `["~/.claude", "~/.codex", "~/Library/Application Support/orca"]`（仅只读，零写入）
- `networkLocalhost`: `false`（纯本地零外网）
- `spawnSubprocess`: `true`（只读调用 `orca`、`sqlite3 -readonly` 与非阻塞 `agy --sandbox --print` 职位命名）

---

## 3. 跨端数据与指令契约 / Cross-End Contract

### 订阅主题 / Subscribed Signal Topic
- **`plugin.agent-office.rooms`**（`window.SmartDesktop.subscribe('plugin.agent-office.rooms', ...)`）

| 顶层字段 (`camelCase`) | 类型 | 说明 |
| :--- | :--- | :--- |
| `rooms` | `Room[]` | 最多 8 间稳定排序的办公房间（含 `id`, `title`, `repo`, `source`, `status`, `workspace`, `updatedAgoSec`, `agents[]`, `interactions[]`） |
| `totalRooms` | `number` | 扫描到的总房间数 |
| `activeRooms` | `number` | `working` 或 `thinking` 状态的活跃房间数 |
| `totalAgents` | `number` | 全部房间内工位 Agent 总数 |
| `workingAgents` | `number` | 正在执行 (`working`) 的 Agent 数 |
| `sources` | `{ orca, claude, codex }` | 按数据源统计的房间分布 |
| `scannedAtMs` | `number` | 最近一次扫描的 Unix 毫秒时间戳 |

### 工位字段 (`rooms[].agents[]`，每房间最多 6 位)
| 字段 | 类型 | 说明 |
| :--- | :--- | :--- |
| `id` / `name` / `role` | `string` | 唯一标识、简洁中文职位名（如 `项目总控`、`后端开发`、`前端设计师`、`测试工程师`）与角色键 |
| `status` | `string` | `"working" \| "thinking" \| "idle" \| "done"` |
| `activity` | `string` | 最近活动摘要（截断 ≤ 48 字符） |
| `isSubagent` | `boolean` | 是否为子代理工位 |
| `actionKind` | `string` | 确定性动作类型：`"coding" \| "reading" \| "testing" \| "planning" \| "messaging" \| "reviewing" \| "idle" \| "done"` |
| `tool` | `string` | 最近调用的工具名（如 `"edit_file"`、`"run_command"`、`"invoke_subagent"`，≤ 24 字符，无则 `""`） |

### 互动连线字段 (`rooms[].interactions[]`，每房间最多 6 条)
| 字段 | 类型 | 说明 |
| :--- | :--- | :--- |
| `fromId` / `toId` | `string` | 发起与接收方工位 `id`（均保证存在于当前房间 `agents[]` 中） |
| `kind` | `string` | `"dispatch" \| "report" \| "message" \| "review"` |
| `label` | `string` | 简洁互动摘要（≤ 28 字符） |
| `ageSec` | `number` | 互动距今秒数 |

### 双向指令与安全动作 / Commands & Safe Action
- `window.SmartDesktop.plugin.invoke('refresh_now', {})` — 立即重扫并推送最新小镇房间快照。
- `window.SmartDesktop.plugin.invoke('inspect_room', { roomId })` — 查询指定房间完整详情（含 `agents[]` 与 `interactions[]`）。
- `window.SmartDesktop.action('copy_text', { text })` — 一键复制当前房间工作区路径。

---

## 4. 2.5D Agent Town 空间与交互设计 / Spatial & Interactive Design

- **小镇总览 ↔ 房间详情双视图导航**：在小镇总览中俯瞰各活跃项目房间与人员热力，点击任意房间即可平滑进入 2.5D 室内详情视图，查看工位状态、工具标签与实时通信连线，随时一键返回总览。
- **室内三区布局**：
  - **Lead Office（主管办公区）**：主控 Agent 坐镇双屏办公桌，负责统筹派单 (`dispatch`) 与接收汇报 (`report`)；
  - **Workstation Zone（工位协作区）**：活跃 Subagent 按 `actionKind` 呈现敲代码、阅读检索、跑测试、代码审查或方案规划动画与工具徽标；
  - **Interactive Lounge（互动休闲区）**：`idle` / `done` 状态的成员移步休闲区喝咖啡或打卡歇息，直观区分忙碌与待命人员。
- **非阻塞 AI 职位命名**：即时提供语义中文职位兜底（彻底杜绝 `Subagent 3a0defe3` 或 YAML Skill slug 误解析），并在后台线程通过 `agy --sandbox --print` 生成更贴合任务语境的中文职位名，结果经 KV 持久化复用且绝不阻塞主循环。

---

## 5. 在 SmartDesktop 中加载与验证 / Loading & Testing

1. **导入插件**：打开 SmartDesktop 设置 → **插件（Rust Plugins）** → 选择 `examples/plugins/agent-office` 目录并授权只读路径与只读子进程权限。
2. **添加小组件**：推荐 `4×3` 或 `6×4` / `6×5` 尺寸展示小镇总览与房间详情。
3. **验证交互与无障碍**：
   - 点击刷新按钮触发 `refresh_now`；
   - 点击房间切换小镇总览 ↔ 房间详情并触发 `inspect_room`；
   - 点击复制按钮通过 `copy_text` 复制工作区路径；
   - 切换浅色/深色外观、降低透明度与减弱动态效果，确认无文字截断与布局溢出。
