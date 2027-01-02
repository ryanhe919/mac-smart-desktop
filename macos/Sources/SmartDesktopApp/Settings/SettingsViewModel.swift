// 定义设置窗口六大分页、诊断分类及原生设置视图模型的核心可观察状态与派生属性。
import Foundation
import Observation
import SmartDesktopCore
import SmartDesktopLLM

/// 标识原生设置窗口左侧边栏支持切换的八大功能分页。
public enum SettingsTab: String, CaseIterable, Identifiable, Sendable {
    case general
    case sensing
    case permissions
    case ai
    case plugins
    case appearance
    case presets
    case diagnostics

    /// 返回用于列表与视图切换绑定的稳定唯一标识。
    public var id: String {
        rawValue
    }

    /// 返回当前分页是否归属侧边栏底部高级分组。
    public var isAdvanced: Bool {
        self == .diagnostics
    }

    /// 返回侧边栏主分组展示的前五项功能分页。
    public static var primaryTabs: [SettingsTab] {
        allCases.filter { !$0.isAdvanced }
    }

    /// 返回侧边栏分割线下方的高级诊断分页列表。
    public static var advancedTabs: [SettingsTab] {
        allCases.filter(\.isAdvanced)
    }

    /// 返回面向原生设置侧边栏与顶栏展示的中文分页标题。
    public var displayName: String {
        switch self {
        case .general: AppConstants.settingsTabGeneral
        case .sensing: SettingsText.tabTitles.sensing
        case .permissions: SettingsText.tabTitles.permissions
        case .ai: AppConstants.settingsTabAI
        case .plugins: RustPluginSettingsText.tabTitle
        case .appearance: SettingsText.tabTitles.appearance
        case .presets: PresetSettingsText.tabTitle
        case .diagnostics: AppConstants.settingsTabDiagnostics
        }
    }

    /// 返回顶栏标题下方展示的一句话功能副标题。
    public var subtitle: String {
        switch self {
        case .general: SettingsText.tabSubtitles.general
        case .sensing: SettingsText.tabSubtitles.sensing
        case .permissions: SettingsText.tabSubtitles.permissions
        case .ai: SettingsText.tabSubtitles.ai
        case .plugins: RustPluginSettingsText.tabSubtitle
        case .appearance: SettingsText.tabSubtitles.appearance
        case .presets: PresetSettingsText.tabSubtitle
        case .diagnostics: SettingsText.tabSubtitles.diagnostics
        }
    }

    /// 返回该分页在侧边栏与顶栏方标使用的 SF Symbol 名称。
    public var sfSymbol: String {
        switch self {
        case .general: SettingsText.tabSymbols.general
        case .sensing: SettingsText.tabSymbols.sensing
        case .permissions: SettingsText.tabSymbols.permissions
        case .ai: SettingsText.tabSymbols.ai
        case .plugins: RustPluginSettingsText.tabSymbol
        case .appearance: SettingsText.tabSymbols.appearance
        case .presets: PresetSettingsText.tabSymbol
        case .diagnostics: SettingsText.tabSymbols.diagnostics
        }
    }

    /// 返回该分页对应的 Apple 渐变彩色方标色对。
    public var badgeGradient: SettingsBadgeGradient {
        switch self {
        case .general: SettingsBadgeGradient(SettingsColors.grads.general)
        case .sensing: SettingsBadgeGradient(SettingsColors.grads.sensing)
        case .permissions: SettingsBadgeGradient(SettingsColors.grads.perm)
        case .ai: SettingsBadgeGradient(SettingsColors.grads.ai)
        case .plugins: SettingsBadgeGradient(RustPluginSettingsText.tabGradient)
        case .appearance: SettingsBadgeGradient(SettingsColors.grads.appear)
        case .presets: SettingsBadgeGradient(PresetSettingsText.tabGradient)
        case .diagnostics: SettingsBadgeGradient(SettingsColors.grads.diag)
        }
    }
}

/// 标识开发者诊断分页四段式日志筛选器支持的分类。
public enum DiagnosticsCategory: String, CaseIterable, Identifiable, Sendable {
    case overviewAndReview = "overview_and_review"
    case bridgeAndLLM = "bridge_and_llm"
    case layout
    case runtimeLogs = "runtime_logs"

