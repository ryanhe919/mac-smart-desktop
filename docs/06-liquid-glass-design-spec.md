# SmartDesktop Apple Liquid Glass 视觉与交互设计规格书

> **文档状态**：P0 定稿基线（前端/UIUX 1:1 落地 & QA 视觉验收单一事实源）  
> **数据契约**：[theme-tokens.schema.json](../shared/widget-schema/theme-tokens.schema.json)  
> **关联文档**：[01-product-design.md](./01-product-design.md) · [02-architecture.md](./02-architecture.md) · [03-code-structure-and-standards.md](./03-code-structure-and-standards.md)

---

## 0. 核心执行纪律

1. **零硬编码原则**：`canvas/` 所有业务组件及 AI 沙箱微组件严禁写死纯色背景（如 `#ffffff` / `#1c1c1e`）或自定义杂乱阴影，必须消费 `LiquidGlassTokenMap` 中的 19 个 `--sd-*` CSS 变量与 `canvas/src/design-system/` 暴露的三层原语（`GlassSurface` / `GlassPill` / `GlassInset`）。
2. **GPU 合成约束**：仅最外层玻璃容器（`GlassSurface`、`GlassPill`）与 HUD 背板允许使用 `backdrop-filter`；外层玻璃卡片内部的子块（`GlassInset`）严禁嵌套 `backdrop-filter`，统一用轻度半透明底色 + 细高光描边表达层次。
3. **无障碍一等公民**：实时响应原生 `theme.updated` 推送的 `reducedTransparency` 与 `reducedMotion`，严禁依赖纯透明或弹簧动画才能表达的状态。

---

## 1. 三层液态玻璃材质精确参数表

| 材质层级 | 前端原语 / 沙箱类名 | 典型应用场景 | 对应背景 Token |
| :--- | :--- | :--- | :--- |
| **Subtle Glass（静默桌面层）** | `GlassSurface(variant="subtle")` / `.sd-glass-card` | Desktop 态常驻小组件（活跃项目舱、端口雷达、上下文简报、收件浮岛、AI 沙箱默认外壳） | `--sd-glass-bg-subtle` |
| **Regular Liquid Glass（交互层）** | `GlassSurface(variant="regular")` / `.sd-glass-card--regular` | 悬浮激活/拖拽中卡片、历史收纳抽屉、右键上下文菜单、一句话微调浮层 | `--sd-glass-bg` |
| **Floating Pill Glass（控制层）** | `GlassPill` / `.sd-glass-pill` | HUD 态底部 Smart Prompt Bar、角落控制胶囊、拖拽自动锁定轻提示胶囊 | `--sd-glass-bg-elevated` |

### 1.1 暗色模式基准值（`appearance: "dark"`, `wallpaperTone: "dark"`, `wallpaperLuminance <= 0.35`, `reducedTransparency: false`）

| 参数项 | Subtle Glass | Regular Liquid Glass | Floating Pill Glass |
| :--- | :--- | :--- | :--- |
| **`backdrop-filter`** | `blur(20px) saturate(175%) brightness(0.92)` | `blur(24px) saturate(185%) brightness(0.92)` | `blur(32px) saturate(195%) brightness(0.94)` |
| **底色填充 (`rgba`)** | `rgba(20, 22, 26, 0.42)` | `rgba(24, 26, 31, 0.56)` | `rgba(28, 30, 36, 0.68)` |
| **基础描边 (`--sd-glass-specular-border`)** | `rgba(255, 255, 255, 0.18)` | `rgba(255, 255, 255, 0.24)` | `rgba(255, 255, 255, 0.30)` |
| **镜面高光描边渐变 (`135deg`, 1px)** | `rgba(255,255,255,0.34)` 0% → `rgba(255,255,255,0.10)` 42% → `rgba(255,255,255,0.16)` 100% | `rgba(255,255,255,0.44)` 0% → `rgba(255,255,255,0.12)` 42% → `rgba(255,255,255,0.20)` 100% | `rgba(255,255,255,0.54)` 0% → `rgba(255,255,255,0.16)` 45% → `rgba(255,255,255,0.24)` 100% |
| **内发光斜角 (`--sd-glass-inner-glow`)** | `inset 0 1px 0 0 rgba(255, 255, 255, 0.22), inset 0 -0.5px 0 0 rgba(255, 255, 255, 0.05)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.28), inset 0 -0.5px 0 0 rgba(255, 255, 255, 0.08)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.36), inset 0 -1px 0 0 rgba(0, 0, 0, 0.18)` |
| **多层环境投影 (`--sd-glass-shadow`)** | `0 8px 24px -4px rgba(0, 0, 0, 0.26), 0 1px 3px 0 rgba(0, 0, 0, 0.18)` | `0 16px 40px -6px rgba(0, 0, 0, 0.36), 0 2px 8px 0 rgba(0, 0, 0, 0.22)` | `0 20px 48px -8px rgba(0, 0, 0, 0.44), 0 4px 12px 0 rgba(0, 0, 0, 0.26)` |

