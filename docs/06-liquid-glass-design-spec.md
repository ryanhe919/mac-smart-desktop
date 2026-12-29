# SmartDesktop Apple Liquid Glass 视觉与交互设计规格书

> **文档状态**：M0 真机体验迭代定稿（双层原生融合 + 浮层 Web 磨砂遮蔽层 + Apple Tinted Liquid Glass 彩色模块色板 + 悬浮微光缩放与 Apple 原生小组件骨架基线，前端 / 原生 1:1 落地 & QA 视觉验收单一事实源）  
> **数据契约**：[theme-tokens.schema.json](../shared/widget-schema/theme-tokens.schema.json)（19 项 `--sd-*` 字段名与类型完全向后兼容）  
> **关联文档**：[01-product-design.md](./01-product-design.md) · [02-architecture.md](./02-architecture.md) · [03-code-structure-and-standards.md](./03-code-structure-and-standards.md)

---

## 0. 核心执行纪律

1. **双层原生融合分层原则（底层透明折射 + 浮层 Web 磨砂遮蔽）**：
   - **桌面底层卡片（`.sd-glass-subtle`）**：在真机 macOS 26+（`native` 模式，`reducedTransparency == false`）下因桌面网格互不重叠且下方仅为桌面壁纸，继续严格保持 `background: transparent; backdrop-filter: none; box-shadow: none`，由底层原生 **`NSGlassEffectView(.clear)`** 独立承担真实硬件折射与壁纸模糊，零双重发闷；严禁在桌面底层小组件上叠加「原生玻璃 + CSS 乳白底」。
   - **叠加于小组件之上的浮层表面（Web Frosted Occlusion Shield）**：由于双层窗口架构中原生 `NSGlassEffectView` 位于 `WKWebView` 底层，仅能折射与模糊窗口背后的桌面壁纸、**无法模糊或遮蔽 `WKWebView` 内部浮层下方的小组件 DOM 与沙箱 `<iframe>` 文本**，因此凡叠加于小组件之上的浮层表面（右键上下文菜单 `.sd-context-menu`、历史收纳抽屉 `.sd-history-drawer`、顶/底顶层悬浮胶囊 `.sd-glass-pill` 及拖拽提升态 `.sd-glass-regular`）在真机 `native` 模式（`reducedTransparency == false`）下，底层继续复用 `NSGlassEffectView(.regular)` 折射壁纸，同时在 Web 层保留**高可读磨砂遮蔽层（Web Frosted Occlusion Shield）**：主动开启 `backdrop-filter: blur(28px) saturate(185%)` 模糊其下方 `WKWebView` 内的小组件 DOM / 沙箱 `<iframe>` 文本，叠加高通透克制的半透明磨砂底衬与轻量悬浮投影（并关闭 `text-shadow` 以保持原生菜单字迹锐利），彻底阻断底层小组件文字透出与混叠。
   - **浏览器 / Playwright 视觉验收模式（`mock` 模式）及 macOS < 26 降级态**：桌面底层小组件使用**高通透清玻璃 CSS 拟真**，显著压低浅色白雾不透明度让壁纸纹理清晰透出；右键菜单、历史抽屉、拖拽提升卡与顶层悬浮胶囊同步启用高可读磨砂遮蔽层，确保跨模式视觉一致与零文字穿透。
2. **桌面极度纯净与无冗余骨架原则**：
   - **桌面常态严禁出现任何调试状态条、遥测胶囊或模式指示栏**（如 `桌面态 · 亮色 · L 0.16 · 刷新信号`），所有遥测与运维控制统一收敛至菜单栏设置窗口；
   - **严禁窗口式标题栏、网格坐标文字与常态裸露锁图标**，取消整块包裹内容的厚重灰色 `GlassInset` 大方框，让核心内容直接通透浮现在液态玻璃之上。
3. **零硬编码与单层模糊红线**：`canvas/` 所有组件及 AI 沙箱微组件严禁写死纯色背景（如 `#ffffff` / `#1c1c1e`）或杂乱阴影，统一消费 `LiquidGlassTokenMap` 的 19 个 `--sd-*` 变量与 `canvas/src/design-system/` 原语；任何玻璃卡片或悬浮胶囊内部严禁嵌套 `backdrop-filter`。
4. **无障碍一等公民**：实时响应原生 `theme.updated` 推送的 `reducedTransparency` 与 `reducedMotion`，关闭透明与弹簧缩放时保证高对比清晰可读（≥ 6:1）。

---

## 1. 双层原生融合渲染与三层液态玻璃材质规范

### 1.1 双模式渲染分工对照表（`native` 真机融合 vs `mock` 清玻璃拟真）

画布根节点通过 `data-render-surface="native" | "mock"` 区分渲染通道（当系统处于 macOS 26+ 且原生玻璃背板已挂载、且 `reducedTransparency == false` 时启用 `native`；浏览器/Playwright 验收、macOS < 26 降级或尚未挂载背板时启用 `mock`）：

| 表面角色 | 真机 macOS 26+ 原生底层 (`NSGlassEffectView`) | Web 画布 `native` 模式 (`data-render-surface="native"`) | 浏览器 / Playwright `mock` 模式 & macOS < 26 降级 |
| :--- | :--- | :--- | :--- |
| **桌面常态小组件**<br>(`Subtle Glass` / `.sd-glass-subtle`) | `NSGlassEffectView(style: .clear)`<br>`cornerRadius = 22px`，按模块可选挂载极低透 `tintColor`（`alpha 0.10(Light) / 0.14(Dark)`，见 §1.7），由系统直接完成硬件折射与壁纸透光；常态悬浮 `isHovered: true` 时同步以 `200ms` 居中放大 `1.02×` | `background: transparent`<br>`backdrop-filter: none`<br>`box-shadow: none`<br>仅保留极轻 1px 高光描边 + 高对比文字/彩色图标 + 极轻光学防淹没 `text-shadow`；常态悬浮围绕中心平滑缩放 `scale(1.02)` | 高通透清玻璃 CSS 拟真（亮色浅壁纸 `alpha = 0.16`，暗色深壁纸 `alpha = 0.28`），按 §1.7 叠加克制 `145deg` 模块语义微染渐变，圆角 `22px` |
| **右键上下文菜单**<br>(`Regular Liquid Glass` / `.sd-context-menu`) | `NSGlassEffectView(style: .regular)`<br>`cornerRadius = 14px`，跟随菜单弹出坐标同步挂载与销毁（仅折射桌面壁纸） | **高可读菜单磨砂遮蔽层**（`reducedTransparency == false`）：<br>`backdrop-filter: blur(28px) saturate(185%)`<br>Light：`rgba(246, 247, 251, 0.84)` / Dark：`rgba(30, 32, 40, 0.84)`<br>保留镜面描边、内发光斜角与多层环境投影（`var(--sd-glass-inner-glow), var(--sd-glass-shadow)`），`text-shadow: none` + 强调色菜单项高亮；<br>`reducedTransparency == true` 降级为 100% 不透明实面（Light `#FAFAFC` / Dark `#242428`）且 `backdrop-filter: none` | **与 `native` 双模式统一**采用高可读菜单磨砂遮蔽层（`reducedTransparency == false`）：`backdrop-filter: blur(28px) saturate(185%)`，Light `rgba(246, 247, 251, 0.84)` / Dark `rgba(30, 32, 40, 0.84)`，圆角 `14px`，保留镜面描边、内发光与多层环境投影、`text-shadow: none`；`reducedTransparency == true` 降级为 Light `#FAFAFC` / Dark `#242428` 且 `backdrop-filter: none` |
| **历史收纳抽屉 / 编辑态拖拽提升小组件**<br>(`Regular Liquid Glass` / `.sd-history-drawer` & 拖拽态 `.sd-glass-regular.sd-widget-dragging`) | `NSGlassEffectView(style: .regular)`<br>`cornerRadius = 22px`（历史抽屉展开时同步挂载与销毁；拖拽小组件实时由 `.clear` 切至 `.regular` 并逐帧同步坐标，松手恢复 `.clear`） | **浮层面板磨砂遮蔽层**（`reducedTransparency == false`）：<br>`backdrop-filter: blur(28px) saturate(185%)`<br>Light：`rgba(246, 247, 251, 0.78)` / Dark：`rgba(28, 30, 38, 0.78)`<br>保留镜面描边、内发光斜角与多层悬浮投影（`var(--sd-glass-inner-glow), var(--sd-glass-shadow)`），`text-shadow: none`；<br>拖拽提升态 `.sd-glass-regular` 同步采用该磨砂遮蔽层并叠加编辑态强调微光轮廓（见第 5.3 节），防止拖过其他卡片/沙箱 `<iframe>` 时文字混叠，松手即恢复 `.sd-glass-subtle` 透明融合 | 历史抽屉与 `native` **双模式统一**采用同等浮层面板磨砂遮蔽层（`backdrop-filter: blur(28px) saturate(185%)`，Light `rgba(246, 247, 251, 0.78)` / Dark `rgba(28, 30, 38, 0.78)`，圆角 `22px`，保留内发光与悬浮投影、`text-shadow: none`）；拖拽提升态 `.sd-glass-regular.sd-widget-dragging` 同步升级至该浮层磨砂遮蔽层，松手恢复 `.sd-glass-subtle` 清玻璃；`reducedTransparency == true` 降级为 Light `#FAFAFC` / Dark `#242428` 且 `backdrop-filter: none` |
| **顶层悬浮胶囊（编辑「完成」胶囊 / Smart Prompt Bar / 状态胶囊 / 轻提示 / 建议芯片）**<br>(`Floating Pill Glass` / 顶层 `.sd-glass-pill`：`.sd-edit-done-pill` · `.sd-prompt-bar` · `.sd-prompt-status-pill` · `.sd-floating-toast` · `.sd-prompt-suggestion-chip`) | `NSGlassEffectView(style: .regular)`<br>`cornerRadius = height / 2`（全胶囊圆角） | **顶层胶囊磨砂遮蔽层**（`reducedTransparency == false`）：<br>`backdrop-filter: blur(28px) saturate(185%)`<br>Light：`rgba(248, 249, 253, 0.76)` / Dark：`rgba(30, 32, 40, 0.76)`<br>保留镜面描边、胶囊内发光与多层悬浮投影（`var(--sd-glass-inner-glow), var(--sd-glass-shadow)`），`text-shadow: none`；<br>**严守单层模糊红线**：嵌套在 `.sd-glass-card` 或 `.sd-glass-pill` 内部的次级 `.sd-glass-pill` 强制 `backdrop-filter: none; box-shadow: none` | 叠加于画布/小组件之上的顶层悬浮胶囊**同步采用**高可读胶囊磨砂遮蔽层（`backdrop-filter: blur(28px) saturate(185%)`，Light `rgba(248, 249, 253, 0.76)` / Dark `rgba(30, 32, 40, 0.76)`，圆角 `9999px`，保留胶囊内发光与悬浮投影、`text-shadow: none`）；`reducedTransparency == true` 降级为 Light `#FFFFFF` / Dark `#2C2C32` 且 `backdrop-filter: none`；嵌套次级 `.sd-glass-pill` 同左强制 `backdrop-filter: none; box-shadow: none` |
| **HUD 全屏轻虚化背板 (`Quick Peek Scrim`)** | 不单独创建 `NSGlassEffectView`，由 Web HUD 背板层统一承载 | 保持轻微半透明虚化背板（表 1.5），聚焦 HUD 浮层 | 同左（表 1.5） |