    /// 返回用于分段选择器绑定的稳定唯一标识。
    public var id: String {
        rawValue
    }

    /// 返回四段式筛选器展示的中文标签文本。
    public var displayName: String {
        switch self {
        case .overviewAndReview: SettingsText.diag.cOver
        case .bridgeAndLLM: SettingsText.diag.cComm
        case .layout: SettingsText.diag.cLay
        case .runtimeLogs: SettingsText.diagRuntimeLogsTitle
        }
    }
}

/// 为原生设置面板提供可观察的实时主题、窗口模式、系统权限、偏好、AI 与诊断状态模型。
@MainActor
@Observable
public final class SettingsViewModel {
    public var selectedTab: SettingsTab = .general
    public var theme: ThemeState
    public var windowMode: WindowMode
    public var isSensingPaused: Bool
    public var preferences: UserPreferences
    public var hasGeminiAPIKey: Bool
    public var resolvedAntigravityPath: String?
    public var resolvedCodexPath: String?
    public var providerHealths: [ProviderHealth] = []
    public var availableLocalModels: [String] = []
    public var isCheckingHealth: Bool = false
    public var isLoadingLocalModels: Bool = false
    public var aiStatusNotice: String?
    public var localModelNotice: String?
    public var localModelNoticeIsError: Bool = false
    public var cloudKeyNotice: String?
    public var cloudKeyNoticeIsError: Bool = false
    public var diagnostics: DiagnosticsSnapshot = .empty
    public var diagnosticsNotice: String?
    public var diagnosticsCategory: DiagnosticsCategory = .overviewAndReview
    public var diagnosticsErrorsOnly: Bool = false
    public var isDiagnosticsCopied: Bool = false
    public var isRefreshingSignals: Bool = false
    public var isRefreshingAppearance: Bool = false
    public var sensingRefreshNotice: String?
    public var appearanceRefreshNotice: String?
    public var permissions: SystemPermissionSnapshot = .empty
    public var signingHealth: AppSigningHealth = .notAppBundle
    public var bundleSignature: BundleCodeSignature?
    public var isRefreshingPermissions: Bool = false
    public var requestingPermissionId: SystemPermissionID?
    public var permissionGuideNotice: String?
    public var canRestorePreviousWallpaper: Bool = false
    public var isRestoringWallpaper: Bool = false
    public var wallpaperNotice: String?
    public var wallpaperNoticeIsError: Bool = false
    public var isLaunchAtLoginEnabled: Bool = false
    public var isLaunchAtLoginApprovalRequired: Bool = false
    public var launchAtLoginNotice: String?
    public var availableDisplays: [(id: UInt32, name: String)] = []
    public var scrollToUpdateTrigger: Int = 0
    public var updateStatus: AppUpdateStatus = .idle
    public var updateFailureStage: AppUpdateFailureStage?
    public var updateFailedRelease: AppReleaseInfo?
    public var canSelfInstallUpdate: Bool = true
    public var rustPlugins: [RustPluginSummary] = []
    public var rustToolchain: RustToolchainStatus = .unavailable()
    public var managedToolchainDiskUsageBytes: Int64 = 0
    public var isRedetectingToolchain: Bool = false
    public var isCleaningManagedToolchain: Bool = false
    public var isScanningPlugins: Bool = false
    public var pluginBusyId: String?
    public var toolchainNotice: String?
    public var toolchainNoticeIsError: Bool = false
    public var pluginNotice: String?
    public var pluginNoticeIsError: Bool = false
    public var isInstallHintCopied: Bool = false
    public var userMemories: [UserMemoryItem] = []
    public var userMemoryNotice: String?
    public var localPresets: [LocalPresetSummary] = []
    public var canUndoLastPresetImport: Bool = false
    public var lastImportedPresetName: String?
    public var isUndoingPresetImport: Bool = false
    public var presetNotice: String?
    public var presetNoticeIsError: Bool = false

