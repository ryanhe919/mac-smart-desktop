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
    }

    /// 销毁控制器前移除全部窗口激活通知观察者并取消未执行的防抖任务。
    deinit {
        reactivationDebounceTask?.cancel()
        for observer in activationObservers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    /// 显式释放通知观察者与防抖任务供应用退出时安全清场。
    public func teardown() {
        reactivationDebounceTask?.cancel()
        reactivationDebounceTask = nil
        for observer in activationObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        activationObservers.removeAll()
    }

    /// 刷新 CLI、诊断、开机自启、可选显示器与系统权限状态并前置展示原生设置窗口。
    public func showWindow(tab: SettingsTab? = nil) {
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
        NSApplication.shared.activate()
        if !hasPositionedWindow {
            targetWindow.center()
            hasPositionedWindow = true
        }
        targetWindow.makeKeyAndOrderFront(nil)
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

    /// 同步软件更新状态机与当前环境是否支持原地替换安装的能力标记。
    public func updateAppUpdateStatus(_ status: AppUpdateStatus, canSelfInstall: Bool) {
        viewModel.updateStatus = status
        viewModel.canSelfInstallUpdate = canSelfInstall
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

    /// 将内部视图模型的偏好、工作区与 AI 通道回调转发至控制器对外闭包。
    private func bindViewModelCallbacks() {
        viewModel.onCommitPreferences = { [weak self] updated in
            self?.onPreferencesChanged?(updated)
        }
        viewModel.onPickWorkspaceDirectories = { [weak self] in
            self?.presentWorkspaceOpenPanel()
        }
        viewModel.onSaveGeminiAPIKey = { [weak self] key in
            try self?.onSaveGeminiAPIKey?(key)
        }
        viewModel.onDeleteGeminiAPIKey = { [weak self] in
            try self?.onDeleteGeminiAPIKey?()
        }
        viewModel.onTestConnections = { [weak self] in
            await self?.onTestConnections?() ?? []
        }
        viewModel.onFetchLocalModels = { [weak self] prefs in
            try await self?.onFetchLocalModels?(prefs) ?? []
        }
        bindRuntimeCallbacks()
    }

    /// 将诊断导出、剪贴板、向导重开、感知刷新与外观刷新回调转发至外部闭包。
    private func bindRuntimeCallbacks() {
        viewModel.onFetchDiagnostics = { [weak self] in
            self?.onFetchDiagnostics?() ?? .empty
        }
        viewModel.onExportDiagnosticsSummary = { [weak self] in
            self?.onExportDiagnosticsSummary?() ?? ""
        }
        viewModel.onOpenLogsDirectory = { [weak self] in
            self?.onOpenLogsDirectory?()
        }
        viewModel.onCopyToClipboard = { text in
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
        viewModel.onReopenOnboarding = { [weak self] in
            self?.onReopenOnboarding?()
        }
        viewModel.onRefreshSignals = { [weak self] in
            self?.onRefreshSignals?()
        }
        viewModel.onRefreshAppearance = { [weak self] in
            self?.onRefreshAppearance?()
        }
        viewModel.onRestorePreviousWallpaper = { [weak self] in
            try await self?.onRestorePreviousWallpaper?() ?? false
        }
        viewModel.onCheckPreviousWallpaper = { [weak self] in
            await self?.onCheckPreviousWallpaper?() ?? false
        }
        bindUpdateCallbacks()
    }

    /// 将软件更新检查、下载、重启安装、跳过版本与打开发布页回调转发至外部闭包。
    private func bindUpdateCallbacks() {
        viewModel.onCheckForUpdates = { [weak self] in
            self?.onCheckForUpdates?()
        }
        viewModel.onDownloadUpdate = { [weak self] in
            self?.onDownloadUpdate?()
        }
        viewModel.onInstallUpdate = { [weak self] in
            self?.onInstallUpdate?()
        }
        viewModel.onOpenReleasePage = { [weak self] in
            self?.onOpenReleasePage?()
        }
        viewModel.onVersionSkipped = { [weak self] version in
            self?.onVersionSkipped?(version)
        }
        bindPluginCallbacks()
    }

    /// 将 Rust 插件扫描、工具链探测与托管缓存清理及生命周期操作回调转发至外部闭包。
    private func bindPluginCallbacks() {
        viewModel.onScanLocalPlugins = { [weak self] in
            await self?.onScanLocalPlugins?() ?? ([], .unavailable())
        }
        viewModel.onRedetectToolchain = { [weak self] in
            await self?.onRedetectToolchain?() ?? (.unavailable(), 0)
        }
        viewModel.onCleanManagedToolchain = { [weak self] in
            guard let handler = self?.onCleanManagedToolchain else {
                throw SmartDesktopError.internalError(AppConstants.bridgePluginHostUnavailableMessage)
            }
            return try await handler()
        }
        viewModel.onFetchManagedToolchainDiskUsage = { [weak self] in
            await self?.onFetchManagedToolchainDiskUsage?() ?? 0
        }
        viewModel.onApprovePlugin = { [weak self] id in
            guard let handler = self?.onApprovePlugin else {
                throw SmartDesktopError.internalError(AppConstants.bridgePluginHostUnavailableMessage)
            }
            return try await handler(id)
        }
        viewModel.onSetPluginEnabled = { [weak self] id, enabled in
            guard let handler = self?.onSetPluginEnabled else {
                throw SmartDesktopError.internalError(AppConstants.bridgePluginHostUnavailableMessage)
            }
            return try await handler(id, enabled)
        }
        viewModel.onRemovePlugin = { [weak self] id in
            try await self?.onRemovePlugin?(id)
        }
        viewModel.onOpenPluginsDirectory = { [weak self] in
            self?.onOpenPluginsDirectory?()
        }
        bindMemoryCallbacks()
    }

    /// 将 AI 偏好记忆读取、单条删除与一键清空回调转发至外部状态服务闭包。
    private func bindMemoryCallbacks() {
        viewModel.onFetchUserMemories = { [weak self] in
            self?.onFetchUserMemories?() ?? []
        }
        viewModel.onDeleteUserMemory = { [weak self] key in
            try self?.onDeleteUserMemory?(key) ?? []
        }
        viewModel.onClearUserMemories = { [weak self] in
            try self?.onClearUserMemories?() ?? []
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
        newWindow.setFrameAutosaveName(AppConstants.settingsWindowAutosaveName)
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

    /// 订阅应用激活与窗口重获焦点事件以在从系统设置切回时自动静默刷新权限状态。
    private func installReactivationObservers(for targetWindow: NSWindow) {
        teardown()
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
