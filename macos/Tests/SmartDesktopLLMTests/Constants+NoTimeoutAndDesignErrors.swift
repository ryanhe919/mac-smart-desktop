// 扩展 LLMTestConstants 收口无硬超时四通道语义与设计工具真实错误透传回归测试常量。
import Foundation

/// 扩展大模型测试常量以集中管理无超时四通道断言、生图钳制与设计工具真实报错样本。
extension LLMTestConstants {
    static let negativeTimeoutSentinelSeconds: TimeInterval = -5.0 // 验证非正超时同样映射为无硬限超时的负数输入
    static let explicitPositiveTimeoutSeconds: TimeInterval = 25.0 // 验证显式正数超时仍正常钳制生效的测试秒数
    static let expectedExplicitTwentyFivePrintArg: String = "25s" // 显式 25 秒超时传给 Antigravity --print-timeout 的预期值
    static let expectedUnlimitedHTTPSeconds: TimeInterval = 86_400.0 // HTTP 层无硬性超时限制映射的二十四小时预期秒数
    static let unexpectedCodexGraceTimeoutSeconds: TimeInterval = 10.0 // 断言零超时绝不退化为 10 秒宽限值的负例秒数
    static let gatewayImageClampRemainingSeconds: TimeInterval = 32.0 // 生图零超时遇显式截止时预期钳制后的剩余秒数
    static let designProviderChannelFailureDetail: String = "上游通道连接中断：ECONNRESET" // 模拟设计工具遇通道异常的真实错误明细
    static let forbiddenAuditErrorFragment: String = "未通过结构校验或沙箱安全审计" // 通道异常时绝不能误报的审计失败文案片段
    static let designErrorTurnId: String = "turn-design-error-passthrough" // 设计工具真实错误透传测试使用的轮次标识
    static let designErrorCallIdCreate: String = "c-design-err-create" // design_widget 错误透传测试调用标识
    static let designErrorCallIdEdit: String = "c-design-err-edit" // beautify_or_edit_widget 错误透传测试调用标识
    static let designRedactionMarker: String = "upstream-err-42" // 验证设计工具错误脱敏且不重复拼接的唯一诊断标记
    static let designRedactionPipeSeparator: String = " | " // 断言模型观测文本不含重复明细分隔符的禁用片段
    static let expectedSingleOccurrencePartsCount: Int = 2 // 文本按目标标记切分后表示恰好出现一次的片段总数
    static let designFailureSecretRawDetail: String = "upstream-err-42 key=sk-proj1234567890abcdefgh "
        + "path=/Users/alice/Projects/SmartDesktop/secret.env "
        + "url=https://vault.1password.com/items/123?token=abc" // 含密钥、用户主目录与隐私黑名单域名的设计失败原始错误样本
    static let cancelBatchSessionId: String = "sess-cancel-mid-batch" // 批量工具调用中段取消测试使用的会话标识
    static let cancelDesignSessionId: String = "sess-cancel-design-midflight" // design_widget 中段取消测试使用的会话标识
    static let cancelBatchFirstCallId: String = "c-cancel-batch-1" // 批量工具中段取消测试首个工具调用标识
    static let cancelBatchSecondCallId: String = "c-cancel-batch-2" // 批量工具中段取消测试第二个待拦截工具调用标识
    static let cancelDesignCallId: String = "c-cancel-design-1" // design_widget 中段取消测试工具调用标识
    static let cancelBatchPrompt: String = "先列出桌面组件再收起收件箱" // 批量工具中段取消测试用户自然语言指令
    static let cancelDesignPrompt: String = "做一个实时番茄钟倒计时沙箱卡片" // design_widget 中段取消测试用户自然语言指令
    static let cancelMidFlightSuspendNanoseconds: UInt64 = 10_000_000_000 // 等待外部任务取消信号的中段挂起上限纳秒数
    static let cancelledCLIExitCode: Int32 = 15 // 模拟任务取消期间子进程终止并返回超时的退出码样本
}
