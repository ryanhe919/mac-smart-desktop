// 扩展 CoreTestConstants 定义对话助手模型编解码与检查点原子恢复测试使用的统一常量。
import Foundation

/// 扩展核心测试常量以收口对话助手协议模型与检查点回滚测试夹具常量。
extension CoreTestConstants {
    static let expectedRPCMethodCount: Int = 26 // 跨端契约升级后全部 RPC 方法总数
    static let expectedEventTopicCount: Int = 9 // 跨端契约升级后全部事件主题总数
    static let expectedAssistantToolCount: Int = 16 // 对话助手正交原子工具枚举总数
    static let expectedAssistantPhaseCount: Int = 7 // 对话助手实时进度阶段枚举总数
    static let expectedAssistantStatusCount: Int = 3 // 对话助手工具调用状态枚举总数
    static let expectedLockedOperationCount: Int = 4 // 锁定二次确认受保护写操作枚举总数
    static let assistantSessionId: String = "sess-core-01" // 助手模型测试会话标识
    static let assistantTurnId: String = "turn-core-01" // 助手模型测试轮次标识
    static let assistantCallId: String = "call-core-01" // 助手模型测试工具调用标识
    static let assistantMessageText: String = "清理多余组件" // 助手消息请求测试正文
    static let assistantReplyText: String = "已按指令处理完毕。" // 助手响应测试回复文案
    static let assistantProgressText: String = "正在读取桌面组件…" // 助手进度事件测试提示文案
    static let assistantToolSummaryText: String = "已跳过 1 个锁定组件" // 工具调用摘要测试文案
    static let assistantConfirmPromptText: String = "已跳过 1 个锁定组件，请确认" // 锁定确认提示测试文案
    static let assistantUndoReplyText: String = "已撤回上一轮改动" // 整轮撤销结果测试文案
    static let assistantStepIndexZero: Int = 0 // 初始思考阶段步骤序号
    static let assistantStepIndexTwo: Int = 2 // 工具运行阶段步骤序号
    static let assistantVisualScore: Int = 92 // 助手结果有效美学评分样本
    static let checkpointDirPrefix: String = "smartdesktop-checkpoint-test-" // 磁盘检查点回滚测试临时目录前缀
    static let checkpointDBFileName: String = "checkpoint.db" // 磁盘检查点回滚测试数据库文件名
    static let checkpointUpdatedAtMs: Int64 = 1_798_700_000_000 // 检查点恢复目标毫秒时间戳
    static let checkpointNewWidgetId: String = "w-gen-after-checkpoint" // 检查点之后新建且回滚应清除的组件标识
    static let checkpointNewWidgetTitle: String = "临时新建组件" // 检查点之后新建组件的测试标题
    static let suggestionFirstLabel: String = "添加番茄钟" // 创意提案往返测试第一项胶囊短标题
    static let suggestionFirstPrompt: String = "帮我做一个极简番茄钟交互组件" // 创意提案往返测试第一项完整指令
    static let suggestionSecondLabel: String = "补齐端口监视" // 创意提案往返测试第二项胶囊短标题
    static let suggestionSecondPrompt: String = "创建一个本地开发端口与健康状态卡片" // 创意提案往返测试第二项完整指令
}
