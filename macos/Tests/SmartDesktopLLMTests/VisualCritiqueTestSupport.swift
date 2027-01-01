// 提供多模态通道、离屏视觉审校与 AI 布局闭环测试共用的线程安全测试桩与辅助构造器。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM

/// 记录单次多模态 CLI 子进程调用参数、超时入参与运行期临时目录状态的快照。
struct CapturedMultimodalCall: Sendable {
    let arguments: [String]
    let workingDirectory: URL?
    let imageFilesDuringRun: [String]
    let timeoutSeconds: TimeInterval
}

/// 替代系统子进程并观测临时目录附件生成及输出文件写入的测试桩。
final class MultimodalProcessRunner: ProcessRunnerProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [CapturedMultimodalCall] = []
    private let handler: @Sendable ([String], URL?) throws -> ProcessOutput

    /// 使用可定制子进程行为的处理闭包初始化测试桩。
    init(handler: @escaping @Sendable ([String], URL?) throws -> ProcessOutput) {
        self.handler = handler
    }

    /// 转发四参数接口至完整子进程执行方法。
    func run(
        executablePath: String,
        arguments: [String],
        currentDirectoryURL: URL?,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput {
        try await run(
            executablePath: executablePath,
            arguments: arguments,
            workingDirectory: currentDirectoryURL,
            stdinData: nil,
            environment: nil,
            timeoutSeconds: timeoutSeconds
        )
    }

    /// 记录入参与运行期临时目录内 PNG 文件列表后执行测试桩处理闭包。
    func run(
        executablePath: String,
        arguments: [String],
        workingDirectory: URL?,
        stdinData: Data?,
        environment: [String: String]?,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput {
        let entries = workingDirectory.flatMap { try? FileManager.default.contentsOfDirectory(atPath: $0.path) } ?? []
        let pngs = entries.filter { $0.hasSuffix(".\(LLMConstants.visualPreviewFileExtension)") }
        lock.withLock {
            recorded.append(
                CapturedMultimodalCall(
                    arguments: arguments,
                    workingDirectory: workingDirectory,
                    imageFilesDuringRun: pngs,
                    timeoutSeconds: timeoutSeconds
                )
            )
        }
        return try handler(arguments, workingDirectory)
    }

    /// 返回迄今捕获的全部子进程调用记录。
    func calls() -> [CapturedMultimodalCall] {
        lock.withLock { recorded }
    }
}

/// 替代网络传输并捕获全部 HTTP 请求体的线程安全测试桩。
final class MultimodalHTTPTransport: HTTPTransportProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var captured: [URLRequest] = []
    private let handler: @Sendable (URLRequest) throws -> HTTPResponsePayload

    /// 使用响应构造闭包初始化 HTTP 测试桩。
    init(handler: @escaping @Sendable (URLRequest) throws -> HTTPResponsePayload) {
        self.handler = handler
    }

    /// 记录请求对象并返回测试桩模拟的 HTTP 响应载荷。
    func send(_ request: URLRequest) async throws -> HTTPResponsePayload {
        lock.withLock { captured.append(request) }
        return try handler(request)
    }

    /// 返回迄今捕获的全部 HTTP 请求对象。
    func requests() -> [URLRequest] {
        lock.withLock { captured }
    }
}

/// 在内存中提供模拟 Keychain 密钥读取的测试凭据库。
final class StaticCredentialStore: CredentialStoring, @unchecked Sendable {
    private let key: String?

    /// 使用可选模拟 API Key 初始化内存凭据库。
    init(key: String?) {
        self.key = key
    }

    /// 读取测试用 API Key。
    func loadAPIKey(for account: String) throws -> String? {
        key
    }

    /// 忽略测试用写入请求。
    func saveAPIKey(_ apiKey: String, for account: String) throws {}

    /// 忽略测试用删除请求。
    func deleteAPIKey(for account: String) throws {}
}

/// 按任务类型队列返回预设结果并记录全部请求的脚本化提供者桩。
final class TaskScriptedProvider: LLMProvider, @unchecked Sendable {
    let id: String
    let displayName: String

    private let lock = NSLock()
    private var queues: [LLMTaskKind: [Result<String, SmartDesktopError>]]
    private var captured: [LLMRequest] = []

    /// 使用通道标识与按任务分类的预设结果字典初始化提供者桩。
    init(id: String, queues: [LLMTaskKind: [Result<String, SmartDesktopError>]]) {
        self.id = id
        displayName = id
        self.queues = queues
    }

    /// 记录请求并按任务类型弹出下一条预设输出或抛出领域错误。
    func complete(_ request: LLMRequest) async throws -> LLMResponse {
        let outcome = lock.withLock { () -> Result<String, SmartDesktopError> in
            captured.append(request)
            var list = queues[request.taskKind] ?? []
            guard !list.isEmpty else {
                return .failure(.llmUnavailable("\(id) exhausted for \(request.taskKind.rawValue)"))
            }
            let first = list.removeFirst()
            queues[request.taskKind] = list
            return first
        }
        switch outcome {
        case let .success(content):
            return LLMResponse(
                providerId: id,
                modelName: "\(id)-vision",
                content: content,
                latencyMs: LLMTestConstants.scriptedLatencyMs
            )
        case let .failure(error):
            throw error
        }
    }

