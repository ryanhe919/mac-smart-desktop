# 定义 ADR-0013 桌面方案包与 preset.exportWidgets 跨端契约校验使用的统一常量。

from __future__ import annotations

DEF_PRESET_BUNDLE: str = "PresetBundle"  # 方案包根对象 Schema 定义名称
DEF_PRESET_EXPORT_PARAMS: str = "PresetExportWidgetsParams"  # preset.exportWidgets 请求参数定义名称
DEF_PRESET_EXPORT_RESULT: str = "PresetExportWidgetsResult"  # preset.exportWidgets 响应结果定义名称
DEF_PRESET_EXPORT_REQUEST: str = "PresetExportWidgetsRequest"  # preset.exportWidgets 请求封包定义名称

PRESET_EXPORT_METHOD: str = "preset.exportWidgets"  # 画布唤起原生方案导出弹窗的 RPC 方法名
PRESET_NEW_ERROR_CODES: tuple[str, ...] = (
    "PRESET_INVALID_ARCHIVE",
    "PRESET_AUDIT_FAILED",
)  # ADR-0013 增量引入的 2 个方案包归档与审计领域错误码

PRESET_MAX_WIDGET_IDS: int = 64  # preset.exportWidgets 允许单次指定的最大组件数量上限
PRESET_OVER_MAX_WIDGET_IDS: int = 65  # 超出 64 项上限的非法 widgetIds 负例长度
PRESET_WALLPAPER_MIN_BYTES: int = 1_024  # 方案包壁纸允许的最小字节下限（1 KB）
PRESET_WALLPAPER_MAX_BYTES: int = 8_388_608  # 方案包壁纸允许的最大字节上限（8 MB）
NEGATIVE_WALLPAPER_TOO_SMALL_BYTES: int = 1_023  # 低于 1 KB 下限的非法壁纸体积负例
NEGATIVE_WALLPAPER_TOO_LARGE_BYTES: int = 8_388_609  # 超过 8 MB 上限的非法壁纸体积负例
NEGATIVE_SCRIM_FLOOR_BELOW_MIN: float = 0.19  # 低于 0.20 硬下限的非法护盾不透明度负例

PRESET_SAMPLE_WIDGET_ID_A: str = "w-project-pods"  # 方案导出 RPC 正例使用的首个组件标识
PRESET_SAMPLE_WIDGET_ID_B: str = "w-dev-ports"  # 方案导出 RPC 正例使用的次个组件标识
PRESET_SAMPLE_FAKE_AUDIT_TS_MS: int = 1_798_516_900_000  # 沙箱组件伪造 auditedAt 负例使用的毫秒时间戳
PRESET_SAMPLE_FAKE_HASH: str = "f" * 64  # 沙箱组件伪造 contentHash 负例使用的 64 位十六进制哈希
NEGATIVE_PLUGIN_TRAVERSAL_SOURCE: str = "../secret.rs"  # 插件源码列表包含父目录穿越的非法路径负例
NEGATIVE_PLUGIN_BINARY_BIN_PATH: str = "bin/gpu-thermal"  # 插件源码列表包含编译产物 bin/ 的非法路径负例
NEGATIVE_PLUGIN_BINARY_WASM_PATH: str = "src/plugin.wasm"  # 插件源码列表包含 WASM 二进制后缀的非法路径负例
NEGATIVE_PLUGIN_KV_PATH: str = "data/kv.json"  # 插件源码列表包含运行态持久化数据的非法路径负例
NEGATIVE_RAW_ASSET_TRAVERSAL_PATH: str = "assets/../.raw-a1b2c3d4e5f60708.png"  # 资产低清原图路径包含父目录穿越的非法负例
NEGATIVE_RAW_ASSET_ESCAPE_PATH: str = "assets/.raw-../../etc/passwd.png"  # 资产低清原图文件名包含穿越段的非法负例

SWIFT_SMART_DESKTOP_ERROR_PATH: str = "macos/Sources/SmartDesktopCore/Domain/SmartDesktopError.swift"  # Swift BridgeErrorCode 枚举定义文件路径
SWIFT_PRESET_METHOD_PATTERN: str = r'case\s+presetExportWidgets\s*=\s*"preset\.exportWidgets"'  # 校验 Swift BridgeMethod 声明 preset.exportWidgets 的正则
SWIFT_PRESET_ARCHIVE_ERR_PATTERN: str = r'case\s+presetInvalidArchive\s*=\s*"PRESET_INVALID_ARCHIVE"'  # 校验 Swift BridgeErrorCode 声明 PRESET_INVALID_ARCHIVE 的正则
SWIFT_PRESET_AUDIT_ERR_PATTERN: str = r'case\s+presetAuditFailed\s*=\s*"PRESET_AUDIT_FAILED"'  # 校验 Swift BridgeErrorCode 声明 PRESET_AUDIT_FAILED 的正则
TS_PRESET_METHOD_PATTERN: str = r'PRESET_EXPORT_WIDGETS\s*:\s*"preset\.exportWidgets"'  # 校验 Canvas BRIDGE_METHODS 声明 preset.exportWidgets 的正则
TS_BRIDGE_ERROR_CODES_BLOCK_PATTERN: str = r"export\s+const\s+BRIDGE_ERROR_CODES\s*=\s*\[([^\]]*)\]"  # 提取 Canvas BRIDGE_ERROR_CODES 数组定义体的正则
TS_QUOTED_STRING_PATTERN: str = r'"([A-Z0-9_]+)"'  # 提取 Canvas 错误码常量数组中的字符串枚举值正则
