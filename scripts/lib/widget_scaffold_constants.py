# 定义 SmartDesktop 统一小组件与 Rust 插件脚手架生成及校验使用的常量配置。

from __future__ import annotations

from pathlib import Path

REPO_ROOT: Path = Path(__file__).resolve().parents[2]  # 仓库根目录绝对路径
DEFAULT_SDK_PATH: Path = REPO_ROOT / "tools" / "sd-plugin-sdk"  # 仓库内 sd-plugin-sdk 默认目录路径

CLI_KIND_SANDBOX: str = "sandbox"  # CLI 参数中纯沙箱小组件类型标识
CLI_KIND_RUST_PLUGIN: str = "rust-plugin"  # CLI 参数中 Rust 插件小组件类型标识
CLI_KIND_SCHEMA: str = "schema"  # CLI 参数中内置 Schema 小组件类型标识
CLI_KINDS: tuple[str, ...] = (
    CLI_KIND_SANDBOX,
    CLI_KIND_RUST_PLUGIN,
    CLI_KIND_SCHEMA,
)  # CLI 支持的脚手架目标类型列表

SCHEMA_KIND_SANDBOX: str = "sandbox"  # Schema 契约中纯沙箱小组件类型枚举值
SCHEMA_KIND_RUST_PLUGIN: str = "rust_plugin"  # Schema 契约中 Rust 插件小组件类型枚举值
SCHEMA_KIND_SCHEMA: str = "schema"  # Schema 契约中内置 Schema 小组件类型枚举值
CLI_TO_SCHEMA_KIND: dict[str, str] = {
    CLI_KIND_SANDBOX: SCHEMA_KIND_SANDBOX,
    CLI_KIND_RUST_PLUGIN: SCHEMA_KIND_RUST_PLUGIN,
    CLI_KIND_SCHEMA: SCHEMA_KIND_SCHEMA,
}  # CLI 类型参数到 Schema kind 枚举值的映射表
ALLOWED_SCHEMA_KINDS: frozenset[str] = frozenset(CLI_TO_SCHEMA_KIND.values())  # Schema 允许的 kind 枚举值集合

ALLOWED_SIZES: tuple[str, ...] = ("S", "M", "L", "XL")  # 允许的小组件语义尺寸档位元组
ALLOWED_SIZE_SET: frozenset[str] = frozenset(ALLOWED_SIZES)  # 允许的小组件语义尺寸档位集合
DEFAULT_SIZE: str = "M"  # 生成脚手架时默认采用的尺寸档位

SCAFFOLD_VERSION: int = 1  # 统一脚手架契约版本号
STORAGE_SCHEMA_VERSION: int = 1  # 统一持久化状态与 KV 信封默认版本号
DEFAULT_PLUGIN_INTERVAL_MS: int = 5000  # Rust 插件默认定时采样周期（毫秒）
MIN_PLUGIN_INTERVAL_MS: int = 500  # Rust 插件允许的最小采样周期（毫秒）
MAX_PLUGIN_INTERVAL_MS: int = 3600000  # Rust 插件允许的最大采样周期（毫秒）
DEFAULT_PLUGIN_VERSION: str = "0.1.0"  # 生成的 Rust 插件与 Cargo 包默认版本号
DEFAULT_PLUGIN_BUILD_KIND: str = "cargo"  # 脚手架生成的 Rust 插件默认构建形态
DEFAULT_PLUGIN_SOURCE: str = "local"  # 脚手架生成的 Rust 插件默认来源标识
DEFAULT_METRIC_NAME: str = "metrics"  # 未显式指定主题时 Rust 插件默认指标后缀
DEFAULT_SIGNAL_TOPIC: str = "system.time"  # 未显式指定主题时沙箱与 Schema 组件默认订阅信号
RESERVED_REFRESH_COMMAND: str = "refresh"  # 所有交互型 Rust 插件约定的保留刷新指令名
DEFAULT_SANDBOX_ACTIONS: tuple[str, ...] = ("copy_text",)  # 脚手架默认申请的安全原生动作白名单
DEFAULT_PLUGIN_COMMANDS: tuple[str, ...] = (RESERVED_REFRESH_COMMAND,)  # 脚手架默认声明的插件双向指令列表
SAMPLE_TIMESTAMP_MS: int = 1798516800000  # 单元测试样本使用的固定 Unix 毫秒时间戳

