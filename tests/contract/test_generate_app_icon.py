# 验证 Nano Banana 3 应用图标生成工具链的模型解析、请求体构造、响应提取、图像校验与干跑入口。

from __future__ import annotations

import base64
import contextlib
import io
import json
import os
import sys
import unittest
from unittest import mock

import constants

if str(constants.SCRIPTS_LIB_DIR) not in sys.path:
    sys.path.insert(0, str(constants.SCRIPTS_LIB_DIR))

import generate_app_icon
import icon_constants


# 覆盖 generate_app_icon 核心纯逻辑与零网络干跑模式的确定性单元测试套件。
class GenerateAppIconTests(unittest.TestCase):
    # 验证模型解析遵循命令行参数优先于环境变量、环境变量优先于默认模型的三级规则。
    def test_resolve_model_precedence(self) -> None:
        with mock.patch.dict(os.environ, {icon_constants.ENV_MODEL: constants.ICON_ENV_MODEL_VALUE}, clear=False):
            self.assertEqual(
                generate_app_icon.resolve_model(constants.ICON_CLI_MODEL_VALUE),
                constants.ICON_CLI_MODEL_VALUE,
            )
            self.assertEqual(
                generate_app_icon.resolve_model(""),
                constants.ICON_ENV_MODEL_VALUE,
            )
            self.assertEqual(
                generate_app_icon.resolve_model("   "),
                constants.ICON_ENV_MODEL_VALUE,
            )
        with mock.patch.dict(os.environ, {}, clear=False):
            os.environ.pop(icon_constants.ENV_MODEL, None)
            self.assertEqual(
                generate_app_icon.resolve_model(""),
                constants.ICON_DEFAULT_MODEL,
            )

    # 验证请求载荷包含预期提示词、图像与文本双模态声明以及严格正方形宽高比。
    def test_build_request_payload_schema(self) -> None:
        raw_bytes = generate_app_icon.build_request_payload(constants.ICON_SAMPLE_PROMPT)
        payload = json.loads(raw_bytes.decode("utf-8"))
        self.assertEqual(payload["contents"][0]["parts"][0]["text"], constants.ICON_SAMPLE_PROMPT)
        generation_config = payload["generationConfig"]
        self.assertEqual(generation_config["responseModalities"], constants.ICON_EXPECTED_MODALITIES)
        self.assertEqual(generation_config["imageConfig"]["aspectRatio"], constants.ICON_EXPECTED_ASPECT_RATIO)

    # 验证响应图像提取同时兼容 inlineData 与 inline_data 并在缺失有效内容时抛出 ValueError。
    def test_extract_image_bytes_handles_camel_snake_and_missing_data(self) -> None:
        encoded = base64.b64encode(constants.ICON_SAMPLE_RAW_BYTES).decode("ascii")
        camel_response = {"candidates": [{"content": {"parts": [{"inlineData": {"data": encoded}}]}}]}
        snake_response = {"candidates": [{"content": {"parts": [{"inline_data": {"data": encoded}}]}}]}
        self.assertEqual(generate_app_icon.extract_image_bytes(camel_response), constants.ICON_SAMPLE_RAW_BYTES)
        self.assertEqual(generate_app_icon.extract_image_bytes(snake_response), constants.ICON_SAMPLE_RAW_BYTES)

        for malformed in ({}, {"candidates": []}, {"candidates": [{"content": {"parts": [{"text": "only text"}]}}]}):
            with self.assertRaises(ValueError):
                generate_app_icon.extract_image_bytes(malformed)

    # 验证图像魔数与体积边界校验通过合法 PNG/JPEG/WebP 并拦截过小与非法魔数样本。
    def test_detect_and_validate_image_magic_and_size_bounds(self) -> None:
        padding = b"\x00" * constants.ICON_VALID_PADDING_SIZE
        self.assertEqual(
            generate_app_icon.detect_and_validate_image(constants.ICON_PNG_HEADER + padding),
            icon_constants.FORMAT_PNG,
        )
        self.assertEqual(
            generate_app_icon.detect_and_validate_image(constants.ICON_JPEG_HEADER + padding),
            icon_constants.FORMAT_JPEG,
        )
        self.assertEqual(
            generate_app_icon.detect_and_validate_image(constants.ICON_WEBP_HEADER + padding),
            icon_constants.FORMAT_WEBP,
        )

        too_small = constants.ICON_PNG_HEADER + (b"\x00" * constants.ICON_TOO_SMALL_PADDING_SIZE)
        with self.assertRaises(ValueError):
            generate_app_icon.detect_and_validate_image(too_small)

        invalid_magic = constants.ICON_INVALID_MAGIC_HEADER + padding
        with self.assertRaises(ValueError):
            generate_app_icon.detect_and_validate_image(invalid_magic)

    # 验证命令行干跑模式不发起外部网络请求且稳定返回成功退出码零。
    def test_main_dry_run_returns_zero_exit_code(self) -> None:
        captured = io.StringIO()
        with contextlib.redirect_stdout(captured):
            exit_code = generate_app_icon.main([constants.ICON_DRY_RUN_FLAG])
        self.assertEqual(exit_code, constants.EXIT_OK)
        self.assertIn("[DRY-RUN]", captured.getvalue())


if __name__ == "__main__":
    unittest.main()
