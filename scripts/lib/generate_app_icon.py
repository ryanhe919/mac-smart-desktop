# 调用 Nano Banana 3 接口或本地源图生成 SmartDesktop 高清应用图标与 macOS .icns 图标包。

from __future__ import annotations

import argparse
import base64
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.error
import urllib.request

import icon_constants as const


# 解析应用图标生成与打包命令行参数。
def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        prog="generate-app-icon.sh",
        description="使用 Nano Banana 3 或本地高清源图生成 SmartDesktop 应用图标与 .icns 图标包。",
    )
    parser.add_argument("--model", default="", help="指定 Google AI Studio 图像模型（默认读取 NANO_BANANA_MODEL 或 gemini-nano-banana-3）")
    parser.add_argument("--prompt", default="", help="覆写默认 Apple Liquid Glass 应用图标提示词")
    parser.add_argument("--from-image", default="", help="直接使用本地已有高清源图编译 .icns（无需 API Key）")
    parser.add_argument("--png-output", default=str(const.DEFAULT_PNG_OUTPUT), help="指定生成 PNG 图标输出路径")
    parser.add_argument("--icns-output", default=str(const.DEFAULT_ICNS_OUTPUT), help="指定编译 .icns 图标输出路径")
    parser.add_argument("--skip-icns", action="store_true", help="仅生成 PNG 图标，跳过 .icns 编译")
    parser.add_argument("--dry-run", action="store_true", help="仅打印生效配置与端点路径，不发起请求且不写盘")
    return parser.parse_args(argv)


# 按命令行参数、环境变量与默认值的优先级解析并校验目标模型名。
def resolve_model(cli_model: str) -> str:
    candidate = cli_model.strip() or os.environ.get(const.ENV_MODEL, "").strip()
    model = candidate or const.DEFAULT_MODEL
    if not re.fullmatch(const.MODEL_NAME_PATTERN, model):
        raise ValueError(f"模型名包含非法字符（仅允许匹配 {const.MODEL_NAME_PATTERN}）：{model!r}")
    return model


# 按环境变量优先、macOS 钥匙串兜底的顺序解析 Gemini API 密钥。
def resolve_api_key() -> tuple[str, str]:
    env_key = os.environ.get(const.ENV_API_KEY, "").strip()
    if env_key:
        return env_key, const.KEY_SOURCE_ENV
    if sys.platform != const.DARWIN_PLATFORM or not shutil.which("security"):
        return "", const.KEY_SOURCE_MISSING
    try:
        result = subprocess.run(
            ["security", "find-generic-password", "-s", const.KEYCHAIN_SERVICE, "-a", const.KEYCHAIN_ACCOUNT, "-w"],
            capture_output=True,
            text=True,
            timeout=const.KEYCHAIN_TIMEOUT_SECONDS,
            check=False,
        )
    except (OSError, subprocess.SubprocessError):
        return "", const.KEY_SOURCE_MISSING
    keychain_key = result.stdout.strip() if result.returncode == 0 else ""
    return (keychain_key, const.KEY_SOURCE_KEYCHAIN) if keychain_key else ("", const.KEY_SOURCE_MISSING)


# 校验图像字节流的格式魔数与合法体积范围并返回格式名。
def detect_and_validate_image(data: bytes) -> str:
    size = len(data)
    if size < const.MIN_IMAGE_BYTES or size > const.MAX_IMAGE_BYTES:
        raise ValueError(f"图像体积 {size} 字节超出允许范围 [{const.MIN_IMAGE_BYTES}, {const.MAX_IMAGE_BYTES}]")
    if data.startswith(const.PNG_MAGIC):
        return const.FORMAT_PNG
    if data.startswith(const.JPEG_MAGIC):
        return const.FORMAT_JPEG
    if (
        size >= const.WEBP_MIN_HEADER_LEN
        and data.startswith(const.WEBP_RIFF_MAGIC)
        and data[const.WEBP_FORMAT_OFFSET : const.WEBP_MIN_HEADER_LEN] == const.WEBP_FORMAT_MAGIC
    ):
        return const.FORMAT_WEBP
    raise ValueError("图像文件头校验失败：仅支持 PNG、JPEG 或 WebP 格式")


