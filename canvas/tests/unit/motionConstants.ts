// 定义小组件 FLIP 流体弹簧动效、反缩放关键帧与浮层退场驻留单元测试使用的常量集合。

/** 贝塞尔曲线求值、矩形插值、FLIP 差量、反缩放关键帧与浮层驻留单元测试常量集合。 */
export const MOTION_UNIT_CONSTANTS = {
  BEZIER_TOLERANCE: 1e-5, // 三次贝塞尔曲线解析解比对允许误差
  COUNTER_SCALE_TOLERANCE: 2e-3, // 四位小数序列化后外壳缩放与内容反缩放乘积误差容差
  OVERSHOOT_SAMPLE_U: 0.9, // 过冲曲线 (0.22, 1.06, 0.36, 1) 峰值附近的贝塞尔参数 u
  SAMPLE_U_POINTS: [0.25, 0.5, 0.75, 0.9] as const, // 用于解析精度校验的四组均匀分布贝塞尔参数样本
  LINEAR_SAMPLE_T_POINTS: [0.25, 0.5, 0.75] as const, // 线性曲线等分时间采样点集合
  NEGATIVE_TIME: -0.25, // 越界负归一化时间输入样本
  OVER_ONE_TIME: 1.4, // 越界大于一归一化时间输入样本
  LERP_HALF_PROGRESS: 0.5, // 中点线性插值进度值
  LERP_QUARTER_PROGRESS: 0.25, // 四分之一线性插值进度值
  LERP_FROM_RECT: { left: 20, top: 40, width: 200, height: 120 }, // 矩形插值起始矩形样本
  LERP_TO_RECT: { left: 100, top: 160, width: 400, height: 240 }, // 矩形插值目标矩形样本
  LERP_HALF_EXPECTED: { left: 60, top: 100, width: 300, height: 180 }, // 矩形插值中点预期结果
  LERP_QUARTER_EXPECTED: { left: 40, top: 70, width: 250, height: 150 }, // 矩形插值四分之一预期结果
  COLLAPSED_TO_RECT: { left: 10, top: 20, width: 0, height: -5 }, // 触发最小尺寸下界钳制的坍塌目标矩形
  SUBPIXEL_FIRST_RECT: { left: 100, top: 200, width: 200, height: 150 }, // 亚像素与微缩放过滤测试起始矩形
  SUBPIXEL_LAST_RECT: { left: 100.8, top: 199.3, width: 202, height: 151 }, // 低于 1px 位移与 0.015 缩放阈值的目标矩形
  ZERO_DIM_RECT: { left: 50, top: 50, width: 0.5, height: 100 }, // 小于最小合法边长的退化矩形样本
  REFLOW_FIRST_RECT: { left: 24, top: 24, width: 300, height: 200 }, // 纯位移重排起始矩形样本
  REFLOW_LAST_RECT: { left: 424, top: 124, width: 300, height: 200 }, // 纯位移重排目标矩形样本
  RESIZE_FIRST_RECT: { left: 24, top: 24, width: 440, height: 280 }, // 尺寸形变起始矩形样本
  RESIZE_LAST_RECT: { left: 64, top: 84, width: 220, height: 140 }, // 尺寸形变目标矩形样本
  EXTREME_SHRINK_FIRST_RECT: { left: 0, top: 0, width: 20, height: 20 }, // 触发反缩放 0.2 下界钳制的极小起始矩形
  EXTREME_SHRINK_LAST_RECT: { left: 0, top: 0, width: 400, height: 400 }, // 触发反缩放 0.2 下界钳制的极大目标矩形
  DRAG_SETTLE_FIRST_RECT: { left: 120, top: 80, width: 306, height: 204 }, // 模拟拖拽外扩 1.02 倍后的松手起始矩形
  DRAG_SETTLE_LAST_RECT: { left: 420, top: 180, width: 300, height: 200 }, // 模拟纯位移拖拽落位目标基准矩形
  EXPECTED_DRAG_SETTLE_SCALE: 1.02, // 纯位移拖拽松手首帧外壳预期缩放系数
  EXPECTED_CLAMPED_SHELL_SCALE: 0.2, // 极小缩放差下外壳两帧关键帧预期下界钳制值
  EXPECTED_REFLOW_MS: 380, // 纯位移重排预期时长毫秒数
  EXPECTED_RESIZE_MS: 360, // 尺寸形变预期时长毫秒数
  EXPECTED_SETTLE_MS: 260, // 手势松手吸附落位预期时长毫秒数
  EXPECTED_REFLOW_EASING: "cubic-bezier(0.22, 1, 0.36, 1)", // 纯位移重排预期 CSS 缓动字符串
  EXPECTED_SETTLE_EASING: "cubic-bezier(0.22, 1.06, 0.36, 1)", // 手势纯位移落位预期 CSS 缓动字符串
  EXPECTED_SAMPLED_KEYFRAME_COUNT: 21, // 二十步采样包含起止端点的总关键帧帧数
  EXPECTED_TRANSLATE_KEYFRAME_COUNT: 2, // 纯位移场景生成的两帧关键帧数量
  EXPECTED_MAX_COUNTER_SCALE: 5, // 缩放下界 0.2 钳制对应的最大反缩放倍率
  SCALE_PAIR_REGEX: /scale\(([^,]+),\s*([^)]+)\)/, // 从关键帧 transform 字符串解析二维缩放倍率的正则
  PRESENCE_EXIT_MS: 140, // 浮层退场驻留单元测试使用的退场时长毫秒数
  PRESENCE_BEFORE_EXIT_MS: 139, // 退场定时器触发前 1 毫秒检查点
  PRESENCE_REOPEN_MID_MS: 70, // 退场中途重新打开取消定时器的中间时间点
  PRESENCE_STEP_MS: 1, // 跨过退场定时器阈值的最小步进毫秒数
  SNAPSHOT_FIRST_VALUE: { id: "menu-a", label: "首次快照" }, // 末帧快照 Hook 测试首次有效数据样本
  SNAPSHOT_SECOND_VALUE: { id: "menu-b", label: "重开快照" }, // 末帧快照 Hook 测试中途重开替换数据样本
} as const;

