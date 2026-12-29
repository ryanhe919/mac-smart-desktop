// 定义五类本地业务信号的数据项与集合负载契约模型。
import Foundation

/// 表示单个本地代码项目的 Git 状态、活跃热度与关联入口信号。
public struct ProjectSignalItem: Codable, Sendable, Equatable {
    public let id: String
    public let name: String
    public let rootPath: String
    public let gitBranch: String?
    public let dirtyCount: Int
    public let aheadCount: Int
    public let lastCommitMsg: String?
    public let lastCommitAt: Int64?
    public let lastActiveAt: Int64
    public let heatScore: Double
    public let activePorts: [Int]
    public let hasITermSession: Bool
    public let linkedUrls: [String]
    public let preferredIde: String?

    /// 使用项目完整感知属性初始化项目信号条目。
    public init(
        id: String,
        name: String,
        rootPath: String,
        gitBranch: String?,
        dirtyCount: Int,
        aheadCount: Int,
        lastCommitMsg: String?,
        lastCommitAt: Int64?,
        lastActiveAt: Int64,
        heatScore: Double,
        activePorts: [Int],
        hasITermSession: Bool,
        linkedUrls: [String],
        preferredIde: String?
    ) {
        self.id = id
        self.name = name
        self.rootPath = rootPath
        self.gitBranch = gitBranch
        self.dirtyCount = dirtyCount
        self.aheadCount = aheadCount
        self.lastCommitMsg = lastCommitMsg
        self.lastCommitAt = lastCommitAt
        self.lastActiveAt = lastActiveAt
        self.heatScore = heatScore
        self.activePorts = activePorts
        self.hasITermSession = hasITermSession
        self.linkedUrls = linkedUrls
        self.preferredIde = preferredIde
    }

    /// 将项目信号编码为显式保留必填可空键的 JSON 对象。
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(rootPath, forKey: .rootPath)
        try container.encode(gitBranch, forKey: .gitBranch)
        try container.encode(dirtyCount, forKey: .dirtyCount)
        try container.encode(aheadCount, forKey: .aheadCount)
        try container.encode(lastCommitMsg, forKey: .lastCommitMsg)
        try container.encode(lastCommitAt, forKey: .lastCommitAt)
        try container.encode(lastActiveAt, forKey: .lastActiveAt)
        try container.encode(heatScore, forKey: .heatScore)
        try container.encode(activePorts, forKey: .activePorts)
        try container.encode(hasITermSession, forKey: .hasITermSession)
        try container.encode(linkedUrls, forKey: .linkedUrls)
        try container.encode(preferredIde, forKey: .preferredIde)
    }
}

/// 表示近期活跃项目列表及最后更新时间的信号负载。
public struct ProjectsRecentData: Codable, Sendable, Equatable {
    public let items: [ProjectSignalItem]
    public let updatedAt: Int64

    /// 使用项目列表与更新毫秒时间戳初始化近期项目信号。
    public init(items: [ProjectSignalItem], updatedAt: Int64) {
        self.items = items
        self.updatedAt = updatedAt
    }
}

/// 表示本机正在监听的单个本地开发服务端口信号。
public struct DevPortSignalItem: Codable, Sendable, Equatable {
    public let port: Int
    public let pid: Int
    public let processName: String
    public let framework: String?
    public let url: String
    public let cwd: String?
    public let projectId: String?
    public let projectName: String?

    /// 使用端口、进程与关联项目信息初始化监听端口信号条目。
    public init(
        port: Int,
        pid: Int,
        processName: String,
        framework: String?,
        url: String,
        cwd: String?,
        projectId: String?,
        projectName: String?
    ) {
        self.port = port
        self.pid = pid
        self.processName = processName
        self.framework = framework
        self.url = url
        self.cwd = cwd
        self.projectId = projectId
        self.projectName = projectName
    }

    /// 将端口信号编码为显式保留必填可空键的 JSON 对象。
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(port, forKey: .port)
        try container.encode(pid, forKey: .pid)
        try container.encode(processName, forKey: .processName)
        try container.encode(framework, forKey: .framework)
        try container.encode(url, forKey: .url)
        try container.encode(cwd, forKey: .cwd)
        try container.encode(projectId, forKey: .projectId)
        try container.encode(projectName, forKey: .projectName)
    }
}

/// 表示本机监听开发服务端口列表与更新时间的信号负载。
public struct PortsListeningData: Codable, Sendable, Equatable {
    public let items: [DevPortSignalItem]
    public let updatedAt: Int64

    /// 使用端口列表与更新毫秒时间戳初始化监听端口信号。
    public init(items: [DevPortSignalItem], updatedAt: Int64) {
        self.items = items
        self.updatedAt = updatedAt
    }
}

/// 标识上下文简报的生成来源模式。
public enum ContextSourceMode: String, Codable, Sendable, Equatable {
    case rule = "rule"
    case localLLM = "local_llm"
    case cloudLLM = "cloud_llm"
}

/// 表示上下文简报中聚类出的单条工作主线条目。
public struct ContextWorkstreamItem: Codable, Sendable, Equatable {
    public let title: String
    public let detail: String
    public let projectId: String?
    public let filePath: String?

    /// 使用主线标题、摘要详情与关联项目或文件初始化工作流条目。
    public init(title: String, detail: String, projectId: String?, filePath: String?) {
        self.title = title
        self.detail = detail
        self.projectId = projectId
        self.filePath = filePath
    }

    /// 将工作主线条目编码为显式保留必填可空键的 JSON 对象。
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(title, forKey: .title)
        try container.encode(detail, forKey: .detail)
        try container.encode(projectId, forKey: .projectId)
        try container.encode(filePath, forKey: .filePath)
    }
}

/// 表示当前工作流上下文简报摘要与主线列表的信号负载。
public struct ContextBriefData: Codable, Sendable, Equatable {
    public let summary: String
    public let workstreams: [ContextWorkstreamItem]
    public let sourceMode: ContextSourceMode
    public let generatedAt: Int64

    /// 使用摘要文本、工作主线、生成来源与生成时间初始化上下文简报信号。
    public init(
        summary: String,
        workstreams: [ContextWorkstreamItem],
        sourceMode: ContextSourceMode,
        generatedAt: Int64
    ) {
        self.summary = summary
        self.workstreams = workstreams
        self.sourceMode = sourceMode
        self.generatedAt = generatedAt
    }
}
