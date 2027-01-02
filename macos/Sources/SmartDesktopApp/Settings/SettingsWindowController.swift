// 管理单实例原生 SwiftUI 设置窗口生命周期、重激活自动权限刷新与各分页业务回调。
import AppKit
import SmartDesktopCore
import SmartDesktopLLM
import SwiftUI

/// 管理单实例原生 SwiftUI 设置窗口的展示、目录选择弹窗、权限刷新与业务回调接线。
@MainActor
public final class SettingsWindowController {
    public let viewModel: SettingsViewModel
    public var onPreferencesChanged: ((UserPreferences) -> Void)?
    public var onSaveGeminiAPIKey: ((String) throws -> Void)?
    public var onDeleteGeminiAPIKey: (() throws -> Void)?
    public var onTestConnections: (() async -> [ProviderHealth])?
    public var onFetchLocalModels: ((AIProviderPreferences) async throws -> [String])?
    public var onFetchDiagnostics: (() -> DiagnosticsSnapshot)?
    public var onExportDiagnosticsSummary: (() -> String)?
    public var onOpenLogsDirectory: (() -> Void)?
    public var onReopenOnboarding: (() -> Void)?
    public var onRefreshSignals: (() -> Void)?
    public var onRefreshAppearance: (() -> Void)?
    public var onRestorePreviousWallpaper: (() async throws -> Bool)?
    public var onCheckPreviousWallpaper: (() async -> Bool)?
    public var onFetchAvailableDisplays: (() -> [(id: UInt32, name: String)])?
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

    private var window: NSWindow?
    private var hasPositionedWindow: Bool = false
    private nonisolated(unsafe) var openTabObserver: (any NSObjectProtocol)?
    private nonisolated(unsafe) var activationObservers: [any NSObjectProtocol] = []
    private nonisolated(unsafe) var reactivationDebounceTask: Task<Void, Never>?

    /// 使用初始主题、窗口模式、偏好、密钥状态及可注入权限、签名、持久化与登录项服务初始化设置窗口控制器。
    public init(
        theme: ThemeState = .defaultDark,
        windowMode: WindowMode = .desktop,
        preferences: UserPreferences = .defaultPreferences(),
        hasGeminiAPIKey: Bool = false,
        permissionService: any SystemPermissionProviding = SystemPermissionService(),
        launchAtLoginService: any LaunchAtLoginManaging = SystemLaunchAtLoginService(),
        availableDisplays: [(id: UInt32, name: String)] = [],
        signingInspector: @escaping @Sendable () -> (AppSigningHealth, BundleCodeSignature?) = {
            BundleSignatureVerifier().evaluateSigningHealth(at: Bundle.main.bundleURL)
        },
        persistedFolderDefaults: UserDefaults? = nil
    ) {
        viewModel = SettingsViewModel(
            theme: theme,
            windowMode: windowMode,
            preferences: preferences,
            hasGeminiAPIKey: hasGeminiAPIKey,
            permissionService: permissionService,
            launchAtLoginService: launchAtLoginService,
            availableDisplays: availableDisplays,
            signingInspector: signingInspector,
            persistedFolderDefaults: persistedFolderDefaults
        )
        bindViewModelCallbacks()
        installOpenTabObserver()
    }