**原生 ↔ Web 融合同步硬约束**：
1. **1pt 坐标、微染色、悬浮态与圆角精确对齐**：原生侧玻璃背板池依据画布通过 `canvas.updateHitRegions` 上报的活跃玻璃表面矩形（`id`、未缩放基础 `x/y/width/height`、`cornerRadius: 22 | 14 | pill`、`glassStyle: clear | regular`、可选 6 位 Hex `tintColor` 及桌面悬浮标识 `isHovered`）实时对齐 `NSGlassEffectView` frame；拖拽与缩放期间逐帧同步（延迟 ≤ 1 帧，零错位、零残影）；桌面常态悬浮上报 `isHovered: true` 时，Web 仅上报**未缩放基准布局热区**，原生 `NSGlassEffectView` 与 Web 卡片各自以同等 `200ms` 围绕中心平滑缩放 `1.02×`，避免热区抖动与双重叠加放大。
2. **macOS < 26 兜底策略**：系统低于 macOS 26 无 `NSGlassEffectView` API 时，优先自动降级为 `mock` 高通透清玻璃 CSS 拟真（或原生 `NSVisualEffectView(.hudWindow / .popover, blendingMode: .behindWindow)` 配合 Web 透明模式），确保任何受支持 macOS 版本均无「裸字无底」断层。
3. **`native` 模式 Web 极轻高光描边与光学文字阴影精确值**（仅在 `data-render-surface="native"` 且 `reducedTransparency == false` 时生效）：

| 外观 | 极轻 1px 高光描边渐变 (`135deg`) | 光学防淹没 `text-shadow`（仅作用于 `.sd-glass-subtle` 透明桌面小组件直接文本，防复杂摄影壁纸吞字；启用 Web 磨砂遮蔽层的菜单/抽屉/拖拽提升卡/顶层胶囊统一 `text-shadow: none`） |
| :--- | :--- | :--- |
| **Dark** | 小组件：`rgba(255,255,255,0.22)` 0% → `rgba(255,255,255,0.06)` 45% → `rgba(255,255,255,0.10)` 100%<br>菜单/胶囊：`rgba(255,255,255,0.28)` 0% → `rgba(255,255,255,0.08)` 45% → `rgba(255,255,255,0.14)` 100% | `0 1px 2px rgba(0, 0, 0, 0.24)` |
| **Light** | 小组件：`rgba(255,255,255,0.52)` 0% → `rgba(255,255,255,0.16)` 45% → `rgba(15,23,42,0.08)` 100%<br>菜单/胶囊：`rgba(255,255,255,0.62)` 0% → `rgba(255,255,255,0.22)` 45% → `rgba(15,23,42,0.10)` 100% | `0 0.5px 1px rgba(255, 255, 255, 0.36)` |

---

### 1.2 `mock` 清玻璃暗色模式基准值（`appearance: "dark"`, `wallpaperTone: "dark"`, `wallpaperLuminance <= 0.22`, `reducedTransparency: false`）

| 参数项 | Subtle Glass（桌面小组件） | Regular Liquid Glass（菜单/抽屉/编辑提升） | Floating Pill Glass（完成胶囊/HUD Prompt Bar） |
| :--- | :--- | :--- | :--- |
| **`backdrop-filter`** | `blur(20px) saturate(175%) brightness(0.84)` | `blur(24px) saturate(185%) brightness(0.84)` | `blur(32px) saturate(195%) brightness(0.86)` |
| **底色填充 (`rgba`)** | `rgba(18, 20, 26, 0.28)` | `rgba(22, 24, 30, 0.46)` | `rgba(26, 28, 36, 0.58)` |
| **基础描边 (`--sd-glass-specular-border`)** | `rgba(255, 255, 255, 0.18)` | `rgba(255, 255, 255, 0.24)` | `rgba(255, 255, 255, 0.30)` |
| **镜面高光描边渐变 (`135deg`, 1px)** | `rgba(255,255,255,0.34)` 0% → `rgba(255,255,255,0.10)` 42% → `rgba(255,255,255,0.16)` 100% | `rgba(255,255,255,0.44)` 0% → `rgba(255,255,255,0.12)` 42% → `rgba(255,255,255,0.20)` 100% | `rgba(255,255,255,0.54)` 0% → `rgba(255,255,255,0.16)` 45% → `rgba(255,255,255,0.24)` 100% |
| **内发光斜角 (`--sd-glass-inner-glow`)** | `inset 0 1px 0 0 rgba(255, 255, 255, 0.22), inset 0 -0.5px 0 0 rgba(255, 255, 255, 0.05)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.28), inset 0 -0.5px 0 0 rgba(255, 255, 255, 0.08)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.36), inset 0 -1px 0 0 rgba(0, 0, 0, 0.18)` |
| **多层环境投影 (`--sd-glass-shadow`)** | `0 8px 24px -4px rgba(0, 0, 0, 0.22), 0 1px 3px 0 rgba(0, 0, 0, 0.14)` | `0 16px 40px -6px rgba(0, 0, 0, 0.34), 0 2px 8px 0 rgba(0, 0, 0, 0.20)` | `0 20px 48px -8px rgba(0, 0, 0, 0.40), 0 4px 12px 0 rgba(0, 0, 0, 0.24)` |

### 1.3 `mock` 清玻璃亮色模式基准值（`appearance: "light"`, `wallpaperTone: "light"`, `wallpaperLuminance >= 0.75`, `reducedTransparency: false`）

> **去乳白化核心升级**：浅色 Subtle 底色不透明度由 `0.46` 降至 **`0.16`**，彻底告别乳白网页卡片感；依靠 1px 镜面斜角高光与外阴影末段 `0 0 0 0.5px` 冷灰微环，在纯白/浅灰壁纸上清晰勾勒液态玻璃体量，同时让壁纸色泽与纹理通透呈现。

| 参数项 | Subtle Glass（桌面小组件） | Regular Liquid Glass（菜单/抽屉/编辑提升） | Floating Pill Glass（完成胶囊/HUD Prompt Bar） |
| :--- | :--- | :--- | :--- |
| **`backdrop-filter`** | `blur(20px) saturate(175%) brightness(1.03)` | `blur(24px) saturate(185%) brightness(1.03)` | `blur(32px) saturate(195%) brightness(1.04)` |
| **底色填充 (`rgba`)** | `rgba(255, 255, 255, 0.16)` | `rgba(252, 253, 255, 0.34)` | `rgba(254, 254, 255, 0.48)` |
| **基础描边 (`--sd-glass-specular-border`)** | `rgba(255, 255, 255, 0.58)` | `rgba(255, 255, 255, 0.68)` | `rgba(255, 255, 255, 0.78)` |
| **镜面高光描边渐变 (`135deg`, 1px)** | `rgba(255,255,255,0.78)` 0% → `rgba(255,255,255,0.26)` 45% → `rgba(15,23,42,0.10)` 100% | `rgba(255,255,255,0.88)` 0% → `rgba(255,255,255,0.36)` 45% → `rgba(15,23,42,0.12)` 100% | `rgba(255,255,255,0.94)` 0% → `rgba(255,255,255,0.46)` 45% → `rgba(15,23,42,0.14)` 100% |
| **内发光斜角 (`--sd-glass-inner-glow`)** | `inset 0 1px 0 0 rgba(255, 255, 255, 0.68), inset 0 -0.5px 0 0 rgba(15, 23, 42, 0.05)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.80), inset 0 -0.5px 0 0 rgba(15, 23, 42, 0.07)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.90), inset 0 -1px 0 0 rgba(15, 23, 42, 0.08)` |
| **多层环境投影 (`--sd-glass-shadow`)** | `0 8px 24px -4px rgba(15, 23, 42, 0.08), 0 1px 3px 0 rgba(15, 23, 42, 0.05), 0 0 0 0.5px rgba(15, 23, 42, 0.08)` | `0 16px 36px -6px rgba(15, 23, 42, 0.13), 0 2px 8px 0 rgba(15, 23, 42, 0.07), 0 0 0 0.5px rgba(15, 23, 42, 0.10)` | `0 20px 44px -8px rgba(15, 23, 42, 0.16), 0 4px 12px 0 rgba(15, 23, 42, 0.09), 0 0 0 0.5px rgba(15, 23, 42, 0.12)` |

### 1.4 降低透明度降级态（`reducedTransparency: true`，真机与 Mock 统一生效）

> 此时真机侧同步隐藏/关闭原生 `NSGlassEffectView` 透明效果，Web 侧关闭所有实时模糊（`backdrop-filter: none`，`--sd-glass-blur: 0px`，`--sd-glass-saturate: 100%`）与光学文字阴影，切换为 100% 不透明高对比度磨砂实面，彻底消除壁纸穿透干扰。

| 外观 | 材质层级 | 实面底色 | 描边 (`--sd-glass-specular-border`) | 内发光斜角 (`--sd-glass-inner-glow`) | 环境投影 (`--sd-glass-shadow`) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Dark** | Subtle | `#1C1C1F` | `rgba(255, 255, 255, 0.16)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.08)` | `0 8px 20px -4px rgba(0, 0, 0, 0.42), 0 1px 3px 0 rgba(0, 0, 0, 0.28)` |
| **Dark** | Regular | `#242428` | `rgba(255, 255, 255, 0.20)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.10)` | `0 14px 32px -6px rgba(0, 0, 0, 0.50), 0 2px 6px 0 rgba(0, 0, 0, 0.30)` |
| **Dark** | Floating Pill | `#2C2C32` | `rgba(255, 255, 255, 0.24)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.12)` | `0 18px 40px -8px rgba(0, 0, 0, 0.56), 0 4px 10px 0 rgba(0, 0, 0, 0.34)` |
| **Light** | Subtle | `#F5F5F7` | `rgba(15, 23, 42, 0.14)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.70)` | `0 6px 18px -4px rgba(15, 23, 42, 0.12), 0 1px 3px 0 rgba(15, 23, 42, 0.08)` |
| **Light** | Regular | `#FAFAFC` | `rgba(15, 23, 42, 0.16)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.85)` | `0 12px 28px -6px rgba(15, 23, 42, 0.16), 0 2px 6px 0 rgba(15, 23, 42, 0.10)` |
| **Light** | Floating Pill | `#FFFFFF` | `rgba(15, 23, 42, 0.20)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.95)` | `0 16px 36px -8px rgba(15, 23, 42, 0.20), 0 4px 10px 0 rgba(15, 23, 42, 0.12)` |

### 1.5 行项轻量悬停底、局部按需子容器与 HUD 背板规格

