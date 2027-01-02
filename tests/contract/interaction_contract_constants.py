# 定义全站交互升级新增 RPC（canvas.enterHUD、canvas.clearPlannerStatus 与 inline_data 拖图）契约校验常量。

from __future__ import annotations

DEF_CANVAS_ENTER_HUD_REQUEST: str = "CanvasEnterHUDRequest"  # 请求原生进入 HUD 模式 RPC 请求定义名称
DEF_CANVAS_ENTER_HUD_RESULT: str = "CanvasEnterHUDResult"  # 请求原生进入 HUD 模式 RPC 响应定义名称
DEF_CANVAS_CLEAR_PLANNER_REQUEST: str = "CanvasClearPlannerStatusRequest"  # 清零原生规划器状态 RPC 请求定义名称
DEF_CANVAS_CLEAR_PLANNER_RESULT: str = "CanvasClearPlannerStatusResult"  # 清零原生规划器状态 RPC 响应定义名称
DEF_PICK_BACKDROP_REQUEST: str = "WidgetPickBackdropAssetRequest"  # 背景图资产采选 RPC 请求定义名称
DEF_PICK_BACKDROP_PARAMS: str = "WidgetPickBackdropAssetParams"  # 背景图资产采选 RPC 参数定义名称

METHOD_CANVAS_ENTER_HUD: str = "canvas.enterHUD"  # 桌面常态顶部状态胶囊唤起 HUD 的 RPC 方法名
METHOD_CANVAS_CLEAR_PLANNER_STATUS: str = "canvas.clearPlannerStatus"  # 关闭错误或评分横幅时归零原生规划状态的 RPC 方法名
METHOD_WIDGET_PICK_BACKDROP: str = "widget.pickBackdropAsset"  # 小组件背景图选图、生图与拖图直传 RPC 方法名

INLINE_DATA_MODE: str = "inline_data"  # Finder 拖图直传背景图的受控模式枚举值
SAMPLE_WIDGET_ID: str = "w-project-pods"  # 构造交互契约正负例使用的合法小组件标识
SAMPLE_INLINE_BASE64: str = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO7+8V8AAAAASUVORK5CYII="  # 拖图直传正例使用的合法 Base64 PNG 字符串
SAMPLE_INLINE_FILENAME: str = "ambient-forest.png"  # 拖图直传正例使用的原始图片文件名提示
SAMPLE_INLINE_BLUR_PX: float = 20.0  # 拖图直传正例使用的合法预烘焙模糊半径像素

NEGATIVE_INVALID_PICK_MODE: str = "remote_url"  # 未在白名单内的非法背景图摄取模式负例
NEGATIVE_OVERLONG_BASE64_LEN: int = 14_000_001  # 超过 14,000,000 字符上限的非法 Base64 字符串长度
NEGATIVE_OVERLONG_FILENAME: str = "f" * 257  # 超过 256 字符上限的非法拖图文件名负例