### 1.2 亮色模式基准值（`appearance: "light"`, `wallpaperTone: "light"`, `wallpaperLuminance >= 0.65`, `reducedTransparency: false`）

> 亮色玻璃在极亮壁纸（如雪景/白云）上通过外阴影末段的 `0 0 0 0.5px` 冷灰微环保持清晰轮廓，避免边缘溶解。

| 参数项 | Subtle Glass | Regular Liquid Glass | Floating Pill Glass |
| :--- | :--- | :--- | :--- |
| **`backdrop-filter`** | `blur(20px) saturate(175%) brightness(1.04)` | `blur(24px) saturate(185%) brightness(1.04)` | `blur(32px) saturate(195%) brightness(1.05)` |
| **底色填充 (`rgba`)** | `rgba(252, 253, 255, 0.46)` | `rgba(252, 253, 255, 0.62)` | `rgba(254, 254, 255, 0.74)` |
| **基础描边 (`--sd-glass-specular-border`)** | `rgba(255, 255, 255, 0.62)` | `rgba(255, 255, 255, 0.72)` | `rgba(255, 255, 255, 0.82)` |
| **镜面高光描边渐变 (`135deg`, 1px)** | `rgba(255,255,255,0.86)` 0% → `rgba(255,255,255,0.36)` 45% → `rgba(15,23,42,0.12)` 100% | `rgba(255,255,255,0.92)` 0% → `rgba(255,255,255,0.44)` 45% → `rgba(15,23,42,0.14)` 100% | `rgba(255,255,255,0.96)` 0% → `rgba(255,255,255,0.54)` 45% → `rgba(15,23,42,0.16)` 100% |
| **内发光斜角 (`--sd-glass-inner-glow`)** | `inset 0 1px 0 0 rgba(255, 255, 255, 0.80), inset 0 -0.5px 0 0 rgba(15, 23, 42, 0.06)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.88), inset 0 -0.5px 0 0 rgba(15, 23, 42, 0.08)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.94), inset 0 -1px 0 0 rgba(15, 23, 42, 0.08)` |
| **多层环境投影 (`--sd-glass-shadow`)** | `0 8px 24px -4px rgba(15, 23, 42, 0.10), 0 1px 3px 0 rgba(15, 23, 42, 0.06), 0 0 0 0.5px rgba(15, 23, 42, 0.08)` | `0 16px 36px -6px rgba(15, 23, 42, 0.14), 0 2px 8px 0 rgba(15, 23, 42, 0.08), 0 0 0 0.5px rgba(15, 23, 42, 0.10)` | `0 20px 44px -8px rgba(15, 23, 42, 0.18), 0 4px 12px 0 rgba(15, 23, 42, 0.10), 0 0 0 0.5px rgba(15, 23, 42, 0.12)` |

### 1.3 降低透明度降级态（`reducedTransparency: true`）

> 此时三层材质统一关闭实时模糊（`backdrop-filter: none`，`--sd-glass-blur: 0px`，`--sd-glass-saturate: 100%`），忽略壁纸自适应透明增量，切换为 100% 不透明高对比度磨砂实面，彻底消除壁纸穿透干扰。

