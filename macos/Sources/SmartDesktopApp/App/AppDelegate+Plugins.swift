// 扩展 AppDelegate 装配 Rust 插件工具链探测、编译器、宿主、设置页回调与退出清理。
import AppKit
import Foundation
import SmartDesktopCollectors
import SmartDesktopCore

/// 封装启动期初始化完成的 Rust 插件工具链探测器、托管安装器、编译器、宿主与共享信号总线集合。
struct RustPluginRuntimeComponents {
    let signalBus: SignalBus
    let detector: RustToolchainDetector
    let managedToolchainInstaller: ManagedToolchainInstaller
    let compiler: RustPluginCompiler
    let host: RustPluginHost
}

/// 为 AppDelegate 扩展 Rust 插件运行时装配、设置页交互接线、休眠联动与退出安全清理能力。
extension AppDelegate {
    /// 初始化共享 SignalBus、探测器、托管安装器、编译器与注入 SQLite 仓储的 RustPluginHost。
    func buildRustPluginRuntime(database: SQLiteDatabase) -> RustPluginRuntimeComponents {
        let bus = SignalBus()
        let detector = RustToolchainDetector()
        let managedInstaller = ManagedToolchainInstaller()
        let pluginsDir = RustPluginCompiler.defaultPluginsDirectoryURL()
        let compiler = RustPluginCompiler(pluginsDirectoryURL: pluginsDir, detector: detector)
        let repository = PluginRepository(database: database)
        let host = RustPluginHost(
            pluginsDirectoryURL: pluginsDir,
            compiler: compiler,
            signalBus: bus,
            pluginRepository: repository
        )
        return RustPluginRuntimeComponents(
            signalBus: bus,
            detector: detector,
            managedToolchainInstaller: managedInstaller,
            compiler: compiler,
            host: host
        )
    }

    /// 绑定原生设置窗口「Rust 插件」分页的扫描、工具链探测清理、批准、启停、移除与打开目录回调。
    func bindPluginSettingsCallbacks() {
        settingsWindowController?.viewModel.onScanLocalPlugins = { [weak self] in
            guard let self, let host = rustPluginHost else {
                return ([], .unavailable())
            }
            let scan = await host.scanLocalPlugins()
            let diskUsage = await managedToolchainInstaller?.managedDiskUsageBytes() ?? 0
            settingsWindowController?.updatePluginState(
                plugins: scan.plugins,
                toolchain: scan.toolchain,
                managedDiskUsageBytes: diskUsage
            )
            return scan
        }
        bindToolchainSettingsCallbacks()
        bindPluginLifecycleSettingsCallbacks()
    }

    /// 绑定工具链重新探测、托管缓存磁盘统计与一键清理回调。
    private func bindToolchainSettingsCallbacks() {
        settingsWindowController?.viewModel.onRedetectToolchain = { [weak self] in
            guard let self, let host = rustPluginHost else {
                return (.unavailable(), 0)
            }
            let scan = await host.scanLocalPlugins()
            let diskUsage = await managedToolchainInstaller?.managedDiskUsageBytes() ?? 0
            settingsWindowController?.updatePluginState(
                plugins: scan.plugins,
                toolchain: scan.toolchain,
                managedDiskUsageBytes: diskUsage
            )
            return (scan.toolchain, diskUsage)
        }
        settingsWindowController?.viewModel.onCleanManagedToolchain = { [weak self] in
            guard let self, let host = rustPluginHost else {
                throw SmartDesktopError.internalError(AppConstants.bridgePluginHostUnavailableMessage)
            }
            if let installer = managedToolchainInstaller {
                try await installer.cleanManagedToolchain()
            }
            let scan = await host.scanLocalPlugins()
            let diskUsage = await managedToolchainInstaller?.managedDiskUsageBytes() ?? 0
            settingsWindowController?.updatePluginState(
                plugins: scan.plugins,
                toolchain: scan.toolchain,
                managedDiskUsageBytes: diskUsage
            )
            return (scan.toolchain, diskUsage)
        }
        settingsWindowController?.viewModel.onFetchManagedToolchainDiskUsage = { [weak self] in
            await self?.managedToolchainInstaller?.managedDiskUsageBytes() ?? 0
        }
    }

