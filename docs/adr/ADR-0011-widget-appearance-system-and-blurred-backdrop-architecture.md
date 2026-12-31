# ADR-0011：组件级多风格外观体系、模糊感背景图资产通道与第 16 号工具 `style_widget`

- **状态**：已采纳并落地（Implemented · Stage 3 已全量验收）
- **日期**：2026-12-31
- **决策角色**：`smartdesktop-architect`（系统架构师）
- **关联文档**：[02-architecture.md](../02-architecture.md) · [03-code-structure-and-standards.md](../03-code-structure-and-standards.md) · [04-development-plan.md](../04-development-plan.md) · [06-liquid-glass-design-spec.md](../06-liquid-glass-design-spec.md)（交叉引用第 10–12 节视觉/交互规格）· [ADR-0005](./ADR-0005-visual-verified-ai-wallpaper-generation.md) · [ADR-0008](./ADR-0008-creative-agent-intelligence-and-memory.md) · [ADR-0009](./ADR-0009-rust-plugin-sdk-bidirectional-rpc-and-contract-first-ai.md)

> **落地验收声明**：本 ADR 定义的组件级多风格外观体系（`docs/06` 第 10–12 节、`WidgetAppearance` 契约与 `scrimOpacityFloor >= 0.20` 护栏、2 个外观 RPC、第 16 号工具 `style_widget`、`WidgetAssetStore` CoreImage 预烘焙与孤儿 GC、双 Host `smartdesktop://assets/` 资产通道、`WidgetHost` 五层合成、`data-card-ink` 沙箱适配与「样式工坊 Popover」/拖图即用）**已在 Stage 3 全量落地并通过专职 QA 验收**（613 文件 0 违规、510 Swift + 181 Canvas + 20 Python 全部通过）。

---

## 1. 背景与现状诊断

当前 SmartDesktop 的 Apple Liquid Glass 视觉体系在默认场景下已达到高水准，但在个性化美学与组件级外观定制维度暴露出 5 项结构性局限：

1. **模板色与质感写死，无法按卡片自定义**：6 类内置模板（`project_pods` / `dev_ports` / `context_brief` / `inbox_dock` / `quick_note` / `blocks`）微染色硬编码在渲染器中；用户无法为特定组件切换「暖纸手账」「极简杂志」「极客仪表盘」或「极光柔光网」等不同风格预设。
2. **全部沙箱组件硬编码单一 `#5AC8FA` 微染**：任意 AI 生成或 Rust 插件沙箱组件共享同一种冰蓝微染，视觉缺乏主次层次与题材辨识度。
3. **缺少「模糊感背景图片」渲染能力与受控资产通道**：小组件不支持配置用户本地摄影图、内置低频氛围图、AI 生成氛围底图或音乐/天气插件动态封面；现有 `SmartDesktopSchemeHandler` 仅服务 `smartdesktop://app/` 静态资源，缺少安全隔离的组件图片资产协议。
4. **亮色系统配深色图片时沙箱文字发黑不可读**：沙箱 `iframe` 目前仅消费全局 `ThemeState.appearance`（`light | dark`）；当系统处于 Light 模式但单张卡片配置了深色模糊背景图时，沙箱内部文字仍沿用深色墨水，与暗底混叠彻底失效。
5. **换肤成本过高且缺乏独立外观工具**：用户仅想给已有小组件换套风格或配张模糊氛围图时，AI 只能走 `beautify_or_edit_widget` 重写整份 HTML，耗时长、易破坏交互逻辑，且缺少右键「样式工坊」与 Finder 拖图即用入口。

---

## 2. 备选方案对比与 YAGNI 权衡