| 外观 | 材质层级 | 实面底色 | 描边 (`--sd-glass-specular-border`) | 内发光斜角 (`--sd-glass-inner-glow`) | 环境投影 (`--sd-glass-shadow`) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Dark** | Subtle | `#1C1C1F` | `rgba(255, 255, 255, 0.16)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.08)` | `0 8px 20px -4px rgba(0, 0, 0, 0.42), 0 1px 3px 0 rgba(0, 0, 0, 0.28)` |
| **Dark** | Regular | `#242428` | `rgba(255, 255, 255, 0.20)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.10)` | `0 14px 32px -6px rgba(0, 0, 0, 0.50), 0 2px 6px 0 rgba(0, 0, 0, 0.30)` |
| **Dark** | Floating Pill | `#2C2C32` | `rgba(255, 255, 255, 0.24)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.12)` | `0 18px 40px -8px rgba(0, 0, 0, 0.56), 0 4px 10px 0 rgba(0, 0, 0, 0.34)` |
| **Light** | Subtle | `#F5F5F7` | `rgba(15, 23, 42, 0.14)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.70)` | `0 6px 18px -4px rgba(15, 23, 42, 0.12), 0 1px 3px 0 rgba(15, 23, 42, 0.08)` |
| **Light** | Regular | `#FAFAFC` | `rgba(15, 23, 42, 0.16)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.85)` | `0 12px 28px -6px rgba(15, 23, 42, 0.16), 0 2px 6px 0 rgba(15, 23, 42, 0.10)` |
| **Light** | Floating Pill | `#FFFFFF` | `rgba(15, 23, 42, 0.20)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.95)` | `0 16px 36px -8px rgba(15, 23, 42, 0.20), 0 4px 10px 0 rgba(15, 23, 42, 0.12)` |

### 1.4 配套非模糊子容器与 HUD 背板规格

| 组件 | 暗色模式 | 亮色模式 | `reducedTransparency: true`（暗 / 亮） |
| :--- | :--- | :--- | :--- |
| **`GlassInset`（卡片内嵌子容器，禁 `backdrop-filter`）** | 底色 `rgba(255,255,255,0.055)`（Hover `0.095`），描边 `1px solid rgba(255,255,255,0.08)` | 底色 `rgba(15,23,42,0.045)`（Hover `0.08`），描边 `1px solid rgba(15,23,42,0.07)` | `#28282D` / `#EBECEF`（描边不变） |
| **HUD 全屏轻虚化背板（Quick Peek Scrim）** | `background: rgba(10,12,16,0.24); backdrop-filter: blur(10px) saturate(130%);` | `background: rgba(242,244,248,0.22); backdrop-filter: blur(10px) saturate(125%);` | `rgba(10,12,16,0.62)` / `rgba(242,244,248,0.68)`（`backdrop-filter: none`） |

### 1.5 Specular Rim 实现参考（Retina 防锯齿规范）

为保证 24px 大圆角与 9999px 胶囊的镜面斜角描边无锯齿、不断角，外层玻璃容器通过 `::before` 遮罩层叠加 1px 方向性渐变，同时以 `box-shadow: var(--sd-glass-inner-glow), var(--sd-glass-shadow)` 串联内外光影（`--sd-glass-inner-glow` 契约强制以 `inset ` 开头，确保串联永不失效）：

```css
.sd-glass-card::before {
  content: "";
  position: absolute;
  inset: 0;
  border-radius: inherit;
  padding: 1px;
  background: var(--sd-specular-gradient);
  -webkit-mask: linear-gradient(#fff 0 0) content-box, linear-gradient(#fff 0 0);
  -webkit-mask-composite: xor;
  mask-composite: exclude;
  pointer-events: none;
}
```

---

## 2. 深/浅壁纸自适应对比度策略

原生 `AppearanceMonitor` 推送的 `ThemeState` 包含 `wallpaperTone`（`dark` / `light` / `vibrant`）与 `wallpaperLuminance`（WCAG 相对亮度 `0.00–1.00`）。前端主题引擎在基准值上按以下确定性规则实时微调，保证全场景文本对比度严格 **≥ 4.5:1（WCAG AA）**。

### 2.1 壁纸分类采样建议口径（Native ↔ Canvas 对齐）

- `dark`：`wallpaperLuminance <= 0.35` 且平均彩度低/中（典型深色极简、夜景壁纸）；
- `light`：`wallpaperLuminance >= 0.65` 且平均彩度低/中（典型浅灰、云海、雪景壁纸）；
- `vibrant`：高彩度/高对比渐变壁纸（平均饱和度 `>= 0.45`，常见亮度区间 `0.20–0.75`，如 macOS 霓虹/日落壁纸），需抑制背景过饱和渗色并提高底色不透明度。

### 2.2 三档自适应微调规则表（`reducedTransparency == false` 时生效）

