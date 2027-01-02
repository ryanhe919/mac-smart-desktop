// 收口原生进程与 WASM 沙箱插件运行器共享的响应归一化、错误格式化与限流丢帧告警辅助函数。
import Foundation
import OSLog
import SmartDesktopCore

/// 提供原生与 WASM 插件运行器复用的响应对象归一化、错误文案格式化与丢帧告警发射工具。
enum PluginRunnerSupport {
    /// 将插件 response 帧中的可选响应载荷统一规范为 JSON 对象字典。
    static func normalizeResponseObject(_ data: JSONValue?) -> JSONObject {
        switch data {
        case let .object(object)?:
            return object
        case nil, .null?:
            return [:]
        case let value?:
            return [CollectorsConstants.pluginResponseScalarValueKey: value]
        }
    }

    /// 格式化插件 response 帧返回的业务错误码与提示文案。
    static func formatCommandError(code: String?, message: String?) -> String {
        switch (code, message) {
        case let (code?, message?) where !code.isEmpty && !message.isEmpty:
            return "\(code): \(message)"
        case let (_, message?) where !message.isEmpty:
            return message
        case let (code?, _) where !code.isEmpty:
            return code
        default:
            return CollectorsConstants.pluginCommandFailedFallbackMessage
        }
    }

    /// 在调用方限流许可放行时同时向结构化日志与插件丢帧回调输出告警消息。
    static func emitRateLimitedDropWarning(
        pluginId: String,
        label: String,
        message: String,
        logger: Logger,
        onDropWarning: (@Sendable (String) -> Void)?,
        allow: (TimeInterval) -> Bool
    ) {
        guard allow(Date().timeIntervalSince1970) else {
            return
        }
        logger.warning("\(label, privacy: .public) '\(pluginId, privacy: .public)': \(message, privacy: .public)")
        onDropWarning?(message)
    }
}