| 维度 | 方案 A：将图片转 Base64 Data URI 塞入 `state_json` + 沙箱内用 CSS `backdrop-filter` 模糊 | 方案 B：在前端允许加载任意 `file://` 路径或放宽沙箱 `img-src` CSP | 方案 C（采纳）：正交 `WidgetAppearance` + `WidgetAssetStore` CoreImage 预烘焙 + `smartdesktop://assets/` + 外层 `WidgetHost` 合成 |
| :--- | :--- | :--- | :--- |
| **GPU 帧率与单层模糊红线** | 沙箱内嵌套高半径 `backdrop-filter` 直接违反单层模糊红线，多卡同屏掉帧 | 同左，且大图原图解码阻塞渲染线程 | **常态 GPU 模糊开销 ≈ 0**：CoreImage 离屏预降采样至 `256–320px` 并预烘焙为 `~10–25 KB` 模糊 WebP，WebView 仅渲染普通 `<img>` |
| **存储膨胀与 Bridge 延迟** | Base64 使 SQLite 与每次 `state.snapshot` 膨胀数 MB，严重拖慢 JSON 序列化 | 存在严重本地文件包含（LFI）越权读取风险 | **内容寻址极轻引用**：SQLite 仅存 `appearance_json` 与 `<sha16>.webp` 短引用；单段正则 + symlink 守卫根除路径穿越 |
| **沙箱安全边界** | 需将图片传入沙箱内部 | 破坏 `strict_no_network` 与零文件系统权限防线 | **零 Sandbox CSP 降权**：模糊底图与自适应 Scrim 全部由外层 `WidgetHost` 渲染，沙箱 `iframe` 保持 `STRICT_CSP` 一字不改 |
| **AI 换肤效率与撤销** | 改风格需重生成整份 HTML，耗时 30–60s | 无法通过离屏视觉验证器审校底图对比度 | **第 16 号轻量工具 `style_widget` 秒级换肤**：不改 HTML/Rust，自带 `TurnCheckpoint` 原子撤销；双 Host `SchemeHandler` 让 AI 离屏真实看图校验对比度 |

> **YAGNI 原则落地**：不造复杂多图层 PS 滤镜编辑器、不引入远程图床服务、不向沙箱放开任何文件读取权限；仅新增 1 个可选 `appearance` 契约字段、2 个正交 RPC、1 个轻量资产目录与第 16 号原子工具 `style_widget`，即可统一覆盖 7 套高级风格与 4 大模糊背景图来源。

---

## 3. 架构决策

### 3.1 组件级正交外观契约（`WidgetAppearance`）

在 `shared/widget-schema/widget-spec.schema.json` 的 `WidgetBaseProperties` 中仅新增 **1 个可选字段 `appearance?: WidgetAppearance`**（待 Stage 3 契约解冻落盘；省略时 100% 回退现行 `liquid_glass` 行为，对存量组件与既有视觉夹具零破坏）：

```ts
export interface WidgetAppearance {
  preset?: "liquid_glass" | "frosted_photo" | "aurora_mesh" | "tinted_frost"
         | "editorial_mono" | "warm_paper" | "neon_telemetry";
  backdrop?: {
    kind: "none" | "image" | "mesh" | "solid";
    image?: {
      source: "builtin" | "user_file" | "ai_generated" | "plugin_signal";
      assetRef: string;              // builtin ID / WidgetAssets <sha16>.webp / plugin signal path
      blurRadiusPx?: number;         // 0..40，默认 22
      opacity?: number;              // 0.25..1.0，默认 0.68
      scrimStrength?: "auto" | "light" | "medium" | "strong";
      scrimOpacityFloor?: number;    // 契约硬下限 >= 0.20，防止可读性崩溃
      vignette?: number;             // 0..1，默认 0.65
      focalPoint?: { x: number; y: number };
      dominantColor?: string;        // 6 位 Hex，原生导入时一次性提取
      avgLuminance?: number;         // [0, 1]
      p90Luminance?: number;         // [0, 1]，驱动 WCAG 自动护盾
      prompt?: string | null;        // AI 生图留存提示词
    };
    mesh?: {
      colors?: string[];             // 2..3 枚 6 位 Hex 邻近色团
      angleDeg?: number;             // 0..360
      intensity?: number;            // 0..1
    };
    solidColor?: string;             // 6 位 Hex
  };
  inkMode?: "auto" | "system" | "force_light" | "force_dark";
  accentOverride?: string | null;    // 6 位 Hex，覆盖默认模板与系统强调色
  borderStyle?: "specular" | "hairline" | "glow" | "none";
  cornerStyle?: "default" | "compact" | "sharp";       // 22px | 16px | 12px
  density?: "compact" | "comfortable" | "spacious";    // 10px | 14px | 18px
  decorations?: {
    showEyebrow?: boolean;
    topAccentBar?: boolean;
    grainOverlay?: boolean;
    cursorSpecular?: boolean;
  };
}
```

#### 七套克制高级小组件风格预设（完整视觉数值与交互细节交叉引用 `docs/06-liquid-glass-design-spec.md` 第 10–12 节）