# 构造发送至 Google AI Studio 图像生成接口的 JSON 请求体。
def build_request_payload(prompt: str) -> bytes:
    payload = {
        "contents": [{"parts": [{"text": prompt}]}],
        "generationConfig": {
            "responseModalities": list(const.API_RESPONSE_MODALITIES),
            "imageConfig": {"aspectRatio": const.API_ASPECT_RATIO},
        },
    }
    return json.dumps(payload, ensure_ascii=False).encode("utf-8")


# 从 Google AI Studio 响应 JSON 中提取首张内联 Base64 图像字节流。
def extract_image_bytes(response_data: dict) -> bytes:
    candidates = response_data.get("candidates")
    if not isinstance(candidates, list):
        raise ValueError("接口响应缺少 candidates 字段")
    for candidate in candidates:
        content = candidate.get("content") if isinstance(candidate, dict) else None
        parts = content.get("parts") if isinstance(content, dict) else None
        if not isinstance(parts, list):
            continue
        for part in parts:
            if not isinstance(part, dict):
                continue
            inline = part.get("inlineData") or part.get("inline_data")
            encoded = inline.get("data") if isinstance(inline, dict) else None
            if isinstance(encoded, str) and encoded.strip():
                return base64.b64decode(encoded)
    raise ValueError("接口响应未包含有效图像 inlineData 内容")


