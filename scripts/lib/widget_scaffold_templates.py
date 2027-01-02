# 渲染符合 ADR-0014 统一脚手架标准的 sandbox、rust-plugin 与 schema 模板文件集。

from __future__ import annotations

import html
import json
import os
from pathlib import Path
import re

import widget_scaffold_constants as cfg


# 将小写连字符或下划线标识转换为大驼峰类型名。
def to_pascal_case(widget_id: str) -> str:
    return "".join(part.capitalize() for part in re.split(r"[-_]+", widget_id) if part)


# 将 JSON 对象格式化为带结尾换行符的标准 UTF-8 文本。
def format_json(payload: dict[str, object]) -> str:
    return json.dumps(payload, ensure_ascii=False, indent=2) + "\n"


# 计算 Cargo.toml 中指向 sd-plugin-sdk 目录的稳定路径字符串。
def resolve_sdk_dependency_path(out_dir: Path, explicit_sdk_path: str | None) -> str:
    if explicit_sdk_path:
        return Path(explicit_sdk_path).expanduser().resolve().as_posix()
    resolved_out = out_dir.resolve()
    resolved_sdk = cfg.DEFAULT_SDK_PATH.resolve()
    try:
        resolved_out.relative_to(cfg.REPO_ROOT.resolve())
        return Path(os.path.relpath(resolved_sdk, resolved_out)).as_posix()
    except ValueError:
        return resolved_sdk.as_posix()


# 渲染统一的 15 槽位 Liquid Glass 小组件 HTML 骨架并嵌入业务脚本。
def render_canonical_html_shell(
    widget_id: str,
    title: str,
    subtitle: str,
    status_extra_html: str,
    loading_text: str,
    empty_text: str,
    secondary_btn_html: str,
    script_body: str,
) -> str:
    escaped_id = html.escape(widget_id)
    escaped_title = html.escape(title)
    escaped_subtitle = html.escape(subtitle)
    copy_params = html.escape(json.dumps({"text": title}, ensure_ascii=False), quote=True)
    return (
        f'<div class="sd-widget-root" data-widget-id="{escaped_id}">\n'
        f'  <header class="sd-w-header">\n'
        f'    <div class="sd-w-title-group">\n'
        f'      <h2 class="sd-w-title">{escaped_title}</h2>\n'
        f'      <p class="sd-w-subtitle" data-slot="subtitle">{escaped_subtitle}</p>\n'
        f'    </div>\n'
        f'    <div class="sd-w-status">\n'
        f'      <span class="sd-badge sd-badge--success" data-slot="status-badge">运行中</span>\n'
        f'{status_extra_html}'
        f'    </div>\n'
        f'  </header>\n'
        f'  <div class="sd-w-banner" data-slot="banner" hidden></div>\n'
        f'  <main class="sd-w-body">\n'
        f'    <div class="sd-w-loading" data-slot="loading">{html.escape(loading_text)}</div>\n'
        f'    <div class="sd-w-error" data-slot="error" hidden></div>\n'
        f'    <section class="sd-w-section" data-slot="content" hidden>\n'
        f'      <div class="sd-scroll" data-slot="list">\n'
        f'        <div class="sd-empty" data-slot="empty" hidden>{html.escape(empty_text)}</div>\n'
        f'      </div>\n'
        f'    </section>\n'
        f'  </main>\n'
        f'  <footer class="sd-w-footer">\n'
        f'    <span class="sd-w-subtitle" data-slot="updated-at">--:--:--</span>\n'
        f'    <div class="sd-w-actions">\n'
        f'      {secondary_btn_html}\n'
        f'      <button type="button" class="sd-btn-primary" data-sd-action="copy_text" data-sd-params="{copy_params}">复制摘要</button>\n'
        f'    </div>\n'
        f'  </footer>\n'
        f'</div>\n'
        f'<script>\n'
        f'{script_body}'
        f'</script>\n'
    )