| 预设 ID | 中文名 | 视觉定位与材质配方 | 原生 `NativeGlassBackdropView` 联动 | 典型适用场景 |
| :--- | :--- | :--- | :--- | :--- |
| **`liquid_glass`** | 液态清玻璃（默认） | 延续现行标杆：真机折射 + 1px 双镜面高光 + 极轻微染 | `clear` + 模块色 | 默认全场景、活跃项目舱 |
| **`frosted_photo`** | 朦胧氛围图 | 预模糊氛围底图 + 主色安全护盾 + 方向渐晕 + 3.5% 微噪点 + 主色高光边 | `opacity < 0.88` 用 `clear`；否则 `none` | 音乐、天气、倒计时、相册、创意沙箱 |
| **`aurora_mesh`** | 极光柔光网 | 零图片依赖：2–3 枚柔和 `radial-gradient` 邻近色团 + 防色带噪点 | `clear` + 主极光色 | 上下文简报、专注计时、日程、AI 积木 |
| **`tinted_frost`** | 重彩磨砂染 | visionOS 风格高辨识柔和彩色半透层 + 顶部亮带 | `clear` + 饱和微提 | 项目舱、端口雷达、目标进度卡 |
| **`editorial_mono`** | 极简杂志 / 终端 | 去彩色噪点的黑白灰高级排版 + 1px 冷灰发丝线 + 16px 紧凑圆角 + 强等宽数字 | `clear`（无染色） | Git 日志、汇率/股票、RSS、极简时钟 |
| **`warm_paper`** | 暖纸手账风 | 将 `quick_note` 暖金美学泛化至所有组件；浅色米纸 / 深色暖炭纸 + 3px 顶部饰条 | 默认 `none`（实感省 GPU） | 便签、待办、阅读摘录、每日复盘 |
| **`neon_telemetry`** | 极客仪表盘 | 暗夜驾驶舱深玻璃 + 极淡 16px 精密点阵微纹理 + 1px 语义微光边（浅色切航空亮面板） | `clear` + 语义荧光色 | CPU/GPU/Docker Rust 插件、端口雷达 |

---

### 3.2 `WidgetAssetStore` 受控资产存储、CoreImage 预烘焙与 4 大图片来源

在原生应用数据目录新建受控扁平资产池 `~/Library/Application Support/SmartDesktop/WidgetAssets/`（内容寻址 `<sha16>.webp`），作为一切背景图片资产的唯一原生权威落盘器：

#### 1. 四大图片来源统一收口
1. **用户自选 / Finder 拖图（`user_file`）**：
   - 用户在样式工坊点击「选择本地图片」时，由原生 `widget.pickBackdropAsset` 拉起 `NSOpenPanel`（限定图像 UTType：`png`/`jpeg`/`webp`/`heic`），**严禁前端传入任意系统路径字符串绕过授权**；
   - 用户从 Finder 直接拖拽图片文件到桌面小组件上时，经原生 `WKWebView` 拖拽代理（或安全书签）接管真实文件 URL 后进入 `WidgetAssetStore` 校验落盘，根除本地文件包含（LFI）。
2. **内置精选低频氛围图（`builtin`）**：随前端打包 12–16 张低频柔和摄影/光影图（如 *Kyoto Rain / Nordic Mist / Sunset Silk / Midnight Pine*），零磁盘写入、开箱即用。
3. **AI 一句话生成专属氛围底图（`ai_generated`）**：
   - 复用既有三通道 `LLMGateway.generateImage`（`agy` / `codex` / `gemini` 自动故障切换，见 [ADR-0005](./ADR-0005-visual-verified-ai-wallpaper-generation.md)）；
   - 按目标组件网格宽高比自动匹配画幅（`2×2` / `4×4` → `1:1`、`4×2` → `16:9`、`4×3` → `4:3`），提示词强约束「无文字、无图标、低频柔和景深、居中留呼吸空间」；
   - 离线 `local_only` 模式下遵守数据零出境红线，自动优雅降级为 `tinted_frost` 或 `aurora_mesh` 并透明告知用户。
4. **Rust 插件动态封面（`plugin_signal`）**：如音乐播放器专辑封面、天气氛围图等由插件信号推送受控本地资产或已校验数据，宿主在 `.sd-card-backdrop` 层以 **`320ms` 双槽交叉淡入淡出**平滑切换，沙箱 `iframe` 保持零图像外链、零 CSP 放宽。

