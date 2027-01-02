# 定义 SmartDesktop 应用图标生成与 macOS 图标集编译使用的统一常量。

from __future__ import annotations

from pathlib import Path

REPO_ROOT: Path = Path(__file__).resolve().parents[2]  # 仓库根目录绝对路径
DEFAULT_PNG_OUTPUT: Path = REPO_ROOT / "macos" / "Sources" / "SmartDesktopApp" / "Resources" / "AppIcon.png"  # 默认生成的高清 PNG 应用图标输出路径
DEFAULT_ICNS_OUTPUT: Path = REPO_ROOT / "macos" / "Sources" / "SmartDesktopApp" / "Resources" / "AppIcon.icns"  # 默认编译的 macOS ICNS 应用图标输出路径

DEFAULT_MODEL: str = "gemini-nano-banana-3"  # 默认使用的 Nano Banana 3 图像生成模型标识
MODEL_NAME_PATTERN: str = r"^[A-Za-z0-9._-]+$"  # 允许的图像模型名称字符集校验正则
ENV_MODEL: str = "NANO_BANANA_MODEL"  # 覆写图像生成模型的环境变量名称
ENV_API_KEY: str = "GEMINI_API_KEY"  # Google AI Studio 鉴权密钥环境变量名称

API_ENDPOINT_TEMPLATE: str = "https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"  # Google AI Studio 图像生成 REST 接口模板
API_KEY_HEADER: str = "x-goog-api-key"  # Google AI Studio 请求头鉴权字段名称
API_CONTENT_TYPE: str = "application/json"  # REST 接口请求体媒体类型
API_RESPONSE_MODALITIES: tuple[str, ...] = ("IMAGE", "TEXT")  # 图像生成接口声明的响应模态列表
API_ASPECT_RATIO: str = "1:1"  # 应用图标要求的严格正方形宽高比
API_TIMEOUT_SECONDS: int = 120  # 图像生成 HTTP 请求超时时长（秒）

KEYCHAIN_SERVICE: str = "com.smartdesktop.app.llm"  # macOS 钥匙串存储 Gemini 密钥的服务标识
KEYCHAIN_ACCOUNT: str = "google_ai_studio_api_key"  # macOS 钥匙串存储 Gemini 密钥的账户标识
DARWIN_PLATFORM: str = "darwin"  # macOS 运行平台标识字符串
KEYCHAIN_TIMEOUT_SECONDS: int = 10  # 读取 macOS 钥匙串子进程超时时长（秒）
TOOL_TIMEOUT_SECONDS: int = 60  # 调用 sips 与 iconutil 图像处理工具的超时时长（秒）

PNG_MAGIC: bytes = b"\x89PNG\r\n\x1a\n"  # PNG 图像文件头魔数序列
JPEG_MAGIC: bytes = b"\xff\xd8\xff"  # JPEG 图像文件头魔数序列
WEBP_RIFF_MAGIC: bytes = b"RIFF"  # WebP 容器前四字节 RIFF 魔数序列
WEBP_FORMAT_MAGIC: bytes = b"WEBP"  # WebP 格式标识字节序列
WEBP_FORMAT_OFFSET: int = 8  # WebP 字节流中格式标识起始偏移量
WEBP_MIN_HEADER_LEN: int = 12  # 校验 WebP 文件头所需的最小字节数
MIN_IMAGE_BYTES: int = 1024  # 有效应用图标图像允许的最小字节大小
MAX_IMAGE_BYTES: int = 20 * 1024 * 1024  # 有效应用图标图像允许的最大字节大小

FORMAT_PNG: str = "png"  # PNG 图像格式名称标识
FORMAT_JPEG: str = "jpeg"  # JPEG 图像格式名称标识
FORMAT_WEBP: str = "webp"  # WebP 图像格式名称标识

ICONSET_DIR_NAME: str = "AppIcon.iconset"  # iconutil 要求的标准图标集目录名称
ICONSET_SPECS: tuple[tuple[str, int], ...] = (
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
)  # macOS AppIcon.iconset 所需的 10 档标准分辨率尺寸清单

DEFAULT_ICON_PROMPT: str = (
    "Design an authentic Apple macOS application icon for SmartDesktop following Apple Liquid Glass "
    "visual design guidelines. Feature a clean rounded-square macOS icon composition with layered "
    "translucent frosted glass widget tiles floating inside a luminous deep sapphire and aurora cyan "
    "glass backdrop, crisp specular rim highlights, subtle refraction depth, concentric rounded corners, "
    "balanced minimalism, studio-grade clarity, centered icon geometry, no text, no letters, no watermark."
)  # 符合 Apple Liquid Glass 视觉规范的默认应用图标生成提示词

KEY_SOURCE_ENV: str = "env:GEMINI_API_KEY"  # 表示密钥来自环境变量的诊断标签
KEY_SOURCE_KEYCHAIN: str = "keychain:com.smartdesktop.app.llm"  # 表示密钥来自 macOS 钥匙串的诊断标签
KEY_SOURCE_MISSING: str = "未配置"  # 表示未检测到可用 API 密钥的诊断标签

EXIT_OK: int = 0  # 工具执行成功时的退出码
EXIT_ERROR: int = 1  # 工具执行失败时的退出码
