// 定义流式思考解析器、HTTP 传输器与四通道模型提供者边界与负向测试常量。
import Foundation

/// 扩展大模型测试常量以收口流式解析器、URLSession 传输层与四通道故障分支测试夹具。
extension LLMTestConstants {
    static let covStreamURL: String = "https://mock.smartdesktop.local/v1/stream" // 离线自定义协议拦截使用的模拟端点地址
    static let covStreamHeaderLine: String = "data: {\"ok\":true}\r\nsecond-line\ntrailing-chunk" // 含 CRLF、LF 与无换行尾行的模拟响应体
    static let covStreamErrorBody: String = "{\"error\":\"backend overload\"}" // 模拟非 2xx 流式错误响应体
    static let covNonHTTPSchemeURL: String = "custom-nonhttp://mock.local/endpoint" // 触发非 HTTPURLResponse 分支的模拟 URL
    static let covMissingBinaryName: String = "smartdesktop_nonexistent_cli_binary_999" // 必定无法定位到的模拟 CLI 二进制名
    static let covTildeCustomPath: String = "~/custom-bin/mock-cli" // 用于验证波浪号展开的自定义 CLI 路径
    static let covMockHomePath: String = "/tmp/sd-mock-home" // 二进制定位器波浪号展开测试模拟主目录
    static let covExpandedCustomPath: String = "/tmp/sd-mock-home/custom-bin/mock-cli" // 期望展开后的绝对路径
    static let covHTTPStatusServerError: Int = 500 // 模拟服务端内部错误 HTTP 状态码
    static let covHTTPStatusUnauthorized: Int = 401 // 模拟未授权鉴权失败 HTTP 状态码
    static let covHTTPStatusForbidden: Int = 403 // 模拟禁止访问鉴权失败 HTTP 状态码
    static let covHTTPStatusTooManyRequests: Int = 429 // 模拟频率受限 HTTP 状态码
    static let covHTTPStatusOK: Int = 200 // 模拟成功响应 HTTP 状态码
    static let covGeminiInvalidModel: String = "models/bad model with spaces" // 触发无效 Gemini URL 校验的模型名
    static let covGeminiPreferredModel: String = "gemini-2.5-pro-override" // 测试 preferredModel 覆盖的模型名
    static let covAgyNoisePrefix: String = "INFO booting runtime\n" // 模拟 Antigravity CLI 标准输出前缀噪声
    static let covAgyNoiseSuffix: String = "\nINFO done" // 模拟 Antigravity CLI 标准输出后缀噪声
    static let covCLIExitFailure: Int32 = 2 // 模拟子进程非零退出码
    static let covCLITimeoutSeconds: TimeInterval = 5.0 // 模拟 CLI 超时测试使用的秒数
    static let covStreamEventChunkThinking: String = "step-thinking" // 流式思考分片断言文本
    static let covStreamEventChunkAnswer: String = "{\"ok\":true}" // 流式正文分片断言文本
    static let covStreamToolActivityName: String = "read_workspace" // 非思考类工具活动步骤名
    static let covThinkTagUnclosedInput: String = "<think>still reasoning without close" // 未闭合思考标签冲刷测试样本
    static let covThinkTagPartialTailInput: String = "hello <thi" // 尾部残留不完整标签前缀的测试样本
    static let covUnsafeAttachmentFilenames: [String] = [".", "..", "/a/..", "foo/.", "foo\\..", "dir/", "dir/ .. "] // 必须回退至默认预览文件名的路径穿越与空尾段附件名样本
    static let covNestedSafeAttachmentFilename: String = "../secret/chart.png" // 包含穿越前缀但末端文件名合法的附件名样本
    static let covExpectedExtractedAttachmentFilename: String = "chart.png" // 从嵌套路径中提取出的合法安全附件文件名
    static let covDefaultHTTPStreamCRLFBody: String = "data: a\r\ndata: b\n" // 用于校验 HTTPTransportProtocol 默认流式扩展 CRLF 拆行的响应体样本
    static let covExpectedDefaultHTTPStreamLines: [String] = ["data: a", "data: b"] // 期望默认流式扩展逐行回调的精确行数组
    static let covKeychainInteractionNotAllowedCode: String = "-25308" // 后台无交互锁定钥匙串触发 errSecInteractionNotAllowed 的 OSStatus 码
}