#### 2. CoreImage 离屏预降采样、预烘焙模糊与光学元数据一次性提取
- **静态常态零模糊开销**：导入或生成图片时，`WidgetAssetStore` 校验 PNG/JPEG/WebP/HEIC 魔数与体积上限（`<= 24 MB`），在后台队列以 `CoreImage` 执行：
  1. 降采样至长边 **`256–320px`**（保留低频光影氛围，极大降低显存与磁盘占用）；
  2. `CIAffineClamp` 边缘钳制（杜绝高斯模糊产生白边黑角）→ `CIGaussianBlur(inputRadius: blurRadiusPx)`；
  3. 编码为高压缩比 WebP（约 **`10–25 KB`**）按内容哈希原子落盘为 `WidgetAssets/<sha16>.webp`（同时保留低分辨率原图缓存用于滑块拖动后快速重烘焙）。
- **滑块拖动 60fps 双轨预览**：用户拖动模糊度滑块期间，前端仅对 `256px` 低分辨率图自身应用单元素 `filter: blur(Npx) scale(1.14)`（**非 `backdrop-filter`**，零重排、零穿透合成开销），松手 `250ms` 防抖后触发原生后台重烘焙并无缝切回零 `filter` 静态预模糊位图。
- **一次性光学元数据提取与 WCAG AA ≥ 4.5:1 确定性护盾**：
  - 导入时一次性计算并回写 3 项元数据至 `appearance.backdrop.image`：`dominantColor`（6 位 Hex 主色）、`avgLuminance`（平均相对亮度 `[0, 1]`）与 `p90Luminance`（高光 90 分位亮度 $L_{\text{peak}} \in [0, 1]$）；
  - 前端摒弃发脏纯黑遮罩，生成主色护盾 `scrimBase = color-mix(in srgb, dominantColor 32%, #0B0E14)` 并按确定性公式反解最小安全透明度（受契约硬下限 `scrimOpacityFloor >= 0.20` 兜底）：
    $$\alpha_{\min} = \text{clamp}\left(\frac{L_{\text{peak}} - 0.108}{L_{\text{peak}} - 0.015},\; 0.28,\; 0.72\right)$$
    叠加方向性渐晕后，即便是纯白雪景照片次文对比度仍稳居 **≥ 4.8:1**；深色夜景封面则自然降至 `0.28` 充分释放通透层次。
- **孤儿资产 GC**：当组件被永久删除、清空背景图或 App 空闲维护时，扫描 SQLite `widgets.appearance_json` 与 `TurnCheckpoint` 撤销栈中的全部存活 `assetRef`，自动回收未被引用的孤儿 `WidgetAssets/<sha16>.webp` 文件。

---

### 3.3 双 Host `SmartDesktopSchemeHandler`（`smartdesktop://assets/<assetId>`）

扩展原生 `SmartDesktopSchemeHandler` 路由，在既有 `smartdesktop://app/` 之外新增 **`smartdesktop://assets/<assetId>`** 只读资产通道，作为图片读取的唯一信任边界：
1. **严格单段文件名正则**：路径段必须严格匹配 `^[a-z0-9_-]{8,64}\.(png|jpg|jpeg|webp)$`，拒绝任何 `/`、`..`、查询串绕过或非常规扩展名。
2. **符号链接防穿越守卫**：对目标路径调用 `resolvingSymlinksInPath()` 并断言结果路径严格以规范化 `WidgetAssets/` 目录前缀开头，彻底杜绝 symlink 越界读取。
3. **不可变缓存头**：因资产按内容 SHA 寻址不可变，响应直接附带 `Cache-Control: public, max-age=31536000, immutable` 与准确 `Content-Type`（`image/webp` 等），零重复磁盘 I/O。
4. **双 Host 同步注入**：同一 `SmartDesktopSchemeHandler`（含 `assets/` 路由）**同时注册至生产态桌面 `WKWebViewHost` 与离屏审校 `OffscreenVisualVerifier`**，保证 AI 视觉审校（`VisualCritiqueService`）在单组件特写截图中能够 100% 真实看见模糊背景图、主色 Scrim 与文字对比度。

---

### 3.4 五层光学合成、零降权沙箱适配与原生底座协同