TITLE_MIN_LEN: int = 1  # 小组件标题允许的最小字符数
TITLE_MAX_LEN: int = 80  # 小组件标题允许的最大字符数
PLUGIN_TOPIC_MIN_LEN: int = 12  # 插件信号主题允许的最小字符数
PLUGIN_TOPIC_MAX_LEN: int = 72  # 插件信号主题允许的最大字符数
PLUGIN_FS_PATHS_MAX_ITEMS: int = 16  # 插件只读文件目录声明允许的最大条目数
PLUGIN_FS_PATH_MAX_LEN: int = 512  # 单条插件只读文件目录路径允许的最大长度

WIDGET_ID_PATTERN: str = r"^[a-z][a-z0-9_-]{1,31}$"  # 合法小组件与插件 ID 的正则约束
PLUGIN_TOPIC_PATTERN: str = r"^plugin\.[a-z][a-z0-9_-]{1,31}\.[a-z][a-z0-9_-]{1,31}$"  # 合法插件信号主题的正则约束
PLUGIN_COMMAND_PATTERN: str = r"^[a-z][a-z0-9_-]{0,31}$"  # 合法插件双向指令名的正则约束
HTML_DOCUMENT_SHELL_PATTERN: str = r"(?i)<!doctype\b|<html\b|<body\b"  # 匹配沙箱片段中禁止出现的完整文档壳标签
HTML_BACKDROP_FILTER_PATTERN: str = r"(?i)(?:-webkit-)?backdrop-filter\s*:\s*([^;\"'<>}]+)"  # 匹配内联样式中的 backdrop-filter 声明
CSS_BACKDROP_NONE: str = "none"  # 唯一允许在沙箱片段内出现的 backdrop-filter 属性值
CSS_IMPORTANT_SUFFIX: str = "!important"  # 校验 CSS 属性值时需剥离的优先级后缀

CANONICAL_SLOTS: tuple[str, ...] = (
    "sd-widget-root",
    "sd-w-header",
    "sd-w-title-group",
    "sd-w-title",
    "sd-w-subtitle",
    "sd-w-status",
    "sd-w-body",
    "sd-w-section",
    "sd-w-footer",
    "sd-w-actions",
    "sd-scroll",
    "sd-w-loading",
    "sd-w-error",
    "sd-w-banner",
    "sd-empty",
)  # ADR-0014 固化的 15 个标准 Liquid Glass 布局与反馈槽位类列表
CANONICAL_SLOT_SET: frozenset[str] = frozenset(CANONICAL_SLOTS)  # 15 个标准槽位类集合

ALLOWED_SIGNAL_TOPICS: frozenset[str] = frozenset({
    "projects.recent",
    "ports.listening",
    "context.brief",
    "inbox.recent",
    "chrome.recent",
    "system.time",
})  # capabilities.schema.json 定义的内置只读信号主题白名单
ALLOWED_SAFE_ACTIONS: frozenset[str] = frozenset({
    "open_project_editor",
    "open_in_iterm2",
    "open_in_chrome",
    "reveal_in_finder",
    "quick_look_file",
    "copy_text",
})  # capabilities.schema.json 定义的 6 项安全原生动作白名单
FORBIDDEN_ACTION_RUN_SHELL: str = "run_shell"  # 严禁在任意能力声明中出现的壳命令动作标识

SCAFFOLD_REQUIRED_KEYS: tuple[str, ...] = (
    "scaffoldVersion",
    "kind",
    "id",
    "title",
    "sizeHint",
    "storageSchemaVersion",
    "layoutSlots",
    "capabilities",
)  # scaffold.json 顶层必填键列表
SCAFFOLD_ALLOWED_KEYS: frozenset[str] = frozenset(SCAFFOLD_REQUIRED_KEYS + ("plugin",))  # scaffold.json 顶层允许键集合
CAPABILITIES_REQUIRED_KEYS: tuple[str, ...] = ("subscriptions", "actions", "storage")  # capabilities 块必填键列表
CAPABILITIES_ALLOWED_KEYS: frozenset[str] = frozenset({
    "subscriptions",
    "pluginSubscriptions",
    "pluginCommands",
    "actions",
    "storage",
})  # capabilities 块允许键集合
PLUGIN_REQUIRED_KEYS: tuple[str, ...] = (
    "pluginId",
    "intervalMs",
    "topics",
    "permissions",
    "commands",
)  # plugin 块必填键列表
PLUGIN_ALLOWED_KEYS: frozenset[str] = frozenset(PLUGIN_REQUIRED_KEYS)  # plugin 块允许键集合
PLUGIN_PERMISSIONS_REQUIRED_KEYS: tuple[str, ...] = (
    "readSystemMetrics",
    "readFilesystemPaths",
    "networkLocalhost",
    "spawnSubprocess",
)  # plugin.permissions 块必填键列表
PLUGIN_PERMISSIONS_ALLOWED_KEYS: frozenset[str] = frozenset(PLUGIN_PERMISSIONS_REQUIRED_KEYS)  # plugin.permissions 块允许键集合