| 系统外观 | `wallpaperTone` | 底色不透明度增量 `Δalpha`（叠加至三层基准） | `backdrop brightness`（Subtle & Regular / Pill） | `backdrop saturate` 上限 | 额外边界微调 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Dark** | `dark` | `+0.00` | `0.92` / `0.94` | `175% / 185% / 195%` | 维持基准 |
| **Dark** | `vibrant` | `+0.12` | `0.80` / `0.82` | 封顶 `155%`（防止霓虹渗色） | 维持基准 |
| **Dark** | `light` | `+0.20` | `0.72` / `0.74` | 封顶 `160%` | Specular 描边透明度 `+0.04`，外投影追加 `0 0 0 0.5px rgba(0,0,0,0.24)` |
| **Light** | `light` | `+0.00` | `1.04` / `1.05` | `175% / 185% / 195%` | 维持基准 |
| **Light** | `vibrant` | `+0.16` | `1.10` / `1.10` | 封顶 `150%` | 维持基准 |
| **Light** | `dark` | `+0.26` | `1.16` / `1.16` | 封顶 `165%` | Specular 描边顶部高光 `-0.10`（避免黑底发白眩光） |

**连续亮度细调公式（`wallpaperLuminance` 平滑防跳变）**：
- **Dark Mode**：`extraAlpha = clamp((wallpaperLuminance - 0.35) * 0.10, 0, 0.06)`，仅在 `wallpaperTone != "light"` 时叠加；最终 `alpha = min(0.88, baseAlpha + Δalpha + extraAlpha)`。
- **Light Mode**：`extraAlpha = clamp((0.65 - wallpaperLuminance) * 0.10, 0, 0.06)`，仅在 `wallpaperTone != "dark"` 时叠加；最终 `alpha = min(0.92, baseAlpha + Δalpha + extraAlpha)`。

### 2.3 前景与语义色表（含最坏壁纸合成对比度核验）

| Token | 暗色模式值 | 亮色模式值 | 最坏壁纸合成后对比度（Subtle Glass 极限测算） | 使用规范 |
| :--- | :--- | :--- | :--- | :--- |
| `--sd-text-primary` | `rgba(255, 255, 255, 0.95)` | `rgba(15, 23, 42, 0.92)` | Dark **6.12:1** / Light **8.32:1**（远超 4.5:1） | 卡片标题、项目名、主要数值、正文 |
| `--sd-text-secondary` | `rgba(255, 255, 255, 0.78)` | `rgba(15, 23, 42, 0.68)` | Dark **4.76:1** / Light **4.75:1**（全场景 ≥ 4.5:1） | 提交摘要、路径、时间戳、次要说明 |
| `--sd-accent` | 同步 `ThemeState.accentColor`（默认 `#409CFF`） | 同步 `ThemeState.accentColor`（默认 `#0062CC`） | 常规背景 ≥ **4.66:1**（Dark） / **4.82:1**（Light） | 主交互按钮、焦点环、锁定微标、激活态；实心按钮内文字按强调色亮度自动选 `#FFFFFF`（`L <= 0.42`）或 `#0F172A`（`L > 0.42`） |
| `--sd-success` | `#32D74B` | `#157A34` | 常规背景 **6.89:1** / **4.52:1** | 本地服务运行中圆点、已同步状态 |
| `--sd-warning` | `#FFD60A` | `#9A5200` | 常规背景 **9.35:1** / **4.87:1** | Git 未提交变更计数、待推送提醒 |
| `--sd-danger` | `#FF6961` | `#C90016` | 常规背景 **4.68:1** / **4.99:1** | 服务异常、删除/破坏性确认操作 |

> **语义色在极端反色壁纸上的护栏**：当语义色以纯文字标签展示于透明玻璃上时，必须搭配 `color-mix(in srgb, var(--sd-<semantic>) 14%, transparent)` 胶囊底衬或采用「语义色 6px 状态圆点 + `--sd-text-primary` 文本」组合，确保任何壁纸下零模糊可读。

---

## 3. 同心圆角与间距体系

所有嵌套圆角严格遵守 Apple 同心几何公式：

$$R_{\text{inner}} = \max(8\text{px},\; R_{\text{outer}} - P_{\text{inner}})$$

### 3.1 同心圆角与内边距对应表

| 几何层级 | 组件对象 | 圆角值 / Token | 外侧容器内边距 `P` | 公式核验 |
| :--- | :--- | :--- | :--- | :--- |
| **Level 0（外层）** | 桌面小组件卡片、历史收纳抽屉、右键大面板 | `24px`（`--sd-radius-outer`） | 卡片文本区 `16px`；含内嵌子卡区 `10px` | 基准外圆角 |
| **Level 1（内嵌）** | `GlassInset` 项目子卡、端口分组块、收件文件项 | `14px`（`--sd-radius-inner`） | 距离外卡边缘 `10px`；子卡内部 `10px 12px` | `24px - 10px = 14px` |
| **Level 2（列表/项）** | 紧凑列表行、右键菜单项、卡片内输入框 | `8px` | 位于 `14px` 子卡内距 `6px`，或 `24px` 外卡内距 `16px` | `14px - 6px = 8px`（且 `24px - 16px = 8px`） |
| **Level 3（胶囊）** | `GlassPill`：Smart Prompt Bar、快捷动作按钮、状态标签、自动锁定轻提示 | `9999px`（`--sd-radius-pill`） | `sm` 标签 `2px 8px`（高 `20px`）；`md` 按钮 `6px 12px`（高 `28px`）；`lg` Prompt Bar `10px 16px`（高 `48px`） | 全胶囊几何 |