```text
┌─────────────────────────────────────────────────────────────────────────┐
│ Layer 4 (Web z=2) : 1px Specular Rim 镜面高光 + 光标追光 ::before        │
│                     （混入 22% dominantColor，延续液态玻璃血统）          │
├─────────────────────────────────────────────────────────────────────────┤
│ Layer 3 (Web z=1) : 内容层 .sd-widget-content-frame / Sandbox <iframe>   │
│                     （100% 透明底、backdrop-filter: none、自适应墨水）    │
├─────────────────────────────────────────────────────────────────────────┤
│ Layer 2 (Web z=0) : 3.5% 防色带微噪点 Grain + 主色护盾 Scrim & 方向渐晕   │
├─────────────────────────────────────────────────────────────────────────┤
│ Layer 1 (Web z=0) : 预模糊低频氛围图 <img> (smartdesktop://assets/<id>)   │
│                     （CoreImage 预烘焙 WebP ~12KB，静态零模糊开销）       │
├─────────────────────────────────────────────────────────────────────────┤
│ Layer 0 (AppKit)  : NativeGlassBackdropView / NSGlassEffectView         │
│                     （opacity < 0.88 时 .clear + 主色 tintColor 折射壁纸）│
└─────────────────────────────────────────────────────────────────────────┘
```

1. **外层 `WidgetHost` 统一承载底图与护盾（零 Sandbox CSP 降权）**：模糊底图、极光网格、主色护盾与 3.5% 微噪点均由外层 `WidgetHost` 的 `.sd-card-backdrop` 渲染，沙箱 `iframe` 保持 `sandbox="allow-scripts"` 与 `STRICT_CSP` 一字不改，严格遵守零嵌套 `backdrop-filter` 红线。
2. **沙箱卡片级墨水与预设变量同步**：`SandboxWidgetHost` 根据 `appearance` 与 `p90Luminance` / `avgLuminance` / `inkMode` 解析出卡片最终墨水极性 `cardInk`（`"light" | "dark"`），向沙箱 `<html>` 实时注入：
   - `data-widget-preset="<preset>"`、`data-card-ink="light | dark"`、`data-density="compact | comfortable | spacious"`；
   - 局部运行时 CSS 变量 `--sd-card-accent`、`--sd-card-text-primary`、`--sd-card-text-secondary`、`--sd-card-surface-inset`；
   - 当系统处于 Light 模式但单卡配置深色模糊照片时，`data-card-ink="light"` 自动覆盖沙箱内全部正文、`.sd-btn` 与 `.sd-bento-tile` 为高对比亮墨水，彻底根治暗图黑字痛点。
3. **原生 `NativeGlassBackdropView` 与无障碍协同**：
   - 经既有 `HitRegion` 同步 `cornerRadius`（`default = 22 | compact = 16 | sharp = 12`）、`tintColor`（优先 `accentOverride` → `dominantColor` → 模板默认色）及 `glassStyle`（`warm_paper` 或 `backdrop.kind == "solid"` 或 `backdrop.image.opacity >= 0.88` 时自动切 `"none"` 节省原生模糊开销）；
   - 开启系统 `reducedTransparency: true` 时，所有带模糊图的卡片自动切为 100% 不透明主色高对比实面（对比度 ≥ 7:1），保障无障碍合规（详细视觉 Token 与样式工坊交互见 `docs/06-liquid-glass-design-spec.md` 第 10–12 节）。

---

### 3.5 SQLite Migration v4、2 个新 RPC 与第 16 号 Agent 工具 `style_widget`

1. **SQLite Migration v4（与 ADR-0009 同批原子升级）**：
   - 在 `widgets` 表新增可空列 `appearance_json TEXT`（与 ADR-0009 的 `plugins` 表合并为单一 `migrationV4Statements`，避免版本号割裂）；
   - `WidgetInstance` 新增可选强类型属性 `appearance: WidgetAppearance?`，天然纳入 `DesktopCheckpoint`（既有 10 轮 `TurnCheckpoint` 撤销栈），用户换肤或 AI 生图后点击「撤销此次调整」即可连同外观与背景图原子回滚。
2. **新增 2 个正交 Bridge RPC（规划待 Stage 3 写入 `shared/protocol/methods.schema.json`）**：
   - **`widget.updateAppearance`**：`params: { widgetId, appearance, applyToAll?, setAsDefault? }` → `result: { widget, snapshot }`（支持单卡实时落盘、全桌统一换肤及设为新建组件默认外观）；
   - **`widget.pickBackdropAsset`**：`params: { widgetId, mode: "file_picker" | "ai_generate", prompt?, blurRadiusPx? }` → `result: { assetRef, dominantColor, avgLuminance, p90Luminance, widget, snapshot }`（原生打开 `NSOpenPanel` 或调三通道 `LLMGateway.generateImage`，经 `WidgetAssetStore` 预烘焙落盘并返回完整光学元数据）。
