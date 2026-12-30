# 验证规范巡检脚本对注释红线、跨层依赖、生产日志与压测隔离不存在假阴性与假阳性。

from __future__ import annotations

from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

import constants


# 在临时仓库目录中写入测试文件并执行规范巡检子进程。
def run_checker_on_files(files: dict[str, str]) -> subprocess.CompletedProcess[str]:
    base_files = {
        constants.SAMPLE_TEST_FAST_SH: "#!/usr/bin/env bash\necho fast\n",
        constants.SAMPLE_TEST_E2E_SH: "#!/usr/bin/env bash\necho e2e\n",
        constants.SAMPLE_CI_YML: "name: CI\non: [push]\njobs:\n  verify:\n    steps:\n      - run: ./scripts/test-fast.sh\n",
    }
    base_files.update(files)
    with tempfile.TemporaryDirectory() as tmp_dir:
        root = Path(tmp_dir)
        for rel_path, content in base_files.items():
            target = root / rel_path
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text(content, encoding="utf-8")
        return subprocess.run(
            [sys.executable, str(constants.CHECK_STANDARDS_PY), str(root)],
            capture_output=True,
            text=True,
            timeout=constants.SUBPROCESS_TIMEOUT_SECONDS,
            check=False,
        )


# 验证规范巡检脚本核心检查能力与边界场景准确性的测试套件。
class StandardsCheckerTests(unittest.TestCase):
    # 验证合规的 Swift、TypeScript、Python 与流程文件零违规通过。
    def test_compliant_repository_passes(self) -> None:
        result = run_checker_on_files({
            constants.SAMPLE_SWIFT_CORE: "// 提供核心网格模型。\npublic struct Grid {\n    /// 返回格子总数。\n    public func total() -> Int {\n        return 96\n    }\n}\n",
            constants.SAMPLE_TS_BRIDGE: "// 封装原生桥接发送能力。\nexport function post(msg: string): void {\n  window.webkit.messageHandlers.smartDesktop.postMessage(msg);\n}\n",
            constants.SAMPLE_PY_TEST: "# 提供合规示例模块。\n\n# 返回常量值。\ndef sample() -> int:\n    return 1\n",
        })
        self.assertEqual(result.returncode, constants.EXIT_OK, result.stdout)

    # 验证缺少文件头注释或仅以指令注释开头的源码会被检出。
    def test_missing_or_directive_header_comment_detected(self) -> None:
        result = run_checker_on_files({
            constants.SAMPLE_SWIFT_CORE: "import Foundation\nstruct Empty {}\n",
            constants.SAMPLE_TS_LAYOUT: "// @ts-nocheck\nexport const x = 1;\n",
        })
        self.assertEqual(result.returncode, constants.EXIT_FAILURE)
        self.assertIn(f"[{constants.RULE_HEADER_COMMENT}] {constants.SAMPLE_SWIFT_CORE}", result.stdout)
        self.assertIn(f"[{constants.RULE_HEADER_COMMENT}] {constants.SAMPLE_TS_LAYOUT}", result.stdout)

    # 验证超过单文件硬上限行数的源码会被检出。
    def test_file_length_limit_detected(self) -> None:
        body = "# 超长示例文件。\n" + ("VALUE = 1\n" * constants.STANDARDS_OVERFLOW_LINES)
        result = run_checker_on_files({constants.SAMPLE_PY_TEST: body})
        self.assertEqual(result.returncode, constants.EXIT_FAILURE)
        self.assertIn(f"[{constants.RULE_FILE_LENGTH}] {constants.SAMPLE_PY_TEST}", result.stdout)

    # 验证 Swift、TypeScript 与 Python 常规函数体内注释均被检出。
    def test_standard_function_body_comments_detected(self) -> None:
        result = run_checker_on_files({
            constants.SAMPLE_SWIFT_CORE: "// 示例。\nfunc solve() -> Int {\n    // 违规注释\n    return 1\n}\n",
            constants.SAMPLE_TS_LAYOUT: "// 示例。\nexport const run = () => {\n  // 违规注释\n  return 1;\n};\n",
            constants.SAMPLE_PY_TEST: "# 示例。\n\n# 返回值。\ndef run() -> int:\n    # 违规注释\n    return 1\n",
        })
        self.assertEqual(result.returncode, constants.EXIT_FAILURE)
        self.assertIn(f"[{constants.RULE_BODY_COMMENT}] {constants.SAMPLE_SWIFT_CORE}", result.stdout)
        self.assertIn(f"[{constants.RULE_BODY_COMMENT}] {constants.SAMPLE_TS_LAYOUT}", result.stdout)
        self.assertIn(f"[{constants.RULE_BODY_COMMENT}] {constants.SAMPLE_PY_TEST}", result.stdout)

    # 验证 SmartDesktopCore 导入 UI 框架与画布非桥接层访问 window.webkit 被检出。
    def test_cross_layer_dependency_violations_detected(self) -> None:
        result = run_checker_on_files({
            constants.SAMPLE_SWIFT_CORE: "// 违规核心模块。\nimport AppKit\nstruct Bad {}\n",
            constants.SAMPLE_SWIFT_APP: "// 允许原生壳导入界面框架。\nimport AppKit\nstruct Ok {}\n",
            constants.SAMPLE_TS_LAYOUT: "// 违规访问桥接对象。\nexport function leak(): unknown {\n  return window.webkit;\n}\n",
        })
        self.assertEqual(result.returncode, constants.EXIT_FAILURE)
        self.assertIn(f"[{constants.RULE_LAYER_DEPENDENCY}] {constants.SAMPLE_SWIFT_CORE}", result.stdout)
        self.assertNotIn(constants.SAMPLE_SWIFT_APP, result.stdout)
        self.assertIn(f"[{constants.RULE_LAYER_DEPENDENCY}] {constants.SAMPLE_TS_LAYOUT}", result.stdout)

    # 验证生产目录使用 print 与 console.log 被检出且测试目录允许。
    def test_forbidden_production_logs_detected(self) -> None:
        result = run_checker_on_files({
            constants.SAMPLE_SWIFT_APP: "// 违规打印。\nfunc debug() {\n    print(\"leak\")\n}\n",
            constants.SAMPLE_SWIFT_TEST: "// 测试允许输出。\nfunc testDebug() {\n    print(\"ok\")\n}\n",
            constants.SAMPLE_TS_LAYOUT: "// 违规日志。\nexport function debug(): void {\n  console.log(\"leak\");\n}\n",
        })
        self.assertEqual(result.returncode, constants.EXIT_FAILURE)
        self.assertIn(f"[{constants.RULE_FORBIDDEN_LOG}] {constants.SAMPLE_SWIFT_APP}", result.stdout)
        self.assertNotIn(constants.SAMPLE_SWIFT_TEST, result.stdout)
        self.assertIn(f"[{constants.RULE_FORBIDDEN_LOG}] {constants.SAMPLE_TS_LAYOUT}", result.stdout)

    # 验证 test-fast.sh 与默认 ci.yml 接入压测命令会被检出。
    def test_stress_isolation_violations_detected(self) -> None:
        result = run_checker_on_files({
            constants.SAMPLE_TEST_FAST_SH: "#!/usr/bin/env bash\n./scripts/test-stress-manual.sh --yes\n",
            constants.SAMPLE_CI_YML: "name: CI\non: [push]\njobs:\n  verify:\n    steps:\n      - run: pytest tests/stress\n",
        })
        self.assertEqual(result.returncode, constants.EXIT_FAILURE)
        self.assertIn(f"[{constants.RULE_STRESS_ISOLATION}] {constants.SAMPLE_TEST_FAST_SH}", result.stdout)
        self.assertIn(f"[{constants.RULE_STRESS_ISOLATION}] {constants.SAMPLE_CI_YML}", result.stdout)

    # 验证 TSX 闭合标签后的同行函数体注释不会被误当正则吞噬导致漏检。
    def test_tsx_closing_tag_inline_comment_not_missed(self) -> None:
        tsx = "// 渲染卡片。\nexport function BadCard() {\n  return (\n    <div>hello</div> // 违规行尾注释\n  );\n}\n"
        result = run_checker_on_files({constants.SAMPLE_TSX_WIDGET: tsx})
        self.assertEqual(result.returncode, constants.EXIT_FAILURE, result.stdout)
        self.assertIn(f"[{constants.RULE_BODY_COMMENT}] {constants.SAMPLE_TSX_WIDGET}", result.stdout)

    # 验证 TSX 闭合标签后同行 console.log 不会被假正则掩码导致漏检。
    def test_tsx_closing_tag_console_log_not_missed(self) -> None:
        tsx = "// 渲染卡片。\nexport function LeakCard() {\n  return <div>hi</div>; console.log(\"leak\");\n}\n"
        result = run_checker_on_files({constants.SAMPLE_TSX_WIDGET: tsx})
        self.assertEqual(result.returncode, constants.EXIT_FAILURE, result.stdout)
        self.assertIn(f"[{constants.RULE_FORBIDDEN_LOG}] {constants.SAMPLE_TSX_WIDGET}", result.stdout)

    # 验证合规单行 JSX 映射组件不会破坏后续合法函数注释的括号栈状态。
    def test_tsx_inline_map_does_not_cause_false_positive(self) -> None:
        tsx = (
            "// 渲染列表卡片。\n"
            "export function ListCard() {\n"
            "  const items = [1];\n"
            "  return <div>{items.map((x) => { return <span>{x}</span>; })}</div>;\n"
            "}\n\n"
            "// 返回静态计数。\n"
            "export function cleanNext(): number {\n"
            "  return 1;\n"
            "}\n"
        )
        result = run_checker_on_files({constants.SAMPLE_TSX_WIDGET: tsx})
        self.assertEqual(result.returncode, constants.EXIT_OK, result.stdout)

    # 验证 Swift 只读计算属性隐式 getter 体内的违规注释会被检出。
    def test_swift_computed_property_body_comment_detected(self) -> None:
        swift = "// 网格结构体。\nstruct Grid {\n    var total: Int {\n        // 计算属性内违规注释\n        return 96\n    }\n}\n"
        result = run_checker_on_files({constants.SAMPLE_SWIFT_CORE: swift})
        self.assertEqual(result.returncode, constants.EXIT_FAILURE, result.stdout)
        self.assertIn(f"[{constants.RULE_BODY_COMMENT}] {constants.SAMPLE_SWIFT_CORE}", result.stdout)

    # 验证 Python 函数体末尾注释不会被 AST 行号截断导致漏检。
    def test_python_trailing_function_body_comment_detected(self) -> None:
        py_src = "# 示例模块。\n\n# 示例函数。\ndef trailing() -> int:\n    x = 1\n    return x\n    # 末尾违规注释\n"
        result = run_checker_on_files({constants.SAMPLE_PY_TEST: py_src})
        self.assertEqual(result.returncode, constants.EXIT_FAILURE, result.stdout)
        self.assertIn(f"[{constants.RULE_BODY_COMMENT}] {constants.SAMPLE_PY_TEST}", result.stdout)

    # 验证默认 CI 调用的 test-e2e-visual.sh 同样受压测隔离门禁保护。
    def test_e2e_script_stress_isolation_detected(self) -> None:
        result = run_checker_on_files({
            constants.SAMPLE_TEST_E2E_SH: "#!/usr/bin/env bash\n./scripts/test-stress-manual.sh --yes\n",
        })
        self.assertEqual(result.returncode, constants.EXIT_FAILURE, result.stdout)
        self.assertIn(f"[{constants.RULE_STRESS_ISOLATION}] {constants.SAMPLE_TEST_E2E_SH}", result.stdout)

    # 验证 stress-manual.yml 配置非 workflow_dispatch 触发器被拦且合规配置放行。
    def test_stress_workflow_illegal_triggers_detected(self) -> None:
        valid_yml = "name: Stress\non:\n  workflow_dispatch:\njobs:\n  stress:\n    runs-on: macos-15\n"
        valid_result = run_checker_on_files({constants.SAMPLE_STRESS_YML: valid_yml})
        self.assertEqual(valid_result.returncode, constants.EXIT_OK, valid_result.stdout)
        illegal_samples = (
            "name: Stress\non:\n  push:\n  workflow_dispatch:\n",
            "name: Stress\non: [push, workflow_dispatch]\n",
            "name: Stress\non: schedule\n",
        )
        for sample in illegal_samples:
            result = run_checker_on_files({constants.SAMPLE_STRESS_YML: sample})
            self.assertEqual(result.returncode, constants.EXIT_FAILURE, result.stdout)
            self.assertIn(f"[{constants.RULE_STRESS_ISOLATION}] {constants.SAMPLE_STRESS_YML}", result.stdout)

    # 验证 Swift 显式 get 与 didSet 上方注释不误报且内部注释可检出。
    def test_swift_explicit_get_and_didset_regression(self) -> None:
        clean_swift = (
            "// 网格配置。\nstruct Store {\n"
            "    /// 缓存计数。\n    var count: Int = 0 {\n"
            "        /// 观察计数变化。\n        didSet(oldValue) {\n            _ = oldValue\n        }\n    }\n"
            "    /// 返回面积。\n    var area: Int {\n"
            "        /// 获取面积值。\n        get {\n            return count\n        }\n    }\n}\n"
        )
        clean_result = run_checker_on_files({constants.SAMPLE_SWIFT_CORE: clean_swift})
        self.assertEqual(clean_result.returncode, constants.EXIT_OK, clean_result.stdout)
        dirty_swift = (
            "// 网格配置。\nstruct Store {\n"
            "    var count: Int = 0 {\n        didSet {\n            // 违规观察器注释\n            _ = oldValue\n        }\n    }\n"
            "    var area: Int {\n        get {\n            // 违规获取器注释\n            return count\n        }\n    }\n}\n"
        )
        dirty_result = run_checker_on_files({constants.SAMPLE_SWIFT_CORE: dirty_swift})
        self.assertEqual(dirty_result.returncode, constants.EXIT_FAILURE, dirty_result.stdout)
        self.assertEqual(dirty_result.stdout.count(f"[{constants.RULE_BODY_COMMENT}]"), 2, dirty_result.stdout)


if __name__ == "__main__":
    unittest.main()