FILE_SCAFFOLD_JSON: str = "scaffold.json"  # 统一脚手架清单文件名
FILE_WIDGET_HTML: str = "widget.html"  # 沙箱与 Rust 插件前端片段文件名
FILE_MANIFEST_JSON: str = "manifest.json"  # Rust 插件元数据清单文件名
FILE_CARGO_TOML: str = "Cargo.toml"  # Rust 插件 Cargo 工程清单文件名
FILE_RUST_MAIN: str = "src/main.rs"  # Rust 插件主入口源码相对路径
TEST_TS_SUFFIX: str = ".test.ts"  # 沙箱小组件契约测试文件后缀
TEST_TSX_SUFFIX: str = ".test.tsx"  # Schema 小组件单元测试文件后缀
SCHEMA_WIDGET_SUFFIX: str = "Widget.tsx"  # Schema 小组件模板子类文件名后缀

HTML_REQUIRED_MARKERS: tuple[tuple[str, str], ...] = (
    ("sd-widget-root", "widget.html 必须包含标准根槽位类 .sd-widget-root"),
    ("SmartDesktop.defineWidget", "widget.html 必须通过 SmartDesktop.defineWidget 注册小组件生命周期"),
)  # widget.html 必须包含的结构与运行时标记列表
HTML_FORBIDDEN_API_PATTERNS: tuple[tuple[str, str], ...] = (
    (r"\bfetch\s*\(", "widget.html 禁止调用外部网络接口 fetch()"),
    (r"\bXMLHttpRequest\b", "widget.html 禁止使用 XMLHttpRequest"),
    (r"\bWebSocket\b", "widget.html 禁止使用 WebSocket"),
    (r"\beval\s*\(", "widget.html 禁止动态代码执行 eval()"),
    (r"\bwindow\s*\??\.\s*webkit\b", "widget.html 禁止直接访问原生桥接 window.webkit"),
    (r"\blocalStorage\b", "widget.html 禁止使用 localStorage，请改用 SmartDesktop.storage.getEnvelope/setEnvelope"),
)  # widget.html 严禁出现的外网与敏感 API 正则清单

RUST_REQUIRED_MARKERS: tuple[tuple[str, str], ...] = (
    ("sd_plugin_sdk::run!", "src/main.rs 必须通过 sd_plugin_sdk::run! 注册插件入口"),
    ("fn on_command", "src/main.rs 必须实现 fn on_command 指令分发器"),
    ("#[cfg(test)]", "src/main.rs 必须附带 #[cfg(test)] 单元测试模块"),
)  # Rust 插件源码必须包含的契约标记列表
RUST_FORBIDDEN_PATTERNS: tuple[tuple[str, str], ...] = (
    (r"\bunsafe\b", "src/main.rs 禁止使用 unsafe 代码块"),
    (r"\bfs::write\b", "src/main.rs 禁止调用 fs::write 写盘操作"),
    (r"\bremove_file\b", "src/main.rs 禁止调用 remove_file 删文件操作"),
)  # Rust 插件源码严禁出现的危险操作正则清单

