// 定义桌面方案导出、零信任导入安检、本地方案库摘要与一键撤销使用的领域工作流模型。
import Foundation

/// 标识导入桌面方案时对当前桌面既有小组件的处理策略。
public enum PresetImportMode: String, Codable, Sendable, Equatable, CaseIterable, Identifiable {
    case replaceArchiveExisting = "replace_archive_existing"
    case mergeKeepExisting = "merge_keep_existing"

    /// 返回用于选择器与列表绑定的稳定唯一标识。
    public var id: String {
        rawValue
    }
}

/// 标识导入方案中同名异源码 Rust 插件冲突时的用户决议策略。
public enum PresetPluginConflictPolicy: String, Codable, Sendable, Equatable, CaseIterable, Identifiable {
    case keepLocal = "keep_local"
    case overwriteWithSnapshot = "overwrite_with_snapshot"

    /// 返回用于选择器与列表绑定的稳定唯一标识。
    public var id: String {
        rawValue
    }
}

/// 封装用户从导出面板或设置页发起方案打包所需的全部筛选与隐私选项。
public struct PresetExportRequest: Sendable, Equatable {
    public var name: String
    public var description: String?
    public var author: String?
    public var tags: [String]
    public var selectedWidgetIds: [String]
    public var includeArchivedWidgets: Bool
    public var includeWidgetState: Bool
    public var includeDefaultAppearance: Bool
    public var includeWallpaper: Bool
    public var presetIdOverride: String?

    /// 使用方案元信息、选中组件标识列表与四项可选隐私打包开关初始化导出请求。
    public init(
        name: String,
        description: String? = nil,
        author: String? = nil,
        tags: [String] = [],
        selectedWidgetIds: [String],
        includeArchivedWidgets: Bool = false,
        includeWidgetState: Bool = false,
        includeDefaultAppearance: Bool = true,
        includeWallpaper: Bool = false,
        presetIdOverride: String? = nil
    ) {
        self.name = name
        self.description = description
        self.author = author
        self.tags = tags
        self.selectedWidgetIds = selectedWidgetIds
        self.includeArchivedWidgets = includeArchivedWidgets
        self.includeWidgetState = includeWidgetState
        self.includeDefaultAppearance = includeDefaultAppearance
        self.includeWallpaper = includeWallpaper
        self.presetIdOverride = presetIdOverride
    }
}

/// 封装用户在导入预览弹窗确认的勾选组件、导入模式、插件冲突策略与落盘选项。
public struct PresetImportRequest: Sendable, Equatable {
    public var selectedWidgetKeys: Set<String>
    public var importMode: PresetImportMode
    public var applyDefaultAppearance: Bool
    public var applyWallpaper: Bool
    public var saveToLocalLibrary: Bool
    public var pluginConflictPolicies: [String: PresetPluginConflictPolicy]

    /// 使用勾选组件键集合、导入模式、外观壁纸入库选项及插件冲突策略初始化导入执行请求。
    public init(
        selectedWidgetKeys: Set<String>,
        importMode: PresetImportMode,
        applyDefaultAppearance: Bool = true,
        applyWallpaper: Bool = false,
        saveToLocalLibrary: Bool = false,
        pluginConflictPolicies: [String: PresetPluginConflictPolicy] = [:]
    ) {
        self.selectedWidgetKeys = selectedWidgetKeys
        self.importMode = importMode
        self.applyDefaultAppearance = applyDefaultAppearance
        self.applyWallpaper = applyWallpaper
        self.saveToLocalLibrary = saveToLocalLibrary
        self.pluginConflictPolicies = pluginConflictPolicies
    }
}

/// 封装导入方案前在内存拍取的完整桌面与壁纸状态快照以支持一键无损撤销。
public struct PresetUndoSnapshot: Sendable, Equatable {
    public let capturedAtMs: Int64
    public let presetName: String
    public let activeWidgets: [WidgetInstance]
    public let archivedWidgets: [WidgetInstance]
    public let defaultWidgetAppearance: WidgetAppearance?
    public let previousWallpaperPath: String?
    public let didReplaceWallpaper: Bool
    public let overwrittenPluginSnapshots: [String: String]

    /// 使用导入前的活跃归档组件、默认外观、壁纸回滚路径与覆盖插件快照映射初始化撤销快照。
    public init(
        capturedAtMs: Int64,
        presetName: String,
        activeWidgets: [WidgetInstance],
        archivedWidgets: [WidgetInstance],
        defaultWidgetAppearance: WidgetAppearance?,
        previousWallpaperPath: String?,
        didReplaceWallpaper: Bool,
        overwrittenPluginSnapshots: [String: String] = [:]
    ) {
        self.capturedAtMs = capturedAtMs
        self.presetName = presetName
        self.activeWidgets = activeWidgets
        self.archivedWidgets = archivedWidgets
        self.defaultWidgetAppearance = defaultWidgetAppearance
        self.previousWallpaperPath = previousWallpaperPath
        self.didReplaceWallpaper = didReplaceWallpaper
        self.overwrittenPluginSnapshots = overwrittenPluginSnapshots
    }
}

