// 定义统一四通道 LLMProvider 协议、请求响应模型、HTTP 传输抽象及 CLI 探测定位器。
import Foundation
import SmartDesktopCore

/// 标识交由大模型网关路由执行的八类业务推理与生图任务类型。
public enum LLMTaskKind: String, Codable, Sendable, CaseIterable, Equatable {
    case contextSummarize = "context_summarize"
    case layoutPlan = "layout_plan"
    case widgetSchemaGen = "widget_schema_gen"
    case widgetSandboxCodeGen = "widget_sandbox_code_gen"
    case rustPluginCodeGen = "rust_plugin_code_gen"
    case visualReview = "visual_review"
    case agentStep = "agent_step"
    case wallpaperImageGen = "wallpaper_image_gen"
}

/// 封装随多模态大模型请求一同传递的脱敏图像字节、媒体类型与文件名。
public struct LLMImageAttachment: Sendable, Equatable {
    public let data: Data
    public let mimeType: String
    public let filename: String

    /// 使用图像字节数据、MIME 类型与建议文件名初始化多模态图像附件。
    public init(
        data: Data,
        mimeType: String = LLMConstants.imageMimeTypePNG,
        filename: String = LLMConstants.defaultVisualAttachmentFilename
    ) {
        self.data = data
        self.mimeType = mimeType
        self.filename = filename
    }
}

/// 封装发往任意大模型通道的强类型提示词、结构化 Schema、超时与可选图像附件请求参数。
public struct LLMRequest: Sendable, Equatable {
    public let taskKind: LLMTaskKind
    public let systemPrompt: String
    public let userPrompt: String
    public let jsonSchema: String?
    public let timeoutSeconds: TimeInterval
    public let preferredModel: String?
    public let attachments: [LLMImageAttachment]

    /// 使用任务类型、系统与用户提示词及可选结构化 Schema 与多模态图像附件初始化推理请求。
    public init(
        taskKind: LLMTaskKind,
        systemPrompt: String,
        userPrompt: String,
        jsonSchema: String? = nil,
        timeoutSeconds: TimeInterval = LLMConstants.defaultRequestTimeoutSeconds,
        preferredModel: String? = nil,
        attachments: [LLMImageAttachment] = []
    ) {
        self.taskKind = taskKind
        self.systemPrompt = systemPrompt
        self.userPrompt = userPrompt
        self.jsonSchema = jsonSchema
        self.timeoutSeconds = timeoutSeconds
        self.preferredModel = preferredModel
        self.attachments = attachments
    }

    /// 合并系统约束与用户指令供单提示词 CLI 通道非交互执行使用。
    public func combinedCLIPrompt() -> String {
        guard !systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return userPrompt
        }
        return "\(systemPrompt)\n\n---\n\n\(userPrompt)"
    }
}

/// 封装大模型通道返回的结构化文本内容、可选思考文本、通道标识、生效模型名与耗时信息。
public struct LLMResponse: Sendable, Equatable {
    public let providerId: String
    public let modelName: String
    public let content: String
    public let latencyMs: Int
    public let thinking: String?

    /// 使用通道标识、模型名、输出文本、毫秒耗时与可选思考文本初始化模型响应结果。
    public init(
        providerId: String,
        modelName: String,
        content: String,
        latencyMs: Int,
        thinking: String? = nil
    ) {
        self.providerId = providerId
        self.modelName = modelName
        self.content = content
        self.latencyMs = latencyMs
        self.thinking = (thinking?.isEmpty == false) ? thinking : nil
    }
}

/// 枚举大模型流式推理期间实时向上层派发的思考增量、正文增量与工具活动事件。
public enum LLMStreamEvent: Sendable, Equatable {
    case thinkingDelta(String)
    case contentDelta(String)
    case toolActivity(String)
}

/// 标识单个大模型通道经连通性探测后的可用状态档位。
public enum ProviderHealthStatus: String, Codable, Sendable, Equatable {
    case ready
    case unavailable
    case misconfigured
}

/// 封装面向设置面板展示与网关诊断的单通道连通性检查结果。
public struct ProviderHealth: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let displayName: String
    public let status: ProviderHealthStatus
    public let detail: String
    public let resolvedBinaryPath: String?

    /// 返回当前通道是否处于可接受推理请求的就绪状态。
    public var isAvailable: Bool {
        status == .ready
    }

    /// 使用通道标识、名称、状态、诊断详情及可选探测路径初始化健康检查模型。
    public init(
        id: String,
        displayName: String,
        status: ProviderHealthStatus,
        detail: String,
        resolvedBinaryPath: String? = nil
    ) {
        self.id = id
        self.displayName = displayName
        self.status = status
        self.detail = detail
        self.resolvedBinaryPath = resolvedBinaryPath
    }
}

