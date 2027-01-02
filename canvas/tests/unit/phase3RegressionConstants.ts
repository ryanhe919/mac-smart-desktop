// 定义阶段三校验原语、侧边浮层统一防遮挡定位与状态任务工具单元测试使用的夹具常量。
import type { SidePopoverGeometry } from "@layout/popoverPosition";

/** 阶段三前端纯逻辑单元测试常量集合。 */
export const PHASE3_REGRESSION_CONSTANTS = {
  BOUNDED_STRING_MAX: 4, // 字符串长度上限测试阈值
  RANGE_MIN: 0, // 数值区间测试闭区间下界
  RANGE_MAX: 10, // 数值区间测试闭区间上界
  ALLOWED_ENUMS: ["alpha", "beta"] as const, // 枚举白名单测试允许值列表
  ALLOWED_KEYS: ["id", "title"] as const, // 对象键集合校验白名单
  VALID_HEX_COLOR: "#0A84FF", // 合法六位十六进制颜色样本
  INVALID_HEX_SHORT: "#FFF", // 三位短色值负例
  INVALID_HEX_CHARS: "#GGGGGG", // 含非法字符的六位色值负例
  VIEWPORT_W: 1440, // 浮层定位测试标准视口宽度像素
  VIEWPORT_H: 900, // 浮层定位测试标准视口高度像素
  POPOVER_H: 360, // 浮层定位测试内容高度像素
  GEOMETRY: {
    widthPx: 300,
    maxHeightPx: 440,
    gapPx: 14,
    marginPx: 16,
  } as SidePopoverGeometry, // 浮层定位测试统一尺寸与留白几何配置
  TASK_ENTITY_ID: "w-phase3-task", // 待处理异步任务包装测试实体标识
  TASK_ID_LOG_KEY: "widgetId", // 待处理异步任务日志上下文键名
  TASK_LOG_SCOPE: "phase3.store", // 待处理异步任务结构化日志域
  TASK_FALLBACK_ERROR: "操作失败，请稍后重试", // 异步任务兜底错误提示文案
  TASK_RUNTIME_ERROR: "自定义运行时异常", // 异步任务抛出的业务错误提示文本
  CUSTOM_RUSTUP_MESSAGE: "请执行 RUSTUP target add wasm32-wasip1 安装目标", // 含 rustup 关键字应原样透传的工具链提示文案
  PLAIN_MISSING_MESSAGE: "rustc binary not found", // 未含 rustup 关键字应替换为完整安装指引的原始错误文案
  PLANNER_GENERIC_ERROR: "规划服务繁忙", // 普通规划器错误状态透传文案
} as const;
