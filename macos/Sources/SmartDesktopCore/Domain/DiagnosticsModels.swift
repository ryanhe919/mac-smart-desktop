// 定义开发者诊断面板与脱敏排查摘要使用的采集器、通信、模型路由与排版决策数据模型。
import Foundation

/// 标识单个本地感知采集器当前的诊断运行状态。
public enum CollectorHealthStatus: String, Codable, Sendable, Equatable {
    case running
    case paused
    case disabled
    case error
}

/// 封装单个本地感知采集器的启用状态、最近刷新时间、条数与错误诊断快照。
public struct CollectorHealthSnapshot: Codable, Sendable, Equatable, Identifiable {
    public let collectorId: String
    public let enabled: Bool
    public let status: CollectorHealthStatus
    public let lastRefreshMs: Int64?
    public let itemCount: Int
    public let lastError: String?

    /// 返回用于列表展示的稳定采集器唯一标识。
    public var id: String {
        collectorId
    }

    /// 使用采集器标识、运行状态、刷新时间、条目计数与可选错误初始化健康快照。
    public init(
        collectorId: String,
        enabled: Bool,
        status: CollectorHealthStatus,
        lastRefreshMs: Int64?,
        itemCount: Int,
        lastError: String? = nil
    ) {
        self.collectorId = collectorId
        self.enabled = enabled
        self.status = status
        self.lastRefreshMs = lastRefreshMs
        self.itemCount = itemCount
        self.lastError = lastError
    }
}

/// 标识单条跨端 Bridge 通信记录的收发方向。
public enum BridgeDirection: String, Codable, Sendable, Equatable {
    case incoming = "in"
    case outgoing = "out"
}

/// 封装不含任何敏感正文或密钥的单条脱敏 Bridge 通信诊断记录。
public struct BridgeMessageLogEntry: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let direction: BridgeDirection
    public let kind: String
    public let name: String
    public let ok: Bool
    public let durationMs: Int?
    public let timestampMs: Int64

    /// 使用收发方向、封包类型、方法或主题名、结果状态、可选耗时与时间戳初始化记录。
    public init(
        id: UUID = UUID(),
        direction: BridgeDirection,
        kind: String,
        name: String,
        ok: Bool,
        durationMs: Int? = nil,
        timestampMs: Int64
    ) {
        self.id = id
        self.direction = direction
        self.kind = kind
        self.name = name
        self.ok = ok
        self.durationMs = durationMs
        self.timestampMs = timestampMs
    }
}

/// 封装单次大模型网关路由命中、降级切换与耗时的脱敏诊断记录。
public struct LLMRoutingLogEntry: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let taskKind: String
    public let providerId: String
    public let model: String
    public let succeeded: Bool
    public let durationMs: Int
    public let usedFallback: Bool
    public let errorCode: String?
    public let timestampMs: Int64

    /// 使用任务类型、提供者、模型名、成功标记、耗时、降级标记与可选错误码初始化记录。
    public init(
        id: UUID = UUID(),
        taskKind: String,
        providerId: String,
        model: String,
        succeeded: Bool,
        durationMs: Int,
        usedFallback: Bool,
        errorCode: String? = nil,
        timestampMs: Int64
    ) {
        self.id = id
        self.taskKind = taskKind
        self.providerId = providerId
        self.model = model
        self.succeeded = succeeded
        self.durationMs = durationMs
        self.usedFallback = usedFallback
        self.errorCode = errorCode
        self.timestampMs = timestampMs
    }
}

/// 封装单次自动规划或排版求解器执行结果的结构化诊断记录。
public struct LayoutDecisionLogEntry: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let trigger: String
    public let activeCount: Int
    public let archivedCount: Int
    public let lockedCount: Int
    public let summary: String
    public let timestampMs: Int64

    /// 使用触发原因、活跃与归档及锁定计数、决策摘要和时间戳初始化排版决策记录。
    public init(
        id: UUID = UUID(),
        trigger: String,
        activeCount: Int,
        archivedCount: Int,
        lockedCount: Int,
        summary: String,
        timestampMs: Int64
    ) {
        self.id = id
        self.trigger = trigger
        self.activeCount = activeCount
        self.archivedCount = archivedCount
        self.lockedCount = lockedCount
        self.summary = summary
        self.timestampMs = timestampMs
    }
}

/// 封装单次 AI 布局或组件可视化审校闭环产出的脱敏评分与通道诊断记录。
public struct VisualReviewLogEntry: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let target: String
    public let rounds: Int
    public let overallScore: Int
    public let geometryScore: Int
    public let visionScore: Int?
    public let passed: Bool
    public let providerUsed: String
    public let summary: String
    public let timestampMs: Int64

    /// 使用审校目标、迭代轮次、综合与分项得分、通过状态、通道、摘要与时间戳初始化记录。
    public init(
        id: UUID = UUID(),
        target: String,
        rounds: Int,
        overallScore: Int,
        geometryScore: Int,
        visionScore: Int?,
        passed: Bool,
        providerUsed: String,
        summary: String,
        timestampMs: Int64
    ) {
        self.id = id
        self.target = target
        self.rounds = rounds
        self.overallScore = overallScore
        self.geometryScore = geometryScore
        self.visionScore = visionScore
        self.passed = passed
        self.providerUsed = providerUsed
        self.summary = summary
        self.timestampMs = timestampMs
    }
}

/// 聚合六类只读诊断快照供原生诊断面板与脱敏排查摘要导出复用。
public struct DiagnosticsSnapshot: Codable, Sendable, Equatable {
    public let collectors: [CollectorHealthSnapshot]
    public let bridgeMessages: [BridgeMessageLogEntry]
    public let llmRoutes: [LLMRoutingLogEntry]
    public let layoutDecisions: [LayoutDecisionLogEntry]
    public let visualReviews: [VisualReviewLogEntry]
    public let runtimeLogs: [AppLogEntry]

    /// 返回全部记录均为空的初始诊断快照。
    public static let empty = DiagnosticsSnapshot(
        collectors: [],
        bridgeMessages: [],
        llmRoutes: [],
        layoutDecisions: [],
        visualReviews: [],
        runtimeLogs: []
    )

    /// 使用采集器健康、通信日志、模型路由、排版决策、可视化审校与运行日志列表初始化诊断快照。
    public init(
        collectors: [CollectorHealthSnapshot],
        bridgeMessages: [BridgeMessageLogEntry],
        llmRoutes: [LLMRoutingLogEntry],
        layoutDecisions: [LayoutDecisionLogEntry],
        visualReviews: [VisualReviewLogEntry] = [],
        runtimeLogs: [AppLogEntry] = []
    ) {
        self.collectors = collectors
        self.bridgeMessages = bridgeMessages
        self.llmRoutes = llmRoutes
        self.layoutDecisions = layoutDecisions
        self.visualReviews = visualReviews
        self.runtimeLogs = runtimeLogs
    }
}