    /// 绑定单个 Rust 插件的批准、启停、删除与打开目录回调。
    private func bindPluginLifecycleSettingsCallbacks() {
        settingsWindowController?.viewModel.onApprovePlugin = { [weak self] id in
            guard let self, let host = rustPluginHost else {
                throw SmartDesktopError.internalError(AppConstants.bridgePluginHostUnavailableMessage)
            }
            let updated = try await host.approvePlugin(id: id)
            let plugins = await host.listPlugins()
            let toolchain = await host.currentToolchainStatus()
            settingsWindowController?.updatePluginState(plugins: plugins, toolchain: toolchain)
            return updated
        }
        settingsWindowController?.viewModel.onSetPluginEnabled = { [weak self] id, enabled in
            guard let self, let host = rustPluginHost else {
                throw SmartDesktopError.internalError(AppConstants.bridgePluginHostUnavailableMessage)
            }
            let updated = try await host.setPluginEnabled(id: id, enabled: enabled)
            let plugins = await host.listPlugins()
            let toolchain = await host.currentToolchainStatus()
            settingsWindowController?.updatePluginState(plugins: plugins, toolchain: toolchain)
            return updated
        }
        settingsWindowController?.viewModel.onRemovePlugin = { [weak self] id in
            guard let self, let host = rustPluginHost else {
                throw SmartDesktopError.internalError(AppConstants.bridgePluginHostUnavailableMessage)
            }
            try await host.removePlugin(id: id)
            let plugins = await host.listPlugins()
            let toolchain = await host.currentToolchainStatus()
            handlePluginRemovedOnMain(pluginId: id, plugins: plugins, toolchain: toolchain)
        }
        settingsWindowController?.viewModel.onOpenPluginsDirectory = { [weak self] in
            self?.openPluginsDirectoryInFinder()
        }
    }

    /// 在应用启动后异步探测本机 Rust 工具链、托管缓存占用并扫描本地 Plugins 目录。
    func startPluginRuntime() {
        guard let host = rustPluginHost else {
            return
        }
        Task { [weak self] in
            let scan = await host.scanLocalPlugins()
            let diskUsage = await self?.managedToolchainInstaller?.managedDiskUsageBytes() ?? 0
            self?.syncPluginStateToStoreAndCanvas(
                plugins: scan.plugins,
                toolchain: scan.toolchain,
                managedDiskUsageBytes: diskUsage
            )
        }
    }

    /// 在应用退出前以有界同步等待确保全部 Rust 插件子进程按 SIGTERM 到 SIGKILL 清理完毕。
    func teardownPluginRuntime() {
        guard let host = rustPluginHost else {
            return
        }
        let semaphore = DispatchSemaphore(value: 0)
        Task.detached(priority: .userInitiated) {
            await host.stopAll()
            semaphore.signal()
        }
        _ = semaphore.wait(timeout: .now() + AppConstants.pluginTerminateWaitSeconds)
    }

    /// 在主线程同步最新插件列表、工具链状态与可选托管缓存占用至状态服务、设置页与 Web 画布。
    @MainActor
    func syncPluginStateToStoreAndCanvas(
        plugins: [RustPluginSummary],
        toolchain: RustToolchainStatus,
        managedDiskUsageBytes: Int64? = nil
    ) {
        if let service = stateService,
           let payload = service.updatePluginStateIfChanged(plugins: plugins, rustToolchain: toolchain) {
            bridgeRouter?.pushPluginStateChanged(payload)
        }
        settingsWindowController?.updatePluginState(
            plugins: plugins,
            toolchain: toolchain,
            managedDiskUsageBytes: managedDiskUsageBytes
        )
    }

    /// 在主线程清理已移除插件的桌面绑定组件、内存信号并按需向画布与设置页广播最新权威状态。
    @MainActor
    private func handlePluginRemovedOnMain(
        pluginId: String,
        plugins: [RustPluginSummary],
        toolchain: RustToolchainStatus
    ) {
        if let service = stateService {
            let hadPlugin = service.currentSnapshot().plugins.contains { $0.id == pluginId }
            _ = try? service.removePluginData(pluginId: pluginId, removeBoundWidgets: true)
            let changedPayload = service.updatePluginStateIfChanged(plugins: plugins, rustToolchain: toolchain)
            if let payload = changedPayload ?? (hadPlugin ? PluginStateChangedPayload(plugins: plugins, rustToolchain: toolchain) : nil) {
                bridgeRouter?.pushPluginStateChanged(payload)
            }
            bridgeRouter?.pushStateSnapshot(service.currentSnapshot())
        }
        settingsWindowController?.updatePluginState(plugins: plugins, toolchain: toolchain)
    }

    /// 确保本地 Plugins 目录存在并在 macOS Finder 中打开供开发者放置本地插件。
    private func openPluginsDirectoryInFinder() {
        let dir = rustPluginHost?.pluginsDirectoryURL ?? RustPluginCompiler.defaultPluginsDirectoryURL()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        NSWorkspace.shared.open(dir)
    }
}