    public var onCommitPreferences: ((UserPreferences) -> Void)?
    public var onPickWorkspaceDirectories: (() -> Void)?
    public var onSaveGeminiAPIKey: ((String) throws -> Void)?
    public var onDeleteGeminiAPIKey: (() throws -> Void)?
    public var onTestConnections: (() async -> [ProviderHealth])?
    public var onFetchLocalModels: ((AIProviderPreferences) async throws -> [String])?
    public var onFetchDiagnostics: (() -> DiagnosticsSnapshot)?
    public var onExportDiagnosticsSummary: (() -> String)?
    public var onOpenLogsDirectory: (() -> Void)?
    public var onCopyToClipboard: ((String) -> Void)?
    public var onReopenOnboarding: (() -> Void)?
    public var onRefreshSignals: (() -> Void)?
    public var onRefreshAppearance: (() -> Void)?
    public var onRestorePreviousWallpaper: (() async throws -> Bool)?
    public var onCheckPreviousWallpaper: (() async -> Bool)?
    public var onCheckForUpdates: (() -> Void)?
    public var onDownloadUpdate: (() -> Void)?
    public var onCancelUpdateDownload: (() -> Void)?
    public var onInstallUpdate: (() -> Void)?
    public var onOpenReleasePage: (() -> Void)?
    public var onVersionSkipped: ((String) -> Void)?
    public var onScanLocalPlugins: (() async -> (plugins: [RustPluginSummary], toolchain: RustToolchainStatus))?
    public var onRedetectToolchain: (() async -> (toolchain: RustToolchainStatus, diskUsageBytes: Int64))?
    public var onCleanManagedToolchain: (() async throws -> (toolchain: RustToolchainStatus, diskUsageBytes: Int64))?
    public var onFetchManagedToolchainDiskUsage: (() async -> Int64)?
    public var onApprovePlugin: ((String) async throws -> RustPluginSummary)?
    public var onSetPluginEnabled: ((String, Bool) async throws -> RustPluginSummary)?
    public var onRemovePlugin: ((String) async throws -> Void)?
    public var onOpenPluginsDirectory: (() -> Void)?
    public var onFetchUserMemories: (() -> [UserMemoryItem])?
    public var onDeleteUserMemory: ((String) throws -> [UserMemoryItem])?
    public var onClearUserMemories: (() throws -> [UserMemoryItem])?
    public var onFetchPresetsState: (() -> (presets: [LocalPresetSummary], canUndo: Bool, lastImportedName: String?))?
    public var onOpenExportPresetSheet: ((String?) -> Void)?
    public var onOpenImportPresetPanel: (() -> Void)?
    public var onApplyLocalPreset: ((LocalPresetSummary) -> Void)?
    public var onRenameLocalPreset: ((String, String) throws -> Void)?
    public var onExportLocalPreset: ((LocalPresetSummary) throws -> URL?)?
    public var onShareLocalPreset: ((LocalPresetSummary) -> Void)?
    public var onDeleteLocalPreset: ((String) throws -> Void)?
    public var onUndoLastPresetImport: (() async throws -> Void)?

    let permissionService: any SystemPermissionProviding
    let launchAtLoginService: any LaunchAtLoginManaging
    let signingInspector: (@Sendable () -> (AppSigningHealth, BundleCodeSignature?))?
    let folderPermissionStore: FolderPermissionStore
    let homeDirectoryPath: String
    var probedFolderStates: [SystemPermissionID: SystemPermissionState] = [:]
    var lastSigningIdentityKey: String?
    var hasEvaluatedSigningIdentity: Bool = false
    @ObservationIgnored var presetsStateGeneration: UInt64 = 0
    @ObservationIgnored var pendingPresentationRefreshTab: SettingsTab?
    @ObservationIgnored nonisolated(unsafe) var signingEvaluationTask: Task<Void, Never>?
    @ObservationIgnored nonisolated(unsafe) var backgroundPermissionProbeTask: Task<Void, Never>?
    @ObservationIgnored nonisolated(unsafe) var permissionRefreshIndicatorTask: Task<Void, Never>?
    @ObservationIgnored nonisolated(unsafe) var signalsRefreshPulseTask: Task<Void, Never>?
    @ObservationIgnored nonisolated(unsafe) var appearanceRefreshPulseTask: Task<Void, Never>?
    @ObservationIgnored nonisolated(unsafe) var copyResetTask: Task<Void, Never>?
    @ObservationIgnored nonisolated(unsafe) var installHintCopyResetTask: Task<Void, Never>?
    @ObservationIgnored private var releaseNotesCache: (source: String, blocks: [ReleaseNotesMarkdownBlock])?

