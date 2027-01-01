// 扩展 LLMGateway 实现固定单选通道下的桌面壁纸生图调度、预算钳制与路由诊断记录。
import Foundation
import OSLog
import SmartDesktopCore

/// 为 LLMGateway 扩展按固定单选 AI 通道执行桌面壁纸生图与预算约束的能力。
extension LLMGateway {
    /// 按当前固定单选 AI 通道返回唯一支持生图的单元素列表，本地通道不支持生图时返回空列表。
    public func orderedImageProviders() -> [any ImageGeneratingProvider] {
        let candidate: (any LLMProvider)? = switch preferences.selectedProvider {
        case .antigravity:
            providers.antigravity
        case .codex:
            providers.codex
        case .gemini:
            providers.gemini
        case .local:
            nil
        }
        guard let imageProvider = candidate as? any ImageGeneratingProvider else {
            return []
        }
        return [imageProvider]
    }

    /// 仅调用当前固定选中的唯一生图通道生成壁纸，支持截止时间钳制超时，不支持或失败时直接报错不降级。
    public func generateImage(
        _ request: LLMImageGenerationRequest,
        deadlineMs: Int64? = nil
    ) async throws -> LLMImageGenerationResponse {
        guard let provider = orderedImageProviders().first else {
            throw SmartDesktopError.llmUnavailable(
                "No image generation provider available for selected provider '\(preferences.selectedProvider.rawValue)'"
            )
        }
        guard let boundedRequest = clampedImageRequest(request, deadlineMs: deadlineMs) else {
            let minSec = Int(LLMConstants.minProviderFallbackRemainingSeconds)
            throw SmartDesktopError.llmUnavailable("Remaining time budget below \(minSec)s")
        }
        let startMs = clock.nowTimestampMs()
        do {
            let response = try await provider.generateImage(boundedRequest)
            recordImageRouteSuccess(response: response, startMs: startMs, usedFallback: false)
            return response
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as SmartDesktopError {
            recordImageRouteFailure(
                provider: provider,
                errorCode: error.code.rawValue,
                startMs: startMs,
                usedFallback: false
            )
            logImageProviderFailure(provider: provider, reason: error.userMessage)
            throw error
        } catch {
            recordImageRouteFailure(
                provider: provider,
                errorCode: BridgeErrorCode.llmUnavailable.rawValue,
                startMs: startMs,
                usedFallback: false
            )
            logImageProviderFailure(provider: provider, reason: error.localizedDescription)
            throw SmartDesktopError.llmUnavailable("\(provider.displayName): \(error.localizedDescription)")
        }
    }

    /// 按可选截止时间戳钳制单次生图超时秒数，剩余预算低于下限时返回空值。
    private func clampedImageRequest(
        _ request: LLMImageGenerationRequest,
        deadlineMs: Int64?
    ) -> LLMImageGenerationRequest? {
        guard let deadlineMs else {
            return request
        }
        let remaining = remainingSeconds(until: deadlineMs)
        guard remaining >= LLMConstants.minProviderFallbackRemainingSeconds else {
            return nil
        }
        let clampedTimeout = (request.timeoutSeconds.isFinite && request.timeoutSeconds > 0)
            ? min(request.timeoutSeconds, remaining)
            : remaining
        guard clampedTimeout != request.timeoutSeconds else {
            return request
        }
        return LLMImageGenerationRequest(
            prompt: request.prompt,
            aspectRatio: request.aspectRatio,
            appearance: request.appearance,
            accentColor: request.accentColor,
            timeoutSeconds: clampedTimeout,
            preferredModel: request.preferredModel
        )
    }

    /// 输出固定生图通道调用失败的结构化告警日志。
    private func logImageProviderFailure(provider: any ImageGeneratingProvider, reason: String) {
        let pid = provider.id
        logger.warning("Image provider '\(pid, privacy: .public)' failed: \(reason, privacy: .public)")
    }

    /// 向可选诊断记录器写入单次成功的壁纸生图路由命中与耗时日志。
    private func recordImageRouteSuccess(
        response: LLMImageGenerationResponse,
        startMs: Int64,
        usedFallback: Bool
    ) {
        let endMs = clock.nowTimestampMs()
        let elapsed = max(response.latencyMs, LLMProviderSupport.elapsedMilliseconds(since: startMs, nowMs: endMs))
        diagnosticsRecorder?.recordLLMRoute(
            taskKind: LLMTaskKind.wallpaperImageGen.rawValue,
            providerId: response.providerId,
            model: response.modelName,
            succeeded: true,
            durationMs: elapsed,
            usedFallback: usedFallback,
            errorCode: nil,
            timestampMs: endMs
        )
    }

    /// 向可选诊断记录器写入单次失败的壁纸生图路由错误日志。
    private func recordImageRouteFailure(
        provider: any ImageGeneratingProvider,
        errorCode: String,
        startMs: Int64,
        usedFallback: Bool
    ) {
        let endMs = clock.nowTimestampMs()
        let elapsed = LLMProviderSupport.elapsedMilliseconds(since: startMs, nowMs: endMs)
        diagnosticsRecorder?.recordLLMRoute(
            taskKind: LLMTaskKind.wallpaperImageGen.rawValue,
            providerId: provider.id,
            model: provider.displayName,
            succeeded: false,
            durationMs: elapsed,
            usedFallback: usedFallback,
            errorCode: errorCode,
            timestampMs: endMs
        )
    }
}
