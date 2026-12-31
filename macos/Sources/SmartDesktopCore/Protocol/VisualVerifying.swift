// 定义离屏渲染真图捕获、DOM 体检缺陷与多模态可视化审校领域协议及数据模型。
import Foundation

/// 标识离屏 DOM 视觉体检能够发现的五类硬缺陷类型。
public enum DOMVisualIssueKind: String, Codable, Sendable, Equatable {
    case overflowClipping = "overflow_clipping"
    case blankRender = "blank_render"
    case domOverlap = "dom_overlap"
    case outOfBounds = "out_of_bounds"
    case sandboxRuntimeError = "sandbox_runtime_error"
}

/// 封装离屏 DOM 视觉体检发现的单条组件渲染缺陷记录。
public struct DOMVisualIssue: Codable, Sendable, Equatable {
    public let widgetId: String
    public let kind: DOMVisualIssueKind
    public let detail: String

    /// 使用受影响组件标识、缺陷类型与可读说明初始化单条 DOM 视觉缺陷。
    public init(widgetId: String, kind: DOMVisualIssueKind, detail: String) {
        self.widgetId = widgetId
        self.kind = kind
        self.detail = detail
    }
}

/// 封装离屏画布渲染截取的 PNG 字节、DOM 缺陷明细与捕获耗时结果。
public struct VisualCaptureResult: Sendable, Equatable {
    public let pngData: Data?
    public let domIssues: [DOMVisualIssue]
    public let captureLatencyMs: Int

    /// 返回表示离屏渲染不可用或被跳过时的空捕获结果。
    public static let unavailable = VisualCaptureResult(
        pngData: nil,
        domIssues: [],
        captureLatencyMs: 0
    )

    /// 使用可选 PNG 截图字节、DOM 视觉缺陷列表与捕获毫秒耗时初始化捕获结果。
    public init(pngData: Data?, domIssues: [DOMVisualIssue], captureLatencyMs: Int) {
        self.pngData = pngData
        self.domIssues = domIssues
        self.captureLatencyMs = captureLatencyMs
    }
}

/// 封装确定性几何体检、DOM 体检或多模态视觉评审产出的单条缺陷项。
public struct VisualCritiqueDefect: Codable, Sendable, Equatable {
    public let widgetId: String?
    public let severity: String
    public let category: String
    public let description: String
    public let suggestion: String

    /// 使用可选组件标识、严重度、分类、缺陷描述与修改建议初始化审校缺陷模型。
    public init(
        widgetId: String? = nil,
        severity: String,
        category: String,
        description: String,
        suggestion: String
    ) {
        self.widgetId = widgetId
        self.severity = severity
        self.category = category
        self.description = description
        self.suggestion = suggestion
    }
}

/// 封装多模态可视化审校对当前桌面壁纸与液态玻璃小组件视觉搭配度的结构化评估结果。
public struct WallpaperHarmonyAssessment: Codable, Sendable, Equatable {
    public let score: Int
    public let mismatch: Bool
    public let reason: String?
    public let recommendedPrompt: String?

    /// 使用搭配得分、不搭配标记及可选中文原因与生图推荐提示词初始化壁纸搭配评估模型。
    public init(
        score: Int,
        mismatch: Bool,
        reason: String? = nil,
        recommendedPrompt: String? = nil
    ) {
        self.score = score
        self.mismatch = mismatch
        self.reason = reason
        self.recommendedPrompt = recommendedPrompt
    }
}

/// 封装双层可视化审校闭环产出的综合得分、分项分数、缺陷明细、通道来源与壁纸搭配报告。
public struct VisualCritiqueReport: Codable, Sendable, Equatable {
    public let overallScore: Int
    public let geometryScore: Int
    public let visionScore: Int?
    public let passed: Bool
    public let summary: String
    public let defects: [VisualCritiqueDefect]
    public let rounds: Int
    public let providerUsed: String
    public let wallpaperHarmony: WallpaperHarmonyAssessment?
    public let capturedPNGData: Data?

    /// 定义审校报告 JSON 序列化字段集合并显式排除内存瞬态截图字节。
    private enum CodingKeys: String, CodingKey {
        case overallScore
        case geometryScore
        case visionScore
        case passed
        case summary
        case defects
        case rounds
        case providerUsed
        case wallpaperHarmony
    }

    /// 使用综合得分、几何分、可选视觉分、通过状态、摘要、缺陷、轮次、通道、壁纸评估与瞬态截图初始化报告。
    public init(
        overallScore: Int,
        geometryScore: Int,
        visionScore: Int?,
        passed: Bool,
        summary: String,
        defects: [VisualCritiqueDefect],
        rounds: Int,
        providerUsed: String,
        wallpaperHarmony: WallpaperHarmonyAssessment? = nil,
        capturedPNGData: Data? = nil
    ) {
        self.overallScore = overallScore
        self.geometryScore = geometryScore
        self.visionScore = visionScore
        self.passed = passed
        self.summary = summary
        self.defects = defects
        self.rounds = rounds
        self.providerUsed = providerUsed
        self.wallpaperHarmony = wallpaperHarmony
        self.capturedPNGData = capturedPNGData
    }

    /// 从 JSON 解码可视化审校报告并确保内存瞬态截图字节恒为空值。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        overallScore = try container.decode(Int.self, forKey: .overallScore)
        geometryScore = try container.decode(Int.self, forKey: .geometryScore)
        visionScore = try container.decodeIfPresent(Int.self, forKey: .visionScore)
        passed = try container.decode(Bool.self, forKey: .passed)
        summary = try container.decode(String.self, forKey: .summary)
        defects = try container.decode([VisualCritiqueDefect].self, forKey: .defects)
        rounds = try container.decode(Int.self, forKey: .rounds)
        providerUsed = try container.decode(String.self, forKey: .providerUsed)
        wallpaperHarmony = try container.decodeIfPresent(WallpaperHarmonyAssessment.self, forKey: .wallpaperHarmony)
        capturedPNGData = nil
    }
}

/// 抽象注入给大模型审校与对话助手使用的原生离屏渲染截图与 DOM 视觉体检外部 I/O 协议。
public protocol VisualVerifying: Sendable {
    /// 离屏渲染候选桌面状态快照并返回真实 PNG 截图与 DOM 缺陷扫描结果。
    func verify(snapshot: StateSnapshot) async -> VisualCaptureResult

    /// 离屏渲染候选快照并按可选目标组件标识截取整桌或单组件特写 PNG 与 DOM 缺陷。
    func verify(snapshot: StateSnapshot, targetWidgetId: String?) async -> VisualCaptureResult
}

/// 为仅实现整桌捕获接口的旧版测试桩或实现提供单组件参数向后兼容默认转发。
public extension VisualVerifying {
    /// 默认忽略单组件裁剪参数并转发至整桌离屏渲染验证方法。
    func verify(snapshot: StateSnapshot, targetWidgetId: String?) async -> VisualCaptureResult {
        await verify(snapshot: snapshot)
    }
}