3. **第 16 号 Agent 原子工具 `style_widget`（规划待 Stage 3 追加至 `shared/protocol/events.schema.json#/$defs/AssistantToolName`，15 → 16）**：
   - **定位**：轻量级外观与背景图定制工具，**绝不重写沙箱 HTML、绝不重新编译 Rust 插件**；
   - **入参**：`{ widgetId, preset?, backdropKind?, aiBackdropPrompt?, builtinAssetId?, blurRadiusPx?, opacity?, inkMode?, accentOverride?, borderStyle?, cornerStyle?, density?, decorations? }`；
   - **执行流**：
     - 纯样式/预设/内置图变更 → 毫秒级构造强类型 `WidgetAppearance` 落盘 SQLite 并推送快照；
     - 含 `aiBackdropPrompt` → 按组件 `grid.w / grid.h` 比例自动映射 `1:1` / `16:9` / `4:3`，调用三通道 `LLMGateway.generateImage` 生图 → `WidgetAssetStore` CoreImage 预烘焙与主色/亮度提取 → 落盘并推送；`local_only` 离线模式自动优雅降级为 `tinted_frost` / `aurora_mesh` 并如实反馈；
     - 遵循既有 `LockedWidgetGuard` 与 10 轮 `TurnCheckpoint` 原子撤销机制。

---

### 3.6 模块单向依赖核查

```mermaid
flowchart LR
    subgraph Core["SmartDesktopCore（纯领域 · 零 AppKit/WebKit）"]
        Models["WidgetAppearance (7 预设 + scrimOpacityFloor>=0.20)\nWidgetInstance (+appearance)\nAssistantToolName (+16号 style_widget)"]
        DB["SQLiteMigrations (v4: widgets.appearance_json)"]
        AssetProto["«protocol» WidgetAssetStoring"]
    end

    subgraph LLM["SmartDesktopLLM（仅依赖 Core · 零 WebKit）"]
        Agent["DesktopAgentService / AgentToolExecutor (+style_widget)\n复用三通道 LLMGateway.generateImage (按网格比例匹配画幅)"]
    end

    subgraph App["SmartDesktopApp（薄 UI 壳 · AppKit/CoreImage/WebKit）"]
        Store["WidgetAssetStore (CoreImage 预降采样/预烘焙 WebP\n+ dominantColor/avgLuminance/p90Luminance + 孤儿 GC)"]
        Scheme["SmartDesktopSchemeHandler (+smartdesktop://assets/<id>\n单段正则 + symlink 防穿越 + immutable 缓存)"]
        Router["BridgeRouter (+widget.updateAppearance / widget.pickBackdropAsset)"]
        Verifier["OffscreenVisualVerifier (同步注册 assets/ SchemeHandler)"]
        Glass["NativeGlassBackdropManager (cornerRadius / tintColor / none 节能)"]
    end

    subgraph Canvas["canvas/src（Web 画布）"]
        Host["WidgetHost (.sd-card-backdrop 5层合成 + 主色 WCAG Scrim)\nSandboxWidgetHost (data-widget-preset / data-card-ink / --sd-card-*)"]
        Studio["StyleStudioPopover (样式工坊 + 60fps 滑块预览 + 拖图即用)"]
    end

    LLM --> Core
    App --> Core
    App --> LLM
    Store -. "协议注入" .-> AssetProto
    Scheme -. "双 Host 复用" .-> Verifier
    Router <--> Canvas
```

---

## 4. 完整 7 步端到端数据流核对

### 链路 A：用户经样式工坊选图/拖图配置模糊感背景图片

