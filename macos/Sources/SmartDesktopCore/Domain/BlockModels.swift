// 定义通用声明式积木树 Schema 组件的数据契约模型。
import Foundation

/// 标识声明式组件通用的语义色彩倾向。
public enum SemanticTone: String, Codable, Sendable, CaseIterable, Equatable {
    case neutral = "neutral"
    case accent = "accent"
    case success = "success"
    case warning = "warning"
    case danger = "danger"
}

/// 标识堆叠容器积木的主轴排列方向。
public enum BlockStackDirection: String, Codable, Sendable, Equatable {
    case vertical = "vertical"
    case horizontal = "horizontal"
}

/// 标识堆叠容器积木内部元素间距档位。
public enum BlockGap: String, Codable, Sendable, Equatable {
    case xs = "xs"
    case sm = "sm"
    case md = "md"
}

/// 标识按钮行积木中单个按钮的视觉层级样式。
public enum BlockButtonVariant: String, Codable, Sendable, Equatable {
    case primary = "primary"
    case secondary = "secondary"
    case ghost = "ghost"
}

/// 标识声明式积木节点的可编码类型判别值。
public enum BlockNodeType: String, Codable, Sendable, Equatable {
    case stack = "stack"
    case header = "header"
    case metric = "metric"
    case list = "list"
    case badge = "badge"
    case progress = "progress"
    case buttonRow = "button_row"
    case markdown = "markdown"
}

/// 表示纵向或横向组合子积木的布局容器节点。
public struct StackBlock: Codable, Sendable, Equatable {
    public let type: BlockNodeType
    public let direction: BlockStackDirection
    public let gap: BlockGap?
    public let children: [BlockNode]

    /// 使用排列方向、间距档位与子节点数组初始化堆叠积木。
    public init(direction: BlockStackDirection, gap: BlockGap? = nil, children: [BlockNode]) {
        type = .stack
        self.direction = direction
        self.gap = gap
        self.children = children
    }
}

/// 表示卡片标题与可选副标题、图标的头部积木节点。
public struct HeaderBlock: Codable, Sendable, Equatable {
    public let type: BlockNodeType
    public let title: String
    public let subtitle: String?
    public let icon: String?

    /// 使用标题、可选副标题与图标标识初始化头部积木。
    public init(title: String, subtitle: String? = nil, icon: String? = nil) {
        type = .header
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
    }
}

/// 表示单一核心指标数值与单位的展示积木节点。
public struct MetricBlock: Codable, Sendable, Equatable {
    public let type: BlockNodeType
    public let label: String
    public let value: String
    public let unit: String?
    public let tone: SemanticTone?

    /// 使用标签、数值、可选单位与语义色初始化指标积木。
    public init(label: String, value: String, unit: String? = nil, tone: SemanticTone? = nil) {
        type = .metric
        self.label = label
        self.value = value
        self.unit = unit
        self.tone = tone
    }
}

/// 表示列表积木中的单条结构化条目。
public struct BlockListItem: Codable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let subtitle: String?
    public let badge: String?
    public let badgeTone: SemanticTone?
    public let action: SafeAction?

    /// 使用标识、标题与可选辅助信息初始化列表条目。
    public init(
        id: String,
        title: String,
        subtitle: String? = nil,
        badge: String? = nil,
        badgeTone: SemanticTone? = nil,
        action: SafeAction? = nil
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.badge = badge
        self.badgeTone = badgeTone
        self.action = action
    }
}

/// 表示可带空态提示与动作触发的列表积木节点。
public struct ListBlock: Codable, Sendable, Equatable {
    public let type: BlockNodeType
    public let emptyText: String?
    public let maxItems: Int?
    public let items: [BlockListItem]

    /// 使用条目数组与可选空态和条数上限初始化列表积木。
    public init(emptyText: String? = nil, maxItems: Int? = nil, items: [BlockListItem]) {
        type = .list
        self.emptyText = emptyText
        self.maxItems = maxItems
        self.items = items
    }
}