/// 封装供迷你液态玻璃 Bento 网格缩略图渲染使用的轻量跨入口卡片预览投影。
public struct PresetPreviewCardItem: Sendable, Equatable, Identifiable {
    public let id: String
    public let title: String
    public let renderMode: WidgetRenderMode
    public let grid: GridRect
    public let locked: Bool
    public let pluginId: String?
    public let appearance: WidgetAppearance?

    /// 使用组件键、标题、模式、网格坐标、锁态、插件标识与可选外观初始化迷你预览卡片项。
    public init(
        id: String,
        title: String,
        renderMode: WidgetRenderMode,
        grid: GridRect,
        locked: Bool,
        pluginId: String?,
        appearance: WidgetAppearance?
    ) {
        self.id = id
        self.title = title
        self.renderMode = renderMode
        self.grid = grid
        self.locked = locked
        self.pluginId = pluginId
        self.appearance = appearance
    }

    /// 从方案包组件条目构建轻量迷你网格预览投影。
    public init(entry: PresetWidgetEntry) {
        id = entry.presetWidgetKey
        title = entry.title
        renderMode = entry.renderMode
        grid = entry.grid
        locked = entry.locked
        pluginId = entry.pluginId
        appearance = entry.appearance
    }

    /// 从权威桌面小组件实例构建轻量迷你网格预览投影。
    public init(widget: WidgetInstance) {
        id = widget.id
        title = widget.title
        renderMode = widget.renderMode
        grid = widget.grid
        locked = widget.locked
        pluginId = widget.pluginId
        appearance = widget.appearance
    }
}

/// 封装从本地方案库 .sdpreset 轻量扫描得到的单套方案卡片摘要与迷你网格预览数据。
public struct LocalPresetSummary: Sendable, Equatable, Identifiable {
    public let presetId: String
    public let name: String
    public let description: String?
    public let author: String?
    public let tags: [String]
    public let scope: PresetScope
    public let widgetCount: Int
    public let pluginCount: Int
    public let hasWallpaper: Bool
    public let includesWidgetState: Bool
    public let fileSizeBytes: Int64
    public let createdAt: Int64
    public let updatedAt: Int64
    public let fileURL: URL
    public let previewGrid: GridConfig
    public let previewCards: [PresetPreviewCardItem]

    /// 返回用于列表与视图渲染绑定的唯一方案标识。
    public var id: String {
        presetId
    }

    /// 使用方案元信息、统计计数、磁盘体积、文件地址与迷你预览投影初始化本地方案摘要。
    public init(
        presetId: String,
        name: String,
        description: String?,
        author: String?,
        tags: [String],
        scope: PresetScope,
        widgetCount: Int,
        pluginCount: Int,
        hasWallpaper: Bool,
        includesWidgetState: Bool,
        fileSizeBytes: Int64,
        createdAt: Int64,
        updatedAt: Int64,
        fileURL: URL,
        previewGrid: GridConfig,
        previewCards: [PresetPreviewCardItem]
    ) {
        self.presetId = presetId
        self.name = name
        self.description = description
        self.author = author
        self.tags = tags
        self.scope = scope
        self.widgetCount = widgetCount
        self.pluginCount = pluginCount
        self.hasWallpaper = hasWallpaper
        self.includesWidgetState = includesWidgetState
        self.fileSizeBytes = fileSizeBytes
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.fileURL = fileURL
        self.previewGrid = previewGrid
        self.previewCards = previewCards
    }
}

/// 标识单张导入小组件在接收端本地静态安全重审后的结果状态。
public enum PresetWidgetAuditStatus: Sendable, Equatable {
    case passed
    case blocked(reasons: [String])

    /// 返回当前小组件是否通过本地静态安全重审。
    public var isPassed: Bool {
        if case .passed = self {
            return true
        }
        return false
    }
}

/// 标识单个导入 Rust 插件在接收端词法级静态安全全审后的结果状态。
public enum PresetPluginAuditStatus: Sendable, Equatable {
    case passed
    case blocked(reasons: [String])

    /// 返回当前插件源码是否全部通过接收端词法安全审计。
    public var isPassed: Bool {
        if case .passed = self {
            return true
        }
        return false
    }
}

/// 描述待导入 Rust 插件与本机已安装同名插件之间的比对关系。
public enum PresetPluginLocalState: Sendable, Equatable {
    case newPlugin
    case sameHashReuse
    case conflictDifferentSource(localHash: String)
}

/// 封装通过零信任安检管线 Step 1–3 后单个待导入小组件的审查视图模型。
public struct PresetInspectedWidget: Sendable, Equatable, Identifiable {
    public let entry: PresetWidgetEntry
    public let auditStatus: PresetWidgetAuditStatus
    public let auditedSandboxMetadata: SandboxMetadata?
    public let hasPrivateState: Bool
    public let boundPluginBlocked: Bool

    /// 返回方案内组件稳定唯一标识。
    public var id: String {
        entry.presetWidgetKey
    }

    /// 返回该组件是否安全合法并允许用户在导入预览中勾选导入。
    public var isSelectable: Bool {
        auditStatus.isPassed && !boundPluginBlocked
    }