| 组件 / 表面 | 暗色模式 | 亮色模式 | `reducedTransparency: true`（暗 / 亮） |
| :--- | :--- | :--- | :--- |
| **无边框交互行项（默认替代大灰框）** | 常态 `transparent`；Hover `rgba(255,255,255,0.08)`；Active `rgba(255,255,255,0.13)` | 常态 `transparent`；Hover `rgba(15,23,42,0.06)`；Active `rgba(15,23,42,0.10)` | Hover `#2A2A30` / `#E8E8EC`；Active `#34343B` / `#DCDCE2` |
| **`GlassInset`（仅限局部缩略图/代码块按需使用，严禁整卡包裹）** | 底色 `rgba(255,255,255,0.045)`（Hover `0.08`），描边 `0.5px solid rgba(255,255,255,0.08)`，禁 `backdrop-filter` | 底色 `rgba(15,23,42,0.035)`（Hover `0.065`），描边 `0.5px solid rgba(15,23,42,0.07)`，禁 `backdrop-filter` | `#28282D` / `#EBECEF`（描边不变） |
| **HUD 全屏轻虚化背板（Quick Peek Scrim）** | `background: rgba(10,12,16,0.24); backdrop-filter: blur(10px) saturate(130%);` | `background: rgba(242,244,248,0.20); backdrop-filter: blur(10px) saturate(125%);` | `rgba(10,12,16,0.62)` / `rgba(242,244,248,0.68)`（`backdrop-filter: none`） |

### 1.6 Specular Rim、`native` 模式覆写与浮层 Web 磨砂遮蔽参考（Retina 防锯齿规范）

为保证 `22px` / `14px` 圆角与 `9999px` 胶囊的镜面斜角描边无锯齿、不断角，外层玻璃容器通过 `::before` 遮罩层叠加 1px 方向性渐变。在真机 `native` 模式（`reducedTransparency == false`）下，**仅桌面底层小组件（`.sd-glass-subtle`）清空 Web 背景、模糊与投影**以交由底层 `NSGlassEffectView(.clear)` 独立折射；叠加于小组件之上的浮层（`.sd-glass-regular`、`.sd-context-menu`、`.sd-history-drawer` 与顶层 `.sd-glass-pill`）应用 Web 磨砂遮蔽层（`Web Frosted Occlusion Shield`）阻断底层小组件与沙箱 `<iframe>` 文字穿透，并显式确保嵌套次级 `.sd-glass-pill` 严格维持零二次模糊：

```css
.sd-glass-card::before,
.sd-glass-pill::before {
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

/* 1. 真机 native 模式下仅桌面底层小组件（.sd-glass-subtle）清空 Web 底色/模糊/投影，由底层 NSGlassEffectView(.clear) 独立完成硬件折射 */
[data-render-surface="native"][data-reduced-transparency="false"] .sd-glass-subtle {
  background: transparent;
  backdrop-filter: none;
  -webkit-backdrop-filter: none;
  box-shadow: none;
}

/* 2. 叠加于小组件之上的浮层（Web Frosted Occlusion Shield）：
   native 与 mock 双模式统一启用高可读磨砂遮蔽，模糊下方 WKWebView 小组件 DOM / 沙箱 iframe 文本并关闭 text-shadow */
[data-reduced-transparency="false"] .sd-context-menu,
[data-reduced-transparency="false"] .sd-history-drawer,
[data-render-surface="native"][data-reduced-transparency="false"] .sd-glass-regular,
[data-reduced-transparency="false"] .sd-glass-regular.sd-widget-dragging,
[data-reduced-transparency="false"] .sd-glass-pill {
  backdrop-filter: blur(28px) saturate(185%);
  -webkit-backdrop-filter: blur(28px) saturate(185%);
  box-shadow: var(--sd-glass-inner-glow), var(--sd-glass-shadow);
  text-shadow: none;
}

/* 2a. 历史收纳抽屉与拖拽提升态 .sd-glass-regular 磨砂遮蔽底色（Light / Dark alpha = 0.78） */
[data-appearance="light"][data-reduced-transparency="false"] .sd-history-drawer,
[data-appearance="light"][data-render-surface="native"][data-reduced-transparency="false"] .sd-glass-regular:not(.sd-context-menu),
[data-appearance="light"][data-reduced-transparency="false"] .sd-glass-regular.sd-widget-dragging {
  background: rgba(246, 247, 251, 0.78);
}
[data-appearance="dark"][data-reduced-transparency="false"] .sd-history-drawer,
[data-appearance="dark"][data-render-surface="native"][data-reduced-transparency="false"] .sd-glass-regular:not(.sd-context-menu),
[data-appearance="dark"][data-reduced-transparency="false"] .sd-glass-regular.sd-widget-dragging {
  background: rgba(28, 30, 38, 0.78);
}

/* 2b. 右键上下文菜单磨砂遮蔽底色（Light / Dark alpha = 0.84，独立于通用 .sd-glass-regular） */
[data-appearance="light"][data-reduced-transparency="false"] .sd-context-menu {
  background: rgba(246, 247, 251, 0.84);
}
[data-appearance="dark"][data-reduced-transparency="false"] .sd-context-menu {
  background: rgba(30, 32, 40, 0.84);
}

/* 2c. 顶层悬浮胶囊磨砂遮蔽底色（编辑「完成」胶囊 / Smart Prompt Bar / 状态胶囊 / 轻提示 / 建议芯片，alpha = 0.76） */
[data-appearance="light"][data-reduced-transparency="false"] .sd-glass-pill:not(.sd-glass-card .sd-glass-pill):not(.sd-glass-pill .sd-glass-pill) {
  background: rgba(248, 249, 253, 0.76);
}
[data-appearance="dark"][data-reduced-transparency="false"] .sd-glass-pill:not(.sd-glass-card .sd-glass-pill):not(.sd-glass-pill .sd-glass-pill) {
  background: rgba(30, 32, 40, 0.76);
}

/* 3. 单层模糊硬红线：嵌套在 .sd-glass-card 或 .sd-glass-pill 内部的次级胶囊无论 native / mock 一律强制零模糊与零外投影 */
.sd-glass-card .sd-glass-pill,
.sd-glass-pill .sd-glass-pill,
[data-reduced-transparency="false"] .sd-glass-card .sd-glass-pill,
[data-reduced-transparency="false"] .sd-glass-pill .sd-glass-pill {
  backdrop-filter: none;
  -webkit-backdrop-filter: none;
  box-shadow: none;
}
```

### 1.7 Apple Tinted Liquid Glass 彩色模块色板规范

为打破全桌面单一灰白同质化、赋予每类高频模块直觉化的 Apple 原生彩色辨识度，同时保持液态玻璃通透高级感与严格可读性，5 大内置模块采用 **Apple Tinted Liquid Glass 低透语义微染 + 彩色图形芯片** 方案：

#### 1.7.1 跨模式统一染层与可读性硬纪律

| 渲染模式 | 模块微染实现方式 | 可读性守卫 |
| :--- | :--- | :--- |
| **真机 `native` 模式（macOS 26+）** | 通过 `canvas.updateHitRegions` 上报模块 6 位 Hex `tintColor`，原生侧将其以极低透明度赋给 **`NSGlassEffectView.tintColor`**：**Light `alpha = 0.10` / Dark `alpha = 0.14`**；Web 侧严守 `background: transparent; backdrop-filter: none`，仅在 1px 顶部镜面描边混入 `18%` 模块微色增强边缘光泽 | 系统硬件折射自动平衡明暗；Web 侧正文与次要元信息**一律使用中性高对比 `--sd-text-primary` / `--sd-text-secondary`**，配合 §1.1 光学防淹没 `text-shadow` |
| **`mock` 清玻璃模式（Playwright / macOS < 26）** | 在清玻璃基准底色之上叠加克制的 `145deg` 语义微染渐变：<br>· **Dark**：`linear-gradient(145deg, rgba(R,G,B,0.14) 0%, rgba(R,G,B,0.05) 56%, rgba(R,G,B,0.00) 100%)`<br>· **Light**：`linear-gradient(145deg, rgba(R,G,B,0.10) 0%, rgba(R,G,B,0.03) 56%, rgba(R,G,B,0.00) 100%)` | 当 Dark 壁纸 `L > 0.22` 或 Light 遇深壁纸时，先按 §2.2 自适应抬升清玻璃底衬再叠微染；经逐色合成测算，暗/亮全壁纸下主文本对比度 **`5.3–13.5:1`**、次文本 **`4.6–6.9:1`**（100% **≥ 4.5:1**） |
| **`reducedTransparency: true` 降级实面** | 在 §1.4 不透明实面底色（`#1C1C1F` / `#F5F5F7`）中仅混入极轻语义底色（Dark `6%` / Light `5%`），完整保留彩色图标芯片、顶部细饰条与框架微标签 | 关闭全部透明与渐变渗色，暗/亮正文与次要文本对比度稳居 **≥ 6:1** |
| **通用 `blocks` / AI 沙箱微组件** | 默认省略 `tintColor`（呈现纯净无染色中性玻璃）；若按语义主题启用微染，必须严守 `Light alpha <= 0.10 / Dark alpha <= 0.14` 上限 | 禁止使用高饱和纯色背景或低对比彩色长文本 |

#### 1.7.2 五大内置模块彩色微染与图形色板总表

