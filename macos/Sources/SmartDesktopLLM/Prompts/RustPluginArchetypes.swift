// 维护四套 35 行以内的 sd_plugin_sdk 黄金蓝图并按用户需求关键词确定性命中唯一最匹配范例。
import Foundation

/// 标识四类覆盖常见原生插件场景的 1-Shot 黄金蓝图类型。
public enum RustPluginArchetypeKind: String, CaseIterable, Sendable, Equatable {
    case systemMetrics = "system_metrics"
    case localhostHTTP = "localhost_http"
    case readonlyCLI = "readonly_cli"
    case interactiveTimer = "interactive_timer"
}

/// 封装单个 1-Shot 黄金蓝图的分类标识、标题、权限提示与紧凑 sd_plugin_sdk 示例源码。
public struct RustPluginArchetype: Sendable, Equatable {
    public let kind: RustPluginArchetypeKind
    public let title: String
    public let permissionsHint: String
    public let rustExample: String

    /// 使用分类标识、展示标题、权限声明提示与示例源码初始化黄金蓝图。
    public init(
        kind: RustPluginArchetypeKind,
        title: String,
        permissionsHint: String,
        rustExample: String
    ) {
        self.kind = kind
        self.title = title
        self.permissionsHint = permissionsHint
        self.rustExample = rustExample
    }
}

/// 提供确定性关键词路由与提示词片段格式化的 1-Shot 黄金蓝图库。
public enum RustPluginArchetypes {
    /// 按用户需求关键词命中数确定性选择唯一最匹配的 1 套黄金蓝图，默认回退至 system_metrics。
    public static func select(for prompt: String) -> RustPluginArchetype {
        let lowercased = prompt.lowercased()
        let orderedCandidates: [(kind: RustPluginArchetypeKind, keywords: [String])] = [
            (.interactiveTimer, LLMConstants.rustArchetypeInteractiveTimerKeywords),
            (.localhostHTTP, LLMConstants.rustArchetypeLocalhostHTTPKeywords),
            (.readonlyCLI, LLMConstants.rustArchetypeReadonlyCLIKeywords),
            (.systemMetrics, LLMConstants.rustArchetypeSystemMetricsKeywords),
        ]
        var bestKind: RustPluginArchetypeKind = .systemMetrics
        var bestScore = 0
        for candidate in orderedCandidates {
            let score = candidate.keywords.reduce(into: 0) { count, keyword in
                if lowercased.contains(keyword) {
                    count += 1
                }
            }
            if score > bestScore {
                bestScore = score
                bestKind = candidate.kind
            }
        }
        return archetype(for: bestKind)
    }

    /// 返回指定分类标识对应的标准 sd_plugin_sdk 1-Shot 黄金蓝图。
    public static func archetype(for kind: RustPluginArchetypeKind) -> RustPluginArchetype {
        switch kind {
        case .systemMetrics:
            RustPluginArchetype(
                kind: .systemMetrics,
                title: "macOS System Metrics (sd_plugin_sdk)",
                permissionsHint: "readSystemMetrics=true, spawnSubprocess=true, networkLocalhost=false",
                rustExample: LLMConstants.rustArchetypeSystemMetricsExample
            )
        case .localhostHTTP:
            RustPluginArchetype(
                kind: .localhostHTTP,
                title: "Localhost TCP/HTTP Probe (sd_plugin_sdk)",
                permissionsHint: "networkLocalhost=true, spawnSubprocess=false, readSystemMetrics=false",
                rustExample: LLMConstants.rustArchetypeLocalhostHTTPExample
            )
        case .readonlyCLI:
            RustPluginArchetype(
                kind: .readonlyCLI,
                title: "Read-Only CLI Watcher (sd_plugin_sdk)",
                permissionsHint: "spawnSubprocess=true, readSystemMetrics=false, networkLocalhost=false",
                rustExample: LLMConstants.rustArchetypeReadonlyCLIExample
            )
        case .interactiveTimer:
            RustPluginArchetype(
                kind: .interactiveTimer,
                title: "Interactive Stateful Timer with Host KV (sd_plugin_sdk)",
                permissionsHint: "readSystemMetrics=false, spawnSubprocess=false, networkLocalhost=false",
                rustExample: LLMConstants.rustArchetypeInteractiveTimerExample
            )
        }
    }

    /// 将选中的单套 1-Shot 黄金蓝图格式化为紧凑提示词参考段落。
    public static func formatPromptSection(for archetype: RustPluginArchetype) -> String {
        """
        1-SHOT GOLDEN REFERENCE ARCHETYPE [\(archetype.kind.rawValue) — \(archetype.title)]:
        Recommended permissions: \(archetype.permissionsHint)
        ```rust
        \(archetype.rustExample)
        ```
        """
    }
}