    /// 使用原始组件条目、审计状态、本地重算沙箱元数据及隐私与插件拦截标记初始化审查结果。
    public init(
        entry: PresetWidgetEntry,
        auditStatus: PresetWidgetAuditStatus,
        auditedSandboxMetadata: SandboxMetadata?,
        hasPrivateState: Bool,
        boundPluginBlocked: Bool
    ) {
        self.entry = entry
        self.auditStatus = auditStatus
        self.auditedSandboxMetadata = auditedSandboxMetadata
        self.hasPrivateState = hasPrivateState
        self.boundPluginBlocked = boundPluginBlocked
    }
}

/// 封装通过零信任安检管线 Step 1–3 后单个待导入 Rust 插件的安全与冲突审查视图模型。
public struct PresetInspectedPlugin: Sendable, Equatable, Identifiable {
    public let entry: PresetPluginEntry
    public let auditStatus: PresetPluginAuditStatus
    public let localState: PresetPluginLocalState

    /// 返回插件唯一标识符。
    public var id: String {
        entry.id
    }

    /// 返回当前插件是否通过静态安全全审并允许落盘安装或复用。
    public var isSelectable: Bool {
        auditStatus.isPassed
    }

    /// 使用插件条目、安全全审结果与本机冲突比对状态初始化插件审查模型。
    public init(
        entry: PresetPluginEntry,
        auditStatus: PresetPluginAuditStatus,
        localState: PresetPluginLocalState
    ) {
        self.entry = entry
        self.auditStatus = auditStatus
        self.localState = localState
    }
}

/// 封装零信任导入管线 Step 1–3 完成后的全量审查报告供导入预览弹窗决策消费。
public struct PresetImportInspection: Sendable, Equatable {
    public let sourceURL: URL?
    public let archiveData: Data
    public let bundle: PresetBundle
    public let widgets: [PresetInspectedWidget]
    public let plugins: [PresetInspectedPlugin]
    public let toolchainAvailable: Bool
    public let currentLockedWidgetCount: Int
    public let currentActiveWidgetCount: Int
    public let wallpaperImageData: Data?

    /// 返回当前审查报告中通过审计且可被用户勾选导入的合法组件数量。
    public var selectableWidgetCount: Int {
        widgets.filter(\.isSelectable).count
    }

    /// 返回根据方案粒度推荐的默认导入模式（整桌默认替换归档旧卡，子集默认追加保留）。
    public var recommendedImportMode: PresetImportMode {
        bundle.scope == .widgetSubset ? .mergeKeepExisting : .replaceArchiveExisting
    }

    /// 使用来源文件、归档字节、方案模型、组件插件审查明细与当前桌面上下文初始化审查报告。
    public init(
        sourceURL: URL?,
        archiveData: Data,
        bundle: PresetBundle,
        widgets: [PresetInspectedWidget],
        plugins: [PresetInspectedPlugin],
        toolchainAvailable: Bool,
        currentLockedWidgetCount: Int,
        currentActiveWidgetCount: Int,
        wallpaperImageData: Data?
    ) {
        self.sourceURL = sourceURL
        self.archiveData = archiveData
        self.bundle = bundle
        self.widgets = widgets
        self.plugins = plugins
        self.toolchainAvailable = toolchainAvailable
        self.currentLockedWidgetCount = currentLockedWidgetCount
        self.currentActiveWidgetCount = currentActiveWidgetCount
        self.wallpaperImageData = wallpaperImageData
    }
}

/// 封装桌面方案导入 Step 5 原子执行完成后的统计计数与最新权威桌面快照。
public struct PresetImportApplyResult: Sendable, Equatable {
    public let importedWidgetCount: Int
    public let archivedPreviousCount: Int
    public let overflowArchivedCount: Int
    public let importedAssetCount: Int
    public let installedPluginIds: [String]
    public let reusedPluginIds: [String]
    public let pendingToolchainPluginIds: [String]
    public let appliedWallpaper: Bool
    public let savedLibraryPresetId: String?
    public let snapshot: StateSnapshot

    /// 使用导入统计计数、插件与壁纸生效状态、可选入库标识及最新桌面快照初始化执行结果。
    public init(
        importedWidgetCount: Int,
        archivedPreviousCount: Int,
        overflowArchivedCount: Int,
        importedAssetCount: Int,
        installedPluginIds: [String],
        reusedPluginIds: [String],
        pendingToolchainPluginIds: [String],
        appliedWallpaper: Bool,
        savedLibraryPresetId: String?,
        snapshot: StateSnapshot
    ) {
        self.importedWidgetCount = importedWidgetCount
        self.archivedPreviousCount = archivedPreviousCount
        self.overflowArchivedCount = overflowArchivedCount
        self.importedAssetCount = importedAssetCount
        self.installedPluginIds = installedPluginIds
        self.reusedPluginIds = reusedPluginIds
        self.pendingToolchainPluginIds = pendingToolchainPluginIds
        self.appliedWallpaper = appliedWallpaper
        self.savedLibraryPresetId = savedLibraryPresetId
        self.snapshot = snapshot
    }
}