    /// 销毁控制器前移除全部窗口激活与跨窗导航观察者并取消未执行的防抖任务。
    deinit {
        reactivationDebounceTask?.cancel()
        if let openTabObserver {
            NotificationCenter.default.removeObserver(openTabObserver)
        }
        for observer in activationObservers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    /// 显式释放通知观察者与防抖任务供应用退出时安全清场。
    public func teardown() {
        reactivationDebounceTask?.cancel()
        reactivationDebounceTask = nil
        if let openTabObserver {
            NotificationCenter.default.removeObserver(openTabObserver)
            self.openTabObserver = nil
        }
        removeActivationObservers()
    }

    /// 刷新 CLI、诊断、开机自启、可选显示器与系统权限状态，恢复最小化窗并前置展示设置窗口。
    public func showWindow(tab: SettingsTab? = nil, scrollToUpdate: Bool = false) {
        if let tab {
            viewModel.selectedTab = tab
        }
        viewModel.refreshDetectedCLIPaths()
        viewModel.refreshDiagnostics()
        viewModel.refreshPermissions()
        viewModel.refreshWallpaperRestoreState()
        viewModel.refreshLaunchAtLoginStatus()
        viewModel.refreshUserMemories()
        viewModel.refreshManagedToolchainDiskUsage()
        viewModel.refreshLocalPresets()
        if let displays = onFetchAvailableDisplays?() {
            viewModel.updateAvailableDisplays(displays)
        }
        let targetWindow = ensureWindow()
        NSApplication.shared.activate(ignoringOtherApps: true)
        if !hasPositionedWindow {
            targetWindow.center()
            hasPositionedWindow = true
        }
        if targetWindow.isMiniaturized {
            targetWindow.deminiaturize(nil)
        }
        targetWindow.makeKeyAndOrderFront(nil)
        if scrollToUpdate {
            viewModel.scrollToUpdateTrigger += 1
        }
    }

    /// 同步最新已连接显示器描述符列表至设置窗口视图模型。
    public func updateAvailableDisplays(_ screens: [ScreenDescriptor]) {
        viewModel.updateAvailableDisplays(from: screens)
    }

    /// 将最新采样的主题状态同步到设置窗口展示模型。
    public func updateTheme(_ theme: ThemeState) {
        viewModel.theme = theme
    }

    /// 将最新窗口双态模式同步到设置窗口展示模型。
    public func updateWindowMode(_ mode: WindowMode) {
        viewModel.windowMode = mode
    }

    /// 将菜单栏感知暂停状态同步到设置窗口展示模型。
    public func updateSensingPaused(_ paused: Bool) {
        viewModel.isSensingPaused = paused
    }

    /// 将最新持久化的用户偏好同步到设置窗口展示模型并刷新 CLI 探测路径。
    public func updatePreferences(_ preferences: UserPreferences) {
        viewModel.preferences = preferences
        viewModel.refreshDetectedCLIPaths()
    }

    /// 更新设置窗口展示的 Keychain 云端密钥配置存在状态。
    public func updateHasGeminiAPIKey(_ hasKey: Bool) {
        viewModel.hasGeminiAPIKey = hasKey
    }

    /// 同步软件更新状态机、失败阶段与失败版本元数据及当前环境自替换能力标记。
    public func updateAppUpdateStatus(
        _ status: AppUpdateStatus,
        canSelfInstall: Bool,
        failureStage: AppUpdateFailureStage? = nil,
        failedRelease: AppReleaseInfo? = nil
    ) {
        viewModel.updateStatus = status
        viewModel.canSelfInstallUpdate = canSelfInstall
        viewModel.updateFailureStage = failureStage
        viewModel.updateFailedRelease = failedRelease
    }

    /// 同步最新 Rust 插件摘要列表、本机工具链状态与可选托管缓存占用到原生设置视图模型。
    public func updatePluginState(
        plugins: [RustPluginSummary],
        toolchain: RustToolchainStatus,
        managedDiskUsageBytes: Int64? = nil
    ) {
        viewModel.updatePluginState(
            plugins: plugins,
            toolchain: toolchain,
            managedDiskUsageBytes: managedDiskUsageBytes
        )
    }

    /// 调起系统原生 NSOpenPanel 选择一个或多个工作区项目目录。
    public func presentWorkspaceOpenPanel() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.canCreateDirectories = false
        panel.message = AppConstants.settingsWorkspacePanelMessage
        panel.prompt = AppConstants.settingsWorkspacePanelPrompt
        if let hostWindow = window {
            panel.beginSheetModal(for: hostWindow) { [weak self] response in
                guard response == .OK else {
                    return
                }
                Task { @MainActor in
                    self?.viewModel.addWorkspacePaths(panel.urls.map(\.path))
                }
            }
            return
        }
        if panel.runModal() == .OK {
            viewModel.addWorkspacePaths(panel.urls.map(\.path))
        }
    }