    /// 返回固定就绪的健康状态。
    func healthCheck() async -> ProviderHealth {
        ProviderHealth(id: id, displayName: displayName, status: .ready, detail: "ready")
    }

    /// 返回迄今捕获的全部推理请求列表。
    func requests() -> [LLMRequest] {
        lock.withLock { captured }
    }
}

/// 按调用次数依次返回预设离屏截图与 DOM 缺陷结果的测试验证器桩。
final class ScriptedVisualVerifier: VisualVerifying, @unchecked Sendable {
    private let lock = NSLock()
    private var results: [VisualCaptureResult]
    private let dynamicBuilder: (@Sendable (StateSnapshot, Int) -> VisualCaptureResult)?
    private var snapshots: [StateSnapshot] = []

    /// 使用按序消费的离屏捕获结果数组初始化测试验证器。
    init(results: [VisualCaptureResult]) {
        self.results = results
        dynamicBuilder = nil
    }

    /// 使用按当前快照与调用序号动态产出结果的闭包初始化测试验证器。
    init(builder: @escaping @Sendable (StateSnapshot, Int) -> VisualCaptureResult) {
        results = []
        dynamicBuilder = builder
    }

    /// 记录待审校快照并弹出下一条模拟捕获结果。
    func verify(snapshot: StateSnapshot) async -> VisualCaptureResult {
        let (callIndex, scripted) = lock.withLock { () -> (Int, VisualCaptureResult?) in
            let index = snapshots.count
            snapshots.append(snapshot)
            if dynamicBuilder != nil {
                return (index, nil)
            }
            guard !results.isEmpty else {
                return (index, .unavailable)
            }
            return (index, results.count == 1 ? results[0] : results.removeFirst())
        }
        if let dynamicBuilder {
            return dynamicBuilder(snapshot, callIndex)
        }
        return scripted ?? .unavailable
    }

    /// 返回迄今接收到的离屏审校快照次数。
    func callCount() -> Int {
        lock.withLock { snapshots.count }
    }
}

/// 收集规划器实时广播状态的轻量主线程记录器。
@MainActor
final class ReviewStatusCollector {
    private(set) var events: [PlannerStatusPayload] = []

    /// 追加单条规划器阶段状态载荷。
    func append(_ status: PlannerStatusPayload) {
        events.append(status)
    }
}

/// 每次读取当前时间固定递增步长秒数以确定性模拟超时熔断的测试时钟。
final class IncrementingTestClock: ClockProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private let startSeconds: TimeInterval
    private let stepSeconds: TimeInterval
    private var tickCount = 0

    /// 使用起始秒数与单次采样递增值初始化步进测试时钟。
    init(startSeconds: TimeInterval, stepSeconds: TimeInterval) {
        self.startSeconds = startSeconds
        self.stepSeconds = stepSeconds
    }

    /// 返回当前递进时刻并推进内部采样计数。
    func now() -> Date {
        let current = lock.withLock { () -> TimeInterval in
            let value = startSeconds + TimeInterval(tickCount) * stepSeconds
            tickCount += 1
            return value
        }
        return Date(timeIntervalSince1970: current)
    }
}

/// 支持按测试步骤手动推进时间以精确验证软硬耗时预算守卫的线程安全可变测试时钟。
final class MutableTestClock: ClockProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var currentSeconds: TimeInterval

    /// 使用初始 Unix 秒级时间戳初始化可变测试时钟。
    init(initialSeconds: TimeInterval = LLMTestConstants.fixedStartEpochSeconds) {
        currentSeconds = initialSeconds
    }

    /// 返回当前可变时钟指向的日期实例。
    func now() -> Date {
        Date(timeIntervalSince1970: lock.withLock { currentSeconds })
    }

    /// 按指定秒数向前推进当前测试时钟读数。
    func advance(by seconds: TimeInterval) {
        lock.withLock { currentSeconds += seconds }
    }
}

/// 完整记录每次离屏审校入参快照与目标组件标识并支持动态返回结果的测试验证器桩。
final class InspectingVisualVerifier: VisualVerifying, @unchecked Sendable {
    private let lock = NSLock()
    private var recordedSnapshots: [StateSnapshot] = []
    private var recordedTargets: [String?] = []
    private let builder: @Sendable (StateSnapshot, String?, Int) -> VisualCaptureResult

    /// 使用按快照、目标组件标识与调用序号产出捕获结果的闭包初始化验证器桩。
    init(builder: @escaping @Sendable (StateSnapshot, String?, Int) -> VisualCaptureResult) {
        self.builder = builder
    }

    /// 转发整桌离屏审校调用至带可选目标组件标识的统一方法。
    func verify(snapshot: StateSnapshot) async -> VisualCaptureResult {
        await verify(snapshot: snapshot, targetWidgetId: nil)
    }

