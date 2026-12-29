// 定义收件箱、浏览器标签、系统时间信号与全量信号映射及增量更新模型。
import Foundation

/// 表示临时收件浮岛中的单条下载或截图文件信号。
public struct InboxSignalItem: Codable, Sendable, Equatable {
    public let id: String
    public let name: String
    public let path: String
    public let kind: InboxItemKind
    public let sizeBytes: Int64
    public let fileExtension: String
    public let thumbnailUrl: String?
    public let addedAt: Int64

    /// 使用文件元信息与新增时间初始化收件箱条目。
    public init(
        id: String,
        name: String,
        path: String,
        kind: InboxItemKind,
        sizeBytes: Int64,
        fileExtension: String,
        thumbnailUrl: String?,
        addedAt: Int64
    ) {
        self.id = id
        self.name = name
        self.path = path
        self.kind = kind
        self.sizeBytes = sizeBytes
        self.fileExtension = fileExtension
        self.thumbnailUrl = thumbnailUrl
        self.addedAt = addedAt
    }

    /// 将收件条目编码为显式保留必填可空键的 JSON 对象。
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(path, forKey: .path)
        try container.encode(kind, forKey: .kind)
        try container.encode(sizeBytes, forKey: .sizeBytes)
        try container.encode(fileExtension, forKey: .fileExtension)
        try container.encode(thumbnailUrl, forKey: .thumbnailUrl)
        try container.encode(addedAt, forKey: .addedAt)
    }
}

/// 表示近期下载与截图文件列表及更新时间的信号负载。
public struct InboxRecentData: Codable, Sendable, Equatable {
    public let items: [InboxSignalItem]
    public let updatedAt: Int64

    /// 使用收件条目数组与更新毫秒时间戳初始化近期收件箱信号。
    public init(items: [InboxSignalItem], updatedAt: Int64) {
        self.items = items
        self.updatedAt = updatedAt
    }
}

/// 表示近期浏览的单个浏览器标签页信号条目。
public struct ChromeTabSignalItem: Codable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let url: String
    public let domain: String
    public let projectId: String?
    public let lastVisitedAt: Int64

    /// 使用标签页标题、地址、域名与访问时间初始化浏览器标签信号。
    public init(
        id: String,
        title: String,
        url: String,
        domain: String,
        projectId: String?,
        lastVisitedAt: Int64
    ) {
        self.id = id
        self.title = title
        self.url = url
        self.domain = domain
        self.projectId = projectId
        self.lastVisitedAt = lastVisitedAt
    }

    /// 将浏览器标签信号编码为显式保留必填可空键的 JSON 对象。
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(url, forKey: .url)
        try container.encode(domain, forKey: .domain)
        try container.encode(projectId, forKey: .projectId)
        try container.encode(lastVisitedAt, forKey: .lastVisitedAt)
    }
}

/// 表示近期浏览器标签列表及更新时间的信号负载。
public struct ChromeRecentData: Codable, Sendable, Equatable {
    public let items: [ChromeTabSignalItem]
    public let updatedAt: Int64

    /// 使用标签列表与更新毫秒时间戳初始化近期浏览器信号。
    public init(items: [ChromeTabSignalItem], updatedAt: Int64) {
        self.items = items
        self.updatedAt = updatedAt
    }
}

/// 表示包含毫秒时间戳、时区与日期字符串的系统时间信号负载。
public struct SystemTimeData: Codable, Sendable, Equatable {
    public let now: Int64
    public let timezone: String
    public let isoDate: String

    /// 使用当前毫秒时间戳、时区标识与 ISO 日期初始化系统时间信号。
    public init(now: Int64, timezone: String, isoDate: String) {
        self.now = now
        self.timezone = timezone
        self.isoDate = isoDate
    }
}

/// 聚合六类标准只读信号主题的全量快照映射结构。
public struct SignalsMap: Codable, Sendable, Equatable {
    public var projectsRecent: ProjectsRecentData
    public var portsListening: PortsListeningData
    public var contextBrief: ContextBriefData
    public var inboxRecent: InboxRecentData
    public var chromeRecent: ChromeRecentData
    public var systemTime: SystemTimeData

    /// 使用全部六类信号负载初始化全量信号映射表。
    public init(
        projectsRecent: ProjectsRecentData,
        portsListening: PortsListeningData,
        contextBrief: ContextBriefData,
        inboxRecent: InboxRecentData,
        chromeRecent: ChromeRecentData,
        systemTime: SystemTimeData
    ) {
        self.projectsRecent = projectsRecent
        self.portsListening = portsListening
        self.contextBrief = contextBrief
        self.inboxRecent = inboxRecent
        self.chromeRecent = chromeRecent
        self.systemTime = systemTime
    }

    /// 将 Swift 属性键直接映射为 SignalTopic 原始点分字符串键名。
    private enum CodingKeys: String, CodingKey {
        case projectsRecent = "projects.recent"
        case portsListening = "ports.listening"
        case contextBrief = "context.brief"
        case inboxRecent = "inbox.recent"
        case chromeRecent = "chrome.recent"
        case systemTime = "system.time"
    }
}

/// 表示由原生侧增量推送给画布的强类型单主题信号更新负载。
public enum SignalUpdatedPayload: Codable, Sendable, Equatable {
    case projectsRecent(ProjectsRecentData)
    case portsListening(PortsListeningData)
    case contextBrief(ContextBriefData)
    case inboxRecent(InboxRecentData)
    case chromeRecent(ChromeRecentData)
    case systemTime(SystemTimeData)

    /// 返回当前增量更新负载对应的标准信号主题。
    public var topic: SignalTopic {
        switch self {
        case .projectsRecent:
            .projectsRecent
        case .portsListening:
            .portsListening
        case .contextBrief:
            .contextBrief
        case .inboxRecent:
            .inboxRecent
        case .chromeRecent:
            .chromeRecent
        case .systemTime:
            .systemTime
        }
    }

    /// 按信号主题判别键解码对应主题的增量信号负载。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let topic = try container.decode(SignalTopic.self, forKey: .signal)
        switch topic {
        case .projectsRecent:
            self = try .projectsRecent(container.decode(ProjectsRecentData.self, forKey: .data))
        case .portsListening:
            self = try .portsListening(container.decode(PortsListeningData.self, forKey: .data))
        case .contextBrief:
            self = try .contextBrief(container.decode(ContextBriefData.self, forKey: .data))
        case .inboxRecent:
            self = try .inboxRecent(container.decode(InboxRecentData.self, forKey: .data))
        case .chromeRecent:
            self = try .chromeRecent(container.decode(ChromeRecentData.self, forKey: .data))
        case .systemTime:
            self = try .systemTime(container.decode(SystemTimeData.self, forKey: .data))
        }
    }

    /// 将增量信号负载编码为包含 signal 与 data 字段的 JSON 对象。
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(topic, forKey: .signal)
        switch self {
        case let .projectsRecent(data):
            try container.encode(data, forKey: .data)
        case let .portsListening(data):
            try container.encode(data, forKey: .data)
        case let .contextBrief(data):
            try container.encode(data, forKey: .data)
        case let .inboxRecent(data):
            try container.encode(data, forKey: .data)
        case let .chromeRecent(data):
            try container.encode(data, forKey: .data)
        case let .systemTime(data):
            try container.encode(data, forKey: .data)
        }
    }

    /// 定义增量信号更新负载的 JSON 编解码字段键名。
    private enum CodingKeys: String, CodingKey {
        case signal
        case data
    }
}