# 调用 Google AI Studio REST 接口生成应用图标图像字节流。
def fetch_generated_icon(model: str, api_key: str, prompt: str) -> bytes:
    endpoint = const.API_ENDPOINT_TEMPLATE.format(model=model)
    request = urllib.request.Request(
        endpoint,
        data=build_request_payload(prompt),
        headers={
            "Content-Type": const.API_CONTENT_TYPE,
            const.API_KEY_HEADER: api_key,
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(request, timeout=const.API_TIMEOUT_SECONDS) as response:
            body = response.read().decode("utf-8")
    except urllib.error.HTTPError as exc:
        detail = exc.read().decode("utf-8", errors="replace").strip()
        raise RuntimeError(f"Nano Banana 接口返回 HTTP {exc.code}：{detail}") from exc
    except urllib.error.URLError as exc:
        raise RuntimeError(f"无法连接 Google AI Studio 接口：{exc.reason}") from exc
    return extract_image_bytes(json.loads(body))


# 将校验通过的图像字节写入目标 PNG 路径并在必要时转为标准 PNG。
def write_png_output(image_bytes: bytes, image_format: str, png_output: Path) -> None:
    png_output.parent.mkdir(parents=True, exist_ok=True)
    if image_format == const.FORMAT_PNG:
        png_output.write_bytes(image_bytes)
        return
    if not shutil.which("sips"):
        png_output.write_bytes(image_bytes)
        return
    with tempfile.TemporaryDirectory() as tmp_dir:
        raw_path = Path(tmp_dir) / f"source.{image_format}"
        raw_path.write_bytes(image_bytes)
        run_tool(["sips", "-s", "format", "png", str(raw_path), "--out", str(png_output)])


# 执行外部命令行工具并在失败时抛出清晰诊断异常。
def run_tool(command: list[str]) -> None:
    result = subprocess.run(
        command,
        capture_output=True,
        text=True,
        timeout=const.TOOL_TIMEOUT_SECONDS,
        check=False,
    )
    if result.returncode != 0:
        detail = (result.stderr or result.stdout).strip()
        raise RuntimeError(f"命令执行失败（{' '.join(command)}）：{detail}")


# 使用 macOS sips 与 iconutil 将高清源图编译为标准 10 尺寸 .icns 图标包。
def compile_icns_from_image(source_image: Path, icns_output: Path) -> None:
    if not shutil.which("sips") or not shutil.which("iconutil"):
        raise RuntimeError("当前环境缺少 macOS sips 或 iconutil 工具，无法编译 .icns 图标包")
    icns_output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp_dir:
        iconset_dir = Path(tmp_dir) / const.ICONSET_DIR_NAME
        iconset_dir.mkdir(parents=True, exist_ok=True)
        for filename, size in const.ICONSET_SPECS:
            target = iconset_dir / filename
            run_tool(["sips", "-s", "format", "png", "-z", str(size), str(size), str(source_image), "--out", str(target)])
        run_tool(["iconutil", "-c", "icns", str(iconset_dir), "-o", str(icns_output)])


# 在 dry-run 模式下打印生效的模型、接口端点、鉴权来源与输出路径。
def print_dry_run_summary(args: argparse.Namespace, model: str, key_source: str) -> None:
    mode = "from-image" if args.from_image else "nano-banana-generate"
    endpoint = const.API_ENDPOINT_TEMPLATE.format(model=model)
    print(f"[DRY-RUN] 模式: {mode}")
    print(f"[DRY-RUN] 模型: {model}")
    print(f"[DRY-RUN] 端点: {endpoint}")
    print(f"[DRY-RUN] 鉴权来源: {'无需密钥（本地源图模式）' if args.from_image else key_source}")
    if args.from_image:
        print(f"[DRY-RUN] 源图路径: {Path(args.from_image).resolve()}")
    else:
        print(f"[DRY-RUN] PNG 输出: {Path(args.png_output).resolve()}")
    print(f"[DRY-RUN] ICNS 输出: {'已跳过（--skip-icns）' if args.skip_icns else Path(args.icns_output).resolve()}")


# 执行本地高清源图直接编译为 .icns 图标包的流程。
def execute_from_image_mode(source_path: Path, icns_output: Path) -> None:
    if not source_path.is_file():
        raise FileNotFoundError(f"指定的源图文件不存在：{source_path}")
    image_format = detect_and_validate_image(source_path.read_bytes())
    compile_icns_from_image(source_path, icns_output)
    print(f"[PASS] 已从源图（{image_format}）编译生成图标包：{icns_output}")


# 执行调用 Nano Banana 3 生成图标并编译 .icns 的完整流程。
def execute_generate_mode(args: argparse.Namespace, model: str, api_key: str) -> None:
    if not api_key:
        raise RuntimeError("未找到可用的 Gemini API Key，请设置 GEMINI_API_KEY 环境变量或在应用设置中保存钥匙串密钥")
    prompt = args.prompt.strip() or const.DEFAULT_ICON_PROMPT
    png_output = Path(args.png_output).resolve()
    icns_output = Path(args.icns_output).resolve()
    print(f"[INFO] 正在调用 {model} 生成 Apple Liquid Glass 应用图标...")
    image_bytes = fetch_generated_icon(model, api_key, prompt)
    image_format = detect_and_validate_image(image_bytes)
    write_png_output(image_bytes, image_format, png_output)
    print(f"[PASS] 已生成应用图标源图（{image_format}, {len(image_bytes)} bytes）：{png_output}")
    if args.skip_icns:
        return
    compile_icns_from_image(png_output, icns_output)
    print(f"[PASS] 已编译 macOS 图标包：{icns_output}")


# 作为命令行主入口编排应用图标生成与打包任务。
def main(argv: list[str] | None = None) -> int:
    args = parse_args(sys.argv[1:] if argv is None else argv)
    try:
        model = resolve_model(args.model)
        api_key, key_source = ("", const.KEY_SOURCE_MISSING) if args.from_image else resolve_api_key()
        if args.dry_run:
            print_dry_run_summary(args, model, key_source)
            return const.EXIT_OK
        if args.from_image:
            execute_from_image_mode(Path(args.from_image).resolve(), Path(args.icns_output).resolve())
        else:
            execute_generate_mode(args, model, api_key)
    except Exception as exc:
        print(f"[ERROR] {exc}", file=sys.stderr)
        return const.EXIT_ERROR
    return const.EXIT_OK


if __name__ == "__main__":
    sys.exit(main())