| 内置模块 (`template`) | 语义色名与主色 (`tintColor`) | 原生微染 (`NSGlassEffectView.tintColor`) / `mock` 柔染渐变 | 专属彩色图标、饰条与高可读微标签参数 |
| :--- | :--- | :--- | :--- |
| **常用项目**<br>(`project_pods`) | **Sapphire Blue**<br>`#0A84FF` | 原生：`#0A84FF` @ `alpha 0.10(Light) / 0.14(Dark)`<br>`mock`：柔蓝 `145deg` 渐变（Dark `0.14→0.05→0` / Light `0.10→0.03→0`） | · **左侧彩色 macOS 蓝文件夹单击按钮**：每行左侧 **`26×26px`、圆角 `8px`**，纵向苹果蓝渐变 `linear-gradient(180deg, #389BFF 0%, #0A84FF 55%, #006CE6 100%)` + `1px solid rgba(255,255,255,0.28)` + `inset 0 1px 0 rgba(255,255,255,0.45)` + 柔光 `0 2px 8px rgba(10,132,255,0.34)`，内嵌 `14×14px` 白色文件夹图标（`#FFFFFF`），单击直入 Finder；<br>· **右侧 Finder / iTerm2 快捷按钮**：`24×24px`（圆角 `7px`），**常态柔透可见（`opacity: 0.82`，`pointer-events: auto` 始终可单击）**，轻透底 Dark `rgba(255,255,255,0.08)` / Light `rgba(15,23,42,0.06)`，悬浮升至 `opacity: 1.0` + `scale(1.05)` + 蓝调微光底（Dark `rgba(10,132,255,0.22)` / Light `rgba(10,132,255,0.14)`） |
| **快捷便签**<br>(`quick_note`) | **Warm Amber Gold**<br>`#FF9F0A` | 原生：`#FF9F0A` @ `alpha 0.10(Light) / 0.14(Dark)`<br>`mock`：暖琥珀金 `145deg` 渐变（Dark `0.14→0.05→0` / Light `0.10→0.03→0`） | · **顶部 `2px` 暖金微光细饰条**：贴合卡片内层顶缘（`height: 2px; border-radius: 2px`），渐变 `linear-gradient(90deg, rgba(255,159,10,0.10) 0%, rgba(255,179,64,0.88) 32%, rgba(255,214,10,0.92) 50%, rgba(255,159,10,0.84) 68%, rgba(255,159,10,0.10) 100%)`；<br>· **暖金顶标图标**：Dark `#FFB340` / Light `#B26000`；便签编辑正文严格保持 `--sd-text-primary`（光标色 `caret-color: #FF9F0A`） |
| **本地端口**<br>(`dev_ports`) | **Emerald Mint**<br>`#30D158` | 原生：`#30D158` @ `alpha 0.10(Light) / 0.14(Dark)`<br>`mock`：翡翠绿 `145deg` 渐变（Dark `0.14→0.05→0` / Light `0.10→0.03→0`） | · **彩色动态指示点**：`7×7px` 翡翠绿实心点（Dark `#30D158` / Light `#157A34`），叠加 `2200ms ease-in-out infinite` 外圈微光扩散脉冲（`reducedMotion: true` 静态无脉冲）；<br>· **彩色框架微标签**：高 `18px` 胶囊（`padding: 1px 7px; border-radius: 9999px; 10.5px SF Mono font-medium`），Dark 底 `rgba(48,209,88,0.16)` + 描边 `rgba(48,209,88,0.34)` + 文本 `#7BF09A`（对比度 `4.64:1`）；Light 底 `rgba(48,209,88,0.14)` + 描边 `rgba(21,122,52,0.28)` + 文本 `#0A4A1D`（对比度 `5.14–8.82:1`） |
| **上下文简报**<br>(`context_brief`) | **Nebula Indigo**<br>`#8944FF` | 原生：`#8944FF` @ `alpha 0.10(Light) / 0.14(Dark)`<br>`mock`：星云靛紫 `145deg` 渐变（Dark `0.14→0.05→0` / Light `0.10→0.03→0`） | · **彩色火花图标（Sparkles）**：顶标 `12×12px` 图标着色 Dark `#B78BFF` / Light `#6B2CE0` 配极轻靛紫微光；<br>· **主线圆点（Workstream Dots）**：`6×6px` 星云紫系圆点（主线 1 `#8944FF`、主线 2 `#BF5AF2`、其余 `#5E5CE6`，光晕 `0 0 6px rgba(137,68,255,0.40)`），简报正文与主线文案维持 `--sd-text-primary` / `--sd-text-secondary` |
| **最近文件**<br>(`inbox_dock`) | **Sky Coral**<br>`#32ADE6` | 原生：`#32ADE6` @ `alpha 0.10(Light) / 0.14(Dark)`<br>`mock`：天青 `145deg` 渐变（Dark `0.14→0.05→0` / Light `0.10→0.03→0`） | · **按类型区分彩色图标芯片（`24×24px`，圆角 `8px`，内嵌 `13×13px` 图标）**：<br>  - **截图（Screenshot）** 紫粉 **`#BF5AF2`**：Dark 底 `rgba(191,90,242,0.24)` / 描边 `0.42` / 图标 `#E6B8FF`；Light 底 `rgba(191,90,242,0.16)` / 描边 `rgba(147,51,234,0.28)` / 图标 `#7D1FB8`；<br>  - **PDF** 珊瑚红 **`#FF453A`**：Dark 底 `rgba(255,69,58,0.24)` / 描边 `0.42` / 图标 `#FF9A92`；Light 底 `rgba(255,69,58,0.15)` / 描边 `rgba(201,28,22,0.26)` / 图标 `#B81812`；<br>  - **通用文件（Generic）** 天蓝 **`#32ADE6`**：Dark 底 `rgba(50,173,230,0.24)` / 描边 `0.42` / 图标 `#82DAFF`；Light 底 `rgba(50,173,230,0.15)` / 描边 `rgba(0,108,158,0.26)` / 图标 `#005E8A` |

---

## 2. 深/浅壁纸自适应对比度策略

原生 `AppearanceMonitor` 推送的 `ThemeState` 包含 `wallpaperTone`（`dark` / `light` / `vibrant`）与 `wallpaperLuminance`（WCAG 相对亮度 `0.00–1.00`）。在 `mock` 清玻璃模式下，前端主题引擎按以下确定性规则实时微调，保证全场景文本对比度严格 **≥ 4.5:1（WCAG AA）**；在真机 `native` 模式下，透明度与光学折射交由 `NSGlassEffectView` 自适应处理，Web 侧保持高对比前景文字色与极轻光学 `text-shadow`。

### 2.1 壁纸分类采样建议口径（Native ↔ Canvas 对齐）

- `dark`：`wallpaperLuminance <= 0.35` 且平均彩度低/中（典型深色极简、夜景壁纸）；
- `light`：`wallpaperLuminance >= 0.65` 且平均彩度低/中（典型浅灰、云海、雪景壁纸）；
- `vibrant`：高彩度/高对比渐变壁纸（平均饱和度 `>= 0.45`，常见亮度区间 `0.20–0.75`，如 macOS 霓虹/日落壁纸），需抑制背景过饱和渗色并适度抬升底色不透明度。

### 2.2 三档自适应微调规则表（`mock` 清玻璃且 `reducedTransparency == false` 时生效）

| 系统外观 | `wallpaperTone` | 底色不透明度增量 `Δalpha`（叠加至三层基准） | `backdrop brightness`（Subtle & Regular / Pill） | `backdrop saturate` 上限 | 额外边界微调 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Dark** | `dark` | `+0.00` | `0.84` / `0.86` | `175% / 185% / 195%` | 维持基准（典型深壁纸保持 `0.28` 高通透） |
| **Dark** | `vibrant` | `+0.22` | `0.76` / `0.78` | 封顶 `155%`（防止霓虹渗色） | 维持基准 |
| **Dark** | `light` | `+0.36` | `0.72` / `0.74` | 封顶 `160%` | Specular 描边透明度 `+0.04`，外投影追加 `0 0 0 0.5px rgba(0,0,0,0.24)` |
| **Light** | `light` | `+0.00` | `1.03` / `1.04` | `175% / 185% / 195%` | 维持基准（典型浅壁纸保持 `0.16` 极清透） |
| **Light** | `vibrant` | `+0.20` | `1.08` / `1.08` | 封顶 `150%` | 维持基准 |
| **Light** | `dark` | `+0.54` | `1.16` / `1.16` | 封顶 `165%` | Specular 描边顶部高光 `-0.12`（避免黑底发白眩光） |

**连续亮度细调公式（`wallpaperLuminance` 平滑防跳变）**：
- **Dark Mode**：`extraAlpha = clamp((wallpaperLuminance - 0.22) * 0.25, 0, 0.08)`，仅在 `wallpaperTone != "light"` 时叠加；最终 `alpha = min(0.88, baseAlpha + Δalpha + extraAlpha)`。
- **Light Mode**：`extraAlpha = clamp((0.75 - wallpaperLuminance) * 0.25, 0, 0.10)`，仅在 `wallpaperTone != "dark"` 时叠加；最终 `alpha = min(0.92, baseAlpha + Δalpha + extraAlpha)`。

### 2.3 前景与语义色表（含极限壁纸合成对比度核验）

| Token | 暗色模式值 | 亮色模式值 | 最坏壁纸合成后对比度（Subtle 清玻璃极限测算） | 使用规范 |
| :--- | :--- | :--- | :--- | :--- |
| `--sd-text-primary` | `rgba(255, 255, 255, 0.95)` | `rgba(15, 23, 42, 0.92)` | Dark **5.65:1**（`L=0.35`） / Light **7.40:1**（`L=0.0`） | 项目名、主要数值、简报正文、菜单项 |
| `--sd-text-secondary` | `rgba(255, 255, 255, 0.80)` | `rgba(15, 23, 42, 0.72)` | Dark **4.56:1**（`L=0.35`） / Light **4.73:1**（`L=0.0`） | 11px 语义微标、Git 分支、路径、时间戳、辅助说明 |
| `--sd-accent` | 同步 `ThemeState.accentColor`（默认 `#409CFF`） | 同步 `ThemeState.accentColor`（默认 `#0062CC`） | 常规壁纸 **4.94:1**（Dark） / **5.12:1**（Light） | 菜单 Hover 高亮、编辑态轮廓与锁圆标、焦点环；实心按钮内文字按强调色亮度自动选 `#FFFFFF`（`L <= 0.42`）或 `#0F172A`（`L > 0.42`） |
| `--sd-success` | `#32D74B` | `#157A34` | 常规壁纸 **7.30:1** / **4.80:1** | 本地服务运行中 6px 圆点、已同步状态 |
| `--sd-warning` | `#FFD60A` | `#9A5200` | 常规壁纸 **9.91:1** / **5.18:1** | Git 未提交变更计数、待推送提醒 |
| `--sd-danger` | `#FF6961` | `#C90016` | 常规壁纸 **4.96:1** / **5.30:1** | 服务异常、永久删除破坏性确认操作 |

> **语义色护栏**：当语义色以纯文字标签展示于透明玻璃上时，必须搭配 `color-mix(in srgb, var(--sd-<semantic>) 14%, transparent)` 轻胶囊底衬或采用「语义色 `6px` 状态圆点 + `--sd-text-primary` 文本」组合，确保任何壁纸下清晰锐利。

---

## 3. 同心圆角、间距体系与 Apple 原生小组件无冗余骨架

所有嵌套圆角严格遵守 Apple 同心几何公式：

$$R_{\text{inner}} = \max(8\text{px},\; R_{\text{outer}} - P_{\text{inner}})$$

### 3.1 同心圆角与内边距对应表

| 几何层级 | 组件对象 | 圆角值 / Token | 外侧容器内边距 `P` | 公式核验 |
| :--- | :--- | :--- | :--- | :--- |
| **Level 0（外层卡片）** | 桌面小组件卡片、历史收纳抽屉 | **`22px`**（`--sd-radius-outer`，对齐原生 `NSGlassEffectView`） | 卡片统一紧凑内边距 **`14px`** | macOS 原生小组件标准外圆角 |
| **Level 1（菜单 / 局部块）** | 右键上下文菜单、极少数局部按需内嵌块（缩略图/代码块） | **`14px`**（`--sd-radius-inner`，对齐右键菜单原生 `NSGlassEffectView`） | 右键菜单内边距 **`6px`**；局部子块距外卡 `8px` | `22px - 8px = 14px` |
| **Level 2（交互行 / 菜单项）** | 小组件无边框列表行 Hover 底、右键菜单项、紧凑输入框 | **`8px`** | 小组件内容区内 `14px`；右键菜单内 `6px` | `22px - 14px = 8px` 且 `14px - 6px = 8px` |
| **Level 3（胶囊控件）** | 编辑模式「完成」胶囊、HUD Smart Prompt Bar、快捷徽章、自动锁定轻提示 | **`9999px`**（`--sd-radius-pill`，原生 `height / 2`） | `sm` 徽章 `2px 7px`（高 `18px`）；`md` 按钮 `6px 12px`（高 `28px`）；编辑「完成」胶囊 `7px 18px`（高 `34px`）；`lg` Prompt Bar `10px 16px`（高 `48px`） | 全胶囊几何 |