# 构造非插件类型（sandbox 或 schema）的 scaffold.json 契约对象。
def build_basic_scaffold_spec(
    schema_kind: str,
    widget_id: str,
    title: str,
    size_hint: str,
    signal_topic: str,
) -> dict[str, object]:
    return {
        "scaffoldVersion": cfg.SCAFFOLD_VERSION,
        "kind": schema_kind,
        "id": widget_id,
        "title": title,
        "sizeHint": size_hint,
        "storageSchemaVersion": cfg.STORAGE_SCHEMA_VERSION,
        "layoutSlots": list(cfg.CANONICAL_SLOTS),
        "capabilities": {
            "subscriptions": [signal_topic],
            "actions": list(cfg.DEFAULT_SANDBOX_ACTIONS),
            "storage": True,
        },
    }


# 渲染纯沙箱小组件的 15 槽位 HTML 与 defineWidget 脚本片段。
def render_sandbox_html(widget_id: str, title: str, signal_topic: str) -> str:
    js_id = json.dumps(widget_id, ensure_ascii=False)
    js_title = json.dumps(title, ensure_ascii=False)
    js_topic = json.dumps(signal_topic, ensure_ascii=False)
    ver = cfg.STORAGE_SCHEMA_VERSION
    script = (
        f"window.SmartDesktop.defineWidget({{\n"
        f"  id: {js_id},\n"
        f"  storageSchemaVersion: {ver},\n"
        f"  defaultState: {{ pinned: false }},\n"
        f"  topics: [{js_topic}],\n"
        f"  onInit(ctx) {{\n"
        f"    const env = window.SmartDesktop.storage.getEnvelope({ver}, ctx.defaultState);\n"
        f"    ctx.setState(env.data);\n"
        f"    const toggleBtn = ctx.root.querySelector('[data-slot=\"toggle-pin\"]');\n"
        f"    if (toggleBtn) {{\n"
        f"      toggleBtn.addEventListener(\"click\", () => {{\n"
        f"        const next = Object.assign({{}}, ctx.getState(), {{ pinned: !ctx.getState().pinned }});\n"
        f"        ctx.setState(next);\n"
        f"        window.SmartDesktop.storage.setEnvelope({ver}, next);\n"
        f"        window.SmartDesktop.ui.showBanner(ctx.root, next.pinned ? \"已标记置顶\" : \"已取消置顶\");\n"
        f"        ctx.render();\n"
        f"      }});\n"
        f"    }}\n"
        f"  }},\n"
        f"  onSignal(topic, payload, ctx) {{\n"
        f"    if (topic === {js_topic}) {{ ctx.setViewData(\"latest\", payload); ctx.render(); }}\n"
        f"  }},\n"
        f"  render(ctx) {{\n"
        f"    const ui = window.SmartDesktop.ui;\n"
        f"    const latest = ctx.getViewData(\"latest\");\n"
        f"    ui.setText(ctx.root, '[data-slot=\"status-badge\"]', ctx.getState().pinned ? \"已置顶\" : \"运行中\");\n"
        f"    if (!latest) {{ ui.setViewMode(ctx.root, \"loading\"); return; }}\n"
        f"    ui.setViewMode(ctx.root, \"content\");\n"
        f"    ui.setText(ctx.root, '[data-slot=\"updated-at\"]', String(latest.formatted ?? latest.updatedAt ?? \"已同步\"));\n"
        f"    const listEl = ctx.root.querySelector('[data-slot=\"list\"]');\n"
        f"    if (!listEl) {{ return; }}\n"
        f"    const items = Array.isArray(latest.items) ? latest.items : [{{ label: {js_title}, value: String(latest.formatted ?? \"Active\") }}];\n"
        f"    if (items.length === 0) {{ ui.renderEmpty(listEl, \"暂无展示数据\"); return; }}\n"
        f"    listEl.innerHTML = items.map((item) => '<div class=\"sd-row\"><span>' + ui.escapeHtml(String(item.label ?? \"\")) + '</span><span class=\"sd-badge\">' + ui.escapeHtml(String(item.value ?? \"\")) + '</span></div>').join(\"\");\n"
        f"  }},\n"
        f"}});\n"
    )
    return render_canonical_html_shell(
        widget_id=widget_id,
        title=title,
        subtitle=signal_topic,
        status_extra_html="",
        loading_text="正在同步本地信号…",
        empty_text="暂无展示数据",
        secondary_btn_html='<button type="button" class="sd-btn" data-slot="toggle-pin">切换置顶</button>',
        script_body=script,
    )


