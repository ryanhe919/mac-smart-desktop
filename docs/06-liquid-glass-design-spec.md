# SmartDesktop Apple Liquid Glass 视觉与交互设计规格书

> **文档状态**：**`OhMyMac` 统一液态玻璃视觉体系定稿（Unified Liquid Glass Visual System）** + M2 对话助手与 L1–L4 全链路智能体系视觉交互规范（全仓共享 `OhMyMacTheme` 自适应语义色板 · 原生设置窗口 7 分页浮空天冰折射侧边栏 + `MacGroup` 18pt 双镜面卡片 + `GlassSurfaceCard` Hero + `MacButtonStyle` 蓝宝石渐变主胶囊 + `GlassSegmentedBar` 滑块分段栏 · 首次启动引导窗口 `560×500pt` `macSheetSurface` 26pt 容器升级 · Web 画布双层原生融合 + 浮层 Web 磨砂遮蔽 + 双层镜面轮廓锐度 + 蓝宝石渐变主胶囊跨端统一；前端 / 原生 1:1 落地 & QA 视觉验收单一事实源）  
> **数据契约**：[theme-tokens.schema.json](../shared/widget-schema/theme-tokens.schema.json)（19 项 `--sd-*` 字段名、类型与 `ThemeState` **100% 向后兼容，零字段增删**；V0.4+ 小组件级样式由 `WidgetBaseProperties.appearance` 与宿主局部运行时 `--sd-card-*` 变量承载）  
> **关联文档**：[01-product-design.md](./01-product-design.md) · [02-architecture.md](./02-architecture.md) · [03-code-structure-and-standards.md](./03-code-structure-and-standards.md)  
> **演进规范与关联 ADR**：第 0–9 节为既有 `OhMyMac` 统一液态玻璃基线定稿（其中 §5.5 对话助手实时流式思考与步进执行轨迹 `.sd-assistant-trace` 衔接 **`ADR-0012`**）；**第 10–12 节为 V0.4+ 小组件多风格预设、模糊感背景图片、样式工坊、Rust 插件全链路交互、高阶微动效与桌面美学演进规范**，跨层架构契约分别衔接 `ADR-0009`（Rust 插件 SDK、双向 NDJSON-RPC v2 与 AI 契约先行管线）、`ADR-0010`（免安装便携 Rust 工具链与 Inside-Out 签名分发）与 `ADR-0011`（`WidgetAppearance` 外观契约、`smartdesktop://assets/<assetId>` 预烘焙资产流与 `style_widget` AI 换肤工具）；**第 13 节为统一小组件标准脚手架槽位视觉规范（Widget Scaffold Slot Anatomy）**，跨层脚手架契约衔接 **`ADR-0014`** 与 [07-widget-scaffold-standard.md](./07-widget-scaffold-standard.md)。

---

## 0. 核心执行纪律

1. **双层原生融合分层原则（底层透明折射 + 浮层 Web 磨砂遮蔽）**：
   - **桌面底层卡片（`.sd-glass-subtle`）**：在真机 macOS 26+（`native` 模式，`reducedTransparency == false`）下因桌面网格互不重叠且下方仅为桌面壁纸，继续严格保持 `background: transparent; backdrop-filter: none; box-shadow: none`，由底层原生 **`NSGlassEffectView(.clear)`** 独立承担真实硬件折射与壁纸模糊，零双重发闷；严禁在桌面底层小组件上叠加「原生玻璃 + CSS 乳白底」。
   - **叠加于小组件之上的浮层表面（Web Frosted Occlusion Shield）**：由于双层窗口架构中原生 `NSGlassEffectView` 位于 `WKWebView` 底层，仅能折射与模糊窗口背后的桌面壁纸、**无法模糊或遮蔽 `WKWebView` 内部浮层下方的小组件 DOM 与沙箱 `<iframe>` 文本**，因此凡叠加于小组件之上的浮层表面（右键上下文菜单 `.sd-context-menu`、历史收纳抽屉 `.sd-history-drawer`、悬浮对话助手面板 `.sd-assistant-thread`、顶/底顶层悬浮胶囊 `.sd-glass-pill` 及拖拽提升态 `.sd-glass-regular`）在真机 `native` 模式（`reducedTransparency == false`）下，底层继续复用 `NSGlassEffectView(.regular)` 折射壁纸，同时在 Web 层保留**高可读磨砂遮蔽层（Web Frosted Occlusion Shield）**：主动开启 `backdrop-filter: blur(28px) saturate(185%)` 模糊其下方 `WKWebView` 内的小组件 DOM / 沙箱 `<iframe>` 文本，叠加与 `OhMyMacTheme` 统一冷清基调的高通透磨砂底衬与轻量悬浮投影（并关闭 `text-shadow` 以保持原生菜单与对话正文锐利），彻底阻断底层小组件文字透出与混叠。
   - **浏览器 / Playwright 视觉验收模式（`mock` 模式）及 macOS < 26 降级态**：桌面底层小组件使用**高通透清玻璃 CSS 拟真**，显著压低浅色白雾不透明度让壁纸纹理清晰透出；右键菜单、历史抽屉、悬浮对话助手面板、拖拽提升卡与顶层悬浮胶囊同步启用高可读磨砂遮蔽层，确保跨模式视觉一致与零文字穿透。
2. **桌面极度纯净与 Apple WidgetKit 富质感并重原则**：
   - **桌面常态严禁出现任何调试状态条、遥测胶囊或模式指示栏**（如 `桌面态 · 亮色 · L 0.16 · 刷新信号`），所有遥测与运维控制统一收敛至菜单栏设置窗口；
   - **严禁窗口式标题栏、网格坐标文字、常态裸露锁图标与整卡厚重死灰外包框**；同时告别「两行孤字浮在空框里」的单调平面感，通过极轻语义顶栏微标 + 右侧状态微胶囊、Spotlight 英雄卡片内衬、柔和内衬行卡、分类彩色渐变徽标与 Bento 瓷砖微卡建立饱满克制的 Apple WidgetKit 层次质感。
3. **零硬编码、跨端视觉统一与单层模糊红线**：`canvas/` 与 `macos/` 原生设置/引导窗口共享 `OhMyMacTheme` 冷清冰蓝液态玻璃视觉体系；`canvas/` 所有组件及 AI 沙箱微组件严禁写死纯色网页底框或杂乱阴影，统一消费 `LiquidGlassTokenMap` 的 19 个 `--sd-*` 变量与 `canvas/src/design-system/` 原语；**任何玻璃卡片与浮层面板内部子元素（英雄内衬卡、列表行卡、状态胶囊、框架徽章、Bento 瓷砖、暖金顶带、沙箱内 11 项交互与排版原语、Rust 插件门禁卡内部按钮，以及对话面板 `.sd-assistant-thread` 内的消息气泡、实时思考与执行轨迹 `.sd-assistant-trace` 及其切换条/步骤时间轴/思考内衬/工具行/子日志、工具胶囊 `.sd-tool-chip`、一键创意提案胶囊 `.sd-assistant-proposal-chip`、锁定确认卡 `.sd-locked-confirm-card` 与轻胶囊按钮）严禁嵌套 `backdrop-filter`**，仅允许使用半透明内衬底色、0.5px–1px 镜面内描边、蓝宝石渐变填充、彩色微光点缀与层次排版。
4. **4-4-4 黄金 Bento 构图与可视化美学门禁纪律**：所有自动规划与「AI 美化布局」必须遵循 12×8 网格对称 4-4-4 黄金三栏构图（覆屏 ≤ 38% / ≤ 36 格），彻底消灭轨道锯齿错位与 1 格孤岛裂缝，并经五维 100 分可视化美学评审标尺检验（**≥ 82 分且零 P0 高危缺陷**准予呈现，不达标自动精修）。
5. **无障碍一等公民**：实时响应原生 `theme.updated` 推送的 `reducedTransparency` 与 `reducedMotion`，关闭透明与弹簧缩放时保证高对比清晰可读（常规 ≥ 4.5:1，降级实面 ≥ 6:1）。

### 0.1 全仓统一自适应语义色板（`OhMyMacTheme` Alignment）

为使 SmartDesktop 的 **macOS 原生窗口（Settings / Onboarding）** 与 **Web 桌面画布（Canvas / Overlays / Controls）** 呈现一体化的冷清天冰 Apple Liquid Glass 质感，全仓共享以下自适应语义色板（原生侧直接定义于 `SmartDesktopTheme` / `OhMyMacTheme` 对齐常量表，Web 侧映射至现有 19 项 `--sd-*` 契约与内部运行时变量，**绝不改动 `theme-tokens.schema.json` 契约结构**）：

| 语义角色 | Token 标识（Native / 映射） | Light（浅色外观） | Dark（深色外观） | 跨端职责与 WCAG 核验 |
| :--- | :--- | :--- | :--- | :--- |
| **主窗口底板** | `panel` | `#FCFCFD`（`rgb(252,252,253)`） | `#1B1D22`（`rgb(27,29,34)`） | 原生 Settings 详情画布 & Onboarding `macSheetSurface` 底色；Web 降透明 Regular 实面（L）/ Subtle 实面（D） |
| **卡片实面纸底** | `paper` | `#FFFFFF`（`rgb(255,255,255)`） | `#25282E`（`rgb(37,40,46)`） | 原生 `MacGroup` 降透明实面 & 次级按钮混合底；Web 降透明 Floating Pill 实面（L / D） |
| **柔和次级底面** | `soft` | `#F3F5F8`（`rgb(243,245,248)`） | `#23262D`（`rgb(35,38,45)`） | 原生内嵌柔光区；Web 降透明 Subtle 实面（L）/ Regular 实面（D） |
| **输入与轨道底** | `field` | `#EDF0F4` | `#30333A` | 原生输入框 / 分段轨道降透明底；Web 降透明内嵌控件底 |
| **内容选中柔底** | `selection` | `#E2EFFF` | `#1C426D` | 内容行 / 列表项轻高亮底 |
| **浮空天冰侧边栏** | `sidebar` | `#E9F1FB` | `#272C3A` | 原生设置窗口浮空内嵌圆角同心侧边栏基底色 |
| **侧边栏选中底** | `sidebarSelection` | `#C3DDFF` | `#2362A5` | 侧边栏非玻璃 / 降透明回退选中胶囊填充（按 `0.75` L / `0.40` D 叠于 `sidebar` 之上，与 `sidebarLabel` 对比度 L **6.0:1** / D **7.12:1**） |
| **侧边栏选中字** | `sidebarLabel` | `#004EA9` | `#B4DAFF` | 原生侧边栏激活项文字色（配合 `accentBlue` 图标） |
| **主正文墨色** | `ink` | `#171A21` | `#F1F4FA` | 全仓主标题与正文前景色（on `panel` L **16.98:1** / D **15.30:1**；on `paper` D **13.41:1**） |
| **次要说明文字** | `detail` | `#4C5667` | `#C0C8D6` | 全仓副标题、路径、元信息与未选中侧边栏图标（on `paper` L **7.41:1** / D **8.77:1**） |
| **品牌强调蓝** | `accentBlue` | `#005BC6` | `#80BEFF` | 链接按钮、激活侧边栏图标、默认 `--sd-accent` 回退值（on `paper` L **6.34:1** / D **7.55:1**） |
| **蓝宝石主按钮** | `primaryButton` | `#0064D9` | `#0066DE` | 原生 `MacButtonStyle(.primary)` 与 Web 主胶囊按钮垂直渐变底 `[accent@0.92 → accent]`（配 `#FFFFFF` 字 L **5.49:1** / D **5.31:1**；降透明 L 可加深至 `#0052B4` 达 **7.27:1**） |
| **危险主按钮** | `destructiveButton` | `#BE2D32` | `#BE2D32` | 原生与 Web 不可逆破坏性操作主按钮填充（配 `#FFFFFF` 字 **5.82:1**） |
| **安全翡翠绿** | `safeEmerald` | `#087344` | `#6DE6AC` | 成功 / 在线 / 已授权语义色（on `paper` L **5.92:1** / D **9.54:1**） |
| **警示琥珀金** | `brewAmber` | `#935000` | `#FFC477` | 警告 / 待授权 / 未提交语义色（on `paper` L **6.20:1** / D **9.44:1**） |
| **异常珊瑚红** | `dangerCoral` | `#BD2829` | `#FF938B` | 错误 / 已拒绝 / 熔断语义色（on `paper` L **6.00:1** / D **6.89:1**） |
| **工程靛蓝** | `storeIndigo` | `#525BCA` | `#AEB1FF` | AI / 工程能力与侧边栏微光辅色 |
| **扩展紫罗兰** | `caskViolet` | `#7541BC` | `#CBACFF` | 插件 / 助手智能点缀辅色 |
| **细分割线** | `line` | `rgba(36, 49, 75, 0.105)`（`0x24314B`） | `rgba(228, 238, 255, 0.105)`（`0xE4EEFF`） | 原生 `MacRule`（`0.75pt`）、侧边栏 Hover 底与冷调细分割线 |
| **外框描边** | `edge` | `rgba(34, 47, 78, 0.13)`（`0x222F4E`） | `rgba(242, 247, 255, 0.13)`（`0xF2F7FF`） | 侧边栏外描边、`MacGroup` 降透明描边、次级按钮 `0.85pt` 描边与冷调轮廓 |
| **暗幕基色** | `veil` | `#171E2A` | `#000000` | 模态暗幕与投影基色 |

---

## 1. 双层原生融合渲染与三层液态玻璃材质规范

### 1.1 双模式渲染分工对照表（`native` 真机融合 vs `mock` 清玻璃拟真）

画布根节点通过 `data-render-surface="native" | "mock"` 区分渲染通道（当系统处于 macOS 26+ 且原生玻璃背板已挂载、且 `reducedTransparency == false` 时启用 `native`；浏览器/Playwright 验收、macOS < 26 降级或尚未挂载背板时启用 `mock`）：

| 表面角色 | 真机 macOS 26+ 原生底层 (`NSGlassEffectView`) | Web 画布 `native` 模式 (`data-render-surface="native"`) | 浏览器 / Playwright `mock` 模式 & macOS < 26 降级 |
| :--- | :--- | :--- | :--- |
| **桌面常态小组件**<br>(`Subtle Glass` / `.sd-glass-subtle`) | `NSGlassEffectView(style: .clear)`<br>`cornerRadius = 22px`，按模块可选挂载极低透 `tintColor`（`alpha 0.10(Light) / 0.14(Dark)`，见 §1.7），由系统直接完成硬件折射与壁纸透光；常态悬浮 `isHovered: true` 时同步以 `200ms` 居中放大 `1.02×` | `background: transparent`<br>`backdrop-filter: none`<br>`box-shadow: none`<br>仅保留极轻 1px 高光描边 + 高对比文字/彩色图标 + 极轻光学防淹没 `text-shadow`；常态悬浮围绕中心平滑缩放 `scale(1.02)` | 高通透清玻璃 CSS 拟真（亮色浅壁纸 `alpha = 0.16`，暗色深壁纸 `alpha = 0.28`），按 §1.7 叠加克制 `145deg` 模块语义微染渐变，圆角 `22px` |
| **右键上下文菜单**<br>(`Regular Liquid Glass` / `.sd-context-menu`) | `NSGlassEffectView(style: .regular)`<br>`cornerRadius = 14px`，跟随菜单弹出坐标同步挂载与销毁（仅折射桌面壁纸） | **高可读菜单磨砂遮蔽层**（`reducedTransparency == false`，对齐 `OhMyMacTheme`）：<br>`backdrop-filter: blur(28px) saturate(185%)`<br>Light：`rgba(252, 252, 253, 0.84)` / Dark：`rgba(35, 38, 45, 0.84)`<br>保留双层镜面描边、内发光斜角与多层环境投影（`var(--sd-glass-inner-glow), var(--sd-glass-shadow)`），`text-shadow: none` + 强调色菜单项高亮；<br>`reducedTransparency == true` 降级为 100% 不透明实面（Light `#FCFCFD` `rgb(252, 252, 253)` / Dark `#23262D` `rgb(35, 38, 45)`）且 `backdrop-filter: none` | **与 `native` 双模式统一**采用高可读菜单磨砂遮蔽层（`reducedTransparency == false`）：`backdrop-filter: blur(28px) saturate(185%)`，Light `rgba(252, 252, 253, 0.84)` / Dark `rgba(35, 38, 45, 0.84)`，圆角 `14px`，保留镜面描边、内发光与多层环境投影、`text-shadow: none`；`reducedTransparency == true` 降级为 Light `#FCFCFD` / Dark `#23262D` 且 `backdrop-filter: none` |
| **历史收纳抽屉 / 悬浮对话助手面板 / 编辑态拖拽提升小组件**<br>(`Regular Liquid Glass` / `.sd-history-drawer` · `.sd-assistant-thread` & 拖拽态 `.sd-glass-regular.sd-widget-dragging`) | `NSGlassEffectView(style: .regular)`<br>`cornerRadius = 22px`（历史抽屉与悬浮对话面板展开时按 `data-hit-id` 同步挂载与销毁；拖拽小组件实时由 `.clear` 切至 `.regular` 并逐帧同步坐标，松手恢复 `.clear`） | **浮层面板磨砂遮蔽层**（`reducedTransparency == false`，对齐 `OhMyMacTheme`）：<br>`backdrop-filter: blur(28px) saturate(185%)`<br>Light：`rgba(252, 252, 253, 0.78)` / Dark：`rgba(27, 29, 34, 0.78)`<br>保留双层镜面描边、内发光斜角与多层悬浮投影（`var(--sd-glass-inner-glow), var(--sd-glass-shadow)`），`text-shadow: none`；<br>对话面板内部所有气泡、工具胶囊、确认卡与按钮一律 `backdrop-filter: none; box-shadow: none`（见第 5.5 节）；拖拽提升态 `.sd-glass-regular` 同步采用该磨砂遮蔽层并叠加编辑态强调微光轮廓（见第 5.3 节），防止拖过其他卡片/沙箱 `<iframe>` 时文字混叠，松手即恢复 `.sd-glass-subtle` 透明融合 | 历史抽屉与悬浮对话面板与 `native` **双模式统一**采用同等浮层面板磨砂遮蔽层（`backdrop-filter: blur(28px) saturate(185%)`，Light `rgba(252, 252, 253, 0.78)` / Dark `rgba(27, 29, 34, 0.78)`，圆角 `22px`，保留内发光与悬浮投影、`text-shadow: none`）；拖拽提升态 `.sd-glass-regular.sd-widget-dragging` 同步升级至该浮层磨砂遮蔽层，松手恢复 `.sd-glass-subtle` 清玻璃；`reducedTransparency == true` 降级为 Light `#FCFCFD`（`rgb(252, 252, 253)`）/ Dark `#23262D`（`rgb(35, 38, 45)`）且 `backdrop-filter: none` |
| **顶层悬浮胶囊（编辑「AI 美化布局」/「完成」/「抽屉 (N)」三胶囊 / Smart Prompt Bar / 状态胶囊 / 轻提示 / 建议芯片）**<br>(`Floating Pill Glass` / 顶层 `.sd-glass-pill`：`.sd-edit-beautify-pill` · `.sd-edit-done-pill` · `.sd-edit-drawer-pill` · `.sd-prompt-bar` · `.sd-prompt-status-pill` · `.sd-floating-toast` · `.sd-prompt-suggestion-chip`) | `NSGlassEffectView(style: .regular)`<br>`cornerRadius = height / 2`（全胶囊圆角；**底部非交互轻提示 `.sd-floating-toast` 设为 `hitRegion={false}`，纯 Web 呈现、不挂载原生 `.regular` 玻璃底座**） | **顶层胶囊磨砂遮蔽层**（`reducedTransparency == false`，对齐 `OhMyMacTheme`）：<br>`backdrop-filter: blur(28px) saturate(185%)`<br>Light：`rgba(255, 255, 255, 0.76)` / Dark：`rgba(37, 40, 46, 0.76)`<br>保留镜面描边、胶囊内发光与多层悬浮投影（`var(--sd-glass-inner-glow), var(--sd-glass-shadow)`），`text-shadow: none`；<br>**严守单层模糊红线**：嵌套在 `.sd-glass-card` 或 `.sd-glass-pill` 内部的次级 `.sd-glass-pill` 强制 `backdrop-filter: none; box-shadow: none` | 叠加于画布/小组件之上的顶层悬浮胶囊**同步采用**高可读胶囊磨砂遮蔽层（`backdrop-filter: blur(28px) saturate(185%)`，Light `rgba(255, 255, 255, 0.76)` / Dark `rgba(37, 40, 46, 0.76)`，圆角 `9999px`，保留胶囊内发光与悬浮投影、`text-shadow: none`）；`reducedTransparency == true` 降级为 Light `#FFFFFF` / Dark `#25282E` 且 `backdrop-filter: none`；嵌套次级 `.sd-glass-pill` 同左强制 `backdrop-filter: none; box-shadow: none` |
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

### 1.4 降低透明度降级态（`reducedTransparency: true`，真机与 Mock 统一生效，全面对齐 `OhMyMacTheme`）

> 此时真机侧同步隐藏/关闭原生 `NSGlassEffectView` 透明效果，Web 侧关闭所有实时模糊（`backdrop-filter: none`，`--sd-glass-blur: 0px`，`--sd-glass-saturate: 100%`）与光学文字阴影，切换为 100% 不透明高对比度冷调磨砂实面（Light `#F3F5F8` / `#FCFCFD` / `#FFFFFF`，Dark `#1B1D22` / `#23262D` / `#25282E`），与原生设置/引导窗口色板 100% 统一；**QA `tests/visual/constants.ts` 须同步核验更新后的 Regular 实面计算色 `rgb(252, 252, 253)`（Light）与 `rgb(35, 38, 45)`（Dark）**。

| 外观 | 材质层级 | 实面底色（对齐 `OhMyMacTheme`） | 描边 (`--sd-glass-specular-border`) | 内发光斜角 (`--sd-glass-inner-glow`) | 环境投影 (`--sd-glass-shadow`) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Dark** | Subtle | `#1B1D22`（`panel` · `rgb(27,29,34)`） | `rgba(242, 247, 255, 0.16)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.08)` | `0 8px 20px -4px rgba(0, 0, 0, 0.42), 0 1px 3px 0 rgba(0, 0, 0, 0.28)` |
| **Dark** | Regular | `#23262D`（`soft` · `rgb(35,38,45)`） | `rgba(242, 247, 255, 0.20)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.10)` | `0 14px 32px -6px rgba(0, 0, 0, 0.50), 0 2px 6px 0 rgba(0, 0, 0, 0.30)` |
| **Dark** | Floating Pill | `#25282E`（`paper` · `rgb(37,40,46)`） | `rgba(242, 247, 255, 0.24)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.12)` | `0 18px 40px -8px rgba(0, 0, 0, 0.56), 0 4px 10px 0 rgba(0, 0, 0, 0.34)` |
| **Light** | Subtle | `#F3F5F8`（`soft` · `rgb(243,245,248)`） | `rgba(34, 47, 78, 0.14)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.78)` | `0 6px 18px -4px rgba(23, 30, 42, 0.11), 0 1px 3px 0 rgba(23, 30, 42, 0.07)` |
| **Light** | Regular | `#FCFCFD`（`panel` · `rgb(252,252,253)`） | `rgba(34, 47, 78, 0.16)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.90)` | `0 12px 28px -6px rgba(23, 30, 42, 0.15), 0 2px 6px 0 rgba(23, 30, 42, 0.09)` |
| **Light** | Floating Pill | `#FFFFFF`（`paper` · `rgb(255,255,255)`） | `rgba(34, 47, 78, 0.20)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.96)` | `0 16px 36px -8px rgba(23, 30, 42, 0.18), 0 4px 10px 0 rgba(23, 30, 42, 0.11)` |

### 1.5 行项轻量悬停底、局部按需子容器与 HUD 背板规格

| 组件 / 表面 | 暗色模式 | 亮色模式 | `reducedTransparency: true`（暗 / 亮） |
| :--- | :--- | :--- | :--- |
| **无边框交互行项（默认替代大灰框）** | 常态 `transparent`；Hover `rgba(228,238,255,0.085)`；Active `rgba(228,238,255,0.135)` | 常态 `transparent`；Hover `rgba(36,49,75,0.06)`；Active `rgba(36,49,75,0.105)` | Hover `#2B2F38` / `#E9EDF3`；Active `#343944` / `#DFE5EE` |
| **`GlassInset`（仅限局部缩略图/代码块按需使用，严禁整卡包裹）** | 底色 `rgba(242,247,255,0.045)`（Hover `0.085`），描边 `0.5px solid rgba(242,247,255,0.10)`，禁 `backdrop-filter` | 底色 `rgba(34,47,78,0.035)`（Hover `0.065`），描边 `0.5px solid rgba(34,47,78,0.09)`，禁 `backdrop-filter` | `#2B2E36` / `#EDF0F4`（`field`，描边对齐 `edge`） |
| **HUD 全屏轻虚化背板（Quick Peek Scrim）** | `background: rgba(10,12,16,0.24); backdrop-filter: blur(10px) saturate(130%);` | `background: rgba(242,244,248,0.20); backdrop-filter: blur(10px) saturate(125%);` | `rgba(10,12,16,0.62)` / `rgba(242,244,248,0.68)`（`backdrop-filter: none`） |

### 1.6 Specular Rim（双镜面光学锐度）、`native` 模式覆写与浮层 Web 磨砂遮蔽参考（Retina 防锯齿规范）

为保证 `22px` / `14px` 圆角与 `9999px` 胶囊的镜面斜角描边无锯齿、不断角并呈现与原生 `MacGroup` 一致的**双镜面光学锐度（外 `1px` 方向性镜面描边 `::before` + 内顶缘 `inset 0 1px 0 0` 高光斜角 `--sd-glass-inner-glow`）**，外层玻璃容器通过 `::before` 遮罩层叠加 1px 方向性渐变。在真机 `native` 模式（`reducedTransparency == false`）下，**仅桌面底层小组件（`.sd-glass-subtle`）清空 Web 背景、模糊与投影**以交由底层 `NSGlassEffectView(.clear)` 独立折射；叠加于小组件之上的浮层（`.sd-glass-regular`、`.sd-context-menu`、`.sd-history-drawer`、`.sd-assistant-thread` 与顶层 `.sd-glass-pill`）应用 Web 磨砂遮蔽层（`Web Frosted Occlusion Shield`）阻断底层小组件与沙箱 `<iframe>` 文字穿透，并显式确保嵌套次级 `.sd-glass-pill` 及对话面板内全部气泡、工具胶囊、确认卡与按钮严格维持零二次模糊：

```css
.sd-glass-card::before,
.sd-glass-pill::before {
  content: "";
  position: absolute;
  inset: 0;
  z-index: 2;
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
[data-reduced-transparency="false"] .sd-assistant-thread,
[data-render-surface="native"][data-reduced-transparency="false"] .sd-glass-regular,
[data-reduced-transparency="false"] .sd-glass-regular.sd-widget-dragging,
[data-reduced-transparency="false"] .sd-glass-pill {
  backdrop-filter: blur(28px) saturate(185%);
  -webkit-backdrop-filter: blur(28px) saturate(185%);
  box-shadow: var(--sd-glass-inner-glow), var(--sd-glass-shadow);
  text-shadow: none;
}

/* 2a. 历史收纳抽屉、悬浮对话助手面板与拖拽提升态 .sd-glass-regular 磨砂遮蔽底色（OhMyMacTheme 对齐，alpha = 0.78） */
[data-appearance="light"][data-reduced-transparency="false"] .sd-history-drawer,
[data-appearance="light"][data-reduced-transparency="false"] .sd-assistant-thread,
[data-appearance="light"][data-render-surface="native"][data-reduced-transparency="false"] .sd-glass-regular:not(.sd-context-menu),
[data-appearance="light"][data-reduced-transparency="false"] .sd-glass-regular.sd-widget-dragging {
  background: rgba(252, 252, 253, 0.78);
}
[data-appearance="dark"][data-reduced-transparency="false"] .sd-history-drawer,
[data-appearance="dark"][data-reduced-transparency="false"] .sd-assistant-thread,
[data-appearance="dark"][data-render-surface="native"][data-reduced-transparency="false"] .sd-glass-regular:not(.sd-context-menu),
[data-appearance="dark"][data-reduced-transparency="false"] .sd-glass-regular.sd-widget-dragging {
  background: rgba(27, 29, 34, 0.78);
}

/* 2b. 右键上下文菜单磨砂遮蔽底色（OhMyMacTheme 对齐，alpha = 0.84，独立于通用 .sd-glass-regular） */
[data-appearance="light"][data-reduced-transparency="false"] .sd-context-menu {
  background: rgba(252, 252, 253, 0.84);
}
[data-appearance="dark"][data-reduced-transparency="false"] .sd-context-menu {
  background: rgba(35, 38, 45, 0.84);
}

/* 2c. 顶层悬浮胶囊磨砂遮蔽底色（OhMyMacTheme 对齐，alpha = 0.76） */
[data-appearance="light"][data-reduced-transparency="false"] .sd-glass-pill:not(.sd-glass-card .sd-glass-pill):not(.sd-glass-pill .sd-glass-pill) {
  background: rgba(255, 255, 255, 0.76);
}
[data-appearance="dark"][data-reduced-transparency="false"] .sd-glass-pill:not(.sd-glass-card .sd-glass-pill):not(.sd-glass-pill .sd-glass-pill) {
  background: rgba(37, 40, 46, 0.76);
}

/* 3. 单层模糊硬红线：嵌套在 .sd-glass-card、.sd-assistant-thread 或 .sd-glass-pill 内部的所有次级元素无论 native / mock 一律强制零模糊与零外投影 */
.sd-glass-card .sd-glass-pill,
.sd-glass-pill .sd-glass-pill,
.sd-assistant-thread :is(
  .sd-glass-pill,
  .sd-assistant-msg,
  .sd-assistant-trace,
  .sd-trace-toggle,
  .sd-trace-step,
  .sd-trace-thinking,
  .sd-trace-tool,
  .sd-trace-log,
  .sd-tool-chip,
  .sd-assistant-proposal-chip,
  .sd-locked-confirm-card,
  button
),
[data-reduced-transparency="false"] .sd-glass-card .sd-glass-pill,
[data-reduced-transparency="false"] .sd-glass-pill .sd-glass-pill,
[data-reduced-transparency="false"] .sd-assistant-thread :is(
  .sd-glass-pill,
  .sd-assistant-msg,
  .sd-assistant-trace,
  .sd-trace-toggle,
  .sd-trace-step,
  .sd-trace-thinking,
  .sd-trace-tool,
  .sd-trace-log,
  .sd-tool-chip,
  .sd-assistant-proposal-chip,
  .sd-locked-confirm-card,
  button
) {
  backdrop-filter: none;
  -webkit-backdrop-filter: none;
  box-shadow: none;
}
```

#### 1.6.1 Cursor-Reactive Specular Rim（指针跟随 1px 镜面高光）

为赋予液态玻璃边缘真实的光学反射质感，同时严格不破坏真机 `native` 底层融合与性能红线，`.sd-glass-card` 在指针悬停时启用克制的 **Cursor-Reactive Specular Rim**：

- **触发与节流机制**：悬停 `.sd-glass-card` 时，前端通过 `requestAnimationFrame`（rAF）合帧更新该卡片上的局部运行时自定义属性 `--sd-ptr-x` / `--sd-ptr-y`（相对卡片左上角的指针坐标，单位 `px`），并在宿主节点标注 `data-pointer-active="true"`；指针离开卡片时清除或置为 `"false"` 并取消挂起的 rAF 回调（`--sd-ptr-x` / `--sd-ptr-y` 属局部交互运行时变量，不扩展 `theme-tokens.schema.json` 的 19 项 `--sd-*` 契约）。
- **1px 边缘遮罩叠加**：仅在既有 `::before` 1px 镜面描边遮罩层（`padding: 1px` + `mask-composite: exclude`）上叠加一道局部径向高光，绝不渗入卡片正文内容区：
  - **Dark 模式**：`radial-gradient(220px circle at var(--sd-ptr-x) var(--sd-ptr-y), rgba(255, 255, 255, 0.48) 0%, rgba(255, 255, 255, 0.14) 48%, transparent 72%)` 叠于 `var(--sd-specular-gradient)` 之上；
  - **Light 模式**：`radial-gradient(220px circle at var(--sd-ptr-x) var(--sd-ptr-y), rgba(255, 255, 255, 0.90) 0%, rgba(255, 255, 255, 0.30) 48%, transparent 72%)` 叠于 `var(--sd-specular-gradient)` 之上。
- **双模式兼容与真机红线**：真机 `native` 与浏览器 `mock` 双模式通用；由于高光严格受限于 1px `::before` 遮罩环，**`native` 态桌面底层卡片（`.sd-glass-subtle`）继续 100% 严守 `background: transparent; backdrop-filter: none; box-shadow: none` 红线**，零 Web 底色、零二次模糊、零 Web 外投影。
- **无障碍禁用规则**：当 `ThemeState.reducedMotion === true` 或 `ThemeState.reducedTransparency === true` 时**严格禁用**（不注册 rAF 指针跟踪、不置 `data-pointer-active="true"`、CSS 不叠加径向高光层）。

```css
/* Cursor-Reactive Specular Rim：仅作用于 1px ::before 边缘遮罩；reducedMotion / reducedTransparency 时禁用 */
[data-reduced-motion="false"][data-reduced-transparency="false"]
  .sd-glass-card[data-pointer-active="true"]::before {
  background:
    radial-gradient(
      220px circle at var(--sd-ptr-x, 50%) var(--sd-ptr-y, 50%),
      var(--sd-ptr-rim-peak, rgba(255, 255, 255, 0.48)) 0%,
      var(--sd-ptr-rim-mid, rgba(255, 255, 255, 0.14)) 48%,
      transparent 72%
    ),
    var(--sd-specular-gradient);
}
```

#### 1.6.2 `mock` 态极轻光学质感（内联 SVG 微噪点纹理 + 微色环境辉）

仅在 **`mock` 清玻璃与浮层遮蔽模式（`data-render-surface="mock"` 且 `data-reduced-transparency="false"`）**下叠加两项极轻光学微润饰，以贴近真机硬件玻璃的细腻颗粒与环境折射层次：

1. **防色带内联 SVG 微噪点纹理（Anti-Banding Micro-Grain）**：
   - 在玻璃表面叠加纯内联 `data:image/svg+xml`（`feTurbulence` 高频单色微噪点，零外部资源请求），严格控制 **`fill-opacity <= 0.03`**（推荐 `0.025–0.03`），`pointer-events: none; border-radius: inherit;`，消除清玻璃与平滑渐变壁纸合成时的 8-bit 渐变色带，同时保持正文极度通透无脏感。
2. **模块微色环境辉（Subtle Tint Ambient Glow）**：
   - 携带 `tintColor`（由卡片内部运行时变量 `--sd-widget-tint` 驱动）的 `mock` 态 Subtle 桌面卡片，在原有 `--sd-glass-shadow` 外投影基础上混入一道克制的模块微色环境辉：
     - **常态**：叠加 `0 12px 30px -8px color-mix(in srgb, var(--sd-widget-tint) 10%, transparent)`；
     - **悬停态**：环境辉柔和加强（如提升至 `color-mix(in srgb, var(--sd-widget-tint) 16%, transparent)`），与卡片悬浮轻抬协调呼应。
3. **严格隔离边界**：真机 **`native` 模式**（由系统 `NSGlassEffectView` 独立承担硬件光学折射，严守桌面底层卡片零 Web 底色/模糊/阴影/噪点红线）以及 **`reducedTransparency: true` 降级态**一律**不生效**。

### 1.7 Apple Tinted Liquid Glass 彩色模块色板规范

为打破全桌面单一灰白同质化、赋予每类高频模块直觉化的 Apple 原生彩色辨识度，同时保持液态玻璃通透高级感与严格可读性，5 大内置模块采用 **Apple Tinted Liquid Glass 低透语义微染 + 彩色图形芯片** 方案：

#### 1.7.1 跨模式统一染层与可读性硬纪律

| 渲染模式 | 模块微染实现方式 | 可读性守卫 |
| :--- | :--- | :--- |
| **真机 `native` 模式（macOS 26+）** | 通过 `canvas.updateHitRegions` 上报模块 6 位 Hex `tintColor`，原生侧将其以极低透明度赋给 **`NSGlassEffectView.tintColor`**：**Light `alpha = 0.10` / Dark `alpha = 0.14`**；Web 侧严守 `background: transparent; backdrop-filter: none`，仅在 1px 顶部镜面描边混入 `18%` 模块微色增强边缘光泽 | 系统硬件折射自动平衡明暗；Web 侧正文与次要元信息**一律使用中性高对比 `--sd-text-primary` / `--sd-text-secondary`**，配合 §1.1 光学防淹没 `text-shadow` |
| **`mock` 清玻璃模式（Playwright / macOS < 26）** | 在清玻璃基准底色之上叠加克制的 `145deg` 语义微染渐变：<br>· **Dark**：`linear-gradient(145deg, rgba(R,G,B,0.14) 0%, rgba(R,G,B,0.05) 56%, rgba(R,G,B,0.00) 100%)`<br>· **Light**：`linear-gradient(145deg, rgba(R,G,B,0.10) 0%, rgba(R,G,B,0.03) 56%, rgba(R,G,B,0.00) 100%)`<br>同步按 §1.6.2 叠加极低透内联 SVG 微噪点（`fill-opacity <= 0.03`）并为带 `tintColor` 的 Subtle 卡片外投影混入克制微色环境辉（常态 `color-mix(in srgb, var(--sd-widget-tint) 10%, transparent)`、悬停柔和加强）；`native` 态与 `reducedTransparency: true` 不生效 | 当 Dark 壁纸 `L > 0.22` 或 Light 遇深壁纸时，先按 §2.2 自适应抬升清玻璃底衬再叠微染；经逐色合成测算，暗/亮全壁纸下主文本对比度 **`5.3–13.5:1`**、次文本 **`4.6–6.9:1`**（100% **≥ 4.5:1**） |
| **`reducedTransparency: true` 降级实面** | 在 §1.4 不透明实面底色（`#1B1D22` / `#F3F5F8`）中仅混入极轻语义底色（Dark `6%` / Light `5%`），完整保留彩色图标芯片、顶部细饰条与框架微标签 | 关闭全部透明与渐变渗色，暗/亮正文与次要文本对比度稳居 **≥ 6:1** |
| **通用声明式积木 (`blocks`) / AI 沙箱微组件** | `blocks` 默认启用克制的 **AI Indigo `#5E5CE6`** 微染（原生 `Light alpha = 0.08 / Dark alpha = 0.12`，`mock` 态 `145deg` 极柔靛蓝渐变 Dark `0.12→0.04→0` / Light `0.08→0.025→0`）；AI 沙箱微组件默认省略 `tintColor` 保持纯净中性玻璃，按主题启用微染时必须严守 `Light alpha <= 0.10 / Dark alpha <= 0.14` 上限 | 禁止使用高饱和纯色背景或低对比彩色长文本 |

#### 1.7.2 六类内置模块彩色微染与图形色板总表

| 内置模块 (`template`) | 语义色名与主色 (`tintColor`) | 原生微染 (`NSGlassEffectView.tintColor`) / `mock` 柔染渐变 | 专属彩色图标、内衬微光与高可读微标签参数（全员严格 `backdrop-filter: none`） |
| :--- | :--- | :--- | :--- |
| **活跃项目舱**<br>(`project_pods`) | **Sapphire Blue**<br>`#0A84FF` | 原生：`#0A84FF` @ `alpha 0.10(Light) / 0.14(Dark)`<br>`mock`：柔蓝 `145deg` 渐变（Dark `0.14→0.05→0` / Light `0.10→0.03→0`） | · **顶栏状态胶囊**：如 `3 项目 · 2 改动`，蓝调微透底 Dark `rgba(10,132,255,0.14)` 字 `#8CC8FF` / Light `rgba(10,132,255,0.11)` 字 `#0052AD`；<br>· **首条 Spotlight 英雄内衬**：`30×30px`（圆角 `9px`）立体渐变蓝文件夹徽标（`#42A5FF→#0A84FF→#0066DB`，单击直入 Finder）+ `14px font-semibold` 项目名 + 热度微条（`#0A84FF→#5AC8FA`）+ 内嵌端口/域名徽章与常态可见编辑器 / iTerm2 快捷钮；<br>· **次级行**：`24×24px`（圆角 `7px`）蓝文件夹徽标（单击直入 Finder）+ 柔和行内衬与常态柔透可单击编辑器 / iTerm2 按钮（`opacity: 0.82`，悬浮 `1.0` + `scale(1.05)`） |
| **快捷便签**<br>(`quick_note`) | **Warm Amber Gold**<br>`#FF9F0A` | 原生：`#FF9F0A` @ `alpha 0.10(Light) / 0.14(Dark)`<br>`mock`：暖琥珀金 `145deg` 渐变（Dark `0.14→0.05→0` / Light `0.10→0.03→0`） | · **全出血 macOS Notes 暖金渐变顶带（豁免外层 `14px` 内边距，`p-0`）**：高 `32px`，水平内边距 `14px`，直接贴合外层 `22px` 圆角边缘，Dark `linear-gradient(180deg, rgba(255,179,64,0.28), rgba(255,159,10,0.12))` / Light `linear-gradient(180deg, rgba(255,196,46,0.34), rgba(255,159,10,0.14))`，含暖金便签徽标（Dark `#FFD166` / Light `#9A5200`）与右上角一键复制微按钮；<br>· **极轻暖色全出血正文区**：Dark `rgba(255,195,80,0.045)` / Light `rgba(255,248,225,0.48)` 直接承接外层 `22px` 底角，消除内外双重套框，编辑正文保持 `--sd-text-primary`（光标 `caret-color: #FF9F0A`） |
| **本地端口雷达**<br>(`dev_ports`) | **Emerald Mint**<br>`#30D158` | 原生：`#30D158` @ `alpha 0.10(Light) / 0.14(Dark)`<br>`mock`：翡翠绿 `145deg` 渐变（Dark `0.14→0.05→0` / Light `0.10→0.03→0`） | · **顶栏在线计数胶囊**：内嵌 `6×6px` 呼吸翡翠绿点 + `N 在线` 文本（Dark `#7BF09A` / Light `#0A4A1D`）；<br>· **柔和端口行卡 + 大号等宽焦点 `:5173`**（`13.5px SF Mono font-semibold`）；<br>· **8 档框架差异化语义彩色微标签**（高 `18px`，Vite 紫靛、Next/Node 蓝灰、FastAPI 青绿、Ollama 翡翠、React 天蓝、Postgres 钴蓝、Python 琥珀、默认翡翠，全色组精确值见 §3.5.2，对比度均 **≥ 4.5:1**） |
| **上下文简报**<br>(`context_brief`) | **Nebula Indigo**<br>`#8944FF` | 原生：`#8944FF` @ `alpha 0.10(Light) / 0.14(Dark)`<br>`mock`：星云靛紫 `145deg` 渐变（Dark `0.14→0.05→0` / Light `0.10→0.03→0`） | · **顶栏来源微光胶囊**：`AI 聚焦`（星云紫微光渐变底）或 `规则摘要`（中性柔透底）；<br>· **正文左侧 `2.5px` 渐变流光竖条**：Dark `#A86BFF→#BF5AF2→#5E5CE6` / Light `#7C3AED→#A21CAF→#4F46E5`；<br>· **底部常驻 2 列 Bento 工作流主线微卡芯片**（含 `h=2` 紧凑态）：`6×6px` 渐变发光圆点（`#8944FF` / `#BF5AF2` / `#5E5CE6` / `#32ADE6`）+ 单行主线标题 |
| **最近文件**<br>(`inbox_dock`) | **Sky Coral**<br>`#32ADE6` | 原生：`#32ADE6` @ `alpha 0.10(Light) / 0.14(Dark)`<br>`mock`：天青 `145deg` 渐变（Dark `0.14→0.05→0` / Light `0.10→0.03→0`） | · **顶栏数量微标**：天青柔透胶囊（Dark `#82DAFF` / Light `#005E8A`）；<br>· **`26×26px`（圆角 `8px`）分类彩色渐变徽标**（内嵌 `13×13px` 白色图标 `#FFFFFF`）：截图紫粉渐变 `#D580FF→#BF5AF2→#9333EA`、PDF 珊瑚红渐变 `#FF6961→#FF453A→#D92D20`、通用天蓝渐变 `#5AC8FA→#32ADE6→#0284C7`；<br>· 紧凑富媒体内衬卡（粗体文件名 + `PNG · 472 KB` 等宽元信息），双形态自适应 `2×2` 与 `3×2+` |
| **AI 声明式积木**<br>(`blocks`) | **AI Indigo**<br>`#5E5CE6` | 原生：`#5E5CE6` @ `alpha 0.08(Light) / 0.12(Dark)`<br>`mock`：极柔靛蓝 `145deg` 渐变（Dark `0.12→0.04→0` / Light `0.08→0.025→0`） | · `header` 配备 `22×22px` 语义图标徽标；`metric` 升级为柔光底衬 Bento 大数字瓷砖；`progress` 采用流光渐变进度条；`horizontal` 栈自动切换等宽 2/3 列 Bento 瓷砖网格（详见 §3.5.6） |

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

### 2.3 前景与语义色表（`OhMyMacTheme` 统一对齐，含极限壁纸合成对比度核验）

> 严格保留 [theme-tokens.schema.json](../shared/widget-schema/theme-tokens.schema.json) 的 19 项 `--sd-*` 契约名与类型零变更，仅将色值体系对齐至 §0.1 `OhMyMacTheme` 冷清高对比度色板：

| Token | 暗色模式值（对齐 `OhMyMacTheme`） | 亮色模式值（对齐 `OhMyMacTheme`） | 最坏壁纸合成后对比度（Subtle 清玻璃极限测算 / 降透实面） | 使用规范 |
| :--- | :--- | :--- | :--- | :--- |
| `--sd-text-primary` | `rgba(241, 244, 250, 0.95)`（降透 `#F1F4FA`） | `rgba(23, 26, 33, 0.94)`（降透 `#171A21`） | Dark **5.52:1** / 实面 **13.41–15.30:1**<br>Light **7.25:1** / 实面 **15.94–17.41:1** | 项目名、主要数值、简报正文、菜单项 |
| `--sd-text-secondary` | `rgba(192, 200, 214, 0.86)`（降透 `#C0C8D6`） | `rgba(76, 86, 103, 0.88)`（降透 `#4C5667`） | Dark **4.58:1** / 实面 **8.77–9.00:1**<br>Light **4.68:1** / 实面 **6.78–7.41:1** | 11px 语义微标、Git 分支、路径、时间戳、辅助说明 |
| `--sd-accent` | 同步 `ThemeState.accentColor`（默认 `#80BEFF`） | 同步 `ThemeState.accentColor`（默认 `#005BC6`） | 常规壁纸 **7.55:1**（Dark） / **6.34:1**（Light） | 菜单 Hover 高亮、编辑态轮廓与锁圆标、焦点环；实心按钮内文字按强调色亮度自动选 `#FFFFFF`（`L <= 0.42`）或 `#171A21`（`L > 0.42`） |
| `--sd-success` | `#6DE6AC`（`safeEmerald`） | `#087344`（`safeEmerald`） | 常规壁纸 **9.54:1** / **5.92:1** | 本地服务运行中 6px 圆点、已同步状态 |
| `--sd-warning` | `#FFC477`（`brewAmber`） | `#935000`（`brewAmber`） | 常规壁纸 **9.44:1** / **6.20:1** | Git 未提交变更计数、待推送提醒 |
| `--sd-danger` | `#FF938B`（`dangerCoral`） | `#BD2829`（`dangerCoral`） | 常规壁纸 **6.89:1** / **6.00:1** | 服务异常、永久删除破坏性确认操作 |

> **语义色与蓝宝石主按钮护栏**：
> 1. 当语义色以纯文字标签展示于透明玻璃上时，必须搭配 `color-mix(in srgb, var(--sd-<semantic>) 14%, transparent)` 轻胶囊底衬或采用「语义色 `6px` 状态圆点 + `--sd-text-primary` 文本」组合，确保任何壁纸下清晰锐利；
> 2. Web 画布核心主操作胶囊（编辑态「完成」主胶囊、Smart Prompt Bar 提交钮、助手主确认钮与 Rust 插件门禁卡主按钮）统一采用 `OhMyMacTheme.primaryButton` 蓝宝石垂直渐变配方（Light `linear-gradient(180deg, rgba(0,100,217,0.92), #0064D9)` / Dark `linear-gradient(180deg, rgba(0,102,222,0.92), #0066DE)` + `#FFFFFF` `font-semibold` 文案 + `0.75px rgba(255,255,255,0.28)` 内描边），详见 §5.3 与 §5.5.8。

---

## 3. 同心圆角、4-4-4 黄金 Bento 网格构图与 Apple WidgetKit 富质感组件规范

所有嵌套圆角严格遵守 Apple 同心几何公式：

$$R_{\text{inner}} = \max(8\text{px},\; R_{\text{outer}} - P_{\text{inner}})$$

### 3.1 同心圆角与内边距对应表

| 几何层级 | 组件对象 | 圆角值 / Token | 外侧容器内边距 `P` | 公式核验 |
| :--- | :--- | :--- | :--- | :--- |
| **Level 0（外层卡片）** | 桌面小组件卡片、历史收纳抽屉、悬浮对话助手面板（`.sd-assistant-thread`） | **`22px`**（`--sd-radius-outer`，对齐原生 `NSGlassEffectView`） | 常规卡片内边距 **`14px`**（全出血便签模板 `quick_note` 豁免外层内边距、采用 `p-0` 直接贴合 `22px` 边缘）；对话流内容区内边距 **`10px 12px`** | macOS 原生小组件标准外圆角 |
| **Level 1（菜单 / 局部块）** | 右键上下文菜单、局部内嵌容器（`GlassInset`） | **`14px`**（`--sd-radius-inner`，对齐右键菜单原生 `NSGlassEffectView`） | 右键菜单内边距 **`6px`**；局部子块距外卡 `8px` | `22px - 8px = 14px` |
| **Level 1.5（卡内 Bento 内衬 / 英雄卡 / 对话气泡）** | Spotlight 英雄卡片内衬、Bento 大数字瓷砖（`.sd-bento-tile`）、对话助手用户/助手气泡 | **`12px`**（紧凑行卡 / 微卡芯片 / 思考与执行轨迹外框 `.sd-assistant-trace` / 锁定二次确认卡 `.sd-locked-confirm-card` **`10px`**） | 距 `22px` 外卡 `12–14px`（保持 `>= 8px` 同心柔顺过渡，绝不尖锐折角） | 同心视觉递减 `22 → 12 → 10 → 8` |
| **Level 2（交互行 / 菜单项 / 轨迹内衬 / 沙箱交互控件 / 图标徽标）** | 无边框列表行 Hover 底、右键菜单项、对话轨迹折叠切换条（`.sd-trace-toggle`）与思考过程浅底块（`.sd-trace-thinking`）、分类彩色渐变徽标（`26×26px`）、紧凑输入框，以及沙箱 `.sd-btn` / `.sd-btn-primary` / `.sd-input` / `.sd-row` | **`8px`**（英雄 `30×30px` 徽标与沙箱分段控制器外槽 `.sd-segmented` **`9px`**；次级 `24×24px` 按钮、轨迹工具明细行 `.sd-trace-tool`、沙箱 `.sd-icon-btn` 及分段内项 `.sd-segmented-btn` **`7px`**，其中 `.sd-icon-btn--round` 可选 `9999px`） | 小组件内容区内 `14px`；右键菜单内 `6px`；轨迹内衬距 `10px` 轨迹外框 `6–8px`；分段外槽内边距 `2px`（`9px - 2px = 7px`） | `22px - 14px = 8px` 且 `14px - 6px = 8px` |
| **Level 3（胶囊控件）** | 编辑「完成」/「AI 美化布局」胶囊、HUD Smart Prompt Bar、顶栏状态微胶囊、框架微标签、沙箱 `.sd-badge`、对话顶栏/撤销/确认轻胶囊、工具步骤胶囊（`.sd-tool-chip`）、一键创意提案胶囊（`.sd-assistant-proposal-chip`）、自动锁定轻提示 | **`9999px`**（`--sd-radius-pill`，原生 `height / 2`） | `xs` 顶栏微标/框架标签/沙箱 `.sd-badge` `0 6–7px`（高 `18px`）；工具胶囊 `0 8px`（高 `20px`）；对话顶栏、撤销与一键创意提案胶囊 `0 9–10px`（高 `24px`）；确认卡按钮 `0 11px`（高 `26px`）；`md` 按钮 `6px 12px`（高 `28px`）；编辑顶部三胶囊 `0 13–18px`（高 `34px`）；`lg` Prompt Bar `10px 16px`（高 `48px`） | 全胶囊几何 |

### 3.2 画布网格与交互热区间距

| 尺寸项 | 精确值 | 对应常量 / 说明 |
| :--- | :--- | :--- |
| 默认逻辑网格维度 | `12 columns × 8 rows`（共 `96` 格） | 屏幕默认覆盖率硬红线 **`<= 38%`**（即 **`<= 36` 格**） |
| 画布四周安全留白 | `24px` | 对齐 `SAFE_EDGE_PADDING_PX: 24`，自动扣除 Menu Bar 与 Dock 后的 `visibleFrame` 内边距 |
| 相邻小组件网格间距 | `14px` | 对齐 `GRID_GAP_PX: 14` |
| 卡片内顶栏与内容间距 | `8px`（内衬行卡间距 `4–5px`，Bento 网格间距 `6–8px`） | 紧凑直接、主次清晰、消除底部大块死白空洞 |
| 最小指针点击热区 | 列表内图标按钮 `22–26px`；编辑态角落锁圆标 & 缩放手柄 `28×28px`；HUD 主操作按钮 `32×32px` | 保证 macOS 指针精准点击零误触 |
| 基准 `1440×900` 有效像素参考 | `2×2` 方砖 ≈ `220×178px`（内可用 `192×150px`）；`4×2` 中卡 ≈ `455×178px`（内可用 `427×150px`）；`4×3` 大卡 ≈ `455×274px`（内可用 `427×246px`） | 全部内置与沙箱组件内容高度预算须以此最小基准屏 100% 零溢出为底线 |

---

### 3.3 4-4-4 黄金 Bento 网格构图语法与反锯齿对齐纪律

为彻底解决 AI 自动排布时左右失衡、右轨出现 `col 8 → 9 → 10` 参差锯齿错位与孤岛散落的问题，桌面默认布局、自动规划（`AutoPlanner` / `LayoutSolver`）及「AI 美化布局」必须严格执行 **4-4-4 黄金三栏 Bento 构图语法**：

#### 3.3.1 默认 12×8 黄金三栏架构图（36 / 96 格 = 37.5% ≤ 38%）

```text
col:   0   1   2   3   │   4   5   6   7   │   8   9  10  11
row 0 ┌───────────────┐│                   │┌───────────────┐
row 1 │ w-project-pods││   中央呼吸区顶部   ││  w-dev-ports  │
row 2 │  (0,0, 4×3)   ││                   │├───────┬───────┤
row 3 ├───────────────┤│  中央视觉焦点禁区  ││w-inbox│w-quick│
row 4 │w-context-brief││  col 4..7 × 2..5  ││(8,2)  │(10,2) │
row 5 └───────────────┘│   （100% 留白）    │└───────┴───────┘
row 6 · · · · · · · · · · 底部 Dock 净空区（row 5..7）· · · · · ·
row 7 · · · · · · · · · · · · · · · · · · · · · · · · · · · · ·
      ◄─── 左轨 4 列 ──►◄── 中央呼吸区 4 列 ─►◄─── 右轨 4 列 ──►
```

| 黄金分区 | 网格范围 | 默认落位组件与坐标 `(x, y, w×h)` | 格数与对齐硬纪律 |
| :--- | :--- | :--- | :--- |
| **左轨（Left Rail）** | `col 0..3`（宽 4 列）<br>`row 0..4`（高 5 行） | · `w-project-pods`：`(0, 0, 4×3)`（12 格）<br>· `w-context-brief`：`(0, 3, 4×2)`（8 格） | 共 `20` 格；左边界 100% 锚定 `col 0`，右边界 100% 齐平 `col 4`，上下无缝紧邻，零锯齿、零空行断层 |
| **中央呼吸区（Central Breathing Zone）** | `col 4..7`（宽 4 列）<br>+ 底部 `row 5..7` Dock 净空区 | 默认 `0` 个组件（完整保留桌面壁纸视觉主体与底部 Dock 呼吸感） | 核心保护区 `col 4..7 × row 2..5` 严禁自动规划组件侵入；底部 `row 6..7` 保持净空避免压坠感 |
| **右轨（Right Rail）** | `col 8..11`（宽 4 列）<br>`row 0..3`（高 4 行） | · `w-dev-ports`：`(8, 0, 4×2)`（8 格）<br>· Bento 双联方砖：<br>  - `w-inbox-dock`：`(8, 2, 2×2)`（4 格）<br>  - `w-quick-note`：`(10, 2, 2×2)`（4 格） | 共 `16` 格；左边界 100% 齐平 `col 8`，右边界 100% 锚定 `col 12`，与左轨镜像呼应；`w-inbox-dock` 与 `w-quick-note` 严丝合缝拼合为 `4×2` Bento 双联体，**彻底消灭旧版 `col 8 → 9 → 10` 锯齿阶梯错位** |

- **黄金质量均衡指标**：总占地 `36 / 96 = 37.5%`（严格满足 `<= 38%` 上限），左右面积比 `20 : 16`（偏心差 `11.1% <= 20%`），左右双轨顶缘齐平于 `row 0`，底部自然阶梯收束于 `row 4 / row 3`，兼具对称秩序与呼吸留白。

#### 3.3.2 动态新增与重排扩展纪律（反锯齿 / 反孤岛 / 反侵占）

当用户通过 Smart Prompt Bar 生成新小组件、切换尺寸或触发自动重排（绕开所有 `locked: true` 锚点）时，布局引擎必须严格遵守以下五条扩展规则：
1. **双轨齐平续接优先**：新增 `4×2` 或 `2×2` 组件优先沿**较短轨道下方**按 4 列轨道边界齐平续接（例如默认态下优先填入右轨 `(8, 4, 4×2)` 或一对并排 `2×2`：`(8, 4, 2×2)` + `(10, 4, 2×2)`；当总覆屏将超 `38%` / `36` 格上限时，按热度自动归档最低热未锁定组件或压缩腾位）。
2. **双联方砖配对纪律**：若轨道下方仅需放置单个 `2×2` 组件，优先靠外侧锚边（左轨贴 `col 0`，右轨贴 `col 10`）或在存在第二个 `2×2` 候选时即时拼合为 `4×2` 满宽双联体，禁止将其孤悬于轨道中缝（如 `col 9..10` 两侧各剩 `1` 格废缝）。
3. **绝对禁锯齿阶梯**：同一垂直轨道内严禁出现相邻行宽不同且错边排布（如上方 `x=8, w=4`，下方 `x=9, w=3` 或 `x=8, w=3` 造成右侧 `1` 列长条废隙）。
4. **绝对禁 1 格孤岛裂缝**：任意两卡片之间、或卡片与画布边界之间严禁形成宽 `1` 列或高 `1` 行的不可用孤缝（因最小小组件尺寸为 `2×2`）。
5. **绝对保护中央呼吸区**：非用户手动拖拽锁定至中央区域时，自动布局严禁将小组件落入中央视觉焦点 `col 4..7 × row 2..5`；极端高密度场景仅允许在顶部边缘 `col 4..7 × row 0..1` 放置单张轻量化横幅卡，且仍须严守总覆盖率 `<= 38%`。

---

### 3.4 Apple WidgetKit 富质感无冗余骨架总则

为兼顾 macOS 原生 WidgetKit 的精致层次感与液态玻璃的轻盈通透感，彻底告别「单调空洞纯文本框」与「沉重网页仪表盘」两种极端，全仓库内置组件与 AI 生成微组件必须遵守以下五条骨架总则：

1. **桌面常态零遥测红线**：
   - 桌面态（`windowMode === "desktop"`）画布顶部、底部、四角**严禁挂载任何常驻状态信息条、亮度/外观遥测条、桥接模式标签或全局刷新按钮**；
   - 浏览器独立调试用的 `MockPreviewBar` 仅允许在 `mock` 模式下挂载，真机 `native` 模式严禁渲染。
2. **三项持续移除的窗口化杂讯**：
   - ❌ **严禁窗口式标题栏**：不设带 `14px` 粗大标题、工具栏或整条底分割线的 `<header>` 栏；
   - ❌ **严禁网格坐标文字**：绝不向用户展示 `0,0·4×3`、`S/M/L` 等开发态坐标文本；
   - ❌ **严禁常态裸露锁图标与溢出菜单钮**：锁定切换统一收归「右键上下文菜单」与「编辑模式左上角圆标」。
3. **平衡式极轻顶栏（左侧 `11px` 微标 + 右侧轻量状态微胶囊）**：
   - 左侧保持 `11px / 14px font-semibold tracking-[0.02em] --sd-text-secondary` 微标 + `12×12px` 语义彩色图标（间距 `5px`）；
   - 右侧按模块语义配备**极轻状态微胶囊**（高 `18px`，`padding: 0 7px`，圆角 `9999px`，`10–10.5px font-medium tabular-nums`，零 `backdrop-filter`），如 `3 项目 · 2 改动`、`3 在线`、`AI 聚焦`、文件总数 `4`，在维持原生克制的同时赋予卡片即视信息密度与左右平衡感。
4. **单层模糊下的富质感内衬层次（替代单调透明行与厚重整卡灰框）**：
   - 禁止整卡包裹死板不透明灰色大方框；
   - 采用 **Apple WidgetKit 分层微光内衬**（Spotlight 英雄内衬、柔和列表行卡、Bento 微卡芯片、Notes 暖金顶带与大数字瓷砖）塑造立体主次节奏；
   - **硬红线**：卡片内部所有子内衬容器、微胶囊与瓷砖均严格 `backdrop-filter: none`，仅通过半透明底色、语义微光渐变、`0.5px` 镜面内描边与 `inset 0 1px 0` 极细顶部高光呈现玻璃层叠感，保持暗/亮全壁纸对比度 **≥ 4.5:1**（`reducedTransparency: true` 自动切高对比不透明内衬色）。
5. **常态高可达交互纪律**：核心快捷操作（如 `project_pods` 蓝文件夹与编辑器 / iTerm2 按钮、`quick_note` 复制按钮、`dev_ports` 打开/复制按钮、`context_brief` 底部工作流微卡）须保证直接点击顺畅，严禁因 `pointer-events: none` 遮断点击；`2×2` 极窄方砖（如 `inbox_dock`）允许整卡点击主动作 + Hover 浮现局部操作浮囊以防挤占正文宽度。

---

### 3.5 五大内置组件 + `BlocksWidget`「反单调」Apple WidgetKit 富质感视觉规格明细

> 以下全部内部子元素严格遵守 **零嵌套 `backdrop-filter`** 红线与 **WCAG AA ≥ 4.5:1** 对比度约束。

#### 3.5.1 `ProjectPodsWidget`（活跃项目舱 · Sapphire Blue `#0A84FF` · 默认 `4×3`）

- **顶栏**：左 `FolderCode 12px`（蓝） + `活跃项目`；右**状态微胶囊**（如 `3 项目 · 2 改动`，无改动时仅显示 `3 项目`）：
  - Dark：底 `rgba(10,132,255,0.14)` + 描边 `0.5px solid rgba(10,132,255,0.32)` + 字色 `#8CC8FF`；
  - Light：底 `rgba(10,132,255,0.11)` + 描边 `0.5px solid rgba(0,98,204,0.22)` + 字色 `#0052AD`；
  - `reducedTransparency: true`：Dark 底 `#1F3047` 字 `#9FD1FF` / Light 底 `#DCEBFA` 字 `#004694`。
- **首条最热项目 → Spotlight 英雄卡片内衬（Hero Card Inset）**：
  - 几何：内边距 `10px 11px`，圆角 `12px`，底部间距 `6px`，单卡实高约 `62–66px`；
  - 质感：
    - Dark：`background: linear-gradient(135deg, rgba(10,132,255,0.16) 0%, rgba(255,255,255,0.06) 100%)`；描边 `0.5px solid rgba(10,132,255,0.34)`；内顶光 `inset 0 1px 0 rgba(255,255,255,0.18)`；
    - Light：`background: linear-gradient(135deg, rgba(10,132,255,0.10) 0%, rgba(255,255,255,0.48) 100%)`；描边 `0.5px solid rgba(10,132,255,0.24)`；内顶光 `inset 0 1px 0 rgba(255,255,255,0.75)`；
    - `reducedTransparency: true`：Dark 底 `#242B36` 描边 `rgba(64,156,255,0.40)` / Light 底 `#E8F1FB` 描边 `rgba(0,98,204,0.28)`；
  - 内部排布：
    - 左侧：**`30×30px` 圆角 `9px` 立体渐变蓝文件夹徽标**（`linear-gradient(180deg, #42A5FF 0%, #0A84FF 55%, #0066DB 100%)`，内顶光 `inset 0 1px 0 rgba(255,255,255,0.48)`，柔光 `0 3px 10px rgba(10,132,255,0.38)`，内嵌 `15×15px` `#FFFFFF` 文件夹图标），单击直入 Finder；
    - 中部两行：
      - 首行：**`14px / 18px font-semibold`** 项目名（`--sd-text-primary`）+ **热度微条**（宽 `36px` × 高 `4px`，圆角 `9999px`，槽底 Dark `rgba(255,255,255,0.12)` / Light `rgba(15,23,42,0.10)`，填充条 `.sd-heat-fill` 按 `clamp(heatScore, 0.15, 1) * 100%` 呈现渐变 `linear-gradient(90deg, #0A84FF 0%, #5AC8FA 100%)`，并启用 **`360ms cubic-bezier(0.22, 1, 0.36, 1)`** 宽度缓动，`reducedMotion: true` 禁用）+ 脏改/待推等宽微标（`+3` 琥珀 / `↑2` 蓝）；
      - 次行（间距 `4px`）：`11px SF Mono` 分支名 + 内嵌可单击活跃端口微标（`:5173`）+ 外部域名微标（`github.com`）；
    - 右侧：`26×26px` 圆角 `8px` 常态可见编辑器与 iTerm2（含活跃翡翠点）快捷按钮（`opacity: 0.88`，悬浮 `1.0` + `scale(1.06)`）。
- **第 2–N 条项目 → 精致紧凑次级行**：
  - 柔和内衬行卡：圆角 `9px`，内边距 `6px 8px`，行间距 `4px`，高约 `42–44px`；
  - 常态底 Dark `rgba(255,255,255,0.035)` / Light `rgba(255,255,255,0.32)` + 描边 `0.5px solid rgba(255,255,255,0.06)`（Light `rgba(15,23,42,0.06)`），Hover 提亮至 Dark `0.08` / Light `0.52`；
  - 左侧 `24×24px`（圆角 `7px`）蓝文件夹按钮（单击直入 Finder）+ 中部 `12.5px / 16px font-medium` 项目名与 `10.5px SF Mono` 分支/端口微标 + 右侧 `22×22px` 常态柔透（`opacity: 0.82`）编辑器 / iTerm2 按钮；
  - 建立清晰主次层次并在 `4×3` 下以 1 英雄 + 2~3 次级行达到 `80%–95%` 视觉充实度，彻底消除底部大块空洞。

#### 3.5.2 `DevPortsWidget`（本地端口雷达 · Emerald Mint `#30D158` · 默认 `4×2`）

- **顶栏**：左 `ServerPort 12px`（翡翠） + `本地端口`；右**带呼吸翡翠绿点在线计数胶囊**（`6×6px` 柔和动态呼吸点 + `3 在线`；呼吸周期调柔至 **`3200ms`**、外圈峰值透明度 **`0.35`** 以降低视觉焦虑与后台 GPU 重绘功耗，`reducedMotion: true` 停用呼吸展示静态实心圆点；无服务时中性灰点 + `0 在线`）：
  - Dark：底 `rgba(48,209,88,0.14)` + 描边 `0.5px solid rgba(48,209,88,0.34)` + 字色 `#7BF09A`；
  - Light：底 `rgba(48,209,88,0.13)` + 描边 `0.5px solid rgba(21,122,52,0.28)` + 字色 `#0A4A1D`；
  - `reducedTransparency: true`：Dark 底 `#1C3424` 字 `#8BF5A6` / Light 底 `#DDF4E4` 字 `#0A4A1D`。
- **柔和端口内衬行卡**：高 `34px`，圆角 `10px`，内边距 `0 9px`，行间距 `5px`：
  - Dark 底 `rgba(255,255,255,0.05)` + 描边 `0.5px solid rgba(255,255,255,0.09)`（Hover 底 `rgba(48,209,88,0.10)` + 描边 `rgba(48,209,88,0.28)`）；
  - Light 底 `rgba(255,255,255,0.44)` + 描边 `0.5px solid rgba(15,23,42,0.08)`（Hover 底 `rgba(48,209,88,0.10)` + 描边 `rgba(21,122,52,0.24)`）；
  - `reducedTransparency: true`：Dark `#26262C` / Light `#EAECEF`；
  - **大号等宽焦点端口号**：`:5173` 采用 **`13.5px / 18px font-semibold SF Mono tabular-nums`**（`min-width: 48px`，`--sd-text-primary`），一眼聚焦端口；右侧依次排布框架彩色微标签 + 单行省略项目名（`11px --sd-text-secondary`）+ 常态可单击的 Chrome 打开 / 复制地址 `22×22px` 按钮（复制地址成功后按钮即时切换与 `quick_note` 一致的 **`1000ms` 翡翠绿对勾微确认反馈**，超时自动复原）。
- **常见框架 8 档差异化语义彩色微标签色表**（高 `18px`，`padding: 0 7px`，圆角 `9999px`，`10.5px SF Mono font-medium`，大小写不敏感匹配关键词，全色组核验暗/亮对比度 **≥ 4.5:1**）：

| 框架识别键 | 语义色调 | Dark（底色 / `0.5px` 描边 / 文本） | Light（底色 / `0.5px` 描边 / 文本） | `reducedTransparency`（暗底 / 亮底） |
| :--- | :--- | :--- | :--- | :--- |
| **`Vite`** | 紫靛 Violet | `rgba(139,92,246,0.20)` / `rgba(167,139,250,0.42)` / `#D8C3FF` | `rgba(124,58,237,0.13)` / `rgba(109,40,217,0.28)` / `#5B21B6` | `#2E2545` / `#EDE6FA` |
| **`Next` / `Node`** | 蓝灰 Slate | `rgba(148,163,184,0.20)` / `rgba(148,163,184,0.40)` / `#E2E8F0` | `rgba(71,85,105,0.12)` / `rgba(71,85,105,0.28)` / `#334155` | `#2C323B` / `#E6EAF0` |
| **`FastAPI`** | 青绿 Teal | `rgba(20,184,166,0.20)` / `rgba(45,212,191,0.40)` / `#7DF3E4` | `rgba(13,148,136,0.13)` / `rgba(15,118,110,0.28)` / `#0F5E58` | `#1C3434` / `#DCF3F0` |
| **`Ollama`** | 翡翠 Emerald | `rgba(48,209,88,0.18)` / `rgba(48,209,88,0.38)` / `#7BF09A` | `rgba(22,163,74,0.13)` / `rgba(21,122,52,0.28)` / `#0E5A25` | `#1D3525` / `#DEF4E4` |
| **`React`** | 天蓝 Sky | `rgba(56,189,248,0.20)` / `rgba(56,189,248,0.40)` / `#9AE6FF` | `rgba(2,132,199,0.13)` / `rgba(3,105,161,0.28)` / `#035388` | `#1D3242` / `#DFF1FA` |
| **`Postgres`** | 钴蓝 Cobalt | `rgba(59,130,246,0.20)` / `rgba(96,165,250,0.40)` / `#B3D4FF` | `rgba(37,99,235,0.13)` / `rgba(29,78,216,0.28)` / `#1E40AF` | `#1F2D45` / `#E1EBFA` |
| **`Python`** | 琥珀 Amber | `rgba(245,158,11,0.20)` / `rgba(251,191,36,0.40)` / `#FDE08D` | `rgba(217,119,6,0.14)` / `rgba(180,83,9,0.28)` / `#8A4500` | `#3A2F1C` / `#F8EDD6` |
| **默认 / 其他** | 翡翠 Emerald | 同 `Ollama` 翡翠色组 | 同 `Ollama` 翡翠色组 | 同 `Ollama` |

#### 3.5.3 `ContextBriefWidget`（上下文简报 · Nebula Indigo `#8944FF` · 默认 `4×2`）

- **顶栏**：左 `Sparkles 12px`（星云紫） + `上下文简报`；右**来源微光胶囊**：
  - `local_llm` / `cloud_llm` → **`AI 聚焦`**：Dark 底 `linear-gradient(90deg, rgba(137,68,255,0.22), rgba(191,90,242,0.18))` + 描边 `0.5px solid rgba(183,139,255,0.38)` + 字色 `#DEC4FF`；Light 底 `rgba(137,68,255,0.12)` + 描边 `0.5px solid rgba(107,44,224,0.26)` + 字色 `#571FC2`；
  - `rule` → **`规则摘要`**：Dark 底 `rgba(255,255,255,0.08)` + 描边 `0.5px solid rgba(255,255,255,0.16)` + 字色 `--sd-text-secondary`；Light 底 `rgba(15,23,42,0.06)` + 描边 `rgba(15,23,42,0.12)` + 字色 `--sd-text-secondary`。
- **正文左侧 `2.5px` 渐变流光竖条（杂志级阅读锚点）**：
  - 摘要区块左侧配置宽 **`2.5px`**、圆角 `9999px`、纵向自适应正文高度的渐变流光竖条：Dark `linear-gradient(180deg, #A86BFF 0%, #BF5AF2 55%, #5E5CE6 100%)` / Light `linear-gradient(180deg, #7C3AED 0%, #A21CAF 55%, #4F46E5 100%)`；当 `sourceMode != "rule"`（即 `local_llm` / `cloud_llm` AI 聚焦）且摘要更新时，允许该 `2.5px` 渐变流光竖条触发**单次星云微光扫过**（仅单次播放不循环，且严格使用 GPU `transform`/`opacity` 合成层，**`reducedMotion: true` 严格禁用**）；
  - 正文距竖条 `10px`，字号 **`12.5px / 18px`**（`--sd-text-primary`）；**`h=2` 紧凑态固定限 2 行（`sd-clamp-2`），`h>=3` 大尺寸限 3 行（`sd-clamp-3`）**，避免正文挤占下方工作流芯片。
- **紧凑上下文元信息行（消除 `4×2` 中段空白断层）**：
  - 在摘要正文下方紧邻增加一行紧凑的元信息行（`display: flex; align-items: center; gap: 6px; margin-top: 6px; margin-bottom: 8px;`），采用 **`10.5px / 14px SF Mono tabular-nums --sd-text-secondary`** 呈现最近更新时间（如 `更新 14:32`）与主线数量微标（如 `2 条主线`，必要时配轻量分隔圆点 `·`），以自然垂直节奏衔接下方 2 列工作流主线芯片，彻底消除 `4×2` 中段视觉断层。
- **底部全尺寸常驻 2 列 Bento 工作流主线微卡芯片（彻底消除 `h=2` 孤字空框痛点）**：
  - **强约束**：即使在 `h=2`（`4×2`）紧凑尺寸下，只要 `workstreams.length > 0` 也必须始终渲染底部 **2 列等宽 Bento 微卡网格**（`grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 6px;`；仅 1 条主线时单列通栏展示；`h=2` 展示前 `2` 条，`h>=3` 至多展示 `4` 条即 2×2）；
  - 单枚芯片尺寸与交互：
    - `h=2` 高度 `32px`（单行主线标题），`h>=3` 高度 `44px`（标题 + 单行精简 `detail`），圆角 `10px`，内边距 `0 9px`（`h>=3` 为 `6px 9px`），整枚芯片可单击直达关联项目目录或打开文件；
    - 表面底色：Dark `rgba(137,68,255,0.11)` + 描边 `0.5px solid rgba(183,139,255,0.24)`（Hover 底 `0.19` + 描边 `0.42`）；Light `rgba(137,68,255,0.07)` 叠 `rgba(255,255,255,0.46)` + 描边 `0.5px solid rgba(107,44,224,0.18)`（Hover 底 `0.13`）；`reducedTransparency: true`：Dark `#2A2438` / Light `#ECE6FA`；
    - 内部元素：`6×6px` 渐变发光圆点（按序 `#8944FF` / `#BF5AF2` / `#5E5CE6` / `#32ADE6`，微光 `0 0 6px rgba(137,68,255,0.45)`）+ `11.5px / 15px font-medium` 单行省略主线标题（`--sd-text-primary`）+ 右侧轻量 `10px` 指向微箭头。

#### 3.5.4 `InboxDockWidget`（最近文件 · Sky Coral `#32ADE6` · 默认 `2×2` 双形态自适应）

- **顶栏**：左 `Inbox 12px`（天青） + `最近文件`；右**数量微标**（如 `4`，高 `18px`，最小宽 `20px`，圆角 `9999px`，`10.5px SF Mono font-semibold tabular-nums`）：Dark 底 `rgba(50,173,230,0.18)` 字 `#82DAFF` / Light 底 `rgba(50,173,230,0.14)` 字 `#005E8A`。
- **紧凑富媒体内衬卡（每条文件）**：
  - 几何：圆角 `10px`，内边距 `5px 7px`，卡片间距 `5px`，单卡高约 `38px`；
  - 表面：Dark `rgba(255,255,255,0.05)` + 描边 `0.5px solid rgba(255,255,255,0.09)`；Light `rgba(255,255,255,0.44)` + 描边 `0.5px solid rgba(15,23,42,0.08)`；`reducedTransparency: true`：Dark `#26262C` / Light `#EAECEF`；
  - 左侧 **`26×26px` 圆角 `8px` 分类彩色渐变徽标**（内嵌 `13×13px` `#FFFFFF` 线性图标，内顶高光 `inset 0 1px 0 rgba(255,255,255,0.38)`）：
    - **截图（Screenshot · 紫粉渐变）**：`linear-gradient(160deg, #D580FF 0%, #BF5AF2 55%, #9333EA 100%)`；
    - **PDF（珊瑚红渐变）**：`linear-gradient(160deg, #FF6961 0%, #FF453A 55%, #D92D20 100%)`；
    - **通用文件（天蓝渐变）**：`linear-gradient(160deg, #5AC8FA 0%, #32ADE6 55%, #0284C7 100%)`；
  - 中部两行精简信息：
    - 第一行：**`12px / 15px font-semibold`** 文件名（`--sd-text-primary`，单行省略）；
    - 第二行：**`10px / 13px SF Mono tabular-nums`** 精简元信息（大写扩展名 + 体积，如 `PNG · 472 KB`、`PDF · 1.8 MB`，`--sd-text-secondary`）。
- **响应式双形态（`2×2` 窄方砖 vs `3×2+` 宽卡）**：
  - **窄方砖态（`grid.w <= 2`，基准内容宽 `~192px`）**：常态隐藏行尾双按钮，将水平宽度全部让给文件名，确保零裁切拥挤；整张内衬卡单击直接触发 Quick Look 预览；指针 `hover` 或键盘 `:focus-within` 时，在行卡右侧平滑浮现局部紧凑操作浮囊（Dark `rgba(24,26,34,0.92)` / Light `rgba(248,250,253,0.94)`，圆角 `8px`，内含 `22×22px` Finder 定位与复制路径按钮，`pointer-events: auto` 顺畅可点）；默认呈现前 `3` 条，刚好填满 `150px` 高度零溢出；
  - **宽卡态（`grid.w >= 3`，基准内容宽 `>= 308px`）**：右侧常态柔透可见（`opacity: 0.82`，Hover `1.0`）Finder 定位与复制路径 `24×24px` 快捷按钮，直接单次点击零遮挡；
  - **复制路径微确认闭环**：无论窄方砖浮囊或宽卡常驻按钮，单击「复制路径」成功后统一切换与 `quick_note`、`dev_ports` 一致的 **`1000ms` 翡翠绿对勾微确认反馈**。

#### 3.5.5 `QuickNoteWidget`（快捷便签 · Warm Amber Gold `#FF9F0A` · 默认 `2×2` · 全出血去套框）

- 采用原生 macOS Notes 风格 **全出血暖金便签页（Full-Bleed Notes Sheet）**：便签类全出血模板**豁免外层 `14px` 宿主内边距（`p-0`）**，暖金渐变顶带与温润暖色内衬正文区直接贴合外层卡片 **`22px`** 圆角边缘（由外层 `border-radius: 22px; overflow: hidden` 统一裁切，不再内套独立 `12px` 内框与双重边距），彻底消除内外双重套框、显著释放 `2×2` 窄卡片排版空间（内部全程严格零 `backdrop-filter`）：
  - **顶部全出血暖金渐变顶带（Full-Bleed Notes Header Band，`.sd-note-header-band`）**：
    - 高度 **`32px`**，水平内边距 **`14px`**，顶部直接贴合外层 `22px` 圆角（`border-radius: 22px 22px 0 0` 或继承外层裁切）；
    - **编辑模式避让与镜面高光层叠**：进入编辑模式时，`.sd-note-header-band` 左右两侧须同步增加留白（`padding-left: 24px; padding-right: 24px;`）以分别避让左上角 `24×24px` 锁圆标（`top: -9px; left: -9px; z-index: 10`，含 `28×28px` 点击热区）与右上角 `24×24px` 样式工坊调色盘微标，防止遮挡暖金图标、标题或复制微按钮；同时外层 `.sd-glass-card::before` 置 **`z-index: 2`**，确保 1px Specular Rim 镜面高光边始终浮于全出血顶带之上不被遮盖（且仍位于 `z-index: 10` 的编辑态角标下方）；
    - Dark 填充 `linear-gradient(180deg, rgba(255,179,64,0.28) 0%, rgba(255,159,10,0.12) 100%)`，底线 `0.5px solid rgba(255,179,64,0.28)`；
    - Light 填充 `linear-gradient(180deg, rgba(255,196,46,0.34) 0%, rgba(255,159,10,0.14) 100%)`，底线 `0.5px solid rgba(178,96,0,0.20)`；
    - `reducedTransparency: true`：Dark `#3A2D18` / Light `#FBE8C4`；
    - 左侧：`13×13px` 暖金便签徽标（Dark `#FFD166` / Light `#9A5200`）+ `11px font-semibold`「快捷便签」（Dark `#FFE3A3` / Light `#7C4000`，对比度 ≥ 6.2:1）；
    - 右侧：**一键复制微按钮**（`config.copyable === true` 且正文非空时显示，`22×22px` 圆角 `6px`，单击复制后切换全站统一的 **`1000ms` 翡翠绿对勾微确认反馈**，始终 `pointer-events: auto`）。
  - **全出血极轻暖色内衬正文区**：
    - 填满剩余高度（`flex: 1; min-height: 0`），内边距 **`10px 14px 12px`**，底部直接贴合外层 `22px` 圆角边缘，无多余内层侧/底套框；
    - Dark 底 `rgba(255,195,80,0.045)`；
    - Light 底 `rgba(255,248,225,0.48)`；
    - `reducedTransparency: true`：Dark `#23201B` / Light `#FFFBF0`；
    - 无边框内联文本域：`12.5px / 18.5px`（`--sd-text-primary`，光标 `caret-color: #FF9F0A`），支持 `monospace` 切换与 `400ms` 自动防抖持久化。

#### 3.5.6 `BlocksWidget`（AI 声明式积木渲染器 · AI Indigo `#5E5CE6`）

- **微妙 AI 靛蓝微染**：默认上报 `#5E5CE6`（原生 `Light alpha = 0.08 / Dark alpha = 0.12`，`mock` 态 `145deg` 极柔靛蓝渐变），赋予 AI 定制组件温和统一辨识度而不喧宾夺主。
- **核心积木节点富质感规范（零 `backdrop-filter`）**：
  - **`header`（语义图标徽标）**：左侧配 `22×22px` 圆角 `7px` 语义图标徽标（Dark 底 `rgba(94,92,230,0.22)` 描边 `rgba(139,137,255,0.34)` 图标 `#B5B4FF`；Light 底 `rgba(94,92,230,0.13)` 描边 `rgba(79,70,229,0.24)` 图标 `#4338CA`，按 `node.icon` 映射 SF Symbols 风格线性图标，默认 `Sparkles`），右侧为 `13px font-semibold` 标题 + 可选 `11px` 副标题；
  - **`metric`（Bento 大数字瓷砖）**：升级为带柔光底衬的独立 Bento 瓷砖（圆角 `12px`，内边距 `9px 11px`，Dark 底 `rgba(255,255,255,0.055)` + 描边 `0.5px solid rgba(255,255,255,0.10)` + 内顶高光 `inset 0 1px 0 rgba(255,255,255,0.12)`；Light 底 `rgba(255,255,255,0.46)` + 描边 `0.5px solid rgba(15,23,42,0.08)`；携带 `tone` 时叠 `8%` 语义柔光角晕；`reducedTransparency: true` 实面 `#26262C` / `#EAECEF`）；数字采用 `24–26px / 28–30px font-semibold tabular-nums tracking-[-0.025em]` + 单位 `12px` 基线对齐；
  - **`progress`（流光渐变进度条）**：轨道高 `6px`（圆角 `9999px`，Dark `rgba(255,255,255,0.10)` / Light `rgba(15,23,42,0.09)`），填充条 `.sd-block-progress-fill` 按语义色呈现双色流光渐变（`accent`: `#5E5CE6→#409CFF`、`success`: `#30D158→#63E6BE`、`warning`: `#FF9F0A→#FFD60A`、`danger`: `#FF453A→#FF6961`，`reducedTransparency: true` 切纯色），并启用 **`360ms cubic-bezier(0.22, 1, 0.36, 1)`** 平滑宽度缓动（`reducedMotion: true` 禁用），标签行右侧展示 `11px SF Mono tabular-nums` 百分比数值；
  - **`stack(direction: "horizontal")`（等宽 Bento 瓷砖网格）**：当水平栈包含 `2` 或 `3` 个子项（如多枚 `metric` 或紧凑子栈）时，强制渲染为等宽 CSS Grid（`grid-template-columns: repeat(N, minmax(0, 1fr)); gap: 8px;`），彻底消除 `flex` 子项不等宽造成的视觉参差。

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
| **Sheet / Hero Row Title** | `--sd-font-sans` | `14px / 18–20px` | `600` | `-0.012em` | 历史收纳抽屉标题、菜单栏设置分组标题、`ProjectPodsWidget` 首条 Spotlight 英雄项目名（桌面小组件禁用此档做窗口标题栏） |
| **Body / Row Title** | `--sd-font-sans` | `13px / 18px`（对话回复正文 `13px / 19px`；紧凑正文 `12.5px / 18px`） | `500`（行标题） / `400`（正文与菜单项） | `-0.006em` | 次级项目名、简报正文、便签正文、右键菜单项、Smart Prompt Bar 输入文本、对话助手消息正文 |
| **Body Compact** | `--sd-font-sans` | `12px / 15–16px` | `600`（文件卡标题 / 对话顶栏 `AI 桌面助手` / 确认卡标题） / `400`（次要描述） | `0` | Commit 摘要、下载文件名、端口进程描述、审校阶段状态文案、对话面板顶栏与锁定确认卡 |
| **Mono Data** | `--sd-font-mono` | 焦点端口 `13.5px / 18px`（`600`）；常规 `12px / 16px`（副行/工具胶囊/徽标 `10–11px / 13–14px`） | `600` / `500` | `0` | 本地监听焦点端口 `:5173`、Git 分支、文件扩展名与体积、美学评分 `91/100`、工具步骤目标/格数参数、变更数徽章（必开 `tabular-nums`） |
| **Widget Micro-Label** | `--sd-font-sans` | `11px / 14px` | `600`（微标） / `500`（次要元信息） | `+0.02em` | 桌面小组件极轻语义微标、顶栏状态微胶囊、更新时间、尺寸辅助说明 |

### 4.3 `SF Mono` + `tabular-nums` 与截断规则

1. **强制启用 `font-variant-numeric: tabular-nums` 的场景**：Git 未提交/未推送计数（`+3`、`↑2`）、本机监听端口号（`:3000`、`:5173`）、文件大小、美学评分徽章（`91/100`）、时间与倒计时、进度百分比——确保后台高频信号刷新时同列对齐零抖动。
2. **截断溢出规则**：项目名、Git 分支、端口进程名、下载文件名、主线芯片标题与菜单项标签一律单行省略（`overflow: hidden; text-overflow: ellipsis; white-space: nowrap`）；`ContextBrief` 摘要在 **`h=2`（`M` 紧凑态）限 `2` 行、`h>=3`（`L` 大尺寸）限 `3` 行**（`-webkit-line-clamp`，为底部常驻 2 列 Bento 工作流主线芯片保留充足空间），严禁文字撑破网格高度。

### 4.4 SF Symbols 风格图标规范

- **风格统一**：全部使用极简单色线性 SVG 图标，对齐 Apple SF Symbols Regular/Medium 视觉重量，`stroke-linecap="round"`，`stroke-linejoin="round"`，`fill="none"`（仅状态圆点与编辑态实心锁芯可实填）。
- **三档尺寸与线宽**：

| 档位 | 画布尺寸 | 描边线宽 (`stroke-width`) | 适用场景 |
| :--- | :--- | :--- | :--- |
| `xs` | `12×12px` | `1.5px` | 11px 语义微标前置图标、右键菜单激活对勾 `✓`、编辑态左上角锁圆标图标、外链/芯片指向小箭头 |
| `sm` | `14×14px` | `1.6px` | 右键菜单操作图标、行内快捷按钮（编辑器 / iTerm2 / Chrome / 复制 / 预览）、编辑双胶囊图标（`13–14px`） |
| `md` | `16×16px` | `1.75px` | Smart Prompt Bar 输入/发送图标、历史抽屉控制图标（英雄蓝文件夹内图标 `15×15px`，空态大图标 `24×24px`） |

- **图标着色**：常规工具栏与右键菜单单色图标默认态 `--sd-text-secondary`，Hover/激活态 `--sd-text-primary`（菜单高亮行同步切为 `--sd-rt-accent-ink`）；六类内置模块（`project_pods`、`quick_note`、`dev_ports`、`context_brief`、`inbox_dock`、`blocks`）的彩色微标、渐变蓝文件夹与分类文件徽标、翡翠动态指示点、星云紫火花与 AI 靛蓝标题徽标按第 1.7 节与第 3.5 节规范着色，兼顾彩色辨识度与暗/亮可读性。

---

## 5. 交互态、右键上下文菜单、编辑模式、悬浮对话助手与微动效参数

### 5.1 核心交互态视觉定义

| 交互态 | 触发场景 | 视觉变化规格 |
| :--- | :--- | :--- |
| **桌面小组件悬浮放大与微光层次（Card Hover Lift）** | 桌面常态指针悬停任意小组件（非拖拽 `!isDragging`、非编辑 `!isEditMode`、未开减弱动效 `!reducedMotion`） | · **Web 卡片居中平滑放大**：围绕几何中心（`transform-origin: center center`）缩放 **`scale(1.02)`**（进 `200ms cubic-bezier(0.22, 1.12, 0.36, 1)`，出 `200ms cubic-bezier(0.22, 1, 0.36, 1)`），拒绝生硬跳变；<br>· **原生 `NSGlassEffectView` 严丝合缝同步**：外层**未缩放基础布局热区**保持原始尺寸不变，向原生 `canvas.updateHitRegions` 上报未缩放矩形与 **`isHovered: true`**，驱动原生 `NSGlassEffectView` 以同等 **`200ms`** 围绕中心放大 **`1.02×`**，杜绝热区抖动与双重缩放重影；<br>· **微光边缘与 Cursor-Reactive 镜面高光**：按 §1.6.1 在 1px `::before` 镜面遮罩层叠指针跟随径向高光（`--sd-ptr-x / --sd-ptr-y` + `data-pointer-active="true"`，`reducedMotion`/`reducedTransparency` 时禁用）并提亮顶部 Specular Rim；`mock` 态同步柔和加强微色环境辉，`native` 态维持零 CSS 填充、零模糊与零阴影 |
| **彩色文件夹按钮 & 常态快捷按钮 Hover** | 悬停 `project_pods` 左侧蓝文件夹按钮或右侧编辑器 / iTerm2 按钮 | · **左侧彩色文件夹按钮（英雄卡 `30×30px` / 次级行 `24×24px`）**：常态完整显眼（`opacity: 1; pointer-events: auto`），悬浮 **`scale(1.08)`**（`150ms cubic-bezier(0.22, 1.12, 0.36, 1)`）+ 蓝调柔光增强（`0 4px 12px rgba(10,132,255,0.44)`），单击直入 Finder；<br>· **右侧编辑器 / iTerm2 快捷按钮**：常态保持柔透可见（英雄卡 `opacity: 0.88` / 次级行 `0.82`，**`pointer-events: auto`** 始终可单击，严禁隐藏在 `pointer-events: none` 后），悬浮升至 **`opacity: 1.0`** + **`scale(1.05–1.06)`**（`140ms ease-out`）并浮现柔蓝玻璃底衬 |
| **列表行 Hover（Row Hover）** | 指针悬停无边框列表行项 | 列表行浮现极轻高亮底（Dark `rgba(255,255,255,0.08)` / Light `rgba(15,23,42,0.06)`），不干扰行内常驻可点击按钮的直接命中 |
| **Active（按压）** | 按钮或可点击行按下瞬间 | 彩色文件夹按钮 `scale(0.95)`、右侧快捷按钮 `scale(0.96)`、常规按钮 `scale(0.97)`、列表行 `scale(0.985)`（`80ms ease-out`），释放后回弹至目标态 |
| **Focus-Visible（键盘聚焦）** | 键盘 Tab 导航或 HUD 聚焦 Smart Prompt Bar | 常规元素 `outline: 2px solid var(--sd-accent); outline-offset: 2px;`；Smart Prompt Bar 采用 §5.5.6 Spotlight 风格无框融合聚焦态（`.sd-prompt-input` 轻强调柔井 + 强调色微边框 + 柔和 `inset` 内焦点微光，外层 `.sd-prompt-bar:focus-within` 呈现精致 `1.5px` 细光环 + 柔和强调光晕） |
| **Locked（已锁定锚点）** | 用户通过右键菜单、编辑模式圆标或拖拽自动锁定后 | **桌面常态不裸露常驻锁图标**，保持壁纸与卡片零视觉噪点；锁定状态在「右键上下文菜单（显示解除锁定/勾选）」与「编辑模式（左上角实心强调色锁圆标 + 强化轮廓）」中清晰呈现 |
| **错峰入场与活桌面微反馈闭环（P2 Live Micro-Feedback）** | 桌面初次渲染、一键复制、进度/热度变化、本地端口在线监测 | · **坐标错峰入场（按渲染面分层）**：仅 `data-render-surface="mock"` 模式下，桌面小组件初次入场按网格坐标设置极轻阶梯延迟 **`min((x + y) * 24ms, 240ms)`**；**`data-render-surface="native"` 真机模式下严格禁用入场错峰延迟（固定 `0ms`）**，避免原生 `NSGlassEffectView` 于 `0ms` 现身而 Web 文字晚至 `240ms` 淡入造成「空玻璃闪帧」；`reducedMotion: true` 同样严格归零（`0ms`）；<br>· **统一复制微确认**：`dev_ports`（复制地址）、`inbox_dock`（复制路径）与 `quick_note`（复制便签）统一执行 **`1000ms` 翡翠绿对勾微确认反馈**，超时自动复原；<br>· **数值条平滑缓动**：`.sd-heat-fill` 与 `.sd-block-progress-fill` 启用 **`360ms cubic-bezier(0.22, 1, 0.36, 1)`** 宽度缓动（`reducedMotion: true` 禁用，`transition: none`）；<br>· **低扰动端口呼吸**：`dev_ports` 运行指示点呼吸周期调柔至 **`3200ms`**、峰值透明度压低至 **`0.35`**，降低视觉焦虑与后台 GPU 重绘功耗（`reducedMotion: true` 切为静态实心圆点） |

#### 5.1.1 macOS 原生 Force Touch Haptics 触觉微反馈规范（零协议膨胀）

为让桌面锚点落锁、卡片排布与 AI 桌面操作拥有如 Apple 原生组件般的物理触感闭环，原生层在 Bridge 命令执行成功路径上通过 `NSHapticFeedbackManager.defaultPerformer` 触发克制微震，**不新增任何 Bridge RPC 或事件 Schema 字段（零协议膨胀）**：

| 触觉反馈档位 (`NSHapticFeedbackManager.FeedbackPattern`) | 触发条件（原生 Bridge 命令成功处理后） | 交互体感定位 |
| :--- | :--- | :--- |
| **`.alignment`**（精密磁吸对齐微震） | · `widget.setLocked`（锁定 / 解锁桌面锚点成功）<br>· `widget.updatePlacement`（编辑态拖拽落位、缩放吸附或右键切换 S/M/L 尺寸成功） | 传达网格磁吸与锚点落锁的利落刻度感 |
| **`.generic` / `.levelChange`**（轻柔操作确认微震） | · `widget.archive`（收纳至历史抽屉成功，建议 `.generic`）<br>· `widget.restore`（从历史抽屉恢复成功，建议 `.levelChange`）<br>· `action.invoke`（打开目录/终端/URL/复制等快捷动作成功，建议 `.generic`）<br>· AI 对话执行 / 撤销 / 美化布局成功（`assistant.sendMessage`、`assistant.undoTurn`、`widget.submitPrompt` 完成落地，建议 `.levelChange` 或 `.generic`） | 确认高价值桌面动作与 AI 重排已稳定落盘 |

- **无障碍与无头环境静默护卫**：当 macOS 系统开启减弱动态效果（`accessibilityDisplayShouldReduceMotion == true`，对应 `ThemeState.reducedMotion == true`），或进程运行于无头 CI / 单元测试环境时，触觉管理器必须**静默跳过触发**，严禁抛错、阻塞主线程或污染测试输出。

---

### 5.2 右键上下文菜单精确规范（macOS Native Context Menu）

在任意桌面小组件上右键触发，完整对齐 macOS 原生桌面小组件上下文菜单体验：

| 规格项 | 精确数值与行为 |
| :--- | :--- |
| **底层玻璃材质与绝对顶层** | 真机 macOS 26+ 底层挂载 `NSGlassEffectView(.regular, cornerRadius: 14)` 折射桌面壁纸，并在原生 `NativeGlassBackdropView` 中显式排于 **Layer `55` 绝对最顶层**；Web 层遮罩位于 **`z-54`**、菜单本体（`.sd-context-menu`）位于 **`z-55`**（永远高于侧边 Popover 与历史抽屉，详见 §5.8.3）；在 **`native` 与 `mock` 双模式统一**启用高可读菜单磨砂遮蔽层（`reducedTransparency == false`，对齐 `OhMyMacTheme`）：`backdrop-filter: blur(28px) saturate(185%)`，Light 底色 `rgba(252, 252, 253, 0.84)` / Dark 底色 `rgba(35, 38, 45, 0.84)`，`border-radius: 14px`，保留镜面描边、内发光斜角与多层环境投影（`var(--sd-glass-inner-glow), var(--sd-glass-shadow)`），`text-shadow: none`，彻底阻断下方小组件 DOM 与沙箱 `<iframe>` 文本穿透；`reducedTransparency == true` 降级为 100% 不透明实面（Light `#FCFCFD` [`rgb(252, 252, 253)`] / Dark `#23262D` [`rgb(35, 38, 45)`]）且 `backdrop-filter: none` |
| **沙箱 `iframe` 右键透传与键盘导航** | 所有 AI 沙箱微组件与运行中 Rust 插件小组件的 `iframe` 均通过 `sandboxSdkScript` 监听 `contextmenu`（阻止浏览器原生菜单），将相对坐标经 `postMessage` 上报宿主并叠加 `iframe.getBoundingClientRect()` 偏移量换算为画布视口绝对坐标，弹出完全一致的 `WidgetContextMenu`（详见 §6.2.5）；桌面态右键任意小组件时原生 `.rightMouseDown` 同步赋予桌面窗口键盘焦点，菜单展开后支持 `↑ / ↓` 方向键轮切、`Enter` 执行与 `Esc`（Level 1）立即关闭 |
| **菜单宽度** | 固定 **`188px`**（超长标签单行截断，防宽度抖动） |
| **外容器内边距** | **`6px`**（与 `8px` 菜单项圆角满足 `14px - 6px = 8px` 精确同心几何） |
| **单菜单项尺寸** | 高度 **`26px`**，水平内边距 **`8px`**，圆角 **`8px`**，图标与文字间距 **`8px`**；字号 `13px / 18px`，字重 `400` |
| **菜单项 Hover / 聚焦态** | 对齐 macOS 原生菜单：背景填充 `var(--sd-accent)`，前景文字与图标切换为高对比反色 `var(--sd-rt-accent-ink)`（`#FFFFFF` 或 `#0F172A`），无多余缩放跳动 |
| **分组分割线** | 高度 **`1px`**，上下外边距 **`5px`**，左右内缩 **`8px`**；颜色 Dark `rgba(255, 255, 255, 0.12)` / Light `rgba(15, 23, 42, 0.10)`（`reducedTransparency: true` 分别为 `0.18` / `0.16`） |
| **视口防裁切规则** | 默认以光标点为锚点展开；距视口四边保留至少 **`12px`** 安全余量，右侧或底部不足时自动向内翻转 `transform-origin` 与展开方向 |
| **关闭与自动回收条件** | 点击任意菜单项后立即关闭（选择「外观与风格… / 插件参数… / 微调需求… / 抽屉 / 编辑桌面…」时按 §5.8.2 自动替换冲突的 L-Main 浮层）；点击菜单外任意区域（含其他浮层区域，由 `z-54` 全屏遮罩捕获）、按 `Esc`（Level 1）、窗口失焦、跨模式切换或目标 `widgetId` 从活跃列表消失时立即回收清空 `menuState` |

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
5. **组件专属业务动作组（按卡片或行级目标动态展示）**：
   - 支持卡片级与行级右键上下文动作（如项目行在编辑器 / iTerm2 / Finder 打开、端口行打开或复制地址、文件行 Quick Look 预览 / Finder 定位 / 复制路径、工作流主线直达、以及 `刷新数据` / `一句话微调…`）。
6. *— 分割线 —*
7. **生命周期组**：
   - `收纳至历史抽屉`（归档移除出当前桌面，保留于历史抽屉可恢复）。

---

### 5.3 桌面编辑模式精确规范（Edit Mode）

通过右键菜单「编辑桌面…」进入，提供纯粹直觉的 macOS 原生位置调整与尺寸缩放体验，不引入全屏暗幕：

| 编辑态元素 | 精确视觉参数与交互行为 |
| :--- | :--- |
| **画布背景、模式清场与退出机制** | **不铺黑幕遮罩**（壁纸完全自然可见，区别于 HUD Quick Peek）；编辑态空白背板（`z-10`）同步拦截 `onContextMenu`（阻止浏览器原生菜单并直接退出编辑态）；点击任意空白桌面、点击顶部「完成」胶囊或按 `Esc`（Level 7）立即退出编辑态——同步自动关闭 `HistoryDrawer`、`StyleStudioPopover`、全部插件浮层与背面翻转态，清空 `snapPreview`，并通知原生释放键盘焦点、恢复桌面点击穿透 |
| **卡片浮动高亮轮廓与业务交互彻底隔离（`inert` + 零穿透）** | 所有小组件呈现清晰微光高亮框：<br>· 未锁定：`1.5px solid color-mix(in srgb, var(--sd-accent) 42%, rgba(255,255,255,0.45))`<br>· 已锁定：`1.5px solid color-mix(in srgb, var(--sd-accent) 75%, transparent)`<br>静态轻微上浮 `scale(1.005)`，卡片本体光标为 `grab`（拖起时 `grabbing`）；<br>· **编辑态业务隔离硬约束**：进入编辑态（`.sd-widget-editing`）时，小组件业务内容容器 **`[data-widget-body]` 必须挂载 HTML 原生 `inert` 属性**（同步封锁鼠标点击与键盘 Tab/Enter 聚焦），并在 CSS 层面强制施加 `.sd-widget-editing [data-widget-body], .sd-widget-editing [data-widget-body] * { pointer-events: none !important; }`，彻底杜绝点击文件夹、编辑器、iTerm2、端口、复制按钮或沙箱 `<iframe>` 内部控件穿透触发外部应用；仅外层卡片拖拽与四角编辑控件（左上锁圆标、右上样式工坊/插件参数微标、右下缩放手柄）保持可交互 |
| **编辑态插件参数防翻转死锁** | 编辑态下点击插件卡片右上角「插件参数齿轮」微标时，**严禁在编辑态拖拽阻断层内执行 M6 原地 3D 背面翻转**（防止整个背面落入 `inert` / `pointer-events: none` 导致连「返回正面」都无法点击的 100% 死锁）；**统一弹出侧边 `280px` `PluginInspectorPopover`**（挂载 `z-48`，独立于卡片业务阻断层，支持 `ResizeObserver` 防裁切与点击外部 `closeWithFlush`，详见 §5.8.2 & §11.2.4） |
| **迷你胶囊（Zen Pill `42px`）编辑态与外观对齐** | 已折叠为 `42px` 迷你胶囊的小组件在进入编辑态时，同步呈现编辑态高亮轮廓、左上角 `24×24px` 锁定/解锁圆标与 `grab` 拖拽能力，并**禁用单击展开**（防止拖拽误触展开）；同时 `ZenPillCollapsedSurface` 在桌面态与编辑态下均同步继承卡片 `appearance` 预设背景/主色护盾与 `data-card-ink` 墨水极性，并保证 Web 与原生悬停缩放严格对齐（详见 §11.4 #5） |
| **左上角锁定 / 解锁圆标** | **仅在编辑模式显示**；挂载于小组件外层容器（外层容器必须设 `overflow: visible`，内层内容容器独立以 `border-radius: 22px; overflow: hidden` 裁切，防止圆标被裁断）：<br>· 位置：`top: -9px; left: -9px; z-index: 10`<br>· 尺寸：视觉直径 **`24×24px`** 正圆（`border-radius: 9999px`），透明点击热区 **`28×28px`**<br>· **已锁定态**：实心 `var(--sd-accent)` 填充 + `12×12px` 锁定图标（`var(--sd-rt-accent-ink)`）+ `1.5px solid rgba(255,255,255,0.45)` 外环 + `0 2px 8px rgba(0,0,0,0.24)`<br>· **未锁定态**：Dark `rgba(44,46,54,0.84)` / Light `rgba(250,251,255,0.88)` + `1px` 细描边（Dark `rgba(255,255,255,0.22)` / Light `rgba(15,23,42,0.14)`）+ `12×12px` 开锁图标（`--sd-text-secondary`，Hover 转 `--sd-text-primary`） |
| **右下角精致圆弧缩放手柄** | **仅在编辑模式显示**，贴合 `22px` 外圆角几何的同心圆弧指示柄（严禁使用生硬三角形斜线）：<br>· 交互热区：**`28×28px`** 锚定卡片右下角（`right: 0; bottom: 0`），光标 `nwse-resize`<br>· 视觉形态：SVG 90° 右下同心圆弧，半径 `12px`（内缩边缘 `6px`），`stroke-width: 2.5px; stroke-linecap: round; fill: none`<br>· 颜色：默认 Dark `rgba(255,255,255,0.52)` / Light `rgba(15,23,42,0.36)`；Hover 或缩放激活时切换为 `var(--sd-accent)` 且 `stroke-width: 3px`<br>· 缩放约束：最小尺寸 `2×2` 网格单元，最大不超过画布边界且不侵入已锁定锚点；拖拽结束调用 `widget.updatePlacement` 并自动上锁 |
| **拖拽移动与缩放吸附预览框（`z-35` 提升层）** | **仅在拖拽位置或缩放尺寸进行中显示**（静止编辑态不画满屏杂乱网格线）：<br>· 落位预览框：`border-radius: 22px`，`1.5px dashed color-mix(in srgb, var(--sd-accent) 60%, transparent)`，填充 `color-mix(in srgb, var(--sd-accent) 10%, transparent)`；每次开始新一次拖拽时重置 `pulsePhase` 确保淡入动效完整播放；<br>· 被拖拽组件（`.sd-glass-regular.sd-widget-dragging`）：**提升至全局语义层 `z-35`**（脱离主画布 `z-20` 层叠上下文封锁，原生 `NativeGlassBackdropView` 同步升至 **Layer `35`**，详见 §5.8.3），拖过顶部三胶囊（`z-30`）与底部 Dock（`z-30`）时始终盖住静止组件与常规控制栏；叠加 `scale(1.02)`，原生背板升级为 `.regular` 且 Web 层同步启用 §1.1 浮层面板磨砂遮蔽层（`blur(28px) saturate(185%)`，Light `rgba(252, 252, 253, 0.78)` / Dark `rgba(27, 29, 34, 0.78)`，`text-shadow: none`，防拖过其他卡片/沙箱 `<iframe>` 时文字混叠），松手吸附整数网格、恢复 `z-20` / `.sd-glass-subtle` 透明融合并自动锁定；<br>· **`QuickNote` 编辑态顶栏双侧避让**：进入编辑模式时 `.sd-note-header-band` 左侧留白 `24px` 避让左上角锁圆标、右侧同步留白 `24px` 避让右上角样式工坊调色盘微标 |
| **顶部居中三胶囊控制组与主次层次（「AI 美化布局」+「完成」+「抽屉 (N)」）** | **仅在编辑模式显示**，画布顶部水平居中，距顶部安全边 **`16px`**（`top: 16px`），三枚顶层 `.sd-glass-pill` 横向并排、间距 **`8px`**（均挂载真机 `NSGlassEffectView(.regular, cornerRadius: height / 2)` + Web §1.1 **顶层胶囊磨砂遮蔽层** `background-color` 保持 `alpha = 0.76`、`backdrop-filter: blur(28px) saturate(185%)`、`text-shadow: none`，`height: 34px`，圆角 `9999px`），以清晰三档视觉权重区分主次：<br>· **左侧「AI 美化布局」胶囊（`.sd-edit-beautify-pill`，智能特色入口）**：水平内边距 **`14px`**，左侧配 `13×13px` 星芒图标（`SparklesIcon`，`storeIndigo` Light `#525BCA` / Dark `#AEB1FF`）+ `13px / 18px font-medium` 文案 **`AI 美化布局`**（`--sd-text-primary`）；叠加克制靛紫微光边缘（`color-mix(in srgb, #525BCA 36%, var(--sd-glass-specular-border))`）；单击触发全局未锁定组件 4-4-4 Bento 美化排布与可视化美学审校闭环（严格绕开全部已锁定锚点），执行中进入 `busy` 禁用态防重复触发；<br>· **中间「完成」胶囊（`.sd-edit-done-pill.sd-edit-done-pill--primary`，蓝宝石渐变主视觉焦点，对齐 `MacButtonStyle(.primary)`）**：水平内边距 **`18px`**，最小宽度 **`84px`**，保留底层 `background-color: var(--sd-rt-overlay-pill-bg)`（维持 `alpha = 0.76` 契约）与 `backdrop-filter: blur(28px) saturate(185%)`，通过 `background-image` 叠覆蓝宝石垂直渐变（Light `linear-gradient(180deg, rgba(0, 100, 217, 0.92), #0064D9)` / Dark `linear-gradient(180deg, rgba(0, 102, 222, 0.92), #0066DE)`）+ `inset 0 0 0 0.75px rgba(255, 255, 255, 0.28)` 内高光边 + 蓝宝石辉光投影（`0 3px 10px -1px rgba(0, 100, 217, 0.30)`）+ 左侧 `13×13px` 纯白对勾图标 + **`13px / 18px font-semibold` `#FFFFFF`** 主文案 **`完成`**（对比度 L **5.49:1** / D **5.31:1**；`reducedTransparency: true` 切换高对比纯实底 `#0052B4` L **7.27:1** / `#0066DE` D、零模糊；Hover 轻提亮，Active `scale(0.97)`）；<br>· **右侧「抽屉 (N)」胶囊（`.sd-edit-drawer-pill`，轻量化次级胶囊）**：水平内边距 **`13px`**，左侧可选 `13×13px` 收纳图标 + `13px / 18px font-medium` 文案 **`抽屉 (N)`**（常态 `--sd-text-secondary`，Hover 转 `--sd-text-primary`，数量 `(N)` 启用 `SF Mono tabular-nums`），保持克制低权重视觉边界，单击展开/收起历史收纳抽屉 |

---

### 5.4 HUD / 编辑态「AI 美化布局」与可视化审校分阶段交互反馈规范

当用户在 HUD Smart Prompt Bar 提交需求或在编辑态点击「AI 美化布局」后，前端通过顶层悬浮进度胶囊（`.sd-prompt-status-pill`，高 `32px`，`padding: 0 14px`，圆角 `9999px`，启用 §1.1 顶层胶囊磨砂遮蔽层，严禁内部二次 `backdrop-filter`）呈现**四阶段可视化审校流转**，让用户清晰感知 AI 正在执行版式规划、离屏渲染审图与美学自动精修：

- **定位规则与可点击升级**：HUD / 桌面单卡微调态悬浮于 Smart Prompt Bar 正上方 `10px` 居中；编辑态执行「AI 美化布局」时悬浮于顶部三胶囊控制组正下方 `10px` 居中（位于 `z-30`，独立上报热区、不遮挡两侧轨道核心组件）；当存在对话会话或后台助手任务时，`.sd-prompt-status-pill` 升级为**原生可点击 `<button type="button">` 胶囊**（带 Hover 态与明确 **`展开 ▴`** 指示），单击立即重新展开 `.sd-assistant-thread`（详见 §5.5.6 `PromptBarSecondarySlot` 解耦与 `DesktopPlannerStatusOverlay` 桌面常态跨模式闭环规范）。
- **结构组成**：左侧 **4 枚微型阶段节点**（`5×5px` 圆点，间距 `4px`：已完成实心 `--sd-success`、进行中脉冲 `--sd-accent`、精修中脉冲 `--sd-warning`、未到达低透灰 `rgba(148,163,184,0.35)`） + 中部 `12px / 16px font-medium` 阶段状态文案（`--sd-text-primary`） + 右侧可选**美学评分微胶囊**（`10.5px SF Mono font-semibold tabular-nums`，高 `18px`，圆角 `9999px`） + 胶囊底缘内嵌 **`2px` 分阶段确定性进度细条**（随阶段平滑推进宽度）。

| 阶段序号 | 阶段名称 | `planner.status` 协议映射 / 进度条宽度 | 节点点阵态 | 标准文案与评分微胶囊 | 动效与退场 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Stage 1** | **构思版式** | `state: "thinking"` / **`25%`** | 点 1 强调色脉冲，点 2–4 待命 | `正在构思 4-4-4 Bento 版式…` | 进度条 `260ms ease-out` 推进至 `25%`（`scaleX(0.25)`） |
| **Stage 2** | **离屏渲染可视化审校** | `state: "generating"`（离屏审校文案）/ **`55%`** | 点 1 绿，点 2 强调色脉冲，点 3–4 待命 | `正在离屏渲染并执行可视化美学审校…` | 进度条推进至 `55%`（`scaleX(0.55)`）；可叠加轻量微光扫过进度条 |
| **Stage 3** | **评分与自动精修**（仅当首轮 `< 82` 分或检出 P0 缺陷时触发） | `state: "generating"`（精修轮次文案）/ **`82%`** | 点 1–2 绿，点 3 琥珀/强调色脉冲，点 4 待命 | `美学评分偏低，自动精修对齐与比例（第 2/2 轮）…` + 琥珀微胶囊如 **`74/100`** | 进度条推进至 `82%`（`scaleX(0.82)`）；桌面未锁定组件等待精修完成后统一以 `380ms` 流体平滑重排（见 §5.6.1），避免半成品闪烁 |
| **Stage 4** | **验证通过评分提示** | `state: "ready"`（`targetWidgetId: "layout-plan"`）/ **`100%`** | 4 点全绿（`--sd-success`） | · 达标（`>= 82`）：`美学验证通过` + 翡翠微胶囊 **`91/100`**（Dark 底 `rgba(48,209,88,0.20)` 字 `#7BF09A` / Light 底 `rgba(48,209,88,0.14)` 字 `#0A4A1D`）<br>· 达迭代上限单调择优兜底（`< 82`）：`已应用最优布局` + 中性微胶囊如 **`79/100`** | 停留 **`2400ms`** 后以 `200ms ease-out` 平滑淡出；`reducedMotion: true` 切为静态节点切换与 `120ms linear` 淡出 |

> **零协议膨胀契约**：编辑态「AI 美化布局」按钮直接复用现有 `widget.submitPrompt` 入口，四阶段反馈完全复用既有 `planner.status`（`state: "thinking" | "generating" | "ready" | "error"`，`targetWidgetId: "layout-plan"`）的 `state` 与 `message`（解析阶段关键词与 `N/100` 评分徽章），不扩展 Bridge RPC 或事件 Schema 枚举。

---

### 5.5 Liquid Glass 悬浮对话助手面板与多意图 Smart Prompt Bar 交互规范（Conversational Desktop Assistant）

升级版桌面智能交互采用**「底部浮动胶囊输入条（`SmartPromptBar`）+ 上方轻量展开的透明玻璃对话流（`AssistantThreadPanel` / `.sd-assistant-thread`）」**组合形态，在 HUD 呼出态与右键微调态下均保持桌面视口上部通透可见，让用户**边聊边透过半透明界面实时看到桌面组件移动、收纳、重排与换装**。

#### 5.5.1 整体空间形态与展开/收起联动规则

```text
┌─────────────────────────────────────────────────────────────────────────┐
│                       通透可见的桌面小组件画布（≥ 56vh）                  │
│             用户边对话边实时观看组件移动、归档、新建与 4-4-4 重排           │
├─────────────────────────────────────────────────────────────────────────┤
│            ┌───────────────────────────────────────────────┐            │
│            │ ✨ AI 桌面助手  [🎯 时钟]     [新对话] [收起]  │  ← 38px   │
│            ├───────────────────────────────────────────────┤            │
│            │                      ┌────────────────────┐   │  max-height│
│            │                      │ 仅保留时钟，清理其余│   │  min(44vh, │
│            │                      └────────────────────┘   │   360px)   │
│            │ ┌──────────────────────────────────────────┐  │  纵向滚动   │
│            │ │ ┌──────────────────────────────────────┐ │  │            │
│            │ │ │ ✨ 思考与执行过程·2 步·2 项操作·2.4s ▴│ │  │ ← 轨迹区   │
│            │ │ │ 01 分析桌面与锚点 · 0.6s           ● │ │  │  max 180px │
│            │ │ │ │ ┌────────────────────────────────┐ │ │  │            │
│            │ │ │ │ │ 先检查锁定锚点，避免误删快捷便签…│ │ │  │ ← 思考块   │
│            │ │ │ │ └────────────────────────────────┘ │ │  │  max 112px │
│            │ │ │ 02 执行收纳与重排 · 1.8s          🔒 │ │  │            │
│            │ │ │ │ [● 整理桌面 4→1] [🔒 跳过锁定 1 项] │ │  │ ← 工具明细 │
│            │ │ │ │   ↳ 离屏视觉审校 92/100             │ │  │ ← 子步骤日志│
│            │ │ └──────────────────────────────────────┘ │  │            │
│            │ │ 已为你收纳 3 个未锁定组件；快捷便签处于锁定│  │            │
│            │ │ [✨ 添加番茄钟] [+ 补齐构建监视]          │  │ ← 提案胶囊  │
│            │ │ ┌──────────────────────────────────────┐ │  │            │
│            │ │ │ 🔒 涉及 1 个已锁定组件：快捷便签      │ │  │            │
│            │ │ │ [确认一并处理]  [保持锁定]            │ │  │            │
│            │ │ └──────────────────────────────────────┘ │  │            │
│            │ │ [↩ 撤销此次调整]               [92/100] │  │            │
│            │ └──────────────────────────────────────────┘  │            │
│            └───────────────────────────────────────────────┘            │
│                                  ↕ 10px                                 │
│            ╭───────────────────────────────────────────────╮            │
│            │ ✨ [🎯 时钟 ×] 告诉我你的需求：定制实用小组件… │  ← 48px   │
│            ╰───────────────────────────────────────────────╯            │
└─────────────────────────────────────────────────────────────────────────┘
             ◄─────────────── max-width: 680px ──────────────►
```

- **垂直空间预算**：对话浮层面板（`.sd-assistant-thread`）锚定于 `SmartPromptBar` 正上方，间距严格 **`10px`**（复用底部悬浮栈 `gap: 10px`），同宽 **`max-width: 680px; width: 100%;`**，最大高度严格封顶 **`max-height: min(44vh, 360px)`**，确保 `1440×900` 最小基准屏下桌面视口上方留出超过 `56%` 净空视野；
- **内部滚动与稳定自动滚底**：面板采用 `display: flex; flex-direction: column; overflow: hidden;`，紧凑顶栏固定不滚动，中间消息区（`.sd-assistant-messages`）开启 `flex: 1; min-height: 0; overflow-y: auto;` 并复用 `.sd-widget-scroll` 细隐形滚动条；有新消息、流式思考增量、工具步骤更新、一键创意提案胶囊或确认卡追加时稳定自动滚底——`useStreamingAutoScroll` 在程序滚底期间标记屏蔽中间滚动事件竞争（或在流式高频写入期统一 `behavior: "auto"`，防 `smooth` 滚动被误判为用户主动上滚而中断跟底），`reducedMotion: true` 恒为瞬时定位 `behavior: "auto"`；
- **浮层互斥防遮挡与收起态永不断链秩序**：
  1. **无历史消息 / 点击「新对话」清空后**：自动收起 `.sd-assistant-thread` 不占高度，底部恢复清爽单行 `SmartPromptBar` + 4 枚上下文感知动态创意建议芯片行；
  2. **存在消息且面板展开时**：自动隐藏底部 4 枚动态创意建议芯片行，避免双层堆叠遮挡桌面；执行过程中的流式思考与每一步工具明细直接内联呈现于当前助手气泡的 `.sd-assistant-trace--live`（无 `steps` 场景回退至 `.sd-tool-chip` `running` 态），不再额外堆叠第二枚独立 `PromptStatusPill`；当在 HUD 中打开主检查器或抽屉等 L-Main 浮层（见 §5.8.2）时，自动收起 `.sd-assistant-thread` 防遮挡但完整保留会话历史与可点击重展入口；
  3. **收起态永不断链与退场防重叠原则**：存在消息或运行中任务但用户点击「收起」（或按 `Esc` Level 5 收折）时，隐藏 `.sd-assistant-thread` 并保留当前会话历史，输入条正上方按 **§5.5.6 `PromptBarSecondarySlot` 解耦组合规范** 始终呈现可点击的重展入口（执行/审校中为可点击 `PromptStatusPill` 带「展开 ▴」、错误态同时保留可关闭 `PromptErrorBanner` 与 `ExpandAssistantPill`、完成态常驻 `对话 (N) ▴` 并在有涉锁确认项时附琥珀提醒微标）；`ExpandAssistantPill` 与正在播退场动画的 `.sd-assistant-thread--exiting` 须保持错位占位或平滑衔接，杜绝退场玻璃瞬间盖住重开胶囊。

#### 5.5.2 对话浮层面板（`.sd-assistant-thread`）材质、原生热区与单层模糊红线

| 规格项 | 精确参数与契约属性 |
| :--- | :--- |
| **定位与几何** | 位于 `SmartPromptBar` 正上方 `10px` 水平居中；`width: 100%; max-width: 680px; max-height: min(44vh, 360px);`；外圆角 **`22px`**（`var(--sd-radius-outer)`），`isolation: isolate; overflow: hidden;` |
| **玻璃材质（Web Frosted Occlusion Shield）** | 严格遵循 §0 / §1.1 / §1.6 Regular Liquid Glass 浮层磨砂遮蔽层（`native` 与 `mock` 双模式在 `reducedTransparency == false` 下统一生效，对齐 `OhMyMacTheme`）：<br>· `backdrop-filter: blur(28px) saturate(185%); -webkit-backdrop-filter: blur(28px) saturate(185%);`<br>· **Light 底色**：`rgba(252, 252, 253, 0.78)`<br>· **Dark 底色**：`rgba(27, 29, 34, 0.78)`<br>· 1px Specular Rim 镜面斜角描边（`::before` mask）+ `box-shadow: var(--sd-glass-inner-glow), var(--sd-glass-shadow)` + `text-shadow: none` |
| **原生背板与点击穿透同步属性** | 面板根节点**必须显式标注**以下 4 项热区属性以同步原生 `NSGlassEffectView(.regular, cornerRadius: 22)` 与点击拦截：<br>· `data-hit-region="true"`<br>· `data-hit-id="sd-assistant-thread"`<br>· `data-corner-radius="22"`<br>· `data-glass-style="regular"`<br>面板收起或卸载时同步移出热区列表、即时销毁原生背板，零残影 |
| **单层模糊硬红线** | `.sd-assistant-thread` 内部全部子元素——包括用户气泡（`.sd-assistant-msg--user`）、助手气泡（`.sd-assistant-msg--assistant`）、**实时思考与执行轨迹（`.sd-assistant-trace`）及其全部子元素（`.sd-trace-toggle`、`.sd-trace-step`、`.sd-trace-thinking`、`.sd-trace-tool`、`.sd-trace-log`）**、工具步骤胶囊（`.sd-tool-chip`）、一键创意提案胶囊（`.sd-assistant-proposal-chip`）、锁定二次确认卡（`.sd-locked-confirm-card`）、视觉评分徽章、顶栏按钮与「撤销此次调整」胶囊——一律严格强制 **`backdrop-filter: none; -webkit-backdrop-filter: none; box-shadow: none;`**。<br>**强制零模糊选择器清单**（与 §1.6 规则 #3 保持 100% 同步）：<br>`.sd-assistant-thread :is(.sd-glass-pill, .sd-assistant-msg, .sd-assistant-trace, .sd-trace-toggle, .sd-trace-step, .sd-trace-thinking, .sd-trace-tool, .sd-trace-log, .sd-tool-chip, .sd-assistant-proposal-chip, .sd-locked-confirm-card, button)` |

#### 5.5.3 紧凑顶栏规格（`.sd-assistant-header`）

| 区域 | 精确视觉参数 |
| :--- | :--- |
| **容器骨架** | 高度 **`38px`**，`flex-shrink: 0; padding: 7px 12px;`，`display: flex; align-items: center; justify-content: space-between; gap: 8px;`；底部分割线 `0.5px solid`（Dark `rgba(255,255,255,0.10)` / Light `rgba(15,23,42,0.08)`） |
| **左侧标识区** | `SparklesIcon`（**`13×13px`**，`color: var(--sd-accent)`）+ 标题 **`AI 桌面助手`**（**`12px / 16px font-semibold --sd-text-primary`**，间距 `6px`）+ **可选焦点组件微标**（仅当当前会话锚定右键微调组件时显示：`🎯 <组件名>`，高 `20px`，`padding: 0 7px`，圆角 `9999px`，`max-width: 140px` 单行省略，`11px / 14px font-medium`，底色 `color-mix(in srgb, var(--sd-accent) 14%, transparent)`，描边 `0.5px solid color-mix(in srgb, var(--sd-accent) 32%, transparent)`，字色 `--sd-text-primary`） |
| **右侧控制胶囊** | 横向并排两枚轻胶囊按钮（间距 `6px`），高 **`24px`**，`padding: 0 9px`，圆角 **`9999px`**，`11px / 14px font-medium`，`--sd-text-secondary`（Hover 转 `--sd-text-primary`），零 `backdrop-filter` 与零外投影：<br>· **「新对话」**：调用 `assistant.resetSession` 清空会话消息、撤销历史与待确认卡并收起面板；常态底 Dark `rgba(255,255,255,0.06)` / Light `rgba(15,23,42,0.045)`，描边 `0.5px`（Dark `rgba(255,255,255,0.12)` / Light `rgba(15,23,42,0.10)`），Hover 提亮至 Dark `0.12` / Light `0.09`，Active `scale(0.97)`；<br>· **「收起」**：仅折叠对话浮层面板并保留上下文会话，样式同「新对话」，支持点击或 `Esc` 快捷触发 |

#### 5.5.4 消息气泡层次、实时流式思考与执行轨迹、4 态工具胶囊、一键创意提案胶囊与底部操作栏

消息滚动容器（`.sd-assistant-messages`）内边距 `10px 12px`，`display: flex; flex-direction: column; gap: 8px;`。所有气泡严守同心圆角 **`12px`**、无外投影与零 `backdrop-filter`：

| 元素 | 对齐 / 尺寸 / 圆角 | Light 表面与描边 | Dark 表面与描边 | 排版与交互细节 |
| :--- | :--- | :--- | :--- | :--- |
| **用户气泡**<br>(`.sd-assistant-msg--user`) | 右对齐（`align-self: flex-end`）；**`max-width: 82%`**；内边距 `7px 11px`；圆角 **`12px`** | 底色 **`rgba(0, 98, 204, 0.12)`**；描边 `0.5px solid rgba(0, 98, 204, 0.28)` | 底色 **`rgba(64, 156, 255, 0.20)`**；描边 `0.5px solid rgba(64, 156, 255, 0.36)` | 正文 `13px / 19px font-normal --sd-text-primary`（极限反色壁纸对比度 Light 7.86:1 / Dark 6.30:1），`user-select: text; white-space: pre-wrap;` |
| **助手气泡**<br>(`.sd-assistant-msg--assistant`) | 左对齐（`align-self: flex-start`）；**`max-width: 92%`**；内边距 `9px 11px`；圆角 **`12px`**；内部纵向间距 `7px` | 底色 **`rgba(15, 23, 42, 0.045)`**；描边 `0.5px solid rgba(15, 23, 42, 0.09)` | 底色 **`rgba(255, 255, 255, 0.06)`**；描边 `0.5px solid rgba(255, 255, 255, 0.12)` | 内含 5 段可选结构：① **实时流式思考与每一步执行轨迹（`.sd-assistant-trace`，当消息仅含 `toolCalls` 不含 `steps` 时平滑回退为 `.sd-tool-chip-row` 工具胶囊行）**；② 最终自然语言 / Markdown 回复正文（**`13px / 19px --sd-text-primary`**，极限对比度 Light 8.30:1 / Dark 6.64:1，`user-select: text`）；③ 一键创意提案胶囊行（`.sd-assistant-proposals`，最多 3 枚）；④ 锁定组件二次确认卡（有 `pendingConfirmation` 时）；⑤ 底部操作栏 |
| **底部操作栏**<br>(`.sd-assistant-msg-footer`) | `width: 100%; display: flex; flex-wrap: wrap; align-items: center; justify-content: space-between; gap: 6px; padding-top: 2px;`（左右均衡分布） | 同气泡内衬体系 | 同气泡内衬体系 | · **左侧 —「↩ 撤销此次调整」交互胶囊**（仅当 `canUndo == true` 时显示）：高 **`24px`**，`padding: 0 10px`，圆角 **`9999px`**，`11.5px / 15px font-medium --sd-text-primary`；Light 底 `rgba(15,23,42,0.06)` 描边 `0.5px solid rgba(15,23,42,0.14)`（Hover `0.11`）/ Dark 底 `rgba(255,255,255,0.09)` 描边 `0.5px solid rgba(255,255,255,0.18)`（Hover `0.15`）；点击调用 `assistant.undoTurn` 回滚该轮桌面变更并切为禁用微标「已撤销」防重复回滚；<br>· **右侧 — 可选视觉评分徽章**（`visualScore !== null`，无撤销按钮时通过 `margin-left: auto` 靠右锚定）：直接复用 `.sd-review-score-badge`（高 `18px`，圆角 `9999px`，`10.5px SF Mono font-semibold tabular-nums`：`>= 82` 翡翠绿，`< 82` 中性柔透） |

**实时流式思考过程与每一步执行轨迹（`.sd-assistant-trace`，衔接 `ADR-0012`）精确规格**：
为让用户在 AI 执行中与执行完成后均能清晰看到**模型的思考过程与每一步真实执行轨迹**（彻底取代单行静态占位文案，并在完成后持久保留可回溯），在助手气泡 `.sd-assistant-msg--assistant` 内部最上方、最终 Markdown 回复正文之前嵌入轻量同心时间轴模块 `.sd-assistant-trace`：

1. **双态生命周期与默认展开策略**：
   - **执行中 Live 态（`.sd-assistant-trace--live`）**：
     - **默认展开**，随流式事件实时增量写入思考文本、步骤节点、工具明细与工具内部子步骤日志；
     - **顶部状态行（`.sd-trace-toggle.sd-trace-toggle--live`）**：左侧 `6×6px` 脉冲强调色圆点（`--sd-accent`，`1400ms` 脉冲；`reducedMotion: true` 静态实心无脉冲）+ 标题 **`正在思考与执行 · 第 N 步`**（步数 `N` 强制 `SF Mono tabular-nums`）+ 右侧折叠指示箭头 **`▴` / `▾`**（原生 `<button type="button">` + `aria-expanded`，高 **`24px`**，圆角 **`8px`**，执行中亦允许用户手动折叠/重展）。
   - **完成后 Settled 持久态（`.sd-assistant-trace--settled`）**：
     - **持久保留完整思考过程与每一步执行轨迹，严禁执行完成后清空**；
     - **顶部可点击折叠切换条（`.sd-trace-toggle`）**：原生 `<button type="button">` 语义 + **`aria-expanded="true|false"`** + `aria-controls`，高 **`24px`**，圆角 **`8px`**，`padding: 0 8px`，`gap: 6px`；左侧 `11×11px` 星光/步骤微标（默认 `--sd-accent`，含 `failed` 切 `--sd-danger`，含 `skipped_locked` 且无失败切 `--sd-warning`）+ 摘要文案 **`思考与执行过程 · N 步 · M 项操作 · X.Xs`**（`N`、`M`、`X.Xs` 数值强制 `SF Mono tabular-nums`）+ 右侧 **`▴`**（展开） / **`▾`**（收起）；
     - **默认展开与空间保护策略**：
       - **最新一条助手消息**若包含 `steps`（思考过程或执行步骤），完成后**默认保持展开**，轨迹主体容器（`.sd-trace-body`）强制 **`max-height: 180px; overflow-y: auto;`**（复用 `.sd-widget-scroll` 细隐形滚动条），**绝不挤爆外层 `.sd-assistant-thread` 最大高度 `min(44vh, 360px)`**，确保最终回复正文与上部 `>= 56vh` 桌面视野始终通透可见；
       - **更早的历史轮次助手消息**默认收起为单行 `24px` `.sd-trace-toggle` 切换条，随时可单击重展回看完整思考与执行步骤；
       - 若收起态轨迹中存在 **`skipped_locked`** 或 **`failed`** 警示操作，切换条微标切换对应警示色（琥珀 / 珊瑚红），并在切换条下方直接外显高可读警示项，确保涉锁与失败信息不被折叠遮蔽。
   - **向后兼容回退规则**：当消息（旧数据或极简场景）**仅含 `toolCalls` 而不含 `steps`** 时，平滑回退至下方既有 `.sd-tool-chip-row` 工具胶囊行，且涉锁警示项 `skipped_locked` 与失败项 `failed` 始终高可读外显。

2. **结构层级、Light / Dark 常态底色、`0.5px` 描边与排版精确参数表**：

| 组件 / 类名 | 几何、布局与滚动约束 | Light 常态（底色 / `0.5px` 描边 / 文本） | Dark 常态（底色 / `0.5px` 描边 / 文本） | 排版、状态与对比度要点 |
| :--- | :--- | :--- | :--- | :--- |
| **轨迹容器外框**<br>(`.sd-assistant-trace`) | 圆角 **`10px`**（同心缩进于 `12px` 助手气泡）；`padding: 6px 8px; display: flex; flex-direction: column; gap: 6px;`；主体 `.sd-trace-body` 展开态 **`max-height: 180px; overflow-y: auto;`**（复用 `.sd-widget-scroll`） | 底 `rgba(34, 47, 78, 0.03)`<br>描边 `0.5px solid rgba(34, 47, 78, 0.09)` | 底 `rgba(242, 247, 255, 0.035)`<br>描边 `0.5px solid rgba(242, 247, 255, 0.10)` | Live 态描边可微提为 `color-mix(in srgb, var(--sd-accent) 30%, transparent)`；**零 `backdrop-filter`、零 `box-shadow`**；主文本常规对比度 Light **12.99:1** / Dark **11.85:1** |
| **顶部折叠切换条**<br>(`.sd-trace-toggle`) | `button` + `aria-expanded`；高 **`24px`**，`width: 100%`，`padding: 0 8px`，圆角 **`8px`**，`display: flex; align-items: center; gap: 6px;` | 常态底 `rgba(34, 47, 78, 0.045)`（Hover `0.08`）<br>描边 `0.5px solid rgba(34, 47, 78, 0.10)`<br>字 `--sd-text-primary` | 常态底 `rgba(242, 247, 255, 0.055)`（Hover `0.10`）<br>描边 `0.5px solid rgba(242, 247, 255, 0.11)`<br>字 `--sd-text-primary` | `11.5px / 15px font-medium --sd-font-sans`，其中步数/操作数/耗时段强制 `--sd-font-mono tabular-nums`；Active `scale(0.99)`；`focus-visible` 为 `2px solid var(--sd-accent)` |
| **步骤时间轴节点与步号徽标**<br>(`.sd-trace-step` · `.sd-trace-step-badge`) | 左侧垂直连接线宽 **`1px`**（贯通各步、末步止于徽标下缘）；步号徽标 `01`/`02` 尺寸 **`20×16px`**，圆角 **`5px`**；步骤间距 `gap: 8px`；单步头部横向分布：步号 + 标题摘要 + 4 态状态指示 + 右侧耗时 | 线 `rgba(34, 47, 78, 0.12)`<br>徽标底 `rgba(34, 47, 78, 0.065)` / 描边 `0.5px solid rgba(34, 47, 78, 0.12)`<br>标题 `--sd-text-primary` / 耗时 `--sd-text-secondary` | 线 `rgba(242, 247, 255, 0.14)`<br>徽标底 `rgba(242, 247, 255, 0.08)` / 描边 `0.5px solid rgba(242, 247, 255, 0.14)`<br>标题 `--sd-text-primary` / 耗时 `--sd-text-secondary` | 步号 **`10px / 14px font-semibold SF Mono tabular-nums`**（`01`、`02`）；步骤标题 `11.5px / 16px font-medium`；耗时 **`10.5px / 14px SF Mono tabular-nums`**（如 `2.4s`）；状态指示复用 4 态语义（运行脉冲 `--sd-accent` / 完成翡翠 `--sd-success` / 涉锁琥珀 `LockIcon --sd-warning` / 失败珊瑚 `--sd-danger`）；运行中徽标叠 `color-mix(in srgb, var(--sd-accent) 16%, transparent)` |
| **思考过程浅底内衬块**<br>(`.sd-trace-thinking`) | 同心圆角 **`8px`**，`padding: 6px 8px`，**`max-height: 112px; overflow-y: auto;`**（复用 `.sd-widget-scroll`）；流式写入自动平滑滚底；末字符同行内联 `1.5×11px` `--sd-accent` 流式光标（`.sd-trace-cursor`，**仅在 Live 运行态的活跃末步显示**，非末步与 Settled 态不渲染） | 底 **`rgba(255, 255, 255, 0.46)`**<br>描边 `0.5px solid rgba(34, 47, 78, 0.09)`<br>字 `--sd-text-secondary` | 底 **`rgba(12, 15, 22, 0.34)`**<br>描边 `0.5px solid rgba(242, 247, 255, 0.10)`<br>字 `--sd-text-secondary` | **`11.5px / 17px font-normal --sd-text-secondary`**（`white-space: pre-wrap; word-break: break-word; user-select: text;`）；常规对比度 Light **5.11:1** / Dark **7.43:1**（Dark 最坏纯白壁纸仍 **4.83:1 ≥ 4.5:1**）；光标 `1000ms` 呼吸闪烁（`reducedMotion: true` 静态无闪烁） |
| **工具执行明细行**<br>(`.sd-trace-tool`) | 紧凑行 `min-height: 22px; padding: 2px 7px; border-radius: 7px; gap: 5px;`；必带契约属性 **`data-tool-status`** 与 **`data-tool-name`**；`ToolStepGlyph` 同步保留 `10×10px` 壁纸 `ImageFileIcon`、Rust 插件 `TerminalIcon` 与换肤 `style_widget` `PaletteIcon` | 复用下方 4 态工具语义色板（Light 底/0.5px 描边/高对比字色） | 复用下方 4 态工具语义色板（Dark 底/0.5px 描边/高对比字色） | `11px / 15px`（动作名 `--sd-font-sans font-medium`，目标 ID / 数量 / 评分 `--sd-font-mono tabular-nums`）；**Live 态 `design_rust_plugin_widget` 运行中同步支持 Rust Forge 5 阶段文案与 `SF Mono tabular-nums` 实时计时器**（与 Ghost Forge Card / `.sd-tool-chip` 同频，`reducedMotion: true` 降频为 `1000ms`）；`skipped_locked` 与 `failed` 保持高亮警示态，全壁纸对比度 ≥ 4.79:1 |
| **工具内部子步骤日志**<br>(`.sd-trace-log`) | 二级缩进 `margin-left: 8px; padding: 1px 0 1px 9px;`，左侧 `1px solid` 柔和缩进引导线（Light `rgba(34,47,78,0.12)` / Dark `rgba(242,247,255,0.14)`），无背景填充与无外框 | 字 **`var(--sd-text-tertiary, rgba(76, 86, 103, 0.86))`** | 字 **`var(--sd-text-tertiary, rgba(192, 200, 214, 0.78))`** | **`11px / 15px font-normal`**（如「正在生成沙箱代码…」「离屏视觉审校 `89/100`」，数值启用 `SF Mono tabular-nums`）；注：`--sd-text-tertiary` 为画布内部语义别名，**零改动 `theme-tokens.schema.json` 19 项契约**，常规对比度 Light **4.65:1** / Dark **5.79:1**（降透明实面同步升至 **6.48:1 / 9.57:1**） |

```css
/* 实时流式思考过程与每一步执行轨迹（严格零模糊、零投影，不挤爆 .sd-assistant-thread） */
.sd-assistant-trace,
.sd-trace-toggle,
.sd-trace-step,
.sd-trace-thinking,
.sd-trace-tool,
.sd-trace-log {
  backdrop-filter: none;
  -webkit-backdrop-filter: none;
  box-shadow: none;
}

.sd-assistant-trace {
  display: flex;
  flex-direction: column;
  gap: 6px;
  padding: 6px 8px;
  border-radius: 10px;
  background: rgba(242, 247, 255, 0.035);
  border: 0.5px solid rgba(242, 247, 255, 0.1);
}

[data-appearance="light"] .sd-assistant-trace {
  background: rgba(34, 47, 78, 0.03);
  border-color: rgba(34, 47, 78, 0.09);
}

.sd-assistant-trace--live {
  border-color: color-mix(in srgb, var(--sd-accent) 30%, transparent);
}

.sd-trace-toggle {
  display: flex;
  align-items: center;
  gap: 6px;
  width: 100%;
  height: 24px;
  padding: 0 8px;
  border-radius: 8px;
  background: rgba(242, 247, 255, 0.055);
  border: 0.5px solid rgba(242, 247, 255, 0.11);
  color: var(--sd-text-primary);
  font: 500 11.5px / 15px var(--sd-font-sans);
  cursor: pointer;
  transition: background-color 120ms ease-out, border-color 120ms ease-out, transform 80ms ease-out;
}

.sd-trace-toggle:hover {
  background: rgba(242, 247, 255, 0.1);
}

.sd-trace-toggle:active {
  transform: scale(0.99);
}

.sd-trace-toggle:focus-visible {
  outline: 2px solid var(--sd-accent);
  outline-offset: 1px;
}

[data-appearance="light"] .sd-trace-toggle {
  background: rgba(34, 47, 78, 0.045);
  border-color: rgba(34, 47, 78, 0.1);
}

[data-appearance="light"] .sd-trace-toggle:hover {
  background: rgba(34, 47, 78, 0.08);
}

.sd-trace-body {
  display: flex;
  flex-direction: column;
  gap: 8px;
  max-height: 180px;
  overflow-y: auto;
  padding: 2px 2px 2px 0;
}

.sd-trace-step {
  position: relative;
  display: flex;
  flex-direction: column;
  gap: 5px;
  padding-left: 26px;
}

.sd-trace-step::before {
  content: "";
  position: absolute;
  top: 18px;
  bottom: -6px;
  left: 9.5px;
  width: 1px;
  background: rgba(242, 247, 255, 0.14);
}

.sd-trace-step:last-child::before {
  display: none;
}

[data-appearance="light"] .sd-trace-step::before {
  background: rgba(34, 47, 78, 0.12);
}

.sd-trace-step-badge {
  position: absolute;
  top: 0;
  left: 0;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 20px;
  height: 16px;
  border-radius: 5px;
  background: rgba(242, 247, 255, 0.08);
  border: 0.5px solid rgba(242, 247, 255, 0.14);
  color: var(--sd-text-primary);
  font: 600 10px / 14px var(--sd-font-mono);
  font-variant-numeric: tabular-nums;
}

[data-appearance="light"] .sd-trace-step-badge {
  background: rgba(34, 47, 78, 0.065);
  border-color: rgba(34, 47, 78, 0.12);
}

.sd-trace-thinking {
  max-height: 112px;
  overflow-y: auto;
  padding: 6px 8px;
  border-radius: 8px;
  background: rgba(12, 15, 22, 0.34);
  border: 0.5px solid rgba(242, 247, 255, 0.1);
  color: var(--sd-text-secondary);
  font: 400 11.5px / 17px var(--sd-font-sans);
  white-space: pre-wrap;
  word-break: break-word;
  user-select: text;
}

[data-appearance="light"] .sd-trace-thinking {
  background: rgba(255, 255, 255, 0.46);
  border-color: rgba(34, 47, 78, 0.09);
}

.sd-trace-cursor {
  display: inline-block;
  width: 1.5px;
  height: 11px;
  margin-left: 2px;
  vertical-align: -1.5px;
  border-radius: 1px;
  background: var(--sd-accent);
  animation: sd-trace-cursor-blink 1000ms ease-in-out infinite;
}

@keyframes sd-trace-cursor-blink {
  0%, 100% { opacity: 1; }
  50% { opacity: 0.2; }
}

.sd-trace-tool {
  display: flex;
  align-items: center;
  gap: 5px;
  min-height: 22px;
  padding: 2px 7px;
  border-radius: 7px;
  font: 500 11px / 15px var(--sd-font-sans);
}

.sd-trace-log {
  margin-left: 8px;
  padding: 1px 0 1px 9px;
  border-left: 1px solid rgba(242, 247, 255, 0.14);
  color: var(--sd-text-tertiary, rgba(192, 200, 214, 0.78));
  font: 400 11px / 15px var(--sd-font-sans);
}

[data-appearance="light"] .sd-trace-log {
  border-left-color: rgba(34, 47, 78, 0.12);
  color: var(--sd-text-tertiary, rgba(76, 86, 103, 0.86));
}

/* 无障碍降透明：100% 不透明高对比实面（>= 6:1） */
[data-reduced-transparency="true"] .sd-assistant-trace {
  background: #1e2128;
  border: 1px solid rgba(242, 247, 255, 0.18);
}

[data-reduced-transparency="true"][data-appearance="light"] .sd-assistant-trace {
  background: #edf0f4;
  border-color: rgba(34, 47, 78, 0.16);
}

[data-reduced-transparency="true"] .sd-trace-toggle {
  background: #30333a;
  border: 1px solid rgba(242, 247, 255, 0.2);
  color: #f1f4fa;
}

[data-reduced-transparency="true"][data-appearance="light"] .sd-trace-toggle {
  background: #e6ebf2;
  border-color: rgba(34, 47, 78, 0.18);
  color: #171a21;
}

[data-reduced-transparency="true"] .sd-trace-step-badge {
  background: #30333a;
  border: 1px solid rgba(242, 247, 255, 0.2);
  color: #f1f4fa;
}

[data-reduced-transparency="true"][data-appearance="light"] .sd-trace-step-badge {
  background: #dce3ee;
  border-color: rgba(34, 47, 78, 0.18);
  color: #171a21;
}

[data-reduced-transparency="true"] .sd-trace-thinking {
  background: #1b1d22;
  border: 1px solid rgba(242, 247, 255, 0.18);
  color: #c0c8d6;
}

[data-reduced-transparency="true"][data-appearance="light"] .sd-trace-thinking {
  background: #ffffff;
  border-color: rgba(34, 47, 78, 0.16);
  color: #4c5667;
}

[data-reduced-transparency="true"] .sd-trace-log {
  border-left-color: rgba(242, 247, 255, 0.24);
  color: #c0c8d6;
}

[data-reduced-transparency="true"][data-appearance="light"] .sd-trace-log {
  border-left-color: rgba(34, 47, 78, 0.24);
  color: #4c5667;
}

/* 无障碍减弱动效：静态零位移、零脉冲、零光标闪烁 */
[data-reduced-motion="true"] .sd-trace-toggle,
[data-reduced-motion="true"] .sd-trace-cursor {
  animation: none;
  transform: none;
  transition: opacity 120ms linear, background-color 120ms linear, border-color 120ms linear;
}

[data-reduced-motion="true"] .sd-trace-cursor {
  opacity: 0.72;
}
```

**兼容回退工具胶囊行（`.sd-tool-chip-row` + `.sd-tool-chip`，及 4 态共享语义色板）精确规格**：
- 容器布局：`display: flex; flex-wrap: wrap; align-items: center; gap: 5px;`；
- 单枚胶囊尺寸：高 **`20px`**，`padding: 0 8px`，圆角 **`9999px`**，内部 `gap: 5px`，**`11px / 14px`**（动作标签使用 `--sd-font-sans font-medium`，目标 ID / 组件数 / 格数 / 评分等技术数据使用 `--sd-font-mono tabular-nums`），严禁 `backdrop-filter` 与 `box-shadow`；
- **壁纸工具专属图标保留（`ToolStepGlyph` / `ImageFileIcon`）**：完整保留 `main` 的壁纸生成替换工具（`generate_and_apply_wallpaper`）图标规范——在该工具胶囊的状态指示符与动作标签之间渲染 `10×10px` 线性相框图标（`ToolStepGlyph` 渲染 `ImageFileIcon`，零独立底框与模糊），其余工具维持原有状态圆点或琥珀锁标视觉；
- **轻量化收束与警示外显规则（避免多步调用胶囊刷屏）**：
  - **`running` 执行态**：实时展开呈现所有进行中的工具胶囊（`data-tool-status="running"`），让用户即时感知当前执行动作（含壁纸生成替换时的 `ToolStepGlyph` / `ImageFileIcon`）；
  - **完成后 `completed` 步骤默认收束**：当执行结束且存在 **`>= 2` 条 `completed` 步骤**时，默认收束为一枚 **`20px` 高的可交互轻胶囊**（如 **`✓ 已完成 N 步 ▾`**，`button` 语义 + `aria-expanded`，零 `backdrop-filter`，单击即可展开/收起完整步骤明细并完整呈现含壁纸工具图标在内的每步胶囊，展开时箭头切为 `▴`）；仅存在 `1` 条 `completed` 步骤时直接展示单枚胶囊，不增加无谓折叠；
  - **警示步骤始终外显**：所有 **`skipped_locked`**（琥珀锁标）与 **`failed`**（珊瑚红）警示胶囊不受收束影响，始终直接外显于轨迹行中，严格维持 **`height: 20px`** 并完整保留 **`data-tool-status`** 契约属性；
- **数据映射与 4 种语义状态精确色板**（执行中实时监听 `assistant.progress` 的 `tool_running` / `tool_done` / `tool_skipped` / `tool_error` 渲染进度，终态收敛为 `assistant.sendMessage` 返回的 `toolCalls[].status`：`completed` / `skipped_locked` / `failed`；全员最坏反色壁纸对比度 ≥ 4.79:1，常规同色壁纸 ≥ 7:1）：

| 工具步骤状态 | 状态指示符 | Light（底色 / `0.5px` 描边 / 文本） | Dark（底色 / `0.5px` 描边 / 文本） | `reducedTransparency: true` 实面（Light 底 / 字 · Dark 底 / 字） |
| :--- | :--- | :--- | :--- | :--- |
| **`running`** | `6×6px` 强调色圆点（`--sd-accent`，`1400ms` 脉冲） | `rgba(0,98,204,0.11)` / `rgba(0,98,204,0.26)` / `#003B82` | `rgba(64,156,255,0.18)` / `rgba(64,156,255,0.38)` / `#D4EAFF` | Light `#DCEBFA` / `#003B82`（8.88:1）<br>Dark `#1E324D` / `#D4EAFF`（10.51:1） |
| **`completed`** | `6×6px` 翡翠绿圆点（`--sd-success`，静态） | `rgba(48,209,88,0.12)` / `rgba(21,122,52,0.26)` / `#0A4A1D` | `rgba(48,209,88,0.16)` / `rgba(48,209,88,0.36)` / `#B8FAC8` | Light `#DDF4E4` / `#0A4A1D`（9.02:1）<br>Dark `#1B3524` / `#B8FAC8`（11.10:1） |
| **`skipped_locked`** | `10×10px` 琥珀黄锁标（`LockIcon`，`--sd-warning`） | `rgba(255,159,10,0.14)` / `rgba(178,96,0,0.28)` / `#6B3400` | `rgba(255,159,10,0.18)` / `rgba(255,159,10,0.38)` / `#FFEBAD` | Light `#FCEFD6` / `#6B3400`（8.72:1）<br>Dark `#3A2E1B` / `#FFEBAD`（11.18:1） |
| **`failed`** | `6×6px` 珊瑚红圆点（`--sd-danger`，静态） | `rgba(255,69,58,0.12)` / `rgba(201,0,22,0.26)` / `#87000F` | `rgba(255,105,97,0.18)` / `rgba(255,105,97,0.38)` / `#FFDCD9` | Light `#FCE3E1` / `#87000F`（8.45:1）<br>Dark `#402123` / `#FFDCD9`（11.30:1） |

**一键创意提案胶囊（One-Tap Proposal Chips：`.sd-assistant-proposals` + `.sd-assistant-proposal-chip`）精确规格**：
当助手在自然语言回复中进一步提出可一键落地的下一步创意或工作台扩展方案时，紧接回复正文下方渲染轻量化提案胶囊行，让用户无需重复打字即可单击触发创造与布局迭代：

| 规格项 | 精确视觉参数与红线约束 |
| :--- | :--- |
| **容器类名与排版**<br>(`.sd-assistant-proposals`) | `display: flex; flex-wrap: wrap; align-items: center; gap: 6px; margin-top: 8px;`（位于 `.sd-assistant-msg-body` 下方、锁定确认卡与 `.sd-assistant-msg-footer` 上方；数量硬封顶 **最多呈现 `3` 枚**，超额由前端截取前 3 枚以保护 ≥ 56vh 桌面可视区） |
| **单枚胶囊几何与字阶**<br>(`.sd-assistant-proposal-chip`) | `button` 语义；全圆角 **`9999px`**（`var(--sd-radius-pill)`），固定高 **`24px`**，水平内边距 **`0 10px`**，内部图标与文案间距 **`5px`**；字号 **`11.5px / 15px font-medium`**（`--sd-font-sans`），单行省略（`max-width: 240px; overflow: hidden; text-overflow: ellipsis; white-space: nowrap;`） |
| **前缀微型图标** | `11×11px` 线性 `Sparkles`（创意定制/美化类提案）或 `+`（新增组件/补齐工作台类提案）图标，`flex-shrink: 0; color: var(--sd-accent);`（`reducedTransparency: true` 下与前景文字同色保证高对比） |
| **Dark 态配色与交互** | · **常态**：底 `color-mix(in srgb, var(--sd-accent) 16%, transparent)` + 描边 `0.5px solid color-mix(in srgb, var(--sd-accent) 36%, transparent)` + 字 `var(--sd-text-primary)`（极限反色壁纸 **5.60:1**，常规 **10.07:1**）；<br>· **Hover**：底提亮至 `color-mix(in srgb, var(--sd-accent) 24%, transparent)` + 描边 `color-mix(in srgb, var(--sd-accent) 52%, transparent)`；<br>· **Active**：`transform: scale(0.97)`（`80ms ease-out`）；**Focus-Visible**：`outline: 2px solid var(--sd-accent); outline-offset: 2px;`；**Disabled**（助手繁忙中防重复触发）：`opacity: 0.48; cursor: not-allowed;` |
| **Light 态配色与交互** | · **常态**：底 `color-mix(in srgb, var(--sd-accent) 11%, transparent)` + 描边 `0.5px solid color-mix(in srgb, var(--sd-accent) 30%, transparent)` + 字 `var(--sd-text-primary)`（极限反色壁纸 **7.07:1**，常规 **10.93:1**）；<br>· **Hover**：底提亮至 `color-mix(in srgb, var(--sd-accent) 18%, transparent)` + 描边 `color-mix(in srgb, var(--sd-accent) 44%, transparent)`；<br>· **Active / Focus-Visible / Disabled**：同 Dark 态交互与焦点规范 |
| **`reducedTransparency: true` 实面降级** | · **Dark**：实底 **`#1E324D`** + `1px solid rgba(64,156,255,0.44)` + 文字与图标 **`#D4EAFF`**（**10.51:1 ≥ 6:1**；Hover 底 `#253E5E` 字 `#E6F3FF`，**9.66:1**）；<br>· **Light**：实底 **`#DCEBFA`** + `1px solid rgba(0,98,204,0.34)` + 文字与图标 **`#003B82`**（**8.88:1 ≥ 6:1**；Hover 底 `#CBE1F7` 字 `#00326E`，**9.31:1**） |
| **`reducedMotion: true` 零位移退化** | 禁用入场位移与按压缩放（`animation: none; transform: none;`），仅保留 `120ms linear` 静态底色/描边/透明度过渡 |
| **单层模糊与零投影硬红线（严守红线 #19）** | **`.sd-assistant-thread` 内部的 `.sd-assistant-proposal-chip` 在一切主题与渲染模式下均强制 `backdrop-filter: none; -webkit-backdrop-filter: none; box-shadow: none;`** |

```css
/* 对话助手气泡内一键创意提案胶囊（严格零模糊、零投影，最多 3 枚） */
.sd-assistant-proposals {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 6px;
  margin-top: 8px;
}

.sd-assistant-proposal-chip {
  display: inline-flex;
  align-items: center;
  gap: 5px;
  height: 24px;
  max-width: 240px;
  padding: 0 10px;
  border-radius: var(--sd-radius-pill);
  background: color-mix(in srgb, var(--sd-accent) 16%, transparent);
  border: 0.5px solid color-mix(in srgb, var(--sd-accent) 36%, transparent);
  color: var(--sd-text-primary);
  font: 500 11.5px / 15px var(--sd-font-sans);
  cursor: pointer;
  backdrop-filter: none;
  -webkit-backdrop-filter: none;
  box-shadow: none;
  transition: background-color 120ms ease-out, border-color 120ms ease-out, transform 80ms ease-out;
}

.sd-assistant-proposal-chip:hover:not(:disabled) {
  background: color-mix(in srgb, var(--sd-accent) 24%, transparent);
  border-color: color-mix(in srgb, var(--sd-accent) 52%, transparent);
}

.sd-assistant-proposal-chip:active:not(:disabled) {
  transform: scale(0.97);
}

.sd-assistant-proposal-chip:focus-visible {
  outline: 2px solid var(--sd-accent);
  outline-offset: 2px;
}

.sd-assistant-proposal-chip:disabled {
  opacity: 0.48;
  cursor: not-allowed;
}

[data-appearance="light"] .sd-assistant-proposal-chip {
  background: color-mix(in srgb, var(--sd-accent) 11%, transparent);
  border-color: color-mix(in srgb, var(--sd-accent) 30%, transparent);
}

[data-appearance="light"] .sd-assistant-proposal-chip:hover:not(:disabled) {
  background: color-mix(in srgb, var(--sd-accent) 18%, transparent);
  border-color: color-mix(in srgb, var(--sd-accent) 44%, transparent);
}

[data-reduced-transparency="true"] .sd-assistant-proposal-chip {
  background: #1e324d;
  border: 1px solid rgba(64, 156, 255, 0.44);
  color: #d4eaff;
}

[data-reduced-transparency="true"] .sd-assistant-proposal-chip:hover:not(:disabled) {
  background: #253e5e;
  color: #e6f3ff;
}

[data-reduced-transparency="true"][data-appearance="light"] .sd-assistant-proposal-chip {
  background: #dcebfa;
  border: 1px solid rgba(0, 98, 204, 0.34);
  color: #003b82;
}

[data-reduced-transparency="true"][data-appearance="light"] .sd-assistant-proposal-chip:hover:not(:disabled) {
  background: #cbe1f7;
  color: #00326e;
}

[data-reduced-motion="true"] .sd-assistant-proposal-chip {
  animation: none;
  transform: none;
  transition: opacity 120ms linear, background-color 120ms linear, border-color 120ms linear;
}
```

#### 5.5.5 锁定组件二次确认卡（`.sd-locked-confirm-card`）精确规范

当助手回复附带 `pendingConfirmation`（严格二次确认：操作触及已锁定组件且首轮已自动保护跳过时），在对应助手气泡内正文下方嵌入暖琥珀微染内衬确认区：

| 规格项 | 精确视觉参数与对比度核验 |
| :--- | :--- |
| **容器材质与几何** | 内嵌于助手气泡底部，圆角 **`10px`**（严格同心：`12px` 气泡内缩），内边距 **`9px 10px`**，`backdrop-filter: none; box-shadow: none;`：<br>· **Light**：底色 **`rgba(255, 159, 10, 0.10)`**，描边 **`0.5px solid rgba(255, 159, 10, 0.34)`**<br>· **Dark**：底色 **`rgba(255, 159, 10, 0.14)`**，描边 **`0.5px solid rgba(255, 159, 10, 0.34)`** |
| **头部提示与涉锁组件列表** | · 标题行：`12×12px` 锁图标（`LockIcon`，Light `#9A5200` / Dark `#FFB340`）+ `12px / 16px font-semibold` 提示标题（消费 `pendingConfirmation.promptText`，Light `#6E3500` ≥ 5.09:1 / Dark `#FFE6A3` ≥ 4.87:1）；<br>· 涉锁组件列表：消费 `pendingConfirmation.widgetTitles[]` 渲染紧凑芯片组（`display: flex; flex-wrap: wrap; gap: 4px; margin-top: 6px;`），每枚组件名微标高 `20px`、`padding: 0 7px`、圆角 `9999px`、`11.5px / 15px font-medium --sd-text-primary`（Light 底 `rgba(15,23,42,0.06)` / Dark 底 `rgba(255,255,255,0.08)`），清晰列出全部受保护锁定组件名称 |
| **主操作胶囊：「确认一并处理」** | 高 **`26px`**，`padding: 0 11px`，圆角 **`9999px`**，`11.5px / 15px font-semibold`，零 `backdrop-filter`：<br>· **实心暖金（推荐，与琥珀确认区视觉呼应）**：Light 底 `#9A4D00` 字 `#FFFFFF`（对比度 **6.11:1**）；Dark 底 `#FFB340` 字 `#0F172A`（对比度 **10.01:1**）；<br>· **实心强调色（备选，复用 `.sd-pill-accent-solid`）**：底 `var(--sd-accent)` 字 `var(--sd-rt-accent-ink)`（Light **5.80:1** / Dark **6.31:1**）；<br>· 全态严格高于 WCAG AA 4.5:1 与降级 6:1 标准；点击携带 `confirmLockedIds: pendingConfirmation.widgetIds` 发起 `assistant.sendMessage`；Hover 轻提亮，Active `scale(0.97)`，提交中置 `disabled` 防重复触发 |
| **次操作胶囊：「保持锁定」** | 高 **`26px`**，`padding: 0 11px`，圆角 **`9999px`**，`11.5px / 15px font-medium --sd-text-primary`，零 `backdrop-filter`：<br>· Light 底 `rgba(15,23,42,0.06)` 描边 `0.5px solid rgba(15,23,42,0.16)`（对比度 **≥ 7.37:1**）；Hover `0.11`；<br>· Dark 底 `rgba(255,255,255,0.09)` 描边 `0.5px solid rgba(255,255,255,0.18)`（对比度 **≥ 4.57:1**）；Hover `0.15`；Active `scale(0.97)` |

#### 5.5.6 多意图 `SmartPromptBar` 解耦槽位、桌面常态跨模式闭环与 9 级 `Esc` 分层退出规范

| 升级维度 | 精确视觉与交互规范 |
| :--- | :--- |
| **Spotlight 风格无框融合输入态** | 消除「悬浮胶囊套硬框输入框」的双框割裂感，并保证焦点态清晰可辨：<br>· **`.sd-prompt-input` 失焦常态**：保持透明背景（`background: transparent`）、透明 `1px` 边框（`border: 1px solid transparent`）与无阴影（`box-shadow: none`），自然直融外层 Floating Pill；<br>· **`.sd-prompt-input` 聚焦态**：呈现极轻强调色柔井背景（如 `color-mix(in srgb, var(--sd-accent) 7%, transparent)`）、细腻强调色微边框（`1px solid color-mix(in srgb, var(--sd-accent) 34%, transparent)`）与柔和 `inset` 内焦点微光（`inset 0 0 0 1px color-mix(in srgb, var(--sd-accent) 14%, transparent), inset 0 1px 2px color-mix(in srgb, var(--sd-accent) 10%, transparent)`）；<br>· **外层 `.sd-prompt-bar:focus-within`**：升级为精致 **`1.5px` 细光环 + 柔和强调光晕**（如 `0 0 0 1.5px color-mix(in srgb, var(--sd-accent) 52%, transparent), 0 0 18px -2px color-mix(in srgb, var(--sd-accent) 26%, transparent)` 叠于外层既有内发光与投影之上）；<br>· **单层模糊、自动聚焦守卫与预填清零**：`.sd-prompt-input` 严格保持**零 `backdrop-filter`**，且聚焦态与失焦态的 `borderColor` 与 `boxShadow` 计算样式值必须**清晰可辨**（`reducedTransparency: true` 同步维持高对比聚焦边界）；当 `StyleStudioPopover` / `PluginInspectorPopover` / `PluginSecurityReviewPopover` / `HistoryDrawer` / `QuickNote` 打开或聚焦时，禁止 `SmartPromptBar` 抢夺光标；由「AI 一键诊断修复」或错误降级卡注入的 `prefillDraft` 消费一次即清空（`onConsumePrefillDraft`），杜绝重挂载重复填充旧诊断文案 |
| **创造导向默认占位提示** | 默认态（无焦点锚定）：**`告诉我你的需求：定制实用小组件、搭一套工作台，或调整桌面布局…`**（明确以创造定制与工作台搭建为核心第一意图）；<br>右键组件锚定微调态：若组件含历史需求则回显原需求提示，否则显示 `输入微调要求，回车应用（如调整样式、内容或交互）…` |
| **4 枚上下文感知动态创意建议芯片（`.sd-prompt-suggestion-chip`）** | 仅在 HUD 默认态且对话流未展开、无会话消息、非执行中、无错误条时展示于输入条正上方 `8px` 处；**由桌面实时信号、本机工具链能力与现有桌面组件空缺动态推导生成恰好 `4` 枚**（信号稀疏或冷启动无信号时自动平滑回退至 4 枚创造导向默认提案，绝不展示空行或超出 4 枚）：<br>· **动态推导维度**：① **实时信号驱动**（感知活跃项目/Git 脏改、本地监听端口、近期下载/截图或前台应用上下文，提出场景化定制工具）；② **工具链能力感知**（如检测到 Rust `rustc` 工具链或生图能力时，推荐定制高性能 Rust 采集微组件或主题壁纸搭配）；③ **组件空缺补齐**（对照当前桌面已挂载与已收纳组件，优先建议尚未拥有的高价值工作台模块或互动实用微组件）；④ **整桌美学/工作台编排**（一键美化布局或按当前场景搭建整套工作台）；<br>· **光学与尺寸规范（与现有顶层胶囊磨砂遮蔽 100% 一致）**：复用顶层 `.sd-glass-pill` + `.sd-prompt-suggestion-chip`，4 枚紧凑单行横向排列（`gap: 6px`，窄屏或较长动态标签下允许 `flex-wrap: wrap` 居中优雅换行），单枚高 **`24px`**、`padding: 3px 10px`、圆角 **`9999px`**、字号 **`11.5px / 16px font-medium`**，动态标签精炼在 `4–10` 字并施以 `max-width: 180px` 单行省略防撑破换行；`native` 与 `mock` 双模式统一启用 §1.1 顶层胶囊磨砂遮蔽层（`backdrop-filter: blur(28px) saturate(185%)`，Light `rgba(255, 255, 255, 0.76)` / Dark `rgba(37, 40, 46, 0.76)`，`text-shadow: none`），`reducedTransparency: true` 降级实面 Light `#FFFFFF` / Dark `#25282E` 且 `backdrop-filter: none`，`reducedMotion: true` 禁用位移与按压缩放 |
| **右键组件锚定胶囊（保留）** | 延续 `.sd-prompt-tweak-chip`（高 `24px`，圆角 `9999px`，强调色低透底 + `0.5px` 强调描边），左侧呈现 **`🎯 <组件名>`**（最长 `140px` 单行省略）+ 右侧 `16×16px` 清除按钮 `×`；与对话面板顶栏焦点微标实时同步；当 `tweakTargetWidgetId` 对应组件消失时自动清除锚定（HUD 态保留对话流，Desktop 态关闭微调条） |
| **`PromptBarSecondarySlot` 解耦与收起态永不断链原则** | 彻底废除 `PromptBarSecondarySlot`「状态胶囊 / 错误条 / 重展胶囊严格 4 选 1 互斥」的反模式，遵循 **「对话重展入口与运行/错误状态解耦、任何时刻永不被吞」** 四条铁律：<br>1. **执行中 / 审校中可点击 `PromptStatusPill`**：由只读 `<output>` 升级为原生可点击 **`<button type="button">`**（启用 §1.1 顶层胶囊磨砂遮蔽层，高 `32px`，圆角 `9999px`，内置 4 阶段点阵/秒表，严禁内部嵌套 `backdrop-filter`）；当存在对话会话或后台助手任务时，胶囊右侧明确呈现 **`展开 ▴`** 视觉指示并具备 Hover 提亮与 `focus-visible` 焦点环（如 `[● 正在思考/执行中… · 展开 ▴]`），**单击胶囊任意位置立即重新展开 `.sd-assistant-thread`**；审校完成后 `2400ms` 评分展示期同步以组合并排或内嵌徽章展示（如 `美学验证通过 91/100 · 展开对话 ▴`），绝不遮盖或吞掉重展入口；<br>2. **可关闭 `PromptErrorBanner` 且永不吞掉 `ExpandAssistantPill`**：错误条右侧必须配备 **`×` 关闭按钮**（`20×20px` 圆形热区，清晰 `aria-label="关闭错误提示"`；单击调用 `clearPromptError` 并同步重置原生 `plannerStatus = .idle`，彻底防止后续 `state.snapshot` 推送导致旧错误复活）；存在对话历史时，收起态**同时并排或紧凑纵向展示**可关闭错误条（含 `重试` + `×`）与 **`ExpandAssistantPill`（`✨ 对话 (N) ▴`）**，永不因报错阻断重开对话；<br>3. **`ExpandAssistantPill`（`对话 (N) ▴`）与待确认锁定项琥珀提醒微标**：高 `24px`、`padding: 0 10px`、圆角 `9999px`、`11.5px / 15px font-medium`（计数 `(N)` 强制 `SF Mono tabular-nums`）；常规收起态呈 `✨ 对话 (N) ▴`；**当会话存在未处理的涉锁二次确认卡（`pendingConfirmation`）时，胶囊左侧自动点亮 `6×6px` 琥珀提醒圆点（`--sd-warning`，`reducedMotion: false` 可配克制低扰脉冲）并切换为高对比提醒态 `🔒 待确认 · 对话 (N) ▴`**（Light 底 `rgba(255,159,10,0.16)` 叠顶层遮蔽 / 描边 `0.5px solid rgba(178,96,0,0.34)` / 字 `#6E3500`；Dark 底 `rgba(255,159,10,0.20)` 叠顶层遮蔽 / 描边 `0.5px solid rgba(255,196,119,0.40)` / 字 `#FFE2A8`，全态对比度 **≥ 5.0:1**，降透明实面 Light `#FCEFD6`/`#6E3500`、Dark `#3A2E1B`/`#FFE2A8` **≥ 7.3:1**）；<br>4. **焦点连贯**：通过「收起」按钮或 `Esc`（Level 5）收起 `.sd-assistant-thread` 后，输入焦点自动回归/保持于 `SmartPromptBar` 输入框，可直接继续输入回车自动重展 |
| **桌面常态 `DesktopPlannerStatusOverlay` 可点击跨模式闭环** | 维护桌面常态极净基线（空闲时零状态条）；当 AI 任务在后台运行中、刚完成且含待确认锁定卡、刚完成美学审校或桌面态报错时，在 Desktop 常态画布顶部居中（`top: 16px`，`z-30`）按需呈现可点击的 **`DesktopPlannerStatusOverlay`**（顶层 `.sd-glass-pill` 磨砂遮蔽层，高 `32px`，圆角 `9999px`，必须挂载 **`data-hit-region="true"`**、`data-hit-id="sd-desktop-planner-status"`、`data-corner-radius="pill"`、`data-glass-style="regular"`，严禁内部嵌套 `backdrop-filter`）：<br>· **后台执行中**：`<button>` 胶囊 `[● AI 正在处理… · 点击查看]`（带进度点阵/微脉冲）；<br>· **后台完成且含待确认锁定卡**：暖琥珀高可读提醒胶囊 **`[🔒 AI 请求确认锁定组件 · 点击查看]`** + 右侧独立 **`×` 关闭按钮**（`20×20px`，配色同上方琥珀提醒态 ≥ 5.0:1，降透明 ≥ 7.3:1）；<br>· **后台完成普通评分**：`[✓ 美学验证通过 91/100 · 查看对话]`（`3500ms` 自动平滑淡出）；<br>· **桌面态报错**：可关闭错误胶囊（点击 `×` 同步清空本地与原生 `plannerStatus`）；<br>· **跨模式一键直达**：单击胶囊主体直接调用 **`canvas.enterHUD`** 切入 HUD 并自动展开 `.sd-assistant-thread` 定位至最新消息，彻底打通 Desktop 常态 ↔ 对话助手闭环 |
| **权威 9 级 `Esc` 分层退出规范（Native ↔ Web 解耦）** | **原生不越权红线**：移除原生桌面窗口对 HUD 态 `Esc` 的无条件强吞；当 `event.window !== DesktopCanvasWindow`（如 `NSOpenPanel`、Settings、Onboarding、Preset 弹窗打开时）桌面窗口完全不拦截 `Esc`；当 `DesktopCanvasWindow` 为 key window 且 WebView 就绪时，让 `Esc` 完整进入画布由 `useCanvasEscapeKey` 严格按以下 **9 级顺序（Level 0 → Level 8）** 消费，走到末级（Level 8）再由 Web 调用 `canvas.dismissHUD` 退回桌面（原生仅在 WebView 未就绪或崩溃时执行 `exitHUDMode()` 兜底）：<br>**· Level 0**：中文输入法候选框（IME 守卫：`event.isComposing \|\| event.keyCode === 229 \|\| event.defaultPrevented` 直接放行）/ 原生 `<select>` 下拉框 / 原生模态窗（`NSOpenPanel` 等）<br>**· Level 1**：右键上下文菜单（`WidgetContextMenu`）<br>**· Level 2**：样式工坊（`StyleStudioPopover`，先 flush 防抖修改 + 清理临时模糊预览态再关闭）<br>**· Level 3**：插件安全审查 / 参数浮层 / 背面翻转（`PluginSecurityReviewPopover` / `PluginInspectorPopover` / `PluginInspectorCardBack`，先 flush 防抖参数再关闭/翻回正面）<br>**· Level 4**：历史收纳抽屉（`HistoryDrawer`）<br>**· Level 5**：收起对话流面板（`AssistantThreadPanel` / `.sd-assistant-thread` — **仅收起面板、保留全部消息、露出可点击重开胶囊、光标留在/回到 PromptBar，绝不直接退出 HUD**）<br>**· Level 6**：退出桌面单卡微调条（`Desktop Tweak` 态下的 `SmartPromptBar`，清除目标锚定、关闭输入条、释放桌面焦点）<br>**· Level 7**：退出桌面编辑态（`EditMode`，关闭编辑子浮层、清空 `snapPreview`、释放桌面焦点）<br>**· Level 8**：退出 HUD（调用 `canvas.dismissHUD` 返回纯净桌面并归还焦点给上一前台应用） |

**对话助手 8 态全生命周期显示速查矩阵（S1–S8，前端实现与 QA E2E 1:1 验收对照）**：

| 状态 | 底部 PromptBar | PromptBar 正上方（`PromptBarSecondarySlot`） | Desktop 常态顶部（`DesktopPlannerStatusOverlay`） | 核心交互闭环 |
| :--- | :--- | :--- | :--- | :--- |
| **S1. 空会话初始态（HUD）** | 完整输入条（自动聚焦）+ 发送 + 抽屉 + 返回桌面 | 4 枚动态创意建议芯片 | 无 | 点芯片填入；回车→**S2**；`Esc`（Level 8）→桌面 |
| **S2. 执行中 · 展开态** | 繁忙流光态 + 底部进度细条 | `.sd-assistant-thread` 展开（Live 轨迹跟底） | 无 | 点「收起」/`Esc`（Level 5）→**S3**（不关 HUD）；退 HUD→**S8** |
| **S3. 执行中 · 收起态** | 繁忙态 | **可点击 `PromptStatusPill`**（`[● 正在思考/执行中… · 展开 ▴]`） | 无 | **单击胶囊→立即重展回 S2**；任务完成→**S5** |
| **S4. 已完成 · 展开态** | 恢复可输入并自动聚焦 | `.sd-assistant-thread` 展开（持久轨迹 + 提案 + 确认卡 + 撤销） | 无 | 点「收起」/`Esc`（Level 5）→**S5**；点「新对话」→**S1** |
| **S5. 已完成 · 收起态** | 恢复可输入并自动聚焦 | 常驻 **`✨ 对话 (N) ▴`**（含待确认锁定卡时切 **`🔒 待确认 · 对话 (N) ▴`** 琥珀微标；2.4s 评分期并排/内嵌展示不吞按钮） | 无 | **单击胶囊→立即重展回 S4**；直接输入回车→自动展开回 **S2** |
| **S6. 错误态（展开/收起）** | 恢复可输入 | 展开态：面板下方可关闭错误条（`重试` + `×`）；收起态：**可关闭错误条 + `✨ 对话 (N) ▴` 组合共显** | 桌面态报错：顶部可关闭错误胶囊（点 `×` 同步清原生 `plannerStatus`） | 点 `×` 彻底消除不复活；**点 `对话 (N) ▴` 随时重展** |
| **S7. 桌面单卡微调态（Tweak）** | 底部带 `🎯 <组件名> ×` 输入条 + 取消 | 完整复用 **S1–S6** 解耦槽位规则；`prefillDraft` 消费即清 | 无（避免与底部重复） | 点 `×`/取消/`Esc`（Level 6）回桌面；若后台仍在跑→交棒 **S8** |
| **S8. 桌面后台执行/待查看态** | 无（保持桌面纯净） | 无 | **可点击顶部状态胶囊**：执行中 / 含待确认锁定卡（配 `×`） / 3.5s 评分提示 | **单击顶部胶囊→调 `canvas.enterHUD` 并自动展开对话流（进 S2/S4）** |

#### 5.5.7 对话助手无障碍降级规范（`reducedTransparency` & `reducedMotion`）

- **`reducedTransparency: true`（100% 不透明实面，全元素对比度 ≥ 6:1，零 `backdrop-filter`）**：

| 组件表面 | Light 不透明实面（底色 / 描边 / 文本 · 对比度） | Dark 不透明实面（底色 / 描边 / 文本 · 对比度） |
| :--- | :--- | :--- |
| **对话浮层面板（`.sd-assistant-thread`）** | `#FCFCFD`（`rgb(252,252,253)`）/ `rgba(34,47,78,0.16)` / `#171A21`（**16.98:1**），关闭原生透明 | `#23262D`（`rgb(35,38,45)`）/ `rgba(242,247,255,0.20)` / `#F1F4FA`（**13.75:1**），关闭原生透明 |
| **用户气泡** | `#E2EFFF`（`selection`）/ `rgba(0,91,198,0.30)` / `#171A21`（**15.10:1**） | `#1C426D`（`selection`）/ `rgba(128,190,255,0.40)` / `#F1F4FA`（**9.55:1**） |
| **助手气泡** | `#F3F5F8`（`soft`）/ `rgba(34,47,78,0.14)` / `#171A21`（**15.94:1**） | `#25282E`（`paper`）/ `rgba(242,247,255,0.16)` / `#F1F4FA`（**13.41:1**） |
| **思考与执行轨迹外框（`.sd-assistant-trace`）** | `#EDF0F4`（`field`）/ `rgba(34,47,78,0.16)` / 主文 `#171A21`（**15.23:1**）· 次文与 `.sd-trace-log` `#4C5667`（**6.48:1**） | `#1E2128` / `rgba(242,247,255,0.18)` / 主文 `#F1F4FA`（**14.62:1**）· 次文与 `.sd-trace-log` `#C0C8D6`（**9.57:1**） |
| **轨迹折叠切换条（`.sd-trace-toggle`）与步号徽标（`.sd-trace-step-badge`）** | 切换条 `#E6EBF2` / `rgba(34,47,78,0.18)` / `#171A21`（**14.53:1**；Hover `#DCE3EE`）；步号徽标 `#DCE3EE` / `#171A21`（**13.49:1**）；时间轴连接线 `rgba(34,47,78,0.24)` | 切换条 `#30333A`（`field`）/ `rgba(242,247,255,0.20)` / `#F1F4FA`（**11.48:1**；Hover `#383C45`）；步号徽标 `#30333A` / `#F1F4FA`（**11.48:1**）；时间轴连接线 `rgba(242,247,255,0.24)` |
| **思考过程浅底块（`.sd-trace-thinking`）** | `#FFFFFF`（`paper`）/ `rgba(34,47,78,0.16)` / `#4C5667`（**7.41:1**） | `#1B1D22`（`panel`）/ `rgba(242,247,255,0.18)` / `#C0C8D6`（**10.02:1**） |
| **锁定组件二次确认卡（`.sd-locked-confirm-card`）** | `#FCEFD6` / `rgba(147,80,0,0.42)` / 标题 `#7A3E00`（**7.33:1**）· 正文 `#171A21`（**15.12:1**） | `#3A2E1B` / `rgba(255,196,119,0.46)` / 标题 `#FFC477`（**9.08:1**）· 正文 `#F1F4FA`（**12.60:1**） |
| **确认主钮 / 次钮与撤销/顶栏轻胶囊** | 主钮 `#935000` + `#FFFFFF`（**6.20:1**）；次钮与轻胶囊 `#EDF0F4` + `#171A21`（**15.23:1**） | 主钮 `#FFC477` + `#171A21`（**10.85:1**）；次钮与轻胶囊 `#30333A` + `#F1F4FA`（**11.35:1**） |
| **一键创意提案胶囊（`.sd-assistant-proposal-chip`）** | `#E2EFFF` / `rgba(0,91,198,0.34)` / `#004EA9`（**7.36:1**；Hover `#C3DDFF` · `#004EA9` **6.00:1**） | `#1C426D` / `rgba(128,190,255,0.44)` / `#B4DAFF`（**6.82:1**；Hover `#2362A5` · `#E6F3FF` **6.20:1**） |
| **4 态工具明细行（`.sd-trace-tool`）与工具胶囊（`.sd-tool-chip`）** | 见 §5.5.4 表末列实面色组（**8.45–9.02:1**） | 见 §5.5.4 表末列实面色组（**10.51–11.30:1**） |
| **收起态重展胶囊、可关闭错误条与桌面状态胶囊** | 常规顶层胶囊 `#FFFFFF` / `rgba(34,47,78,0.20)` / `#171A21`（**17.28:1**）；待确认琥珀提醒胶囊 `#FCEFD6` / `rgba(147,80,0,0.42)` / `#6E3500`（**8.72:1**）；错误条 `#FCE3E1` / `rgba(189,40,41,0.38)` / `#87000F`（**8.45:1**） | 常规顶层胶囊 `#25282E` / `rgba(242,247,255,0.24)` / `#F1F4FA`（**13.41:1**）；待确认琥珀提醒胶囊 `#3A2E1B` / `rgba(255,196,119,0.46)` / `#FFE2A8`（**10.62:1**）；错误条 `#402123` / `rgba(255,147,139,0.44)` / `#FFDCD9`（**11.30:1**） |

- **`reducedMotion: true`**：取消对话面板展开/收起弹簧缩放与纵向位移（改 `120ms linear` 纯 `opacity` 淡入淡出，`transform: none`）；取消消息气泡、一键创意提案胶囊（`.sd-assistant-proposal-chip`）、轨迹折叠切换条（`.sd-trace-toggle`）与确认卡的入场位移及按压缩放；取消 Live 态状态圆点脉冲、`.sd-trace-cursor` 思考流式光标闪烁（切为 `opacity: 0.72` 静态常显）及 `running` 工具胶囊脉冲动画（改静态实心强调色圆点）；思考块 `.sd-trace-thinking` 与消息区 `.sd-assistant-messages` 自动滚底均切为瞬时定位（`behavior: "auto"`）。

#### 5.5.8 Web 蓝宝石渐变主按钮与 Rust 插件门禁卡视觉统一（`OhMyMac` `MacButtonStyle` 映射）

为让 Web 画布关键操作控件与原生设置/引导窗口的 `MacButtonStyle` 胶囊按钮呈现统一品牌语言，所有 Web 主操作胶囊统一遵循以下配方（同时 100% 严守单层模糊与内嵌元素零外投影红线）：

| 控件场景 | 视觉配方（Light / Dark） | 单层模糊与无障碍约束 |
| :--- | :--- | :--- |
| **Smart Prompt Bar 提交按钮**<br>(`.sd-prompt-submit-btn`) | 圆形/胶囊按钮（`32×32px` 或紧凑胶囊），采用 `OhMyMac` 蓝宝石垂直渐变：Light `linear-gradient(180deg, rgba(0, 100, 217, 0.92), #0064D9)` / Dark `linear-gradient(180deg, rgba(0, 102, 222, 0.92), #0066DE)` + 纯白 `#FFFFFF` 箭头图标 + `inset 0 0 0 0.75px rgba(255, 255, 255, 0.28)` 内高光边；Hover 提亮（`filter: brightness(1.06)`），Active `scale(0.96)`，Disabled `opacity: 0.45` | 位于 `.sd-prompt-bar` 内部，**严禁 `backdrop-filter`** 与外投影；`reducedTransparency: true` 切为纯实色 `#0052B4`（L）/ `#0066DE`（D）+ `#FFFFFF` 图标 |
| **Rust 插件门禁卡主按钮**<br>(`.sd-plugin-gate` / `.sd-plugin-btn--primary`) | 高度 `26px`、圆角 `9999px`、水平内边距 `11px`、`11.5px font-semibold #FFFFFF`；采用同款蓝宝石垂直渐变（Light `#0064D9` / Dark `#0066DE`）+ `0.75px solid rgba(255, 255, 255, 0.28)` 内边（以 `border` 实现零 `box-shadow`）；次级按钮 `.sd-plugin-btn--secondary` 采用 `OhMyMac` 冷调柔底与 `edge` 细描边；危险按钮 `.sd-plugin-btn--danger` 对齐 `dangerCoral`（`#BD2829` L / `#FF938B` D）及 `#BE2D32` 实底态；**操作区 `.sd-plugin-gate-actions` 强制 `display: flex; flex-wrap: wrap; gap: 6px;`**，保证 `2×2` S 卡片下所有操作钮（「审查并启用」「回滚上一版本」「移除」「AI 一键诊断修复」）优雅换行零裁切 | 位于 `.sd-glass-card` 内部，**严格强制 `backdrop-filter: none; box-shadow: none;`**；`reducedTransparency: true` 切换高对比实底（主钮 `#0052B4` L / `#0066DE` D + `#FFFFFF`） |
| **编辑态「完成」主胶囊**<br>(`.sd-edit-done-pill--primary`) | 见 §5.3：顶层 `34px` 高蓝宝石渐变主胶囊，保留 `background-color` `alpha = 0.76` + `blur(28px)`，通过 `background-image` 叠覆蓝宝石垂直渐变 + `0.75px white@0.28` 内边 + 柔和蓝宝石辉光投影 | 属顶层独立悬浮胶囊，遵循 §1.1 顶层胶囊遮蔽与降透明规则 |

---

### 5.6 流体弹簧微动效精确参数表

> **性能与双端同频硬约束**：
> 1. **纯 GPU 合成层红线**：所有动效仅允许作用于 `transform` 与 `opacity`，严禁对 `backdrop-filter`、`width`/`height`、`left`/`top` 或 `box-shadow` 做逐帧关键帧动画；移动态高光 `.sd-widget-relocating` 严禁叠加任何嵌套 `backdrop-filter`。
> 2. **Web ↔ 原生 `NSGlassEffectView` 同频纪律**：涉及卡片形变、重排、松手吸附、进退场及全浮层（`.regular`）对称进退场的核心动效，Web CSS `cubic-bezier(x1, y1, x2, y2)` 与原生 Core Animation `CAMediaTimingFunction(controlPoints: x1, y1, x2, y2)` 必须保持 **100% 一致的时长与控制点**；Web 在布局提交 `useLayoutEffect` 阶段零延迟 Flush 上报目标未缩放热区（`canvas.updateHitRegions`），杜绝真机玻璃背板先于 Web 闪现、错位或关闭瞬间突兀消失。

#### 5.6.1 布局形变、重排与编辑生命周期动效（7 类 Web + 原生 `NSGlassEffectView` 同频核心参数）

| # | 动效场景 | 时长 | 缓动曲线（CSS / Core Animation 同频） | 等效弹簧 (`stiffness / damping / mass`) | Web GPU 合成层关键帧与交互约束 | 原生 `NSGlassEffectView` 同步约束 |
| :---: | :--- | :--- | :--- | :--- | :--- | :--- |
| **1** | **小组件尺寸变化形变**<br>（Resize / Size Preset 切换：右键 S/M/L、AI 改尺寸、撤销恢复尺寸） | `360ms` | `cubic-bezier(0.22, 1.06, 0.36, 1)` | `320 / 26 / 1.0`（微过冲呼吸感） | 外层 FLIP 运动容器仅作用于 `transform`（`transform-origin: top left`，`translate3d(Δx, Δy, 0) scale(sx, sy) → translate3d(0, 0, 0) scale(1, 1)`）；内部内容区同步执行逐帧采样的反向缩放补偿（`scale(1/sx(t), 1/sy(t))`，同原点）并配柔和内容稳定过渡（`opacity: 0.78 → 1`, `220ms ease-out`），确保文字与图标零拉伸畸变 | `.clear` 底座以完全一致的 `360ms`、`cubic-bezier(0.22, 1.06, 0.36, 1)` 执行 Core Animation `CATransform3D` 帧过渡；Web 在 `useLayoutEffect` 提交瞬间零延迟 Flush 上报目标热区，确保真机玻璃与内容零错位 |
| **2** | **AI 调整布局与位置平滑重排**<br>（Layout Reflow & Reposition：AI 美化布局、对话重排、撤销、AutoPlanner 重排） | `380ms` | `cubic-bezier(0.22, 1, 0.36, 1)` | `280 / 30 / 1.0`（丝滑无回弹精准到位） | 仅 `transform: translate3d(Δx, Δy, 0) → translate3d(0, 0, 0)`，支持中途中断衔接（基于当前视觉矩形继续平滑接续）；移动期叠加轻量镜面高光微亮态（`.sd-widget-relocating` 1px 强调微光描边，零嵌套 `backdrop-filter`） | 以同等 `380ms`、`cubic-bezier(0.22, 1, 0.36, 1)` 同频平滑滑行，并经 `layer.presentation()?.frame` 支持中途中断无缝衔接 |
| **3** | **拖拽 / 缩放手柄松手吸附落位**<br>（Drag / Resize Settle） | `260ms` | `cubic-bezier(0.22, 1.06, 0.36, 1)` | `380 / 28 / 0.9` | 从松手瞬间真实像素矩形通过纯 `transform` FLIP（位移 + 缩放落位时的内容反缩放补偿）平滑滑入吸附的整数网格槽位 | 当 `isDragging` 从 `true → false` 且背板材质由 `.regular → .clear` 恢复时，以同等 `260ms`、`cubic-bezier(0.22, 1.06, 0.36, 1)` 同频落位 |
| **4** | **编辑态吸附预览虚框平滑跟随**<br>（Snap Ghost Glide） | 跨格滑行 `160ms`；<br>淡入 `140ms` | 滑行 `cubic-bezier(0.22, 1, 0.36, 1)`；<br>淡入 `ease-out` | 无过冲迅捷贴合 | 拖拽与缩放跨格时预览虚框仅通过 `transform` 平滑滑向目标网格槽位，初现配 `140ms ease-out` 淡入（`opacity: 0 → 1`），严禁逐帧动画 `left`/`top`/`width`/`height` | 纯 Web 轻量指示层，不挂载独立 `NSGlassEffectView` |
| **5** | **组件落位入场**<br>（Mount / Restore） | `260ms` | `cubic-bezier(0.2, 1.06, 0.32, 1)` | `340 / 28 / 1.0` | `opacity: 0 → 1, transform: translate3d(0, 6px, 0) scale(0.94) → translate3d(0, 0, 0) scale(1)` | 首次初始化完成后，原生对新增 / 恢复的 `.clear` 底座执行同频 `260ms`、`cubic-bezier(0.2, 1.06, 0.32, 1)` 淡入缩放 |
| **6** | **组件淡出归档**<br>（Archive / Delete Exit） | `200ms` | `cubic-bezier(0.4, 0, 1, 1)` | 无过冲收束 | `opacity: 1 → 0, transform: translate3d(0, 8px, 0) scale(0.94)`；Web 以无交互退出幽灵层呈现（`pointer-events: none`，**严禁挂载 `data-widget-id` 与 `data-hit-region`**，沙箱组件以玻璃轮廓替代防重绘闪动） | 同步对退场 `.clear` 底座执行 `200ms`、`cubic-bezier(0.4, 0, 1, 1)` 淡出缩放后移除销毁 |
| **7** | **编辑态控件与落锁微反馈**<br>（Edit Controls & Lock Pulse） | 控件入 `160ms` / 出 `120ms`；<br>落锁脉冲 `200ms`；<br>自动锁定提示入 `160ms` / 停留 `1800ms` / 出 `180ms` | 控件入 `cubic-bezier(0.22, 1.08, 0.36, 1)` / 出 `ease-out`；<br>落锁 `cubic-bezier(0.18, 1.18, 0.32, 1)`；<br>提示入 `cubic-bezier(0.22, 1, 0.36, 1)` / 出 `cubic-bezier(0.4, 0, 1, 1)` | 控件 `460 / 34 / 0.85`；<br>落锁 `420 / 24 / 0.8` | 编辑态左上角锁圆标与右下角缩放手柄入场 `opacity: 0 → 1, scale(0.85) → scale(1)`；锁定切换瞬间锁圆标呈现 `200ms` 弹性脉冲（`scale(0.84) → scale(1)` 过冲微弹）；「已固定位置」轻提示入场 `translate3d(0, 6px, 0) opacity: 0 → translate3d(0, 0, 0) opacity: 1`（停留严格对齐 `DRAG_AUTO_LOCK_TOAST_MS: 1800`，退场详见 §5.6.2 `.sd-floating-toast--exiting`） | 锁圆标与缩放手柄为卡片内 Web 编辑控件，不独立分配背板；底部自动锁定轻提示（`.sd-floating-toast`）为**纯 Web 非交互轻提示（`hitRegion={false}`，不挂载原生 `.regular` 玻璃底座）**，仅由 Web 顶层胶囊磨砂遮蔽层承载进退场 |

#### 5.6.2 全浮层对称进退场与原生 HUD 层级衔接（Web + 原生 `NSGlassEffectView` 同频）

> **浮层热区与对称退场硬契约**：
> 1. **浮层热区无变换外框约定（防双倍偏移与永久错位）**：所有挂载原生 `.regular` 底座的浮层在向原生上报 `HitRegion` 时，必须上报**无 CSS 入场 `transform` 偏移的最终目标矩形**（通过无变换外层定位壳承载测量，或对实测矩形执行坐标反变换抵消入场位移/缩放），彻底杜绝原生玻璃底座叠加 Core Animation 偏移后产生双倍偏移与永久错位。
> 2. **浮层退场无障碍与点击穿透即时收敛**：Web 浮层进入退场态瞬间，**必须立即移除 `role`、`aria-label` 与 `data-hit-region`**，同步设置 **`aria-hidden="true"`** 与 **`pointer-events: none`**，并通过 **0ms Flush** 同步上报热区移除，确保屏幕阅读器焦点收敛、桌面点击穿透零延迟恢复与原生 `.regular` 底座同频退场；待退场动画结束再卸载 DOM。原生侧在新增或移除 `.regular` 浮层底座时同步播放同频 Core Animation（`opacity` + 匹配缩放/位移），彻底消除真机原生玻璃先于 Web 闪现或关闭瞬间突兀消失。

| 浮层 / 层级场景 | 时长（进 / 退） | 缓动曲线（进 / 退） | Web 对称退场类名与 GPU 关键帧 | 原生 `NSGlassEffectView` / 窗口层同步约束 |
| :--- | :--- | :--- | :--- | :--- |
| **HUD 背板 & Smart Prompt Bar** | 进 `150ms` / 退 `130ms` | 进 `cubic-bezier(0.22, 1.08, 0.36, 1)`（等效 `480 / 34 / 0.8`）；<br>退 `cubic-bezier(0.4, 0, 0.2, 1)` | 进：Scrim `opacity: 0 → 1`，Prompt Bar `opacity: 0 → 1, translate3d(0, 10px, 0) scale(0.97) → translate3d(0, 0, 0) scale(1)`；<br>退（`.sd-hud-backdrop--exiting` / `.sd-hud-bar--exiting` 与 `.sd-hud-bar--hidden`）：背板 `opacity: 1 → 0`，输入条 `opacity: 1 → 0, translateY(6px) scale(0.98)` | 底部 Prompt Bar（`sd-prompt-bar`）对应 `.regular` 悬浮胶囊底座以同频 Core Animation **自底向上入场（AppKit `offsetY: -6pt`，`150ms`）** / **向底收回退场（AppKit `offsetY: -6pt`，`130ms`）**（`opacity` + 匹配缩放/位移）；HUD Scrim 不单独挂载 `NSGlassEffectView` |
| **原生 HUD 切换窗口浮现衔接**<br>（`DesktopWindowController.enterHUDMode`） | 进 `150ms`（仅入场衔接） | `cubic-bezier(0.22, 1.0, 0.36, 1)`（无过冲曲线） | 配合 Web HUD 背板与 Prompt Bar 入场同步呈现；进场位移与缩放由 Web 浮层及原生 `sd-prompt-bar` 底座承担 | 在严格保持 `windowMode` 与 `window.level` 同步切换契约的前提下，进入 HUD 态时仅对 `layeredContentView.layer` 执行**纯透明度轻量浮现**（`opacity: 0.92 → 1.0`，无缩放变换）；**禁止对根 `window.contentView.layer` / `layeredContentView.layer` 施加 `scale(0.988 → 1.0)` 等缩放**（避免收缩全屏 HUD 遮罩露出屏幕四周 8–17px 透明亮边）；`reducedMotion == true` 时完全跳过 |
| **右键上下文菜单**<br>（`.sd-context-menu`） | 进 `130ms` / 退 `90ms` | 进 `cubic-bezier(0.2, 1.04, 0.32, 1)`（等效 `520 / 36 / 0.8`）；<br>退 `ease-in` | 原点锚定光标侧：进 `opacity: 0 → 1, scale(0.96) → scale(1)`；<br>退（`.sd-context-menu--exiting`）：`opacity: 1 → 0, scale(0.97)` | 原生 `.regular` 底座（`sd-context-menu`）新增/移除时同步播放同频 Core Animation 进 **`130ms`** / 退 **`90ms`**（`opacity` + 匹配缩放） |
| **历史收纳抽屉**<br>（`.sd-history-drawer`） | 进 `180ms` / 退 `140ms` | 进 `cubic-bezier(0.22, 1.08, 0.36, 1)`；<br>退 `cubic-bezier(0.4, 0, 1, 1)` | 进：`opacity: 0 → 1, translate3d(14px, 0, 0) scale(0.985) → translate3d(0, 0, 0) scale(1)`；<br>退（`.sd-history-drawer--exiting`）：`opacity: 1 → 0, translate3d(14px, 0, 0) scale(0.985)`；**激活态与退场态必须保持同一个 DOM 容器标签**（仅切 `aria-hidden` 与退场类名，严禁 `<dialog> ↔ <div>` 切换触发整树卸载导致列表瞬间跳回顶部）；遮罩层（`z-40`）拦截 `onContextMenu` | 原生 `.regular` 底座（`sd-history-drawer`，Layer `42`）新增/移除时同步播放同频 Core Animation 进 **`180ms`** / 退 **`140ms`**（`opacity` + 匹配横向位移/缩放） |
| **侧边检查器 / 样式工坊 / 安全审查 Popover**<br>（`StyleStudioPopover` · `PluginInspectorPopover` · `PluginSecurityReviewPopover`） | 进 `160ms` / 退 `120ms` | 进 `cubic-bezier(0.22, 1.08, 0.36, 1)`；<br>退 `ease-in` | 统一通过 `useAnimatedSnapshot` 维护对称退场：`opacity: 0 → 1, scale(0.97) → scale(1)` / 退场 `opacity: 1 → 0, scale(0.97)`；退场态禁用内部按钮键盘聚焦、立即剥离 `data-hit-region` 并 **0ms Flush** 同步原生 | 原生 `.regular` 底座（`sd-style-studio` / `sd-plugin-inspector` / `sd-plugin-review`，Layer `48`）按 `resolveLifecycleSpec` 精确匹配进 **`160ms`** / 退 **`120ms`**（彻底消除关闭瞬间 `130ms` 空玻璃鬼影） |
| **悬浮对话助手面板**<br>（`.sd-assistant-thread`） | 进 `180ms` / 退 `130ms` | 进 `cubic-bezier(0.22, 1.08, 0.36, 1)`（等效 `440 / 32 / 0.85`）；<br>退 `cubic-bezier(0.4, 0, 0.2, 1)` | 原点 `transform-origin: bottom center`：进 `opacity: 0 → 1, translate3d(0, 8px, 0) scale(0.98) → translate3d(0, 0, 0) scale(1)`；<br>退（`.sd-assistant-thread--exiting`）：`opacity: 1 → 0, translateY(6px) scale(0.985)` | 原生 `.regular` 底座（`sd-assistant-thread`）新增/移除时同步播放同频 Core Animation 进 **`180ms`** / 退 **`130ms`**（`opacity` + 匹配纵向位移/缩放） |
| **编辑模式顶部编辑胶囊**<br>（`EditModeOverlay`：`.sd-edit-beautify-pill` / `.sd-edit-done-pill` / `.sd-edit-drawer-pill`） | Web 进 `160ms`（原生 `150ms`） / 退 `130ms` | 进 `cubic-bezier(0.22, 1.08, 0.36, 1)`（等效 `460 / 34 / 0.85`）；<br>退 `cubic-bezier(0.4, 0, 0.2, 1)` | 进：`opacity: 0 → 1, translate3d(0, -8px, 0) scale(0.95) → translate3d(0, 0, 0) scale(1)`；<br>退（`.sd-edit-pill--exiting`）：`opacity: 1 → 0, translateY(-6px) scale(0.96)`，退场瞬间立即剥离 `data-hit-region` 与无障碍属性（`role` / `aria-label`，置 `aria-hidden="true"`、`pointer-events: none`）并 **0ms Flush** 同步原生退场 | 顶部编辑胶囊（`sd-edit-beautify` / `sd-edit-done` / `sd-edit-drawer`）对应原生 `.regular` 底座以同频 Core Animation **自顶向下入场（AppKit `offsetY: +8pt`，`150ms`）** / **向顶收回退场（AppKit `offsetY: +6pt`，`130ms`）**，与底部 Prompt Bar 自底向上入场（AppKit `offsetY: -6pt`）镜像对齐；其他底部常规交互悬浮胶囊沿用 `150ms / 130ms`（AppKit `offsetY: -6pt`） |
| **底部自动锁定轻提示 / 交互撤销 Toast**<br>（`.sd-floating-toast`） | 入 `160ms` / 停留 `1800ms`（撤销态 `3000ms`） / 退 `180ms` | 入 `cubic-bezier(0.22, 1, 0.36, 1)`；<br>退 `cubic-bezier(0.4, 0, 1, 1)` | 入：`opacity: 0 → 1, translate3d(0, 6px, 0) → translate3d(0, 0, 0)`（停留严格对齐 `DRAG_AUTO_LOCK_TOAST_MS: 1800`）；<br>退（`.sd-floating-toast--exiting`）：`opacity: 1 → 0, translateY(4px) scale(0.97)`，同步设 `aria-hidden="true"` 与 `pointer-events: none` | 纯展示自动锁定提示保持 `hitRegion={false}`（纯 Web 不挂原生底座）；**含「撤销」交互按钮的 Toast 必须通过 `OverlayHitShell` 补齐 `data-hit-region="true"`、`cornerRadius="pill"` 与 `glassStyle="regular"`**，确保零热区偏移且在点击穿透桌面态可直接点击撤销 |

#### 5.6.3 悬浮、审校进度、对话气泡与微光交互动效表

| 动效场景 | 时长 | CSS 缓动曲线 | 等效弹簧参数 (`stiffness / damping / mass`) | 关键帧属性变化 |
| :--- | :--- | :--- | :--- | :--- |
| **桌面小组件悬浮放大（Card Hover Lift）** | 进 `200ms` / 出 `200ms` | 进 `cubic-bezier(0.22, 1.12, 0.36, 1)`；出 `cubic-bezier(0.22, 1, 0.36, 1)` | `380 / 28 / 0.9` | 桌面非拖拽非编辑态：Web 卡片与原生 `NSGlassEffectView`（由未缩放热区上报 `isHovered: true` 驱动）同步居中 `scale(1) ↔ scale(1.02)`，并提亮 1px 镜面边缘高光 |
| **彩色文件夹按钮 & 常态快捷按钮悬浮** | 文件夹 `150ms`；快捷钮 `140ms` | 文件夹 `cubic-bezier(0.22, 1.12, 0.36, 1)`；快捷钮 `ease-out` | 文件夹 `440 / 30 / 0.85` | 文件夹按钮 `scale(1) → scale(1.08)`；右侧编辑器 / iTerm2 按钮 `opacity: 0.82 → 1.0, scale(1) → scale(1.05)`（始终 `pointer-events: auto`） |
| **本地端口运行指示点微光呼吸（Port Pulse）** | `3200ms` 周期循环 | `ease-in-out infinite` | N/A | 外圈光晕 `scale(1) → scale(2.1), opacity: 0.35 → 0`（仅 GPU `transform`/`opacity`） |
| **编辑模式顶部编辑胶囊（「AI 美化布局」/「完成」/「抽屉」）** | 进 `160ms` / 出 `130ms` | 进 `cubic-bezier(0.22, 1.08, 0.36, 1)`；出 `cubic-bezier(0.4, 0, 0.2, 1)` | `460 / 34 / 0.85` | 进：`opacity: 0 → 1, translate3d(0, -8px, 0) scale(0.95) → translate3d(0, 0, 0) scale(1)`；出（`.sd-edit-pill--exiting`）：`opacity: 1 → 0, translateY(-6px) scale(0.96)`（原生 `.regular` 底座按 §5.6.2 自顶向下 `offsetY: +8pt` 进 `150ms` / 向顶收回 `offsetY: +6pt` 退 `130ms` 同频动画） |
| **四阶段可视化审校进度胶囊** | 进 `160ms` / 阶段推进 `260ms` / 终态停留 `2400ms` / 出 `200ms` | 进 `cubic-bezier(0.22, 1.08, 0.36, 1)`；推进/出 `ease-out` | `460 / 34 / 0.85` | 胶囊 `opacity: 0 → 1, translate3d(0, 6px, 0) → translate3d(0, 0, 0)`；底部 `2px` 进度条以 `transform: scaleX(0.25 | 0.55 | 0.82 | 1.0)`（`transform-origin: left`）零重排平滑推进，当前阶段点 `1800ms` 呼吸脉冲 |
| **对话消息气泡 / 锁定确认卡入场 & 工具胶囊运行脉冲** | 气泡入 `150ms`；脉冲 `1400ms` 循环 | 气泡 `cubic-bezier(0.22, 1, 0.36, 1)`；脉冲 `ease-in-out infinite` | 气泡 `460 / 36 / 0.85` | 新消息气泡与确认卡 `opacity: 0 → 1, translate3d(0, 6px, 0) → translate3d(0, 0, 0)`；`running` 工具胶囊强调色圆点 `opacity: 1 ↔ 0.42, scale(1) ↔ scale(0.84)` |
| **AI 生成思考态微光（Shimmer）** | `1800ms` 周期循环 | `linear infinite` | N/A | 沿 `115deg` 斜向平移伪元素流光带：`linear-gradient(115deg, transparent 30%, color-mix(in srgb, var(--sd-accent) 22%, rgba(255,255,255,0.28)) 50%, transparent 70%)`，`translateX(-100%) → translateX(100%)` |

### 5.7 `reducedMotion == true` 无障碍降级规则

当 `ThemeState.reducedMotion === true` 或 `@media (prefers-reduced-motion: reduce)` 成立时，Web 与原生双端强制同步执行以下四条降级红线：
1. **全面关闭 Web FLIP 形变、位移、反缩放、弹簧微弹与浮层延迟退场**：
   - 关闭全部 Web FLIP 位移/缩放形变（尺寸切换 Resize / Size Preset、AI 布局重排 Layout Reflow、拖拽/缩放松手吸附落位均直接瞬时落位），同步关闭尺寸形变期间的内容逐帧反向缩放补偿（`scale(1/sx(t), 1/sy(t))`）与内容透明度稳定补间；
   - 关闭组件退场幽灵滑动层（归档/删除直接瞬时移除，不播 `translate3d`/`scale` 退场滑动）、编辑态吸附预览虚框跨格滑行（直接瞬时切换至目标槽位）、编辑态左上角锁圆标与右下角缩放手柄弹入及锁定切换弹性脉冲；
   - **所有浮层退场跳过延迟挂载**：HUD 背板与 Smart Prompt Bar、编辑模式顶部编辑胶囊（`.sd-edit-beautify-pill` / `.sd-edit-done-pill` / `.sd-edit-drawer-pill`）、桌面顶部可点击状态胶囊（`DesktopPlannerStatusOverlay`）、空桌面恢复轻胶囊、右键上下文菜单（`.sd-context-menu`）、侧边 Popover（`StyleStudioPopover` / `PluginInspectorPopover` / `PluginSecurityReviewPopover`）、历史收纳抽屉（`.sd-history-drawer`）、悬浮对话助手面板（`.sd-assistant-thread`）与底部自动锁定轻提示（`.sd-floating-toast`）关闭时均**跳过 `--exiting` 延迟卸载周期、立即移除 DOM**，不保留任何退场位移或缩放残帧；
   - 关闭桌面小组件悬浮 `scale(1.02)`、左侧文件夹按钮 `scale(1.08)`、右侧快捷按钮 `scale(1.05)`、按压缩放（含 `.sd-assistant-proposal-chip` 与沙箱内 11 项交互原语按钮/列表行）、右键菜单、历史抽屉、编辑模式顶部编辑胶囊（「AI 美化布局」/「完成」/「抽屉」）、**悬浮对话助手面板（`.sd-assistant-thread`）展开与气泡/提案胶囊/确认卡入场**、HUD 及组件落位入场的一切 `scale`/`translate` 与弹性过冲（统一锁定 `transform: none`）。
2. **全面关闭原生 `NSGlassEffectView` 全部位移动画、浮层进退场与 HUD 窗口浮现过渡**：
   - 原生背板池同步禁用全部 `.clear` 底座的 `CATransform3D` 尺寸帧过渡、重排滑行、松手吸附落位、悬浮 `1.02×` 缩放、新增/退场动画，以及全部 `.regular` 浮层底座（右键菜单 `sd-context-menu`、历史抽屉 `sd-history-drawer`、悬浮对话面板 `sd-assistant-thread` 与交互悬浮胶囊含 `sd-prompt-bar` / 顶部编辑胶囊）的进退场缩放/位移/淡入淡出动画；
   - **原生 HUD 切换完全跳过浮现过渡**：`DesktopWindowController.enterHUDMode` 中 `layeredContentView.layer` 的 `150ms` 纯透明度轻量浮现过渡（`opacity: 0.92 → 1.0`，无缩放变换）完全跳过，直接以目标态呈现；
   - 任何热区尺寸/坐标更新、浮层新增与销毁均通过无动画事务（`CATransaction.setDisableActions(true)`）直接瞬时落位，确保真机玻璃与内容零延迟同步、零残影。
3. **仅保留静态微亮与统一柔和透明度过渡**：
   - 重排期 `.sd-widget-relocating` 与卡片悬浮仅保留静态 1px 强调/镜面微亮描边反馈（严守零嵌套 `backdrop-filter`）；
   - 浮层与控件入场显隐（含 `.sd-assistant-thread`、历史抽屉、右键菜单、HUD、顶部编辑胶囊、编辑控件、吸附预览虚框、自动锁定轻提示与新消息淡现；退场遵循第 1 条跳过延迟挂载）、悬浮按钮提亮（如右侧按钮 `opacity: 0.82 → 1.0`）与 `2×2` `inbox_dock` 操作浮囊显隐仅保留纯 `opacity` 过渡，固定 `120ms linear`（右键菜单 `100ms linear`）；对话消息自动滚底切为瞬时定位（`behavior: "auto"`）。
4. **关闭 AI 扫光、审校/工具脉冲与端口呼吸动画**：停止思考态微光平移循环、四阶段审校进度节点脉冲、**对话助手 `running` 工具胶囊强调色圆点脉冲**与 `dev_ports` 运行指示点呼吸扩散动画，改以静态高亮细描边（`border-color: color-mix(in srgb, var(--sd-accent) 55%, transparent)`）、静态实心状态圆点、静态分阶段进度条宽度与明确文字状态指示进度。

---

### 5.8 全局画布模式互斥、浮层仲裁、7 档语义 Z-Index 层栈与空桌面恢复规范

为消除跨模式僵尸浮层、层叠反转（拖拽卡片被顶栏压住、右键菜单被 Popover 遮挡、原生玻璃背板乱序盖顶）、侧边面板底栏裁切与空桌面点击穿透死局，全画布与原生窗口壳体必须统一遵守以下四项架构级视觉交互规范：

#### 5.8.1 全局四大画布主模式互斥与切换清场纪律

画布在任意时刻仅处于 **4 种互斥主模式之一**（另有系统级 `隐身态 / 镜像自动隐身态` 覆盖可见性）：① **桌面常态（Desktop）**、② **桌面编辑态（Edit Mode）**、③ **桌面单卡微调态（Desktop Tweak）**、④ **一键浮现态（HUD Quick Peek）**。

| 切换路径 | 强制清场与保留规则 | 原生窗口与焦点协同 |
| :--- | :--- | :--- |
| **`Desktop ↔ HUD`** | 自动关闭：`WidgetContextMenu`、`StyleStudioPopover`、`PluginInspectorPopover`、`PluginSecurityReviewPopover`、`PluginInspectorCardBack`（翻回正面）、`HistoryDrawer`、`EditMode`（进 HUD 时）；<br>**保留**：`assistantMessages` 对话历史与后台运行中任务；`TweakMode → HUD` 无缝保留当前对话流展开态与目标锚定 | 进入 HUD 强制前台激活（`NSApp.activate(ignoringOtherApps: true)`）且安装应用级 `mainMenu` 保障 `⌘C/V/X/A/Z`；退回 Desktop 后无活跃输入表面时自动归还焦点给上一前台应用（禁止非法 `resignKey()`） |
| **进入 / 退出 `EditMode`** | · **进入**：关闭 `WidgetContextMenu`、`HistoryDrawer`、`TweakMode`、`StyleStudioPopover`、全部插件浮层与翻转背面；先重置 `isDesktopPromptFocused = false` 消除焦点竞态；<br>· **退出**：关闭 `HistoryDrawer`、`StyleStudioPopover`、全部插件浮层与翻转背面，清空 `snapPreview` | 进入编辑态接管键盘焦点；退出编辑态释放桌面焦点、恢复点击穿透；桌面态悬停卡片（`isHovered: true`）按 `1.02×` 外扩 +2pt 滞回缓冲并保证离开事件传达到 WebView 后再恢复 `ignoresMouseEvents = true`，杜绝卡片卡在 `1.02×` 放大态 |
| **打开任何原生系统窗口前**<br>（设置 / 首次引导 / 导入导出方案 / 检查更新） | 若当前处于 HUD 态，原生侧**先自动退出 HUD 模式**（`exitHUDMode(restorePreviousApp: false)`），再置顶激活目标原生窗口 | 绝不把原生窗口挡在全屏 `.floating` HUD 后面；`NSOpenPanel` 关闭返回 `StyleStudioPopover` 时主动恢复画布焦点 |

#### 5.8.2 三组浮层互斥仲裁、点击外部 `closeWithFlush`、`ResizeObserver` 夹紧与自动回收

画布全部弹出浮层划分为 **L-Top / L-Main / L-Dock** 三组，严格执行单实例互斥与防僵尸回收：

| 层级组 | 包含浮层 | 互斥规则 | 点击外部行为（Click-Outside） | 目标消失 / 模式切换自动回收 |
| :--- | :--- | :--- | :--- | :--- |
| **L-Top（瞬态菜单层）** | `WidgetContextMenu` | 永远绝对最顶层（`z-55`）；选择菜单内「外观与风格… / 插件参数… / 微调 / 抽屉 / 编辑桌面」时立即替换冲突的 L-Main 浮层 | 点击/右键外部任意区域（由 `z-54` 全屏遮罩捕获）立即关闭 | 目标 `widgetId` 不在活跃列表 → 立即清空 `menuState` |
| **L-Main（主检查器 / 抽屉层，严格单实例互斥）** | `StyleStudioPopover`、`PluginInspectorPopover`、`PluginSecurityReviewPopover`、`PluginInspectorCardBack`、`HistoryDrawer` | **同一时刻最多打开 `1` 个**；打开任意一个自动关闭其余全部（关闭前先 flush 防抖修改并清理临时模糊预览态） | **全部支持点击外部空白关闭**：侧边三类 Popover 配备 `z-46` 透明捕获层，点击外部空白、点「完成」或按 `Esc`（Level 2/3）均统一走 **`closeWithFlush`**——先 flush 挂起防抖提交，待 RPC 结算后再清临时预览态（消除闪回旧样式，失败回退并轻提示） | 目标 `widgetId` 或 `pluginId` 从活跃列表消失，或发生模式切换 → 响应式钩子立即清空对应浮层状态，**彻底杜绝残留全屏非聚焦卡 `opacity: 0.84` 僵尸暗化与误吞 `Esc`** |
| **L-Dock（底部对话与状态层）** | `SmartPromptBar` + `AssistantThreadPanel` / `PromptBarSecondarySlot` / `FloatingToast` / `EmptyDesktopPill` | 在 HUD 中打开任意 L-Main 浮层时，自动先收起 `AssistantThreadPanel` 防遮挡，但按 §5.5.6 完整保留 `对话 (N) ▴` 重展入口 | 点 HUD 空白背板退出 HUD；点 Toast「撤销」执行回滚 | `tweakTargetWidgetId` 对应组件消失 → 自动清空锚定（HUD 保留对话流，Desktop 关闭微调条） |

> **`ResizeObserver` 动态视口夹紧红线（防底栏按钮裁切）**：`StyleStudioPopover`（切至更长的「背景图」页签时）、`PluginInspectorPopover`（展开最近 30 条日志区时）与 `PluginSecurityReviewPopover`（展开长源码/Diff 区时）均必须挂载 **`ResizeObserver`** 监听面板尺寸与目标卡片位置变化，实时重算并夹紧 `top` 坐标，始终保留距视口四边 **`>= 16px`** 安全边距，保证底排小组件触发侧边 Popover 时底部操作栏（「应用到全部 / 完成 / 批准并运行 / 拒绝并移除」）100% 完整可见可点。

#### 5.8.3 全站 7 档语义 Z-Index 层栈与原生 `NativeGlassBackdropView` 1:1 对齐表

Web DOM 与原生 `NativeGlassBackdropView` 必须严格共享以下 **7 档语义层栈**；原生玻璃背板池必须**按语义层优先级显式排序**（绝不再依赖 DOM 上报顺序），且**退场中的 `.regular` 玻璃留在其原语义层位销毁，绝不跃迁至最顶层盖住新打开菜单**：

| 档位 | 统一 Web `z-index` | Web 表面与组件 | 原生 `NativeGlassBackdropView` 语义排层（1:1 对齐） |
| :-: | :---: | :--- | :--- |
| **1** | **`10`** | `HudBackdropOverlay` / `EditModeBackdropScrim`（拦截空白点击与右键） | 不挂载原生玻璃（仅纯 HUD / 编辑背板） |
| **2** | **`20`** | 静止与重排中小组件、`SnapPreviewGhost`、`GhostForgeCard`、`ExitingWidgetLayer` | **Layer `10`**：退场 `.clear` 底座 → **Layer `20`**：活跃 `.clear` 桌面组件底座 |
| **3** | **`30`** | `EditModeOverlay` 顶部三胶囊、`DesktopPlannerStatusOverlay`、空桌面恢复轻胶囊、`BottomFloatingDock`（PromptBar / AssistantThread / StatusPill / Toast） | **Layer `30`**：顶部状态/编辑胶囊 & 底部 Dock `.regular` 底座 |
| **4** | **`35`** | **拖拽中的小组件**（提升至独立 portal/顶层或解除 `<main z-20>` 层叠上下文封锁） | **Layer `35`**：拖拽中提升态 `.regular` 组件底座（始终盖住静止组件与 `z-30` 顶部/底部栏） |
| **5** | **`40` / `42`** | `HistoryDrawer` 背板遮罩（**`40`**，拦截 `onContextMenu`）与抽屉本体（**`42`**） | **Layer `42`**：`sd-history-drawer` `.regular` 底座 |
| **6** | **`46` / `48`** | 侧边 Popover 点击外部捕获层（**`46`**）与 `StyleStudioPopover` / `PluginInspectorPopover` / `PluginSecurityReviewPopover` 本体（**`48`**） | **Layer `48`**：`sd-style-studio` / `sd-plugin-inspector` / `sd-plugin-review` `.regular` 底座 |
| **7** | **`54` / `55`** | `WidgetContextMenu` 全屏捕获遮罩（**`54`**）与右键上下文菜单本体（**`55`**）— **永远绝对最顶层** | **Layer `55`**：`sd-context-menu` `.regular` 底座（永远最高层） |

#### 5.8.4 0 活跃组件空桌面恢复轻胶囊规范（Empty Desktop Recovery Pill）

当用户收纳或移除桌面上最后一个活跃组件（`activeWidgets.length === 0`）时，为避免画布沦为 100% 空白且全屏点击穿透的无恢复入口死局，在 Desktop 常态呈现一枚极轻液态玻璃恢复胶囊：

- **定位与层级**：画布底部居中（`bottom: 28px`）或画布中下黄金视觉带，归属语义层 **`z-30`**；
- **材质与尺寸**：高度 **`34px`**，`padding: 0 14px`，圆角 **`9999px`**，复用 §1.1 顶层 `.sd-glass-pill` 磨砂遮蔽层（`backdrop-filter: blur(28px) saturate(185%)`，Light `rgba(255,255,255,0.76)` / Dark `rgba(37,40,46,0.76)`，`text-shadow: none`；`reducedTransparency: true` 切为不透明 Light `#FFFFFF` / Dark `#25282E`，对比度 ≥ 6:1；严格零内部嵌套 `backdrop-filter`）；
- **文案与交互**：
  - 当归档数 `N > 0`：左侧 `13×13px` 收纳箱图标 + `12.5px / 17px font-medium --sd-text-primary` 文案 **`桌面已清空 · 打开历史抽屉 (N)`**（`(N)` 强制 `SF Mono tabular-nums`），单击直接打开 `HistoryDrawer`（原地赋予键盘焦点，不强行切 HUD）供一键恢复组件；
  - 当归档数 `N === 0`：左侧 `13×13px` 星芒图标 + 文案 **`桌面已清空 · 新建小组件`**，单击调用 `canvas.enterHUD` 呼出 Smart Prompt Bar；
- **原生热区硬契约**：必须挂载 `data-hit-region="true"`、`data-hit-id="sd-empty-desktop-pill"`、`data-corner-radius="pill"`、`data-glass-style="regular"`，确保在点击穿透桌面常态下 100% 可点击且原生玻璃底座与 Web 严丝合缝。

---

## 6. `LiquidGlassTokenMap` 契约全表与 `SandboxWidgetHost` 设计系统

### 6.1 19 项 `--sd-*` 核心 Token 契约全表（100% 向后兼容）

以下 19 项 CSS 变量与 [theme-tokens.schema.json](../shared/widget-schema/theme-tokens.schema.json) 保持 100% 键名与类型兼容（升级悬浮对话助手面板、一键创意提案胶囊与沙箱 11 项交互原语均**零新增契约 Token 键名**，维持契约零膨胀），由前端主题引擎根据 `ThemeState` 实时计算并同步注入 Canvas `:root` 及所有沙箱微组件 `iframe`。在真机 `native` 模式（`reducedTransparency == false`）下，19 项变量照常注入以保证前景文字、强调色、同心圆角、字体栈与沙箱完全一致；同时通过第 1.6 节规则，仅桌面底层小组件（`.sd-glass-subtle`）将自身背景、模糊与阴影覆写为透明以交由底层 `NSGlassEffectView(.clear)` 独立折射，而叠加于小组件之上的浮层（右键菜单、历史抽屉、悬浮对话助手面板、拖拽提升卡与顶层悬浮胶囊）在底层 `NSGlassEffectView(.regular)` 之外保留 Web 磨砂遮蔽层以阻断底层小组件与沙箱 `<iframe>` 文本穿透。

| CSS Token | 暗色基准值 (`wallpaperTone: "dark"`, `L <= 0.22`) | 亮色基准值 (`wallpaperTone: "light"`, `L >= 0.75`) | 降低透明度降级态（暗 / 亮，对齐 `OhMyMacTheme`） |
| :--- | :--- | :--- | :--- |
| `--sd-glass-bg` | `rgba(22, 24, 30, 0.46)` | `rgba(252, 253, 255, 0.34)` | `#23262D` / `#FCFCFD` |
| `--sd-glass-bg-subtle` | `rgba(18, 20, 26, 0.28)` | `rgba(255, 255, 255, 0.16)` | `#1B1D22` / `#F3F5F8` |
| `--sd-glass-bg-elevated` | `rgba(26, 28, 36, 0.58)` | `rgba(254, 254, 255, 0.48)` | `#25282E` / `#FFFFFF` |
| `--sd-glass-blur` | `24px` | `24px` | `0px` / `0px` |
| `--sd-glass-saturate` | `185%` | `185%` | `100%` / `100%` |
| `--sd-glass-specular-border` | `rgba(255, 255, 255, 0.24)` | `rgba(255, 255, 255, 0.68)` | `rgba(242, 247, 255, 0.20)` / `rgba(34, 47, 78, 0.16)` |
| `--sd-glass-inner-glow` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.28), inset 0 -0.5px 0 0 rgba(255, 255, 255, 0.08)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.80), inset 0 -0.5px 0 0 rgba(34, 47, 78, 0.07)` | `inset 0 1px 0 0 rgba(255, 255, 255, 0.10)` / `inset 0 1px 0 0 rgba(255, 255, 255, 0.90)` |
| `--sd-glass-shadow` | `0 16px 40px -6px rgba(0, 0, 0, 0.34), 0 2px 8px 0 rgba(0, 0, 0, 0.20)` | `0 16px 36px -6px rgba(23, 30, 42, 0.13), 0 2px 8px 0 rgba(23, 30, 42, 0.07), 0 0 0 0.5px rgba(34, 47, 78, 0.10)` | `0 14px 32px -6px rgba(0, 0, 0, 0.50), 0 2px 6px 0 rgba(0, 0, 0, 0.30)` / `0 12px 28px -6px rgba(23, 30, 42, 0.15), 0 2px 6px 0 rgba(23, 30, 42, 0.09)` |
| `--sd-text-primary` | `rgba(241, 244, 250, 0.95)` | `rgba(23, 26, 33, 0.94)` | `#F1F4FA` / `#171A21` |
| `--sd-text-secondary` | `rgba(192, 200, 214, 0.86)` | `rgba(76, 86, 103, 0.88)` | `#C0C8D6` / `#4C5667` |
| `--sd-accent` | `#80BEFF`（或原生 `accentColor`） | `#005BC6`（或原生 `accentColor`） | 同左 |
| `--sd-success` | `#6DE6AC` | `#087344` | 同左 |
| `--sd-warning` | `#FFC477` | `#935000` | 同左 |
| `--sd-danger` | `#FF938B` | `#BD2829` | 同左 |
| `--sd-radius-outer` | `22px` | `22px` | `22px` / `22px` |
| `--sd-radius-inner` | `14px` | `14px` | `14px` / `14px` |
| `--sd-radius-pill` | `9999px` | `9999px` | `9999px` / `9999px` |
| `--sd-font-sans` | `-apple-system, BlinkMacSystemFont, "SF Pro Text", "SF Pro Display", "Helvetica Neue", sans-serif` | 同左 | 同左 |
| `--sd-font-mono` | `"SF Mono", ui-monospace, SFMono-Regular, Menlo, Monaco, monospace` | 同左 | 同左 |

---

### 6.2 `SandboxWidgetHost` Apple WidgetKit Bento 设计系统与清洗硬规范

为确保 AI 生成的自定义沙箱微组件天然拥有与内置组件一致的 Apple WidgetKit 级质感与原生级微交互体验、彻底告别「套娃网页框 + 双重留白 + 粗糙原生按钮/输入框」，`SandboxWidgetHost` 与 `sandboxDocument.ts` 必须严格执行以下四项硬规范：

#### 6.2.1 强制 HTML 壳清洗、禁止双重留白与单标题去重约定

1. **冗余文档壳强制剥离**：组装 `srcdoc` 前必须清洗 AI 输出片段——剥离任意冗余 `<!DOCTYPE ...>`、`<html>` / `</html>`、`<head>` / `</head>` 与 `<body>` / `</body>` 标签包裹（保留其中合法的内联 `<style>` 与业务主体节点并注入宿主唯一 `<head>` 与 `<body>`），杜绝嵌套 `<html>` 导致样式失效或布局撑破。
2. **禁止双重留白与外框套娃**：外层宿主卡片已经统一承载液态玻璃外壳与 `14px` 安全内边距，沙箱 `iframe` 内的 `html, body` 强制保持 `margin: 0; padding: 0; width: 100%; height: 100%; background: transparent;`，严禁在沙箱根容器额外施加全卡实色背景、`border-radius: 22px` 外框或 `>= 12px` 二次外圈 `padding` 造成内容缩水与双重边距。
3. **沙箱组件单标题去重约定**：当沙箱 HTML 内部已自带标题/头部元素（例如内部文案匹配组件 `title`，或包含 `<h1>`–`<h3>`、语义头部标题容器如 `<header>` / 标题类名节点）时，外层宿主层（`SandboxWidgetHost` / 外层卡片外壳）**自动隐藏外层重复的 `eyebrow` 顶标**，彻底避免「外层顶标 + 沙箱内标题」双标题堆叠浪费垂直空间；当沙箱 HTML 未自带标题时，仍保留标准极轻 `eyebrow` 顶标以维持桌面卡片辨识度。

#### 6.2.2 即插即用 Apple WidgetKit Bento 展示工具类全表（8 项展示类，全员强制 `backdrop-filter: none`）

宿主在保留原有 `.sd-glass-card` / `.sd-glass-pill` / `.sd-glass-inset` / `.sd-mono-tabular` / `.sd-text-primary` / `.sd-text-secondary` / `.sd-truncate` 基础上，向每个沙箱 `iframe` 注入以下 **8 个标准 Bento 展示 CSS 工具类**（完整覆盖 Dark / Light / `reducedTransparency` / `reducedMotion` 四态）：

| 工具类名 | 设计用途 | Dark 模式精确值 | Light 模式精确值 | `reducedTransparency: true` 降级 |
| :--- | :--- | :--- | :--- | :--- |
| **`.sd-bento-grid`** | 自适应 Bento 瓷砖网格容器 | `display: grid; gap: 8px; grid-template-columns: repeat(auto-fit, minmax(84px, 1fr));`（配合可选 `.sd-bento-grid--2` / `--3` 显式双/三列） | 同左 | 同左 |
| **`.sd-bento-tile`** | 标准 Bento 内衬瓷砖 | `border-radius: 12px; padding: 9px 10px; background: rgba(255,255,255,0.055); border: 0.5px solid rgba(255,255,255,0.10); box-shadow: inset 0 1px 0 rgba(255,255,255,0.12); backdrop-filter: none;` | `background: rgba(255,255,255,0.46); border: 0.5px solid rgba(15,23,42,0.08); box-shadow: inset 0 1px 0 rgba(255,255,255,0.72);` | Dark `#26262C` 描边 `rgba(255,255,255,0.14)` / Light `#EAECEF` 描边 `rgba(15,23,42,0.12)` |
| **`.sd-hero-value`** | 大号焦点主指标数字 | `font-family: var(--sd-font-sans); font-size: 26px; line-height: 30px; font-weight: 600; letter-spacing: -0.025em; font-variant-numeric: tabular-nums; color: var(--sd-text-primary);` | 同左 | 同左 |
| **`.sd-sub-label`** | 分类标签与次要说明 | `font-size: 11px; line-height: 14px; font-weight: 500; color: var(--sd-text-secondary);` | 同左 | 同左 |
| **`.sd-accent-pill`** | 语义强调状态微胶囊 | `display: inline-flex; align-items: center; gap: 4px; height: 20px; padding: 0 8px; border-radius: var(--sd-radius-pill); font-size: 11px; font-weight: 500; background: color-mix(in srgb, var(--sd-accent) 18%, transparent); border: 0.5px solid color-mix(in srgb, var(--sd-accent) 38%, transparent); color: var(--sd-text-primary); backdrop-filter: none;` | `background: color-mix(in srgb, var(--sd-accent) 12%, transparent); border-color: color-mix(in srgb, var(--sd-accent) 28%, transparent);` | Dark `color-mix(in srgb, var(--sd-accent) 26%, #23262D)` / Light `color-mix(in srgb, var(--sd-accent) 16%, #F3F5F8)` |
| **`.sd-status-dot`** | 实时语义状态指示圆点 | `display: inline-block; width: 7px; height: 7px; flex-shrink: 0; border-radius: 9999px; background: var(--sd-success); box-shadow: 0 0 6px color-mix(in srgb, var(--sd-success) 55%, transparent);`（支持 `--accent` / `--warning` / `--danger` 语义变体） | 同左（自动继承亮色语义变量） | 移除 `box-shadow` 保持纯实心高对比圆点 |
| **`.sd-progress-track`** | 进度条底槽 | `width: 100%; height: 6px; border-radius: var(--sd-radius-pill); overflow: hidden; background: rgba(255,255,255,0.10);` | `background: rgba(15,23,42,0.09);` | Dark `#32323A` / Light `#DCDCE2` |
| **`.sd-progress-fill`** | 流光渐变进度填充条 | `height: 100%; border-radius: var(--sd-radius-pill); background: linear-gradient(90deg, var(--sd-accent) 0%, color-mix(in srgb, var(--sd-accent) 68%, #ffffff) 100%);` | `background: linear-gradient(90deg, var(--sd-accent) 0%, color-mix(in srgb, var(--sd-accent) 78%, #60a5fa) 100%);` | 纯色 `var(--sd-accent)` 无渐变发光 |

#### 6.2.3 沙箱 Apple Liquid Glass 交互与排版原语规范（11 项标准类，四态全覆盖）

为支撑 L1–L4 全链路智能体生成真正可交互、高颜值的自定义微组件（番茄钟、待办清单、快速换算、任务筛选、API 调试器等），宿主在既有 8 个 Bento 展示类之上，向每个沙箱 `iframe` 统一注入以下 **11 个 Apple Liquid Glass 交互与排版原语类**，彻底替代粗糙的浏览器默认 `<button>` / `<input>` / `<hr>` 控件样式：

> **沙箱交互原语硬红线（不可违背）**：
> 1. **零二次模糊红线**：全部 11 项沙箱交互与排版原语一律强制声明 **`backdrop-filter: none; -webkit-backdrop-filter: none;`**，严禁在沙箱内部叠加任何模糊滤镜；
> 2. **严禁外加厚重纯色网页框**：所有控件直接轻盈浮落于外层宿主液态玻璃与 `.sd-bento-tile` 之上，严禁套用白底/黑底实心网页面板框或杂乱外投影；
> 3. **全态 WCAG 对比度达标**：Dark / Light 常规透玻璃全态对比度严格 **≥ 4.5:1**（按 §2.2 极限壁纸合成实测），`reducedTransparency: true` 降透实面全态严格 **≥ 6:1**；
> 4. **契约零膨胀（19 项 `--sd-*` 100% 兼容）**：`.sd-btn-primary` 所引用的 `--sd-rt-accent-ink` 属沙箱宿主依 `ThemeState.accentColor` WCAG 相对亮度局部计算的运行时变量（`L > 0.20` 取 `#0F172A`，`L <= 0.20` 取 `#FFFFFF`，Dark 默认 `#409CFF → #0F172A` 达 `6.31:1`，Light 默认 `#0062CC → #FFFFFF` 达 `5.80:1`），**不向 `theme-tokens.schema.json` 新增任何契约字段**。

| 原语类名 | 定位与精确几何 / 排版 | Dark 态精确参数（常态 / Hover / Active / Focus） | Light 态精确参数（常态 / Hover / Active / Focus） | `reducedTransparency: true` 实面降级（暗 / 亮，均 ≥ 6:1） | `reducedMotion: true` 退化 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **`.sd-btn`** | **次级玻璃按钮**<br>圆角 **`8px`**；高 **`27px`**（允许范围 `26–28px`）；`padding: 0 10px`；`gap: 5px`；`12px / 16px font-medium`；`--sd-text-primary`；`white-space: nowrap` | · 常态：底 `rgba(255,255,255,0.07)`，描边 `0.5px solid rgba(255,255,255,0.14)`，顶光 `inset 0 1px 0 rgba(255,255,255,0.12)`；<br>· Hover：底 `rgba(255,255,255,0.12)`，描边 `rgba(255,255,255,0.22)`，字 `#FFFFFF`；<br>· Active：底 `rgba(255,255,255,0.13)`，`scale(0.97)`（`80ms`）；<br>· Focus-Visible：`outline: 2px solid var(--sd-accent); outline-offset: 2px;`；Disabled：`opacity: 0.45` | · 常态：底 `rgba(255,255,255,0.52)`，描边 `0.5px solid rgba(15,23,42,0.12)`，顶光 `inset 0 1px 0 rgba(255,255,255,0.78)`；<br>· Hover：底 `rgba(255,255,255,0.72)`，描边 `rgba(15,23,42,0.18)`；<br>· Active：底 `rgba(15,23,42,0.09)`，`scale(0.97)`；<br>· Focus-Visible & Disabled 同 Dark | · Dark：实底 `#2A2A31` + `1px solid rgba(255,255,255,0.20)`，去顶光（Hover `#35353E` / Active `#3F3F4A`，**13.00:1**）；<br>· Light：实底 `#E6E7EC` + `1px solid rgba(15,23,42,0.18)`，去顶光（Hover `#DADCE4` / Active `#CFD2DC`，**11.97:1**） | `transition: none; transform: none;`（Active 仅切底色，禁缩放） |
| **`.sd-btn-primary`** | **主操作实心强调色按钮**<br>圆角 **`8px`**；高 **`27px`**（`26–28px`）；`padding: 0 11px`；`gap: 5px`；`12px / 16px font-semibold`；`white-space: nowrap` | · 常态：背景 **`var(--sd-accent)`**，高对比字 **`var(--sd-rt-accent-ink, #0F172A)`**（默认 `#409CFF` 达 **6.31:1**），描边 `0.5px solid color-mix(in srgb, var(--sd-accent) 76%, #ffffff)`，顶光 `inset 0 1px 0 rgba(255,255,255,0.28)`；<br>· Hover：`filter: brightness(1.08)`；<br>· Active：`filter: brightness(0.95); scale(0.97)`；<br>· Focus-Visible：`outline: 2px solid var(--sd-accent); outline-offset: 2px;`；Disabled：`opacity: 0.48` | · 常态：背景 **`var(--sd-accent)`**，高对比字 **`var(--sd-rt-accent-ink, #FFFFFF)`**（默认 `#0062CC` 达 **5.80:1**），描边 `0.5px solid color-mix(in srgb, var(--sd-accent) 82%, #000000)`，顶光 `inset 0 1px 0 rgba(255,255,255,0.24)`；<br>· Hover：`filter: brightness(1.08)`；<br>· Active：`filter: brightness(0.94); scale(0.97)`；<br>· Focus-Visible & Disabled 同 Dark | · Dark：背景 `var(--sd-accent)` + 字 `var(--sd-rt-accent-ink, #0F172A)` + `1px solid color-mix(in srgb, var(--sd-accent) 72%, #ffffff)`，去顶光（**6.31:1**）；<br>· Light：背景 `color-mix(in srgb, var(--sd-accent) 86%, #000000)` + 字 `var(--sd-rt-accent-ink, #FFFFFF)` + `1px solid color-mix(in srgb, var(--sd-accent) 70%, #000000)`，去顶光（**7.24:1**） | `transition: none; transform: none;`（Active 仅调亮度，禁缩放） |
| **`.sd-icon-btn`** | **紧凑图标按钮**<br>固定 **`24×24px`**；`padding: 0`；默认圆角 **`7px`**（可选 `.sd-icon-btn--round` 切 **`9999px`** 正圆）；内嵌 `13–14px` 线性 SVG | · 常态：底 `rgba(255,255,255,0.06)`，描边 `0.5px solid rgba(255,255,255,0.10)`，色 `--sd-text-secondary`；<br>· Hover：底 `rgba(255,255,255,0.13)`，描边 `rgba(255,255,255,0.20)`，色 `--sd-text-primary`；<br>· Active：`rgba(255,255,255,0.16)`，`scale(0.95)`；<br>· Focus-Visible：`outline: 2px solid var(--sd-accent); outline-offset: 2px;` | · 常态：底 `rgba(15,23,42,0.05)`，描边 `0.5px solid rgba(15,23,42,0.09)`，色 `--sd-text-secondary`；<br>· Hover：底 `rgba(15,23,42,0.10)`，描边 `rgba(15,23,42,0.16)`，色 `--sd-text-primary`；<br>· Active：`rgba(15,23,42,0.15)`，`scale(0.95)`；<br>· Focus-Visible 同 Dark | · Dark：实底 `#2A2A31` + `1px solid rgba(255,255,255,0.18)` + 色 `--sd-text-primary`（Hover `#35353E`，**13.00:1**）；<br>· Light：实底 `#E6E7EC` + `1px solid rgba(15,23,42,0.16)` + 色 `--sd-text-primary`（Hover `#DADCE4`，**11.97:1**） | `transition: none; transform: none;` |
| **`.sd-input`** | **单行紧凑玻璃输入框**<br>圆角 **`8px`**；高 **`28px`**；`width: 100%; padding: 0 9px`；`12px / 16px font-normal`；**`caret-color: var(--sd-accent)`** | · 常态：底 `rgba(0,0,0,0.22)`，边框 `1px solid rgba(255,255,255,0.14)`，内影 `inset 0 1px 2px rgba(0,0,0,0.18)`，占位 `--sd-text-secondary`（`opacity: 0.78`）；<br>· Hover：边框 `rgba(255,255,255,0.24)`；<br>· Focus：底 `rgba(0,0,0,0.28)`，边框 **`var(--sd-accent)`**，焦点环 `0 0 0 2px color-mix(in srgb, var(--sd-accent) 26%, transparent)` | · 常态：底 `rgba(255,255,255,0.62)`，边框 `1px solid rgba(15,23,42,0.14)`，内影 `inset 0 1px 2px rgba(15,23,42,0.05)`，占位 `--sd-text-secondary`（`opacity: 0.80`）；<br>· Hover：边框 `rgba(15,23,42,0.24)`；<br>· Focus：底 `rgba(255,255,255,0.84)`，边框 **`var(--sd-accent)`**，焦点环 `0 0 0 2px color-mix(in srgb, var(--sd-accent) 22%, transparent)` | · Dark：实底 `#232329` + `1px solid rgba(255,255,255,0.22)`，去内影（正文 **14.21:1** / 占位 **10.45:1**；Focus 强化 `border-color: var(--sd-accent); outline: 1px solid var(--sd-accent);`）；<br>· Light：实底 `#FFFFFF` + `1px solid rgba(15,23,42,0.22)`，去内影（正文 **14.41:1** / 占位 **7.13:1**；Focus 同左） | `transition: none;`（焦点边框瞬切） |
| **`.sd-segmented`** | **分段控制器外槽**<br>外槽圆角 **`9px`**；`padding: 2px`；`gap: 2px`；`min-height: 28px`；`display: inline-flex; align-items: center;` | 底 `rgba(0,0,0,0.22)`，描边 `0.5px solid rgba(255,255,255,0.10)`，内槽影 `inset 0 1px 2px rgba(0,0,0,0.16)` | 底 `rgba(15,23,42,0.06)`，描边 `0.5px solid rgba(15,23,42,0.09)`，内槽影 `inset 0 1px 2px rgba(15,23,42,0.05)` | · Dark：实底 `#18181C` + `1px solid rgba(255,255,255,0.16)`，去内槽影；<br>· Light：实底 `#E2E3E8` + `1px solid rgba(15,23,42,0.16)`，去内槽影 | 静态容器无动画 |
| **`.sd-segmented-btn`** | **分段控制器非激活子项**<br>内项圆角 **`7px`**（`9px - 2px = 7px` 同心）；高 **`24px`**；`padding: 0 9px`；`11.5px / 15px font-medium`；`flex: 1 1 0` | · 常态：`background: transparent`，色 `--sd-text-secondary`；<br>· Hover：底 `rgba(255,255,255,0.06)`，色 `--sd-text-primary`；<br>· Focus-Visible：`outline: 2px solid var(--sd-accent); outline-offset: 1px;` | · 常态：`background: transparent`，色 `rgba(15,23,42,0.78)`（极限黑壁纸 **5.06:1 ≥ 4.5:1**）；<br>· Hover：底 `rgba(255,255,255,0.40)`，色 `--sd-text-primary`；<br>· Focus-Visible 同 Dark | · Dark：色 `--sd-text-secondary`（在 `#18181C` 上 **11.58:1**），Hover 底 `#282830` 字 `--sd-text-primary`；<br>· Light：色 `#2B3345`（在 `#E2E3E8` 上 **9.86:1**），Hover 底 `#EDEEF2` 字 `--sd-text-primary` | `transition: none;` |
| **`.sd-segmented-btn--active`** | **分段控制器激活子项**<br>继承 `.sd-segmented-btn`，圆角 **`7px`**，强化 `font-weight: 600` 与高可读微亮底衬 | 底 `rgba(255,255,255,0.15)`，描边 `0.5px solid rgba(255,255,255,0.22)`，字 `--sd-text-primary`（在暗槽上 **5.25–10.5:1**），轻内光 `inset 0 1px 0 rgba(255,255,255,0.18), 0 1px 2px rgba(0,0,0,0.18)` | 底 `rgba(255,255,255,0.86)`，描边 `0.5px solid rgba(15,23,42,0.10)`，字 `--sd-text-primary`（**13.29:1**），轻内光 `inset 0 1px 0 rgba(255,255,255,0.95), 0 1px 2px rgba(15,23,42,0.08)` | · Dark：实底 `#36363F` + `1px solid rgba(255,255,255,0.24)` + 字 `--sd-text-primary`，去阴影（**10.97:1**）；<br>· Light：实底 `#FFFFFF` + `1px solid rgba(15,23,42,0.18)` + 字 `--sd-text-primary`，去阴影（**14.41:1**） | `transition: none; transform: none;` |
| **`.sd-row`** | **可点击交互列表行**<br>圆角 **`8px`**；`min-height: 30px`；`padding: 5px 8px`；`display: flex; align-items: center; justify-content: space-between; gap: 8px;`；左侧内容默认 `min-width: 0` + 单行截断，右侧状态/动作 `flex-shrink: 0` | · 常态：`background: transparent; border: 0.5px solid transparent;`；<br>· Hover：底 `rgba(255,255,255,0.08)`，描边 `rgba(255,255,255,0.08)`；<br>· Active：底 `rgba(255,255,255,0.13)`，`scale(0.985)`；<br>· Focus-Visible：`outline: 2px solid var(--sd-accent); outline-offset: -2px;` | · 常态：`background: transparent; border: 0.5px solid transparent;`；<br>· Hover：底 `rgba(15,23,42,0.06)`，描边 `rgba(15,23,42,0.07)`；<br>· Active：底 `rgba(15,23,42,0.10)`，`scale(0.985)`；<br>· Focus-Visible 同 Dark | · Dark：Hover `#2A2A30` + `0.5px solid rgba(255,255,255,0.14)` / Active `#34343B`（对齐 §1.5，**≥ 11:1**）；<br>· Light：Hover `#E8E8EC` + `0.5px solid rgba(15,23,42,0.14)` / Active `#DCDCE2`（**≥ 11:1**） | `transition: none; transform: none;`（Active 禁 `scale(0.985)`） |
| **`.sd-badge`** | **紧凑等宽数字/状态徽章**<br>全圆角 **`9999px`**；高 **`18px`**；`min-width: 18px; padding: 0 6px`；**`10.5px / 14px SF Mono font-semibold tabular-nums`**；支持可选 `--accent` / `--success` / `--warning` / `--danger` 语义变体 | 底 `rgba(255,255,255,0.09)`，描边 `0.5px solid rgba(255,255,255,0.16)`，字 `--sd-text-primary`（极限壁纸 **≥ 4.63:1**） | 底 `rgba(15,23,42,0.07)`，描边 `0.5px solid rgba(15,23,42,0.12)`，字 `--sd-text-primary`（极限壁纸 **≥ 6.60:1**） | · Dark：实底 `#2C2C34` + `1px solid rgba(255,255,255,0.18)` + 字 `--sd-text-primary`（**12.64:1**）；<br>· Light：实底 `#E4E6EC` + `1px solid rgba(15,23,42,0.16)` + 字 `--sd-text-primary`（**11.86:1**） | 静态徽章无动画 |
| **`.sd-divider`** | **发丝分割线**<br>厚度 **`0.5px`**；`width: 100%; height: 0; border: none; margin: 6px 0;`（兼容 `<hr>` 与 `<div>`） | `border-top: 0.5px solid rgba(255,255,255,0.12);` | `border-top: 0.5px solid rgba(15,23,42,0.10);` | · Dark：`border-top: 1px solid rgba(255,255,255,0.18);`<br>· Light：`border-top: 1px solid rgba(15,23,42,0.18);` | 静态分割线无动画 |
| **`.sd-empty`** | **居中低噪空状态提示**<br>`display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 4px; min-height: 56px; padding: 14px 12px; text-align: center;`；`12px / 17px font-normal`；透明无框 | `background: transparent; border: none; color: var(--sd-text-secondary);`（极限壁纸 **≥ 4.58:1**） | `background: transparent; border: none; color: var(--sd-text-secondary);`（极限壁纸 **≥ 4.68:1**） | · Dark：色 `--sd-text-secondary`（在 `#1B1D22` 上 **10.17:1**）；<br>· Light：色 `--sd-text-secondary`（在 `#F3F5F8` 上 **6.78:1**） | 静态提示无动画 |

**沙箱 11 项交互原语注入参考 CSS（`sandboxDocument.ts` 1:1 落地基线）**：

```css
/* 11 项沙箱 Apple Liquid Glass 交互与排版原语（全员强制零 backdrop-filter） */
.sd-btn,
.sd-btn-primary,
.sd-icon-btn,
.sd-input,
.sd-segmented,
.sd-segmented-btn,
.sd-segmented-btn--active,
.sd-row,
.sd-badge,
.sd-divider,
.sd-empty {
  backdrop-filter: none;
  -webkit-backdrop-filter: none;
}

.sd-btn {
  display: inline-flex;
  flex-shrink: 0;
  align-items: center;
  justify-content: center;
  gap: 5px;
  height: 27px;
  min-height: 26px;
  max-height: 28px;
  padding: 0 10px;
  border-radius: 8px;
  border: 0.5px solid rgba(255, 255, 255, 0.14);
  background: rgba(255, 255, 255, 0.07);
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.12);
  color: var(--sd-text-primary);
  font: 500 12px / 16px var(--sd-font-sans);
  white-space: nowrap;
  cursor: pointer;
  user-select: none;
  transition: background-color 120ms ease-out, border-color 120ms ease-out, transform 80ms ease-out;
}
.sd-btn:hover:not(:disabled) {
  background: rgba(255, 255, 255, 0.12);
  border-color: rgba(255, 255, 255, 0.22);
  color: #ffffff;
}
.sd-btn:active:not(:disabled) {
  background: rgba(255, 255, 255, 0.13);
  transform: scale(0.97);
}
.sd-btn:focus-visible,
.sd-btn-primary:focus-visible,
.sd-icon-btn:focus-visible {
  outline: 2px solid var(--sd-accent);
  outline-offset: 2px;
}
.sd-btn:disabled,
.sd-icon-btn:disabled {
  opacity: 0.45;
  cursor: not-allowed;
}
[data-appearance="light"] .sd-btn {
  background: rgba(255, 255, 255, 0.52);
  border-color: rgba(15, 23, 42, 0.12);
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.78);
}
[data-appearance="light"] .sd-btn:hover:not(:disabled) {
  background: rgba(255, 255, 255, 0.72);
  border-color: rgba(15, 23, 42, 0.18);
  color: var(--sd-text-primary);
}
[data-appearance="light"] .sd-btn:active:not(:disabled) {
  background: rgba(15, 23, 42, 0.09);
}
[data-reduced-transparency="true"] .sd-btn {
  background: #2a2a31;
  border: 1px solid rgba(255, 255, 255, 0.2);
  box-shadow: none;
}
[data-reduced-transparency="true"] .sd-btn:hover:not(:disabled) {
  background: #35353e;
}
[data-reduced-transparency="true"][data-appearance="light"] .sd-btn {
  background: #e6e7ec;
  border-color: rgba(15, 23, 42, 0.18);
}
[data-reduced-transparency="true"][data-appearance="light"] .sd-btn:hover:not(:disabled) {
  background: #dadce4;
}

.sd-btn-primary {
  display: inline-flex;
  flex-shrink: 0;
  align-items: center;
  justify-content: center;
  gap: 5px;
  height: 27px;
  min-height: 26px;
  max-height: 28px;
  padding: 0 11px;
  border-radius: 8px;
  border: 0.5px solid color-mix(in srgb, var(--sd-accent) 76%, #ffffff);
  background: var(--sd-accent);
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.28);
  color: var(--sd-rt-accent-ink, #0f172a);
  font: 600 12px / 16px var(--sd-font-sans);
  white-space: nowrap;
  cursor: pointer;
  user-select: none;
  transition: filter 120ms ease-out, transform 80ms ease-out;
}
.sd-btn-primary:hover:not(:disabled) {
  filter: brightness(1.08);
}
.sd-btn-primary:active:not(:disabled) {
  filter: brightness(0.95);
  transform: scale(0.97);
}
.sd-btn-primary:disabled {
  opacity: 0.48;
  cursor: not-allowed;
}
[data-appearance="light"] .sd-btn-primary {
  border-color: color-mix(in srgb, var(--sd-accent) 82%, #000000);
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.24);
  color: var(--sd-rt-accent-ink, #ffffff);
}
[data-reduced-transparency="true"] .sd-btn-primary {
  border: 1px solid color-mix(in srgb, var(--sd-accent) 72%, #ffffff);
  box-shadow: none;
}
[data-reduced-transparency="true"][data-appearance="light"] .sd-btn-primary {
  background: color-mix(in srgb, var(--sd-accent) 86%, #000000);
  border-color: color-mix(in srgb, var(--sd-accent) 70%, #000000);
}

.sd-icon-btn {
  display: inline-flex;
  flex-shrink: 0;
  align-items: center;
  justify-content: center;
  width: 24px;
  height: 24px;
  padding: 0;
  border-radius: 7px;
  border: 0.5px solid rgba(255, 255, 255, 0.1);
  background: rgba(255, 255, 255, 0.06);
  color: var(--sd-text-secondary);
  cursor: pointer;
  user-select: none;
  transition: background-color 120ms ease-out, color 120ms ease-out, border-color 120ms ease-out,
    transform 80ms ease-out;
}
.sd-icon-btn--round {
  border-radius: var(--sd-radius-pill);
}
.sd-icon-btn:hover:not(:disabled) {
  background: rgba(255, 255, 255, 0.13);
  border-color: rgba(255, 255, 255, 0.2);
  color: var(--sd-text-primary);
}
.sd-icon-btn:active:not(:disabled) {
  background: rgba(255, 255, 255, 0.16);
  transform: scale(0.95);
}
[data-appearance="light"] .sd-icon-btn {
  background: rgba(15, 23, 42, 0.05);
  border-color: rgba(15, 23, 42, 0.09);
}
[data-appearance="light"] .sd-icon-btn:hover:not(:disabled) {
  background: rgba(15, 23, 42, 0.1);
  border-color: rgba(15, 23, 42, 0.16);
}
[data-reduced-transparency="true"] .sd-icon-btn {
  background: #2a2a31;
  border: 1px solid rgba(255, 255, 255, 0.18);
  color: var(--sd-text-primary);
}
[data-reduced-transparency="true"][data-appearance="light"] .sd-icon-btn {
  background: #e6e7ec;
  border-color: rgba(15, 23, 42, 0.16);
}

.sd-input {
  display: block;
  width: 100%;
  min-width: 0;
  height: 28px;
  padding: 0 9px;
  border-radius: 8px;
  border: 1px solid rgba(255, 255, 255, 0.14);
  background: rgba(0, 0, 0, 0.22);
  box-shadow: inset 0 1px 2px rgba(0, 0, 0, 0.18);
  color: var(--sd-text-primary);
  font: 400 12px / 16px var(--sd-font-sans);
  caret-color: var(--sd-accent);
  outline: none;
  transition: background-color 120ms ease-out, border-color 120ms ease-out, box-shadow 120ms ease-out;
}
.sd-input::placeholder {
  color: var(--sd-text-secondary);
  opacity: 0.78;
}
.sd-input:hover:not(:focus):not(:disabled) {
  border-color: rgba(255, 255, 255, 0.24);
}
.sd-input:focus {
  background: rgba(0, 0, 0, 0.28);
  border-color: var(--sd-accent);
  box-shadow: 0 0 0 2px color-mix(in srgb, var(--sd-accent) 26%, transparent);
}
.sd-input:disabled {
  opacity: 0.5;
  cursor: not-allowed;
}
[data-appearance="light"] .sd-input {
  background: rgba(255, 255, 255, 0.62);
  border-color: rgba(15, 23, 42, 0.14);
  box-shadow: inset 0 1px 2px rgba(15, 23, 42, 0.05);
}
[data-appearance="light"] .sd-input::placeholder {
  opacity: 0.8;
}
[data-appearance="light"] .sd-input:focus {
  background: rgba(255, 255, 255, 0.84);
  border-color: var(--sd-accent);
  box-shadow: 0 0 0 2px color-mix(in srgb, var(--sd-accent) 22%, transparent);
}
[data-reduced-transparency="true"] .sd-input {
  background: #232329;
  border-color: rgba(255, 255, 255, 0.22);
  box-shadow: none;
}
[data-reduced-transparency="true"][data-appearance="light"] .sd-input {
  background: #ffffff;
  border-color: rgba(15, 23, 42, 0.22);
}
[data-reduced-transparency="true"] .sd-input:focus {
  border-color: var(--sd-accent);
  outline: 1px solid var(--sd-accent);
  box-shadow: none;
}

.sd-segmented {
  display: inline-flex;
  align-items: center;
  gap: 2px;
  min-height: 28px;
  padding: 2px;
  border-radius: 9px;
  border: 0.5px solid rgba(255, 255, 255, 0.1);
  background: rgba(0, 0, 0, 0.22);
  box-shadow: inset 0 1px 2px rgba(0, 0, 0, 0.16);
}
[data-appearance="light"] .sd-segmented {
  background: rgba(15, 23, 42, 0.06);
  border-color: rgba(15, 23, 42, 0.09);
  box-shadow: inset 0 1px 2px rgba(15, 23, 42, 0.05);
}
[data-reduced-transparency="true"] .sd-segmented {
  background: #18181c;
  border: 1px solid rgba(255, 255, 255, 0.16);
  box-shadow: none;
}
[data-reduced-transparency="true"][data-appearance="light"] .sd-segmented {
  background: #e2e3e8;
  border-color: rgba(15, 23, 42, 0.16);
}

.sd-segmented-btn {
  flex: 1 1 0;
  min-width: 0;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  gap: 4px;
  height: 24px;
  padding: 0 9px;
  border: 0.5px solid transparent;
  border-radius: 7px;
  background: transparent;
  color: var(--sd-text-secondary);
  font: 500 11.5px / 15px var(--sd-font-sans);
  white-space: nowrap;
  cursor: pointer;
  user-select: none;
  transition: background-color 120ms ease-out, color 120ms ease-out, border-color 120ms ease-out;
}
.sd-segmented-btn:hover:not(.sd-segmented-btn--active):not(:disabled) {
  background: rgba(255, 255, 255, 0.06);
  color: var(--sd-text-primary);
}
.sd-segmented-btn:focus-visible {
  outline: 2px solid var(--sd-accent);
  outline-offset: 1px;
}
[data-appearance="light"] .sd-segmented-btn {
  color: rgba(15, 23, 42, 0.78);
}
[data-appearance="light"] .sd-segmented-btn:hover:not(.sd-segmented-btn--active):not(:disabled) {
  background: rgba(255, 255, 255, 0.4);
  color: var(--sd-text-primary);
}
[data-reduced-transparency="true"][data-appearance="light"] .sd-segmented-btn {
  color: #2b3345;
}

.sd-segmented-btn--active {
  background: rgba(255, 255, 255, 0.15);
  border-color: rgba(255, 255, 255, 0.22);
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.18), 0 1px 2px rgba(0, 0, 0, 0.18);
  color: var(--sd-text-primary);
  font-weight: 600;
}
[data-appearance="light"] .sd-segmented-btn--active {
  background: rgba(255, 255, 255, 0.86);
  border-color: rgba(15, 23, 42, 0.1);
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.95), 0 1px 2px rgba(15, 23, 42, 0.08);
  color: var(--sd-text-primary);
}
[data-reduced-transparency="true"] .sd-segmented-btn--active {
  background: #36363f;
  border: 1px solid rgba(255, 255, 255, 0.24);
  box-shadow: none;
  color: var(--sd-text-primary);
}
[data-reduced-transparency="true"][data-appearance="light"] .sd-segmented-btn--active {
  background: #ffffff;
  border-color: rgba(15, 23, 42, 0.18);
  color: var(--sd-text-primary);
}

.sd-row {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  width: 100%;
  min-height: 30px;
  padding: 5px 8px;
  border-radius: 8px;
  border: 0.5px solid transparent;
  background: transparent;
  color: var(--sd-text-primary);
  font: 400 12px / 16px var(--sd-font-sans);
  text-align: left;
  cursor: pointer;
  transition: background-color 120ms ease-out, border-color 120ms ease-out, transform 80ms ease-out;
}
.sd-row > :first-child {
  min-width: 0;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}
.sd-row > :last-child:not(:first-child) {
  flex-shrink: 0;
}
.sd-row:hover {
  background: rgba(255, 255, 255, 0.08);
  border-color: rgba(255, 255, 255, 0.08);
}
.sd-row:active {
  background: rgba(255, 255, 255, 0.13);
  transform: scale(0.985);
}
.sd-row:focus-visible {
  outline: 2px solid var(--sd-accent);
  outline-offset: -2px;
}
[data-appearance="light"] .sd-row:hover {
  background: rgba(15, 23, 42, 0.06);
  border-color: rgba(15, 23, 42, 0.07);
}
[data-appearance="light"] .sd-row:active {
  background: rgba(15, 23, 42, 0.1);
}
[data-reduced-transparency="true"] .sd-row:hover {
  background: #2a2a30;
  border-color: rgba(255, 255, 255, 0.14);
}
[data-reduced-transparency="true"] .sd-row:active {
  background: #34343b;
}
[data-reduced-transparency="true"][data-appearance="light"] .sd-row:hover {
  background: #e8e8ec;
  border-color: rgba(15, 23, 42, 0.14);
}
[data-reduced-transparency="true"][data-appearance="light"] .sd-row:active {
  background: #dcdce2;
}

.sd-badge {
  display: inline-flex;
  flex-shrink: 0;
  align-items: center;
  justify-content: center;
  gap: 4px;
  height: 18px;
  min-width: 18px;
  padding: 0 6px;
  border-radius: var(--sd-radius-pill);
  border: 0.5px solid rgba(255, 255, 255, 0.16);
  background: rgba(255, 255, 255, 0.09);
  color: var(--sd-text-primary);
  font: 600 10.5px / 14px var(--sd-font-mono);
  font-variant-numeric: tabular-nums;
  white-space: nowrap;
}
[data-appearance="light"] .sd-badge {
  background: rgba(15, 23, 42, 0.07);
  border-color: rgba(15, 23, 42, 0.12);
}
[data-reduced-transparency="true"] .sd-badge {
  background: #2c2c34;
  border: 1px solid rgba(255, 255, 255, 0.18);
}
[data-reduced-transparency="true"][data-appearance="light"] .sd-badge {
  background: #e4e6ec;
  border-color: rgba(15, 23, 42, 0.16);
}

.sd-divider {
  display: block;
  flex-shrink: 0;
  width: 100%;
  height: 0;
  margin: 6px 0;
  border: none;
  border-top: 0.5px solid rgba(255, 255, 255, 0.12);
}
[data-appearance="light"] .sd-divider {
  border-top-color: rgba(15, 23, 42, 0.1);
}
[data-reduced-transparency="true"] .sd-divider {
  border-top: 1px solid rgba(255, 255, 255, 0.18);
}
[data-reduced-transparency="true"][data-appearance="light"] .sd-divider {
  border-top-color: rgba(15, 23, 42, 0.18);
}

.sd-empty {
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  gap: 4px;
  width: 100%;
  min-height: 56px;
  padding: 14px 12px;
  border: none;
  background: transparent;
  color: var(--sd-text-secondary);
  font: 400 12px / 17px var(--sd-font-sans);
  text-align: center;
}

[data-reduced-motion="true"] :is(.sd-btn, .sd-btn-primary, .sd-icon-btn, .sd-input, .sd-segmented-btn, .sd-row) {
  transition: none;
  transform: none;
}
```

#### 6.2.4 AI 沙箱微组件配色与排版美学守则（LLM Prompt & QA 共同基线）

1. **克制色相与高对比原则**：单张微组件除中性 `--sd-text-primary` / `--sd-text-secondary` 外，最多选用 **`1` 个主语义色 + `1` 个状态辅色**；严禁硬编码 `#000`/`#fff` 背景与文字，严禁霓虹彩虹拼盘，保证暗/亮模式切换零滞后且对比度 **≥ 4.5:1**。
2. **Bento 层次化构图与交互原语优先原则**：展示区优先使用 `.sd-bento-grid` + `.sd-bento-tile` + `.sd-hero-value` 建立清晰焦点；交互操作、输入、分段切换、列表与空态优先直接复用 `.sd-btn` / `.sd-btn-primary` / `.sd-icon-btn` / `.sd-input` / `.sd-segmented` / `.sd-segmented-btn` / `.sd-segmented-btn--active` / `.sd-row` / `.sd-badge` / `.sd-divider` / `.sd-empty`，严禁手写违和的原生白底输入框或纯色网页按钮。
3. **响应式自适配与零溢出原则**：禁止写死超出 `2×2`（`192×150px`）或 `4×2`（`427×150px`）的固定像素宽高；内联 SVG 图表必须使用 `width="100%"` 与相对 `viewBox`，数值统一开启 `.sd-mono-tabular`，文本严格使用 `.sd-truncate` 或受控多行截断。
4. **单层模糊与外链禁令**：严禁在沙箱 CSS 中写入任何 `backdrop-filter`，严禁加载任何外部字体、外链图片或第三方 CDN 资源。

#### 6.2.5 沙箱 `iframe` 右键透传、指针坐标偏移对齐与运行期空白/错误可见降级规范

为确保 AI 沙箱微组件与运行中 Rust 插件小组件在交互体验与异常兜底上与内置 Schema 组件 100% 对等，宿主（`SandboxWidgetHost`）与注入脚本（`sandboxSdkScript`）须严格遵守以下三条规范：

1. **沙箱 `iframe` 右键透传弹出 `WidgetContextMenu`**：
   - `sandboxSdkScript` 在 `document` 上监听 `contextmenu` 事件，调用 `event.preventDefault()` 阻断浏览器原生右键菜单，并将 `iframe` 内相对坐标 `{ clientX, clientY }` 经 `postMessage` 上报宿主；
   - 宿主接收后叠加 `iframe.getBoundingClientRect()` 的 `{ left, top }` 换算为画布视口绝对坐标，立即弹出标准 **`WidgetContextMenu`**（语义层 `z-55`，含编辑、锁定、改尺寸、外观与风格、插件参数、微调需求与收纳全套操作），彻底消除在沙箱卡片上右键无反应的断层。
2. **沙箱悬停指针坐标偏移对齐与防卡死**：
   - 宿主接收沙箱内 `30fps` 透传的指针坐标时，叠加 `iframe.getBoundingClientRect()` 相对外层 `GlassSurface` 左上角的偏移量，精确对齐 M1 光标追光与 M2 内部 3D 倾斜焦点（消除 `14–48px` 左上偏移）；
   - 当 `isPointerRelayBlocked`（进入编辑态或拖拽态）为真时，仍必须受理 `{ active: false }` 离焦复位消息，立即熄灭追光与倾斜归零，防止切编辑态后追光永久卡死。
3. **运行期脚本错误 / 空白渲染可见降级卡与「AI 修复」入口（`.sd-sandbox-fallback`）**：
   - 当沙箱内触发未捕获异常（`window.onerror` / `unhandledrejection`）或加载完成后 DOM 内容区持续为空/高度坍塌时，**严禁仅写入隐藏 DOM 属性而向用户呈现一块空白玻璃框**；
   - 宿主在卡片内容区内原地呈现轻量可读降级卡（严格 **`backdrop-filter: none; box-shadow: none;`**，全壁纸对比度 ≥ 4.5:1，`reducedTransparency: true` 切不透明高对比实面 ≥ 6:1）：
     - 顶部：`14×14px` 珊瑚红警示图标（`--sd-danger`）+ 1 行人话提示 **`组件渲染异常`**（`12px / 16px font-semibold --sd-text-primary`）；
     - 操作行（`display: flex; flex-wrap: wrap; gap: 6px; margin-top: 8px;` 适配 `2×2` S 卡片不裁切）：主按钮 **`AI 修复`**（复用蓝宝石渐变胶囊 `.sd-plugin-btn--primary` 配方，高 `24px`，点击呼出单卡微调条/HUD 并预填组件报错摘要与源码上下文一键修复，预填消费一次即清零）+ 次按钮 **`查看日志`**（轻胶囊，点击展开/收起紧凑 `SF Mono` 首条错误摘要）。

---

## 7. AI 布局与组件五维 100 分可视化美学评审标尺（Visual Aesthetic Rubric）

为让 AI Agent 在排布与生成桌面小组件时具备可量化、可回看、可迭代的「视觉自检闭环」，原生确定性几何评分器（`LayoutAestheticEvaluator`）与多模态视觉评审（`Vision Critic`，基于离屏渲染真实画布截图）共享以下 **五维 100 分美学评审标尺**。

### 7.1 准入阈值、高危拦截与自动精修闭环

| 评审决策项 | 精确阈值与行为规则 |
| :--- | :--- |
| **直接准予呈现阈值** | 总分 **`>= 82 / 100`** 且 **零 P0 高危缺陷** → 判定 `passed`，直接上屏并向用户展示翡翠绿评分反馈（如 `91/100`） |
| **自动精修触发条件** | 总分 **`< 82 / 100`** 或命中任意 **P0 高危一票否决缺陷** → 自动携带结构化 `issues[]` 与 `refinementHints[]` 进入下一轮精修（Stage 3） |
| **迭代上限与单调择优兜底** | 整个审校精修闭环最多执行 **`2` 轮**（第 1 轮生成与审校 + 不达标时第 2 轮针对缺陷精修与复审）；若耗尽上限仍未满 82 分，**严格单调择优提交最高分且零碰撞/零越界方案**（杜绝第 2 轮劣化与死循环） |
| **双引擎融合权重** | 联机启用多模态 `Vision Critic` 时采用 `FinalScore = round(0.45 × GeometryScore + 0.55 × VisionScore)`（其中 `GeometryScore` 由 `LayoutAestheticEvaluator` 毫秒级算出，`VisionScore` 由离屏 `1440×900` 真实视图截图打分）；离线或纯本地无视觉模型模式自动无缝回退为 `100% GeometryScore + 离屏 DOM 体检探针` |

**四类 P0 高危一票否决缺陷（Hard Blocker，对齐原生 `DOMVisualIssue`：`dom_overlap` / `out_of_bounds` / `overflow_clipping` / `blank_render`，命中任一即无条件触发精修）**：
1. **碰撞 / 越界 / 侵犯锚点（`dom_overlap` / `out_of_bounds`）**：任意两组件矩形相交、超出 `12×8` 边界或违反锁定契约擅自改动已锁定锚点；
2. **严重文本裁切或空白渲染（`overflow_clipping` / `blank_render`）**：卡片内标题、数值、按钮被裁断、元素重叠、意外阻塞性滚动条或卡片坍塌/空白渲染；
3. **呼吸区重度破坏或过度拥挤**：总覆盖率 `> 42%`（常规满分红线为 `<= 38%`），或中央焦点区 `col 4..7 × row 2..5` 侵入面积 `> 25%`（即 `>= 4` 格）；
4. **结构性轨道锯齿崩坏**：单条轨道内出现 `>= 2` 处阶梯锯齿错位或孤悬废缝导致版面明显破碎。

### 7.2 五维 100 分量化评分矩阵

| 评审维度 | 满分权重 | 核心评估对象 | 量化得分与扣分标尺（`LayoutAestheticEvaluator` + `Vision Critic` 共用） |
| :--- | :---: | :--- | :--- |
| **1. 边缘与轨道对齐**<br>(`alignment`) | **25 分** | 左右轨道齐平度、水平基线对齐、零锯齿错位 | · **左右轨道齐平度（12 分）**：左轨严格齐平 `col 0..3`、右轨严格齐平 `col 8..11`（同轨卡片左右边缘 100% 对齐）得满分；每出现 1 处锯齿阶梯错位（如 `col 8 → 9 → 10`）扣 `5–6` 分；<br>· **水平基线对齐（8 分）**：左右双轨顶缘齐平 `row 0`，跨轨共享清晰水平对齐线；每多出 1 条无呼应杂乱横线扣 `2.5` 分；<br>· **跨轨镜像秩序（5 分）**：双轨宽度对称呼应（如 `4 + 4`）且底缘高差 `<= 2` 行得满分，失衡递增扣分 |
| **2. 中央呼吸区与画框感**<br>(`breathingSpace`) | **20 分** | 中央 `col 4..7 × row 2..5` 留白完整性与四周画框构图 | · **中央焦点净空（12 分）**：`col 4..7 × row 2..5` 100% 无组件得满分；每侵入 1 格扣 `4` 分（侵入 `>= 4` 格归 0 并触发 P0）；<br>· **四周画框感与覆盖率（8 分）**：总覆盖率处于 `25%–38%`（`24–36` 格）且底部 `row 6..7` Dock 净空完整得满分；覆盖率 `39%–42%` 每超 `1%` 扣 `2` 分，过空 `< 15%` 扣 `3` 分 |
| **3. 视觉重心平衡**<br>(`visualBalance`) | **20 分** | 左右/上下质量分布均衡 | · **左右质量均衡（12 分）**：左右半区（`col 0..5` vs `col 6..11`）面积差比 `|L - R| / (L + R) <= 20%` 得满分（默认 4-4-4 为 `11.1%`），`21%–35%` 扣 `3–5` 分，`> 35%` 扣 `6–10` 分；<br>· **全局视觉质心（8 分）**：组件加权几何中心 `Cx ∈ [5.0, 7.0]`（水平居中 ±1 列）且 `Cy ∈ [1.5, 4.0]`（上部黄金视觉带、不压坠底边）得满分，越界按偏离梯度扣分 |
| **4. Bento 节奏与紧凑度**<br>(`bentoRhythm`) | **20 分** | 零 1 格孤缝、零离散孤岛、合理留白节奏 | · **零 1 格孤岛裂缝（8 分）**：卡片间或卡片与边界间无 `1` 列宽 / `1` 行高不可用废缝得满分；每出现 1 处 1 格废缝扣 `4` 分；<br>· **零离散孤岛（7 分）**：同轨组件连续紧凑成群（上下/左右贴合）得满分；每出现 1 枚脱离群组的悬浮孤岛扣 `4` 分；<br>· **尺幅主次韵律（5 分）**：画布同时具备主焦点卡（`4×3` / `4×2`）与轻巧方砖（`2×2`），形成有呼吸感的 Bento 组合得满分，单调等大矩阵或过度碎片化扣 `2–4` 分 |
| **5. 比例与内容丰满度**<br>(`proportionAndDensity`) | **15 分** | 高宽比合规、内容填充度与零裁切溢出 | · **高宽比与模板匹配（5 分）**：所有卡片满足 `max(w/h, h/w) <= 2.5` 且契合模板推荐尺寸（如 `project_pods >= 4×3`、`dev_ports/context_brief >= 4×2`、`inbox_dock/quick_note >= 2×2`）得满分；<br>· **内容密度与零死白空洞（5 分）**：实际内容占有效内容区高度 `58%–95%`，无 `> 35%` 高度的大面积底部空洞（由 `Vision Critic` 与 DOM 高度占比探针双核验）；<br>· **零裁切溢出（5 分）**：文字、徽章、快捷按钮清晰完整无截断重叠 |

---

## 8. 视觉验收红线清单（QA `tests/visual/` 与真机验收核验标准）

QA 在 `tests/visual/` 执行截图回归与真机基线审阅时，覆盖核心矩阵：**2 套外观（Dark / Light） × 3 类壁纸（Dark / Light / Vibrant） × 3 种分辨率（1440×900 / 1728×1117 / 2560×1440）** + **6 种交互态（桌面卡片悬浮放大 / 右键菜单展开 / 编辑模式三胶囊 / AI 美化分阶段反馈 / 悬浮对话助手面板展开与工具轨迹 / 锁定组件二次确认卡）** + **2 项无障碍降级态（`reducedTransparency` / `reducedMotion`）**，逐项核对以下 **24 条红线**（任意一条不通过即判定视觉验收失败）：

1. **[双层原生融合分层原则 & 浮层磨砂遮蔽]** 真机 `native` 模式（`reducedTransparency: false`）下，**仅桌面底层小组件卡片（`.sd-glass-subtle`）**在 DOM 计算样式中满足 `background-color: rgba(0, 0, 0, 0)` 且 `backdrop-filter: none`，由底层 `NSGlassEffectView(.clear)` 独立呈现真实硬件折射、零双重发灰；叠加于小组件之上的浮层——右键菜单（`.sd-context-menu`）、历史抽屉（`.sd-history-drawer`）、悬浮对话助手面板（`.sd-assistant-thread`）、拖拽提升态 `.sd-glass-regular` 与顶层悬浮胶囊（`.sd-glass-pill`）——在 **`native` 与 `mock` 模式下**（`reducedTransparency: false`）均具备有效 `backdrop-filter`（`blur(28px) saturate(185%)`）与高可读磨砂遮蔽底色（右键菜单 `alpha >= 0.80`，浮层抽屉/对话面板/拖拽提升卡/顶层胶囊 `alpha >= 0.74`）且 `text-shadow: none`，覆盖密集小组件文字或沙箱 `<iframe>` 时零文字穿透与混叠；全 DOM 巡检确认任意玻璃卡片、悬浮对话面板与悬浮胶囊内部子元素保持零嵌套 `backdrop-filter`；浏览器 `mock` 亮色浅壁纸场景下，桌面底层卡片清玻璃基色不透明度 `<= 0.20`（饱和度统一 `175%`），壁纸纹理清晰可见、不呈乳白网页卡。
2. **[桌面态极度纯净与按需可点击状态闭环]** 桌面常态（`desktop`）画布除小组件本身外，**零调试状态条、零亮度/模式遥测胶囊、零全局刷新条**；真机模式不出现 `MockPreviewBar`；仅在后台运行 AI 任务、含待确认锁定卡或短暂停留审校评分时按 §5.5.6 在顶部居中呈现可点击 `DesktopPlannerStatusOverlay`，以及在 0 活跃组件空桌面态按 §5.8.4 在底部呈现可点击恢复胶囊，空闲时 100% 回归极净桌面。
3. **[Apple Tinted Liquid Glass 彩色模块与可读性]** 六类模块准确落地对应微染色与专属图形（`project_pods` `#0A84FF`、`quick_note` `#FF9F0A`、`dev_ports` `#30D158`、`context_brief` `#8944FF`、`inbox_dock` `#32ADE6`、`blocks` `#5E5CE6`）；真机 `NSGlassEffectView.tintColor` 严格控制 `Light <= 0.10 / Dark <= 0.14` 低透，全壁纸下主/次文本、顶栏状态微胶囊与框架微标签对比度均 **≥ 4.5:1**。
4. **[Apple WidgetKit 无冗余骨架与常态可单击按钮]** 桌面常态小组件**零窗口式标题栏、零网格坐标文字、零常态裸露锁图标、零整卡死灰厚重外包框**；卡片内子内衬卡/微胶囊均零嵌套 `backdrop-filter`；`project_pods` 英雄卡 `30×30px` 与次级行 `24×24px` 蓝文件夹按钮单击直入 Finder，右侧编辑器 / iTerm2 按钮常态柔透可见（`opacity: 0.82–0.88`，`pointer-events: auto` 严禁遮断点击），悬浮升至 `1.0` + `scale(1.05–1.06)`。
5. **[桌面常态悬浮放大与原生零重影同步]** 桌面常态悬浮任意小组件（非拖拽、非编辑、`reducedMotion: false`）时，Web 卡片以 `200ms cubic-bezier(0.22, 1.12, 0.36, 1)` 围绕中心平滑缩放至 `scale(1.02)` 并提亮 1px 镜面边缘高光；外层热区维持未缩放基准矩形上报 `isHovered: true`，真机原生 `NSGlassEffectView` 以同等 `200ms` 居中放大 `1.02×` 严丝合缝贴合、零错位零闪烁。
6. **[三层材质层级分明]** 同一画面出现桌面卡片（`.clear` / Subtle）、右键菜单（`.regular` / Regular）与悬浮胶囊（`.regular` / Floating Pill）时，通透度、轮廓锐度与层级关系清晰递增。
7. **[镜面高光与同心圆角几何]** Retina `@2x` 截图放大核验：外层小组件 `22px`、右键菜单 `14px`（内边距 `6px`）、英雄内衬/Bento 瓷砖 `12px`、行卡 `10px`、行项/徽标 `8px`、胶囊 `9999px` 严格共圆心，1px 镜面描边无锯齿断角；亮色配纯白壁纸时 `0.5px` 冷灰微环清晰可见、边缘不融化。
8. **[全壁纸对比度 ≥ 4.5:1]** Dark/Light × Dark/Light/Vibrant 全部 6 组壁纸场景下，六类微染模块与中性卡片的主文本、次文本、顶栏状态微胶囊及 8 档框架微标签经合成区域取色计算对比度均 **≥ 4.5:1**，无荧光渗色与吞字现象。
9. **[右键上下文菜单达标、绝对顶层与沙箱右键透传]** 菜单（`.sd-context-menu`）宽度严格为 `188px`、圆角 `14px`、项高 `26px`、内边距 `6px`，位于语义层 **`z-55`（遮罩 `z-54`，原生 Layer `55` 永远绝对最顶层，高于一切侧边 Popover 与历史抽屉）**，包含「编辑桌面…」「锁定/解除锁定」「小/中/大（带激活勾选）」「外观与风格…」「专属动作」「收纳」分组与清晰 `1px` 分割线；在 `native` 与 `mock` 模式下（`reducedTransparency: false`）均具备有效 `backdrop-filter: blur(28px) saturate(185%)` 与高可读磨砂遮蔽底色（Light `rgba(252,252,253,0.84)` / Dark `rgba(35,38,45,0.84)`，`alpha >= 0.80`），保留内发光斜角与多层环境投影且 `text-shadow: none`（`reducedTransparency: true` 降级为 Light `#FCFCFD` [`rgb(252, 252, 253)`] / Dark `#23262D` [`rgb(35, 38, 45)`] 100% 不透明实面且 `backdrop-filter: none`，`tests/visual/constants.ts` 同步此 RGB 基准），覆盖密集小组件文字或沙箱 `<iframe>` 时零文字穿透与混叠；Hover 呈系统强调色高亮；在屏幕四角右键触发时自动向内翻转不裁切出屏；在任意 AI 沙箱微组件或运行中 Rust 插件 `iframe` 上右键均可经坐标透传正常弹出该菜单并支持 `↑/↓` 键与 `Enter` 选择。
10. **[编辑模式三胶囊主次层次、业务隔离与 `z-35` 拖拽提升]** 进入编辑模式后无全屏黑幕；卡片呈现柔和强调轮廓，且业务内容区 `[data-widget-body]` 强制挂载 `inert` 并彻底封锁内部按钮点击穿透（编辑态点击插件参数齿轮统一走侧边 `PluginInspectorPopover` 防翻转死锁）；左上角出现未被裁切的 `24×24px` 锁定/解锁圆标（锁定态实心强调色）；右下角出现贴合 `22px` 弧度的精致圆弧缩放手柄（`28×28px` 热区）；顶部居中 `top: 16px` 并排显示高度 `34px` 的「AI 美化布局」「完成」「抽屉 (N)」三胶囊（间距 `8px`，`z-30`，统一启用顶层胶囊磨砂遮蔽层 `background-color` `alpha = 0.76` + `blur(28px)`），主次清晰：左「AI 美化布局」叠克制靛紫微光边缘、中「完成」（`.sd-edit-done-pill--primary`）升级为 `OhMyMac` 蓝宝石垂直渐变主胶囊（`background-image` 叠 `#0064D9` / `#0066DE` + `0.75px white@0.28` 内边 + 纯白对勾与 `font-semibold` 文案，保持底层 `alpha = 0.76` 契约）、右「抽屉 (N)」保持轻量化次级胶囊；拖拽中小组件提升至语义层 **`z-35`**（原生 Layer `35`）盖住静止卡片与顶部三胶囊，拖拽/缩放时仅显示 `22px` 圆角吸附虚框；退出编辑态后所有编辑控件与子浮层同步归零恢复纯净桌面。
11. **[排版截断与等宽防抖]** Git 变更数、端口号、文件体积、美学评分与时间戳均渲染为 `SF Mono` + `tabular-nums`，数值位数变动时相邻元素零水平跳动；超长文本严格单行省略或限行截断，不撑破卡片边界。
12. **[沙箱微组件 Bento 与 11 项交互原语注入、壳清洗与单标题去重]** 沙箱 `iframe` 自动消费 19 项 `--sd-*` Token（`theme-tokens.schema.json` 100% 向后兼容零字段新增）、8 个 Bento 展示类（`.sd-bento-grid` / `.sd-bento-tile` / `.sd-hero-value` / `.sd-sub-label` / `.sd-accent-pill` / `.sd-status-dot` / `.sd-progress-track` / `.sd-progress-fill`）及 11 个交互与排版原语类（`.sd-btn` / `.sd-btn-primary` / `.sd-icon-btn` / `.sd-input` / `.sd-segmented` / `.sd-segmented-btn` / `.sd-segmented-btn--active` / `.sd-row` / `.sd-badge` / `.sd-divider` / `.sd-empty`）；全部 19 项沙箱类在计算样式中一律强制 `backdrop-filter: none; -webkit-backdrop-filter: none;`，严禁外加厚重纯色网页框，Dark / Light / `reducedTransparency: true` / `reducedMotion: true` 四态切换零滞后，常规对比度 ≥ 4.5:1、降透实面 ≥ 6:1，按钮与输入框具备清晰 `focus-visible` 环且 `.sd-input` 保持 `caret-color: var(--sd-accent)`；强制剥离冗余 `<!DOCTYPE>/<html>/<body>` 嵌套，禁止双重留白；当沙箱 HTML 内部自带标题/头部元素时宿主层自动隐藏外层重复 `eyebrow` 顶标，未自带标题时仍保留标准 `eyebrow`。
13. **[无障碍降级与零嵌套模糊]** `reducedTransparency: true` 时原生透明关闭且 DOM 全部 `backdrop-filter: none`，切为对齐 `OhMyMacTheme` 的 100% 不透明微染实面（Subtle Light `#F3F5F8` / Dark `#1B1D22`，Regular 与对话面板 Light `#FCFCFD` [`rgb(252, 252, 253)`] / Dark `#23262D` [`rgb(35, 38, 45)`]，Floating Pill Light `#FFFFFF` / Dark `#25282E`，含内衬气泡、实时思考与执行轨迹 `.sd-assistant-trace` 及其切换条/思考块/步号徽标/子日志、一键创意提案胶囊、确认卡、Rust 插件门禁卡与沙箱 11 项交互原语实面）且深/浅对比度 **≥ 6:1**；`reducedMotion: true` 时关闭一切缩放变换（含轨迹切换条、提案胶囊与沙箱按钮/行按压缩放）、端口呼吸、审校与对话工具脉冲、Live 态状态圆点脉冲、思考流式光标闪烁（静态无闪烁）、对话面板弹簧缩放及 AI 扫光动画，仅保留柔和边框与透明度变化及瞬时滚底；全 DOM 巡检确认任意玻璃卡片与对话面板内部子元素（含英雄内衬、行卡、微胶囊、Bento 瓷砖、沙箱 11 项交互原语、Rust 插件门禁按钮、消息气泡、`.sd-assistant-trace`、`.sd-trace-toggle`、`.sd-trace-step`、`.sd-trace-thinking`、`.sd-trace-tool`、`.sd-trace-log`、`.sd-tool-chip`、`.sd-assistant-proposal-chip`、`.sd-locked-confirm-card` 及嵌套 `.sd-glass-pill`）零嵌套 `backdrop-filter`。
14. **[4-4-4 黄金 Bento 构图与反锯齿对齐]** 默认 12×8 布局总占位严格 `<= 36` 格（`<= 38%` 覆盖率），左轨 `w-project-pods (0,0,4×3)` + `w-context-brief (0,3,4×2)` 齐平 `col 0..3`，右轨 `w-dev-ports (8,0,4×2)` + 双联方砖 `w-inbox-dock (8,2,2×2)` & `w-quick-note (10,2,2×2)` 齐平 `col 8..11`，彻底无 `col 8→9→10` 锯齿错位、无 1 格孤缝，中央焦点区 `col 4..7 × row 2..5` 保持 100% 净空。
15. **[五大组件与通用积木反单调富质感达标]** 在 `1440×900` 最小基准屏下核验：① `project_pods` 具备顶栏状态胶囊、首条 Spotlight 英雄卡（`30×30` 渐变蓝徽标 + `14px` 粗体 + 热度微条）与次级行且底部无大块空洞；② `dev_ports` 具备在线计数呼吸胶囊（柔和 `3200ms` 周期、峰值透明度 `0.35`）、大号等宽 `:5173`、柔和行卡、8 档框架差异化彩色微标签及复制地址 `1000ms` 翡翠绿对勾微确认；③ `context_brief` 具备来源微光胶囊、左侧 `2.5px` 渐变流光竖条（AI 聚焦更新时触发单次星云微光扫过，`reducedMotion: true` 禁用）、摘要下方紧凑上下文元信息行（`SF Mono tabular-nums` 更新时间与主线数微标）衔接底部常驻 2 列 Bento 主线芯片，消除 `4×2` 中段断层；④ `inbox_dock` 具备数量微标、`26×26` 分类彩色渐变徽标与两行信息，在 `2×2` 窄宽下零裁切、悬浮顺畅显示操作浮囊，且复制路径具备 `1000ms` 翡翠绿对勾微确认；⑤ `quick_note` 采用全出血去套框设计（豁免外层 `14px` 宿主内边距 `p-0`），`32px` 高暖金渐变顶带（`.sd-note-header-band`，水平内边距 `14px`，编辑模式下左侧适当留白避让左上角 `24px` 锁圆标）与暖色内衬正文区直接贴合外层 `22px` 圆角边缘，外层 `.sd-glass-card::before` 置 `z-index: 2` 确保 1px 镜面高光边不被全出血顶带遮盖，一键复制微钮触发 `1000ms` 翡翠绿对勾确认；⑥ `blocks` 具备 AI 靛蓝微染、图标标题、`metric` 柔光瓷砖、`progress` 流光进度条与 `horizontal` 等宽 Bento 网格。
16. **[五维 100 分美学评审门禁]** 确定性评分器（`LayoutAestheticEvaluator`）与多模态 `Vision Critic` 严格按 `25 / 20 / 20 / 20 / 15` 权重计算总分；默认 4-4-4 布局得分 `>= 90`；任何 `< 82` 分或命中 P0 缺陷的候选方案必须自动进入精修循环（最多 2 轮）且绝不侵犯已锁定锚点。
17. **[HUD / 编辑态分阶段审校反馈]** 触发生成或点击「AI 美化布局」后，顶层状态胶囊清晰依次展示「构思版式 → 离屏渲染可视化审校 → （如触发）评分与自动精修 → 验证通过评分提示」四阶段节点、确定性进度条与 `SF Mono tabular-nums` 评分微胶囊，终态停留 `2400ms` 后平滑淡出。
18. **[悬浮对话助手面板磨砂遮蔽、原生热区与空间视野]** `.sd-assistant-thread` 严格锚定于 `SmartPromptBar` 正上方 `10px` 居中，同宽 `max-width: 680px`、`max-height: min(44vh, 360px)` 且内部独立纵向滚动，桌面视口上方始终保留 ≥ 56% 净空视野让用户实时观察组件重排；启用 Web Frosted Occlusion Shield（Light `rgba(252,252,253,0.78)` / Dark `rgba(27,29,34,0.78)`，`backdrop-filter: blur(28px) saturate(185%)`，外圆角 `22px`，`text-shadow: none`），DOM 节点准确挂载 `data-hit-region="true"`、`data-hit-id="sd-assistant-thread"`、`data-corner-radius="22"`、`data-glass-style="regular"`；全面板内部所有气泡、`.sd-assistant-trace`、`.sd-trace-toggle`、`.sd-trace-step`、`.sd-trace-thinking`、`.sd-trace-tool`、`.sd-trace-log`、`.sd-tool-chip`、`.sd-assistant-proposal-chip`、`.sd-locked-confirm-card` 与按钮计算样式均满足 `backdrop-filter: none` 与 `box-shadow: none`。
19. **[对话消息层次、实时流式思考与执行轨迹、4 态工具步骤、一键创意提案胶囊、壁纸工具图标、撤销与锁定二次确认卡]** 紧凑顶栏含 `SparklesIcon 13px` + `AI 桌面助手`（`12px semibold`）+ 可选焦点微标及右侧 `24px` 高「新对话」「收起」胶囊；用户气泡右对齐（`max-width: 82%`，圆角 `12px`，强调色低透底 Light `0.12` / Dark `0.20`），助手气泡左对齐（`max-width: 92%`，圆角 `12px`，中性柔透底 Light `0.045` / Dark `0.06`，正文 `13px / 19px`）；**助手气泡内最终 Markdown 正文上方嵌入实时流式思考与执行轨迹 `.sd-assistant-trace`（衔接 `ADR-0012`，圆角 `10px`，严格零 `backdrop-filter` 与零 `box-shadow`）：执行中 `.sd-assistant-trace--live` 默认展开并展示脉冲状态点 + `正在思考与执行 · 第 N 步` + 左侧 `1px` 低透时间轴连接线 + `SF Mono tabular-nums` 两位数步号 `01`/`02` + 4 态状态指示 + 等宽耗时 + `8px` 圆角浅底思考区 `.sd-trace-thinking`（`11.5px / 17px --sd-text-secondary`，`max-height: 112px` 轻滚自动滚底 + 仅在运行中末步显示的流式光标 `.sd-trace-cursor`）+ 紧凑工具行 `.sd-trace-tool`（复用 4 态语义色、`ToolStepGlyph` 与 `data-tool-status`/`data-tool-name` 契约属性，且 Live 态 `design_rust_plugin_widget` 运行中同步呈现 Rust Forge 5 阶段文案与等宽计时器）+ 二级缩进子步骤日志 `.sd-trace-log`（`11px / 15px`）；完成后 `.sd-assistant-trace--settled` 持久保留轨迹不清空，顶部呈现 `24px` 高 `button[aria-expanded]` 折叠切换条 `.sd-trace-toggle`（`思考与执行过程 · N 步 · M 项操作 · X.Xs` + `▴`/`▾`），最新助手消息含 `steps` 时默认展开且 `.sd-trace-body` 封顶 `max-height: 180px` 内部轻滚绝不挤爆 `.sd-assistant-thread`，更早历史轮次默认收起可单击重展；仅含 `toolCalls` 不含 `steps` 时平滑回退至既有 `.sd-tool-chip-row`**（`running` 实时展开、`>= 2` 条 `completed` 默认收束为 `20px` 高可展开胶囊、`skipped_locked` 与 `failed` 警示项始终高可读外显且完整保留 `data-tool-status` 与壁纸 `ImageFileIcon`）；**助手气泡内一键创意提案胶囊容器 `.sd-assistant-proposals`（`flex-wrap: wrap; gap: 6px; margin-top: 8px;`）最多呈现 `3` 枚 `.sd-assistant-proposal-chip`（全圆角 `9999px`、高 `24px`、`padding: 0 10px`、`11.5px font-medium`、前置 `11×11px` sparkles 或 `+` 图标、强调色微透底 + `0.5px` 强调色描边、Hover 轻提亮），且一律强制 `backdrop-filter: none; -webkit-backdrop-filter: none; box-shadow: none;`，支持 `reducedTransparency` 实面降级（Light `#E2EFFF`/`#004EA9`、Dark `#1C426D`/`#B4DAFF`，对比度 ≥ 6.8:1）与 `reducedMotion` 零位移零缩放退化**；消息底栏 `.sd-assistant-msg-footer` 采用左右分布（`justify-content: space-between`），左放 `24px` 高「↩ 撤销此次调整」胶囊、右放美学评分徽章；存在 `pendingConfirmation` 时展示圆角 `10px` 暖琥珀 `.sd-locked-confirm-card`（Light `rgba(255,159,10,0.10)` / Dark `rgba(255,159,10,0.14)`，描边 `0.5px solid rgba(255,159,10,0.34)`），内含锁图标、涉锁组件名列表与对比度 ≥ 4.5:1 的「确认一并处理」「保持锁定」双胶囊按钮。
20. **[创造导向 SmartPromptBar、解耦收起槽位、桌面可点击闭环、权威 9 级 `Esc` 与对话无障碍降级]** `SmartPromptBar` 默认态展示以创造为核心导向的占位文案 **`告诉我你的需求：定制实用小组件、搭一套工作台，或调整桌面布局…`**，上方展示由桌面实时信号、工具链与现有组件空缺动态推导的恰好 **4 枚 `.sd-prompt-suggestion-chip`**（保持紧凑单行/换行胶囊尺寸 `height: 24px; padding: 3px 10px; border-radius: 9999px; 11.5px font-medium; max-width: 180px` 单行省略，与既有顶层胶囊磨砂遮蔽光学规范 `blur(28px) saturate(185%)`、`alpha = 0.76`、`text-shadow: none` 100% 一致），右键微调保留 `🎯 <组件名>` 锚定胶囊；`PromptBarSecondarySlot` 严格遵循 §5.5.6 解耦原则——执行中/审校中 `PromptStatusPill` 升级为可点击按钮（带 `展开 ▴` 指示），`PromptErrorBanner` 具备可点击 `×` 关闭钮且永不吞掉 `ExpandAssistantPill`（`对话 (N) ▴`，含待确认锁定卡时带琥珀提醒微标），Desktop 常态 `DesktopPlannerStatusOverlay` 可单击直接唤起 HUD 并展开对话流；`Esc` 严格按权威 **9 级顺序**（Level 0 IME/下拉框/原生模态窗 → 1 右键菜单 → 2 样式工坊 → 3 插件安全审查/参数浮层/背面翻转 → 4 历史抽屉 → 5 收起对话面板 → 6 退出桌面单卡微调条 → 7 退出编辑态 → 8 退出 HUD）分层收敛，原生绝不越权强吞且绝不误清空会话；`reducedTransparency: true` 下对话面板切为 Light `#FCFCFD`（`rgb(252, 252, 253)`）/ Dark `#23262D`（`rgb(35, 38, 45)`）实面且气泡、实时思考与执行轨迹（`.sd-assistant-trace` Light `#EDF0F4` / Dark `#1E2128`、`.sd-trace-thinking` Light `#FFFFFF` / Dark `#1B1D22`、`.sd-trace-toggle` Light `#E6EBF2` / Dark `#30333A`）、一键创意提案胶囊、确认卡、收起重展/待确认/错误胶囊与工具胶囊实面对比度全员 **≥ 6:1**、零 `backdrop-filter`（`tests/visual/constants.ts` 同步更新）；`reducedMotion: true` 下取消面板展开弹簧缩放、气泡与提案胶囊及轨迹切换条位移/按压缩放、Live 状态点脉冲、思考光标闪烁（静态常显）及 `running` 工具脉冲，仅保留 `120ms linear` 纯透明度淡入淡出与瞬时滚底。
21. **[Cursor-Reactive Specular Rim 与 `mock` 态极轻光学质感]** 悬停 `.sd-glass-card` 时通过 rAF 更新 `--sd-ptr-x / --sd-ptr-y` 并标注 `data-pointer-active="true"`，在 1px `::before` 镜面遮罩层叠加克制局部径向高光（`radial-gradient(220px circle at ...)`），`native` 与 `mock` 双模式通用且绝不破坏 `native` 桌面底层卡片零 Web 底色/模糊/阴影红线；`reducedMotion: true` 或 `reducedTransparency: true` 时全面禁用。仅在 `mock` 且 `reducedTransparency: false` 下叠加内联 SVG 微噪点（`fill-opacity <= 0.03`）及带 `tintColor` 的 Subtle 卡片外投影微色环境辉（常态 `color-mix(in srgb, var(--sd-widget-tint) 10%, transparent)`、悬停柔和加强）；`native` 态与 `reducedTransparency: true` 严格不生效。
22. **[Spotlight 无框融合 Smart Prompt Bar 焦点可辨性与零嵌套模糊]** `.sd-prompt-input` 失焦常态透明背景、透明 `1px` 边框与零阴影，直融外层 Floating Pill；聚焦时呈现极轻强调色柔井、细腻强调色微边框（`color-mix(in srgb, var(--sd-accent) 34%, transparent)`）与柔和 `inset` 内焦点微光，外层 `.sd-prompt-bar:focus-within` 升级为精致 `1.5px` 细光环 + 柔和强调光晕；DOM 计算样式核验 `.sd-prompt-input` 始终 `backdrop-filter: none`，且聚焦/失焦的 `borderColor` 与 `boxShadow` 明显不同、清晰可辨。
23. **[P2 活桌面错峰入场、统一复制确认与平滑进度缓动]** 仅 `data-render-surface="mock"` 模式下，桌面小组件初次入场按网格坐标应用 `min((x + y) * 24ms, 240ms)` 阶梯延迟；**`data-render-surface="native"` 真机模式与 `reducedMotion: true` 均严格禁用卡片入场错峰延迟（固定 `0ms`）**，杜绝原生 `NSGlassEffectView` 0ms 现身而文字晚 240ms 淡入的空玻璃闪帧；`dev_ports`（复制地址）、`inbox_dock`（复制路径）与 `quick_note`（复制便签）统一具备 `1000ms` 翡翠绿对勾微确认反馈；`.sd-heat-fill` 与 `.sd-block-progress-fill` 启用 `360ms cubic-bezier(0.22, 1, 0.36, 1)` 宽度缓动（`reducedMotion: true` 禁用）；`dev_ports` 端口呼吸点周期为 `3200ms`、峰值透明度 `0.35`（`reducedMotion: true` 停用呼吸）。
24. **[P2 macOS 原生 Force Touch Haptics 与 `OhMyMac` 原生设置/引导窗口统一]** 原生 Bridge 处理 `widget.setLocked` 与 `widget.updatePlacement` 成功时触发 `.alignment` 触控板微震，处理 `widget.archive`、`widget.restore`、`action.invoke` 及 AI 对话/美化布局成功时触发 `.generic` / `.levelChange` 微震（零新增协议字段；`reducedMotion: true` 或无头测试环境静默跳过）；原生设置窗口严格落地 §9 `OhMyMac` 统一视觉体系——`panel`（`#FCFCFD`/`#1B1D22`）统一画布、浮空内嵌天冰折射圆角同心侧边栏（`212pt` 宽、`12pt` 圆角、`8pt` 外内缩、`Capsule()` 选中态 `glassEffectID` 变形或回退 `sidebarSelection`、`7` 分页含 `Rust 插件` + 底部实时状态直跳诊断行）、`MacToolbar` `21pt semibold` 顶栏 + `scrollEdgeEffectStyle(.soft)`、`MacGroup` `18pt` 双镜面卡片、`GlassSurfaceCard` Hero 卡、`MacButtonStyle` 蓝宝石渐变胶囊与 `GlassSegmentedBar` 滑块分段栏，系统权限页 Hero 进度环与标题数字启用 `.contentTransition(.numericText())`；首次启动引导窗口（`560×500pt`）升级为 `macSheetSurface`（`26pt` 大圆角外壳 + 玻璃气泡 Hero 徽章 + `MacGroup` `18pt` 卡片 + 胶囊步骤条 + `MacButtonStyle` 胶囊按钮）。

---

## 9. 原生设置窗口与首次启动引导窗口（`OhMyMac` × Apple Liquid Glass 统一规范）

本节定义 SmartDesktop 全部 macOS 原生配置界面——**原生设置窗口（7 分页）** 与 **首次启动引导窗口（`560 × 500pt`）** 的视觉、几何、材质与交互规格，全面对齐 `OhMyMac` 统一液态玻璃视觉体系与 §0.1 `OhMyMacTheme` 自适应语义色板，作为 `smartdesktop-native-dev` 1:1 落地及 `smartdesktop-qa` 验收的单一事实源。

### 9.1 原生设置窗口框架与浮空天冰折射双栏架构（Settings Split Shell）

#### 9.1.1 窗口容器、统一底板与详情画布参数

| 规格项 | 精确值 / AppKit & SwiftUI 配置 | 说明 |
| :--- | :--- | :--- |
| **窗口尺寸与缩放** | 默认 **`780 × 600pt`**；最小 **`700 × 520pt`**；允许自由调整大小 | 记忆用户最近窗口尺寸；右侧滚动区内容在宽屏下建议以 `maxWidth: 700pt` 收束居中 |
| **窗口样式与标题栏** | `styleMask` 包含 `.titled`, `.closable`, `.miniaturizable`, `.resizable`, `.fullSizeContentView`；`titlebarAppearsTransparent = true`；`titleVisibility = .hidden`；`isMovableByWindowBackground = true` | 隐藏原生窗口标题文字，标题栏透明融入全高双栏内容区；支持拖拽顶栏与侧边栏空白区移动窗口 |
| **统一窗口底板 (`UnifiedAppBackdrop`)** | 整窗底层铺满 **`panel`**（Light **`#FCFCFD`** / Dark **`#1B1D22`**），`.ignoresSafeArea()` | 消除传统双栏硬分割线割裂感，让浮空内嵌天冰侧边栏自然悬停于统一 `panel` 底板之上 |
| **双栏布局与外内缩几何** | 左侧浮空侧边栏宽 **`212pt`**，外缘施加 **`8pt` 内缩**（`.padding([.leading, .vertical], 8)`），无硬纵向分割线；右侧详情画布占满剩余宽度（水平内边距 `22–26pt`，底部留白 `20pt`） | 严格复刻 `OhMyMac` `RootSplitView` 的浮空圆角同心侧边栏呼吸感，彻底替代贴边直切旧式边栏 |
| **交通灯安全留白** | 侧边栏内部顶部留白 **`30pt`**（含 `8pt` 外内缩合计距窗顶 **`38pt`**） | 精准避开窗口左上角关闭/最小化/缩放交通灯 |
| **右侧详情顶栏 (`MacToolbar` 风格) 与柔和滚边** | 顶栏高 **`64–70pt`**，左侧主标题 **`21pt semibold`**（`ink`，可于次行紧跟紧凑 `12pt regular` `detail` 一句话副标题），右侧通过弹性间距放置 `GlassBubbleButton`（高 `32pt`、`Capsule()`）快捷操作按钮；下方 `ScrollView` 在 macOS 26+ 必须挂载 **`.scrollEdgeEffectStyle(.soft, for: .all)`**（macOS < 26 优雅静默回退） | 清晰主次层次 + 滚动内容自然淡入顶栏底缘，无生硬截断硬线 |

#### 9.1.2 浮空内嵌天冰折射侧边栏（`212pt`，`12pt` 同心圆角，`8pt` 外内缩）

1. **侧边栏容器与天冰环境折射光层（`sidebarBackdrop`）**：
   - **容器形状**：macOS 26+ 使用 `ConcentricRectangle(corners: .concentric(minimum: .fixed(12)), isUniform: true)`；macOS < 26 回退 `RoundedRectangle(cornerRadius: 12, style: .continuous)`；
   - **基底与描边**：填充 **`sidebar`**（Light **`#E9F1FB`** / Dark **`#272C3A`**），外框描边 **`edge`**（`rgba(34,47,78,0.13)` L / `rgba(242,247,255,0.13)` D；macOS 26+ `1pt` 裁切描边 / 回退 `0.5pt` `strokeBorder`），悬浮微投影 `Color.black.opacity(dark ? 0.15 : 0.045), radius: 9, y: 4`；
   - **天冰环境玻璃折射层**（`!reduceTransparency` 时叠于基底之上并 `clipShape` 裁切，`allowsHitTesting(false)`）：
     - 径向靛蓝柔光：`Color.indigo.opacity(dark ? 0.20 : 0.12) → .clear`，`center: UnitPoint(x: 1, y: 0.69)`，`endRadius: 250`；
     - 径向天蓝柔光：`Color.blue.opacity(dark ? 0.33 : 0.24) → .clear`，`center: .bottomLeading`，`endRadius: 310`；
     - 柔和顶白折射圆：`460 × 460pt` 填充 `LinearGradient([.white.opacity(dark ? 0.04 : 0.36), .clear], top → center)`，置于 `(size.width + 18, size.height * 0.67 + 230)`；
     - 青色微染镜面光环：`456 × 456pt` 描边 `Color.white.opacity(dark ? 0.035 : 0.20)`（`1pt`）+ 填充 `Color.cyan.opacity(0.035)`，置于 `(size.width - 230, size.height * 0.57 + 228)`；
   - **`reducedTransparency == true`**：完全关闭上述天冰折射层，保留纯实底 `sidebar` + `edge` 描边，保障高对比度与零干扰。
2. **品牌微头**（位于 `30pt` 内部顶部安全留白下方，水平内边距 `10pt`，下边距 `12pt`）：
   - `24×24pt` 连续圆角（`6pt`）品牌玻璃徽标 + `14.5pt semibold`（`tracking(-0.35)`）`SmartDesktop` + 轻量 `10.5pt SF Mono` `detail` 版本号。
3. **分组导航列表与 `Capsule()` 液态玻璃选中态**（整组包裹于 `MacControlGroup` / macOS 26+ `GlassEffectContainer(spacing: 3)`）：
   - 水平内边距 `8pt`，单行最小高 **`34pt`**（水平内边距 `9pt`，图标与标题间距 `8pt`），全胶囊热区 `.contentShape(Capsule())`；
   - **主分组 6 项** + `0.75pt` `line` 细分割线（上下外边距 `8pt`，左右内缩 `8pt`）+ **高级分组 1 项（共 7 分页）**；
   - **视觉与选中变形规范**：
     - **未选中常态**：图标 `15pt medium` **`detail`**（`#4C5667` / `#C0C8D6`），文字 `13pt medium` **`ink`**（`#171A21` / `#F1F4FA`），Hover 填充 **`line`**（`Capsule()`）；
     - **激活选中态**：图标切换 **`accentBlue`**（`#005BC6` / `#80BEFF`），文字切换 **`sidebarLabel`**（`#004EA9` / `#B4DAFF`）`13pt semibold`；
       - **macOS 26+（`!reduceTransparency`）**：`.glassEffect(.regular.interactive(!reduceMotion), in: Capsule())` + `.glassEffectID("sidebar-active", in: sidebarNamespace)` 实现跨行液态玻璃胶囊变形滑动；
       - **macOS < 26 或 `reduceTransparency == true`**：背景填充 **`sidebarSelection.opacity(dark ? 0.40 : 0.75)`**（`#C3DDFF` L / `#2362A5` D）`in: Capsule()`，配合 `matchedGeometryEffect(id: "sidebar-active", in: sidebarNamespace)` 实现丝滑胶囊滑移（实测对比度 L **6.00:1** / D **7.12:1**）；
       - **`reducedMotion == true`**：禁用弹簧滑移与玻璃变形，统一切为 `120ms linear` 纯透明度过渡；
   - **行右侧语义徽章 / 状态圆点**：
     - `系统权限` 未授权数 `> 0` 时渲染全胶囊数字徽章（高 `18pt`、`padding(.horizontal, 6)`、`10.5pt SF Mono semibold tabular-nums`；含缺失必需权限时 `destructiveButton` `#BE2D32` 底 + `#FFFFFF` 字，仅可选待授权时 `brewAmber` 底衬，计数 `== 0` 时隐藏）；
     - `AI 模型` / `Rust 插件` 可选呈现 `6×6pt` 语义状态圆点（`safeEmerald` 就绪 / `brewAmber` 待配置）。
4. **侧边栏底部实时状态直达行（Footer Live Status Row）**：
   - 紧贴侧边栏底部（位于弹性 `Spacer(minLength: 10)` 下方，`padding(.bottom, 10)`，高度 `34pt`，水平内边距 `10pt`，Hover 填充 `line` `in: Capsule()`）；
   - 结构：左侧 **`7×7pt`** 实时感知运行圆点（`safeEmerald` 正常 / `brewAmber` 部分受限 / `detail` 已暂停）+ 柔光外环（`dotColor.opacity(0.14)` 扩出 `3pt`）+ `10pt` 间距 + `12pt medium` `ink` 状态摘要（如 `本地感知运行中` / `部分权限受限`）+ 右侧弹性占位 + `9pt` `chevron.right`（`detail`）；
   - 交互：**单击直接刷新健康快照并跳转至 `开发者诊断`（`Diagnostics`）分页**，提供与 `OhMyMac` 同款的「一瞥知健康、一点入诊断」操作闭环。

#### 9.1.3 七大分页导航清单与色标定义

| 分组 | 序号 | 分页标题 | SF Symbol | 语义主色 / 玻璃微染 | 顶栏一句话副标题 | 顶栏右侧 `GlassBubbleButton`（`32pt`） |
| :--- | :---: | :--- | :--- | :--- | :--- | :--- |
| **主分组** | 1 | `通用` | `gearshape.fill` | `accentBlue` `#005BC6 / #80BEFF` | 工作区目录、默认编辑器、启动隐私与多显示器 | 「重新打开引导」（`sparkles`） |
| **主分组** | 2 | `本地感知` | `dot.radiowaves.left.and.right` | `safeEmerald` `#087344 / #6DE6AC` | 控制本地只读信号采集与可选自动化联动 | 「立即刷新」（`arrow.clockwise`） |
| **主分组** | 3 | `系统权限` | `hand.raised.fill` | `accentBlue` `#005BC6 / #80BEFF`（带未授权数字胶囊徽章） | 提前完成授权，避免运行中反复弹出系统确认框 | 「重新检测」（`arrow.clockwise`） |
| **主分组** | 4 | `AI 模型` | `sparkles` | `caskViolet` `#7541BC / #CBACFF`（带配置状态圆点） | 配置路由策略、订阅 CLI、本地模型、记忆与云端密钥 | 「检测通道」（`bolt.horizontal`） |
| **主分组** | 5 | `Rust 插件` | `hammer.fill` | `brewAmber` `#935000 / #FFC477`（橙铜微染 `#F97316`） | 本机 Rust 工具链状态、AI 插件授权策略与已安装原生采集插件 | 「扫描插件」（`arrow.clockwise`） |
| **主分组** | 6 | `外观与状态` | `circle.lefthalf.filled` | `storeIndigo` `#525BCA / #AEB1FF` | 实时预览 Liquid Glass 效果、AI 智能壁纸与系统主题状态 | 「刷新状态」（`arrow.clockwise`） |
| *— 分割线 —* | — | — | — | — | — | — |
| **高级分组** | 7 | `开发者诊断` | `waveform.path.ecg` | `brewAmber` `#935000 / #FFC477` | 采集器在线率、Bridge 通信、LLM 调用与审校日志 | 「复制脱敏摘要」（`doc.on.doc`） |

---

### 9.2 `OhMyMac` 原生材质分层与核心控件原语规范

> **单层模糊与光学层次铁律**：原生设置/引导窗口内仅允许**浮空侧边栏折射层**、**`MacGroup` 卡片外层 `.ultraThinMaterial`**、**顶栏/独立 `GlassBubbleButton`** 与 **`GlassSegmentedBar` 外槽**应用系统级玻璃材质；卡片内部所有行项、状态胶囊、键帽、输入框、内嵌提示条与按钮**严禁叠加 `.glassEffect` 或二次高半径模糊**，仅使用双层镜面描边、半透明白纱与 `MacRule` 细线构筑通透层次。

#### 9.2.1 `MacGroup` 18pt 双镜面分组卡片（核心内容容器）

| 规格项 | 正常透明态（`reducedTransparency == false`） | 降透明态（`reducedTransparency == true`） |
| :--- | :--- | :--- |
| **几何与内距** | `RoundedRectangle(cornerRadius: 18, style: .continuous)`；默认水平内边距 **`17pt`**（紧凑表格式列表可采用 `14–17pt`） | 同左（`18pt` 连续圆角） |
| **表面材质填充** | 双层叠底：底层 `.ultraThinMaterial` + 顶层白色薄纱 **Light `Color.white.opacity(0.58)` / Dark `Color.white.opacity(0.035)`** | 100% 不透明 **`paper`**（Light **`#FFFFFF`** / Dark **`#25282E`**），关闭 `.ultraThinMaterial` |
| **双层镜面描边（Double Specular Rim）** | 1. **外缘描边（`0.75pt`）**：垂直渐变 — Dark `[white@0.22 → white@0.07]` / Light `[black@0.06 → black@0.11]`；<br>2. **内缩高光边（`shape.inset(by: 0.75)`，`0.75pt`）**：垂直渐变 — Dark `[white@0.10 → clear]` / Light `[white@0.90 → white@0.18]`；<br>全层 `.allowsHitTesting(false)` | 单层高对比实描边：**`edge`**（Light `rgba(34,47,78,0.13)` / Dark `rgba(242,247,255,0.13)`），线宽 **`0.8pt`** |
| **内部行间分割线 (`MacRule`)** | `Rectangle().fill(line).frame(height: 0.75)`（`adaptive(0x24314B, 0xE4EEFF) @ 0.105`），按行有无图标自动对齐文字起点 | 同色阶增强对比度（`edge` `0.13–0.16`），`height: 0.75` |

#### 9.2.2 `GlassSurfaceCard` Hero 卡片与 `44×44pt` 微染玻璃气泡图标瓦片

- **容器几何**：圆角 **`16–18pt`**（`.continuous`），内边距 **`16pt`**，用于各分页顶部 Hero 概览卡（`通用` 品牌状态卡、`系统权限` 就绪度 Hero 卡、`AI 模型` 通道健康卡、`外观与状态` 预览壳）；
- **表面配方**（`reducedTransparency == false`）：
  - 柔白半透明填充：Light `white@0.68`（高亮 `0.86`）/ Dark `white@0.058`（高亮 `0.095`），叠加可选语义微染层 `tint.opacity(highlighted ? 0.15 : 0.065)`；
  - 描边：`0.75pt`（高亮 `1.0pt` 语义着色 `tint@0.40 L / 0.48 D`），柔和阴影 `black@0.05 L / 0.18 D, radius: 6, y: 2`；
  - `reducedTransparency == true`：切换不透明 `paper` + `0.8pt` `edge` 描边、零投影；
- **`44×44pt` 微染玻璃气泡图标瓦片**：`RoundedRectangle(cornerRadius: 12, style: .continuous)` 包裹 `20–22pt semibold` 语义色或纯白 SF Symbol，应用 `ohMyMacGlassBubble(tint: sectionTint, isSelected: false, isInteractive: false, in: RoundedRectangle(cornerRadius: 12, style: .continuous))`（Light `white@0.66` + `tint@0.07` / Dark `white@0.075` + `tint@0.10` + 顶部 `0.7pt` 白渐变镜面边 + macOS 26+ `.glassEffect`），替代沉重纯实色方块的塑料感。

#### 9.2.3 `MacButtonStyle` 胶囊按钮体系与 `GlassBubbleButton`

| 按钮变体 | 尺寸与字阶 | 表面、描边与投影配方 | 降透明 / 禁用 / 失活态 |
| :--- | :--- | :--- | :--- |
| **`MacButtonStyle(.primary)`**<br>（主操作蓝宝石胶囊） | 高 **`34pt`**，水平内边距 **`16pt`**，`13pt semibold` `#FFFFFF`，`Capsule()` | 垂直蓝宝石渐变 `[primaryButton@0.92 → primaryButton]`（Light **`#0064D9`** / Dark **`#0066DE`**）+ **`0.75pt` `white@0.28` 内描边** + 彩色柔辉阴影 `primaryButton.opacity(active ? 0.30 : 0.14), radius: 7, y: 3` | 禁用 `opacity: 0.45`；窗口非激活 `opacity: 0.88`；降透明去渐变/去辉光，Light 可切 `#0052B4` 达 **7.27:1** |
| **`MacButtonStyle(.destructive)`**<br>（危险操作胶囊） | 高 **`34pt`**，水平内边距 **`16pt`**，`13pt semibold` `#FFFFFF`，`Capsule()` | 同上结构，主色替换 **`destructiveButton`**（**`#BE2D32`**，配白字 **5.82:1**） | 同上 |
| **`MacButtonStyle(.secondary)`**<br>（次级磨砂胶囊） | 高 **`32pt`**，水平内边距 **`14pt`**，`12.5pt medium` `ink`，`Capsule()` | `.ultraThinMaterial` + `paper.opacity(0.72)` 叠底 + **`0.85pt` `edge` 描边** + `black@0.05, radius: 4, y: 1.5` 轻影 | `reduceTransparency` → 100% 不透明 `paper` + `0.85pt` `edge` 描边；禁用 `opacity: 0.45` |
| **Compact 紧凑变体**<br>（行内主 / 次级操作） | 高 **`24pt`**，水平内边距 **`10–11pt`**，`11.5pt semibold/medium`，`Capsule()` | 完整继承 `.primary`（蓝宝石渐变 + `0.75pt` 白内边，柔和收敛阴影 `radius: 4, y: 1.5`）或 `.secondary`（`paper@0.72` + `0.8pt` `edge`，卡片内零二次模糊） | 同步降透明实面，严格禁止在 `MacGroup` 行内叠加 `.ultraThinMaterial` 二次模糊 |
| **`GlassBubbleButton`**<br>（顶栏右侧玻璃气泡按钮） | 高 **`32pt`**，文字款水平内边距 **`12pt`** / 纯图标宽 **`32pt`**，`12.5pt semibold`，`Capsule()` | 应用 `ohMyMacGlassBubble`（白纱 + 可选微染 + macOS 26+ `.glassEffect(.regular.interactive)` + `0.7–0.9pt` 顶亮白渐变边），支持 Hover 态提亮与 `isSpinning` 刷新旋转（`reducedMotion` 禁旋转） | `reduceTransparency` 切为不透明 `paper` + `edge` 描边 |
| **`MacButtonStyle(.link)` / `.quiet`** | `28pt` 高，`12.5pt medium` | `.link` 前景 **`accentBlue`**（`#005BC6` / `#80BEFF`）；`.quiet` 前景 **`detail`** | 禁用 `opacity: 0.45` |

#### 9.2.4 `GlassSegmentedBar` 胶囊分段选择器（滑动白胶囊滑块）

用于替代生硬系统直角分段控件，核心应用于 **AI 模型分页（本地协议 `Ollama / OpenAI 兼容` 与首选订阅 CLI 切换）** 及 **开发者诊断分页（`总览与审校` / `通信与路由` / `排版决策` 三段筛选）**：

- **外槽容器**：`HStack(spacing: 3)` + `.padding(3)` + `ohMyMacGlassBubble(isSelected: false, isInteractive: false, in: Capsule())`（`reducedTransparency` 时切为不透明 `field` `#EDF0F4` / `#30333A` + `0.8pt` `edge` 描边）；
- **单选项几何**：高 **`26pt`**，水平内边距 `compact ? 9 : 11pt`，`12pt`（选中 `semibold` `ink`，未选中 `medium` `detail`），可选前置 `11pt semibold` SF Symbol（间距 `4pt`）；
- **滑动激活胶囊滑块**：选中项渲染 `Capsule()` 填充 **Light `white@0.95` / Dark `white@0.18`**（`reducedTransparency` 切为 `paper` `#FFFFFF` / `#3B3F4A`）+ `0.65pt` 白高光边（`white@0.80` L / `white@0.24` D）+ 轻影 `black@0.08, radius: 3, y: 1`，挂载 **`.matchedGeometryEffect(id: "glass-segment-pill", in: pillNamespace)`**，切换动画采用 `.snappy(duration: 0.24, extraBounce: 0.04)`（`reducedMotion: true` 禁用弹性滑移，切为瞬时或 `120ms linear`）。

#### 9.2.5 行项、物理键帽与五档语义状态胶囊（`OhMyMacTheme` 色阶统一）

1. **标准分组行（`SettingsRow`）与分组标题（`MacSectionTitle`）**：
   - 分组小节头位于 `MacGroup` 上方 `8pt`、左侧内缩 `4pt`，`14pt semibold` `ink`（`.accessibilityAddTraits(.isHeader)`），可选右侧计数或 `MacButtonStyle(.link)` 快捷操作；
   - 行高最小 **`46pt`**（单行 `40pt`），左侧可选 `26×26pt`（圆角 `7pt`）微染图标瓦片或 Apple 渐变方标，主标题 `13pt medium` `ink`，副标题 `11.5pt regular` `detail`，右侧右对齐控件（`.toggleStyle(.switch).controlSize(.small)`、`StatusPillBadge`、Compact 胶囊钮或 `Picker`）；行间使用 **`MacRule`**（`0.75pt` `line`）。
2. **快捷键物理质感键帽（`HotKeyKeycapView`）**：
   - 保持 `24pt` 高、`6pt` 连续圆角、`5pt` 键帽间距；Light 纵向渐变 `#FFFFFF → #EDF0F4` + `0.75pt` `edge` 描边 + `1pt` 物理底影 + `ink` 字符；Dark 纵向渐变 `white@0.13 → white@0.06` + `0.75pt` `white@0.18` 描边 + `1pt` 深影 + `ink` 字符；`reducedTransparency` 去渐变切为实底 `field` + `1pt` 边框。
3. **五档统一语义状态胶囊（`StatusPillBadge`）**（高 `20pt`、`padding(.horizontal, 8)`、`Capsule()`、`6×6pt` 圆点 + `11pt medium` `SF Mono tabular-nums`，零 `backdrop-filter`）：

   | 状态档位 | Light（底 / `0.5pt` 描边 / 圆点 / 文字） | Dark（底 / `0.5pt` 描边 / 圆点 / 文字） | `reducedTransparency: true`（Light 底·字 / Dark 底·字） |
   | :--- | :--- | :--- | :--- |
   | **`已授权 / 在线`**（`safeEmerald`） | `rgba(8,115,68,0.12)` / `rgba(8,115,68,0.26)` / `#087344` / `#065C36` | `rgba(109,230,172,0.15)` / `rgba(109,230,172,0.34)` / `#6DE6AC` / `#9BF2C7` | `#DCF4E7`·`#065C36` / `#1A3429`·`#9BF2C7` |
   | **`待授权 / 警告`**（`brewAmber`） | `rgba(147,80,0,0.12)` / `rgba(147,80,0,0.26)` / `#935000` / `#7A4200` | `rgba(255,196,119,0.16)` / `rgba(255,196,119,0.36)` / `#FFC477` / `#FFDAA3` | `#FBEED8`·`#7A4200` / `#382C1B`·`#FFDAA3` |
   | **`已拒绝 / 异常`**（`dangerCoral`） | `rgba(189,40,41,0.11)` / `rgba(189,40,41,0.26)` / `#BD2829` / `#9E1D1E` | `rgba(255,147,139,0.16)` / `rgba(255,147,139,0.36)` / `#FF938B` / `#FFB8B3` | `#FCE2E2`·`#9E1D1E` / `#3D2123`·`#FFB8B3` |
   | **`未运行 / 中性`**（`detail`） | `rgba(76,86,103,0.11)` / `rgba(34,47,78,0.20)` / `#4C5667` / `#384152` | `rgba(192,200,214,0.15)` / `rgba(242,247,255,0.26)` / `#C0C8D6` / `#D8E0EC` | `#E8ECF2`·`#2C3544` / `#2E323C`·`#D8E0EC` |
   | **`未安装 / 淡灰`** | `rgba(76,86,103,0.07)` / `rgba(34,47,78,0.15)` / 无点 / `#4C5667` | `rgba(192,200,214,0.08)` / `rgba(242,247,255,0.16)` / 无点 / `#A5B0C2` | `#EFF2F6`·`#4C5667` / `#262930`·`#B0BAC9` |

---

### 9.3 七大分页详细视觉与交互布局规范

所有分页内容统一置于 `panel`（`#FCFCFD` / `#1B1D22`）画布之上，分组间距 `16pt`，统一消费 `MacGroup`（`18pt` 双镜面卡片）、`GlassSurfaceCard` Hero 卡片、`MacButtonStyle` 胶囊按钮、`GlassSegmentedBar` 分段栏与 `MacRule`（`0.75pt` `line`）细线：

#### 9.3.1 分页 1：`通用`（General）
1. **顶部 Hero 品牌状态卡**（`GlassSurfaceCard`，圆角 `18pt`，微染 `accentBlue`）：左侧 `44×44pt` 微染玻璃气泡品牌图标瓦片 + 中部 `15pt semibold` `SmartDesktop`、`StatusPillBadge` 实时状态胶囊与 `11.5pt` `detail` 版本/工作区摘要 + 右侧 `MacButtonStyle(.secondary)`「重新打开引导」胶囊钮；
2. **授权工作区目录（`MacGroup`）**：右上「添加目录…」`Compact Primary` 蓝宝石胶囊钮；目录行配文件夹图标、目录名、`~/` 等宽路径与悬浮显式移除按钮；空态提供居中蓝色文件夹图标 + 说明 + `MacButtonStyle(.primary)`「选择工作区目录…」主按钮；
3. **效率与快捷唤起（`MacGroup`）**：默认编辑器 `Picker` + `MacRule` + HUD 全局快捷键 `HotKeyKeycapView`；
4. **启动与隐私控制（`MacGroup`）**：登录时自动启动开关 + `MacRule` + 一键静默隐身 `HotKeyKeycapView` + `MacRule` + 屏幕镜像自动静默隐身开关；
5. **多显示器布局（`MacGroup`）** & **软件更新分区（`MacGroup`）**：桌面画布显示器选择、HUD 跟随鼠标开关与版本更新检查操作（主更新操作采用 `MacButtonStyle(.primary)`，检查按钮采用 `MacButtonStyle(.secondary)`）。

#### 9.3.2 分页 2：`本地感知`（Local Perception）
1. **感知总状态 Hero 条**（`GlassSurfaceCard`，微染 `safeEmerald`）：`44×44pt` 翡翠绿玻璃气泡图标 + 「本地信号感知已开启（X / 6 项启用）」+ 右侧 `StatusPillBadge`（`N 项在线`）；
2. **核心本地感知（`MacGroup`）**：`项目与 Git`、`本地端口`、`下载与截图`、`活跃应用` 4 项开关，行间 `MacRule`；
3. **可选自动化联动（`MacGroup`）**：`iTerm2`、`Chrome` 2 项开关（附「需自动化权限」微标签）；当任一开启且未授权时底部嵌入 `10pt` 圆角柔蓝内衬提示条（`selection` 柔底，零模糊）+ `MacButtonStyle(.link)`「前往系统权限 ›」。

#### 9.3.3 分页 3：`系统权限`（System Permissions）
> **被动静默检测铁律 & 窗口重激活自动无感刷新机制保持不变**：进入本页或点击「重新检测」严禁弹出任何系统确认框；仅用户主动点击对应授权按钮或「一键引导授权」时单步触发；订阅 `didBecomeActiveNotification` / `didBecomeKeyNotification` 经 `300ms` 防抖自动静默刷新。

1. **顶部「权限就绪度 Hero 卡」**（`GlassSurfaceCard`，圆角 `18pt`，微染 `accentBlue`）：左侧 `54×54pt` 环形进度条（槽底 `line`，弧线 `safeEmerald` / `accentBlue` / `brewAmber`，环心 `13pt SF Mono semibold tabular-nums` `X/Y` + **`.contentTransition(.numericText())`**）+ 中部 `15pt semibold`「已就绪 X / Y 项」（同步 `.contentTransition(.numericText())`）+ 副标题 + 右侧 **`MacButtonStyle(.primary)`「一键引导授权」** 与 **`MacButtonStyle(.secondary)`「重新检测」** 胶囊按钮；
2. **核心自动化权限（`MacGroup`）**：`辅助功能（必需）` 与 `屏幕录制（可选）`，右侧 `StatusPillBadge` + Compact 胶囊授权钮；
3. **应用自动化联动（`MacGroup`）**：`iTerm2`、`Google Chrome`、`访达`、`系统事件` 4 行，完整支持五态胶囊（`已授权` / `待授权` / `已拒绝` / `未运行` / `未安装`）与对应智能胶囊按钮；
4. **文件与目录免弹窗（`MacGroup`）**：首行 `完全磁盘访问权限`（未授权时展开 3 步编号指引条，圆角 `10pt`，`selection` 低透柔底，零模糊）+ `MacRule` + `下载 / 桌面 / 文稿` 3 项（FDA 就绪时自动显示「已覆盖」，否则仅用户显式点击「请求访问」触发 TCC）；
5. **隐私承诺底栏（`MacGroup`）**：翡翠盾牌图标 + 本机只读黑名单过滤承诺 + `MacButtonStyle(.link)`「添加工作区 ›」。

#### 9.3.4 分页 4：`AI 模型`（AI Models）
1. **2×2 智能路由模式卡片**（2 列 `LazyVGrid`，间距 `10pt`）：每卡圆角 `16pt`（对齐 `GlassSurfaceCard`），选中态呈现 **`1.5pt` `accentBlue` 描边** + `selection` 柔蓝微底 + 右上角 `accentBlue` 实心对勾；
2. **实时通道健康卡**（`GlassSurfaceCard`，微染 `caskViolet`）：当前活跃通道、模型与延迟（`SF Mono tabular-nums`）+ 右侧 `MacButtonStyle(.secondary)`「测试连接」（检测中内嵌 `ProgressView().controlSize(.small)`）；
3. **订阅 CLI 配置（`MacGroup`）**：首选 CLI 升级采用 **`GlassSegmentedBar`**（滑动内白胶囊滑块）+ 自动探测路径状态行 + `DisclosureGroup` 折叠自定义路径区；
4. **本地离线模型（`MacGroup`）**：协议切换（`Ollama` / `OpenAI 兼容`）升级采用 **`GlassSegmentedBar`**（滑动内白胶囊滑块）+ Endpoint/模型输入行 + 可点选流式模型胶囊标签栏（选中态 `accentBlue` 描边 + `selection` 底衬）；
5. **AI 个人记忆卡片（`MacGroup`）** & **云端 API Keychain 安全卡片（`MacGroup`）**：`SecureField` + 模型选择 + `MacButtonStyle(.primary)`「保存」/ `MacButtonStyle(.secondary)`「清除」胶囊按钮。

#### 9.3.5 分页 5：`Rust 插件`（Rust Plugins — 新增纳入规范的 7 分页标准页）
> 顶栏右侧常驻 `GlassBubbleButton`「扫描插件」（`arrow.clockwise`，扫描中支持旋转动画，`reducedMotion` 禁用）。

1. **本机 Rust 工具链状态卡（`MacGroup`）**：
   - 首行：`hammer.fill` 橙铜微染图标 + 标题「Rust 工具链已就绪 / 未检测到 Rust 编译器（rustc）」+ `StatusPillBadge`（`已就绪` 绿 / `未安装` 琥珀）；
   - 已就绪态：`MacRule` + `rustc` / `cargo` 等宽版本与 `~/` 路径双行（`MacInfoRow` 技术字体对齐）；
   - 缺失态：`MacRule` + 无侵入安装说明 + `field` 柔底圆角 `10pt` 等宽命令块 + Compact 次级胶囊「复制安装命令」（复制成功切换 `safeEmerald` 对勾「已复制命令」）；
2. **安全与授权策略（`MacGroup`）**：
   - 「自动批准并运行 AI 编译的 Rust 插件」+ `brewAmber`「开发者选项」微标签 + 默认关闭安全边界说明 + `.toggleStyle(.switch)`；
3. **已安装 Rust 插件列表（`MacGroup`）**：
   - 区块头右侧配备「扫描本地插件」与「打开插件目录」`MacButtonStyle(.link)` / Compact 次级胶囊；
   - 插件行：插件名称 + 来源/构建方式微胶囊（`AI 编译` / `本地插件`、`rustc` / `cargo`）+ 权限胶囊行（`系统指标` / `只读文件` / `仅回环网络` / `只读诊断子进程`）+ `StatusPillBadge`（`待批准` / `运行中` / `已停用` / `编译失败` / `运行异常`）+ 右侧操作胶囊组（待批准项主按钮采用 Compact **`MacButtonStyle(.primary)`**「批准并运行」，启停采用 Compact 次级胶囊，移除采用 `dangerCoral` 语义胶囊）；
   - 空态：居中 `hammer.fill` 微染玻璃气泡瓦片 + 说明文案。

#### 9.3.6 分页 6：`外观与状态`（Appearance & Status）
1. **实时 Apple Liquid Glass 迷你桌面壁纸预览 Hero 卡**（独立圆角 **`18pt`**，高 `168pt`，双镜面描边裁切）：动态微缩壁纸 + 4-4-4 微缩玻璃小组件群 + 左下角 `SF Mono tabular-nums` 实时主题角标；
2. **AI 智能壁纸搭配（`MacGroup`）**：自动生图替换壁纸开关 + 条件回滚行（`MacButtonStyle(.secondary)`「恢复上一张」）；
3. **实时系统联动状态（`MacGroup`）**：外观模式、壁纸色调与亮度可视化条（`110×6pt` 胶囊渐变槽 + 指示点 + `SF Mono` 数值）、系统强调色圆形色块 + Hex、窗口模式 `StatusPillBadge`、无障碍双状态微胶囊。

#### 9.3.7 分页 7：`开发者诊断`（Developer Diagnostics）
> 顶栏右侧常驻 `GlassBubbleButton`「复制脱敏摘要」（`doc.on.doc`，复制成功提示「已复制」`1500ms`）。

1. **顶部 4 枚 Bento KPI 指标卡**（4 列等宽 `LazyVGrid`，间距 `10pt`，`GlassSurfaceCard` 圆角 `16pt`，高 `80–86pt` 对齐 `OhMyMacTheme.metricCardHeight`）：采集器在线数（`safeEmerald`）、Bridge 通信数（`accentBlue`）、LLM 调用数（`caskViolet`）、最新审校得分（`>= 82` `safeEmerald` / `< 82` `brewAmber`），大数字采用 `22pt semibold SF Mono tabular-nums`；
2. **日志分类筛选栏**：升级为通栏/左对齐 **`GlassSegmentedBar`**（滑动内白胶囊滑块），固定 3 项 **`总览与审校`** / **`通信与路由`** / **`排版决策`**；
3. **等宽诊断日志卡片（`MacGroup`）**：最小高 `260pt`，时间戳 `HH:mm:ss.SSS`（`SF Mono tabular-nums`）+ 分类等宽徽章（`CRITIC` / `BRIDGE` / `LLM` / `LAYOUT`）+ 摘要 + 耗时/得分，行间 `MacRule`。

---

### 9.4 首次启动引导窗口（`OnboardingWindow`，`560 × 500pt`，`macSheetSurface` 升级）

将首次启动三步引导向导从基础 `.ultraThinMaterial` 全面升级为与 `OhMyMac` 弹窗表单一脉相承的 **`macSheetSurface` 液态玻璃引导壳**：

| 视觉模块 | 精确几何、材质与配色规格 |
| :--- | :--- |
| **窗口与外壳 (`macSheetSurface`)** | 固定内容尺寸 **`560 × 500pt`**，透明融合标题栏；整体外壳采用 `RoundedRectangle(cornerRadius: 26, style: .continuous)`（`26pt` 大圆角，`presentationCornerRadius(26)`）+ 基底 **`panel`**（Light **`#FCFCFD`** / Dark **`#1B1D22`**）+ 全局正文色 **`ink`**（`#171A21` / `#F1F4FA`）+ `13pt` 基准字号，外内边距 **`24pt`** |
| **顶部胶囊步骤指示与 Hero 徽章** | · **胶囊步骤指示条**：左侧 3 枚步骤指示单元横向排列（间距 `6pt`）——**当前步为拉长蓝宝石胶囊**（宽 `22pt` × 高 `6pt`，`accentBlue`）、已完成步为 `6×6pt` `safeEmerald` 圆点、未到达步为 `6×6pt` `line` 柔点；右侧配 `SF Mono tabular-nums` 步数胶囊（如 `1 / 3`，高 `20pt`，`padding(.horizontal, 8)`，`soft` 底 + `detail` 字）；<br>· **步骤 Hero 头部**：左侧 **`44×44pt` 微染玻璃气泡图标瓦片**（圆角 `12pt`，`ohMyMacGlassBubble`：第 1 步工作区 `folder.fill` 配 `accentBlue`、第 2 步 AI 通道 `sparkles` 配 `caskViolet`、第 3 步隐私感知 `checkmark.shield.fill` 配 `safeEmerald`）+ `12pt` 间距 + 纵向双行（`20pt semibold` `ink` 主标题 + `12.5pt regular` `detail` 一句话副标题） |
| **步骤内容区（`MacGroup` `18pt` 卡片）** | 中部滚动内容区（macOS 26+ 启用 `.scrollEdgeEffectStyle(.soft, for: .all)`）将三步表单全部收纳于 **`MacGroup`（`18pt` 双镜面圆角卡片，行间 `MacRule` `0.75pt` `line`）**：<br>· Step 1（工作区与编辑器）：工作区目录列表 + Compact 蓝宝石「添加目录…」按钮 + 默认编辑器行；<br>· Step 2（AI 通道探测）：本机 CLI / 本地模型探测结果行 + `StatusPillBadge` + Compact 次级「重新探测」钮；<br>· Step 3（本地感知与隐私）：核心采集开关行 + 本机只读黑名单过滤承诺条 |
| **底部操作栏（`MacButtonStyle`）** | 顶置 `MacRule` 细线（上方留白 `12pt`），左右分布：<br>· 左侧：「上一步」使用 **`MacButtonStyle(.secondary)`**（`32pt` 磨砂胶囊；第 1 步隐藏或展示「跳过」`MacButtonStyle(.quiet)`）；<br>· 右侧：「下一步」/ 末步「开始使用 SmartDesktop」使用 **`MacButtonStyle(.primary)`**（`34pt` 蓝宝石垂直渐变主胶囊 + `0.75pt` 白内边 + 彩色柔辉影） |
| **无障碍降级** | `reducedTransparency: true` 时全部 `MacGroup` 切为不透明 `paper` + `0.8pt` `edge` 描边、图标瓦片关闭透明与阴影；`reducedMotion: true` 时步骤切换与胶囊进度条禁用弹簧位移，改为 `120ms linear` 淡入淡出 |

---

### 9.5 原生设置与引导窗口暗/亮色与无障碍降级纪律

1. **排版与等宽数字防抖**：全窗口界面正文采用原生 SF Pro；版本号、工作区路径、权限就绪计数（`X/Y`）、响应延迟、壁纸亮度、Hex 色值、美学得分与诊断时间戳强制启用 `SF Mono` + `tabular-nums`（`.monospacedDigit()`），确保后台实时刷新时零水平跳动。
2. **对比度硬门禁**：暗色与亮色模式下，正文（`ink`）、副标题（`detail`）、蓝宝石主按钮白字（`>= 5.31:1`）、侧边栏激活项（`sidebarLabel` on 玻璃或混合 `sidebarSelection` `>= 6.00:1`）、五态权限胶囊、物理键帽字符与诊断日志均须满足 **WCAG AA ≥ 4.5:1**（`reducedTransparency == true` 模式下核心正文与卡片边界提升至 **≥ 6:1**）。
3. **`reducedTransparency == true` 降级行为**：
   - 侧边栏关闭天冰折射层与 `.glassEffect`，切为 100% 不透明 `sidebar`（`#E9F1FB` / `#272C3A`）+ `edge` 描边，选中胶囊切为混合 `sidebarSelection`；
   - 所有 `MacGroup`、`GlassSurfaceCard` 与次级按钮关闭 `.ultraThinMaterial`，切为不透明 **`paper`**（Light `#FFFFFF` / Dark `#25282E`）+ `0.8pt` `edge` 描边，`GlassSegmentedBar` 外槽切为不透明 `field`（`#EDF0F4` / `#30333A`）；
   - `HotKeyKeycapView` 切为无渐变实心高对比键帽与 `1pt` 边框，`外观与状态` 迷你预览同步切为不透明卡片。
4. **`reducedMotion == true` 降级行为**：
   - 关闭侧边栏 `.glassEffectID` 变形与 `matchedGeometryEffect` 位移、`GlassSegmentedBar` 滑块弹簧滑移、`DisclosureGroup` 弹簧过冲、权限「重新检测」与「扫描插件」图标连续旋转，以及引导步骤横向位移；
   - 全部状态过渡统一降级为 `120ms linear` 纯透明度渐变或瞬态切换；加载中以静态文本替代旋转动画。
5. **键盘与 VoiceOver 无障碍**：侧边栏支持方向键 `↑ / ↓` 在全部 7 分页间循环导航，所有纯图标操作按钮配置清晰 `.accessibilityLabel`，权限行与插件行完整朗读「名称 + 当前状态 + 推荐操作」。

---

### 9.6 原生设置与引导窗口视觉验收核验要点（衔接第 8 节）

1. **[统一底板与浮空天冰折射侧边栏]** 窗口默认 `780 × 600pt`（最小 `700 × 520pt`），底层统一铺满 `panel`（`#FCFCFD` / `#1B1D22`）；左侧 `212pt` 浮空侧边栏施加 `8pt` 外内缩与 `12pt` 同心圆角，正常透明态呈现天冰径向靛/蓝/青柔和折射光晕，`reducedTransparency` 时净退为不透明 `sidebar`；底部常驻实时健康状态入口行，单击直跳 `开发者诊断`。
2. **[7 分页导航与胶囊选中变形]** 侧边栏包含主分组 6 项（`通用` / `本地感知` / `系统权限` / `AI 模型` / `Rust 插件` / `外观与状态`）+ `MacRule` 分割线 + `开发者诊断`；选中项采用 `Capsule()` 形态（macOS 26+ `.glassEffect(.regular.interactive)` + `.glassEffectID`，fallback 为混合 `sidebarSelection`），图标 `accentBlue` + 文本 `sidebarLabel`；`reducedMotion` 切为 `120ms linear` 淡变。
3. **[`MacToolbar`、`MacGroup` 18pt 双镜面与 `GlassSegmentedBar` 达标]** 右侧顶栏呈 `21pt semibold` 主标题 + 右侧 `32pt` `GlassBubbleButton` 胶囊，滚动区在 macOS 26+ 启用 `.scrollEdgeEffectStyle(.soft)`；分组卡片均采用 `18pt` 连续圆角与内外双层 `0.75pt` 镜面描边（`reducedTransparency` 切不透明 `paper`），内部零嵌套 `.ultraThinMaterial`；AI 模型协议/CLI 切换与诊断 3 分类筛选全面升级为带滑动白胶囊的 `GlassSegmentedBar`；主次按钮统一采用 `MacButtonStyle`（`34pt` 蓝宝石渐变主胶囊 / `32pt` 磨砂次级胶囊 / `24pt` 紧凑变体）。
4. **[系统权限页与 Rust 插件页核心要素完整]** `系统权限` 页严格被动静默零弹窗轰炸，Hero 进度环 `X/Y` 与标题数字启用 `.contentTransition(.numericText())`，含四大分区、五态胶囊与重激活自动刷新；`Rust 插件` 页完整呈现本机 `rustc`/`cargo` 工具链状态或安装指引、开发者自动批准策略与插件列表/批准启停操作。
5. **[引导窗口 `560×500pt` `macSheetSurface` 升级]** 首次启动三步向导具备 `26pt` 大圆角 `panel` 外壳、`44×44pt` 微染玻璃气泡步骤 Hero 徽章、`MacGroup` `18pt` 内容卡片、拉长胶囊步骤指示条及 `MacButtonStyle` 蓝宝石主/磨砂次级胶囊按钮。
6. **[暗/亮色与无障碍全态达标]** Dark / Light、`reducedTransparency` 与 `reducedMotion` 四态下全文本、五态胶囊、蓝宝石主按钮与侧边栏选中项对比度均满足 **≥ 4.5:1**（降级实面 **≥ 6:1**），无透明叠加残留与缩放抖动。

---

## 10. 小组件多风格预设体系与模糊感背景图片视觉规范（V0.4+ · 衔接 ADR-0011）

本节在不破坏第 0–9 节任何既定基线与 `theme-tokens.schema.json` 19 项 `--sd-*` 核心契约的前提下，定义 V0.4+ 小组件级视觉演进体系：**模糊感背景图片五层光学合成栈**、**确定性主色护盾与 WCAG AA 对比度算法**、**7 套克制高级小组件风格预设**，以及 **`WidgetAppearance` 契约与 Sandbox `iframe` 运行时 Token 扩展**。未声明 `appearance` 的历史小组件 100% 沿用现行 `liquid_glass` 默认基线，零破坏、零回归。

### 10.1 五层光学合成栈与零嵌套模糊双轨性能铁律

为实现「柔和通透、色彩温润、60fps 零掉帧、零文字可读性塌陷、零 Sandbox CSP 降权」的模糊感背景图片能力，所有启用 `appearance.backdrop` 的桌面小组件必须严格遵循以下 **五层光学合成栈（Five-Layer Optical Composition Stack）**：

```text
┌─────────────────────────────────────────────────────────────────────────────┐
│ Layer 4 (Web z=2) : 1px Specular Rim 镜面高光 + 双层光标追光 (::before)     │
│                     （混入 22% 图片主色 --sd-card-dominant，延续液态玻璃血统）│
├─────────────────────────────────────────────────────────────────────────────┤
│ Layer 3 (Web z=1) : 透明内容层 (.sd-widget-content-frame / Sandbox <iframe>)│
│                     （background: transparent、backdrop-filter: none、      │
│                       严格消费自适应墨水极性 data-card-ink 与 --sd-card-*）  │
├─────────────────────────────────────────────────────────────────────────────┤
│ Layer 2 (Web z=0) : 3.5% 防色带微噪点 Grain + 主色护盾 Scrim & 方向渐晕      │
│                     （scrimBase 保留照片色温；top/bottom 渐晕护住顶标与指标）│
├─────────────────────────────────────────────────────────────────────────────┤
│ Layer 1 (Web z=0) : 预模糊低频氛围图 <img> (smartdesktop://assets/<assetId>)│
│                     （CoreImage 离屏预烘焙 WebP 256–320px，静态常态零 filter）│
├─────────────────────────────────────────────────────────────────────────────┤
│ Layer 0 (AppKit)  : NativeGlassBackdropView / NSGlassEffectView             │
│                     （opacity < 0.88 时 .clear + 主色 tintColor 折射桌面壁纸；│
│                       opacity >= 0.88 或全实面预设切 none 省原生模糊开销）   │
└─────────────────────────────────────────────────────────────────────────────┘
```

#### 10.1.1 双轨零掉帧性能红线（严守零嵌套 `backdrop-filter`）

| 运行状态 | 渲染管线与精确约束 | GPU 与合成层成本 |
| :--- | :--- | :--- |
| **静态常态（99% 桌面停留时间）** | 图片导入、AI 生成或动态封面落盘时，原生 `WidgetAssetStore` 离屏执行 `CoreImage` 管线：**`CIAffineClamp`（无限延展边缘防模糊白边）→ `CIGaussianBlur(radius: blurRadiusPx)` → 降采样至长边 `256–320px` → 编码为轻量 WebP（体积约 `10–25KB`）**。WebView 在 Layer 1 仅渲染一张普通 `<img>`（`object-fit: cover; object-position: <focalPoint>; filter: none; backdrop-filter: none;`），外层容器 `overflow: hidden; border-radius: inherit;` | **运行时模糊开销 = 0**；内存常驻单卡 `< 384KB` 纹理，60fps 零掉帧 |
| **样式工坊滑块拖动实时预览态** | 用户拖动「模糊度（`0–40px`）」或「通透度（`0.25–1.0`）」滑块期间，前端仅对单张 `256px` 低分辨率原图 `<img>` 自身应用**单元素 CSS `filter: blur(Npx) scale(1.14)`**（`scale(1.14)` 裁剪模糊边缘防露白），**绝对严禁使用 `backdrop-filter`**；滑块松手后经 `250ms` 防抖触发原生后台 CoreImage 重烘焙并静默热切回 `filter: none` 静态预烘焙 WebP | 仅单卡单个 `256px` 纹理受单元素 `filter` 影响，全桌其余卡片零重绘 |
| **嵌套模糊绝对禁令** | Layer 1–Layer 4 任意 DOM 节点、样式工坊卡片内控件、Sandbox `<iframe>` 内部全部 19 项展示与交互原语类（含 `.sd-bento-tile`、`.sd-btn`、`.sd-accent-pill`）均强制 **`backdrop-filter: none; -webkit-backdrop-filter: none;`**；`SandboxCodeAuditor` 静态拦截沙箱内一切非 `none` 的 `backdrop-filter` | 杜绝多级实时背景卷积引发的 GPU 显存飙升与帧率塌陷 |

#### 10.1.2 四大图片来源统一收口（受控路由 `smartdesktop://assets/<assetId>`）

所有背景图均经原生受控协议 **`smartdesktop://assets/<assetId>`** 提供（`SmartDesktopSchemeHandler` 强制单段正则校验 `^[a-z0-9_-]{8,64}\.(png|jpg|jpeg|webp)$` + symlink 边界防越权 + `Cache-Control: immutable`，同步注册至生产 `WKWebViewHost` 与离屏 `OffscreenVisualVerifier`，确保 AI 视觉审校能真实看见模糊底图与文字对比度）：

| 来源类型（`source`） | 获取与管线路径 | 视觉与交互体验规格 |
| :--- | :--- | :--- |
| **`user_file`**<br>（用户自选 / 拖图直达预烘焙） | ① 样式工坊点击「本地选图…」调原生 `NSOpenPanel`（`widget.pickBackdropAsset` RPC）；<br>② **Finder 拖图直达预烘焙（免二次文件选择器）**：从 Finder 拖拽图片松手时，前端读取合法图片为受控 `inline_data` 载荷直传 `widget.pickBackdropAsset`（或由 AppKit `WKWebView` 拖拽代理接管真实 Finder 文件 URL），由原生 `WidgetAssetStore` 在单一信任边界校验 MIME/魔数与体积上限后直接离屏预烘焙，**严禁丢弃拖入文件再弹二次 `NSOpenPanel`**；严禁信任前端任意本地路径字符串（根除 LFI） | 自动居中或按 `focalPoint` 裁切、提取 `dominantColor` / `avgLuminance` / `p90Luminance` 并预烘焙模糊 WebP；支持 PNG / JPG / WebP / HEIC；松手即生效并自动打开样式工坊 `背景图` 分页 |
| **`builtin`**<br>（内置精选氛围图） | 随前端资源打包 **`12–16` 张**高审美低频光影/自然摄影氛围图（如 *Kyoto Rain / Nordic Mist / Sunset Silk / Midnight Pine / Alpine Dawn / Studio Slate*） | 零网络、零磁盘写入、开箱即用；内置预计算 `dominantColor` 与 `p90Luminance` 元数据 |
| **`ai_generated`**<br>（AI 一句话生氛围图） | 复用 `LLMGateway.generateImage`（`agy` / `codex` / `gemini` 三通道），通过样式工坊输入框或第 16 号 Agent 工具 **`style_widget`** 触发 | 自动按小组件网格比例匹配生图画幅（`1:1` / `16:9` / `4:3`），Prompt 强制约束「无文字、无锐利前景主体、低频柔和景深氛围图」；保留 `prompt` 字段支持微调重绘；离线 `local_only` 自动优雅降级为 **`tinted_frost`** 并轻提示 |
| **`plugin_signal`**<br>（Rust 插件动态封面） | Rust 插件通过信号帧推送 `coverArt` 资产引用，由宿主写入 `WidgetAssetStore` 并推送至卡片外层 `.sd-card-backdrop` | 宿主在 Layer 1 维护双槽 `<img>`（A/B Slot）执行 **`320ms cubic-bezier(0.22, 1, 0.36, 1)` 交叉淡变**（`reducedMotion: true` 切瞬时切换）；Sandbox `<iframe>` 继续 100% 维持 `STRICT_CSP` 一字不改 |

---

### 10.2 确定性主色护盾与 WCAG AA ≥ 4.5:1 算法

> **反发脏、反吞字铁律**：禁止在模糊照片上叠加死板纯黑 `rgba(0,0,0,0.6)` 遮罩（会令色彩发灰浑浊），也禁止允许用户把遮罩调至全透导致纯白雪景照吞字。

#### 10.2.1 主色护盾混合基色（Dominant-Color Scrim Base）

依据卡片解析后的墨水极性 `data-card-ink`（见 §10.4），主色护盾将图片主色 `--sd-card-dominant` 混入深/浅光学基色，在压住高光的同时完整保留原图色温：

- **暗护盾 + 亮墨水（`data-card-ink="light"`，模糊照片默认推荐态）**：
  ```css
  --sd-card-scrim-base: color-mix(in srgb, var(--sd-card-dominant, #0B0E14) 32%, #0B0E14);
  ```
- **亮护盾 + 深墨水（`data-card-ink="dark"`，仅当用户显式 `force_dark` 或高明度浅纸/薄雾图）**：
  ```css
  --sd-card-scrim-base: color-mix(in srgb, var(--sd-card-dominant, #F6F8FC) 18%, #F6F8FC);
  ```

#### 10.2.2 默认 `inkMode: "auto"` 决策策略

| `inkMode` 取值 | 解析规则与生效 `data-card-ink` | 典型场景与防错位保护 |
| :--- | :--- | :--- |
| **`auto`（默认）** | · 当 `backdrop.kind === "image"`（`frosted_photo`）：**默认解析为 `data-card-ink="light"`**（配暗主色护盾），确保任意摄影照片在高光与彩色波段均具备稳定胶片感景深与确定性对比度；<br>· 当 `preset === "neon_telemetry"` 且深色模式 → `"light"`；<br>· 当 `preset === "warm_paper"` 或其余透玻璃预设 → 跟随系统 `ThemeState.appearance`（Dark → `"light"`，Light → `"dark"`） | 彻底根治「macOS 亮色系统 + 深色模糊写真照片」下沙箱 `iframe` 文字发黑不可读的视觉灾难 |
| **`system`** | 强制跟随系统外观（`appearance === "dark" ? "light" : "dark"`），并自动启用对应极性的高强度主色护盾 | 适合强偏好全局统一亮/暗墨水极性的用户 |
| **`force_light`** | 强制 `data-card-ink="light"`（白/浅冷灰文字）+ 暗基色护盾 | 亮色系统下刻意打造深邃影院氛围卡 |
| **`force_dark`** | 强制 `data-card-ink="dark"`（深墨文字 `#171A21`）+ 亮雾基色护盾（`#F6F8FC` 混 `18%` 主色，最低不透明度 `0.58` 保证 ≥ 4.5:1） | 浅色系留白艺术图 / 亮雪景轻雾风格 |

#### 10.2.3 基于 `p90Luminance` 的最小护盾透明度 $\alpha_{\min}$ 反解公式

原生 `WidgetAssetStore` 在图片导入/预烘焙阶段一次性提取全图高光 90 分位相对亮度 $L_{\text{peak}} = \text{p90Luminance} \in [0, 1]$（规避单像素噪点，精准捕捉卡片内高亮区域），据此确定性反解暗基色护盾（目标合成背景有效亮度上限 $\le 0.108$，基色相对亮度 $L_{\text{scrim}} \approx 0.015$）的最小安全透明度：

$$\alpha_{\min} = \text{clamp}\left(\frac{L_{\text{peak}} - 0.108}{L_{\text{peak}} - 0.015},\; 0.28,\; 0.72\right)$$

- **档位映射与契约硬下限**（`scrimOpacityFloor` 在契约与样式工坊双侧硬锁定 **`>= 0.20`**，不可击穿）：
  - `scrimStrength: "auto"`（默认）：$\alpha_{\text{scrim}} = \max(\alpha_{\min},\; \text{scrimOpacityFloor})$；
  - `scrimStrength: "light"`：$\alpha_{\text{scrim}} = \max(\text{scrimOpacityFloor},\; \alpha_{\min} - 0.08)$（当 $L_{\text{peak}} \ge 0.75$ 时仍强制锁底 $\ge 0.62$ 守住 WCAG AA）；
  - `scrimStrength: "medium"`：$\alpha_{\text{scrim}} = \min(0.80,\; \alpha_{\min} + 0.08)$；
  - `scrimStrength: "strong"`：$\alpha_{\text{scrim}} = \min(0.86,\; \alpha_{\min} + 0.18)$。
- **极端案例数学核验**：
  - **纯白雪景极限照**（$L_{\text{peak}} = 0.96$）：$\alpha_{\min} = \text{clamp}((0.96 - 0.108)/(0.96 - 0.015), 0.28, 0.72) = \mathbf{0.72}$；叠加方向渐晕后，最亮区域合成亮度 $\le 0.095$，亮墨水主文（`rgba(245,248,255,0.96)`）对比度 **≥ 11.2:1**、次文（`rgba(220,228,242,0.86)`）对比度 **≥ 4.8:1**（严格 **≥ 4.5:1**）；
  - **深色夜景/暗调专辑封面**（$L_{\text{peak}} = 0.14$）：公式自然收敛至下界 $\alpha_{\min} = \mathbf{0.28}$，充分释放背景色彩与玻璃通透感，次文对比度 **≥ 7.6:1**。

#### 10.2.4 方向性渐晕（Directional Vignette）与防色带微噪点精确 CSS 参数

为重点保护卡片顶部 `eyebrow` 标题带与底部主指标/操作按钮带，在 Layer 2 叠加受 `vignette`（`0..1`，默认 `0.65`）调制的方向性渐晕与 `3.5%` 内联 SVG 微噪点：

```css
/* Layer 2a: 方向性主色护盾与四角渐晕（--sd-card-scrim-alpha 由 p90Luminance 反解） */
.sd-card-scrim {
  position: absolute;
  inset: 0;
  z-index: 0;
  pointer-events: none;
  border-radius: inherit;
  background:
    /* 顶部 eyebrow 护带 + 底部操作/指标护带 */
    linear-gradient(
      180deg,
      color-mix(in srgb, var(--sd-card-scrim-base) calc((var(--sd-card-scrim-alpha) + 0.14 * var(--sd-card-vignette, 0.65)) * 100%), transparent) 0%,
      color-mix(in srgb, var(--sd-card-scrim-base) calc(var(--sd-card-scrim-alpha) * 100%), transparent) 38%,
      color-mix(in srgb, var(--sd-card-scrim-base) calc((var(--sd-card-scrim-alpha) + 0.18 * var(--sd-card-vignette, 0.65)) * 100%), transparent) 100%
    ),
    /* 柔和椭圆四角暗角 */
    radial-gradient(
      120% 110% at 50% 45%,
      transparent 42%,
      color-mix(in srgb, var(--sd-card-scrim-base) calc(34% * var(--sd-card-vignette, 0.65)), transparent) 100%
    );
}

/* Layer 2b: 3.5% 防色带单色微噪点（decorations.grainOverlay !== false 且非降透明态启用） */
.sd-card-grain {
  position: absolute;
  inset: 0;
  z-index: 0;
  pointer-events: none;
  border-radius: inherit;
  opacity: 0.035;
  mix-blend-mode: overlay;
  background-image: var(--sd-inline-grain-svg);
}

/* Layer 4: 混入 22% 主色的 1px 镜面高光描边 */
.sd-glass-card[data-has-backdrop="true"]::before {
  --sd-specular-gradient: linear-gradient(
    var(--sd-specular-angle, 135deg),
    color-mix(in srgb, var(--sd-card-dominant, #ffffff) 22%, rgba(255, 255, 255, 0.56)) 0%,
    color-mix(in srgb, var(--sd-card-dominant, #ffffff) 14%, rgba(255, 255, 255, 0.14)) 46%,
    color-mix(in srgb, var(--sd-card-dominant, #ffffff) 22%, rgba(255, 255, 255, 0.24)) 100%
  );
}
```

#### 10.2.5 `reducedTransparency: true` 降级实面（对比度 ≥ 7:1）

当 `ThemeState.reducedTransparency === true` 时，模糊底图卡片立即隐藏 Layer 1 氛围图与 Layer 2 噪点/渐晕透明叠层，关闭原生玻璃底座（`glassStyle: "none"`），切换为 **100% 不透明主色高对比实面**：
- `data-card-ink="light"`：`background: color-mix(in srgb, var(--sd-card-dominant, #1B1D22) 14%, #17191F)` + 边框 `1px solid color-mix(in srgb, var(--sd-card-dominant, #F2F7FF) 26%, rgba(242, 247, 255, 0.18))` + 主文 `#F5F7FC` / 次文 `#C6CFDE`（主文 **≥ 13.5:1**，次文 **≥ 7.2:1**）；
- `data-card-ink="dark"`：`background: color-mix(in srgb, var(--sd-card-dominant, #F3F5F8) 10%, #F5F7FA)` + 边框 `1px solid color-mix(in srgb, var(--sd-card-dominant, #222F4E) 22%, rgba(34, 47, 78, 0.16))` + 主文 `#14171E` / 次文 `#3C4657`（主文 **≥ 15.2:1**，次文 **≥ 7.5:1**）。

---

### 10.3 七套小组件风格预设量化规格表

全部 7 套预设均以 `data-widget-preset="<id>"` 挂载于外层 `.sd-glass-card` 并同步至沙箱 `<iframe>`，在 Dark / Light / `reducedTransparency` 下均严格满足零嵌套 `backdrop-filter` 与 WCAG AA 对比度红线：

| 预设 ID（契约枚举） | 中文名 | Dark 模式精确材质参数 | Light 模式精确材质参数 | 原生玻璃底座联动（`glassStyle` / `tintColor` / `cornerRadius`） | `reducedTransparency: true` 实面降级（暗 / 亮 · 对比度下限） | 典型适用组件 |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **`liquid_glass`** | 液态清玻璃（默认） | 100% 沿用第 1 节标杆：`native` 透明融合 + 1px 双镜面边；`mock` `rgba(18,20,26,0.28)` + §1.7 `145deg` 模块低透微染（`0.14→0.05→0`） | `native` 透明融合；`mock` `rgba(255,255,255,0.16)` + §1.7 `145deg` 模块微染（`0.10→0.03→0`）+ `0.5px` 冷灰微环 | `clear` + 模块色（`D <= 0.14 / L <= 0.10`）；默认 `22px`（可配 `16/12px`） | Dark `#1B1D22` / Light `#F3F5F8`（混 `5–6%` 模块色，**≥ 6.0:1**） | 全场景默认、活跃项目舱 |
| **`frosted_photo`** | 朦胧氛围图 | Layer 1 预模糊 WebP（默认 `blurRadiusPx: 22`, `opacity: 0.68`）+ Layer 2 `3.5%` 噪点 + 主色暗护盾（$\alpha \in [0.28, 0.72]$）+ 方向渐晕（`0.65`）+ Layer 4 混 `22%` 主色 1px 镜面边 | 同左（默认 `inkMode: "auto"` 自动切 `data-card-ink="light"` 保真影调；`force_dark` 时切亮雾护盾 `#F6F8FC` 混 `18%` 主色，$\alpha \ge 0.58$） | `opacity < 0.88` 用 `clear` + `dominantColor`（`0.12`）；`opacity >= 0.88` 切 `none` 省原生模糊；默认 `22px` | 隐藏图片切 100% 不透明主色实面（见 §10.2.5，**≥ 7.0:1**） | 音乐、天气、倒计时、相册、氛围沙箱 |
| **`aurora_mesh`** | 极光柔光网 | 零图片依赖：2–3 枚柔和 `radial-gradient` 邻近色团（`intensity` 默认 `0.28`，暗底衬 `rgba(16,19,28,0.34)`）+ `3%` 防色带噪点 + 主色微染 1px 镜面边 | 2–3 枚柔和柔彩 `radial-gradient` 邻近色团（`intensity` 默认 `0.22`，浅底衬 `rgba(252,253,255,0.44)`）+ `2.5%` 微噪点 + 亮镜面边 | `clear` + 主极光色（`D 0.14 / L 0.10`）；默认 `22px` | Dark `color-mix(in srgb, mesh[0] 10%, #1B1D22)` / Light `color-mix(in srgb, mesh[0] 8%, #F3F5F8)`（**≥ 6.5:1**） | 上下文简报、专注计时、日程、AI 积木 |
| **`tinted_frost`** | 重彩磨砂染 | visionOS 风格高辨识柔和彩色半透层：`color-mix(in srgb, var(--sd-card-dominant) 24%, rgba(18,22,30,0.42))` + 顶部 `1px` `38%` 主色亮带 + 柔色环境辉 | `color-mix(in srgb, var(--sd-card-dominant) 16%, rgba(252,253,255,0.52))` + 顶部 `1px` `34%` 主色亮带 + 冷灰外微环 | `clear` + 饱和微提主色（`D 0.18 / L 0.13`）；默认 `22px` | Dark `color-mix(in srgb, dominant 18%, #1C2029)` / Light `color-mix(in srgb, dominant 12%, #EFF3F9)`（**≥ 6.2:1**） | 项目舱、端口雷达、目标进度卡、AI 离线降级兜底 |
| **`editorial_mono`** | 极简杂志 / 终端 | 去彩色噪点的黑白灰高级排版：极轻中性炭玻璃（`rgba(18,19,22,0.40)`）+ **`1px` 锐利冷灰发丝线** `rgba(235,240,248,0.18)` + 强 `SF Mono` 等宽数字与高字重对比标题 | 极轻冷白清玻璃（`rgba(252,253,254,0.54)`）+ **`1px` 锐利石墨发丝线** `rgba(23,26,33,0.14)` + 纯净黑灰层级 | `clear`（**无 `tintColor`**，纯净零染色）；默认 `compact` **`16px`**（支持 `12px` `sharp`） | Dark `#18191D` 边 `rgba(255,255,255,0.22)` / Light `#FAFAFB` 边 `rgba(23,26,33,0.18)`（**≥ 9.0:1**） | Git 日志、股票汇率、RSS 摘要、极简时钟 |
| **`warm_paper`** | 暖纸手账风 | 将 `quick_note` 暖金美学泛化至全部组件：护眼暖炭纸底 `#23201B`（透感态 `rgba(35,32,27,0.92)`）+ **`3px` 顶部暖金饰条**（`#FFB340` / `accentOverride`）+ 暖灰发丝边 `rgba(255,235,205,0.14)` + `2.5%` 纸纤维噪点 | 温润米纸底 `#FAF6EE`（透感态 `rgba(250,246,238,0.94)`）+ **`3px` 顶部琥珀金饰条**（`#C97A00` / `accentOverride`）+ 暖棕细边 `rgba(120,90,45,0.14)` + `2%` 纸纤维噪点 | 默认 **`none`**（实感暖纸，**零原生玻璃模糊开销**）；默认 `16px`（可选 `22px`） | Dark `#221F1A` 主文 `#F6EFE4` / Light `#FBF7EF` 主文 `#231C12`（**≥ 10.5:1**） | 便签、待办、阅读摘录、每日复盘 |
| **`neon_telemetry`** | 极客仪表盘 | 暗夜驾驶舱深玻璃 `rgba(12,15,22,0.58)` + **`16px` 精密点阵微纹理**（`radial-gradient(rgba(255,255,255,0.06) 1px, transparent 0)`，`background-size: 16px 16px`）+ `1px` 语义微光边（`color-mix(in srgb, accent 46%, transparent)`） | 航空亮面板：`rgba(244,247,252,0.72)` + **`16px` 精密冷灰点阵**（`rgba(23,30,42,0.07)`）+ `1px` 语义蓝/青仪表描边 | `clear` + 语义荧光色（`D 0.14 / L 0.08`）；默认 `compact` **`16px`**（可选 `12px` `sharp`） | Dark `#12151C` 去点阵柔光 / Light `#EEF2F8` 去点阵柔光（**≥ 8.5:1**） | CPU/GPU/Docker Rust 插件、本地端口雷达、监控面板 |

> **圆角与原生底座同步铁律**：当组件设置 `appearance.cornerStyle` 为 `"default"` / `"compact"` / `"sharp"`（或预设自带默认圆角）时，前端通过 `canvas.updateHitRegions` 同步精确上报 `cornerRadius: 22 | 16 | 12`，且内部 `.sd-bento-tile` / 行卡同心内缩圆角联动为 `max(6px, outerRadius - 10px)`（即 `12px / 8px / 6px`）；当预设将原生 `glassStyle` 设为 `"none"`（如 `warm_paper` 或 `frosted_photo` `opacity >= 0.88`）时，原生背板池不挂载 `NSGlassEffectView`，直接节省一帧原生离屏合成开销。

---

### 10.4 `WidgetAppearance` 外观配置模型与 Sandbox `iframe` 运行时 Token 扩展

#### 10.4.1 `WidgetAppearance` 契约结构（跨端对齐 `ADR-0011`）

在 `WidgetBaseProperties` 中以单一可选字段 **`appearance?: WidgetAppearance`** 承载组件级样式，**不向 `theme-tokens.schema.json` 新增或修改任何核心 `--sd-*` 字段**：

```ts
export interface WidgetAppearance {
  preset?:
    | "liquid_glass"
    | "frosted_photo"
    | "aurora_mesh"
    | "tinted_frost"
    | "editorial_mono"
    | "warm_paper"
    | "neon_telemetry";
  backdrop?: {
    kind: "none" | "image" | "mesh" | "solid";
    image?: {
      source: "builtin" | "user_file" | "ai_generated" | "plugin_signal";
      assetRef: string;              // builtin ID / WidgetAssets sha16.webp / plugin signal path
      blurRadiusPx?: number;         // 0..40，默认 22
      opacity?: number;              // 0.25..1.0，默认 0.68
      scrimStrength?: "auto" | "light" | "medium" | "strong";
      scrimOpacityFloor?: number;    // 契约硬下限 >= 0.20，防止可读性崩溃
      vignette?: number;             // 0..1，默认 0.65
      focalPoint?: { x: number; y: number }; // 0..1 归一化焦点，默认 { x: 0.5, y: 0.5 }
      dominantColor?: string;        // 6 位 Hex，原生导入时一次性提取
      avgLuminance?: number;         // [0, 1]
      p90Luminance?: number;         // [0, 1]，驱动 §10.2.3 WCAG 自动护盾
      prompt?: string | null;        // AI 生图留存提示词
    };
    mesh?: { colors?: string[]; angleDeg?: number; intensity?: number };
    solidColor?: string;
  };
  inkMode?: "auto" | "system" | "force_light" | "force_dark";
  accentOverride?: string | null;    // 6 位 Hex，覆盖默认模板与系统强调色
  borderStyle?: "specular" | "hairline" | "glow" | "none";
  cornerStyle?: "default" | "compact" | "sharp";       // 22px | 16px | 12px
  density?: "compact" | "comfortable" | "spacious";    // pad 10px | 14px | 18px
  decorations?: {
    showEyebrow?: boolean;
    topAccentBar?: boolean;
    grainOverlay?: boolean;
    cursorSpecular?: boolean;
  };
}
```

#### 10.4.2 宿主与 Sandbox `<iframe>` 同步注入属性及局部运行时 Token 全表

`WidgetHost` 在外层 `.sd-glass-card` 写入以下 `data-*` 状态属性与 `--sd-card-*` 局部运行时 CSS 变量，同时由 `SandboxWidgetHost` 经 `postMessage` 实时镜像注入沙箱 `<iframe>` 的 `<html>` 节点，实现「内置组件与 AI 沙箱微组件 100% 视觉同源」：

| 扩展属性 / 局部运行时变量 | 取值范围与精确计算规则 | 核心视觉职责 |
| :--- | :--- | :--- |
| **`data-widget-preset`** | `"liquid_glass"` \| `"frosted_photo"` \| `"aurora_mesh"` \| `"tinted_frost"` \| `"editorial_mono"` \| `"warm_paper"` \| `"neon_telemetry"` | 驱动卡片与沙箱内风格差异化描边、点阵、暖纸色阶与排版特征 |
| **`data-card-ink`** | `"light"` \| `"dark"`（依 §10.2.2 `inkMode` 解析） | **彻底修复亮色 macOS 系统配深色氛围照片时内置 6 类 Schema 组件与沙箱文字/内衬失读问题**：独立于全局 `data-appearance`，强制覆写卡片、内置 6 类 Schema 组件及沙箱内前景墨水、暗色半透内衬、高对比亮色徽章与 11 项交互原语色阶（详见 §10.4.3） |
| **`data-has-backdrop`** | `"true"` \| `"false"` | 标识卡片是否激活图像/极光/实面底衬；为 `"true"` 时抑制 `native` 透明防淹没白影，切换主色混合镜面高光与高对比内嵌控件 |
| **`data-density`** | `"compact"` \| `"comfortable"`（默认）\| `"spacious"` | 统一联动内外边距与网格间距，适配高密度监控与舒展氛围卡片 |
| **`--sd-card-pad`** | `compact: 10px` \| `comfortable: 14px` \| `spacious: 18px` | 控制卡片有效内容区安全内边距（`quick_note` 全出血顶带按既有规范豁免） |
| **`--sd-card-gap`** | `compact: 6px` \| `comfortable: 8px` \| `spacious: 12px` | 统一驱动内置布局与沙箱 `.sd-bento-grid` 间距 |
| **`--sd-card-dominant`** | 6 位 Hex（取自 `backdrop.image.dominantColor` → `mesh.colors[0]` → `accentOverride` → 模块默认微染色） | 驱动 Layer 2 主色护盾、Layer 4 22% 主色镜面高光边与降透明实面底色 |
| **`--sd-card-tile-bg`** | `data-card-ink="light"` 且 `has-backdrop="true"` → **`rgba(12,16,24,0.34)`**（暗色半透内衬，内置 6 类 Schema 组件与沙箱 100% 统一）；<br>`data-card-ink="dark"` 且 `has-backdrop="true"` → `rgba(255,255,255,0.62)`；<br>`warm_paper` → Dark `rgba(255,244,224,0.06)` / Light `rgba(120,88,42,0.06)`；<br>其余回退 §6.2.2 标准 `.sd-bento-tile` 底色 | 保障 `.sd-bento-tile`、`.sd-btn` 与 6 类 Schema 内衬行卡在任何照片/暖纸/极光底衬上层次清晰且严格满足 WCAG AA ≥ 4.5:1 |
| **`--sd-card-tile-border`** | `data-card-ink="light"` 且 `has-backdrop="true"` → `rgba(255,255,255,0.18)`；<br>`data-card-ink="dark"` 且 `has-backdrop="true"` → `rgba(23,26,33,0.12)`；<br>`editorial_mono` → `rgba(235,240,248,0.20)` D / `rgba(23,26,33,0.16)` L | 保持内嵌微卡 `0.5px` 锐利边界，零二次模糊 |
| **`--sd-card-surface-font-display`** | 默认 `var(--sd-font-sans)`；`editorial_mono` → `"SF Pro Display", "New York", Georgia, serif`（标题）+ 强 `var(--sd-font-mono)`（数字）；`warm_paper` → `"New York", "Songti SC", Georgia, serif`（可选手账展示标题，正文保持 SF Pro）；`neon_telemetry` → `var(--sd-font-mono)` | 赋予不同风格克制的字体性格差异，零外链字体加载 |

```css
/* 1. 修复亮色系统 + 深色模糊照片（data-card-ink="light"）的沙箱与卡片内墨水极性覆盖 */
:is(.sd-glass-card, html)[data-card-ink="light"][data-has-backdrop="true"] {
  --sd-text-primary: rgba(245, 248, 255, 0.96);
  --sd-text-secondary: rgba(218, 226, 240, 0.86);
  --sd-card-tile-bg: rgba(12, 16, 24, 0.34);
  --sd-card-tile-border: rgba(255, 255, 255, 0.18);
}

:is(.sd-glass-card, html)[data-card-ink="light"][data-has-backdrop="true"] :is(.sd-bento-tile, .sd-btn, .sd-segmented) {
  background: var(--sd-card-tile-bg);
  border-color: var(--sd-card-tile-border);
  color: var(--sd-text-primary);
  backdrop-filter: none;
}

/* 2. 内置 6 类 Schema 组件深底图亮字对齐（与沙箱 100% 同源，彻底杜绝浅色系统下白底叠白字失读） */
.sd-glass-card[data-card-ink="light"][data-has-backdrop="true"] :is(
  .sd-pod-hero,
  .sd-pod-row,
  .sd-port-row,
  .sd-brief-chip,
  .sd-inbox-card,
  .sd-block-metric-tile
) {
  background: rgba(12, 16, 24, 0.34);
  border-color: rgba(255, 255, 255, 0.18);
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.14);
  color: var(--sd-text-primary);
  backdrop-filter: none;
}

.sd-glass-card[data-card-ink="light"][data-has-backdrop="true"] .sd-inbox-hover-actions {
  background: rgba(18, 22, 30, 0.92);
  border-color: rgba(255, 255, 255, 0.18);
}

.sd-glass-card[data-card-ink="light"][data-has-backdrop="true"] .sd-note-header-band {
  background: linear-gradient(180deg, rgba(255, 179, 64, 0.26) 0%, rgba(255, 159, 10, 0.12) 100%);
  border-bottom-color: rgba(255, 179, 64, 0.32);
  color: #ffe3a3;
}

.sd-glass-card[data-card-ink="light"][data-has-backdrop="true"] .sd-note-body {
  background: rgba(12, 16, 24, 0.24);
  color: var(--sd-text-primary);
}

:is(.sd-glass-card, html)[data-card-ink="dark"][data-has-backdrop="true"] {
  --sd-text-primary: rgba(20, 23, 30, 0.95);
  --sd-text-secondary: rgba(58, 68, 84, 0.88);
  --sd-card-tile-bg: rgba(255, 255, 255, 0.62);
  --sd-card-tile-border: rgba(23, 26, 33, 0.12);
}
```

#### 10.4.3 内置 6 类 Schema 组件深底图亮字对齐细则（`[data-card-ink="light"][data-has-backdrop="true"]`）

当用户在 **macOS 浅色模式（`data-appearance="light"`）** 下为任意内置 Schema 组件套用深色模糊氛围图（如 *Kyoto Rain* / *Midnight Pine*）或 `force_light` 墨水极性时，卡片获得 `data-card-ink="light"` 与 `data-has-backdrop="true"`。**全部 6 类内置 Schema 组件必须同步切换为暗色半透内衬 + 高对比亮色徽章**（与沙箱 100% 视觉同源，严禁残留浅色系统下的 `rgba(255,255,255,0.44–0.52)` 半透白底叠加纯白文字，且全部内部子元素严格 `backdrop-filter: none`）：

| 内置 Schema 组件 | 暗色半透内衬覆盖（零模糊） | 高对比亮色徽章与状态微标覆盖（对齐 §3.5 Dark 亮色阶，对比度 ≥ 4.5:1） |
| :--- | :--- | :--- |
| **`project_pods`**<br>（活跃项目舱） | 首条 Spotlight 英雄卡：`linear-gradient(135deg, rgba(10,132,255,0.24), rgba(12,16,24,0.38))` + `0.5px solid rgba(10,132,255,0.42)`；次级行卡：`rgba(12,16,24,0.34)`（Hover `rgba(255,255,255,0.14)`）+ 描边 `rgba(255,255,255,0.18)`；热度底槽 `rgba(255,255,255,0.16)` | 顶栏蓝胶囊切亮蓝 `#8CC8FF` on `rgba(10,132,255,0.22)`；分支/端口微标与脏改 `+N` / `↑N` 切亮色字阶（`#FFE08A` / `#8CC8FF`）；右侧编辑器 / iTerm2 按钮切亮图标 + 暗透底 `rgba(255,255,255,0.12)` |
| **`dev_ports`**<br>（本地端口雷达） | 端口行卡：`rgba(12,16,24,0.34)`（Hover `rgba(48,209,88,0.16)`）+ 描边 `rgba(255,255,255,0.18)`；端口操作图标切高对比亮灰/纯白 | 顶栏在线计数胶囊切亮翡翠 `#7BF09A` on `rgba(48,209,88,0.22)`；**8 档框架彩色微标签全面切换至 §3.5.2 Dark 亮字色组**（Vite `#D8C3FF`、Next/Node `#E2E8F0`、FastAPI `#7DF3E4`、Ollama `#7BF09A`、React `#9AE6FF`、Postgres `#B3D4FF`、Python `#FDE08D`） |
| **`context_brief`**<br>（上下文简报） | 底部 2 列 Bento 主线芯片：`rgba(137,68,255,0.18)` 叠 `rgba(12,16,24,0.34)`（Hover `rgba(137,68,255,0.28)`）+ 描边 `rgba(183,139,255,0.34)` | 顶栏 `AI 聚焦` 切亮星云紫 `#DEC4FF` on `rgba(137,68,255,0.26)`；`规则摘要` 切 `rgba(255,255,255,0.14)` + `--sd-text-primary`；左侧 `2.5px` 竖条切亮星云渐变 `#A86BFF→#BF5AF2→#5E5CE6` |
| **`inbox_dock`**<br>（最近文件） | 文件内衬卡：`rgba(12,16,24,0.34)` + 描边 `rgba(255,255,255,0.18)`；`2×2` 窄方砖 Hover 操作浮囊切暗高可读实透底 **`rgba(18,22,30,0.92)`** + 亮图标 | 顶栏数量微标切亮天青 `#82DAFF` on `rgba(50,173,230,0.24)`；分类彩色渐变徽标保持纯白图标；宽卡快捷按钮切亮图标 + 暗透底 |
| **`quick_note`**<br>（快捷便签） | 全出血暖金顶带切暗暖金渐变 `linear-gradient(180deg, rgba(255,179,64,0.26), rgba(255,159,10,0.12))` + 底线 `rgba(255,179,64,0.32)`；正文区切 **`rgba(12,16,24,0.24)`**（绝不残留 `rgba(255,248,225,0.48)` 浅白底） | 顶带便签徽标切 `#FFD166`、标题切 `#FFE3A3`；复制按钮切亮色图标与对勾 `#7BF09A`；正文与占位符严格消费亮墨水 `--sd-text-primary` / `--sd-text-secondary` |
| **`blocks`**<br>（AI 声明式积木） | `metric` Bento 瓷砖切 `rgba(12,16,24,0.34)` + `rgba(255,255,255,0.18)`；`progress` 底槽切 `rgba(255,255,255,0.16)` | `header` 图标徽标切亮靛 `#B5B4FF` on `rgba(94,92,230,0.26)` + 描边 `rgba(139,137,255,0.42)`；状态微胶囊与百分比标签切高对比亮色阶 |

---

## 11. 样式工坊、Rust 插件全链路交互、高阶微动效与桌面美学创意规范（V0.4+ · 衔接 ADR-0009 / 0011）

### 11.1 样式工坊 Popover（Style Studio）与“一拖即用”换肤流

#### 11.1.1 三大零摩擦入口
1. **右键上下文菜单**：在 `.sd-context-menu` 尺寸分段组下方新增 **`外观与风格…`** 菜单项（配 `13×13px` 调色盘图标，零弹窗跳转，直接于卡片侧边弹出样式工坊）；
2. **编辑态卡片微标**：进入桌面编辑态后，卡片右上角新增 **`24×24px` 调色盘微标**（与左上角 `24×24px` 锁圆标对称，零 `backdrop-filter`，单击即开样式工坊）；
3. **Finder “一拖即用”换肤流（Drop-to-Canvas · `inline_data` 直达预烘焙免二次弹窗）**：从 Finder 拖拽本地文件悬停于桌面小组件上方时，**仅对合法图片文件（PNG / JPG / WebP / HEIC）**亮起 **`2px` 强调色接收轮廓环** + 底部轻浮提示 `松手设为模糊背景图`（非图片文件严禁亮正向接收框；同时挂载全局 `dragend` / `drop` / `blur` 清理器彻底杜绝拖离后高亮框卡死，且沙箱 `iframe` 协同放行拖放至宿主接管）；松手瞬间触发 `.levelChange` 触觉反馈，前端直接将拖入图片经受控 **`inline_data`** 载荷（或 AppKit `WKWebView` 原生拖拽代理接管的真实 Finder 文件 URL）调用 `widget.pickBackdropAsset` 直达原生 `WidgetAssetStore` 离屏预烘焙 WebP（**严禁丢弃拖入文件再弹二次 `NSOpenPanel` 文件选择器**），立即生效套用 `frosted_photo` 预设并自动在侧边打开样式工坊 `背景图` 分页供微调焦点与模糊度。

#### 11.1.2 防遮挡侧边锚定算法、点击外部关闭、`ResizeObserver` 动态夹紧与自动回收
- **尺寸、层级与材质**：固定宽 **`304px`**，最大高 **`440px`**（内部独立纵向滚动），圆角 **`18px`**；位于全局语义层 **`z-48`**（配备 **`z-46`** 透明点击外部捕获层，原生 `NativeGlassBackdropView` Layer `48`；详见 §5.8.3）；启用与历史抽屉/对话面板同等的 **Regular 玻璃 + Web Frosted Occlusion Shield**（`backdrop-filter: blur(28px) saturate(185%)`，Light `rgba(252,252,253,0.82)` / Dark `rgba(27,29,34,0.82)`，`text-shadow: none`），挂载 `data-hit-region="true"`、`data-hit-id="sd-style-studio"`、`data-corner-radius="18"`、`data-glass-style="regular"`；
- **侧边 `12px` 防遮挡定位与 `ResizeObserver` 动态夹紧**：
  1. 优先计算目标卡片右侧与左侧可用视口净宽，选择更宽一侧以 **`12px` 水平间距**紧贴锚定，**严禁覆盖目标小组件本体**，确保拖动滑块时 100% 所见即所得；
  2. 纵向优先与目标卡片顶缘齐平，底部溢出屏幕时向上贴边夹紧（距屏幕边缘保留 **`16px` 安全边距**）；**必须挂载 `ResizeObserver`** 监听面板高度变化（如从短页签切至更长的「背景图」页签）及目标卡片位置变动，实时重算并夹紧 `top` 坐标，确保底栏按钮（「应用到全部 / 设为全局默认 / 完成」）永不裁切出屏；
  3. 当目标卡片横跨全屏宽度（罕见 `12` 列宽）时，自动退让至卡片正上方或正下方 `12px` 处居中锚定；
  4. **点击外部 `closeWithFlush` 与零闪回**：点击 `z-46` 外部空白区、点击「完成」或按 `Esc`（Level 2）均统一走 **`closeWithFlush`**——先立即提交挂起的防抖样式变更（`widget.updateAppearance`），待 RPC 结算后再清理临时模糊预览态（`onClearPreview`），彻底根除先清预览再等异步落盘造成的闪回旧样式及失败时 `isBlurPreviewing` 永久卡死（失败自动回退并弹出轻提示）；
  5. **目标消失自动回收与对称退场**：当目标 `widgetId` 被删除/归档或发生模式切换时自动关闭回收，杜绝残留全屏非聚焦卡片 `opacity: 0.84` 僵尸暗化；退场态禁用内部按钮键盘聚焦，沿用 §5.6.2 对称动效（进 `160ms` / 退 `120ms`，0ms Flush 移除热区匹配原生 `resolveLifecycleSpec`）；`StyleEffectsTab` 噪点开关默认值与 `resolveWidgetAppearance` 严格对齐。

#### 11.1.3 三段式面板结构、实时预览与安全护栏

顶栏展示 `外观与风格` 标题 + 目标组件名微标 + 右侧「恢复默认」轻按钮，下方采用紧凑 3 段胶囊切换栏（`风格` · `背景图` · `微效`，高 `28px`，零嵌套模糊）：

| 分段页签 | 控件清单与精确交互规格 |
| :--- | :--- |
| **`风格`** | · **7 套风格视觉缩略卡**（2 列微缩预览网格，单卡高 `58px`，圆角 `10px`，直观呈现清玻璃/氛围图/极光/重彩/杂志/暖纸/极客点阵缩影，选中态 `1.5px` 强调色描边 + 右上角实心对勾）；<br>· **强调色覆盖色点条**（`跟随系统` + 6 枚精选高对比语义色点 + 自定义 Hex 输入）；<br>· **圆角风格分段**（`默认 22px` / `紧凑 16px` / `利落 12px`）与 **内容密度分段**（`紧凑` / `舒适` / `舒展`） |
| **`背景图`** | · **图片源快捷条**：「本地选图…」（调原生 `NSOpenPanel`）+ **12–16 张内置精选氛围图缩略条**（单枚 `48×36px` 圆角 `8px` 横向滚动）+ **AI 一句话生成氛围图输入框**（输入如「深夜雨后霓虹玻璃散景」回车触发 `style_widget` / `LLMGateway.generateImage`，内嵌 `1800ms` 微光流光条与取消钮）；<br>· **光学微调双滑块**：`模糊度`（`0–40px`，推荐刻度 `22px` 吸附触发 `.alignment` Haptic）与 `通透度`（`0.25–1.0`，推荐刻度 `0.68`）；<br>· **安全暗角自动护栏（Safe Vignette Guardrail）**：提供 `自动（WCAG 护盾）` / `轻` / `中` / `浓` 四档护盾与 `暗角强度` 滑块；底层硬锁定 `scrimOpacityFloor >= 0.20`，当用户将模糊或透明度推向可读性临界值时，护盾微标亮起翡翠盾牌提示「已自动保持 ≥ 4.5:1 可读护盾」，绝不允许文字塌陷；<br>· **焦点微调九宫格 / 拖拽点**（调整 `focalPoint { x, y }`）与 `墨水极性` 分段（`自动` / `亮字` / `深字`） |
| **`微效`** | · 独立开关行（零模糊内衬行）：`显示顶栏标签`（`showEyebrow`）、`顶部彩色饰条`（`topAccentBar`）、`防色带胶片噪点`（`grainOverlay`）、`光标追光与 3D 微倾`（`cursorSpecular`）；<br>· **边框风格分段**（`镜面` / `发丝线` / `微光` / `无边`） |

#### 11.1.4 60fps 瞬态预览、全桌错峰换装与 AI `style_widget` 联动
- **60fps 瞬态预览 + `250ms` 落盘**：拖动滑块或点击预设时，前端以纯内存态零延迟刷新目标卡片（模糊度拖动使用 §10.1.1 单元素 `filter` 预览）；停止操作 **`250ms`** 后防抖落盘调用 `widget.updateAppearance` RPC 并由原生后台完成 CoreImage 重烘焙无感替换；
- **全桌批量换装与 3 秒撤销**：底栏提供「应用到全部」与「设为全局默认」轻胶囊；点击「应用到全部」时，全桌面小组件按对角线网格坐标执行 **`min((x + y) * 24ms, 240ms)` 错峰换装波浪**（`reducedMotion: true` 切为 `0ms` 同步切换），同时在底部弹出 **`3000ms` 撤销轻提示**（`已将「朦胧氛围图」应用至 N 个组件 · 撤销`），一键还原全部组件原 `appearance`；
- **AI `style_widget` 一句话换肤生图联动**：用户在 HUD Smart Prompt Bar 或对话助手输入如「把天气卡换成温暖的雨后京都氛围图并把全桌调成暖纸风」时，Agent 直接调用第 16 号轻量工具 **`style_widget`**（**不重写任何组件 HTML**），毫秒级下发 `appearance` 变更或调用三通道生图，并自动写入 `TurnCheckpoint`，支持对话气泡底栏「↩ 撤销此次调整」一键回滚。

---

### 11.2 小组件与 Rust 插件全链路交互体验规范（衔接 `ADR-0009`）

#### 11.2.1 生成编译期 — 桌面「锻造骨架卡（Ghost Forge Card）」

消除 Rust 插件编译期间 10–30 秒的“黑盒等待焦虑”：当 Agent 触发 `design_rust_plugin_widget` 并预分配网格槽位时，**改用 `findNearestFreeRectAvoidingCenter` 探测真实空闲网格槽位**（绝不硬编码探测 3 格导致直接重叠藏在已有组件后面；若整桌无空位则浮于明确独立提示层），以 `260ms` 淡入一张 **Ghost Forge Card**（复用 `.sd-glass-subtle` 外壳 + 轻柔靛蓝呼吸边框，挂载原生玻璃热区，矮屏下内部步骤列表开启 `.sd-widget-scroll` 轻滚防步骤 5 裁切，严禁嵌套 `backdrop-filter`）：

1. **5 阶段紧凑进度流**（纵向或紧凑步进胶囊，当前活跃步配脉动强调点，已完成步呈翡翠绿对勾）：
   - ① **`规划协议`**（输出 `dataContract`、`samplePayloads` 与 `commandContract`）
   - ② **`编写 Rust`**（基于纯 `std` `sd_plugin_sdk` 生成源码）
   - ③ **`静态审计`**（`CrossContractVerifier` + 词法 `RustCodeAuditor` 0ms 体检）
   - ④ **`编译中 (04.2s)` / `自动修复 1/2`**（右侧常驻 `SF Mono tabular-nums` **实时秒表计时**，每 `100ms` 刷新；`reducedMotion: true` 改 `1000ms` 刷新；若命中编译错误触发锁 HTML 仅修 Rust，状态自动切换 `自动修复 1/2`）
   - ⑤ **`生成液态玻璃界面`**（离屏 `samplePayload` 实景视觉审校与精修）
2. **多端文案同频**：`PromptStatusPill`、对话面板 Live 态 `.sd-trace-tool` 与回退态 `.sd-tool-chip` 实时镜像当前阶段名称与 `SF Mono tabular-nums` 等宽秒表耗时，任一阶段失败立即平滑转化为可诊断错误态。

#### 11.2.2 授权门禁升级 — 「先看长相，透明授权」

彻底废除 `pending_approval` 直接用文字审批卡遮死小组件界面的旧模式：

| 交互层 | 精确视觉与信息架构规范 |
| :--- | :--- |
| **1. 真实 Mock 预览层** | 在**绝不提前执行未授权 Rust 二进制**的前提下，卡片本体直接注入已通过契约校验的 `samplePayloads`，完整渲染真实的小组件液态玻璃界面与 Bento 排版，让用户一眼看清小组件长相与信息密度 |
| **2. 顶部 `28px` 待授权琥珀浮带与 `2×2` S 卡片 `flex-wrap` 防裁切** | 紧贴卡片内顶缘悬浮（高 **`28px`**，圆角 `9999px` 或顶边内嵌，零 `backdrop-filter`）：<br>· Light 底 `rgba(147,80,0,0.14)` 边 `0.5px solid rgba(147,80,0,0.34)` 文 `#6E3500`；<br>· Dark 底 `rgba(255,196,119,0.16)` 边 `0.5px solid rgba(255,196,119,0.36)` 文 `#FFE2A8`（全态对比度 **≥ 5.0:1**）；<br>· 左侧呈现琥珀盾牌 + `模拟预览 · 待授权运行`，右侧紧跟 `22px` 高蓝宝石胶囊 **`审查并启用`** 与次级 icon 按钮 **`移除`**；<br>· **门禁按钮行 `flex-wrap` 防裁切红线**：待授权、编译失败、运行异常或熔断态卡片中的 `.sd-plugin-gate-actions` 操作区**强制开启 `display: flex; flex-wrap: wrap; gap: 6px;`**（并在 `2×2` S 尺寸窄宽下允许自然折行或窄卡单列矩阵），确保「审查并启用 / 批准并运行」「回滚上一版本」「AI 一键诊断修复」「移除」全部操作按钮 100% 完整可见可点，绝不被左右边界裁切 |
| **3. 侧边 `340px` 安全审查 Popover（`z-48` · 点击外部关闭 · `ResizeObserver` 夹紧）** | 点击「审查并启用」后，按 §11.1.2 防遮挡侧边 `12px` 算法弹出宽 **`340px`**、最大高 **`480px`** 的 **Security Review Popover**（位于语义层 **`z-48`** + **`z-46`** 点击外部捕获层，彻底解决 `2×2` S 卡片空间局促问题；启用 `.regular` + Web Frosted Occlusion Shield，`data-hit-id="sd-plugin-review"`）：<br>· **`ResizeObserver` 防裁切与插件态隔离**：必须挂载 **`ResizeObserver`**（展开源码或 Diff 区块导致面板增高时即时重算并夹紧 `top`，保证底栏「批准并运行 / 保持预览 / 拒绝并移除」永不溢出屏幕底部）；组件挂载 **`key={plugin.id}`** 彻底隔离切换插件时的源码展开与日志状态；支持点击外部空白处与 `Esc`（Level 3）关闭、目标插件移除自动回收，以及 `useAnimatedSnapshot` 对称退场同步原生 `resolveLifecycleSpec`；回滚成功弹出轻提示 Toast 并刷新/收起审查窗；<br>· **「允许 / 严禁」双栏能力对比矩阵**：左栏（翡翠绿 `safeEmerald` 徽标）明确列出本插件申请的能力与**完整可读路径/命令白名单**（**严禁折叠隐藏在 `title` tooltip 中**）；右栏（中性冷灰锁标）明示已被 `RustCodeAuditor` 与运行时封堵的禁区（如 `无写盘权限`、`无外网访问`、`无危险 Shell`）；<br>· **权限联动源码高亮**：下方内嵌等宽代码审查区（`SF Mono 11px / 16px`，`field` 柔底，零模糊）；**点击左栏任意权限胶囊时，源码区自动平滑滚动并琥珀高亮对应的系统调用/命令代码行**；<br>· **迭代升级 Diff 视图**：当对已安装插件执行 AI 微调或版本更新时，代码区默认切换为 **Unified Diff 视图**（翡翠绿 `+` 新增行 / 珊瑚红 `-` 删除行），无需从头通读全文件；<br>· **底部决策栏**：主钮 **`批准并运行`**（蓝宝石渐变胶囊，触发 `.levelChange` Haptic）+ 次钮 **`保持预览`** + 危险钮 **`拒绝并移除`** |

#### 11.2.3 运行期双向交互状态机（`window.SmartDesktop.plugin.invoke`）

所有通过沙箱统一双向 API **`window.SmartDesktop.plugin.invoke(command, params, opts)`** 触发的控件（按钮、开关、操作行、刷新器）均按单控件粒度隔离状态，遵循以下量化微交互状态机：

| 状态阶段 | 精确时序与视觉反馈规格 | 防错与无障碍要求 |
| :--- | :--- | :--- |
| **乐观更新（`0ms`）** | 标记 `optimistic: true` 的轻量切换（如暂停计时、开关过滤项）在点击瞬间 **`0ms`** 即时翻转控件视觉态，不等子进程往返 | 后台维护调用前快照以便失败精准回滚 |
| **延迟微光加载（`180ms`）** | 调用发起后 **`0–180ms`** 保持安静不闪动（过滤掉绝大多数 `< 50ms` 的本地 Rust 响应，彻底杜绝快请求闪烁）；仅当耗时超过 **`180ms`** 时，该控件表面才切入克制的 `1400ms` 倾斜微光扫描态并置轻禁用 | 同控件携带**幂等防抖键（`idempotencyKey`）**，未决期间自动吞掉重复连点 |
| **高影响动作原地二次确认（`mutating: true`）** | 对 `manifest.commands` 声明 `mutating: true` 的破坏性/写操作指令（如停止 Docker 容器、清理缓存），首次点击不弹打断性系统模态框，按钮原地丝滑变形为 **`3000ms` 琥珀/珊瑚确认态**（`再次点击确认 (3s)` + 底部 `2px` 线性倒计时细条），3 秒内再次点击才真正下发 `plugin.invokeCommand`，超时自动无感还原 | 触发首次点击轻 `.alignment` Haptic；确认执行触发 `.levelChange` Haptic |
| **失败弹簧回滚与轻颤** | 当 RPC 返回错误或超时（`<= 30s`），乐观态控件立即回滚至调用前状态并执行 **`±3px` 水平微颤**（`260ms`，3 次衰减振荡：`0 → -3px → +3px → -2px → +2px → 0`），同时触发双击轻 `.generic` 拦截触觉并在控件邻近呈现 1 行珊瑚红内联错误提示 | `reducedMotion: true` 禁用水平微颤，改以 `1px` 珊瑚红静态边框高亮 `1200ms` + 明确错误文字 |
| **数据陈旧预警与「AI 一键诊断修复」** | 当插件连续超过 `3× interval` 未产出新帧或心跳超时，顶标状态点切为琥珀色并显示 `数据已停更 · Xm 前`；若进入 `compile_error` / `runtime_error` / 熔断态，错误视图严格拆分为 **「1 句人话根因 + 可折叠等宽日志」**，并提供主按钮 **「AI 一键诊断修复」**（点击直接呼出 HUD 并将报错摘要 + `main.rs` 注入对话助手自动修编）及次按钮 **「回滚至上一版本」**（调用 `plugin.rollback` 零编译恢复最近 3 个已批准快照之一） | 彻底消灭满屏原始 Rust stacktrace 劝退普通用户 |

#### 11.2.4 可视化插件参数 Inspector（3D Flip / 侧边 Popover + `plugin.updateConfig`）

基于插件 `manifest.json` 声明的轻量 `configSchema`（复用 `PluginFieldSpec`：`string | integer | number | boolean | enum | path`），宿主自动生成零代码可视化调参面板，并通过 `window.SmartDesktop.plugin.getConfig()` / `onConfigChange(cb)` 与沙箱同步：

- **双形态自适应承载与编辑态防翻转死锁**：
  - **非编辑态 M / L 尺寸卡片（宽 `>= 4` 列且高 `>= 2` 行，且参数 `<= 4` 项）**：桌面常态右键「插件参数…」或 HUD 快捷键 `⌘,`，执行 **M6 `360ms` 3D Fluid Flip** 原地翻转至卡片背面呈现参数面板；
  - **编辑态（任何尺寸） / S 尺寸卡片（`2×2`） / 参数 `> 4` 项**：**统一弹出宽 `280px` 的侧边 `PluginInspectorPopover`**（按 §11.1.2 防遮挡侧边 `12px` 算法锚定，位于语义层 **`z-48`** + **`z-46`** 点击外部捕获层，`.regular` + Web Frosted Occlusion Shield，`data-hit-id="sd-plugin-inspector"`），**彻底根除编辑态点击右上角插件参数齿轮后背面落入 `inert` / `pointer-events: none` 导致连「返回正面」都无法点击的死锁**，并确保控件舒展不挤压；
- **点击外部 `closeWithFlush`、`ResizeObserver` 动态夹紧与 `key` 状态隔离**：
  - `PluginInspectorPopover` 挂载 **`ResizeObserver`**（展开最近 30 条日志区时即时重算并夹紧 `top`，底栏「完成 / 日志 / 回滚」永不裁切）、挂载 **`key={plugin.id}`** 隔离不同插件的日志与展开状态；
  - 点击外部空白、点「完成」、按 `Esc`（Level 3）或组件卸载前，**强制先 flush 挂起的 `300ms` 防抖配置（`plugin.updateConfig`）**防止 300ms 内快速关闭丢参数，且后台无变更 `state.snapshot` 推送严禁冲掉用户输入中的表单草稿；目标插件消失或模式切换时自动回收，并补齐 `useAnimatedSnapshot` 对称退场同步原生 `resolveLifecycleSpec`；
- **声明式控件映射与 `300ms` 热更新**：
  - 刷新频率 → 分段胶囊（如 `1s` / `5s` / `30s` / `60s`）；数值范围 → 带实时 `SF Mono` 读数滑块；布尔 → 紧凑开关；枚举 → 分段/下拉；`path` → 等宽路径显示 + 「选择…」按钮（调原生 `NSOpenPanel`）；
  - 任意参数修改经 **`300ms` 防抖**直接下发 **`plugin.updateConfig`** RPC，经子进程 `stdin` 热推送 `config.updated` 帧，**免重启、免重编译**即时生效；
- **常驻运维底栏**：Inspector 底部固定高 `32px` 细分隔状态栏，横向展示 `运行状态圆点` + `最近采样耗时`（`SF Mono tabular-nums`，如 `14ms`）+ 折叠按钮 `日志 (30)`（展开可查看由 `plugin.getLogs` 拉取的最近 30 条轮转日志）+ `快照回滚` 入口。

---

### 11.3 七大高阶微动效（M1–M7）、原生触觉反馈全映射与防穿帮四铁律

#### 11.3.1 M1–M7 高阶微动效量化规格表

| 编号 | 特效名称 | 时长与缓动曲线 | 精确视觉与交互参数 | 作用层与隔离边界 |
| :---: | :--- | :--- | :--- | :--- |
| **M1** | **双层光标追光平滑淡出** | 离焦淡出 **`240ms ease-out`**（替代旧版瞬间闪灭） | 在 §1.6.1 `1px` 镜面边框追光（`220px` 径向光弧）基础上，叠加极轻表层折射光斑（`radial-gradient(280px circle at var(--sd-ptr-x) var(--sd-ptr-y), rgba(255,255,255,0.055), transparent 68%)`，Dark `0.055` / Light `0.09`）；通过独立的 `--sd-ptr-opacity`（`0 ↔ 1`）做 `240ms` 平滑淡入淡出，彻底消灭指针移出瞬间的闪烁跳变；**编辑态与拖拽态自动关闭** | 仅作用于外层伪元素 `::before` / `::after`（`pointer-events: none`）；沙箱 `<iframe>` 内以 **`30fps`（`33ms`）节流**透传相对指针坐标至宿主 |
| **M2** | **微距 3D 磁吸倾斜与景深视差** | 跟随 `140ms ease-out`；离焦回正 **`280ms cubic-bezier(0.22, 1, 0.36, 1)`** | 桌面非编辑/非拖拽悬浮时，按指针相对卡片中心偏移映射最大倾角严格克制在 **`±2.0deg`**（`perspective(900px) rotateX(ry) rotateY(rx)`）；卡片内主标题/英雄数字叠加 **`±2px`** 微距平移视差（`translate3d(px, py, 0)`），克制优雅绝不眩晕 | **仅作用于内部 `.sd-widget-content-frame`**；外层与原生 `NSGlassEffectView` 对齐的壳体严禁施加任何 3D 旋转 |
| **M3** | **Odometer 数字滚动 & 状态呼吸** | 数字滚轮 **`240ms cubic-bezier(0.22, 1, 0.36, 1)`**；新帧微闪 **`420ms ease-out`** | 高频数值指标（CPU、端口数、倒计时、余额）按位垂直滚轮切换（强制 `SF Mono` + `tabular-nums`，零水平抖动）；Rust 插件每次新信号帧到达时，顶标状态圆点触发一次克制的 **`420ms`** 亮度微闪（`opacity: 0.65 → 1.0 → 0.72`），传递“活数据”呼吸感；窗口被全屏遮挡或不可见时自动暂停 | 纯 GPU `transform: translateY(...)` 与 `opacity`，零 layout 回流 |
| **M4** | **拖拽速度惯性倾角 & 吸附光晕** | 惯性阻尼归零 `220ms ease-out`；跨格脉冲 `180ms`；松手落位 **`260ms`**（衔接 §5.6.1 #3） | 拖拽卡片移动时按瞬时水平速度 `vx` 映射克制摆角 **`clamp(vx * 0.08, -2.2deg, +2.2deg)`**；`SnapPreviewGhost` 跨格吸附时触发一次 `180ms` 强调色边微亮脉冲，并在虚框右下角呈现紧凑 **`SF Mono` 网格尺码角标**（如 `4×2`，高 `18px`，胶囊圆角，零 `backdrop-filter`） | 仅作用于拖拽态 Web 视觉体；松手后零缝隙衔接 §5.6.1 `260ms` FLIP 吸附落位 |
| **M5** | **macOS 原生触控板 Haptics 全映射** | 瞬时硬件触觉（双击拦截间隔 **`70ms`**） | 详见 §11.3.2 全场景触觉映射表，统一复用 `NativeHapticFeedback` 并自动受 `reducedMotion` 守卫 | 纯原生 `NSHapticFeedbackManager` 调用，零 Web 帧率开销 |
| **M6** | **卡片正反面 Fluid Flip** | 总时长 **`360ms`**（前段 `180ms cubic-bezier(0.4, 0, 1, 1)` + 后段 `180ms cubic-bezier(0, 0, 0.2, 1)`） | 正反面切换分两段执行：前半程 `rotateY(0deg → 90deg) scale(1 → 0.96)`，于 `180ms` 中点零闪屏切换至背面 Inspector DOM，后半程 `rotateY(-90deg → 0deg) scale(0.96 → 1)`（配合 `perspective: 1100px; backface-visibility: hidden`） | **翻转全周期为外层挂 `data-hit-untransformed="true"` 锁死原生底座矩形**，防原生玻璃跟随压扁穿帮 |
| **M7** | **Desktop ↔ HUD 聚光环** | 焦点切换 **`180ms ease-out`** | 聚焦单张卡片进行微调、审查或样式定制时，画布其余非目标卡片柔和退暗至 **`opacity: 0.84`**，目标卡片外缘亮起 **`1.5px` 强调色聚光环**（`0 0 0 1.5px color-mix(in srgb, var(--sd-accent) 72%, transparent), 0 0 20px -4px color-mix(in srgb, var(--sd-accent) 28%, transparent)`） | 非目标卡仅改 `opacity`，零 `filter`、零重绘、零修改热区几何 |

#### 11.3.2 `NativeHapticFeedback` 全场景触觉映射表（M5）

| 触觉模式（`NSHapticFeedbackManager.FeedbackPattern`） | 触发交互场景清单 | 体感定位 |
| :--- | :--- | :--- |
| **`.alignment`**（清脆磁吸对位） | 拖拽/缩放跨网格吸附；样式工坊模糊度/通透度滑块划过推荐刻度（`22px` / `0.68`）；卡片锁定/解锁；`mutating` 动作首次点击进入 3 秒待确认；智能堆叠 `400ms` 合并触发；`⌘L` 快捷键切换锁定 | 精准机械刻度感 |
| **`.generic`**（轻盈确认反馈） | 常规按钮确认点击；历史抽屉收纳/恢复；`action.invoke` 快捷启动 Finder / 编辑器 / 终端；Style Studio 应用预设；`Tab` 聚光环切换 | 柔和日常触达 |
| **`.levelChange`**（层级跃迁反馈） | 批准并运行 Rust 插件；卡片 3D Fluid Flip 正反面翻转完成；Finder 拖图松手设为模糊底图；AI `style_widget` / 美化布局执行成功；迷你胶囊折叠/展开 | 明显状态跃迁确认 |
| **双击轻 `.generic`（间隔 `70ms`）** | 试图拖拽/修改已锁定卡片被拦截；`window.SmartDesktop.plugin.invoke` 指令执行失败回滚；权限审核拒绝/非法文件拖放拦截 | 克制无声的触觉警示 |

#### 11.3.3 与 `HitRegion` 点击穿透及 `NativeGlassBackdropView` 的防穿帮四铁律

1. **铁律一：边界几何与内部视觉严格分离**：外层 `.sd-glass-card` 只承载与底层原生 `NSGlassEffectView` 1:1 精确贴合的 2D 网格框与热区测量边界；**M2 3D 磁吸倾斜（`±2.0deg`）与景深视差（`±2px`）绝对隔离在内部 `.sd-widget-content-frame`**，彻底杜绝 3D 透视旋转导致卡片四角超出或脱离原生玻璃底座穿帮。
2. **铁律二：翻转期间热区冻结锁死（`data-hit-untransformed="true"`）**：M6 3D Fluid Flip 的 `360ms` 全周期内，外层节点必须标注 **`data-hit-untransformed="true"`**，热区上报器上报翻转前的原始未变换布局矩形，原生 `NativeGlassBackdropView` 保持恒定尺寸与圆角静止承托，杜绝原生玻璃底座随 `rotateY` 被横向压扁、闪烁或引发点击穿透异常。
3. **铁律三：沙箱 `iframe` 指针坐标 `30fps` 节流透传**：鼠标进入沙箱 `<iframe>` 后原生宿主收不到 `mousemove`，由沙箱内轻桥脚本以 **`30fps`（间隔 `>= 33ms`）节流**经 `postMessage` 仅上报相对坐标 `{ rx, ry }` 供外层 M1 光标追光与 M2 内部倾斜平滑接续；进入编辑态、拖拽态或 `reducedMotion: true` 时立即注销监听，零消息洪水。
4. **铁律四：单卡激活合成层预算（VRAM 与 60fps 守卫）**：任意时刻全桌面最多仅允许 **`1` 张当前激活交互（悬停/倾斜/翻转/拖拽）的卡片**挂载 `will-change: transform`，严禁给全桌所有静态小组件常驻 `will-change: transform`；交互结束 **`300ms`** 后立即撤销 `will-change` 释放 GPU 合成层显存。

#### 11.3.4 `reducedMotion: true` 完整降级矩阵（M1–M7 & Haptics）

| 动效 / 触觉项 | `reducedMotion: true` 降级行为（强制执行） |
| :--- | :--- |
| **M1 双层光标追光** | 完全禁用 rAF 指针跟踪、边框径向追光与表层光斑，悬停仅保留静态 1px 细描边微亮 |
| **M2 3D 磁吸倾斜与视差** | 完全禁用 `rotateX/rotateY` 与 `±2px` 视差，锁定 `transform: none` |
| **M3 Odometer 滚动 & 状态呼吸** | 数字直接瞬时跳变（保留 `SF Mono tabular-nums`）；插件新帧到达不播微闪，仅更新静态时间戳 |
| **M4 拖拽惯性倾角 & 吸附脉冲** | 禁用拖拽速度摆角（恒为 `0deg`）与吸附脉冲，仅保留静态虚框与右下角 `4×2` 尺码角标 |
| **M5 原生触控板 Haptics** | 全部触觉反馈（`.alignment` / `.generic` / `.levelChange` / 双击拦截）由 `NativeHapticFeedback` 统一静默跳过 |
| **M6 卡片正反面 Fluid Flip** | 跳过 `rotateY` 3D 翻转，改用 **`120ms linear` 纯透明度交叉淡切**正反面内容 |
| **M7 Desktop ↔ HUD 聚光环** | 保留 `opacity: 0.84` 焦点退让与 `1.5px` 强调色静环，过渡缩为 `120ms linear` 无缩放 |
| **辅助微动效（封面淡变 / 错峰换装 / 失败轻颤）** | 动态封面 `320ms` 淡变切瞬时切换；全桌 `24ms` 错峰归 `0ms`；失败 `±3px` 轻颤改静态珊瑚红边框高亮；Ghost Forge 秒表降频为 `1000ms` 跳动 |

---

### 11.4 高阶桌面美学与交互创意规范（纳入 V0.4+ 演进蓝图）

以下 **9 项高阶桌面美学与交互能力** 均严格遵循单层模糊、≤ 38% 覆屏与无障碍降级红线，作为 V0.4+ 持续演进的标准视觉与交互蓝图：

| # | 创意能力 | 核心机制与量化视觉规格 | 性能与无障碍边界 |
| :-: | :--- | :--- | :--- |
| **1** | **壁纸光谱谐振**<br>（Wallpaper Harmonic Palette） | 复用原生现有 `wallpaperSampleSize = 64` 壁纸采样，顺带提取 1 枚主色 + 2 枚邻近色（色相差 `±28deg`、饱和度夹紧 `[0.28, 0.62]`）；在设置开启「跟随壁纸氛围」后，全桌 `aurora_mesh` / `tinted_frost` 与 `1px` 镜面高光自动冷暖谐振 | 仅随壁纸切换触发一次低频计算，零帧率成本；WCAG 护盾仍强制 ≥ 4.5:1 |
| **2** | **动态封面跨卡 `12%` 镜面微晕染**<br>（Ambient Media Bleed） | 音乐/播客等动态封面插件切歌时，除本卡 `320ms` 双槽模糊封面淡变外，提取低饱和封面主色以严格上限 **`12%`** 混入全桌其余卡片的 `1px` `::before` 镜面描边，赋予整张桌面统一环境光呼吸感 | 仅改 1 个 `:root` CSS 变量，零 DOM 重排；`reducedTransparency: true` 禁用 |
| **3** | **昼夜光学角度节律**<br>（Circadian Specular Angle） | 每 **`30 分钟`** 依本机当地时间推算太阳方位，静默步进更新 `--sd-specular-angle`（清晨 `118deg` → 正午 `135deg` → 黄昏/夜间 **`165deg`**），让所有玻璃卡片斜角高光随昼夜自然流转 | 离散低频更新，**零动画帧、零 GPU 持续占用** |
| **4** | **焦点景深微退让**<br>（Focus Ambient Recede） | 打开样式工坊、安全审查 Popover、侧边 Inspector 或在 HUD 聚光单卡时，其余非聚焦卡片统一以 `180ms ease-out` 柔和退暗至 **`opacity: 0.84`**，聚焦主次立判 | 严禁对背景卡片加 `filter: blur(...)`，仅调整 `opacity`，零重绘、零热区变动 |
| **5** | **迷你胶囊折叠态**<br>（Zen Pill Collapse `42px`） | 双击任意小组件顶标（统一覆盖含 `QuickNote` 暖金顶带在内全部卡片，或右键「折叠为迷你胶囊」），卡片原地收缩为高 **`42px`**、圆角 **`9999px`**（原生底座 `cornerRadius: 21`）的精致液态玻璃胶囊，仅保留语义图标 + **1 枚核心指标**（如 `CPU 24%` / `专注 18:45`）；双击或点展开微钮还原原网格尺寸；<br>· **外观预设与悬停严格对齐**：`ZenPillCollapsedSurface` 同步继承卡片 `appearance` 预设背景/护盾（如 `warm_paper` 保持暖纸底、`frosted_photo` 保持暗护盾亮字，杜绝退化为透明无底漂浮文字）与 `data-card-ink` 墨水极性；悬停时 Web 与原生底座严格对齐（统一接入 `.sd-widget-hovered` 或显式禁用原生独立鼓大），折叠/展开采用柔和匹配过渡杜绝圆角拉扯畸变；<br>· **编辑态与生命周期联动**：进入编辑态时迷你胶囊保留编辑轮廓、左上锁圆标与 `grab` 拖拽且**禁用单击展开**；打开样式工坊/插件参数自动展开胶囊确保所见即所得；组件归档/删除自动清理折叠态记录 | 瞬间释放桌面壁纸空间；`reducedMotion: true` 瞬时切换尺寸 |
| **6** | **智能小组件堆叠**<br>（Smart Widget Stack） | 编辑态下将两枚**同网格尺寸**小组件重叠悬停 **`400ms`**，触发 `.alignment` 触觉与强调色合并光环提示，松手合并为单槽位堆叠卡；桌面态悬停滚动滚轮（或点击右侧 `4×4px` 微型圆点指示条）以 `220ms` 垂直丝滑切换卡片 | 在严守 ≤ 38% 覆屏红线下将桌面信息容量翻倍；内部仍保持单层清晰呈现、零重叠透字 |
| **7** | **情境桌面套装**<br>（Workspace Scenes） | 支持创建并一键切换命名桌面套装（如 `专注编码` / `灵感设计` / `午休放松`），打包保存一组组件显隐、网格布局与预设风格；切换时以 `24ms` 错峰平滑过渡并附带 `3000ms` 撤销轻提示 | 复用现有持久化布局快照与 `TurnCheckpoint` 机制，零额外常驻进程 |
| **8** | **HUD 快捷键聚光**<br>（Keyboard-First Quick Focus） | 呼出 HUD 后支持纯键盘高效操控：**`Tab` / `Shift+Tab`** 按从左到右、从上到下顺序轮切 M7 聚光环；**`⌘,`** 直接原地翻转/打开当前焦点卡片的插件参数 Inspector 或样式工坊；**`⌘L`** 一键切换焦点卡片锁定/解锁状态（配 `.alignment` Haptic） | 全链路具备清晰 `focus-visible` 与聚光环高亮，完整适配键盘用户 |
| **9** | **`Drop-to-Canvas` 跨边界一拖即用** | 统一桌面拖拽交互语法：① 拖本地图片至任意卡片 → 仅合法图片亮起 `2px` 强调接收环（全局 `dragend`/`drop`/`blur` 清理防卡死，沙箱 `iframe` 协同放行），**松手经受控 `inline_data` 直达原生预烘焙（免弹二次 `NSOpenPanel`）**并打开样式工坊；② 拖 `.rs` 单文件或 Cargo 插件目录至桌面空白网格 → 自动扫描静态审计、调用便携 Rust 工具链编译并在落点弹出 Mock 预览授权审查卡 | 拖拽文件全量经 AppKit/信任边界校验 MIME/魔数与体积上限，严格阻断不可信前端路径访问 |

---

## 12. V0.4+ 多风格、模糊底图与全站交互 QA 视觉验收红线清单（衔接第 8 节）

QA 在 `tests/visual/` 视觉回归与真机验收中，除继续 100% 守卫第 8 节既有的 24 条基线红线与第 9.6 节原生窗口 6 条验收要点外，凡涉及 V0.4+ 多风格预设、模糊感背景图片、样式工坊、Rust 插件全链路交互、全站浮层仲裁或 M1–M7 高阶微动效的变更，须逐项核验以下 **13 条增量红线（#25–#37）**（任一条未达标即拦截合并）：

25. **[7 风格 × 4 态完整视觉基线矩阵]** 在 `1440×900` 基准视口下覆盖 **`7` 套预设（`liquid_glass` / `frosted_photo` / `aurora_mesh` / `tinted_frost` / `editorial_mono` / `warm_paper` / `neon_telemetry`）× `4` 种系统态（Dark / Light / `reducedTransparency: true` / `reducedMotion: true`）** 共 28 组状态核验：每套预设准确输出对应 `data-widget-preset`、`cornerRadius`（`22 / 16 / 12`）与原生 `glassStyle`（`warm_paper` 及 `frosted_photo` `opacity >= 0.88` 准确切 `none`），常规态对比度全员 **≥ 4.5:1**，`reducedTransparency: true` 下全部切换为 100% 不透明高对比实面（通用预设 **≥ 6:1**，`frosted_photo` 实面 **≥ 7:1**）且零残留透明图片或噪点层。
26. **[纯白雪景极限对比度、`data-card-ink` 极性防发黑与 6 类 Schema 深底图亮字对齐]** 注入高光极限测试图（纯白雪景照，`p90Luminance >= 0.94`）至 `frosted_photo` 卡片时，主色护盾透明度 $\alpha_{\min}$ 确定性收敛至 **`0.72`**（叠方向渐晕），经合成像素取色核验主文本对比度 **≥ 10.5:1**、次文本及沙箱 `.sd-btn`/`.sd-bento-tile` 对比度 **≥ 4.8:1**（严格 **≥ 4.5:1**）；在 **macOS Light 模式 + 深色模糊写真图**组合下，外层卡片与沙箱 `<iframe>` `<html>` 同步注入 `data-card-ink="light"` 与 `data-has-backdrop="true"`，不仅沙箱自动切亮墨水，**全部 6 类内置 Schema 组件（`project_pods` / `dev_ports` / `context_brief` / `inbox_dock` / `quick_note` / `blocks`）同步切换 §10.4.3 暗色半透内衬（`rgba(12,16,24,0.34)`）与高对比亮色徽章/8 档 Dark 框架色组**，严禁残留白底叠白字或黑字沉底不可读；`scrimOpacityFloor < 0.20` 的非法值在信任边界被强制夹紧至 `>= 0.20`。
27. **[零嵌套 `backdrop-filter` 静态与真机双轨性能红线]** 全 DOM 巡检与真机验证确认：① 静态常态下 `frosted_photo` 的 Layer 1 `<img>` 严格保持 **`filter: none`**（消费 CoreImage 预烘焙 `256–320px` WebP，路由匹配 `smartdesktop://assets/<assetId>`），且 Layer 2/3/4 全部子元素及沙箱 `<iframe>` 内部全员 **`backdrop-filter: none`**；② 样式工坊拖动模糊度滑块时，**仅允许单个 `.sd-card-backdrop-img` 元素使用 CSS `filter: blur(...) scale(1.14)`**，绝对禁止新增任何 `backdrop-filter`，松手重烘焙完成后自动恢复 `filter: none`；③ `SandboxCodeAuditor` 静态拦截沙箱 HTML 中任何非 `none` 的 `backdrop-filter` 声明。
28. **[3D 倾斜 / 翻转零原生底座穿帮与单卡合成层预算]** ① 悬停触发 M2 3D 磁吸倾斜（`±2.0deg`）与 `±2px` 景深视差时，验证倾斜变换**仅存在于内部 `.sd-widget-content-frame`**，外层 `.sd-glass-card` 保持 `transform: none` 与底层 `NSGlassEffectView` 四角 100% 严丝合缝、零露边穿帮；② M6 `360ms` 卡片正反面翻转全周期内，外层节点准确标注 **`data-hit-untransformed="true"`**，上报未变换矩形，真机原生玻璃底座保持静止完整、零压扁闪烁；③ 全画布任意时刻挂载 `will-change: transform` 的卡片数 **`<= 1`**，交互结束 `300ms` 后干净释放。
29. **[双 Host 受控资产路由与离屏视觉审校闭环]** 验证 `smartdesktop://assets/<assetId>` 在生产 `WKWebViewHost` 与离屏 `OffscreenVisualVerifier` 中均正常加载模糊底图 WebP（拦截含 `..` / 多段路径 / 非白名单扩展名的非法请求），确保 AI 视觉评审截图真实呈现模糊背景图与前景对比度；动态封面（`plugin_signal`）更新时执行 `320ms` 双槽平滑交叉淡变且沙箱 `<iframe>` `STRICT_CSP` 保持零放宽。
30. **[样式工坊 Popover、点击外部 `closeWithFlush`、`ResizeObserver` 防裁切与 Finder `inline_data` 拖图直达]** ① 右键「外观与风格…」、编辑态右上角调色盘微标与 Finder 拖图至卡片三大入口均畅通，且 Finder 拖图经 **`inline_data` 直达原生预烘焙、免弹二次 `NSOpenPanel`**（非图片不亮正向框，拖离后无高亮残留）；② Style Studio（宽 `304px`、圆角 `18px`、`z-48`）始终锚定目标卡片侧边 `12px` 处、**零遮挡目标卡片本体**，配备 `z-46` 点击外部捕获层执行 `closeWithFlush`（先 flush 防抖再清预览，消除旧样式闪回），并挂载 **`ResizeObserver`** 确保底排卡片切至「背景图」页签时底栏完整可见不裁切；③ 滑块拖动 60fps 瞬态响应 + 松手 `250ms` 落盘；④「应用到全部」呈现 `24ms` 对角线错峰波浪并弹出带 `OverlayHitShell` 热区的 **`3000ms` 撤销轻提示**；⑤ AI 调用 `style_widget` 换肤/生图不重写组件 HTML 且可通过对话气泡「↩ 撤销此次调整」完整回滚。
31. **[Rust 插件锻造骨架卡、`2×2` 门禁 `flex-wrap` 防裁切与侧边安全审查 Popover]** ① 触发生成 Rust 插件时，通过 `findNearestFreeRectAvoidingCenter` 探测真实空位呈现 5 阶段 **Ghost Forge Card**（不重叠藏在已有卡片后，矮屏可滚动）；② `pending_approval` 态先基于已验真 `samplePayloads` 渲染真实 Mock 预览 + 顶部 **`28px` 待授权琥珀浮带**（对比度 ≥ 5.0:1，零模糊），且门禁操作区 `.sd-plugin-gate-actions` 开启 **`flex-wrap: wrap`** 保证 **`2×2` S 卡片下所有按钮 100% 完整可见可点无裁切**；③ 侧边 **`340px` 安全审查 Popover**（`z-48` + `z-46` 点击外部关闭）挂载 **`ResizeObserver`**（展开长源码/Diff 时底栏不裁切）与 **`key={plugin.id}`** 隔离状态，完整呈现「允许 / 严禁」双栏矩阵（完整可读路径非 tooltip 隐藏）、权限联动高亮源码行及迭代 **Diff 视图**。
32. **[双向 `plugin.invoke` 状态机、编辑态侧边 Inspector 防死锁与配置 flush 热更新]** ① `window.SmartDesktop.plugin.invoke` 满足 `0ms` 乐观更新、`< 180ms` 无闪烁、超过 `180ms` 切柔和微光加载、`mutating: true` 原地 **`3000ms`** 二次确认倒计时、失败弹簧回滚 + **`±3px` 水平轻颤**及幂等防连点；② 插件异常态拆分「1 句人话根因 + 可折叠日志」并配备主按钮「AI 一键诊断修复」（预填草稿消费即清）与快照回滚入口；③ 非编辑态 M/L 卡片支持 `360ms` 背面翻转调参，**编辑态（任何尺寸）与 S 卡片或 `> 4` 项参数统一弹出侧边 `280px` `PluginInspectorPopover`（防翻转死锁）**，配备点击外部 `closeWithFlush`（卸载前 flush 防 `300ms` 内丢配置）、`ResizeObserver`（展开 30 条日志底栏不裁切）、`key={plugin.id}` 与对称退场消除 130ms 原生空玻璃鬼影。
33. **[M1–M5 细节质感与 `reducedMotion` 完整降级]** 验证 M1 光标追光离焦呈 `240ms ease-out` 平滑淡出（非瞬间闪灭）且沙箱内指针以 `30fps` 节流叠加 `iframe` 偏移精确对齐（切编辑态接收 `{ active: false }` 立即熄灭）、M3 Odometer 滚轮无水平跳动、M4 拖拽惯性倾角 `<= ±2.2deg` 且 `SnapPreviewGhost` 右下角呈现清晰 `SF Mono` 尺码角标、M5 四类 `NativeHapticFeedback` 按 §11.3.2 准确触发；当 **`reducedMotion: true`** 时，M1–M7 动效、3D 倾斜、Odometer 滚动、拖拽摆角、封面淡变、错峰波浪、失败轻颤与全部 Haptics **100% 关闭或降级为 `120ms linear` 纯透明度过渡**。
34. **[高阶美学创意基线不破坏核心契约]** 启用壁纸光谱谐振、动态封面跨卡 `12%` 镜面微晕染、昼夜光学角度节律（`118deg → 165deg`）、焦点景深退让（`opacity: 0.84`）、迷你胶囊折叠态（`42px` / `cornerRadius: 21`）、智能小组件堆叠（`400ms` 合并）及 HUD 快捷键聚光（`Tab` / `⌘,` / `⌘L`）时，画布覆屏仍严格 `<= 38%`、零嵌套 `backdrop-filter`、零 `native` 底座错位，且所有文字与交互控件全态维持 WCAG AA **≥ 4.5:1**。
35. **[对话助手收起态永不断链、桌面可点击闭环与权威 9 级 `Esc`]** ① 执行中/审校中收起对话流后，`PromptStatusPill` 为可点击按钮且带 `展开 ▴` 指示，单击立展 `.sd-assistant-thread`；② 错误态 `PromptErrorBanner` 含可点击 `×` 关闭钮（同步重置原生 `plannerStatus` 永不复活），且绝不吞掉 `ExpandAssistantPill`（`对话 (N) ▴`，含待确认锁定卡时显琥珀提醒微标 `🔒 待确认 · 对话 (N) ▴`）；③ Desktop 常态后台执行或含待确认锁定卡时，顶部 `DesktopPlannerStatusOverlay`（配 `×` 关闭）单击直接呼出 HUD 并展开对话流；④ 键盘按 `Esc` 严格遵守 **Level 0–8 九级顺序**（IME 组合键不误关、原生不强吞 HUD `Esc`、第 1 次 `Esc` 仅收起对话面板不直接关 HUD）。
36. **[7 档语义 Z-Index 层栈、浮层互斥仲裁、自动回收与空桌面恢复胶囊]** ① Web DOM 与原生 `NativeGlassBackdropView` 严格对齐 **`10 → 20 → 30 → 35 → 40/42 → 46/48 → 54/55`** 七档语义层栈（拖拽卡片 `z-35` 盖住 `z-30` 顶栏、右键菜单 `z-55` 永远盖住 `z-48` 侧边 Popover 与 `z-42` 历史抽屉）；② L-Main 浮层严格单实例互斥，目标 `widgetId`/`pluginId` 消失或模式切换时自动回收，零残留全屏 `opacity: 0.84` 僵尸暗化；③ 历史抽屉关闭期间保持同一 DOM 容器不跳回滚动顶部；④ 收纳最后一个组件（活跃组件 = `0`）时，桌面底部呈现挂载 `data-hit-region="true"` 的 **`桌面已清空 · 打开历史抽屉 (N)`** 液态玻璃恢复胶囊。
37. **[编辑态 `inert` 零业务穿透、迷你胶囊外观/编辑态对齐与沙箱右键/错误降级]** ① 编辑态下 `[data-widget-body]` 强制挂载 `inert` 与零按钮点击穿透，点击内部按钮不触发 Finder/IDE/iTerm2/复制；② 迷你胶囊折叠态同步继承 `appearance` 预设背景与 `data-card-ink`（绝不退化透明漂浮字），悬停与原生底座同步且编辑态可拖拽/锁定并禁单击展开；③ 在任意沙箱 `iframe` 上右键均经坐标透传弹出 `WidgetContextMenu`；④ 沙箱脚本报错或空白渲染时原地呈现零模糊可见降级卡（`组件渲染异常` + `AI 修复` / `查看日志`），绝不展示无反馈空玻璃框。

---

## 13. 统一小组件标准脚手架槽位视觉规范（Widget Scaffold Slot Anatomy · 衔接 ADR-0014）

本节在不改动 `theme-tokens.schema.json` 既有 19 项 `--sd-*` 核心契约（**100% 向后兼容，零字段增删**）的前提下，配合 **`ADR-0014`** 与 [07-widget-scaffold-standard.md](./07-widget-scaffold-standard.md)，为所有 AI Agent、沙箱微组件、Rust 插件前端及内置组件定义统一的 **Apple Liquid Glass 卡片内部 15 项标准脚手架槽位视觉规范**，确保任意来源的小组件在间距节奏、顶底栏结构、运行态反馈、单层模糊红线、暗/亮/降透明与 `data-card-ink` 极性下呈现 100% 一致的 macOS 原生质感。

### 13.1 标准槽位解剖结构（Slot Anatomy）

标准小组件 DOM 骨架自上而下由「全高弹性外壳 → 紧凑顶栏 → 可选提示横幅 → 弹性主体（含区块/滚动区或标准运行态视图）→ 可选紧凑底栏」五段组成，纵向间距统一由宿主注入的局部运行时变量 `var(--sd-card-gap, 8px)` 驱动（随 `data-density` 自动联动 `compact: 6px` / `comfortable: 8px` / `spacious: 12px`）：

```text
.sd-widget-root                          [外壳：100%×100% 弹性列布局，gap: var(--sd-card-gap, 8px)，overflow: hidden]
├── .sd-w-header                         [顶栏：单行紧凑 flex space-between，min-height: 22px，与宿主 eyebrow 自动去重]
│   ├── .sd-w-title-group                [左槽：标题与可选副标题组，min-width: 0，防溢出挤压]
│   │   ├── .sd-w-title                  [主标题：13px/17px font-semibold --sd-text-primary，单行省略]
│   │   └── .sd-w-subtitle               [副标题（可选）：11px/14px --sd-text-secondary，单行省略]
│   └── .sd-w-status                     [右槽：状态徽标/计数胶囊/轻操作槽，flex-shrink: 0]
├── .sd-w-banner                         [横幅（可选）：轻量反馈/同步状态提示条，高 >= 26px]
├── .sd-w-body                           [主体：flex: 1 1 auto; min-height: 0; 列布局 + gap: var(--sd-card-gap, 8px)]
│   ├── .sd-w-section                    [语义区块组：gap: 6px，相邻区块顶置 0.5px 发丝分隔]
│   ├── .sd-scroll                       [内部纵向滚动区：flex: 1 1 auto; min-height: 0; overflow-y: auto]
│   └── [运行态替代视图] .sd-w-loading | .sd-w-error | .sd-empty
└── .sd-w-footer                         [底栏（S 档省略）：flex space-between，顶置 0.5px 发丝分隔，总高 <= 32px]
    ├── [左侧元信息：10.5px SF Mono tabular-nums --sd-text-secondary]
    └── .sd-w-actions                    [操作按钮组：inline-flex，gap: 6px，flex-wrap: nowrap]
```

> **顶栏单标题防重硬规则**：凡组件内部声明 `.sd-w-header` / `.sd-w-title` 时，宿主层依据 §6.2.4 / `hasEmbeddedSandboxTitle` 自动隐藏外层重复 `eyebrow` 顶标；严禁在 `.sd-w-header` 内堆叠粗大窗口式标题栏、网格坐标或与卡片标题完全重复的冗余大号 `<h1>`。

---

### 13.2 十五项标准脚手架槽位量化规格表

全部 15 个标准槽位类均由 `sandboxInteractiveStyles.ts` 随沙箱文档自动注入（并与前端设计系统同源），全员严格遵守 **`backdrop-filter: none; -webkit-backdrop-filter: none;`**、**零纯色不透明网页底框**、**同心圆角（`var(--sd-radius-inner, 10px)` / `8px`）** 及 **WCAG AA ≥ 4.5:1**（降透明实面 **≥ 6.0:1**）：

| 槽位分组 | 类名 | 精确尺寸、间距与排版规格 | Dark / Light 常规态视觉 | `reducedTransparency="true"` 实面降级（≥ 6:1） | `data-has-backdrop="true"`（`data-card-ink` 极性）& `reducedMotion` |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **外壳与滚动** | **`.sd-widget-root`** | `width: 100%; height: 100%; display: flex; flex-direction: column; gap: var(--sd-card-gap, 8px); min-height: 0; overflow: hidden;` | 透明无底框、无阴影，直接贴合外层玻璃卡片 `--sd-card-pad` 内容安全区 | 同左（由外层 `.sd-glass-card` 承载不透明实面底色） | 透明继承外层 `--sd-card-gap` 与 `data-card-ink` 墨水色阶；静态容器无动画 |
| **外壳与滚动** | **`.sd-scroll`** | `flex: 1 1 auto; min-height: 0; overflow-y: auto; overflow-x: hidden; scrollbar-width: thin;`；细滚动条宽度 `4px`，圆角 `9999px` | 透明背景；滚动条滑块 Dark `rgba(255,255,255,0.20)` / Light `rgba(15,23,42,0.18)` | 透明背景；滑块 Dark `rgba(255,255,255,0.34)` / Light `rgba(15,23,42,0.30)` | `light` 墨水滑块 `rgba(255,255,255,0.26)`；`dark` 墨水滑块 `rgba(23,26,33,0.22)` |
| **标准顶栏** | **`.sd-w-header`** | `display: flex; align-items: center; justify-content: space-between; gap: 8px; flex-shrink: 0; min-height: 22px;`；单行紧凑、不加整条底框线 | 透明无背景框；严禁做成带厚重底色条的窗口式标题栏 | 同左，纯透明承托高对比前景文字与右侧徽标 | 自动与宿主 `eyebrow` 去重，确保全卡仅出现 1 组清晰主标题 |
| **标准顶栏** | **`.sd-w-title-group`** | `display: flex; flex-direction: column; justify-content: center; gap: 1px; min-width: 0; flex: 1 1 auto;`（可选修饰 `.sd-w-title-group--inline` 切 `flex-direction: row; align-items: baseline; gap: 6px;`） | 透明布局槽，确保长标题在窄卡片下优先省略而不挤压右侧 `.sd-w-status` | 同左 | 透明继承 |
| **标准顶栏** | **`.sd-w-title`** | **`13px / 17px font-semibold`（`600`）**，`letter-spacing: -0.008em`，`font-family: var(--sd-font-sans)`；单行省略（`overflow: hidden; text-overflow: ellipsis; white-space: nowrap;`） | 颜色 `var(--sd-text-primary)`（Dark `#F1F4FA` / Light `#171A21`，对比度 ≥ 10:1） | `var(--sd-text-primary)`（对比度 ≥ 13.4:1） | `light` 墨水 `rgba(245,248,255,0.96)`；`dark` 墨水 `rgba(20,23,30,0.95)`（均 ≥ 10:1） |
| **标准顶栏** | **`.sd-w-subtitle`** | **`11px / 14px font-normal`（`400`）**，`font-family: var(--sd-font-sans)`；单行省略；含数字/时间/路径时叠加 `.sd-mono-tabular` | 颜色 `var(--sd-text-secondary)`（全壁纸对比度 ≥ 4.5:1） | `var(--sd-text-secondary)`（对比度 ≥ 6.7:1） | `light` 墨水 `rgba(218,226,240,0.86)`；`dark` 墨水 `rgba(58,68,84,0.88)`（均 ≥ 4.8:1） |
| **标准顶栏** | **`.sd-w-status`** | `display: inline-flex; align-items: center; justify-content: flex-end; gap: 5px; flex-shrink: 0;`；承载 `.sd-badge`（高 `18px`）/ `.sd-accent-pill` / `.sd-status-dot` 或单枚 `.sd-icon-btn` | 透明右对齐容器；内部数字徽章强制 `SF Mono` + `tabular-nums` | 内部 `.sd-badge` 自动切实面（Dark `#2C2C34` / Light `#E4E6EC`，≥ 11.8:1） | 随 `data-card-ink` 自动联动内部 `.sd-badge` 暗透/亮透底色 |
| **标准主体** | **`.sd-w-body`** | **`flex: 1 1 auto; min-height: 0; display: flex; flex-direction: column; gap: var(--sd-card-gap, 8px);`**`overflow: hidden;` | 透明弹性主内容槽，承载 Bento 网格、数据行、图表或 `.sd-scroll` | 同左 | 透明继承 `--sd-card-gap` 与外层墨水极性 |
| **标准主体** | **`.sd-w-section`** | `display: flex; flex-direction: column; gap: 6px; min-width: 0;`；相邻区块轻量分隔：`.sd-w-section + .sd-w-section { padding-top: 6px; border-top: 0.5px solid ...; }` | 分隔线 Dark `rgba(255,255,255,0.11)` / Light `rgba(15,23,42,0.09)`；内部零厚重外包框 | 分隔线加实至 `1px solid`：Dark `rgba(255,255,255,0.18)` / Light `rgba(15,23,42,0.16)` | `light` 墨水 `rgba(255,255,255,0.18)`；`dark` 墨水 `rgba(23,26,33,0.12)` |
| **标准底栏** | **`.sd-w-footer`** | `display: flex; align-items: center; justify-content: space-between; gap: 8px; flex-shrink: 0; min-height: 26px; padding-top: 6px;`；**顶部 `0.5px` 发丝分隔线**；推荐总高 `<= 32px`；左侧元信息 `10.5px / 14px SF Mono tabular-nums --sd-text-secondary` | 顶部发丝线 Dark `rgba(255,255,255,0.11)` / Light `rgba(15,23,42,0.09)`；背景透明 | 顶部实线 `1px solid`：Dark `rgba(255,255,255,0.18)` / Light `rgba(15,23,42,0.16)` | `light` 墨水 `rgba(255,255,255,0.18)`；`dark` 墨水 `rgba(23,26,33,0.12)`；S 档应省略以防挤占主内容 |
| **标准底栏** | **`.sd-w-actions`** | `display: inline-flex; align-items: center; justify-content: flex-end; gap: 6px; flex-shrink: 0; flex-wrap: nowrap;`；内部承接 `.sd-btn` / `.sd-btn-primary` / `.sd-icon-btn` | 透明紧凑操作组；单卡底栏常规放 `1–2` 枚按钮，禁止长按钮换行撑高底栏 | 内部按钮自动切 §6.2.3 实面降级（≥ 11:1） | 随 `data-card-ink` 自动继承高对比按钮底色与前景色 |
| **标准运行态** | **`.sd-w-loading`** | `flex: 1 1 auto; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 8px; min-height: 56px; padding: 12px; text-align: center;`；`12px / 17px --sd-text-secondary`；可选骨架条 `.sd-w-loading-bar`（高 `8px`、圆角 `9999px`、`1400ms ease-in-out infinite` 柔和透明度脉冲 `0.45 ↔ 0.92`） | 透明无框底；骨架条 Dark `rgba(255,255,255,0.10)` / Light `rgba(15,23,42,0.09)`；提示文案对比度 ≥ 4.5:1 | 文案 `--sd-text-secondary`（≥ 6.7:1）；骨架条实底 Dark `#2E313B` / Light `#DFE2E8` | `light` 墨水骨架条 `rgba(255,255,255,0.16)` / `dark` 墨水 `rgba(23,26,33,0.12)`；**`reducedMotion: true` 严格禁用脉冲动画（`animation: none; opacity: 0.72;`）** |
| **标准运行态** | **`.sd-w-error`** | `display: flex; align-items: center; justify-content: space-between; gap: 8px; width: 100%; padding: 8px 10px; border-radius: var(--sd-radius-inner, 10px);`；`12px / 16px font-medium`；左侧错误文案（`min-width: 0`，最多 2 行截断），右侧重试按钮槽（`flex-shrink: 0`，复用 `.sd-btn` / `.sd-icon-btn`） | · Dark：底 `color-mix(in srgb, var(--sd-danger) 14%, rgba(28,16,18,0.42))`，描边 `0.5px solid color-mix(in srgb, var(--sd-danger) 38%, transparent)`，文 `#FFB4AE`（≥ 8.5:1）；<br>· Light：底 `color-mix(in srgb, var(--sd-danger) 11%, rgba(255,255,255,0.62))`，描边 `0.5px solid color-mix(in srgb, var(--sd-danger) 30%, transparent)`，文 `#8F1D1E`（≥ 7.2:1） | · Dark：实底 `#361F22` + `1px solid rgba(255,147,139,0.42)` + 文 `#FFD0CC`（**10.4:1**）；<br>· Light：实底 `#FCE8E8` + `1px solid rgba(189,40,41,0.34)` + 文 `#7F1819`（**8.4:1**） | · `light` 墨水：底 `color-mix(in srgb, var(--sd-danger) 22%, rgba(16,12,16,0.58))`，描边 `rgba(255,147,139,0.42)`，文 `#FFD4D0`（≥ 8.0:1）；<br>· `dark` 墨水：底 `color-mix(in srgb, var(--sd-danger) 12%, rgba(255,255,255,0.78))`，描边 `rgba(189,40,41,0.30)`，文 `#7F1819`（≥ 7.5:1） |
| **标准运行态** | **`.sd-w-banner`** | `display: flex; align-items: center; justify-content: space-between; gap: 6px; flex-shrink: 0; min-height: 26px; padding: 4px 9px; border-radius: 8px;`；`11.5px / 15px font-medium`；支持 `--accent` / `--success` / `--warning` 语义变体 | · Dark：底 `rgba(255,255,255,0.065)`，描边 `0.5px solid rgba(255,255,255,0.12)`，文 `var(--sd-text-primary)`；<br>· Light：底 `rgba(15,23,42,0.055)`，描边 `0.5px solid rgba(15,23,42,0.10)`，文 `var(--sd-text-primary)`（对比度 ≥ 6.5:1） | · Dark：实底 `#282B33` + `1px solid rgba(255,255,255,0.18)` + 文 `#F1F4FA`（**≥ 11:1**）；<br>· Light：实底 `#EAECEF` + `1px solid rgba(15,23,42,0.16)` + 文 `#171A21`（**≥ 12:1**） | · `light` 墨水：底 `var(--sd-card-tile-bg, rgba(12,16,24,0.34))`，描边 `var(--sd-card-tile-border, rgba(255,255,255,0.18))`，文 `var(--sd-text-primary)`；<br>· `dark` 墨水：底 `var(--sd-card-tile-bg, rgba(255,255,255,0.68))`，描边 `var(--sd-card-tile-border, rgba(23,26,33,0.12))`，文 `var(--sd-text-primary)` |
| **标准运行态** | **`.sd-empty`** | **直接复用 §6.2.3 既有空态原语**：`display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 4px; width: 100%; min-height: 56px; padding: 14px 12px; border: none; background: transparent; text-align: center;`；`12px / 17px --sd-text-secondary` | 透明无框，极简图标 + 1 句人话说明 + 可选单枚轻操作按钮（≥ 4.58:1） | `--sd-text-secondary`（Dark **10.17:1** / Light **6.78:1**） | 自动继承 `data-card-ink` 前景色阶；静态展示无动画 |

---

### 13.3 脚手架槽位核心视觉铁律与参考 CSS 基线

1. **单层模糊硬红线**：全部 15 个槽位类（`.sd-widget-root`、`.sd-scroll`、`.sd-w-header`、`.sd-w-title-group`、`.sd-w-title`、`.sd-w-subtitle`、`.sd-w-status`、`.sd-w-body`、`.sd-w-section`、`.sd-w-footer`、`.sd-w-actions`、`.sd-w-loading`、`.sd-w-error`、`.sd-w-banner`、`.sd-empty`）必须强制声明 **`backdrop-filter: none; -webkit-backdrop-filter: none;`**，严禁在卡片内部引入二次背景卷积模糊。
2. **禁止纯色不透明网页底框**：除无障碍降透明（`reducedTransparency="true"`）外，严禁为 `.sd-widget-root`、`.sd-w-header`、`.sd-w-body` 或 `.sd-w-footer` 添加纯白/纯黑/实灰大背景框或网页风格 `box-shadow` 卡片壳。
3. **原生排版与等宽数字防抖**：正文与标题统一采用 `var(--sd-font-sans)`（SF Pro）；所有指标数值、计数、端口号、Git 分支、路径、耗时与时间戳强制采用 **`var(--sd-font-mono)`（SF Mono）+ `font-variant-numeric: tabular-nums`**，杜绝实时刷新水平抖动。
4. **全态对比度与无障碍强制达标**：在 `Dark`、`Light`、`reducedTransparency="true"` 与 `data-has-backdrop="true"`（`data-card-ink="light" | "dark"`）全部组合下，文字与语义状态条均满足 **WCAG AA ≥ 4.5:1**（降透明实面 **≥ 6.0:1**）；`reducedMotion="true"` 或系统 `prefers-reduced-motion: reduce` 生效时立即关闭 `.sd-w-loading` 脉冲与一切微位移。

**标准脚手架槽位参考 CSS（`sandboxInteractiveStyles.ts` 1:1 落地基线）**：

```css
/* 15 项统一小组件标准脚手架槽位（全员强制单层模糊硬红线：backdrop-filter: none） */
.sd-widget-root,
.sd-scroll,
.sd-w-header,
.sd-w-title-group,
.sd-w-title,
.sd-w-subtitle,
.sd-w-status,
.sd-w-body,
.sd-w-section,
.sd-w-footer,
.sd-w-actions,
.sd-w-loading,
.sd-w-error,
.sd-w-banner,
.sd-empty {
  backdrop-filter: none;
  -webkit-backdrop-filter: none;
}

.sd-widget-root {
  width: 100%;
  height: 100%;
  display: flex;
  flex-direction: column;
  gap: var(--sd-card-gap, 8px);
  min-height: 0;
  overflow: hidden;
}

.sd-scroll {
  flex: 1 1 auto;
  min-height: 0;
  overflow-y: auto;
  overflow-x: hidden;
  scrollbar-width: thin;
}

.sd-w-header {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  flex-shrink: 0;
  min-height: 22px;
}

.sd-w-title-group {
  display: flex;
  flex-direction: column;
  justify-content: center;
  gap: 1px;
  min-width: 0;
  flex: 1 1 auto;
}
.sd-w-title-group--inline {
  flex-direction: row;
  align-items: baseline;
  gap: 6px;
}

.sd-w-title {
  margin: 0;
  color: var(--sd-text-primary);
  font: 600 13px / 17px var(--sd-font-sans);
  letter-spacing: -0.008em;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.sd-w-subtitle {
  margin: 0;
  color: var(--sd-text-secondary);
  font: 400 11px / 14px var(--sd-font-sans);
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.sd-w-status {
  display: inline-flex;
  align-items: center;
  justify-content: flex-end;
  gap: 5px;
  flex-shrink: 0;
}

.sd-w-body {
  flex: 1 1 auto;
  min-height: 0;
  display: flex;
  flex-direction: column;
  gap: var(--sd-card-gap, 8px);
  overflow: hidden;
}

.sd-w-section {
  display: flex;
  flex-direction: column;
  gap: 6px;
  min-width: 0;
}
.sd-w-section + .sd-w-section {
  padding-top: 6px;
  border-top: 0.5px solid rgba(255, 255, 255, 0.11);
}

.sd-w-footer {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  flex-shrink: 0;
  min-height: 26px;
  padding-top: 6px;
  border-top: 0.5px solid rgba(255, 255, 255, 0.11);
  color: var(--sd-text-secondary);
  font: 500 10.5px / 14px var(--sd-font-mono);
  font-variant-numeric: tabular-nums;
}

.sd-w-actions {
  display: inline-flex;
  align-items: center;
  justify-content: flex-end;
  gap: 6px;
  flex-shrink: 0;
  flex-wrap: nowrap;
}

@keyframes sd-w-pulse {
  0%, 100% { opacity: 0.45; }
  50% { opacity: 0.92; }
}

.sd-w-loading {
  flex: 1 1 auto;
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  gap: 8px;
  min-height: 56px;
  padding: 12px;
  color: var(--sd-text-secondary);
  font: 400 12px / 17px var(--sd-font-sans);
  text-align: center;
}
.sd-w-loading-bar {
  width: 68%;
  max-width: 180px;
  height: 8px;
  border-radius: var(--sd-radius-pill);
  background: rgba(255, 255, 255, 0.1);
  animation: sd-w-pulse 1400ms ease-in-out infinite;
}

.sd-w-error {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  width: 100%;
  padding: 8px 10px;
  border-radius: var(--sd-radius-inner, 10px);
  border: 0.5px solid color-mix(in srgb, var(--sd-danger) 38%, transparent);
  background: color-mix(in srgb, var(--sd-danger) 14%, rgba(28, 16, 18, 0.42));
  color: #ffb4ae;
  font: 500 12px / 16px var(--sd-font-sans);
}

.sd-w-banner {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 6px;
  flex-shrink: 0;
  min-height: 26px;
  padding: 4px 9px;
  border-radius: 8px;
  border: 0.5px solid rgba(255, 255, 255, 0.12);
  background: rgba(255, 255, 255, 0.065);
  color: var(--sd-text-primary);
  font: 500 11.5px / 15px var(--sd-font-sans);
}
.sd-w-banner--accent {
  background: color-mix(in srgb, var(--sd-accent) 16%, transparent);
  border-color: color-mix(in srgb, var(--sd-accent) 34%, transparent);
}
.sd-w-banner--success {
  background: color-mix(in srgb, var(--sd-success) 15%, transparent);
  border-color: color-mix(in srgb, var(--sd-success) 34%, transparent);
}
.sd-w-banner--warning {
  background: color-mix(in srgb, var(--sd-warning) 15%, transparent);
  border-color: color-mix(in srgb, var(--sd-warning) 34%, transparent);
}

/* Light 外观覆写 */
[data-appearance="light"] .sd-w-section + .sd-w-section,
[data-appearance="light"] .sd-w-footer {
  border-top-color: rgba(15, 23, 42, 0.09);
}
[data-appearance="light"] .sd-w-loading-bar {
  background: rgba(15, 23, 42, 0.09);
}
[data-appearance="light"] .sd-w-error {
  border-color: color-mix(in srgb, var(--sd-danger) 30%, transparent);
  background: color-mix(in srgb, var(--sd-danger) 11%, rgba(255, 255, 255, 0.62));
  color: #8f1d1e;
}
[data-appearance="light"] .sd-w-banner {
  border-color: rgba(15, 23, 42, 0.1);
  background: rgba(15, 23, 42, 0.055);
}

/* 无障碍降透明实面降级（WCAG >= 6.0:1） */
[data-reduced-transparency="true"] .sd-w-section + .sd-w-section,
[data-reduced-transparency="true"] .sd-w-footer {
  border-top: 1px solid rgba(255, 255, 255, 0.18);
}
[data-reduced-transparency="true"][data-appearance="light"] .sd-w-section + .sd-w-section,
[data-reduced-transparency="true"][data-appearance="light"] .sd-w-footer {
  border-top-color: rgba(15, 23, 42, 0.16);
}
[data-reduced-transparency="true"] .sd-w-loading-bar {
  background: #2e313b;
}
[data-reduced-transparency="true"][data-appearance="light"] .sd-w-loading-bar {
  background: #dfe2e8;
}
[data-reduced-transparency="true"] .sd-w-error {
  border: 1px solid rgba(255, 147, 139, 0.42);
  background: #361f22;
  color: #ffd0cc;
}
[data-reduced-transparency="true"][data-appearance="light"] .sd-w-error {
  border-color: rgba(189, 40, 41, 0.34);
  background: #fce8e8;
  color: #7f1819;
}
[data-reduced-transparency="true"] .sd-w-banner {
  border: 1px solid rgba(255, 255, 255, 0.18);
  background: #282b33;
  color: #f1f4fa;
}
[data-reduced-transparency="true"][data-appearance="light"] .sd-w-banner {
  border-color: rgba(15, 23, 42, 0.16);
  background: #eaecef;
  color: #171a21;
}

/* 模糊背景图单卡墨水极性覆写（data-card-ink + data-has-backdrop） */
html[data-card-ink="light"][data-has-backdrop="true"] .sd-w-section + .sd-w-section,
html[data-card-ink="light"][data-has-backdrop="true"] .sd-w-footer {
  border-top-color: rgba(255, 255, 255, 0.18);
}
html[data-card-ink="light"][data-has-backdrop="true"] .sd-w-loading-bar {
  background: rgba(255, 255, 255, 0.16);
}
html[data-card-ink="light"][data-has-backdrop="true"] .sd-w-error {
  border-color: rgba(255, 147, 139, 0.42);
  background: color-mix(in srgb, var(--sd-danger) 22%, rgba(16, 12, 16, 0.58));
  color: #ffd4d0;
}
html[data-card-ink="light"][data-has-backdrop="true"] .sd-w-banner {
  border-color: var(--sd-card-tile-border, rgba(255, 255, 255, 0.18));
  background: var(--sd-card-tile-bg, rgba(12, 16, 24, 0.34));
  color: var(--sd-text-primary);
}
html[data-card-ink="dark"][data-has-backdrop="true"] .sd-w-section + .sd-w-section,
html[data-card-ink="dark"][data-has-backdrop="true"] .sd-w-footer {
  border-top-color: rgba(23, 26, 33, 0.12);
}
html[data-card-ink="dark"][data-has-backdrop="true"] .sd-w-loading-bar {
  background: rgba(23, 26, 33, 0.12);
}
html[data-card-ink="dark"][data-has-backdrop="true"] .sd-w-error {
  border-color: rgba(189, 40, 41, 0.3);
  background: color-mix(in srgb, var(--sd-danger) 12%, rgba(255, 255, 255, 0.78));
  color: #7f1819;
}
html[data-card-ink="dark"][data-has-backdrop="true"] .sd-w-banner {
  border-color: var(--sd-card-tile-border, rgba(23, 26, 33, 0.12));
  background: var(--sd-card-tile-bg, rgba(255, 255, 255, 0.68));
  color: var(--sd-text-primary);
}

/* 减弱动态效果：严格禁用脉冲与微位移 */
[data-reduced-motion="true"] .sd-w-loading-bar {
  animation: none;
  opacity: 0.72;
}
@media (prefers-reduced-motion: reduce) {
  .sd-w-loading-bar {
    animation: none;
    opacity: 0.72;
  }
}
```

---

### 13.4 四档尺寸响应式密度指南（S / M / L / XL+）

AI Agent 与开发者须依据小组件目标网格尺寸选择对应的槽位组合，确保在 `1440×900` 最小基准屏下无裁切溢出、无空洞浪费、按钮不挤压折行：

| 尺寸档位（网格 / 基准内容区） | `.sd-w-header` 顶栏策略 | `.sd-w-body` 主体结构 | `.sd-w-footer` 底栏策略 | `.sd-w-banner` 与运行态策略 |
| :--- | :--- | :--- | :--- | :--- |
| **`S` (`2×2`)**<br>`~192 × 150px` | 仅保留单行 `.sd-w-title` + 1 枚精简 `.sd-w-status`（点/短数字徽标）；**省略 `.sd-w-subtitle`** | 聚焦 **1 枚核心 Hero 指标瓷砖**（`.sd-hero-value` + 简短辅标）或最多 `2–3` 条极简 `.sd-row`；不拆多段 `.sd-w-section` | **默认省略 `.sd-w-footer`**（把宝贵高度完全留给核心指标；高频单操作改放 `.sd-w-status` 的 `24×24px` `.sd-icon-btn`） | 常态不挂 `.sd-w-banner`；`.sd-w-error` 使用精简 1 行文案 + `24×24px` 重试图标钮防挤爆宽度 |
| **`M` (`4×2`)**<br>`~427 × 150px` | 标准 `.sd-w-header`（`.sd-w-title` + 可选单行 `.sd-w-title-group--inline` 短副标）+ 右侧 `.sd-w-status` 徽章 | **2 列等宽 `.sd-bento-grid--2`**（双 KPI / 左 Hero 右次指标）或 `3–4` 条紧凑 `.sd-row`（长列表嵌套 `.sd-scroll`） | **按需可选**（仅当存在关键刷新/触发操作时启用，总高 `<= 28px`，`.sd-w-actions` 限 `1–2` 枚精简按钮） | 异常/同步时可展示单行 `.sd-w-banner`；错误态横向呈现文案 + `.sd-btn`「重试」 |
| **`L` (`4×3`)**<br>`~427 × 240px` | 完整 `.sd-w-header`（`.sd-w-title` + `.sd-w-subtitle` + `.sd-w-status` 状态胶囊/计数） | 支持 **顶部 Hero 区 + 下方 `.sd-w-section` + `.sd-scroll` 列表区** 的双层主力仪表板构图（内容占比 `65%–92%`） | **推荐常驻 `.sd-w-footer`**（左放 `SF Mono` 更新时间/采样统计，右放 `.sd-w-actions` `1–2` 枚主次按钮） | 完整支持 `.sd-w-banner`、`.sd-w-loading` 骨架条、`.sd-w-error` 与 `.sd-empty`（可附引导按钮） |
| **`XL+` (`6×4+`)**<br>`>= 660 × 330px` | 完整 `.sd-w-header`（可结合 `.sd-w-status` 放置 `.sd-segmented` 视角切换 + 实时状态胶囊） | 多栏工作台布局：顶部 `.sd-bento-grid--3` 指标行 + 下方多个 `.sd-w-section` 分区与独立 `.sd-scroll` 滚动明细分栏 | **完整 `.sd-w-footer`**（左侧数据源与同步时间，右侧 `.sd-w-actions` 主次操作按钮组，`flex-wrap: nowrap`） | 全量支持 4 种运行态与语义横幅；局部区块刷新时优先在对应 `.sd-w-section` 展示轻量加载而不清空整卡 |

---

### 13.5 脚手架槽位视觉验收核验要点（衔接第 8、12 节）

38. **[统一脚手架 15 槽位单层模糊、四态对比度与响应式无裁切]** ① 全部 15 个标准槽位类（`.sd-widget-root` / `.sd-scroll` / `.sd-w-header` / `.sd-w-title-group` / `.sd-w-title` / `.sd-w-subtitle` / `.sd-w-status` / `.sd-w-body` / `.sd-w-section` / `.sd-w-footer` / `.sd-w-actions` / `.sd-w-loading` / `.sd-w-error` / `.sd-w-banner` / `.sd-empty`）计算样式一律满足 `backdrop-filter: none; -webkit-backdrop-filter: none;` 且零纯色不透明网页底框；② 使用 `.sd-w-header` / `.sd-w-title` 的沙箱小组件自动触发宿主 `eyebrow` 隐藏，整卡零双标题；③ 在 Dark / Light / `reducedTransparency="true"` / `data-has-backdrop="true"`（`data-card-ink="light" | "dark"`）四态组合下，`.sd-w-title`、`.sd-w-subtitle`、`.sd-w-error`、`.sd-w-banner` 与 `.sd-empty` 对比度均满足 **WCAG AA ≥ 4.5:1**（降透明实面 **≥ 6.0:1**）；④ `reducedMotion="true"` 下 `.sd-w-loading-bar` 严格停用脉冲动画（`animation-name: none`）；⑤ `S (2×2)` / `M (4×2)` / `L (4×3)` / `XL+ (6×4+)` 四档下 `.sd-w-footer` 与 `.sd-w-actions` 无换行溢出或按钮裁切，且全部数字与时间戳保持 `SF Mono` + `tabular-nums`。
