// 封装基于 AI 偏好配置按需构建四个标准 LLMProvider 实例的网关工厂扩展。
import Foundation
import SmartDesktopCore

/// 聚合网关运行时持有的四个平级大模型提供者实例。
struct GatewayProviderSet: Sendable {
    var antigravity: any LLMProvider
    var codex: any LLMProvider
    var local: any LLMProvider
    var gemini: any LLMProvider
}

/// 为 LLMGateway 提供基于偏好和外部 I/O 依赖组装四个标准通道的工厂方法。
extension LLMGateway {
    /// 按给定 AI 偏好与依赖构造完整的四通道提供者集合。
    static func buildProviders(
        preferences: AIProviderPreferences,
        credentialStore: any CredentialStoring,
        processRunner: any ProcessRunnerProtocol,
        httpTransport: any HTTPTransportProtocol,
        binaryLocator: CLIBinaryLocator,
        clock: any ClockProtocol
    ) -> GatewayProviderSet {
        GatewayProviderSet(
            antigravity: AntigravityCLIProvider(
                processRunner: processRunner,
                binaryLocator: binaryLocator,
                customBinaryPath: preferences.antigravityPath,
                modelOverride: preferences.antigravityModel,
                clock: clock
            ),
            codex: CodexCLIProvider(
                processRunner: processRunner,
                binaryLocator: binaryLocator,
                customBinaryPath: preferences.codexPath,
                modelOverride: preferences.codexModel,
                clock: clock
            ),
            local: makeLocalProvider(preferences: preferences, transport: httpTransport, clock: clock),
            gemini: GeminiAPIProvider(
                credentialStore: credentialStore,
                fastModel: preferences.geminiFastModel,
                proModel: preferences.geminiProModel,
                imageModel: preferences.geminiImageModel,
                transport: httpTransport,
                clock: clock
            )
        )
    }

    /// 按给定本地模型偏好构造 Ollama 或 OpenAI 兼容通道实例。
    static func makeLocalProvider(
        preferences: AIProviderPreferences,
        transport: any HTTPTransportProtocol,
        clock: any ClockProtocol
    ) -> LocalLLMProvider {
        LocalLLMProvider(
            protocolKind: preferences.localProtocol,
            baseURL: preferences.localBaseURL,
            modelName: preferences.localModel,
            transport: transport,
            clock: clock
        )
    }

    /// 向可选诊断记录器写入单次成功的模型路由命中与耗时日志。
    func recordRouteSuccess(
        request: LLMRequest,
        response: LLMResponse,
        startMs: Int64,
        usedFallback: Bool
    ) {
        let endMs = clock.nowTimestampMs()
        let elapsed = max(response.latencyMs, LLMProviderSupport.elapsedMilliseconds(since: startMs, nowMs: endMs))
        diagnosticsRecorder?.recordLLMRoute(
            taskKind: request.taskKind.rawValue,
            providerId: response.providerId,
            model: response.modelName,
            succeeded: true,
            durationMs: elapsed,
            usedFallback: usedFallback,
            errorCode: nil,
            timestampMs: endMs
        )
    }

    /// 向可选诊断记录器写入单次失败或触发降级的模型路由错误日志。
    func recordRouteFailure(
        request: LLMRequest,
        provider: any LLMProvider,
        error: SmartDesktopError,
        startMs: Int64,
        usedFallback: Bool
    ) {
        let endMs = clock.nowTimestampMs()
        let elapsed = LLMProviderSupport.elapsedMilliseconds(since: startMs, nowMs: endMs)
        diagnosticsRecorder?.recordLLMRoute(
            taskKind: request.taskKind.rawValue,
            providerId: provider.id,
            model: provider.displayName,
            succeeded: false,
            durationMs: elapsed,
            usedFallback: usedFallback,
            errorCode: error.code.rawValue,
            timestampMs: endMs
        )
    }
}