/// 表示短文本语义状态标签积木节点。
public struct BadgeBlock: Codable, Sendable, Equatable {
    public let type: BlockNodeType
    public let text: String
    public let tone: SemanticTone?

    /// 使用标签文本与可选语义色初始化徽章积木。
    public init(text: String, tone: SemanticTone? = nil) {
        type = .badge
        self.text = text
        self.tone = tone
    }
}

/// 表示数值进度条积木节点。
public struct ProgressBlock: Codable, Sendable, Equatable {
    public let type: BlockNodeType
    public let label: String?
    public let value: Double
    public let max: Double?
    public let tone: SemanticTone?

    /// 使用进度值与可选标签、最大值和语义色初始化进度积木。
    public init(label: String? = nil, value: Double, max: Double? = nil, tone: SemanticTone? = nil) {
        type = .progress
        self.label = label
        self.value = value
        self.max = max
        self.tone = tone
    }
}

/// 表示按钮行积木中的单个动作按钮定义。
public struct BlockButton: Codable, Sendable, Equatable {
    public let label: String
    public let icon: String?
    public let variant: BlockButtonVariant?
    public let action: SafeAction

    /// 使用文案、可选图标样式与安全动作初始化积木按钮。
    public init(label: String, icon: String? = nil, variant: BlockButtonVariant? = nil, action: SafeAction) {
        self.label = label
        self.icon = icon
        self.variant = variant
        self.action = action
    }
}

/// 表示水平排列操作按钮的按钮行积木节点。
public struct ButtonRowBlock: Codable, Sendable, Equatable {
    public let type: BlockNodeType
    public let buttons: [BlockButton]

    /// 使用按钮定义数组初始化按钮行积木。
    public init(buttons: [BlockButton]) {
        type = .buttonRow
        self.buttons = buttons
    }
}

/// 表示展示轻量富文本内容的 Markdown 积木节点。
public struct MarkdownBlock: Codable, Sendable, Equatable {
    public let type: BlockNodeType
    public let content: String

    /// 使用 Markdown 文本内容初始化富文本积木。
    public init(content: String) {
        type = .markdown
        self.content = content
    }
}

/// 表示可递归组合的声明式积木树节点联合类型。
public enum BlockNode: Codable, Sendable, Equatable {
    case stack(StackBlock)
    case header(HeaderBlock)
    case metric(MetricBlock)
    case list(ListBlock)
    case badge(BadgeBlock)
    case progress(ProgressBlock)
    case buttonRow(ButtonRowBlock)
    case markdown(MarkdownBlock)

    /// 按节点类型判别字段解码对应的具体积木节点。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let blockType = try container.decode(BlockNodeType.self, forKey: .type)
        switch blockType {
        case .stack:
            self = .stack(try StackBlock(from: decoder))
        case .header:
            self = .header(try HeaderBlock(from: decoder))
        case .metric:
            self = .metric(try MetricBlock(from: decoder))
        case .list:
            self = .list(try ListBlock(from: decoder))
        case .badge:
            self = .badge(try BadgeBlock(from: decoder))
        case .progress:
            self = .progress(try ProgressBlock(from: decoder))
        case .buttonRow:
            self = .buttonRow(try ButtonRowBlock(from: decoder))
        case .markdown:
            self = .markdown(try MarkdownBlock(from: decoder))
        }
    }

    /// 将当前积木节点委托给对应具体类型进行编码。
    public func encode(to encoder: Encoder) throws {
        switch self {
        case let .stack(block):
            try block.encode(to: encoder)
        case let .header(block):
            try block.encode(to: encoder)
        case let .metric(block):
            try block.encode(to: encoder)
        case let .list(block):
            try block.encode(to: encoder)
        case let .badge(block):
            try block.encode(to: encoder)
        case let .progress(block):
            try block.encode(to: encoder)
        case let .buttonRow(block):
            try block.encode(to: encoder)
        case let .markdown(block):
            try block.encode(to: encoder)
        }
    }

    /// 定义用于读取积木节点类型判别字段的键名。
    private enum CodingKeys: String, CodingKey {
        case type
    }
}