/// 统一承载订阅 CLI、本地离线模型与云端 API 四类平级实现的模型提供者协议。
public protocol LLMProvider: Sendable {
    var id: String { get }
    var displayName: String { get }

    /// 执行单次大模型补全请求并返回通道原始结构化输出。
    func complete(_ request: LLMRequest) async throws -> LLMResponse

    /// 执行支持流式思考与活动事件回调的大模型补全请求并返回完整结构化响应。
    func complete(
        _ request: LLMRequest,
        onStreamEvent: (@Sendable (LLMStreamEvent) -> Void)?
    ) async throws -> LLMResponse

    /// 探测当前通道二进制、服务端口或凭据连通性并返回实时健康状态。
    func healthCheck() async -> ProviderHealth
}

/// 为 LLMProvider 提供流式补全默认回退实现以保证既有测试桩零破坏。
public extension LLMProvider {
    /// 默认转发至非流式补全并在响应包含思考文本时补发一条思考增量事件。
    func complete(
        _ request: LLMRequest,
        onStreamEvent: (@Sendable (LLMStreamEvent) -> Void)?
    ) async throws -> LLMResponse {
        let response = try await complete(request)
        if let thinking = response.thinking, !thinking.isEmpty {
            onStreamEvent?(.thinkingDelta(thinking))
        }
        return response
    }
}

/// 封装底层 HTTP 传输层返回的状态码与响应体原始字节。
public struct HTTPResponsePayload: Sendable, Equatable {
    public let statusCode: Int
    public let data: Data

    /// 使用状态码与原始响应字节初始化 HTTP 响应负载。
    public init(statusCode: Int, data: Data) {
        self.statusCode = statusCode
        self.data = data
    }
}

/// 抽象可供本地与云端模型提供者注入的异步 HTTP 传输外部 I/O 接口。
public protocol HTTPTransportProtocol: Sendable {
    /// 发送构造完成的 URLRequest 并异步返回状态码与响应字节。
    func send(_ request: URLRequest) async throws -> HTTPResponsePayload

    /// 发送支持逐行实时消费 SSE 或 NDJSON 响应体的流式 HTTP 请求并返回完整状态码与字节。
    func sendStreaming(
        _ request: URLRequest,
        onLine: @escaping @Sendable (String) -> Void
    ) async throws -> HTTPResponsePayload
}

/// 为 HTTPTransportProtocol 提供流式请求默认回退扩展以保持既有 MockTransport 零破坏。
public extension HTTPTransportProtocol {
    /// 默认调用非流式 send 并在 2xx 响应时逐行派发响应文本至行回调。
    func sendStreaming(
        _ request: URLRequest,
        onLine: @escaping @Sendable (String) -> Void
    ) async throws -> HTTPResponsePayload {
        let response = try await send(request)
        let successRange = LLMConstants.httpSuccessMinStatus ... LLMConstants.httpSuccessMaxStatus
        guard successRange.contains(response.statusCode),
              let text = String(data: response.data, encoding: .utf8) else {
            return response
        }
        let segments = text.utf8.split(
            separator: LLMConstants.httpNewlineByte,
            omittingEmptySubsequences: false
        )
        let total = segments.count
        for (index, segment) in segments.enumerated() {
            if index == total - 1, segment.isEmpty {
                continue
            }
            let trimmed = segment.last == LLMConstants.httpCarriageReturnByte
                ? segment.dropLast()
                : segment
            onLine(String(decoding: trimmed, as: UTF8.self))
        }
        return response
    }
}

/// 基于 Foundation URLSession 实现的默认生产级异步 HTTP 传输器。
public struct URLSessionHTTPTransport: HTTPTransportProtocol {
    public static let defaultSession: URLSession = makeDefaultSession()

    private let session: URLSession

    /// 使用指定 URLSession 实例初始化生产 HTTP 传输器，默认复用支持长耗时请求的共享会话。
    public init(session: URLSession = URLSessionHTTPTransport.defaultSession) {
        self.session = session
    }