ERR_DIR_MISSING: str = "DIR_MISSING"  # 目标校验目录不存在错误码
ERR_SCAFFOLD_MISSING: str = "SCAFFOLD_MISSING"  # 缺少 scaffold.json 文件错误码
ERR_SCAFFOLD_JSON: str = "SCAFFOLD_JSON"  # scaffold.json 无法解析为 JSON 对象错误码
ERR_SCAFFOLD_SCHEMA: str = "SCAFFOLD_SCHEMA"  # scaffold.json 字段违反契约约束错误码
ERR_CAPABILITIES: str = "CAPABILITIES"  # capabilities 声明违反安全闭环红线错误码
ERR_HTML_MISSING: str = "HTML_MISSING"  # 缺少必填 widget.html 文件错误码
ERR_HTML_CONTRACT: str = "HTML_CONTRACT"  # widget.html 缺少必要槽位或运行时调用错误码
ERR_HTML_SECURITY: str = "HTML_SECURITY"  # widget.html 包含禁止的外网或敏感 API 错误码
ERR_HTML_BACKDROP: str = "HTML_BACKDROP"  # widget.html 违反单层模糊红线错误码
ERR_HTML_SHELL: str = "HTML_SHELL"  # widget.html 包含禁止的文档壳标签错误码
ERR_PLUGIN_CONTRACT: str = "PLUGIN_CONTRACT"  # Rust 插件绑定声明与能力清单不一致错误码
ERR_RUST_MISSING: str = "RUST_MISSING"  # 缺少 Rust 插件关键文件错误码
ERR_RUST_CONTRACT: str = "RUST_CONTRACT"  # Rust 源码缺少必要入口、指令或单测错误码
ERR_RUST_SECURITY: str = "RUST_SECURITY"  # Rust 源码触发安全红线错误码

EXIT_OK: int = 0  # 工具执行或校验成功退出码
EXIT_ERROR: int = 1  # 工具参数非法、写入失败或校验不通过退出码

RUST_MAIN_RS_TEMPLATE: str = """// {title} Rust 插件（遵循 ADR-0014 统一脚手架标准）。
use sd_plugin_sdk::{{json, Context, JsonValue, LogLevel, Plugin, PluginError}};

const STORAGE_SCHEMA_VERSION: u32 = {ver}; // KV 状态信封版本号
const KV_STATE_KEY: &str = "state"; // 插件持久化状态 KV 键名
const TOPIC_METRICS: &str = {js_topic}; // 推送的指标信号主题
const DEFAULT_LIMIT: usize = 5; // 默认展示条目数量上限
const MIN_LIMIT: i64 = 1; // 配置项 limit 允许的最小值
const MAX_LIMIT: i64 = 20; // 配置项 limit 允许的最大值

/// 维护 {title} 插件的运行态配置与刷新计数。
struct {struct_name} {{
    limit: usize,
    refresh_count: i64,
}}

impl {struct_name} {{
    /// 将当前插件状态按版本化 KV 信封写入宿主代管存储。
    fn persist_state(&self, ctx: &mut Context) -> Result<(), PluginError> {{
        ctx.kv_set_envelope(KV_STATE_KEY, STORAGE_SCHEMA_VERSION, json!({{ "refreshCount": self.refresh_count }}))
    }}

    /// 采样并推送 camelCase 指标信号载荷。
    fn emit_metrics(&self, ctx: &mut Context) -> Result<(), PluginError> {{
        let payload = json!({{
            "title": {js_title},
            "limit": self.limit as i64,
            "refreshCount": self.refresh_count,
            "items": [{{ "label": {js_title}, "value": format!("x{{}}", self.refresh_count) }}],
            "updatedAt": ctx.now_ms()
        }});
        ctx.emit(TOPIC_METRICS, payload)
    }}
}}

impl Plugin for {struct_name} {{
    /// 初始化插件配置并从版本化 KV 信封恢复状态。
    fn init(ctx: &mut Context) -> Result<Self, PluginError> {{
        let limit = ctx.config().get_i64("limit").unwrap_or(DEFAULT_LIMIT as i64).clamp(MIN_LIMIT, MAX_LIMIT) as usize;
        let refresh_count = ctx.kv_get_envelope(KV_STATE_KEY, STORAGE_SCHEMA_VERSION)
            .and_then(|data| data.get_i64("refreshCount"))
            .unwrap_or(0);
        ctx.log(LogLevel::Info, "{widget_id} initialized");
        Ok(Self {{ limit, refresh_count }})
    }}

    /// 定时采样并推送最新 camelCase 指标帧。
    fn on_tick(&mut self, ctx: &mut Context) -> Result<(), PluginError> {{
        self.emit_metrics(ctx)
    }}

    /// 响应双向交互指令并统一返回标准成功信封。
    fn on_command(&mut self, cmd: &str, _params: &JsonValue, ctx: &mut Context) -> Result<JsonValue, PluginError> {{
        match cmd {{
            "refresh" => {{
                self.refresh_count += 1;
                self.persist_state(ctx)?;
                self.on_tick(ctx)?;
                Ok(ctx.ok_response(Some(json!({{ "refreshCount": self.refresh_count }}))))
            }}
            _ => Err(PluginError::unknown_command(cmd)),
        }}
    }}

    /// 热更新插件配置并立即推送最新状态。
    fn on_config_change(&mut self, cfg: &JsonValue, ctx: &mut Context) -> Result<(), PluginError> {{
        if let Some(next_limit) = cfg.get_i64("limit") {{
            self.limit = next_limit.clamp(MIN_LIMIT, MAX_LIMIT) as usize;
        }}
        self.emit_metrics(ctx)
    }}
}}

sd_plugin_sdk::run!({struct_name});

#[cfg(test)]
mod tests {{
    use super::*;
    use sd_plugin_sdk::testing::TestContext;

    #[test]
    fn scaffold_contract_baseline() {{
        let mut ctx = TestContext::new({js_id})
            .with_config(json!({{ "limit": 8 }}))
            .with_now_ms({ts});
        let mut plugin = {struct_name}::init(&mut ctx).expect("init should succeed");
        plugin.on_tick(&mut ctx).expect("on_tick should succeed");
        let signals = ctx.emitted_signals();
        assert_eq!(signals.len(), 1);
        assert_eq!(signals[0].topic, TOPIC_METRICS);
        assert_eq!(signals[0].data.get_i64("limit"), Some(8));
        let refresh_res = plugin.on_command("refresh", &json!({{}}), &mut ctx).expect("refresh should succeed");
        assert_eq!(refresh_res.get_bool("ok"), Some(true));
        assert_eq!(refresh_res.get_i64("updatedAt"), Some({ts}));
        let kv = ctx.kv_get_envelope(KV_STATE_KEY, STORAGE_SCHEMA_VERSION);
        assert_eq!(kv.and_then(|v| v.get_i64("refreshCount")), Some(1));
        let err = plugin.on_command("unknown_cmd", &json!({{}}), &mut ctx).expect_err("unknown command must fail");
        assert_eq!(err.code, "UNKNOWN_COMMAND");
    }}
}}
"""  # 遵循四段式结构与 TestContext 单测基线的 Rust 插件主源码模板

