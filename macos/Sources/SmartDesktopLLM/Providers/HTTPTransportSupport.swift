// 扩展 HTTPTransportProtocol 提供统一的异步发送、流式发送取消传播与通道错误映射。
import Foundation
import SmartDesktopCore

/// 为 HTTPTransportProtocol 扩展带取消传播与领域错误包装的通用请求发送能力。
extension HTTPTransportProtocol {
    /// 发送非流式 HTTP 请求并将任务取消与底层传输异常统一映射为领域错误。
    func sendMapped(_ request: URLRequest, providerLabel: String) async throws -> HTTPResponsePayload {
        try await executeMapped(providerLabel: providerLabel) {
            try await send(request)
        }
    }

    /// 发送逐行流式 HTTP 请求并将任务取消与底层传输异常统一映射为领域错误。
    func sendStreamingMapped(
        _ request: URLRequest,
        providerLabel: String,
        onLine: @escaping @Sendable (String) -> Void
    ) async throws -> HTTPResponsePayload {
        try await executeMapped(providerLabel: providerLabel) {
            try await sendStreaming(request, onLine: onLine)
        }
    }

    /// 执行传输闭包并按取消优先、领域错误透传与网络异常包装顺序统一处理错误。
    private func executeMapped(
        providerLabel: String,
        operation: () async throws -> HTTPResponsePayload
    ) async throws -> HTTPResponsePayload {
        do {
            return try await operation()
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled && Task.isCancelled {
            throw CancellationError()
        } catch let error as SmartDesktopError {
            throw error
        } catch {
            throw SmartDesktopError.llmUnavailable("\(providerLabel) request failed: \(error.localizedDescription)")
        }
    }
}