### 3.2 画布网格与交互热区间距

| 尺寸项 | 精确值 | 对应常量 / 说明 |
| :--- | :--- | :--- |
| 画布四周安全留白 | `24px` | 对齐 `SAFE_EDGE_PADDING_PX: 24`，自动扣除 Menu Bar 与 Dock 后的 `visibleFrame` 内边距 |
| 相邻小组件网格间距 | `14px` | 对齐 `GRID_GAP_PX: 14` |
| 卡片内微标与首行间距 | `8px`（无边框列表行之间 `2px`） | 紧凑直接、零空洞留白 |
| 最小指针点击热区 | 列表内图标按钮 `24×24px`；编辑态角落锁圆标 & 缩放手柄 `28×28px`；HUD 主操作按钮 `32×32px` | 保证 macOS 指针精准点击零误触 |

### 3.3 Apple 原生桌面小组件无冗余骨架规范

为彻底消除「第三方网页仪表盘卡片」质感、达到与 macOS 原生 WidgetKit 小组件融为一体的纯粹感，全仓库所有内置 Schema 组件与 AI 沙箱微组件必须严格遵守以下五条骨架规范：

1. **桌面常态零遥测红线**：
   - 桌面态（`windowMode === "desktop"`）画布顶部、底部、四角**严禁挂载任何常驻状态信息条、亮度/外观遥测条、桥接模式标签或全局刷新按钮**；
   - 窗口模式、壁纸亮度、桥接健康度与手动刷新动作仅在**菜单栏弹出面板 / 设置窗口**呈现；
   - 浏览器独立调试用的 `MockPreviewBar` 仅允许在 `mock` 模式下挂载，真机 `native` 模式严禁渲染。
2. **三项彻底移除的窗口化杂讯**：
   - ❌ **严禁窗口式标题栏**：不设带 `14px` 大标题、右侧工具栏或底部分割线的 `<header>` 栏；
   - ❌ **严禁网格坐标文字**：绝不向用户展示 `0,0·4×3`、`S/M/L` 等开发态布局坐标文本；
   - ❌ **严禁常态裸露锁图标与操作钮**：桌面常态卡片右上角不常驻锁定按钮、刷新按钮或更多 `...` 图标；锁定状态切换统一收归「右键上下文菜单」与「编辑模式左上角圆标」。
3. **极轻 `11px` 语义微标（可选）+ `14px` 直接内容排布**：
   - 需要分类语境的组件，仅在卡片最上方使用极轻单行微标：**`11px / 14px`，字重 `600`，`letter-spacing: +0.02em`，`--sd-text-secondary`**，左侧可选配 `12×12px` 同色 SF Symbols 微图标（间距 `4px`），底部留白 `8px`，不加底色、不加分割线；
   - 内容本身已高度自解释的组件（如单一指标卡、极简便签、倒计时），**可直接省略微标**，让核心数字或文字从 `14px` 内边距起直接铺陈。
4. **取消厚重 `GlassInset` 大方框，改用无边框透明行项**：
   - 严禁使用 `flex-1` 的灰色/半透明 `GlassInset` 大方框包裹整张卡片内容区；
   - 列表行项默认完全透明（`background: transparent; border: none`），纵向排布采用 `padding: 5px 8px; margin-inline: -8px; border-radius: 8px;`（使行内文字左边缘与上方 `11px` 微标严格垂直对齐），行间距 `2px`；
   - 仅当指针 `hover` 或键盘聚焦时浮现极轻高亮底（Dark `rgba(255,255,255,0.08)` / Light `rgba(15,23,42,0.06)`），`active` 时加深（Dark `0.13` / Light `0.10`）并微缩 `scale(0.985)`；
   - **常用高频行内快捷按钮严禁藏在 `pointer-events: none` / `opacity: 0` 后导致点不到**：如 `project_pods` 左侧 `26×26px` 彩色文件夹按钮常态完整显眼（`opacity: 1`），右侧 Finder / iTerm2 快捷按钮常态保持柔透可见（`opacity: 0.82`，`pointer-events: auto` 始终可单击）且悬浮升至 `1.0` + `scale(1.05)`；其余低频辅助动作按钮（如复制路径）同样须维持可点击语义，避免鼠标点击穿透或失灵。
5. **五大内置核心组件无冗余骨架与彩色交互标准**：

| 组件 | 顶标（11px 语义微标）与微染 | 核心内容排布（直接浮于彩色液态玻璃上，无外包灰框） | 彩色图形与行项交互态 |
| :--- | :--- | :--- | :--- |
| **常用项目 (`project_pods`)** | `FolderCode 12px`（蓝） + `常用项目`<br>微染：`#0A84FF` | 每行左侧 `26×26px` 圆角 `8px` 彩色 macOS 蓝文件夹单击按钮 + 中部 `13px font-medium` 项目名与下行 `11px SF Mono` 分支名（脏文件/待推 `> 0` 展示 `+3` / `↑2`）+ 右侧 Finder / iTerm2 快捷按钮 | 左侧蓝文件夹按钮单击进 Finder、悬浮 `scale(1.08)`；右侧 Finder / iTerm2 按钮常态柔透可见（`opacity: 0.82`，`pointer-events: auto`），悬浮升至 `1.0` + `scale(1.05)` |
| **快捷便签 (`quick_note`)** | 顶部 `2px` 暖金微光细饰条 + 可选极轻 `Note 12px`（暖金）微标<br>微染：`#FF9F0A` | 无外包框、透明编辑区直接铺陈 `13px / 19px` 便签正文（支持 `monospace` 切换与自动防抖持久化） | 聚焦态保留柔和暖金光标与极轻外轮廓；顶部 `2px` 暖金微光饰条贯穿顶部边缘 |
| **本地端口 (`dev_ports`)** | `ServerPort 12px`（翡翠） + `本地端口`<br>微染：`#30D158` | 每行 `7px` 翡翠动态运行指示点 + `12px SF Mono` `:3000` + 彩色框架微标签（如 `Vite` / `Next`）+ 项目名，单行紧凑对齐 | 整行点击直开 Chrome；Hover 浮现轻底并提亮右侧复制地址按钮（`pointer-events: auto`） |
| **上下文简报 (`context_brief`)** | `Sparkles 12px`（星云紫） + `上下文简报`<br>微染：`#8944FF` | 直接铺陈 `13px / 19px` 精炼摘要正文（`M` 限 3 行、`L` 限 4 行），底部以星云紫系 `6px` 主线圆点配合 `11px` 次要文字展示当前主线 | 右键菜单触发刷新摘要，常态不放多余按钮 |
| **最近文件 (`inbox_dock`)** | `Inbox 12px`（天青） + `最近文件`<br>微染：`#32ADE6` | 每行左侧 `24×24px` 按类型着色图标芯片（截图 `#BF5AF2` / PDF `#FF453A` / 通用 `#32ADE6`）+ 单行省略文件名（`12px`）+ 右侧 `11px SF Mono` 文件大小 | 整行点击 Quick Look；Hover 提亮 Finder 定位 / 复制路径按钮（`pointer-events: auto`） |

---

## 4. 排版与图标规范

### 4.1 字体栈与抗锯齿渲染

- **`--sd-font-sans`**：`-apple-system, BlinkMacSystemFont, "SF Pro Text", "SF Pro Display", "Helvetica Neue", sans-serif`
- **`--sd-font-mono`**：`"SF Mono", ui-monospace, SFMono-Regular, Menlo, Monaco, monospace`
- **全局渲染属性**：`-webkit-font-smoothing: antialiased; text-rendering: optimizeLegibility;`

### 4.2 精炼字阶表（6 档语义字阶）

| 语义角色 | 字体族 | 字号 / 行高 | 字重 | 字距 (`letter-spacing`) | 典型场景 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Display Metric** | `--sd-font-sans`（SF Pro Display） | `26px / 30px` | `600` | `-0.025em` | 大号统计数字、倒计时主数字（必开 `tabular-nums`） |
| **Sheet / Drawer Heading** | `--sd-font-sans` | `14px / 20px` | `600` | `-0.012em` | 历史收纳抽屉标题、菜单栏设置分组标题（桌面小组件禁用此档做窗口标题栏） |
| **Body / Row Title** | `--sd-font-sans` | `13px / 18px` | `500`（行标题） / `400`（正文与菜单项） | `-0.006em` | 项目名、简报正文、右键菜单项、Smart Prompt Bar 输入文本 |
| **Body Compact** | `--sd-font-sans` | `12px / 16px` | `400` | `0` | Commit 摘要、下载文件名、端口进程描述 |
| **Mono Data** | `--sd-font-mono` | `12px / 16px`（副行 `11px / 14px`） | `500` | `0` | Git 分支、`localhost:3000`、文件路径、变更数徽章（必开 `tabular-nums`） |
| **Widget Micro-Label** | `--sd-font-sans` | `11px / 14px` | `600`（微标） / `500`（次要元信息） | `+0.02em` | 桌面小组件极轻语义微标、更新时间、尺寸辅助说明 |

### 4.3 `SF Mono` + `tabular-nums` 与截断规则

1. **强制启用 `font-variant-numeric: tabular-nums` 的场景**：Git 未提交/未推送计数（`+3`、`↑2`）、本机监听端口号（`:3000`、`:5173`）、文件大小、时间与倒计时、进度百分比——确保后台高频信号刷新时同列对齐零抖动。
2. **截断溢出规则**：项目名、Git 分支、端口进程名、下载文件名与菜单项标签一律单行省略（`overflow: hidden; text-overflow: ellipsis; white-space: nowrap`）；`ContextBrief` 摘要在 `M` 尺寸限 `3` 行、`L` 尺寸限 `4` 行（`-webkit-line-clamp`），严禁文字撑破网格高度。

### 4.4 SF Symbols 风格图标规范

- **风格统一**：全部使用极简单色线性 SVG 图标，对齐 Apple SF Symbols Regular/Medium 视觉重量，`stroke-linecap="round"`，`stroke-linejoin="round"`，`fill="none"`（仅状态圆点与编辑态实心锁芯可实填）。
- **三档尺寸与线宽**：

| 档位 | 画布尺寸 | 描边线宽 (`stroke-width`) | 适用场景 |
| :--- | :--- | :--- | :--- |
| `xs` | `12×12px` | `1.5px` | 11px 语义微标前置图标、右键菜单激活对勾 `✓`、编辑态左上角锁圆标图标、外链小箭头 |
| `sm` | `14×14px` | `1.6px` | 右键菜单操作图标、行内 Hover 快捷按钮（编辑器 / iTerm2 / Chrome / 复制 / 预览）、编辑「完成」胶囊图标 |
| `md` | `16×16px` | `1.75px` | Smart Prompt Bar 输入/发送图标、历史抽屉控制图标（空态大图标为 `24×24px`，线宽 `1.5px`） |