### 3.2 画布网格与交互热区间距

| 尺寸项 | 精确值 | 对应常量 / 说明 |
| :--- | :--- | :--- |
| 画布四周安全留白 | `24px` | 对齐 `SAFE_EDGE_PADDING_PX: 24`，自动扣除 Menu Bar 与 Dock 后的 `visibleFrame` 内边距 |
| 相邻小组件网格间距 | `14px` | 对齐 `GRID_GAP_PX: 14` |
| 卡片内区块垂直间距 | `10px`（列表项之间 `6px`，标题栏下边距 `10px`） | 兼顾高信息密度与视觉呼吸感 |
| 最小指针点击热区 | 卡片内图标按钮 `28×28px`；HUD 胶囊/主操作按钮 `32×32px` | 确保 macOS 指针快速点击零误触 |

---

## 4. 排版与图标规范

### 4.1 字体栈与抗锯齿渲染

- **`--sd-font-sans`**：`-apple-system, BlinkMacSystemFont, "SF Pro Text", "SF Pro Display", "Helvetica Neue", sans-serif`
- **`--sd-font-mono`**：`"SF Mono", ui-monospace, SFMono-Regular, Menlo, Monaco, monospace`
- **全局渲染属性**：`-webkit-font-smoothing: antialiased; text-rendering: optimizeLegibility;`

### 4.2 精炼字阶表（6 档语义字阶）

| 语义角色 | 字体族 | 字号 / 行高 | 字重 | 字距 (`letter-spacing`) | 典型场景 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Display Metric** | `--sd-font-sans`（SF Pro Display） | `24px / 28px` | `600` | `-0.025em` | 大号统计数字、倒计时主数字（必开 `tabular-nums`） |
| **Widget Title** | `--sd-font-sans` | `14px / 20px` | `600` | `-0.012em` | 卡片标题栏、历史抽屉标题 |
| **Body / Row Title** | `--sd-font-sans` | `13px / 18px` | `500`（行标题） / `400`（正文） | `-0.006em` | 项目名、上下文简报正文、Smart Prompt Bar 输入文本 |
| **Body Compact** | `--sd-font-sans` | `12px / 16px` | `400` | `0` | Commit 摘要、下载文件名、辅助描述 |
| **Mono Data** | `--sd-font-mono` | `12px / 16px` | `500` | `0` | Git 分支、`localhost:3000`、文件路径、变更数徽章（必开 `tabular-nums`） |
| **Micro Label** | `--sd-font-sans` | `11px / 14px` | `500` | `+0.01em`（全大写 `+0.04em`） | 更新时间戳、锁定角标、分类微标 |

### 4.3 `SF Mono` + `tabular-nums` 与截断规则

1. **强制启用 `font-variant-numeric: tabular-nums` 的场景**：Git 未提交/未推送计数（`+3`、`↑2`）、本机监听端口号（`:3000`、`:5173`）、文件大小、时间与倒计时、进度百分比——确保后台高频信号刷新时同列对齐零抖动。
2. **截断溢出规则**：项目名、Git 分支、端口进程名与下载文件名一律单行省略（`overflow: hidden; text-overflow: ellipsis; white-space: nowrap`）；`ContextBrief` 摘要在 `M` 尺寸限 `3` 行、`L` 尺寸限 `4` 行（`-webkit-line-clamp`），严禁文字撑破网格高度。

### 4.4 SF Symbols 风格图标规范

- **风格统一**：全部使用极简单色线性 SVG 图标，对齐 Apple SF Symbols Regular/Medium 视觉重量，`stroke-linecap="round"`，`stroke-linejoin="round"`，`fill="none"`（仅状态圆点与激活态实心锁芯可实填）。
- **三档尺寸与线宽**：