| 步骤 | 环节 | 关键模型 / 契约 / 单一信任边界校验 |
| :--- | :--- | :--- |
| **1. 触发** | 用户在样式工坊点击「选择图片」（触发 `widget.pickBackdropAsset`）或直接从 Finder 拖拽图片松手至某小组件 | `WidgetPickBackdropAssetParams` / 原生拖拽代理 |
| **2. 原生受控摄取** | 原生 `NSOpenPanel`（或原生拖拽文件 URL）获取受控本地文件，**不信任任意前端路径字符串** | 根除 LFI 路径穿越 |
| **3. 预烘焙与元数据提取** | **【信任边界 1：`WidgetAssetStore`】** 校验图像魔数与体积 ≤ 24 MB，CoreImage 降采样 `256–320px` + `CIAffineClamp` + `CIGaussianBlur` 导出 WebP 至 `WidgetAssets/<sha16>.webp`，一次性算出 `dominantColor` / `avgLuminance` / `p90Luminance` | `WidgetAppearance.backdrop.image` |
| **4. 持久化落盘** | 更新 `widgets.appearance_json`（SQLite Migration v4），同步更新组件 `updatedAt: TimestampMs` | SQLite Migration v4 |
| **5. Bridge 同步** | `BridgeRouter` 返回 `{ assetRef, dominantColor, avgLuminance, p90Luminance, widget, snapshot }` 并广播 `state.snapshot` | `WidgetPickBackdropAssetResult` |
| **6. 双 Host 资产加载与五层合成** | **【信任边界 2：`SmartDesktopSchemeHandler`】** 正则 + symlink 校验放行 `smartdesktop://assets/<sha16>.webp`（带 `immutable` 缓存头）；外层 `WidgetHost` 渲染模糊 `<img>` + 主色 WCAG Scrim + 3.5% Grain，向沙箱注入 `data-card-ink` 与 `--sd-card-*`，并经 `HitRegion` 同步 `cornerRadius` / `tintColor` / `glassStyle` 给 `NativeGlassBackdropView` | 零嵌套 `backdrop-filter`、零 CSP 降权 |
| **7. 实时滑块微调与撤销闭环** | 用户拖动模糊度滑块时 60fps 瞬态单元素 `filter` 预览，松手 `250ms` 防抖调 `widget.updateAppearance` 触发原生后台重烘焙切回零 `filter` 静态图；删除组件时自动 GC 孤儿 WebP | 零断链、零死字段、零显存泄漏 |

### 链路 B：对话 Agent 调用第 16 号工具 `style_widget` AI 一句话生图换肤

| 步骤 | 环节 | 关键模型 / 契约 / 单一信任边界校验 |
| :--- | :--- | :--- |
| **1. 触发** | 用户对桌面助手说「把专注计时卡片换成京都雨夜的朦胧氛围图风格」 | `assistant.sendMessage` |
| **2. 工具规划** | `DesktopAgentService` 识别外观意图，调用第 16 号工具 `style_widget`（`preset: "frosted_photo"`, `aiBackdropPrompt: "..."`），**不触发 HTML 重写** | `AssistantToolName.style_widget` |
| **3. 压栈与比例生图** | 首写前压入 10 轮 `TurnCheckpoint`；按组件 `grid.w/grid.h` 匹配 `1:1`/`16:9`/`4:3` 调用三通道 `LLMGateway.generateImage`（`local_only` 自动优雅降级 `tinted_frost`） | 复用既有生图三通道与故障切换 |
| **4. 校验与预烘焙** | `WidgetAssetStore` 经魔数与体积校验后离屏预烘焙模糊 WebP 并提取 `dominantColor` / `p90Luminance`，写回 `widgets.appearance_json` | `scrimOpacityFloor >= 0.20` 硬护栏 |
| **5. 离屏视觉协同（可选审校）** | 若开启单组件特写审校，`OffscreenVisualVerifier` 借助同一 `SmartDesktopSchemeHandler` 真实加载 `smartdesktop://assets/<sha16>.webp` 验证前景对比度 | 双 Host 资产通道一致 |
| **6. Bridge 推送与渲染** | 返回 `AssistantSendMessageResult`（含 `toolCalls(style_widget)` 与权威 `StateSnapshot`）；画布无刷新平滑换肤并同步 `data-card-ink` | 零白屏、零中断沙箱状态 |
| **7. 一键原子撤销** | 用户点击气泡底栏「↩ 撤销此次调整」调用 `assistant.undoTurn`，从 `TurnCheckpoint` 原子恢复原 `appearance_json`（包括取消背景图） | 端到端闭环可逆 |

---

## 5. 风险与缓解措施