- **图标着色**：常规工具栏与右键菜单单色图标默认态 `--sd-text-secondary`，Hover/激活态 `--sd-text-primary`（菜单高亮行同步切为 `--sd-rt-accent-ink`）；5 大内置模块的语义徽章、左侧 macOS 蓝文件夹单击按钮、按类型着色文件芯片、翡翠动态指示点与星云紫火花图标按第 1.7 节 Apple Tinted Liquid Glass 色板着色，兼顾彩色辨识度与暗/亮可读性。

---

## 5. 交互态、右键上下文菜单、编辑模式与微动效参数

### 5.1 核心交互态视觉定义

| 交互态 | 触发场景 | 视觉变化规格 |
| :--- | :--- | :--- |
| **桌面小组件悬浮放大与微光层次（Card Hover Lift）** | 桌面常态指针悬停任意小组件（非拖拽 `!isDragging`、非编辑 `!isEditMode`、未开减弱动效 `!reducedMotion`） | · **Web 卡片居中平滑放大**：围绕几何中心（`transform-origin: center center`）缩放 **`scale(1.02)`**（进 `200ms cubic-bezier(0.22, 1.12, 0.36, 1)`，出 `200ms cubic-bezier(0.22, 1, 0.36, 1)`），拒绝生硬跳变；<br>· **原生 `NSGlassEffectView` 严丝合缝同步**：外层**未缩放基础布局热区**保持原始尺寸不变，向原生 `canvas.updateHitRegions` 上报未缩放矩形与 **`isHovered: true`**，驱动原生 `NSGlassEffectView` 以同等 **`200ms`** 围绕中心放大 **`1.02×`**，杜绝热区抖动与双重缩放重影；<br>· **微光边缘层次提升**：叠加更清透的 1px 镜面边缘高光（顶部 Specular Rim 透明度 `+0.10` + 模块语义微光提亮）；`mock` 态同步轻度加深柔和外投影，`native` 态维持零 CSS 填充与零模糊 |
| **彩色文件夹按钮 & 常态快捷按钮 Hover** | 悬停 `project_pods` 左侧蓝文件夹按钮或右侧 Finder / iTerm2 按钮 | · **左侧 `26×26px` 彩色文件夹按钮**：常态完整显眼（`opacity: 1; pointer-events: auto`），悬浮 **`scale(1.08)`**（`150ms cubic-bezier(0.22, 1.12, 0.36, 1)`）+ 蓝调柔光增强（`0 4px 12px rgba(10,132,255,0.44)`），单击即开 Finder；<br>· **右侧 Finder / iTerm2 快捷按钮**：常态保持柔透可见（**`opacity: 0.82`**，**`pointer-events: auto`** 始终可单击，严禁隐藏在 `pointer-events: none` 后），悬浮升至 **`opacity: 1.0`** + **`scale(1.05)`**（`140ms ease-out`）并浮现柔蓝玻璃底衬 |
| **列表行 Hover（Row Hover）** | 指针悬停无边框列表行项 | 列表行浮现极轻高亮底（Dark `rgba(255,255,255,0.08)` / Light `rgba(15,23,42,0.06)`），不干扰行内常驻可点击按钮的直接命中 |
| **Active（按压）** | 按钮或可点击行按下瞬间 | 彩色文件夹按钮 `scale(0.95)`、右侧快捷按钮 `scale(0.96)`、常规按钮 `scale(0.97)`、列表行 `scale(0.985)`（`80ms ease-out`），释放后回弹至目标态 |
| **Focus-Visible（键盘聚焦）** | 键盘 Tab 导航或 HUD 聚焦 Smart Prompt Bar | 常规元素 `outline: 2px solid var(--sd-accent); outline-offset: 2px;`；Prompt Bar 增加外光晕 `0 0 0 3px color-mix(in srgb, var(--sd-accent) 28%, transparent)` |
| **Locked（已锁定锚点）** | 用户通过右键菜单、编辑模式圆标或拖拽自动锁定后 | **桌面常态不裸露常驻锁图标**，保持壁纸与卡片零视觉噪点；锁定状态在「右键上下文菜单（显示解除锁定/勾选）」与「编辑模式（左上角实心强调色锁圆标 + 强化轮廓）」中清晰呈现 |

---

### 5.2 右键上下文菜单精确规范（macOS Native Context Menu）

在任意桌面小组件上右键触发，完整对齐 macOS 原生桌面小组件上下文菜单体验：

| 规格项 | 精确数值与行为 |
| :--- | :--- |
| **底层玻璃材质** | 真机 macOS 26+ 底层挂载 `NSGlassEffectView(.regular, cornerRadius: 14)` 折射桌面壁纸；Web 层（`.sd-context-menu`）在 **`native` 与 `mock` 双模式统一**启用高可读菜单磨砂遮蔽层（`reducedTransparency == false`）：`backdrop-filter: blur(28px) saturate(185%)`，Light 底色 `rgba(246, 247, 251, 0.84)` / Dark 底色 `rgba(30, 32, 40, 0.84)`，`border-radius: 14px`，保留镜面描边、内发光斜角与多层环境投影（`var(--sd-glass-inner-glow), var(--sd-glass-shadow)`），`text-shadow: none`，彻底阻断下方小组件 DOM 与沙箱 `<iframe>` 文本穿透；`reducedTransparency == true` 降级为 100% 不透明实面（Light `#FAFAFC` / Dark `#242428`）且 `backdrop-filter: none` |
| **菜单宽度** | 固定 **`188px`**（超长标签单行截断，防宽度抖动） |
| **外容器内边距** | **`6px`**（与 `8px` 菜单项圆角满足 `14px - 6px = 8px` 精确同心几何） |
| **单菜单项尺寸** | 高度 **`26px`**，水平内边距 **`8px`**，圆角 **`8px`**，图标与文字间距 **`8px`**；字号 `13px / 18px`，字重 `400` |
| **菜单项 Hover / 聚焦态** | 对齐 macOS 原生菜单：背景填充 `var(--sd-accent)`，前景文字与图标切换为高对比反色 `var(--sd-rt-accent-ink)`（`#FFFFFF` 或 `#0F172A`），无多余缩放跳动 |
| **分组分割线** | 高度 **`1px`**，上下外边距 **`5px`**，左右内缩 **`8px`**；颜色 Dark `rgba(255, 255, 255, 0.12)` / Light `rgba(15, 23, 42, 0.10)`（`reducedTransparency: true` 分别为 `0.18` / `0.16`） |
| **视口防裁切规则** | 默认以光标点为锚点展开；距视口四边保留至少 **`12px`** 安全余量，右侧或底部不足时自动向内翻转 `transform-origin` 与展开方向 |
| **关闭触发条件** | 点击任意菜单项后立即关闭；点击菜单外空白区域、按 `Esc` 或窗口失焦时即时关闭 |

**标准四段式菜单项秩序**：
1. **桌面与锚点组**：
   - `编辑桌面…`（进入 Edit Mode）
   - `锁定位置` / `解除锁定`（依 `widget.locked` 动态切换文案；已锁定时可辅以状态图标）
2. *— 分割线 —*
3. **尺寸预设组（原生 macOS 小 / 中 / 大快速切换）**：
   - 左侧固定 `14px` 对勾列槽位，当前匹配尺寸显示 `12×12px` 对勾 `✓`：
   - `小`（`S`：默认 `2×2` 或 `3×2` 网格）
   - `中`（`M`：默认 `4×2` 网格）
   - `大`（`L`：默认 `4×3` 网格）
   - 点击即通过 `widget.updatePlacement` 按锚点避让约束更新目标尺寸并同步自动锁定。
4. *— 分割线（仅当存在专属动作时渲染）—*
5. **组件专属业务动作组（≤ 3 项，按模板动态展示）**：
   - 如 `刷新数据`、`打开项目目录`、`复制地址`、`一句话微调…`（M1+）。
6. *— 分割线 —*
7. **生命周期组**：
   - `收纳至历史抽屉`（归档移除出当前桌面，保留于历史抽屉可恢复）。

---

### 5.3 桌面编辑模式精确规范（Edit Mode）

通过右键菜单「编辑桌面…」进入，提供纯粹直觉的 macOS 原生位置调整与尺寸缩放体验，不引入全屏暗幕：

| 编辑态元素 | 精确视觉参数与交互行为 |
| :--- | :--- |
| **画布背景与退出机制** | **不铺黑幕遮罩**（壁纸完全自然可见，区别于 HUD Quick Peek）；点击任意空白桌面、点击顶部「完成」胶囊或按 `Esc` 立即退出编辑态并恢复桌面点击穿透 |
| **卡片浮动高亮轮廓** | 所有小组件呈现清晰微光高亮框：<br>· 未锁定：`1.5px solid color-mix(in srgb, var(--sd-accent) 42%, rgba(255,255,255,0.45))`<br>· 已锁定：`1.5px solid color-mix(in srgb, var(--sd-accent) 75%, transparent)`<br>静态轻微上浮 `scale(1.005)`；编辑态下屏蔽卡片内部业务链接点击，卡片本体光标为 `grab`（拖起时 `grabbing`） |
| **左上角锁定 / 解锁圆标** | **仅在编辑模式显示**；挂载于小组件外层容器（外层容器必须设 `overflow: visible`，内层内容容器独立以 `border-radius: 22px; overflow: hidden` 裁切，防止圆标被裁断）：<br>· 位置：`top: -9px; left: -9px; z-index: 10`<br>· 尺寸：视觉直径 **`24×24px`** 正圆（`border-radius: 9999px`），透明点击热区 **`28×28px`**<br>· **已锁定态**：实心 `var(--sd-accent)` 填充 + `12×12px` 锁定图标（`var(--sd-rt-accent-ink)`）+ `1.5px solid rgba(255,255,255,0.45)` 外环 + `0 2px 8px rgba(0,0,0,0.24)`<br>· **未锁定态**：Dark `rgba(44,46,54,0.84)` / Light `rgba(250,251,255,0.88)` + `1px` 细描边（Dark `rgba(255,255,255,0.22)` / Light `rgba(15,23,42,0.14)`）+ `12×12px` 开锁图标（`--sd-text-secondary`，Hover 转 `--sd-text-primary`） |
| **右下角精致圆弧缩放手柄** | **仅在编辑模式显示**，贴合 `22px` 外圆角几何的同心圆弧指示柄（严禁使用生硬三角形斜线）：<br>· 交互热区：**`28×28px`** 锚定卡片右下角（`right: 0; bottom: 0`），光标 `nwse-resize`<br>· 视觉形态：SVG 90° 右下同心圆弧，半径 `12px`（内缩边缘 `6px`），`stroke-width: 2.5px; stroke-linecap: round; fill: none`<br>· 颜色：默认 Dark `rgba(255,255,255,0.52)` / Light `rgba(15,23,42,0.36)`；Hover 或缩放激活时切换为 `var(--sd-accent)` 且 `stroke-width: 3px`<br>· 缩放约束：最小尺寸 `2×2` 网格单元，最大不超过画布边界且不侵入已锁定锚点；拖拽结束调用 `widget.updatePlacement` 并自动上锁 |
| **拖拽移动与缩放吸附预览框** | **仅在拖拽位置或缩放尺寸进行中显示**（静止编辑态不画满屏杂乱网格线）：<br>· 落位预览框：`border-radius: 22px`，`1.5px dashed color-mix(in srgb, var(--sd-accent) 60%, transparent)`，填充 `color-mix(in srgb, var(--sd-accent) 10%, transparent)`<br>· 被拖拽组件（`.sd-glass-regular.sd-widget-dragging`）：`scale(1.02)`，原生背板升级为 `.regular` 且 Web 层同步启用 §1.1 浮层面板磨砂遮蔽层（`blur(28px) saturate(185%)`，Light `rgba(246, 247, 251, 0.78)` / Dark `rgba(28, 30, 38, 0.78)`，`text-shadow: none`，防拖过其他卡片/沙箱 `<iframe>` 时文字混叠），松手吸附整数网格、恢复 `.sd-glass-subtle` 透明融合并自动锁定 |
| **顶部居中极简「完成」胶囊** | **仅在编辑模式显示**，画布顶部水平居中，距顶部安全边 **`16px`**（`top: 16px`）：<br>· 底层材质：真机底层 `NSGlassEffectView(.regular, cornerRadius: height / 2)`，Web 层（`.sd-edit-done-pill` / 顶层 `.sd-glass-pill`）在 `native` 与 `mock` 双模式均启用 §1.1 顶层悬浮胶囊磨砂遮蔽层（`blur(28px) saturate(185%)`，Light `rgba(248, 249, 253, 0.76)` / Dark `rgba(30, 32, 40, 0.76)`，`text-shadow: none`）<br>· 尺寸：高度 **`34px`**，水平内边距 **`18px`**，最小宽度 **`76px`**，圆角 `9999px`<br>· 内容：仅含极简单词 **`完成`**（可选左侧 `13px` 对勾图标，间距 `6px`，严禁附加编辑提示长文案或计数器），`13px / 18px font-semibold`，颜色 `--sd-text-primary`（Hover 轻提亮，Active `scale(0.97)`） |