# 渲染 Rust 插件配套的 15 槽位沙箱前端片段。
def render_rust_plugin_html(widget_id: str, title: str, plugin_topic: str) -> str:
    js_id = json.dumps(widget_id, ensure_ascii=False)
    js_topic = json.dumps(plugin_topic, ensure_ascii=False)
    js_time = json.dumps(cfg.DEFAULT_SIGNAL_TOPIC, ensure_ascii=False)
    ver = cfg.STORAGE_SCHEMA_VERSION
    script = (
        f"window.SmartDesktop.defineWidget({{\n"
        f"  id: {js_id},\n"
        f"  storageSchemaVersion: {ver},\n"
        f"  defaultState: {{ lastRefreshCount: 0 }},\n"
        f"  topics: [{js_topic}, {js_time}],\n"
        f"  onInit(ctx) {{\n"
        f"    const env = window.SmartDesktop.storage.getEnvelope({ver}, ctx.defaultState);\n"
        f"    ctx.setState(env.data);\n"
        f"  }},\n"
        f"  onSignal(topic, payload, ctx) {{\n"
        f"    if (topic === {js_topic}) {{ ctx.setViewData(\"metrics\", payload); ctx.render(); }}\n"
        f"  }},\n"
        f"  onConfigChange(_nextConfig, ctx) {{\n"
        f"    window.SmartDesktop.ui.showBanner(ctx.root, \"插件配置已热更新\");\n"
        f"    ctx.render();\n"
        f"  }},\n"
        f"  onCommandSuccess(command, envelope, ctx) {{\n"
        f"    if (command === \"refresh\" && envelope && envelope.data) {{\n"
        f"      const next = Object.assign({{}}, ctx.getState(), {{ lastRefreshCount: Number(envelope.data.refreshCount ?? 0) }});\n"
        f"      ctx.setState(next);\n"
        f"      window.SmartDesktop.storage.setEnvelope({ver}, next);\n"
        f"      ctx.render();\n"
        f"    }}\n"
        f"  }},\n"
        f"  render(ctx) {{\n"
        f"    const ui = window.SmartDesktop.ui;\n"
        f"    const metrics = ctx.getViewData(\"metrics\");\n"
        f"    if (!metrics) {{ ui.setViewMode(ctx.root, \"loading\"); return; }}\n"
        f"    ui.setViewMode(ctx.root, \"content\");\n"
        f"    ui.setText(ctx.root, '[data-slot=\"updated-at\"]', String(metrics.updatedAt ?? \"--\"));\n"
        f"    const listEl = ctx.root.querySelector('[data-slot=\"list\"]');\n"
        f"    if (!listEl) {{ return; }}\n"
        f"    const items = Array.isArray(metrics.items) ? metrics.items : [];\n"
        f"    if (items.length === 0) {{ ui.renderEmpty(listEl, \"暂无活跃记录\"); return; }}\n"
        f"    listEl.innerHTML = items.map((item) => '<div class=\"sd-row\"><span>' + ui.escapeHtml(String(item.label ?? \"\")) + '</span><span class=\"sd-badge\">' + ui.escapeHtml(String(item.value ?? \"\")) + '</span></div>').join(\"\");\n"
        f"  }},\n"
        f"}});\n"
    )
    refresh_icon_btn = (
        '      <button type="button" class="sd-icon-btn" data-sd-command="refresh" '
        'aria-label="立即刷新" title="立即刷新">↻</button>\n'
    )
    return render_canonical_html_shell(
        widget_id=widget_id,
        title=title,
        subtitle="本地 Rust 插件实时同步",
        status_extra_html=refresh_icon_btn,
        loading_text="正在连接本地插件…",
        empty_text="暂无活跃记录",
        secondary_btn_html='<button type="button" class="sd-btn" data-sd-command="refresh">刷新</button>',
        script_body=script,
    )


