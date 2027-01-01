// 扩展 LLMTestConstants 收口固定单通道网关与 Rust 插件全阶段进度预算回归测试常量。
import Foundation

/// 扩展大模型测试常量以集中管理固定单通道断言、生图预算钳制与 Rust 插件进度收敛夹具。
extension LLMTestConstants {
    static let expectedRustCodeGenTimeoutSeconds: TimeInterval = 0.0 // Rust 插件单次双端代码生成默认无硬超时预期秒数
    static let rustExplicitDeadlineWindowSeconds: TimeInterval = 240.0 // Rust 插件显式外部截止时间测试窗口秒数
    static let expectedRustMinLocalCompileRemainingSeconds: TimeInterval = 2.0 // Rust 插件显式截止下执行单次本机 rustc 编译所需的预期最小剩余预算秒数
    static let fixedProviderFailureMessage: String = "fixed provider endpoint failed" // 固定单通道失败直抛断言错误文案
    static let imageClampRemainingSeconds: TimeInterval = 28.0 // 生图请求截止时间钳制测试目标剩余秒数
    static let imageClampOriginalTimeoutSeconds: TimeInterval = 120.0 // 生图请求钳制前原始超时秒数
    static let imageBelowBudgetRemainingSeconds: TimeInterval = 10.0 // 低于十五秒下限触发前置拦截的生图剩余预算秒数
    static let rustProgressRequestId: String = "req-rust-progress-01" // 验证双通道进度同步使用的请求标识
    static let rustProgressCompileError: String = "error[E0425]: cannot find value `cpu`" // 触发编译自修正心跳的模拟 rustc 报错
    static let rustBudgetTightExternalSeconds: TimeInterval = 100.0 // 触发外部 deadlineMs 预算收敛的窗口秒数
    static let rustBudgetConsumedBeforeRetrySeconds: TimeInterval = 90.0 // 首轮审计失败后使剩余预算仅十秒的时钟推进秒数
    static let rustBudgetConsumedBeforeCompileSeconds: TimeInterval = 230.0 // 消耗 230s 使 240s 总预算在编译前仅余 10s（介于 2s 与 15s 之间）的时钟推进秒数
    static let rustBudgetConsumedBelowLocalCompileSeconds: TimeInterval = 239.0 // 消耗 239s 使 240s 总预算在编译前仅余 1s（低于 2s 本机编译下限）的时钟推进秒数
    static let rustProgressAgentCallId: String = "c-rust-progress-agent" // Agent 透传 Rust 插件进度测试工具调用标识
    static let rustProgressAgentReply: String = "已完成原生 Rust 遥测插件编译并添加到桌面。" // Agent 委派 Rust 插件成功后的预期最终回复
    static let rustMockBinaryPathPrefix: String = "/tmp/mock-rust-progress-bin/" // 模拟 Rust 插件编译产物路径前缀
    static let rustMockPluginsDirPath: String = "/tmp/mock-rust-progress-plugins" // 模拟 Rust 插件宿主目录路径
}