| 风险 | 缓解措施 |
| :--- | :--- |
| 用户上传高亮度纯白或杂乱照片导致卡片文字无法阅读 | 契约硬下限 `scrimOpacityFloor >= 0.20` + 基于 `p90Luminance` 的确定性反解护盾公式（自动升至最高 `0.72` 叠加方向渐晕）+ 自动翻转 `data-card-ink`，实测全图片对比度 ≥ 4.8:1 |
| 多张模糊图组件同屏导致 GPU 发热或掉帧 | 静态常态 100% 使用 CoreImage 预降采样（`256–320px`）预烘焙 WebP（GPU 模糊开销 ≈ 0），严禁嵌套 `backdrop-filter`；不透明实面预设自动将原生底座切至 `glassStyle: "none"` |
| `smartdesktop://assets/` 遭前端恶意构造路径读取用户隐私文件 | 单段正则 `^[a-z0-9_-]{8,64}\.(png\|jpg\|jpeg\|webp)$` + `resolvingSymlinksInPath()` 严格限定在 `WidgetAssets/` 目录内；前端无法传入任意本地路径，用户选图仅由原生 `NSOpenPanel` 发起 |
| 频繁 AI 生图或换图造成 `WidgetAssets/` 磁盘垃圾累积 | 内容寻址自动去重 + 每次删除组件/空闲维护扫描 SQLite 与撤销栈引用集执行孤儿 WebP GC |
| 存量老数据或历史单元测试因新增字段失败 | `WidgetBaseProperties.appearance` 为完全可选字段，省略即回退 `liquid_glass`；Migration v4 新增可空列 `widgets.appearance_json` 对存量数据库零破坏 |

---

## 6. 分角色派单清单（供 Stage 3 启动实施）

| 角色 | 精确交付职责 | 涉及目录（严守红线） |
| :--- | :--- | :--- |
| **`smartdesktop-designer`** | 在 `docs/06-liquid-glass-design-spec.md` 补充第 10–12 节（7 套预设完整 Token 数值表、五层模糊底图光学规范、样式工坊 Popover 交互与验收红线）及按需扩展 `theme-tokens.schema.json` | `docs/06-liquid-glass-design-spec.md`、`shared/widget-schema/theme-tokens.schema.json` |
| **`smartdesktop-architect`** | Stage 3 契约解冻时在 `widget-spec.schema.json` 新增可选 `appearance`（`WidgetAppearance`）、在 `methods.schema.json` 新增 `widget.updateAppearance` & `widget.pickBackdropAsset`、在 `events.schema.json` 追加第 16 号工具 `style_widget` | `shared/protocol/`、`shared/widget-schema/`、`shared/fixtures/` |
| **`smartdesktop-native-dev`** | ① 落地 `WidgetAppearance` 领域模型与 SQLite Migration v4 `widgets.appearance_json`；<br>② 实现 `WidgetAssetStore`（CoreImage 预降采样/预烘焙 WebP、`dominantColor`/`avgLuminance`/`p90Luminance` 提取、孤儿 GC）；<br>③ 扩展 `SmartDesktopSchemeHandler` 支持 `smartdesktop://assets/<id>` 并双 Host 注入 `WKWebViewHost` + `OffscreenVisualVerifier`；<br>④ 落地 `widget.updateAppearance`、`widget.pickBackdropAsset`（含 `NSOpenPanel`）与第 16 号工具 `style_widget`（复用三通道生图、离线降级、`TurnCheckpoint` 撤销） | `macos/Sources/` |
| **`smartdesktop-canvas-dev`** | ① 实现外层 `WidgetHost` 五层光学合成（预模糊 `<img>` + 主色 WCAG Scrim + 3.5% Grain + 7 套预设样式 + `320ms` 封面淡入淡出）与 `HitRegion` 底座联动；<br>② 升级 `SandboxWidgetHost` 注入 `data-widget-preset`、`data-card-ink`、`data-density` 与 `--sd-card-*`；<br>③ 实现「样式工坊 Popover」（60fps 滑块瞬态预览、AI 生图入口、批量应用）与 Finder 拖图即用交互 | `canvas/src/` |
| **`smartdesktop-qa`** | 补齐契约校验（`WidgetAppearance`、`scrimOpacityFloor >= 0.20`、2 个新 RPC、16 工具）、`WidgetAssetStore` CoreImage 预烘焙与孤儿 GC 单测、`SchemeHandler` 路径穿越/symlink 攻防测试、`style_widget` 撤销与离线降级测试、以及 7 套预设 + 亮系统暗图 `data-card-ink` + `reducedTransparency` 视觉回归测试，全绿通过三大验收脚本 | `macos/Tests/`、`canvas/tests/`、`tests/` |
