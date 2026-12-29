// 扩展 LLMGateway 实现四路由模式下的三通道壁纸生图调度、故障切换与路由诊断记录。
import Foundation
import OSLog
import SmartDesktopCore

/// 为 LLMGateway 扩展支持离线零出境保护与自动故障切换的桌面壁纸生图路由能力。
extension LLMGateway {
    /// 按当前路由模式与首选订阅 CLI 返回有序的支持生图候选提供者降级链。
    public func orderedImageProviders() -> [any ImageGeneratingProvider] {
        let cliPair: [any LLMProvider] = preferences.primaryCLI == .antigravity
            ? [providers.antigravity, providers.codex]
            : [providers.codex, providers.antigravity]
        let rawCandidates: [any LLMProvider] = switch preferences.routeMode {
        case .hybrid:
            cliPair + [providers.gemini]
        case .cliOnly:
            cliPair
        case .cloudOnly:
            [providers.gemini]
        case .localOnly:
            []
        }
        return rawCandidates.compactMap { $0 as? any ImageGeneratingProvider }
    }

    /// 按生图降级链依次尝试生成壁纸，命中通道不可用、坏图输出或意外异常时自动切换至下一通道并记录路由诊断。
    public func generateImage(_ request: LLMImageGenerationRequest) async throws -> LLMImageGenerationResponse {
        let candidates = orderedImageProviders()
        var failureReasons: [String] = []
        for (index, provider) in candidates.enumerated() {
            let startMs = clock.nowTimestampMs()
            do {
                let response = try await provider.generateImage(request)
                recordImageRouteSuccess(response: response, startMs: startMs, usedFallback: index > 0)
                return response
            } catch let error as SmartDesktopError {
                recordImageRouteFailure(
                    provider: provider,
                    errorCode: error.code.rawValue,
                    startMs: startMs,
                    usedFallback: index > 0
                )
                if error.code == .llmUnavailable || error.code == .llmInvalidOutput {
                    appendProviderFailure(provider: provider, reason: error.userMessage, into: &failureReasons)
                    continue
                }
                throw error
            } catch {
                recordImageRouteFailure(
                    provider: provider,
                    errorCode: BridgeErrorCode.llmUnavailable.rawValue,
                    startMs: startMs,
                    usedFallback: index > 0
                )
                appendProviderFailure(provider: provider, reason: error.localizedDescription, into: &failureReasons)
                continue
            }
        }
        let summary = failureReasons.isEmpty
            ? "No image generation providers available for route mode '\(preferences.routeMode.rawValue)'"
            : failureReasons.joined(separator: "; ")
        throw SmartDesktopError.llmUnavailable(summary)
    }

    /// 输出单通道生图降级警告日志并将原因追加至汇总列表。
    private func appendProviderFailure(
        provider: any ImageGeneratingProvider,
        reason: String,
        into failureReasons: inout [String]
    ) {
        let pid = provider.id
        logger.warning("Image provider '\(pid, privacy: .public)' failed: \(reason, privacy: .public)")
        failureReasons.append("\(provider.displayName): \(reason)")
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

    /// 向可选诊断记录器写入单次失败或触发降级的壁纸生图路由错误日志。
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