# 渲染沙箱或 Rust 插件前端的 describeSandboxWidgetContract 契约测试骨架。
def render_sandbox_contract_test(widget_id: str, signal_topic: str, include_refresh: bool) -> str:
    js_id = json.dumps(widget_id, ensure_ascii=False)
    js_topic = json.dumps(signal_topic, ensure_ascii=False)
    ts = cfg.SAMPLE_TIMESTAMP_MS
    cmd_block = (
        f'  commandCases: [\n    {{\n      selector: \'[data-sd-command="refresh"]\',\n'
        f'      expectedCommand: "refresh",\n      mockResponse: {{ ok: true, updatedAt: {ts} }},\n    }},\n  ],\n'
        if include_refresh
        else ""
    )
    return (
        f"// 验证 {widget_id} 沙箱小组件满足 ADR-0014 统一脚手架契约。\n"
        'import { describeSandboxWidgetContract } from "../helpers/sandboxWidgetContract";\n'
        'import scaffoldSpec from "./scaffold.json";\n'
        'import widgetHtml from "./widget.html?raw";\n\n'
        f"describeSandboxWidgetContract({{\n"
        f"  name: {js_id},\n  scaffold: scaffoldSpec,\n  html: widgetHtml,\n"
        f"  sampleSignals: {{\n    {js_topic}: {{\n      formatted: \"10:00:00\",\n"
        f'      items: [{{ label: "Status", value: "OK" }}],\n      updatedAt: {ts},\n    }},\n  }},\n'
        f"{cmd_block}}});\n"
    )


# 构造 Rust 插件小组件的 scaffold.json 契约对象。
def build_rust_plugin_scaffold_spec(widget_id: str, title: str, size_hint: str, plugin_topic: str) -> dict[str, object]:
    return {
        "scaffoldVersion": cfg.SCAFFOLD_VERSION,
        "kind": cfg.SCHEMA_KIND_RUST_PLUGIN,
        "id": widget_id,
        "title": title,
        "sizeHint": size_hint,
        "storageSchemaVersion": cfg.STORAGE_SCHEMA_VERSION,
        "layoutSlots": list(cfg.CANONICAL_SLOTS),
        "capabilities": {
            "subscriptions": [cfg.DEFAULT_SIGNAL_TOPIC],
            "pluginSubscriptions": [plugin_topic],
            "pluginCommands": list(cfg.DEFAULT_PLUGIN_COMMANDS),
            "actions": list(cfg.DEFAULT_SANDBOX_ACTIONS),
            "storage": True,
        },
        "plugin": {
            "pluginId": widget_id,
            "intervalMs": cfg.DEFAULT_PLUGIN_INTERVAL_MS,
            "topics": [plugin_topic],
            "permissions": {
                "readSystemMetrics": True,
                "readFilesystemPaths": [],
                "networkLocalhost": False,
                "spawnSubprocess": False,
            },
            "commands": list(cfg.DEFAULT_PLUGIN_COMMANDS),
        },
    }


# 构造符合 RustPluginManifest 契约的 manifest.json 对象。
def build_rust_plugin_manifest(widget_id: str, title: str, plugin_topic: str) -> dict[str, object]:
    return {
        "id": widget_id,
        "name": title,
        "description": f"{title} SmartDesktop Rust plugin",
        "version": cfg.DEFAULT_PLUGIN_VERSION,
        "buildKind": cfg.DEFAULT_PLUGIN_BUILD_KIND,
        "source": cfg.DEFAULT_PLUGIN_SOURCE,
        "topics": [plugin_topic],
        "permissions": {
            "readSystemMetrics": True,
            "readFilesystemPaths": [],
            "networkLocalhost": False,
            "spawnSubprocess": False,
        },
        "intervalMs": cfg.DEFAULT_PLUGIN_INTERVAL_MS,
        "commands": [
            {
                "name": cfg.RESERVED_REFRESH_COMMAND,
                "label": "Refresh",
                "description": "Trigger an immediate telemetry refresh",
                "mutating": False,
            }
        ],
        "configSchema": [
            {
                "key": "limit",
                "label": "Max Items",
                "type": "integer",
                "required": False,
                "defaultValue": 5,
                "min": 1,
                "max": 20,
            }
        ],
    }


# 渲染 Rust 插件的 Cargo.toml 清单文件。
def render_rust_cargo_toml(widget_id: str, sdk_path_str: str) -> str:
    return (
        f'[package]\nname = "{widget_id}"\nversion = "{cfg.DEFAULT_PLUGIN_VERSION}"\nedition = "2021"\n\n'
        f'[dependencies]\nsd_plugin_sdk = {{ path = {json.dumps(sdk_path_str)} }}\n'
    )


