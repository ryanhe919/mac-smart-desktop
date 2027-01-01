// 扩展 CoreTestConstants 定义对话助手模型编解码、流式进程边界与检查点原子恢复测试常量。
import Foundation

/// 扩展核心测试常量以收口对话助手协议模型、进程流式硬化与检查点回滚测试夹具常量。
extension CoreTestConstants {
    static let expectedRPCMethodCount: Int = 28 // 跨端契约升级后全部 RPC 方法总数
    static let expectedEventTopicCount: Int = 9 // 跨端契约升级后全部事件主题总数
    static let expectedAssistantToolCount: Int = 17 // 对话助手正交原子工具枚举总数
    static let assistantEditRustPluginToolRawValue: String = "edit_rust_plugin_widget" // 第十七号原地增量修改并重编 Rust 插件工具原始值
    static let expectedAssistantPhaseCount: Int = 8 // 对话助手实时进度阶段枚举总数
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
    static let assistantThinkingSample: String = "先查看桌面网格空位，再生成液态玻璃卡片。" // 合法单步思考过程文本样本
    static let assistantThinkingOverMaxCount: Int = 4_250 // 超出 4000 上限的思考文本截断测试长度
    static let assistantStepTitleSample: String = "分析并执行桌面调整" // 合法执行步骤标题样本
    static let assistantStepLogSample: String = "第 1 轮离屏审校 88 分，达标准入" // 合法子步骤日志样本
    static let assistantStepDurationSampleMs: Int = 1_280 // 合法单步执行耗时毫秒数样本
    static let assistantStepOverMaxIndex: Int = 29 // 超出 20 上界的非法步骤序号钳制样本
    static let assistantStepNegativeDurationMs: Int = -50 // 低于 0 下界的非法单步耗时钳制样本
    static let assistantStepOverMaxDurationMs: Int = 900_000 // 超出 600000 上界的非法单步耗时钳制样本
    static let assistantStepOverflowLogsCount: Int = 24 // 超出 20 条上限的子步骤日志裁剪测试总数
    static let assistantResultOverflowStepsCount: Int = 25 // 超出 20 步上限的结果轨迹裁剪测试总数
    static let streamingScriptCommand: String = "printf 'line-alpha\\n'; /bin/sleep 0.05; printf 'line-beta\\r\\n'; printf 'line-eof-no-newline'" // 验证真实多行逐行回调与无换行 EOF 尾行冲刷的 Shell 脚本
    static let streamingExpectedLines: [String] = ["line-alpha", "line-beta", "line-eof-no-newline"] // 真实子进程流式读取预期按序收到的全部三行输出
    static let streamingTimeoutSeconds: TimeInterval = 5.0 // 真实多行子进程流式读取测试超时秒数
    static let preCancelledMarkerPrefix: String = "smartdesktop-precancel-marker-" // 验证预取消任务不启动子进程的临时哨兵文件前缀
    static let preCancelledSettleNanoseconds: UInt64 = 60_000_000 // 预取消测试确认无后台误启子进程的短暂观察纳秒数
    static let invalidUTF8ScriptCommand: String = "printf 'valid-head\\377valid-tail\\n'" // 输出夹带单个非法 UTF-8 字节 0xFF 的测试 Shell 命令
    static let invalidUTF8ExpectedHead: String = "valid-head" // 非法 UTF-8 容错解码必须保留的前半段合法文本
    static let invalidUTF8ExpectedTail: String = "valid-tail" // 非法 UTF-8 容错解码必须保留的后半段合法文本
    static let utf8ReplacementChar: String = "\u{FFFD}" // 非法 UTF-8 字节容错解码后预期的替换字符
    static let checkpointDirPrefix: String = "smartdesktop-checkpoint-test-" // 磁盘检查点回滚测试临时目录前缀
    static let checkpointDBFileName: String = "checkpoint.db" // 磁盘检查点回滚测试数据库文件名
    static let checkpointUpdatedAtMs: Int64 = 1_798_700_000_000 // 检查点恢复目标毫秒时间戳
    static let checkpointNewWidgetId: String = "w-gen-after-checkpoint" // 检查点之后新建且回滚应清除的组件标识
    static let checkpointNewWidgetTitle: String = "临时新建组件" // 检查点之后新建组件的测试标题
    static let suggestionFirstLabel: String = "添加番茄钟" // 创意提案往返测试第一项胶囊短标题
    static let suggestionFirstPrompt: String = "帮我做一个极简番茄钟交互组件" // 创意提案往返测试第一项完整指令
    static let suggestionSecondLabel: String = "补齐端口监视" // 创意提案往返测试第二项胶囊短标题
    static let suggestionSecondPrompt: String = "创建一个本地开发端口与健康状态卡片" // 创意提案往返测试第二项完整指令
    static let assistantProgressStepIndexKey: String = "stepIndex" // AssistantProgressPayload 序列化 JSON 步骤索引字段键名
    static let assistantProgressOverMaxStepIndex: Int = 25 // 验证 AssistantProgressPayload 上界钳制的超限步骤索引样本
    static let assistantProgressNegativeStepIndex: Int = -1 // 验证 AssistantProgressPayload 下界钳制的负数步骤索引样本
    static let assistantProgressMinStepIndex: Int = 0 // 验证 AssistantProgressPayload 步骤索引下界零值
    static let assistantProgressRawStep25JSON: String = """
    {"sessionId":"sess-core-01","turnId":"turn-core-01","phase":"thinking","stepIndex":25,\
    "tool":null,"callId":null,"message":"正在处理","errorCode":null}
    """ // 含超上限 stepIndex=25 的原始进度 JSON 解码再编码测试样本
    static let assistantProgressRawStepNeg1JSON: String = """
    {"sessionId":"sess-core-01","turnId":"turn-core-01","phase":"thinking","stepIndex":-1,\
    "tool":null,"callId":null,"message":"正在处理","errorCode":null}
    """ // 含负数 stepIndex=-1 的原始进度 JSON 解码再编码测试样本
}