| 档位 | 画布尺寸 | 描边线宽 (`stroke-width`) | 适用场景 |
| :--- | :--- | :--- | :--- |
| `xs` | `12×12px` | `1.5px` | Git 分支图标、卡片右上角 🔒 锁定状态微标、外链小箭头 |
| `sm` | `14×14px` | `1.6px` | 卡片标题栏图标、行内快捷按钮（编辑器 / iTerm2 / Chrome / 复制 / 预览） |
| `md` | `16×16px` | `1.75px` | Smart Prompt Bar 输入/发送图标、历史抽屉控制图标（空态大图标为 `24×24px`，线宽 `1.5px`） |

- **图标着色**：默认态 `--sd-text-secondary`，Hover/激活态 `--sd-text-primary`，已锁定微标采用 `--sd-accent`。

---

## 5. 交互态与流体弹簧微动效参数

### 5.1 核心交互态视觉定义

| 交互态 | 触发场景 | 视觉变化规格 |
| :--- | :--- | :--- |
| **Hover（悬浮）** | 指针悬停卡片、子项或操作按钮 | 外卡 Specular 顶部高光透明度 `+0.08`；`GlassInset` 切至 Hover 底色；行内快捷动作组 `opacity: 0 → 1`（`120ms ease-out`） |
| **Active（按压）** | 按钮或可点击行按下瞬间 | `transform: scale(0.97)`（`80ms ease-out`），释放后回弹至 `1` |
| **Focus-Visible（键盘聚焦）** | 键盘 Tab 导航或 HUD 聚焦 Smart Prompt Bar | 常规元素 `outline: 2px solid var(--sd-accent); outline-offset: 2px;`；Prompt Bar 增加外光晕 `0 0 0 3px color-mix(in srgb, var(--sd-accent) 28%, transparent)` |
| **Dragging（拖拽中）** | 拖动桌面小组件调整位置 | 临时升级至 `Regular Liquid Glass` 材质 + `scale(1.02)` + 强悬浮投影；目标落位槽显示 `1.5px dashed color-mix(in srgb, var(--sd-accent) 55%, transparent)` 圆角 `24px` 占位框 |
| **Locked（🔒 已锁定）** | 用户手动锁定或拖拽自动锁定后 | 卡片右上角常驻 `12px` 锁定微标（`--sd-accent` 着色，不与标题重叠）；不额外加粗边框，保持桌面克制纯净 |

### 5.2 流体弹簧微动效精确参数表

> 性能硬约束：所有动效仅允许作用于 `transform` 与 `opacity`（GPU 合成层），严禁对 `backdrop-filter`、`width`/`height` 或 `box-shadow` 做逐帧关键帧动画。

| 动效场景 | 时长 | CSS 缓动曲线 | 等效弹簧参数 (`stiffness / damping / mass`) | 关键帧属性变化 |
| :--- | :--- | :--- | :--- | :--- |
| **HUD 浮现（Enter）** | `150ms` | `cubic-bezier(0.22, 1.08, 0.36, 1)` | `480 / 34 / 0.8` | Scrim `opacity: 0 → 1`；Prompt Bar `opacity: 0 → 1, translateY(10px) scale(0.97) → translateY(0) scale(1)` |
| **HUD 退场（Exit）** | `130ms` | `cubic-bezier(0.4, 0, 0.2, 1)` | 无过冲快收 | Scrim `opacity: 1 → 0`；Prompt Bar `opacity: 1 → 0, translateY(0) scale(1) → translateY(6px) scale(0.98)` |
| **组件落位入场（Mount）** | `260ms` | `cubic-bezier(0.2, 1.06, 0.32, 1)` | `340 / 28 / 1.0` | `opacity: 0 → 1, scale(0.94) → scale(1)` |
| **未锁定组件重排位移（Reflow）** | `300ms` | `cubic-bezier(0.22, 1, 0.36, 1)` | `300 / 30 / 1.0` | 仅 `transform: translate3d(Δx, Δy, 0) → translate3d(0, 0, 0)` |
| **组件淡出归档（Archive Exit）** | `200ms` | `cubic-bezier(0.4, 0, 1, 1)` | 无过冲收束 | `opacity: 1 → 0, transform: translateY(8px) scale(0.94)` |
| **拖拽自动锁定徽章 & 轻提示** | 落锁 `220ms`；提示入 `160ms` / 停留 `1800ms` / 出 `180ms` | 落锁 `cubic-bezier(0.18, 1.18, 0.32, 1)`；提示 `cubic-bezier(0.22, 1, 0.36, 1)` | 落锁 `420 / 24 / 0.8` | 锁定徽章 `scale(0.8) → scale(1)`；「已固定位置」胶囊 `translateY(6px) opacity: 0 → translateY(0) opacity: 1`（停留时长严格对齐 `DRAG_AUTO_LOCK_TOAST_MS: 1800`） |
| **AI 生成思考态微光（Shimmer）** | `1800ms` 周期循环 | `linear infinite` | N/A | 沿 `115deg` 斜向平移伪元素流光带：`linear-gradient(115deg, transparent 30%, color-mix(in srgb, var(--sd-accent) 22%, rgba(255,255,255,0.28)) 50%, transparent 70%)`，`translateX(-100%) → translateX(100%)` |

