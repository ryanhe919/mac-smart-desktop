// 定义 AssistantMarkdown 渲染安全边界与 SmartPromptBar 提案芯片聚焦重试单元测试常量。

/** AssistantMarkdown 与 AssistantThreadPanel Markdown 渲染单元测试使用的文本与断言常量集合。 */
export const ASSISTANT_MARKDOWN_TEST_CONSTANTS = {
  INLINE_CODE_AND_BOLD_SAMPLE: "已检测 `rustc 1.101.0`，即将为你构建 **原生 Rust 遥测插件**。", // 同时覆盖行内代码与加粗语法的助手回复样本
  EXPECTED_INLINE_CODE_TEXT: "rustc 1.101.0", // 预期渲染在行内代码节点内的工具链版本文案
  EXPECTED_BOLD_TEXT: "原生 Rust 遥测插件", // 预期渲染在加粗节点内的核心术语文案
  NESTED_BOLD_INLINE_CODE_SAMPLE: "请点击 **执行 `cargo check` 验证** 按钮。", // 覆盖加粗内部嵌套行内代码的样本
  EXPECTED_NESTED_CODE_TEXT: "cargo check", // 预期在加粗节点内部渲染的行内代码文案
  LISTS_SAMPLE: [
    "- 第一项：`vm_stat` 采集内存",
    "* 第二项：**实时负载** 仪表盘",
    "• 第三项：低功耗刷新",
    "",
    "3. 执行静态安全审计",
    "4. 编译 `main.rs` 二进制",
  ].join("\n"), // 覆盖三种无序项目符号与自定义起始序号有序列表的组合样本
  EXPECTED_UNORDERED_COUNT: 3, // 无序列表预期渲染条数
  EXPECTED_ORDERED_COUNT: 2, // 有序列表预期渲染条数
  EXPECTED_ORDERED_START: "3", // 有序列表预期 start 属性值
  FENCED_CODE_SAMPLE: [
    "下面是核心采集代码：",
    "```rust",
    'fn main() { println!("**not-bold** `raw`"); }',
    "```",
    "请审查后批准。",
  ].join("\n"), // 覆盖围栏代码块与内部原始符号免二次解析的样本
  EXPECTED_FENCED_CODE_BODY: 'fn main() { println!("**not-bold** `raw`"); }', // 围栏代码块内部应完整保留的原文
  UNCLOSED_SYNTAX_SAMPLE: [
    "未闭合加粗 **保留原文 与未闭合反引号 `keep-raw",
    "```rust",
    "let still_plain = 42;",
  ].join("\n"), // 覆盖未闭合加粗、未闭合行内代码与未闭合围栏代码块的降级样本
  UNCLOSED_PLAIN_NEEDLE: "**保留原文 与未闭合反引号 `keep-raw", // 未闭合行内标记降级后预期完整保留的文本片段
  UNCLOSED_FENCE_NEEDLE: "let still_plain = 42;", // 未闭合围栏代码块降级为普通段落后预期保留的文本片段
  XSS_PAYLOAD_SAMPLE: [
    "安全检查：<script>alert(1)</script>",
    "- <img src=x onerror=alert(1)> **<script>evil()</script>**",
    "```html",
    "<script>window.hacked=true</script>",
    "```",
  ].join("\n"), // 覆盖段落、列表、加粗与代码块中脚本与图片事件注入载荷的样本
  XSS_SCRIPT_TEXT_NEEDLE: "<script>alert(1)</script>", // 预期作为纯文本转义保留的脚本标签片段
  XSS_IMG_TEXT_NEEDLE: "<img src=x onerror=alert(1)>", // 预期作为纯文本转义保留的图片标签片段
  USER_RAW_MARKDOWN_SAMPLE: "请用 `rustc` 写一个 **CPU 监控** 插件", // 验证用户消息不解析 Markdown 而保留原样的测试文本
  ASSISTANT_MESSAGE_ID: "msg-assistant-md-1", // 测试助手消息唯一标识
  USER_MESSAGE_ID: "msg-user-raw-1", // 测试用户消息唯一标识
  SAMPLE_TS_MS: 1_798_700_000_000, // 对话消息夹具统一毫秒时间戳
  ZERO_COUNT: 0, // 断言不存在危险 DOM 节点的零值常量
  ONE_COUNT: 1, // 断言唯一渲染节点数量的常量
} as const;

/** SmartPromptBar 提案芯片聚焦提交、失败重试与草稿保留单元测试使用的常量集合。 */
export const PROMPT_BAR_PROPOSAL_TEST_CONSTANTS = {
  WIDGET_ALPHA_ID: "w-focus-alpha", // 首个聚焦目标小组件唯一标识
  WIDGET_ALPHA_TITLE: "CPU 遥测卡", // 首个聚焦目标小组件标题
  WIDGET_BETA_ID: "w-focus-beta", // 切换后的第二个聚焦目标小组件唯一标识
  WIDGET_BETA_TITLE: "本地端口雷达", // 切换后的第二个聚焦目标小组件标题
  PROPOSAL_LABEL: "放大实时趋势图", // 助手气泡中提案芯片的简短标签文案
  PROPOSAL_PROMPT: "请把该卡片的实时趋势折线图调高并增加峰值标注", // 点击提案芯片时应提交的完整指令文案
  DRAFT_TEXT: "我还在输入框里慢慢写的未发送草稿", // 点击提案或重试时绝不可被误清的输入框草稿文本
  MANUAL_PROMPT_TEXT: "帮我调整右下角卡片留白", // 用户手动提交输入框以验证正常清空草稿的文本
  ASSISTANT_REPLY_TEXT: "已准备好优化方案，可直接点击下方建议一键执行。", // 承载提案芯片的助手气泡正文
  ASSISTANT_ERROR_TEXT: "当前固定通道暂时不可用，请重试。", // 提案提交失败后展示的错误条文案
  TURN_ID: "turn-proposal-01", // 助手消息关联轮次标识
  MESSAGE_ID: "msg-proposal-01", // 助手消息唯一标识
  SAMPLE_TS_MS: 1_798_700_000_000, // 组件与消息夹具统一毫秒时间戳
  FIRST_CALL_INDEX: 0, // 首次提交调用在 mock 记录中的索引
  SECOND_CALL_INDEX: 1, // 重试提交调用在 mock 记录中的索引
  EXPECTED_TWO_CALLS: 2, // 首次失败加一次重试后的预期总调用次数
} as const;
