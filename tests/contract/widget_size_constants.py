# 定义小组件四档尺寸语义枚举与满画布大尺寸契约校验使用的统一常量。

from __future__ import annotations

DEF_SIZE_HINT: str = "SizeHint"  # 小组件语义尺寸档位枚举定义名称
DEF_GRID_RECT: str = "GridRect"  # 小组件网格矩形定义名称

EXPECTED_SIZE_HINTS: tuple[str, ...] = ("S", "M", "L", "XL")  # 契约允许的全部四档小组件语义尺寸枚举值
XL_SIZE_HINT: str = "XL"  # 超大档位语义尺寸枚举标识
NEGATIVE_INVALID_SIZE_HINTS: tuple[str, ...] = ("XS", "XXL", "xl", "")  # 应被 SizeHint 枚举拒绝的非法尺寸档位负例

FULL_CANVAS_GRID_RECT: dict[str, int] = {
    "x": 0,
    "y": 0,
    "w": 12,
    "h": 8,
}  # 满画布 12x8 大型小组件合法网格矩形正例
CUSTOM_LARGE_GRID_RECT: dict[str, int] = {
    "x": 2,
    "y": 1,
    "w": 8,
    "h": 6,
}  # 跨轨 8x6 自定义大型小组件合法网格矩形正例
XL_PRESET_GRID_RECT: dict[str, int] = {
    "x": 0,
    "y": 0,
    "w": 6,
    "h": 4,
}  # XL 标准 6x4 预设小组件合法网格矩形正例

NEGATIVE_ZERO_WIDTH_RECT: dict[str, int] = {
    "x": 0,
    "y": 0,
    "w": 0,
    "h": 4,
}  # 宽度为零的非法网格矩形负例
NEGATIVE_ZERO_HEIGHT_RECT: dict[str, int] = {
    "x": 0,
    "y": 0,
    "w": 6,
    "h": 0,
}  # 高度为零的非法网格矩形负例
NEGATIVE_NEGATIVE_X_RECT: dict[str, int] = {
    "x": -1,
    "y": 0,
    "w": 6,
    "h": 4,
}  # 横坐标为负数的非法网格矩形负例
