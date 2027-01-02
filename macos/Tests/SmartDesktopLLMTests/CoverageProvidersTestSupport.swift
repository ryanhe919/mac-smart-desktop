// 提供 HTTP 传输器、凭据存储与 CLI 运行器覆盖率测试复用的隔离测试桩。
import Foundation
import SmartDesktopCore
@testable import SmartDesktopLLM

/// 在内存中拦截 URLSession 请求并返回预设 HTTP 或非 HTTP 响应的离线协议桩。
final class MockCoverageURLProtocol: URLProtocol {
    private static let lock = NSLock()
    private nonisolated(unsafe) static var handler: (@Sendable (URLRequest) throws -> (URLResponse, Data))?

    /// 注册当前测试用例使用的请求拦截处理器。
    static func setHandler(_ next: (@Sendable (URLRequest) throws -> (URLResponse, Data))?) {
        lock.withLock { handler = next }
    }

    /// 始终拦截通过自定义配置发起的全部测试请求。
    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    /// 原样返回规范化后的测试请求。
    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    /// 执行已注册拦截器并将模拟响应或错误回调给 URLSession 客户端。
    override func startLoading() {
        let current = Self.lock.withLock { Self.handler }
        guard let current else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        do {
            let (response, data) = try current(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    /// 停止加载时无额外外部资源需清理。
    override func stopLoading() {}
}

/// 仅实现非流式补全以验证 LLMProvider 默认流式回退扩展的最小桩。
struct DefaultStreamFallbackProvider: LLMProvider {
    let id = "fallback-stub"
    let displayName = "Fallback Stub"

    /// 返回携带思考文本的固定补全结果。
    func complete(_ request: LLMRequest) async throws -> LLMResponse {
        LLMResponse(
            providerId: id,
            modelName: "stub-v1",
            content: LLMTestConstants.covStreamEventChunkAnswer,
            latencyMs: 5,
            thinking: LLMTestConstants.covStreamEventChunkThinking
        )
    }

    /// 返回就绪健康状态。
    func healthCheck() async -> ProviderHealth {
        ProviderHealth(id: id, displayName: displayName, status: .ready, detail: "ok")
    }
}

/// 内存隔离的最小凭据存储测试桩。
final class StaticCoverageCredentialStore: CredentialStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var keys: [String: String]

    /// 使用默认 Gemini API Key 初始化内存凭据测试桩。
    init(geminiKey: String?) {
        keys = geminiKey.map { [LLMConstants.geminiAPIKeyAccount: $0] } ?? [:]
    }

    /// 读取指定账户的模拟密钥。
    func loadAPIKey(for account: String) throws -> String? {
        lock.withLock { keys[account] }
    }

    /// 保存指定账户的模拟密钥。
    func saveAPIKey(_ apiKey: String, for account: String) throws {
        lock.withLock { keys[account] = apiKey }
    }

    /// 删除指定账户的模拟密钥。
    func deleteAPIKey(for account: String) throws {
        lock.withLock { _ = keys.removeValue(forKey: account) }
    }
}

/// 按脚本返回 HTTP 负载或抛出自定义错误的轻量异步 HTTP 传输测试桩。
final class ScriptedCoverageHTTPTransport: HTTPTransportProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var outcomes: [Result<HTTPResponsePayload, Error>]

    /// 使用预设结果队列初始化 HTTP 传输测试桩。
    init(outcomes: [Result<HTTPResponsePayload, Error>]) {
        self.outcomes = outcomes
    }

    /// 弹出下一条预设结果并异步返回或抛出。
    func send(_ request: URLRequest) async throws -> HTTPResponsePayload {
        let next = lock.withLock {
            outcomes.isEmpty
                ? Result<HTTPResponsePayload, Error>.failure(URLError(.cannotConnectToHost))
                : outcomes.removeFirst()
        }
        return try next.get()
    }
}

/// 按脚本返回进程输出或抛出启动失败异常的隔离 CLI 运行器测试桩。
final class FailingCoverageCLIRunner: ProcessRunnerProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var outcomes: [Result<ProcessOutput, Error>]

    /// 使用预设进程结果队列初始化 CLI 测试桩。
    init(outcomes: [Result<ProcessOutput, Error>]) {
        self.outcomes = outcomes
    }

    /// 转发四参数接口至完整执行实现。
    func run(
        executablePath: String,
        arguments: [String],
        currentDirectoryURL: URL?,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput {
        try nextOutcome()
    }

    /// 弹出下一条预设输出或抛出异常。
    func run(
        executablePath: String,
        arguments: [String],
        workingDirectory: URL?,
        stdinData: Data?,
        environment: [String: String]?,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput {
        try nextOutcome()
    }

    /// 在流式模式下弹出预设输出、逐行回调标准输出或抛出异常。
    func runStreaming(
        executablePath: String,
        arguments: [String],
        workingDirectory: URL?,
        stdinData: Data?,
        environment: [String: String]?,
        timeoutSeconds: TimeInterval,
        onStdoutLine: @escaping @Sendable (String) -> Void
    ) async throws -> ProcessOutput {
        let output = try nextOutcome()
        for line in output.stdout.components(separatedBy: .newlines) where !line.isEmpty {
            onStdoutLine(line)
        }
        return output
    }

    /// 在锁内按序取出下一条预设执行结果。
    private func nextOutcome() throws -> ProcessOutput {
        let item = lock.withLock {
            outcomes.isEmpty ? Result<ProcessOutput, Error>.failure(URLError(.cannotOpenFile)) : outcomes.removeFirst()
        }
        return try item.get()
    }
}
