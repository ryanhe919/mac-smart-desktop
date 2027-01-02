# 端到端验证 scaffold-widget.sh 生成三类脚手架、Schema 校验、篡改拦截与生成的 Rust 插件 cargo test 闭环。

from __future__ import annotations

import importlib.util
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
from types import ModuleType
import unittest

import constants
from schema_validator import SchemaRegistry, validate_instance


# 按绝对路径加载 tests/contract/widget_scaffold_constants.py 以避免与 scripts/lib 同名模块冲突。
def load_contract_scaffold_constants() -> ModuleType:
    module_path = constants.CONTRACT_DIR / "widget_scaffold_constants.py"
    spec = importlib.util.spec_from_file_location("contract_widget_scaffold_constants", module_path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"无法加载契约脚手架常量模块: {module_path}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


wc = load_contract_scaffold_constants()  # 本测试套件绑定的契约脚手架常量模块引用


# 覆盖 scaffold-widget.sh 三类脚手架生成、静态校验、安全篡改拦截与 Rust 编译测试的单元测试套件。
class WidgetScaffoldCLITests(unittest.TestCase):
    # 调用仓库内 scaffold-widget.sh 子进程并返回执行结果对象。
    def run_cli(self, *args: str) -> subprocess.CompletedProcess[str]:
        cli_path = constants.REPO_ROOT / wc.SCAFFOLD_CLI_SCRIPT_PATH
        return subprocess.run(
            [str(cli_path), *args],
            cwd=constants.REPO_ROOT,
            capture_output=True,
            text=True,
            timeout=constants.SUBPROCESS_TIMEOUT_SECONDS,
            check=False,
        )

    # 使用共享 schema_validator 校验目录内生成的 scaffold.json 完全符合 widget-scaffold.schema.json。
    def assert_valid_scaffold_schema(self, target_dir: Path) -> None:
        registry = SchemaRegistry()
        schema_path = constants.REPO_ROOT / constants.WIDGET_SCAFFOLD_SCHEMA
        schema_doc = registry.load(schema_path)
        payload = json.loads((target_dir / wc.CLI_SCAFFOLD_JSON).read_text(encoding="utf-8"))
        errors = validate_instance(registry, schema_doc, schema_path, payload, str(target_dir))
        self.assertEqual(errors, [], f"生成的 scaffold.json 未通过 Schema 校验: {errors}")

    # 验证生成 sandbox、rust-plugin、schema 三类脚手架均通过 Schema 校验与 --validate 复验。
    def test_generate_and_validate_all_three_scaffold_kinds(self) -> None:
        cases = (
            (wc.CLI_KIND_SANDBOX, wc.CLI_SANDBOX_ID, wc.CLI_SANDBOX_TITLE, wc.CLI_SANDBOX_SIZE),
            (wc.CLI_KIND_RUST_PLUGIN, wc.CLI_PLUGIN_ID, wc.CLI_PLUGIN_TITLE, wc.CLI_PLUGIN_SIZE),
            (wc.CLI_KIND_SCHEMA, wc.CLI_SCHEMA_ID, wc.CLI_SCHEMA_TITLE, wc.CLI_SCHEMA_SIZE),
        )
        with tempfile.TemporaryDirectory() as tmp_dir:
            root = Path(tmp_dir)
            for kind, widget_id, title, size in cases:
                out_dir = root / widget_id
                gen = self.run_cli(
                    "--kind",
                    kind,
                    "--id",
                    widget_id,
                    "--title",
                    title,
                    "--size",
                    size,
                    "--out",
                    str(out_dir),
                )
                self.assertEqual(gen.returncode, constants.EXIT_OK, f"生成 {kind} 失败: {gen.stderr}")
                self.assert_valid_scaffold_schema(out_dir)

                val = self.run_cli("--validate", str(out_dir))
                self.assertEqual(val.returncode, constants.EXIT_OK, f"校验 {kind} 失败: {val.stderr}")

    # 验证注入 fetch、非 none backdrop-filter 与 Rust unsafe 均被 --validate 拦截返回非零退出码。
    def test_validate_rejects_tampered_fetch_blur_and_unsafe(self) -> None:
        with tempfile.TemporaryDirectory() as tmp_dir:
            root = Path(tmp_dir)
            sandbox_fetch_dir = root / "tamper-fetch"
            self.assertEqual(
                self.run_cli(
                    "--kind",
                    wc.CLI_KIND_SANDBOX,
                    "--id",
                    wc.CLI_SANDBOX_ID,
                    "--title",
                    wc.CLI_SANDBOX_TITLE,
                    "--out",
                    str(sandbox_fetch_dir),
                ).returncode,
                constants.EXIT_OK,
            )
            html_fetch = sandbox_fetch_dir / wc.CLI_WIDGET_HTML
            html_fetch.write_text(
                html_fetch.read_text(encoding="utf-8") + wc.CLI_TAMPER_FETCH_SNIPPET,
                encoding="utf-8",
            )
            self.assertNotEqual(self.run_cli("--validate", str(sandbox_fetch_dir)).returncode, constants.EXIT_OK)

            sandbox_blur_dir = root / "tamper-blur"
            self.assertEqual(
                self.run_cli(
                    "--kind",
                    wc.CLI_KIND_SANDBOX,
                    "--id",
                    wc.CLI_SANDBOX_ID,
                    "--title",
                    wc.CLI_SANDBOX_TITLE,
                    "--out",
                    str(sandbox_blur_dir),
                ).returncode,
                constants.EXIT_OK,
            )
            html_blur = sandbox_blur_dir / wc.CLI_WIDGET_HTML
            html_blur.write_text(
                html_blur.read_text(encoding="utf-8") + wc.CLI_TAMPER_BLUR_SNIPPET,
                encoding="utf-8",
            )
            self.assertNotEqual(self.run_cli("--validate", str(sandbox_blur_dir)).returncode, constants.EXIT_OK)

            plugin_dir = root / "tamper-unsafe"
            self.assertEqual(
                self.run_cli(
                    "--kind",
                    wc.CLI_KIND_RUST_PLUGIN,
                    "--id",
                    wc.CLI_PLUGIN_ID,
                    "--title",
                    wc.CLI_PLUGIN_TITLE,
                    "--out",
                    str(plugin_dir),
                ).returncode,
                constants.EXIT_OK,
            )
            main_rs = plugin_dir / wc.CLI_RUST_MAIN_RS
            main_rs.write_text(
                main_rs.read_text(encoding="utf-8") + wc.CLI_TAMPER_UNSAFE_SNIPPET,
                encoding="utf-8",
            )
            self.assertNotEqual(self.run_cli("--validate", str(plugin_dir)).returncode, constants.EXIT_OK)

    # 验证本机存在 cargo 时生成的 rust-plugin 脚手架及内置 TestContext 单元测试可真实编译并全通。
    def test_generated_rust_plugin_passes_cargo_test_when_cargo_available(self) -> None:
        cargo_bin = shutil.which("cargo")
        if cargo_bin is None:
            self.skipTest("cargo not available on this host")
        with tempfile.TemporaryDirectory() as tmp_dir:
            plugin_dir = Path(tmp_dir) / wc.CLI_PLUGIN_ID
            gen = self.run_cli(
                "--kind",
                wc.CLI_KIND_RUST_PLUGIN,
                "--id",
                wc.CLI_PLUGIN_ID,
                "--title",
                wc.CLI_PLUGIN_TITLE,
                "--size",
                wc.CLI_PLUGIN_SIZE,
                "--out",
                str(plugin_dir),
            )
            self.assertEqual(gen.returncode, constants.EXIT_OK, f"生成 rust-plugin 失败: {gen.stderr}")
            proc = subprocess.run(
                [cargo_bin, "test"],
                cwd=plugin_dir,
                capture_output=True,
                text=True,
                timeout=wc.CLI_CARGO_TIMEOUT_SECONDS,
                check=False,
            )
            self.assertEqual(proc.returncode, constants.EXIT_OK, f"生成的 Rust 插件 cargo test 失败:\n{proc.stdout}\n{proc.stderr}")
            self.assertIn(wc.CLI_CARGO_TEST_NAME, proc.stdout)


if __name__ == "__main__":
    unittest.main()