    /// 使用初始主题、窗口模式、感知状态、偏好、密钥状态及可注入权限、签名与登录项服务创建设置视图模型。
    public init(
        theme: ThemeState,
        windowMode: WindowMode,
        isSensingPaused: Bool = false,
        preferences: UserPreferences = .defaultPreferences(),
        hasGeminiAPIKey: Bool = false,
        permissionService: any SystemPermissionProviding = SystemPermissionService(),
        homeDirectoryPath: String = FileManager.default.homeDirectoryForCurrentUser.path,
        launchAtLoginService: any LaunchAtLoginManaging = SystemLaunchAtLoginService(),
        availableDisplays: [(id: UInt32, name: String)] = [],
        signingInspector: (@Sendable () -> (AppSigningHealth, BundleCodeSignature?))? = nil,
        persistedFolderDefaults: UserDefaults? = nil
    ) {
        self.theme = theme
        self.windowMode = windowMode
        self.isSensingPaused = isSensingPaused
        self.preferences = preferences
        self.hasGeminiAPIKey = hasGeminiAPIKey
        self.permissionService = permissionService
        self.launchAtLoginService = launchAtLoginService
        self.signingInspector = signingInspector
        folderPermissionStore = FolderPermissionStore(defaults: persistedFolderDefaults)
        self.homeDirectoryPath = homeDirectoryPath
        self.availableDisplays = availableDisplays
        applyLaunchAtLoginStatus(launchAtLoginService.status)
        refreshDetectedCLIPaths()
        refreshPermissions()
    }

    /// 销毁视图模型前取消所有仍挂起的异步探测与反馈复位后台任务。
    deinit {
        cancelPendingTasksOnDeinit()
    }

    /// 供销毁路径无隔离安全取消全部挂起异步任务以防视图模型释放后继续运行。
    nonisolated func cancelPendingTasksOnDeinit() {
        signingEvaluationTask?.cancel()
        backgroundPermissionProbeTask?.cancel()
        permissionRefreshIndicatorTask?.cancel()
        signalsRefreshPulseTask?.cancel()
        appearanceRefreshPulseTask?.cancel()
        copyResetTask?.cancel()
        installHintCopyResetTask?.cancel()
    }

    /// 返回当前已启用的本地感知采集器总数（最大为六项）。
    public var enabledCollectorCount: Int {
        [
            preferences.enableProjectGit,
            preferences.enableDevPorts,
            preferences.enableInbox,
            preferences.enableActiveApp,
            preferences.enableITerm2,
            preferences.enableChrome,
        ].filter(\.self).count
    }

    /// 返回诊断快照中处于运行态的采集器数量；感知暂停时恒定返回零。
    public var onlineCollectorCount: Int {
        if isSensingPaused {
            return 0
        }
        guard !diagnostics.collectors.isEmpty else {
            return enabledCollectorCount
        }
        return diagnostics.collectors.filter { $0.status == .running }.count
    }

    /// 返回面向诊断摘要与设置页展示的中文运行态代码签名状态简述。
    public var signingStatusSummary: String {
        switch signingHealth {
        case .fixedCertificate:
            if let teamId = bundleSignature?.teamIdentifier {
                return String(format: PermissionConstants.signing.developerIDFormat, teamId)
            }
            if let sha1 = bundleSignature?.leafCertificateSHA1 {
                let shortHash = String(sha1.prefix(PermissionConstants.signingFingerprintPrefixLength)).uppercased()
                return String(format: PermissionConstants.signing.fixedCertFormat, shortHash)
            }
            return PermissionConstants.signing.fixedCertFallback
        case .adHocOrUnstable:
            return PermissionConstants.signing.adHocSummary
        case .notAppBundle:
            return PermissionConstants.signing.devRuntimeSummary
        }
    }

