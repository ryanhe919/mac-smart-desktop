// 定义跨端共享的机器可读错误码与强类型领域错误模型。
import Foundation

/// 映射 Bridge 协议契约的机器可读错误码枚举。
public enum BridgeErrorCode: String, Codable, Sendable, CaseIterable, Equatable {
    case invalidParams = "INVALID_PARAMS"
    case unknownMethod = "UNKNOWN_METHOD"
    case widgetNotFound = "WIDGET_NOT_FOUND"
    case widgetLocked = "WIDGET_LOCKED"
    case layoutNoSpace = "LAYOUT_NO_SPACE"
    case capabilityDenied = "CAPABILITY_DENIED"
    case actionForbidden = "ACTION_FORBIDDEN"
    case actionFailed = "ACTION_FAILED"
    case llmUnavailable = "LLM_UNAVAILABLE"
    case llmInvalidOutput = "LLM_INVALID_OUTPUT"
    case rustToolchainMissing = "RUST_TOOLCHAIN_MISSING"
    case pluginCompileFailed = "PLUGIN_COMPILE_FAILED"
    case pluginAuditFailed = "PLUGIN_AUDIT_FAILED"
    case pluginNotFound = "PLUGIN_NOT_FOUND"
    case pluginNotRunning = "PLUGIN_NOT_RUNNING"
    case pluginCommandTimeout = "PLUGIN_COMMAND_TIMEOUT"
    case pluginCommandFailed = "PLUGIN_COMMAND_FAILED"
    case pluginRollbackFailed = "PLUGIN_ROLLBACK_FAILED"
    case presetInvalidArchive = "PRESET_INVALID_ARCHIVE"
    case presetAuditFailed = "PRESET_AUDIT_FAILED"
    case internalError = "INTERNAL_ERROR"
}

/// 封装 Bridge 错误响应体所需的错误码与提示文案。
public struct BridgeErrorPayload: Codable, Sendable, Equatable {
    public let code: BridgeErrorCode
    public let message: String

    /// 使用错误码与错误消息初始化 Bridge 错误负载。
    public init(code: BridgeErrorCode, message: String) {
        self.code = code
        self.message = message
    }
}

/// 表示 SmartDesktop 原生领域层可抛出的强类型错误。
public enum SmartDesktopError: Error, LocalizedError, Sendable, Equatable {
    case invalidParams(String)
    case unknownMethod(String)
    case widgetNotFound(String)
    case widgetLocked(String)
    case layoutNoSpace(String)
    case capabilityDenied(String)
    case actionForbidden(String)
    case actionFailed(String)
    case llmUnavailable(String)
    case llmInvalidOutput(String)
    case rustToolchainMissing(String)
    case pluginCompileFailed(String)
    case pluginAuditFailed(String)
    case pluginNotFound(String)
    case pluginNotRunning(String)
    case pluginCommandTimeout(String)
    case pluginCommandFailed(String)
    case pluginRollbackFailed(String)
    case presetInvalidArchive(String)
    case presetAuditFailed(String)
    case internalError(String)

    /// 返回当前领域错误对应的跨端标准错误码。
    public var code: BridgeErrorCode {
        widgetAndProtocolCode ?? runtimeAndActionCode ?? pluginAndPresetCode
    }

    /// 返回面向调用方或诊断日志的安全错误提示文案。
    public var userMessage: String {
        widgetAndProtocolMessage ?? runtimeAndActionMessage ?? pluginAndPresetMessage
    }

    /// 返回遵循 LocalizedError 协议的标准本地化错误描述文案。
    public var errorDescription: String? {
        userMessage
    }

    /// 将领域错误转换为可直接序列化的 Bridge 错误负载。
    public var bridgeError: BridgeErrorPayload {
        BridgeErrorPayload(code: code, message: userMessage)
    }

    /// 解析协议与组件类错误对应的错误码。
    private var widgetAndProtocolCode: BridgeErrorCode? {
        switch self {
        case .invalidParams:
            .invalidParams
        case .unknownMethod:
            .unknownMethod
        case .widgetNotFound:
            .widgetNotFound
        case .widgetLocked:
            .widgetLocked
        case .layoutNoSpace:
            .layoutNoSpace
        default:
            nil
        }
    }

    /// 解析权限、动作与大模型运行时错误对应的错误码。
    private var runtimeAndActionCode: BridgeErrorCode? {
        switch self {
        case .capabilityDenied:
            .capabilityDenied
        case .actionForbidden:
            .actionForbidden
        case .actionFailed:
            .actionFailed
        case .llmUnavailable:
            .llmUnavailable
        case .llmInvalidOutput:
            .llmInvalidOutput
        default:
            nil
        }
    }

    /// 解析插件、桌面方案包与内部运行时错误对应的错误码。
    private var pluginAndPresetCode: BridgeErrorCode {
        switch self {
        case .rustToolchainMissing:
            .rustToolchainMissing
        case .pluginCompileFailed:
            .pluginCompileFailed
        case .pluginAuditFailed:
            .pluginAuditFailed
        case .pluginNotFound:
            .pluginNotFound
        case .pluginNotRunning:
            .pluginNotRunning
        case .pluginCommandTimeout:
            .pluginCommandTimeout
        case .pluginCommandFailed:
            .pluginCommandFailed
        case .pluginRollbackFailed:
            .pluginRollbackFailed
        case .presetInvalidArchive:
            .presetInvalidArchive
        case .presetAuditFailed:
            .presetAuditFailed
        default:
            .internalError
        }
    }

    /// 提取协议与组件类错误携带的提示消息。
    private var widgetAndProtocolMessage: String? {
        switch self {
        case let .invalidParams(message):
            message
        case let .unknownMethod(message):
            message
        case let .widgetNotFound(message):
            message
        case let .widgetLocked(message):
            message
        case let .layoutNoSpace(message):
            message
        default:
            nil
        }
    }

    /// 提取权限、动作与大模型运行时错误携带的提示消息。
    private var runtimeAndActionMessage: String? {
        switch self {
        case let .capabilityDenied(message):
            message
        case let .actionForbidden(message):
            message
        case let .actionFailed(message):
            message
        case let .llmUnavailable(message):
            message
        case let .llmInvalidOutput(message):
            message
        default:
            nil
        }
    }

    /// 提取插件、桌面方案包与内部运行时错误携带的提示消息。
    private var pluginAndPresetMessage: String {
        switch self {
        case let .rustToolchainMissing(message):
            message
        case let .pluginCompileFailed(message):
            message
        case let .pluginAuditFailed(message):
            message
        case let .pluginNotFound(message):
            message
        case let .pluginNotRunning(message):
            message
        case let .pluginCommandTimeout(message):
            message
        case let .pluginCommandFailed(message):
            message
        case let .pluginRollbackFailed(message):
            message
        case let .presetInvalidArchive(message):
            message
        case let .presetAuditFailed(message):
            message
        case let .internalError(message):
            message
        default:
            ""
        }
    }
}
