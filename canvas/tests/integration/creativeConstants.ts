// 定义 L2 沙箱健康边界与 L3/L4 创造导向建议、气泡提案胶囊及偏好记忆工具集成测试常量。
import type { AssistantSuggestedAction } from "@bridge/types";

/** 沙箱 sd:sandbox:health 健康遥测边界与助手气泡提案胶囊集成测试常量集合。 */
export const CREATIVE_INTEGRATION_CONSTANTS = {
  HEALTH_ERROR_TEXT: "ReferenceError: metricData is not defined", // 沙箱上报运行期脚本文案样本
  HEALTH_FORGED_ERROR_TEXT: "FORGED_SHOULD_BE_IGNORED", // 伪造信道令牌上报的错误文本负例
  HEALTH_OVERLONG_PAD_CHAR: "E", // 构造超长运行期报错截断验证使用的填充字符
  HEALTH_OVERLONG_LENGTH: 300, // 超出 240 字符上限的运行期错误长度样本
  HOST_WRAPPER_SELECTOR: '[data-sandbox-host="true"]', // 沙箱健康宿主容器数据属性选择器
  EXPECTED_DYNAMIC_CHIP_LABELS: [
    "定制工作台",
    "Git 冲刺看板",
    "番茄钟与待办",
    "美化桌面布局",
  ] as const, // 共享夹具默认状态下 HUD 展示的 4 枚动态创意建议标签
  PREFERENCE_PROMPT: "记住我偏好深色高信息密度布局，默认用 Cursor", // 触发 save_user_preference 偏好记忆工具的自然语言指令
  MEMORY_TOOL_SELECTOR: 'li[data-tool-name="save_user_preference"]', // 偏好记忆工具胶囊 DOM 选择器
  WORKBENCH_CONSULT_PROMPT: "有什么实用小组件灵感推荐给我吗", // 触发咨询类提案胶囊返回的自然语言指令
  PROPOSAL_CHIP_SELECTOR: ".sd-assistant-proposal-chip", // 助手气泡内一键创意提案胶囊 CSS 选择器
  MAX_RENDERED_PROPOSALS: 3, // 单条助手气泡最多渲染的提案胶囊数量上限
  FOUR_PROPOSALS: [
    { label: "提案一：番茄钟", prompt: "设计一个 Apple Liquid Glass 专注番茄钟" },
    { label: "提案二：端口监视", prompt: "创建一个本地服务健康看板" },
    { label: "提案三：调研架", prompt: "把我的 Chrome 调研标签做成资料架" },
    { label: "提案四：超限截断", prompt: "第四条应被前端截取不渲染" },
  ] as readonly AssistantSuggestedAction[], // 验证气泡硬上限截断至 3 枚的四条提案输入
  PROPOSAL_MSG_ID: "msg-proposal-unit-01", // 气泡提案胶囊单元测试使用的消息标识
  PROPOSAL_TURN_ID: "turn-proposal-unit-01", // 气泡提案胶囊单元测试使用的轮次标识
  PROPOSAL_REPLY_TEXT: "为你推荐以下 3 个可一键落地的实用组件：", // 气泡提案胶囊单元测试使用的回复正文
} as const;