    /// 异步执行网络请求并将非 HTTP 响应转换为统一模型不可用错误。
    public func send(_ request: URLRequest) async throws -> HTTPResponsePayload {
        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw SmartDesktopError.llmUnavailable("Received non-HTTP response from model endpoint")
        }
        return HTTPResponsePayload(statusCode: httpResponse.statusCode, data: data)
    }

    /// 基于 URLSession 字节流实时按行读取 2xx 流式响应并在非 2xx 时收集完整错误响应体返回。
    public func sendStreaming(
        _ request: URLRequest,
        onLine: @escaping @Sendable (String) -> Void
    ) async throws -> HTTPResponsePayload {
        let (bytes, response) = try await session.bytes(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw SmartDesktopError.llmUnavailable("Received non-HTTP response from model endpoint")
        }
        let successRange = LLMConstants.httpSuccessMinStatus ... LLMConstants.httpSuccessMaxStatus
        guard successRange.contains(httpResponse.statusCode) else {
            let errorData = try await collectAllBytes(from: bytes)
            return HTTPResponsePayload(statusCode: httpResponse.statusCode, data: errorData)
        }
        let fullData = try await streamLines(from: bytes, onLine: onLine)
        return HTTPResponsePayload(statusCode: httpResponse.statusCode, data: fullData)
    }

    /// 在内存上限内收集非 2xx HTTP 响应字节流以供上游解析错误详情。
    private func collectAllBytes(from bytes: URLSession.AsyncBytes) async throws -> Data {
        var collected = Data()
        for try await byte in bytes {
            if collected.count >= LLMConstants.maxHTTPErrorResponseBytes {
                break
            }
            collected.append(byte)
        }
        return collected
    }

    /// 在严格字节上限内逐字节累积响应体并按 LF 切分实时回调解码后的行文本，结束时冲刷尾行。
    private func streamLines(
        from bytes: URLSession.AsyncBytes,
        onLine: @Sendable (String) -> Void
    ) async throws -> Data {
        var fullData = Data()
        var lineBuffer = Data()
        for try await byte in bytes {
            guard fullData.count < LLMConstants.maxHTTPStreamResponseBytes else {
                throw SmartDesktopError.llmUnavailable("Streaming HTTP response exceeded maximum size limit")
            }
            fullData.append(byte)
            if byte == LLMConstants.httpNewlineByte {
                emitDecodedHTTPLine(lineBuffer, onLine: onLine)
                lineBuffer.removeAll(keepingCapacity: true)
            } else {
                guard lineBuffer.count < LLMConstants.maxHTTPStreamLineBytes else {
                    throw SmartDesktopError.llmUnavailable("Streaming HTTP line exceeded maximum size limit")
                }
                lineBuffer.append(byte)
            }
        }
        if !lineBuffer.isEmpty {
            emitDecodedHTTPLine(lineBuffer, onLine: onLine)
        }
        return fullData
    }

    /// 剥离行尾回车字节后按 UTF-8 容错解码并派发给流式行处理器。
    private func emitDecodedHTTPLine(_ raw: Data, onLine: @Sendable (String) -> Void) {
        let trimmed = raw.last == LLMConstants.httpCarriageReturnByte ? raw.dropLast() : raw
        onLine(String(decoding: trimmed, as: UTF8.self))
    }

    /// 创建支持长耗时无硬限 HTTP 请求的默认生产级 URLSession 实例。
    private static func makeDefaultSession() -> URLSession {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = LLMConstants.unlimitedHTTPTimeoutSeconds
        return URLSession(configuration: config)
    }
}

/// 针对 macOS .app 最小 PATH 独立探测订阅 CLI 二进制路径并构造子进程环境的定位器。
public struct CLIBinaryLocator: Sendable {
    private let homeDirectoryPath: String
    private let isExecutable: @Sendable (String) -> Bool

    /// 使用用户主目录路径与可执行判定闭包初始化 CLI 二进制探测定位器。
    public init(
        homeDirectoryPath: String = FileManager.default.homeDirectoryForCurrentUser.path,
        isExecutable: @escaping @Sendable (String) -> Bool = { FileManager.default.isExecutableFile(atPath: $0) }
    ) {
        self.homeDirectoryPath = homeDirectoryPath
        self.isExecutable = isExecutable
    }