# 渲染遵循四段式结构与 TestContext 单元测试基线的 Rust 插件主源码。
def render_rust_main_rs(widget_id: str, title: str, plugin_topic: str) -> str:
    return cfg.RUST_MAIN_RS_TEMPLATE.format(
        title=title,
        widget_id=widget_id,
        struct_name=f"{to_pascal_case(widget_id)}Plugin",
        js_id=json.dumps(widget_id, ensure_ascii=False),
        js_title=json.dumps(title, ensure_ascii=False),
        js_topic=json.dumps(plugin_topic, ensure_ascii=False),
        ver=cfg.STORAGE_SCHEMA_VERSION,
        ts=cfg.SAMPLE_TIMESTAMP_MS,
    )


# 渲染遵循单层 BaseWidgetTemplate 继承与代码四铁律的 Schema 组件 TSX 骨架。
def render_schema_widget_tsx(widget_id: str, title: str, size_hint: str) -> str:
    return cfg.SCHEMA_WIDGET_TSX_TEMPLATE.format(
        title=title,
        class_name=f"{to_pascal_case(widget_id)}Widget",
        js_title=json.dumps(title, ensure_ascii=False),
        js_size=json.dumps(size_hint, ensure_ascii=False),
    )


# 渲染内置 Schema 小组件的基础 Vitest 单元测试骨架。
def render_schema_widget_test_tsx(widget_id: str, title: str, size_hint: str) -> str:
    class_name = f"{to_pascal_case(widget_id)}Widget"
    return cfg.SCHEMA_TEST_TSX_TEMPLATE.format(
        class_name=class_name,
        js_class=json.dumps(class_name),
        js_id=json.dumps(widget_id, ensure_ascii=False),
        js_title=json.dumps(title, ensure_ascii=False),
        js_size=json.dumps(size_hint, ensure_ascii=False),
    )


# 生成指定类型的全部脚手架文件相对路径与内容映射表。
def render_scaffold_files(
    cli_kind: str,
    widget_id: str,
    title: str,
    size_hint: str,
    resolved_topic: str,
    out_dir: Path,
    explicit_sdk_path: str | None,
) -> dict[str, str]:
    if cli_kind == cfg.CLI_KIND_SANDBOX:
        return {
            cfg.FILE_SCAFFOLD_JSON: format_json(build_basic_scaffold_spec(cfg.SCHEMA_KIND_SANDBOX, widget_id, title, size_hint, resolved_topic)),
            cfg.FILE_WIDGET_HTML: render_sandbox_html(widget_id, title, resolved_topic),
            f"{widget_id}{cfg.TEST_TS_SUFFIX}": render_sandbox_contract_test(widget_id, resolved_topic, False),
        }
    if cli_kind == cfg.CLI_KIND_RUST_PLUGIN:
        sdk_path_str = resolve_sdk_dependency_path(out_dir, explicit_sdk_path)
        return {
            cfg.FILE_SCAFFOLD_JSON: format_json(build_rust_plugin_scaffold_spec(widget_id, title, size_hint, resolved_topic)),
            cfg.FILE_MANIFEST_JSON: format_json(build_rust_plugin_manifest(widget_id, title, resolved_topic)),
            cfg.FILE_CARGO_TOML: render_rust_cargo_toml(widget_id, sdk_path_str),
            cfg.FILE_RUST_MAIN: render_rust_main_rs(widget_id, title, resolved_topic),
            cfg.FILE_WIDGET_HTML: render_rust_plugin_html(widget_id, title, resolved_topic),
            f"{widget_id}{cfg.TEST_TS_SUFFIX}": render_sandbox_contract_test(widget_id, resolved_topic, True),
        }
    pascal_name = to_pascal_case(widget_id)
    return {
        cfg.FILE_SCAFFOLD_JSON: format_json(build_basic_scaffold_spec(cfg.SCHEMA_KIND_SCHEMA, widget_id, title, size_hint, resolved_topic)),
        f"{pascal_name}{cfg.SCHEMA_WIDGET_SUFFIX}": render_schema_widget_tsx(widget_id, title, size_hint),
        f"{widget_id}{cfg.TEST_TSX_SUFFIX}": render_schema_widget_test_tsx(widget_id, title, size_hint),
    }