/** 验证 resolveUntransformedRect 2D/3D 逆变换还原与退化矩阵回退的常量集合。 */
export const HIT_UNTRANSFORMED_CONSTANTS = {
  PRECISION_DIGITS: 5, // 逆变换矩形坐标浮点断言小数精度位数
  MENU_TARGET_RECT: { left: 220, top: 160, width: 200, height: 240 }, // 右键菜单零偏移目标矩形
  MENU_VISUAL_RECT: { left: 220, top: 160, width: 192, height: 230.4 }, // 右键菜单 0.96 倍入场初始视觉矩形
  MENU_TRANSFORM_2D: "matrix(0.96, 0, 0, 0.96, 0, 0)", // 右键菜单 2D 计算变换矩阵
  MENU_ORIGIN_TOP_LEFT: "0px 0px", // 右键菜单左上角变换原点
  DRAWER_TARGET_RECT: { left: 1080, top: 24, width: 336, height: 852 }, // 历史抽屉零偏移目标矩形
  DRAWER_VISUAL_RECT: {
    left: 1098.52,
    top: 30.39,
    width: 330.96,
    height: 839.22,
  }, // 历史抽屉右移缩放初始视觉矩形
  DRAWER_TRANSFORM_3D: "matrix3d(0.985, 0, 0, 0, 0, 0.985, 0, 0, 0, 0, 1, 0, 16, 0, 0, 1)", // 历史抽屉 3D 计算变换矩阵
  DRAWER_ORIGIN_CENTER: "50% 50%", // 历史抽屉居中变换原点
  ASSISTANT_TARGET_RECT: { left: 380, top: 420, width: 680, height: 280 }, // 对话助手面板零偏移目标矩形
  ASSISTANT_VISUAL_RECT: {
    left: 386.8,
    top: 433.6,
    width: 666.4,
    height: 274.4,
  }, // 对话助手面板下移缩放初始视觉矩形
  ASSISTANT_TRANSFORM_3D: "matrix3d(0.98, 0, 0, 0, 0, 0.98, 0, 0, 0, 0, 1, 0, 0, 8, 0, 1)", // 对话助手面板 3D 计算变换矩阵
  ASSISTANT_ORIGIN_BOTTOM_CENTER: "50% 100%", // 对话助手面板底部居中百分比变换原点
  ASSISTANT_ORIGIN_KEYWORDS: "bottom center", // 对话助手面板底部居中关键词顺序变换原点
  TRANSFORM_CASES: [
    {
      transform: "matrix(0.96, 0, 0, 0.96, 0, 0)",
      origin: "0px 0px",
      visual: { left: 220, top: 160, width: 192, height: 230.4 },
      target: { left: 220, top: 160, width: 200, height: 240 },
    },
    {
      transform: "matrix3d(0.985, 0, 0, 0, 0, 0.985, 0, 0, 0, 0, 1, 0, 16, 0, 0, 1)",
      origin: "50% 50%",
      visual: { left: 1098.52, top: 30.39, width: 330.96, height: 839.22 },
      target: { left: 1080, top: 24, width: 336, height: 852 },
    },
    {
      transform: "matrix3d(0.98, 0, 0, 0, 0, 0.98, 0, 0, 0, 0, 1, 0, 0, 8, 0, 1)",
      origin: "50% 100%",
      visual: { left: 386.8, top: 433.6, width: 666.4, height: 274.4 },
      target: { left: 380, top: 420, width: 680, height: 280 },
    },
    {
      transform: "matrix3d(0.98, 0, 0, 0, 0, 0.98, 0, 0, 0, 0, 1, 0, 0, 8, 0, 1)",
      origin: "bottom center",
      visual: { left: 386.8, top: 433.6, width: 666.4, height: 274.4 },
      target: { left: 380, top: 420, width: 680, height: 280 },
    },
  ] as const, // 覆盖右键菜单 2D、抽屉居中 3D 与对话面板底部居中 3D 四类逆变换还原测试矩阵
  DEGENERATE_TRANSFORMS: [
    "none",
    "matrix(0, 0, 0, 0.96, 0, 0)",
    "matrix(-0.96, 0, 0, 0.96, 0, 0)",
    "matrix3d(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)",
    "matrix(1, 0, 0)",
  ] as const, // 应原样返回原始矩形的 none、零缩放、负缩放与非法长度变换集合
  COLLECT_UNTRANSFORMED_HIT_ID: "sd-assistant-thread", // 逆变换热区采集测试使用的对话面板稳定标识
} as const;