---

### 5.4 流体弹簧微动效精确参数表

> 性能硬约束：所有动效仅允许作用于 `transform` 与 `opacity`（GPU 合成层），严禁对 `backdrop-filter`、`width`/`height` 或 `box-shadow` 做逐帧关键帧动画。

| 动效场景 | 时长 | CSS 缓动曲线 | 等效弹簧参数 (`stiffness / damping / mass`) | 关键帧属性变化 |
| :--- | :--- | :--- | :--- | :--- |
| **桌面小组件悬浮放大（Card Hover Lift）** | 进 `200ms` / 出 `200ms` | 进 `cubic-bezier(0.22, 1.12, 0.36, 1)`；出 `cubic-bezier(0.22, 1, 0.36, 1)` | `380 / 28 / 0.9` | 桌面非拖拽非编辑态：Web 卡片与原生 `NSGlassEffectView`（由未缩放热区上报 `isHovered: true` 驱动）同步居中 `scale(1) ↔ scale(1.02)`，并提亮 1px 镜面边缘高光 |
| **彩色文件夹按钮 & 常态快捷按钮悬浮** | 文件夹 `150ms`；快捷钮 `140ms` | 文件夹 `cubic-bezier(0.22, 1.12, 0.36, 1)`；快捷钮 `ease-out` | 文件夹 `440 / 30 / 0.85` | 文件夹按钮 `scale(1) → scale(1.08)`；右侧 Finder / iTerm2 按钮 `opacity: 0.82 → 1.0, scale(1) → scale(1.05)`（始终 `pointer-events: auto`） |
| **本地端口运行指示点微光呼吸（Port Pulse）** | `2200ms` 周期循环 | `ease-in-out infinite` | N/A | 外圈光晕 `scale(1) → scale(2.1), opacity: 0.45 → 0`（仅 GPU `transform`/`opacity`） |
| **右键菜单弹出 / 收起** | 进 `130ms` / 出 `90ms` | 进 `cubic-bezier(0.2, 1.04, 0.32, 1)`；出 `ease-in` | `520 / 36 / 0.8` | 进 `opacity: 0 → 1, scale(0.96) → scale(1)`（原点锚定光标侧）；出纯 `opacity: 1 → 0` |
| **编辑模式进出 &「完成」胶囊** | 进 `160ms` / 出 `120ms` | 进 `cubic-bezier(0.22, 1.08, 0.36, 1)`；出 `ease-out` | `460 / 34 / 0.85` | 「完成」胶囊 `opacity: 0 → 1, translateY(-8px) scale(0.95) → translateY(0) scale(1)`；圆标与缩放柄 `opacity: 0 → 1, scale(0.85) → scale(1)` |
| **HUD 浮现（Enter）** | `150ms` | `cubic-bezier(0.22, 1.08, 0.36, 1)` | `480 / 34 / 0.8` | Scrim `opacity: 0 → 1`；Prompt Bar `opacity: 0 → 1, translateY(10px) scale(0.97) → translateY(0) scale(1)` |
| **HUD 退场（Exit）** | `130ms` | `cubic-bezier(0.4, 0, 0.2, 1)` | 无过冲快收 | Scrim `opacity: 1 → 0`；Prompt Bar `opacity: 1 → 0, translateY(0) scale(1) → translateY(6px) scale(0.98)` |
| **组件落位入场（Mount）** | `260ms` | `cubic-bezier(0.2, 1.06, 0.32, 1)` | `340 / 28 / 1.0` | `opacity: 0 → 1, scale(0.94) → scale(1)` |
| **未锁定组件重排位移（Reflow）** | `300ms` | `cubic-bezier(0.22, 1, 0.36, 1)` | `300 / 30 / 1.0` | 仅 `transform: translate3d(Δx, Δy, 0) → translate3d(0, 0, 0)` |
| **组件淡出归档（Archive Exit）** | `200ms` | `cubic-bezier(0.4, 0, 1, 1)` | 无过冲收束 | `opacity: 1 → 0, transform: translateY(8px) scale(0.94)` |
| **编辑态落锁圆标 & 自动锁定轻提示** | 落锁 `200ms`；提示入 `160ms` / 停留 `1800ms` / 出 `180ms` | 落锁 `cubic-bezier(0.18, 1.18, 0.32, 1)`；提示 `cubic-bezier(0.22, 1, 0.36, 1)` | 落锁 `420 / 24 / 0.8` | 锁定圆标 `scale(0.84) → scale(1)`；「已固定位置」胶囊 `translateY(6px) opacity: 0 → translateY(0) opacity: 1`（停留严格对齐 `DRAG_AUTO_LOCK_TOAST_MS: 1800`） |
| **AI 生成思考态微光（Shimmer）** | `1800ms` 周期循环 | `linear infinite` | N/A | 沿 `115deg` 斜向平移伪元素流光带：`linear-gradient(115deg, transparent 30%, color-mix(in srgb, var(--sd-accent) 22%, rgba(255,255,255,0.28)) 50%, transparent 70%)`，`translateX(-100%) → translateX(100%)` |

### 5.5 `reducedMotion == true` 无障碍降级规则

当 `ThemeState.reducedMotion === true` 或 `@media (prefers-reduced-motion: reduce)` 成立时，强制执行：
1. **零位移与零弹簧缩放**：严格关闭所有缩放与位移变换——包括桌面小组件悬浮 `scale(1.02)`（Web 与原生 `NSGlassEffectView` 同步禁用缩放）、左侧文件夹按钮 `scale(1.08)`、右侧快捷按钮 `scale(1.05)`、按压缩放、右键菜单、编辑模式「完成」胶囊、锁圆标、HUD 与组件重排的一切 `scale`/`translate` 与弹性过冲（统一锁定 `transform: none`）。
2. **统一柔和淡入淡出与静态边框反馈**：所有进退场、悬浮按钮提亮（如右侧按钮 `opacity: 0.82 → 1.0`）与卡片悬浮反馈仅保留柔和边框高光加强及纯 `opacity` 过渡，固定 `120ms linear`（右键菜单 `100ms linear`）。
3. **关闭 AI 扫光与端口呼吸脉冲动画**：停止思考态微光平移循环与 `dev_ports` 运行指示点呼吸扩散动画，改以静态高亮细描边（`border-color: color-mix(in srgb, var(--sd-accent) 55%, transparent)`）、静态翡翠绿圆点与明确文字状态（「思考中…」「生成中…」）指示进度。

---

## 6. `LiquidGlassTokenMap` 契约全表与沙箱注入规范

以下 19 项 CSS 变量与 [theme-tokens.schema.json](../shared/widget-schema/theme-tokens.schema.json) 保持 100% 键名与类型兼容，由前端主题引擎根据 `ThemeState` 实时计算并同步注入 Canvas `:root` 及所有沙箱微组件 `iframe`。在真机 `native` 模式（`reducedTransparency == false`）下，19 项变量照常注入以保证前景文字、强调色、同心圆角、字体栈与沙箱完全一致；同时通过第 1.6 节规则，仅桌面底层小组件（`.sd-glass-subtle`）将自身背景、模糊与阴影覆写为透明以交由底层 `NSGlassEffectView(.clear)` 独立折射，而叠加于小组件之上的浮层（右键菜单、历史抽屉、拖拽提升卡与顶层悬浮胶囊）在底层 `NSGlassEffectView(.regular)` 之外保留 Web 磨砂遮蔽层以阻断底层小组件与沙箱 `<iframe>` 文本穿透。