    /// 当处于固定证书持久签名态时返回展示于权限页的等宽签名身份说明文案，否则返回 nil。
    public var fixedSigningIdentityCaption: String? {
        guard signingHealth == .fixedCertificate else {
            return nil
        }
        if let teamId = bundleSignature?.teamIdentifier {
            return String(format: PermissionConstants.signing.fixedDeveloperIDCaptionFormat, teamId)
        }
        if let sha1 = bundleSignature?.leafCertificateSHA1 {
            let shortHash = String(sha1.prefix(PermissionConstants.signingFingerprintPrefixLength)).uppercased()
            return String(format: PermissionConstants.signing.fixedCertCaptionFormat, shortHash)
        }
        return PermissionConstants.signing.fixedFallbackCaption
    }

    /// 返回从主包读取的应用短版本号，读取失败时回退至默认常量。
    public var appVersionString: String {
        Bundle.main.object(forInfoDictionaryKey: AppConstants.infoPlistShortVersionKey) as? String
            ?? SettingsText.defaultAppVersion
    }

    /// 返回通用页 Hero 卡与侧边栏感知状态点共用的实时运行状态文本与语义色档。
    public var sensingHeroStatus: (text: String, tone: StatusPillTone) {
        if isSensingPaused {
            return (SettingsText.sensing.paused, .neutral)
        }
        if permissions.hasCriticalMissing {
            return (SettingsText.sensing.limited, .warning)
        }
        return (SettingsText.sensing.running, .granted)
    }

    /// 将非负字节数格式化为紧凑的 KB 或 MB 展示文案。
    static func formattedByteSize(_ bytes: Int64) -> String {
        let value = Double(max(0, bytes))
        if value >= AppConstants.bytesPerMegabyte {
            return String(format: AppConstants.byteSizeMBFormat, value / AppConstants.bytesPerMegabyte)
        }
        let kilobytes = max(1.0, value / AppConstants.bytesPerKilobyte)
        return String(format: AppConstants.byteSizeKBFormat, kilobytes)
    }

    /// 将当前用户主目录前缀替换为波浪号以紧凑展示工作区路径。
    public func abbreviatedHomePath(_ rawPath: String) -> String {
        guard !homeDirectoryPath.isEmpty else {
            return rawPath
        }
        if rawPath == homeDirectoryPath {
            return "~"
        }
        let prefix = homeDirectoryPath.hasSuffix("/") ? homeDirectoryPath : "\(homeDirectoryPath)/"
        if rawPath.hasPrefix(prefix) {
            return "~/" + rawPath.dropFirst(prefix.count)
        }
        return rawPath
    }

    /// 按方向键偏移量在六大侧边栏分页间安全切换当前选中页。
    public func selectAdjacentTab(offset: Int) {
        let all = SettingsTab.allCases
        guard let currentIndex = all.firstIndex(of: selectedTab) else {
            return
        }
        let targetIndex = max(0, min(all.count - 1, currentIndex + offset))
        selectedTab = all[targetIndex]
    }

    /// 返回当前更新说明解析后的块级 AST 并在原文未变时复用既有结果。
    func releaseNotesBlocks(for rawNotes: String) -> [ReleaseNotesMarkdownBlock] {
        if let cache = releaseNotesCache, cache.source == rawNotes {
            return cache.blocks
        }
        let blocks = ReleaseNotesMarkdownParser.parse(rawNotes)
        releaseNotesCache = (rawNotes, blocks)
        return blocks
    }

    /// 根据系统登录项真实状态同步开关值、待批准标记与审批引导提示文案。
    func applyLaunchAtLoginStatus(_ status: LaunchAtLoginStatus) {
        isLaunchAtLoginEnabled = status == .enabled
        isLaunchAtLoginApprovalRequired = status == .requiresApproval
        if status == .requiresApproval {
            launchAtLoginNotice = AppConstants.launchAtLoginRequiresApprovalMessage
        } else if launchAtLoginNotice == AppConstants.launchAtLoginRequiresApprovalMessage {
            launchAtLoginNotice = nil
        }
    }
}