### 5.3 `reducedMotion == true` 无障碍降级规则

当 `ThemeState.reducedMotion === true` 或浏览器媒体查询 `@media (prefers-reduced-motion: reduce)` 成立时，强制执行：
1. **零位移与零弹簧缩放**：取消所有 `scale`、`translate` 与弹性过冲，组件重排直接瞬时定位。
2. **统一柔和淡入淡出**：HUD 浮现/退场、组件入场/归档、自动锁定轻提示全部改为纯 `opacity` 过渡，固定 `120ms linear`。
3. **关闭 AI 扫光动画**：停止思考态微光平移循环，改以静态高亮细描边（`border-color: color-mix(in srgb, var(--sd-accent) 55%, transparent)`）+ 明确文字状态（「思考中…」「生成中…」）指示进度。

---

## 6. `LiquidGlassTokenMap` 契约全表与沙箱注入规范

以下 19 项 CSS 变量与 [theme-tokens.schema.json](../shared/widget-schema/theme-tokens.schema.json) 严格一一对应，由前端主题引擎根据 `ThemeState` 实时计算并同步注入 Canvas `:root` 及所有沙箱微组件 `iframe`：

| CSS Token | 暗色基准值 (`wallpaperTone: "dark"`) | 亮色基准值 (`wallpaperTone: "light"`) | 降低透明度降级态（暗 / 亮） |
| :--- | :--- | :--- | :--- |
| `--sd-glass-bg` | `rgba(24, 26, 31, 0.56)` | `rgba(252, 253, 255, 0.62)` | `#242428` / `#FAFAFC` |
| `--sd-glass-bg-subtle` | `rgba(20, 22, 26, 0.42)` | `rgba(252, 253, 255, 0.46)` | `#1C1C1F` / `#F5F5F7` |
| `--sd-glass-bg-elevated` | `rgba(28, 30, 36, 0.68)` | `rgba(254, 254, 255, 0.74)` | `#2C2C32` / `#FFFFFF` |
| `--sd-glass-blur` | `24px` | `24px` | `0px` / `0px` |
| `--sd-glass-saturate` | `185%` | `185%` | `100%` / `100%` |
| `--sd-glass-specular-border` | `rgba(255, 255, 255, 0.24)` | `rgba(255, 255, 255, 0.72)` | `rgba(255, 255, 255, 0.20)` / `rgba(15, 23, 42, 0.16)` |
| `--sd-glass-inner-glow` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.28), inset 0 -0.5px 0 0 rgba(255, 255, 255, 0.08)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.88), inset 0 -0.5px 0 0 rgba(15, 23, 42, 0.08)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.10)` / `inset 0 1px 0 0 rgba(255, 255, 255, 0.85)` |
| `--sd-glass-shadow` | `0 16px 40px -6px rgba(0, 0, 0, 0.36), 0 2px 8px 0 rgba(0, 0, 0, 0.22)` | `0 16px 36px -6px rgba(15, 23, 42, 0.14), 0 2px 8px 0 rgba(15, 23, 42, 0.08), 0 0 0 0.5px rgba(15, 23, 42, 0.10)` | `0 14px 32px -6px rgba(0, 0, 0, 0.50), 0 2px 6px 0 rgba(0, 0, 0, 0.30)` / `0 12px 28px -6px rgba(15, 23, 42, 0.16), 0 2px 6px 0 rgba(15, 23, 42, 0.10)` |
| `--sd-text-primary` | `rgba(255, 255, 255, 0.95)` | `rgba(15, 23, 42, 0.92)` | 同左（暗 `#F2F2F5` 级别 / 亮 `#0F172A` 级别） |
| `--sd-text-secondary` | `rgba(255, 255, 255, 0.78)` | `rgba(15, 23, 42, 0.68)` | 同左 |
| `--sd-accent` | `#409CFF`（或原生 `accentColor`） | `#0062CC`（或原生 `accentColor`） | 同左 |
| `--sd-success` | `#32D74B` | `#157A34` | 同左 |
| `--sd-warning` | `#FFD60A` | `#9A5200` | 同左 |
| `--sd-danger` | `#FF6961` | `#C90016` | 同左 |
| `--sd-radius-outer` | `24px` | `24px` | `24px` / `24px` |
| `--sd-radius-inner` | `14px` | `14px` | `14px` / `14px` |
| `--sd-radius-pill` | `9999px` | `9999px` | `9999px` / `9999px` |
| `--sd-font-sans` | `-apple-system, BlinkMacSystemFont, "SF Pro Text", "SF Pro Display", "Helvetica Neue", sans-serif` | 同左 | 同左 |
| `--sd-font-mono` | `"SF Mono", ui-monospace, SFMono-Regular, Menlo, Monaco, monospace` | 同左 | 同左 |