| CSS Token | 暗色基准值 (`wallpaperTone: "dark"`, `L <= 0.22`) | 亮色基准值 (`wallpaperTone: "light"`, `L >= 0.75`) | 降低透明度降级态（暗 / 亮） |
| :--- | :--- | :--- | :--- |
| `--sd-glass-bg` | `rgba(22, 24, 30, 0.46)` | `rgba(252, 253, 255, 0.34)` | `#242428` / `#FAFAFC` |
| `--sd-glass-bg-subtle` | `rgba(18, 20, 26, 0.28)` | `rgba(255, 255, 255, 0.16)` | `#1C1C1F` / `#F5F5F7` |
| `--sd-glass-bg-elevated` | `rgba(26, 28, 36, 0.58)` | `rgba(254, 254, 255, 0.48)` | `#2C2C32` / `#FFFFFF` |
| `--sd-glass-blur` | `24px` | `24px` | `0px` / `0px` |
| `--sd-glass-saturate` | `185%` | `185%` | `100%` / `100%` |
| `--sd-glass-specular-border` | `rgba(255, 255, 255, 0.24)` | `rgba(255, 255, 255, 0.68)` | `rgba(255, 255, 255, 0.20)` / `rgba(15, 23, 42, 0.16)` |
| `--sd-glass-inner-glow` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.28), inset 0 -0.5px 0 0 rgba(255, 255, 255, 0.08)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.80), inset 0 -0.5px 0 0 rgba(15, 23, 42, 0.07)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.10)` / `inset 0 1px 0 0 rgba(255, 255, 255, 0.85)` |
| `--sd-glass-shadow` | `0 16px 40px -6px rgba(0, 0, 0, 0.34), 0 2px 8px 0 rgba(0, 0, 0, 0.20)` | `0 16px 36px -6px rgba(15, 23, 42, 0.13), 0 2px 8px 0 rgba(15, 23, 42, 0.07), 0 0 0 0.5px rgba(15, 23, 42, 0.10)` | `0 14px 32px -6px rgba(0, 0, 0, 0.50), 0 2px 6px 0 rgba(0, 0, 0, 0.30)` / `0 12px 28px -6px rgba(15, 23, 42, 0.16), 0 2px 6px 0 rgba(15, 23, 42, 0.10)` |
| `--sd-text-primary` | `rgba(255, 255, 255, 0.95)` | `rgba(15, 23, 42, 0.92)` | 同左 |
| `--sd-text-secondary` | `rgba(255, 255, 255, 0.80)` | `rgba(15, 23, 42, 0.72)` | 同左 |
| `--sd-accent` | `#409CFF`（或原生 `accentColor`） | `#0062CC`（或原生 `accentColor`） | 同左 |
| `--sd-success` | `#32D74B` | `#157A34` | 同左 |
| `--sd-warning` | `#FFD60A` | `#9A5200` | 同左 |
| `--sd-danger` | `#FF6961` | `#C90016` | 同左 |
| `--sd-radius-outer` | `22px` | `22px` | `22px` / `22px` |
| `--sd-radius-inner` | `14px` | `14px` | `14px` / `14px` |
| `--sd-radius-pill` | `9999px` | `9999px` | `9999px` / `9999px` |
| `--sd-font-sans` | `-apple-system, BlinkMacSystemFont, "SF Pro Text", "SF Pro Display", "Helvetica Neue", sans-serif` | 同左 | 同左 |
| `--sd-font-mono` | `"SF Mono", ui-monospace, SFMono-Regular, Menlo, Monaco, monospace` | 同左 | 同左 |

**沙箱微组件视觉强约束（宿主自动注入 + LLM Prompt 约束）**：
- 沙箱 `iframe` 的 `html, body` 默认背景必须为 `transparent`，由外层宿主（真机 `NSGlassEffectView` / `mock` 清玻璃卡片）承载 Liquid Glass 外壳，内容直接以 `14px` 内边距铺陈，严禁自带不透明网页卡片底框、窗口标题栏或整块厚重灰框；
- 严禁加载外部字体或写死未经 Token 映射的 `#000`/`#fff` 文本色。

---

## 7. 视觉验收红线清单（QA `tests/visual/` 与真机验收核验标准）

QA 在 `tests/visual/` 执行截图回归与真机基线审阅时，覆盖核心矩阵：**2 套外观（Dark / Light） × 3 类壁纸（Dark / Light / Vibrant） × 3 种分辨率（1440×900 / 1728×1117 / 2560×1440）** + **3 种交互态（桌面卡片悬浮放大 / 右键菜单展开 / 编辑模式）** + **2 项无障碍降级态（`reducedTransparency` / `reducedMotion`）**，逐项核对以下 13 条红线（任意一条不通过即判定视觉验收失败）：

1. **[双层原生融合分层原则 & 浮层磨砂遮蔽]** 真机 `native` 模式（`reducedTransparency: false`）下，**仅桌面底层小组件卡片（`.sd-glass-subtle`）**在 DOM 计算样式中满足 `background-color: rgba(0, 0, 0, 0)` 且 `backdrop-filter: none`，由底层 `NSGlassEffectView(.clear)` 独立呈现真实硬件折射、零双重发灰；叠加于小组件之上的浮层——右键菜单（`.sd-context-menu`）、历史抽屉（`.sd-history-drawer`）、拖拽提升态 `.sd-glass-regular` 与顶层悬浮胶囊（`.sd-glass-pill`）——在 **`native` 与 `mock` 模式下**（`reducedTransparency: false`）均具备有效 `backdrop-filter`（`blur(28px) saturate(185%)`）与高可读磨砂遮蔽底色（右键菜单 `alpha >= 0.80`，浮层抽屉/拖拽提升卡/顶层胶囊 `alpha >= 0.74`）且 `text-shadow: none`，覆盖密集小组件文字或沙箱 `<iframe>` 时零文字穿透与混叠；全 DOM 巡检确认任意玻璃卡片与悬浮胶囊内部子元素保持零嵌套 `backdrop-filter`；浏览器 `mock` 亮色浅壁纸场景下，桌面底层卡片清玻璃基色不透明度 `<= 0.20`（饱和度统一 `175%`），壁纸纹理清晰可见、不呈乳白网页卡。
2. **[桌面态极度纯净]** 桌面常态（`desktop`）画布除小组件本身外，**零调试状态条、零亮度/模式遥测胶囊、零全局刷新条**；真机模式不出现 `MockPreviewBar`。
3. **[Apple Tinted Liquid Glass 彩色模块与可读性]** 5 大内置模块准确落地对应微染色与专属图形（`project_pods` `#0A84FF`、`quick_note` `#FF9F0A` + 顶部 `2px` 暖金细饰条、`dev_ports` `#30D158` + 动态指示点 + 框架微标签、`context_brief` `#8944FF` + 彩色火花与主线圆点、`inbox_dock` `#32ADE6` + 截图 `#BF5AF2` / PDF `#FF453A` / 通用 `#32ADE6` 彩色芯片）；真机 `NSGlassEffectView.tintColor` 严格控制 `Light 0.10 / Dark 0.14` 低透，全壁纸下主/次文本对比度 **≥ 4.5:1**。
4. **[Apple 原生无冗余骨架与常态可单击按钮]** 桌面常态小组件**零窗口式标题栏、零网格坐标文字、零常态裸露锁图标、零整卡包裹的灰色 `GlassInset` 大方框**；内容以 `14px` 内边距直接排布，列表行常态透明、Hover 浮现轻底；`project_pods` 每行左侧 `26×26px`（圆角 `8px`）彩色蓝文件夹按钮显眼且单次点击直达 Finder（悬浮 `scale(1.08)`），右侧 Finder / iTerm2 按钮常态柔透可见（`opacity: 0.82`，`pointer-events: auto` 严禁遮断点击），悬浮升至 `1.0` + `scale(1.05)`。
5. **[桌面常态悬浮放大与原生零重影同步]** 桌面常态悬浮任意小组件（非拖拽、非编辑、`reducedMotion: false`）时，Web 卡片以 `200ms cubic-bezier(0.22, 1.12, 0.36, 1)` 围绕中心平滑缩放至 `scale(1.02)` 并提亮 1px 镜面边缘高光；外层热区维持未缩放基准矩形上报 `isHovered: true`，真机原生 `NSGlassEffectView` 以同等 `200ms` 居中放大 `1.02×` 严丝合缝贴合、零错位零闪烁。
6. **[三层材质层级分明]** 同一画面出现桌面卡片（`.clear` / Subtle）、右键菜单（`.regular` / Regular）与悬浮胶囊（`.regular` / Floating Pill）时，通透度、轮廓锐度与层级关系清晰递增。
7. **[镜面高光与同心圆角几何]** Retina `@2x` 截图放大核验：外层小组件 `22px`、右键菜单 `14px`（内边距 `6px`）、行项 `8px`、胶囊 `9999px` 严格共圆心，1px 镜面描边无锯齿断角；亮色配纯白壁纸时 `0.5px` 冷灰微环清晰可见、边缘不融化。
8. **[全壁纸对比度 ≥ 4.5:1]** Dark/Light × Dark/Light/Vibrant 全部 6 组壁纸场景下，5 类彩色微染模块与中性卡片的主文本、次文本及彩色框架微标签经合成区域取色计算对比度均 **≥ 4.5:1**，无荧光渗色与吞字现象。
9. **[右键上下文菜单达标与零穿透遮蔽]** 菜单（`.sd-context-menu`）宽度严格为 `188px`、圆角 `14px`、项高 `26px`、内边距 `6px`，包含「编辑桌面…」「锁定/解除锁定」「小/中/大（带激活勾选）」「专属动作」「收纳」分组与清晰 `1px` 分割线；在 `native` 与 `mock` 模式下（`reducedTransparency: false`）均具备有效 `backdrop-filter: blur(28px) saturate(185%)` 与高可读磨砂遮蔽底色（`alpha >= 0.80`，规范基准 Light `rgba(246, 247, 251, 0.84)` / Dark `rgba(30, 32, 40, 0.84)`），保留内发光斜角与多层环境投影且 `text-shadow: none`（`reducedTransparency: true` 降级为 Light `#FAFAFC` / Dark `#242428` 100% 不透明实面且 `backdrop-filter: none`），覆盖密集小组件文字或沙箱 `<iframe>` 时零文字穿透与混叠；Hover 呈系统强调色高亮；在屏幕四角右键触发时自动向内翻转不裁切出屏。
10. **[编辑模式视觉与交互达标]** 进入编辑模式后无全屏黑幕；卡片呈现柔和强调轮廓；左上角出现未被裁切的 `24×24px` 锁定/解锁圆标（锁定态实心强调色）；右下角出现贴合 `22px` 弧度的精致圆弧缩放手柄（`28×28px` 热区）；顶部居中 `top: 16px` 显示高度 `34px` 的极简「完成」胶囊；拖拽/缩放时仅显示 `22px` 圆角吸附虚框；退出编辑态后所有编辑控件瞬间归零恢复纯净桌面。
11. **[排版截断与等宽防抖]** Git 变更数、端口号、文件体积与时间戳均渲染为 `SF Mono` + `tabular-nums`，数值位数变动时相邻元素零水平跳动；超长文本严格单行省略或限行截断，不撑破卡片边界。
12. **[沙箱微组件视觉融合]** 沙箱 `iframe` 渲染的自定义微组件与内置组件同源消费 19 项 Token，透明承接底层液态玻璃，无异质纯色网页框或暗/亮切换滞后残留。
13. **[无障碍降级与零嵌套模糊]** `reducedTransparency: true` 时原生透明关闭且 DOM 全部 `backdrop-filter: none`，切为 100% 不透明微染实面且深/浅对比度 **≥ 6:1**；`reducedMotion: true` 时关闭一切缩放变换（含小组件悬浮 `1.02×`、文件夹按钮 `1.08×`、快捷按钮 `1.05×` 及原生缩放同步）与端口呼吸/AI 扫光动画，仅保留柔和边框与透明度变化；全 DOM 巡检确认任意玻璃卡片与悬浮胶囊内部子元素零嵌套 `backdrop-filter`（含嵌套 `.sd-glass-card .sd-glass-pill` 与 `.sd-glass-pill .sd-glass-pill`）。