    /// 记录入参快照与目标组件标识并执行预设闭包返回模拟捕获结果。
    func verify(snapshot: StateSnapshot, targetWidgetId: String?) async -> VisualCaptureResult {
        let index = lock.withLock { () -> Int in
            let current = recordedSnapshots.count
            recordedSnapshots.append(snapshot)
            recordedTargets.append(targetWidgetId)
            return current
        }
        return builder(snapshot, targetWidgetId, index)
    }

    /// 返回迄今记录的全部离屏仿真桌面快照列表。
    func snapshots() -> [StateSnapshot] {
        lock.withLock { recordedSnapshots }
    }

    /// 返回迄今记录的全部目标组件标识调用序列。
    func targets() -> [String?] {
        lock.withLock { recordedTargets }
    }

    /// 返回迄今发生的离屏审校总调用次数。
    func callCount() -> Int {
        lock.withLock { recordedSnapshots.count }
    }
}

/// 构造仅路由至单一脚本化提供者的 cli_only 隔离测试网关。
func makeSingleCLIProviderGateway(_ provider: TaskScriptedProvider) -> LLMGateway {
    let unused = TaskScriptedProvider(id: LLMTestConstants.unusedProviderId, queues: [:])
    return LLMGateway(
        preferences: AIProviderPreferences(selectedProvider: .antigravity),
        antigravityProvider: provider,
        codexProvider: unused,
        localProvider: unused,
        geminiProvider: unused
    )
}

/// 基于当前权威快照构造单轮质量闭环测试工具执行上下文。
@MainActor
func makeQualityLoopTurnContext(
    store: DesktopStateService,
    turnId: String,
    turnDeadlineMs: Int64? = nil
) -> AgentTurnExecutionContext {
    let snapshot = store.currentSnapshot()
    let params = AssistantSendMessageParams(
        sessionId: LLMTestConstants.agentSessionPrimary,
        message: LLMTestConstants.qualityLoopPromptText
    )
    return AgentTurnExecutionContext(
        sessionId: LLMTestConstants.agentSessionPrimary,
        turnId: turnId,
        userMessage: LLMTestConstants.qualityLoopPromptText,
        lockedGuard: LockedWidgetGuard(initialSnapshot: snapshot, previousPending: nil, params: params),
        turnDeadlineMs: turnDeadlineMs
    )
}

/// 构造包含七张全锁活跃组件且总占地五十八格的错位存量桌面状态服务测试夹具。
@MainActor
func makeSevenLockedLegacyStateService() throws -> DesktopStateService {
    let database = try SQLiteDatabase.inMemory()
    let repo = WidgetRepository(database: database)
    let specs: [(String, GridRect, SchemaSpec)] = [
        ("w-leg-1", GridRect(x: 0, y: 0, w: 4, h: 3), .projectPods(ProjectPodsConfig(maxItems: 4, showGitDiff: true, showPorts: true, showITermBadge: true, actions: []))),
        ("w-leg-2", GridRect(x: 1, y: 3, w: 4, h: 2), .contextBrief(ContextBriefConfig(maxWorkstreams: 3, showRefreshButton: true))),
        ("w-leg-3", GridRect(x: 0, y: 5, w: 4, h: 2), .devPorts(DevPortsConfig(maxItems: 5, showFramework: true, showProjectLink: true, actions: []))),
        ("w-leg-4", GridRect(x: 8, y: 0, w: 4, h: 3), .devPorts(DevPortsConfig(maxItems: 5, showFramework: true, showProjectLink: true, actions: []))),
        ("w-leg-5", GridRect(x: 7, y: 3, w: 4, h: 2), .contextBrief(ContextBriefConfig(maxWorkstreams: 3, showRefreshButton: true))),
        ("w-leg-6", GridRect(x: 8, y: 5, w: 2, h: 2), .inboxDock(InboxDockConfig(maxItems: 4, kinds: [.download, .screenshot], showThumbnails: true, actions: []))),
        ("w-leg-7", GridRect(x: 10, y: 5, w: 2, h: 3), .quickNote(QuickNoteConfig(placeholder: "note", monospace: true, copyable: true))),
    ]
    let widgets = specs.map { id, rect, spec in
        WidgetInstance(
            id: id,
            title: id,
            source: .auto,
            status: .active,
            locked: true,
            sizeHint: LayoutSolver.inferredSizeHint(for: rect),
            grid: rect,
            priorityScore: LLMTestConstants.fullLockPriority,
            userPrompt: nil,
            capabilities: WidgetCapabilities(subscriptions: [], actions: [], storage: false),
            state: [:],
            version: LLMTestConstants.initialWidgetVersion,
            createdAt: LLMTestConstants.auditTimestampMs,
            updatedAt: LLMTestConstants.auditTimestampMs,
            lastInteractedAt: LLMTestConstants.auditTimestampMs,
            payload: .schema(spec)
        )
    }
    try repo.upsertBatch(widgets)
    guard let utc = TimeZone(identifier: LLMTestConstants.utcTimeZoneIdentifier) else {
        throw SmartDesktopError.internalError("Missing UTC timezone")
    }
    return try DesktopStateService(database: database, timeZoneProvider: { utc })
}