    /// 懒加载并配置采用透明全高双栏风格的原生设置窗口并挂载重激活监听器。
    private func ensureWindow() -> NSWindow {
        if let existing = window {
            return existing
        }
        let rect = NSRect(
            x: 0,
            y: 0,
            width: AppConstants.settingsWindowWidth,
            height: AppConstants.settingsWindowHeight
        )
        let newWindow = NSWindow(
            contentRect: rect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        newWindow.title = AppConstants.settingsWindowTitle
        newWindow.titleVisibility = .hidden
        newWindow.titlebarAppearsTransparent = true
        let toolbar = NSToolbar(identifier: NSToolbar.Identifier(AppConstants.settingsWindowToolbarIdentifier))
        toolbar.showsBaselineSeparator = false
        newWindow.toolbar = toolbar
        newWindow.toolbarStyle = .unified
        newWindow.isMovableByWindowBackground = true
        newWindow.backgroundColor = NSColor(SettingsTheme.panel)
        newWindow.isReleasedWhenClosed = false
        newWindow.contentMinSize = NSSize(
            width: SettingsMetrics.windowMinSize.width,
            height: SettingsMetrics.windowMinSize.height
        )
        let restoredSavedFrame = newWindow.setFrameUsingName(AppConstants.settingsWindowAutosaveName)
        newWindow.setFrameAutosaveName(AppConstants.settingsWindowAutosaveName)
        hasPositionedWindow = restoredSavedFrame
        let containerView = NSView(frame: rect)
        let hostingView = NSHostingView(rootView: SettingsRootView(viewModel: viewModel))
        hostingView.sizingOptions = []
        hostingView.frame = containerView.bounds
        hostingView.autoresizingMask = [.width, .height]
        containerView.addSubview(hostingView)
        newWindow.contentView = containerView
        window = newWindow
        installReactivationObservers(for: newWindow)
        return newWindow
    }

    /// 订阅跨原生窗口发出的打开指定设置分页通知以便引导窗与方案导入窗一键跳转。
    private func installOpenTabObserver() {
        openTabObserver = NotificationCenter.default.addObserver(
            forName: Notification.Name(SettingsMetrics.openSettingsTabNotificationName),
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let rawTab = notification.userInfo?[SettingsMetrics.openSettingsTabUserInfoKey] as? String
            Task { @MainActor [weak self] in
                guard let self, let rawTab, let tab = SettingsTab(rawValue: rawTab) else {
                    return
                }
                self.showWindow(tab: tab)
            }
        }
    }

    /// 仅移除窗口重激活通知监听并保留跨窗口分页导航监听。
    private func removeActivationObservers() {
        for observer in activationObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        activationObservers.removeAll()
    }

    /// 订阅应用激活与窗口重获焦点事件以在从系统设置切回时自动静默刷新权限状态。
    private func installReactivationObservers(for targetWindow: NSWindow) {
        removeActivationObservers()
        let center = NotificationCenter.default
        let appObserver = center.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.schedulePermissionRefreshIfVisible()
            }
        }
        let keyObserver = center.addObserver(
            forName: NSWindow.didBecomeKeyNotification,
            object: targetWindow,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.schedulePermissionRefreshIfVisible()
            }
        }
        activationObservers = [appObserver, keyObserver]
    }

    /// 仅在设置窗口可见时经 300ms 防抖静默刷新全部系统权限状态。
    private func schedulePermissionRefreshIfVisible() {
        guard window?.isVisible == true else {
            return
        }
        reactivationDebounceTask?.cancel()
        let delayNanos = SettingsMetrics.timing.reactivateMs * AppConstants.nanosecondsPerMillisecond
        reactivationDebounceTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: delayNanos)
            guard !Task.isCancelled, let self, window?.isVisible == true else {
                return
            }
            viewModel.refreshPermissions()
            viewModel.refreshLaunchAtLoginStatus()
        }
    }
}