**沙箱微组件视觉强约束（宿主自动注入 + LLM Prompt 约束）**：
- 沙箱 `iframe` 的 `html, body` 默认背景必须为 `transparent`，由外层宿主卡片提供 Liquid Glass 外壳，内部仅可使用 `.sd-glass-inset` / `.sd-glass-pill` 及上述 19 个 Token；
- 严禁沙箱微组件自带不透明白色/深灰网页卡片底框、自定义外链字体或未经 Token 映射的 `#000`/`#fff` 文本色。

---

## 7. 视觉验收红线清单（QA `tests/visual/` 核验标准）

QA 在 `tests/visual/` 执行截图回归与人工基线审阅时，需覆盖核心矩阵：**2 套外观（Dark / Light） × 3 类壁纸（Dark / Light / Vibrant） × 3 种分辨率（1440×900 / 1728×1117 / 2560×1440）** + **2 项无障碍降级态（`reducedTransparency` / `reducedMotion`）**，逐项核对以下 9 条红线（任意一条不通过即判定视觉验收失败）：

1. **[三层材质层级分明]** 同一画面出现桌面卡片（Subtle）、展开抽屉/菜单（Regular）与 Smart Prompt Bar（Floating Pill）时，通透度、底色浓度与投影深度呈清晰三阶递进，不出现平板半透明灰块。
2. **[镜面高光无锯齿]** Retina `@2x` 截图放大核验：24px 外圆角与 9999px 胶囊边缘的 1px Specular Rim 光滑连续无断点/锯齿；亮色模式配纯白/高光壁纸时，外轮廓 0.5px 冷灰界定环清晰可见、卡片边缘不「融化」。
3. **[全壁纸对比度 ≥ 4.5:1]** Dark/Light × Dark/Light/Vibrant 全部 6 组壁纸场景下，主文本与次文本经合成区域取色计算对比度均 **≥ 4.5:1**，且高饱和壁纸下文字无荧光渗色干扰。
4. **[同心圆角几何对齐]** 外层卡片 `24px`、内嵌子块 `14px`（边距 `10px`）、列表项 `8px`、胶囊 `9999px` 严格共圆心，四角内边距肉眼等距，无内圆角顶穿外圆角。
5. **[排版截断与等宽防抖]** Git 变更数、端口号、时间戳均渲染为 `SF Mono` + `tabular-nums`，数值从 `8` 刷新至 `88` 时相邻元素不水平跳动；超长项目名/分支名严格单行省略不换行、不溢出卡片边框。
6. **[沙箱微组件视觉融合]** 沙箱 `iframe` 渲染的自定义 AI 微组件与相邻内置 Schema 组件在底色、字体、高光边、圆角与暗/亮实时切换上完全同源，无异质白底块或切换滞后残留。
7. **[降低透明度降级达标]** `reducedTransparency: true` 时，DOM 计算样式中所有元素 `backdrop-filter` 均为 `none`，卡片底色为 100% 不透明高对比实面，深/浅模式对比度均 **≥ 6:1**。
8. **[减弱动效降级达标]** `reducedMotion: true` 时，HUD 浮现、组件落位、锁定提示无 `scale`/`translate` 弹性变化，AI 生成思考态无扫光动画（切换为静态强调色描边 + 文本状态）。
9. **[留白秩序与零嵌套模糊]** 三种分辨率下卡片无重叠、无裁切，四周留白 `24px`、间距 `14px`，锁定微标不遮挡卡片标题；DOM 巡检确认任意玻璃卡片内部子元素不存在嵌套 `backdrop-filter`。