SCHEMA_WIDGET_TSX_TEMPLATE: str = """// 实现遵循 BaseWidgetTemplate 单层继承契约的 {title} 内置小组件。
import type {{ SchemaSpec, SizeHint, WidgetInstance }} from "@bridge/types";
import {{ BaseWidgetTemplate, type WidgetRenderContext }} from "@widgets/core/BaseWidgetTemplate";
import type {{ ReactNode }} from "react";

const DEFAULT_WIDGET_SIZE: SizeHint = {js_size}; // 当前内置小组件默认尺寸档位
const FALLBACK_EMPTY_TEXT: string = {js_title}; // 当前内置小组件默认占位标题

/** 渲染 {title} 声明式桌面小组件的模板子类。 */
export class {class_name} extends BaseWidgetTemplate {{
  readonly templateId: SchemaSpec["template"] = "blocks";
  override readonly defaultSizeHint: SizeHint = DEFAULT_WIDGET_SIZE;

  /** 返回顶部语义微标标题文案。 */
  override getEyebrowLabel(widget: WidgetInstance): string | null {{
    return widget.title || FALLBACK_EMPTY_TEXT;
  }}

  /** 渲染贴合液态玻璃的紧凑业务主体内容。 */
  renderBody(context: WidgetRenderContext): ReactNode {{
    return (
      <div className="sd-widget-root" data-widget-id={{context.widget.id}}>
        <div className="sd-w-body">
          <div className="sd-empty">{{context.widget.title || FALLBACK_EMPTY_TEXT}}</div>
        </div>
      </div>
    );
  }}
}}
"""  # 内置 Schema 小组件 BaseWidgetTemplate 单层子类源码模板

SCHEMA_TEST_TSX_TEMPLATE: str = """// 验证 {class_name} 内置小组件模板的默认尺寸与微标行为。
import type {{ WidgetInstance }} from "@bridge/types";
import {{ describe, expect, it }} from "vitest";
import {{ {class_name} }} from "./{class_name}";

describe({js_class}, () => {{
  it("exposes expected default size hint and eyebrow label", () => {{
    const template = new {class_name}();
    expect(template.defaultSizeHint).toBe({js_size});
    const mockWidget = {{ id: {js_id}, title: {js_title} }} as WidgetInstance;
    expect(template.getEyebrowLabel(mockWidget)).toBe({js_title});
  }});
}});
"""  # 内置 Schema 小组件基础 Vitest 测试骨架模板

