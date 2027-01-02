# 定义 ADR-0014 统一小组件脚手架跨端契约与 CLI 端到端测试使用的统一常量。

from __future__ import annotations

DEF_WIDGET_SCAFFOLD_SPEC: str = "WidgetScaffoldSpec"  # 统一小组件脚手架清单根定义名称
DEF_WIDGET_STORAGE_ENVELOPE: str = "WidgetStorageEnvelope"  # 前端版本化存储信封定义名称
DEF_PLUGIN_KV_ENVELOPE: str = "PluginKVEnvelope"  # Rust 插件版本化 KV 信封定义名称
DEF_PLUGIN_CMD_SUCCESS_ENVELOPE: str = "PluginCommandSuccessEnvelope"  # Rust 指令成功响应信封定义名称
DEF_SCAFFOLD_SLOT_CLASS: str = "WidgetScaffoldSlotClass"  # 15 项标准槽位类名白名单定义名称
DEF_STANDARD_CMD_NAME: str = "PluginStandardCommandName"  # 保留通用刷新指令枚举定义名称

EXPECTED_SCAFFOLD_SLOTS: tuple[str, ...] = (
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
)  # ADR-0014 固化的 15 个标准槽位类名列表

SAMPLE_TS_MS: int = 1_798_516_800_000  # 脚手架契约正负例使用的固定 Unix 毫秒时间戳
SCHEMA_VERSION_VALID: int = 1  # 合法版本化信封版本号正例
SCHEMA_VERSION_ZERO: int = 0  # 违反 minimum:1 的非法版本号负例
SCAFFOLD_VERSION_INVALID: int = 2  # 违反 const:1 的非法脚手架版本号负例
INVALID_SLOT_CLASS: str = "sd-custom-slot"  # 不在 15 项白名单内的非法槽位类名负例
INVALID_WIDGET_ID: str = "BadWidgetId"  # 含大写字母违反 id 正则的非法标识负例
FORBIDDEN_ACTION_RUN_SHELL: str = "run_shell"  # 严禁声明的 Shell 动作负例
EXTRA_FIELD_KEY: str = "unexpectedField"  # 验证 additionalProperties:false 的非法额外键名

SANDBOX_SDK_SCRIPT_PATH: str = "canvas/src/widgets/sandbox/sandboxSdkScript.ts"  # 前端沙箱 SDK 组装源码路径
SANDBOX_RUNTIME_PATH: str = "canvas/src/widgets/sandbox/sandboxWidgetRuntime.ts"  # 前端统一脚手架运行时源码路径
RUST_SDK_LIB_PATH: str = "tools/sd-plugin-sdk/src/lib.rs"  # Rust 微 SDK 主源码路径
SCAFFOLD_CLI_SCRIPT_PATH: str = "scripts/scaffold-widget.sh"  # 统一小组件脚手架 CLI 入口脚本路径

REQUIRED_SANDBOX_RUNTIME_TOKENS: tuple[str, ...] = (
    "defineWidget",
    "ui",
    "getEnvelope",
    "setEnvelope",
)  # 前端沙箱 SDK 与运行时必须暴露的 ADR-0014 核心符号列表

REQUIRED_RUST_SDK_TOKENS: tuple[str, ...] = (
    "kv_get_envelope",
    "kv_set_envelope",
    "ok_response",
    "pub mod testing",
)  # Rust 微 SDK 必须暴露的 ADR-0014 核心方法与测试模块符号列表

CLI_KIND_SANDBOX: str = "sandbox"  # 脚手架 CLI 生成纯沙箱组件的参数值
CLI_KIND_RUST_PLUGIN: str = "rust-plugin"  # 脚手架 CLI 生成 Rust 插件的参数值
CLI_KIND_SCHEMA: str = "schema"  # 脚手架 CLI 生成内置 Schema 组件的参数值
CLI_SANDBOX_ID: str = "quick-timer"  # CLI 端到端测试纯沙箱小组件 ID
CLI_SANDBOX_TITLE: str = "专注计时器"  # CLI 端到端测试纯沙箱小组件标题
CLI_SANDBOX_SIZE: str = "S"  # CLI 端到端测试纯沙箱小组件尺寸
CLI_PLUGIN_ID: str = "focus-probe"  # CLI 端到端测试 Rust 插件 ID
CLI_PLUGIN_TITLE: str = "专注探针"  # CLI 端到端测试 Rust 插件标题
CLI_PLUGIN_SIZE: str = "M"  # CLI 端到端测试 Rust 插件尺寸
CLI_SCHEMA_ID: str = "build-card"  # CLI 端到端测试内置 Schema 小组件 ID
CLI_SCHEMA_TITLE: str = "构建状态"  # CLI 端到端测试内置 Schema 小组件标题
CLI_SCHEMA_SIZE: str = "M"  # CLI 端到端测试内置 Schema 小组件尺寸
CLI_SCAFFOLD_JSON: str = "scaffold.json"  # 脚手架生成清单文件名
CLI_WIDGET_HTML: str = "widget.html"  # 脚手架生成沙箱前端文件名
CLI_RUST_MAIN_RS: str = "src/main.rs"  # 脚手架生成 Rust 插件主源码相对路径
CLI_TAMPER_FETCH_SNIPPET: str = "\n<script>fetch('https://evil.example');</script>\n"  # 破坏性篡改注入外网 fetch 的样本
CLI_TAMPER_BLUR_SNIPPET: str = "\n<style>.x { backdrop-filter: blur(10px); }</style>\n"  # 破坏性篡改注入嵌套模糊的样本
CLI_TAMPER_UNSAFE_SNIPPET: str = "\nfn bad() { unsafe {} }\n"  # 破坏性篡改注入 Rust unsafe 的样本
CLI_CARGO_TIMEOUT_SECONDS: int = 120  # 临时生成的 Rust 插件执行 cargo test 的超时秒数
CLI_CARGO_TEST_NAME: str = "scaffold_contract_baseline"  # 生成的 Rust 插件默认单测基线名称