    /// 按自定义路径、~/.local/bin、/opt/homebrew/bin 与 /usr/local/bin 顺位查找可执行文件。
    public func locate(binaryName: String, customPath: String? = nil) -> String? {
        if let customPath {
            let trimmed = customPath.trimmingCharacters(in: .whitespacesAndNewlines)
            let expanded = WallpaperImageGenSupport.expandTildePathString(trimmed, homeDirectoryPath: homeDirectoryPath)
            if !expanded.isEmpty, isExecutable(expanded) {
                return expanded
            }
        }
        let localBin = URL(fileURLWithPath: homeDirectoryPath, isDirectory: true)
            .appendingPathComponent(LLMConstants.cliSearchRelativeLocalBin, isDirectory: true)
            .appendingPathComponent(binaryName)
            .path
        if isExecutable(localBin) {
            return localBin
        }
        for directory in LLMConstants.cliSearchAbsoluteDirs {
            let candidate = "\(directory)/\(binaryName)"
            if isExecutable(candidate) {
                return candidate
            }
        }
        return nil
    }

    /// 构造注入 ~/.local/bin、/opt/homebrew/bin 与 /usr/local/bin 的子进程最小运行环境。
    public func makeChildEnvironment(base: [String: String] = ProcessInfo.processInfo.environment) -> [String: String] {
        var env = base
        let localBin = URL(fileURLWithPath: homeDirectoryPath, isDirectory: true)
            .appendingPathComponent(LLMConstants.cliSearchRelativeLocalBin, isDirectory: true)
            .path
        let requiredDirs = [localBin] + LLMConstants.cliSearchAbsoluteDirs
        let existingParts = (env[LLMConstants.pathEnvironmentKey] ?? "")
            .split(separator: Character(LLMConstants.pathSeparator))
            .map(String.init)
        var merged: [String] = []
        for entry in requiredDirs + existingParts where !entry.isEmpty && !merged.contains(entry) {
            merged.append(entry)
        }
        env[LLMConstants.pathEnvironmentKey] = merged.joined(separator: LLMConstants.pathSeparator)
        return env
    }
}

/// 提供跨通道复用的响应围栏剥离与耗时毫秒换算辅助函数。
enum LLMProviderSupport {
    /// 剥离模型可能包裹在 JSON 外的 Markdown 代码围栏并返回修剪后的净文本。
    static func stripCodeFences(from raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix(LLMConstants.codeFencePrefix) else {
            return trimmed
        }
        var lines = trimmed.components(separatedBy: .newlines)
        guard !lines.isEmpty else {
            return trimmed
        }
        lines.removeFirst()
        if let last = lines.last, last.trimmingCharacters(in: .whitespaces).hasPrefix(LLMConstants.codeFencePrefix) {
            lines.removeLast()
        }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 剥离可选 Markdown 代码围栏并提取最外层 JSON 对象片段。
    static func extractJSONObject(from raw: String) -> String {
        let cleaned = stripCodeFences(from: raw)
        if let start = cleaned.firstIndex(of: "{"),
           let end = cleaned.lastIndex(of: "}"),
           start <= end {
            return String(cleaned[start ... end])
        }
        return cleaned
    }

    /// 计算起始时间与结束时间之间的非负毫秒耗时整数。
    static func elapsedMilliseconds(since startMs: Int64, nowMs: Int64) -> Int {
        Int(max(0, nowMs - startMs))
    }

    /// 将请求附带的全部多模态图像写入隔离临时目录并返回按序排列的磁盘文件地址。
    static func writeAttachments(_ attachments: [LLMImageAttachment], in tempDir: URL) throws -> [URL] {
        var urls: [URL] = []
        for (index, attachment) in attachments.enumerated() {
            let safeName = sanitizedAttachmentFilename(attachment.filename, index: index)
            let fileURL = tempDir.appendingPathComponent(safeName)
            try attachment.data.write(to: fileURL, options: .atomic)
            urls.append(fileURL)
        }
        return urls
    }

    /// 清洗附件文件名防止路径穿越，空名或非法名回退至标准预览文件名。
    private static func sanitizedAttachmentFilename(_ raw: String, index: Int) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lastSegment = trimmed
            .split(omittingEmptySubsequences: false) { LLMConstants.attachmentPathSeparators.contains($0) }
            .last
            .map(String.init)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !lastSegment.isEmpty,
              !LLMConstants.attachmentForbiddenNames.contains(lastSegment) else {
            return "\(LLMConstants.visualPreviewFilePrefix)\(index).\(LLMConstants.visualPreviewFileExtension)"
        }
        return lastSegment
    }
}
