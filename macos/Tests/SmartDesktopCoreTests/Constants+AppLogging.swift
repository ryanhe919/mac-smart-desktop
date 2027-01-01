// 扩展 CoreTestConstants 收口统一持久化轮转日志脱敏、磁盘配额轮转与诊断摘要测试常量。
import Foundation

/// 扩展核心测试常量以管理 AppLogStore 脱敏样本、受限配额轮转参数与诊断摘要导出断言。
extension CoreTestConstants {
    static let logTestHomeDirectory: String = "/Users/alice" // 脱敏测试模拟的当前用户主目录绝对路径
    static let logSampleHomePath: String = "/Users/alice/Projects/SmartDesktop" // 脱敏测试包含主目录前缀的原始路径样本
    static let logExpectedMaskedPath: String = "~/Projects/SmartDesktop" // 脱敏后预期转换出的波浪号匿名路径
    static let logSampleGeminiKey: String = "AIzaSyAbCdEfGhIjKlMnOpQrStUvWxYz1234" // 脱敏测试模拟的 Gemini API 密钥样本
    static let logSampleOpenAIKey: String = "sk-proj1234567890abcdef1234" // 脱敏测试模拟的 sk- 前缀密钥样本
    static let logSampleBearerToken: String = "Bearer eyJhbGciOiJIUzI1NiJ9.payload.sig" // 脱敏测试模拟的 Bearer 鉴权令牌样本
    static let logSampleAPIKeyKV: String = "api_key=superSecretKey99" // 脱敏测试模拟的 api_key 键值参数样本
    static let logSampleTokenKV: String = "token=ghp_SecretTokenValue42" // 脱敏测试模拟的 token 键值参数样本
    static let logSampleRawSecretTokens: [String] = [
        "AIzaSyAbCdEfGhIjKlMnOpQrStUvWxYz1234",
        "sk-proj1234567890abcdef1234",
        "eyJhbGciOiJIUzI1NiJ9.payload.sig",
        "superSecretKey99",
        "ghp_SecretTokenValue42",
        "/Users/alice/Projects",
    ] // 脱敏后严禁再出现在输出文本中的原始密钥与主目录子串集合
    static let logTempDirPrefix: String = "sd-applog-test-" // 轮转磁盘测试隔离临时目录前缀
    static let logRotationMaxFileBytes: Int = 256 // 轮转测试单文件最大字节数上限
    static let logRotationMaxRotatedFiles: Int = 2 // 轮转测试最大历史归档文件保留份数
    static let logRotationMaxMemoryEntries: Int = 5 // 轮转测试内存环形缓冲最大条数上限
    static let logRotationRecordCount: Int = 20 // 轮转测试连续写入以触发多轮滚动的日志条数
    static let logRotationBaseTimestampMs: Int64 = 1_798_610_000_000 // 轮转与摘要测试基准毫秒时间戳
    static let logRotationMessagePrefix: String = "Persistent rotating log entry payload number " // 轮转测试单条日志固定前缀
    static let logRotationDetailPrefix: String = "detail=rotation-check-" // 轮转测试单条日志详情固定前缀
    static let logSummaryEntryMessageA: String = "Bridge handshake completed" // 诊断摘要测试首条运行日志消息
    static let logSummaryEntryMessageB: String = "Fallback triggered on timeout" // 诊断摘要测试次条运行日志消息
    static let logSummaryEntryDetailB: String = "provider=codex_cli" // 诊断摘要测试次条运行日志详情
    static let logSummaryHeaderPrefix: String = "Log File: " // 诊断摘要中日志路径行的预期前缀
    static let logSummaryRuntimeSectionTwo: String = "[Runtime Logs (2)]" // 包含 2 条运行日志时的预期段落标题
}
