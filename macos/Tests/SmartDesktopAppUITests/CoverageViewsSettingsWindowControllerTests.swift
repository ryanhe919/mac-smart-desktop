// 覆盖 SettingsWindowController 全量状态同步、外部回调转发、未绑定插件错误处理与重激活防抖刷新。
import AppKit
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing
@testable import SmartDesktopApp

/// 为 CoverageViewsRoot 扩展设置窗口控制器生命周期、回调接线与重激活权限防抖测试套件。
extension CoverageViewsRoot {
    /// 验证 SettingsWindowController 全量更新方法、外部闭包转发、缺省宿主报错与重激活刷新。
    @Suite(.serialized)
    @MainActor
    struct SettingsWindowControllerTests {
        /// 验证 SettingsWindowController 全量状态同步、外部回调转发、窗口复用与激活防抖刷新。
        @Test
        func settingsWindowControllerForwardsAllCallbacksAndRefreshesOnReactivation() async throws {
            _ = NSApplication.shared
            let mock = MockSystemPermissionService(baseStates: MockSystemPermissionService.allGrantedStates())
            let controller = SettingsWindowController(
                permissionService: mock,
                launchAtLoginService: CoverageStubLaunchAtLoginService()
            )
            defer { controller.teardown() }

            var flags = ControllerCallbackFlags()
            wireSettingsControllerCallbacks(controller, flags: &flags)

            controller.updateAvailableDisplays([
                ScreenDescriptor(
                    displayId: AppUITestConstants.covDisplayPrimaryId,
                    name: AppUITestConstants.covDisplayPrimaryName,
                    frame: ScreenRect(minX: 0, minY: 0, width: 1440, height: 900),
                    visibleFrame: ScreenRect(minX: 0, minY: 0, width: 1440, height: 875),
                    isPrimary: true
                ),
            ])
            controller.updateTheme(CoverageViewsRenderSupport.makeTheme(appearance: .light))
            controller.updateWindowMode(.hud)
            controller.updateSensingPaused(true)
            controller.updatePreferences(UserPreferences(workspaceRoots: [AppUITestConstants.settingsWorkspaceOne]))
            controller.updateHasGeminiAPIKey(true)
            controller.updateAppUpdateStatus(.checking, canSelfInstall: false)
            controller.updatePluginState(plugins: [], toolchain: .unavailable(), managedDiskUsageBytes: 1_024)

            #expect(controller.viewModel.windowMode == .hud)
            #expect(controller.viewModel.isSensingPaused == true)
            #expect(controller.viewModel.hasGeminiAPIKey == true)
            #expect(controller.viewModel.canSelfInstallUpdate == false)
            #expect(controller.viewModel.managedToolchainDiskUsageBytes == 1_024)

            try await exerciseControllerCallbacks(controller, flags: &flags)
            try await exerciseSettingsWindowReactivation(controller, mock: mock)
        }

        /// 验证 SettingsWindowController 在未注入插件宿主闭包时调用清理、批准、启停均返回明确内部错误。
        @Test
        func settingsWindowControllerThrowsWhenPluginHandlersUnbound() async {
            let controller = SettingsWindowController(
                permissionService: MockSystemPermissionService(baseStates: MockSystemPermissionService.allGrantedStates()),
                launchAtLoginService: CoverageStubLaunchAtLoginService()
            )
            defer { controller.teardown() }

            await #expect(throws: SmartDesktopError.self) {
                _ = try await controller.viewModel.onCleanManagedToolchain?()
            }
            await #expect(throws: SmartDesktopError.self) {
                _ = try await controller.viewModel.onApprovePlugin?("missing-plugin")
            }
            await #expect(throws: SmartDesktopError.self) {
                _ = try await controller.viewModel.onSetPluginEnabled?("missing-plugin", true)
            }
            let scanResult = await controller.viewModel.onScanLocalPlugins?()
            #expect(scanResult?.plugins.isEmpty == true)
            let redetectResult = await controller.viewModel.onRedetectToolchain?()
            #expect(redetectResult?.diskUsageBytes == 0)
            let diskUsage = await controller.viewModel.onFetchManagedToolchainDiskUsage?()
            #expect(diskUsage == 0)
        }

        /// 绑定 SettingsWindowController 的全部外部回调以记录转发命中计数。
        private func wireSettingsControllerCallbacks(
            _ controller: SettingsWindowController,
            flags: inout ControllerCallbackFlags
        ) {
            let box = CallbackRecorderBox()
            flags.box = box
            controller.onPreferencesChanged = { _ in box.prefsChanged += 1 }
            controller.onSaveGeminiAPIKey = { _ in box.savedKey += 1 }
            controller.onDeleteGeminiAPIKey = { box.deletedKey += 1 }
            controller.onTestConnections = {
                box.testedConn += 1
                return []
            }
            controller.onFetchLocalModels = { _ in
                box.fetchedModels += 1
                return ["qwen2.5"]
            }
            controller.onFetchDiagnostics = {
                box.fetchedDiag += 1
                return .empty
            }
            controller.onExportDiagnosticsSummary = {
                box.exportedDiag += 1
                return AppUITestConstants.covDiagSummaryText
            }
            controller.onOpenLogsDirectory = { box.openedLogs += 1 }
            controller.onReopenOnboarding = { box.reopenedOnboarding += 1 }
            controller.onRefreshSignals = { box.refreshedSignals += 1 }
            controller.onRefreshAppearance = { box.refreshedAppearance += 1 }
            controller.onRestorePreviousWallpaper = {
                box.restoredWallpaper += 1
                return true
            }
            controller.onCheckPreviousWallpaper = {
                box.checkedWallpaper += 1
                return true
            }
            controller.onFetchAvailableDisplays = {
                [(id: AppUITestConstants.covDisplayPrimaryId, name: AppUITestConstants.covDisplayPrimaryName)]
            }
            wireUpdatePluginAndMemoryCallbacks(controller, box: box)
        }

        /// 绑定更新、插件与 AI 记忆三类外部回调至共享计数器。
        private func wireUpdatePluginAndMemoryCallbacks(
            _ controller: SettingsWindowController,
            box: CallbackRecorderBox
        ) {
            controller.onCheckForUpdates = { box.checkedUpdates += 1 }
            controller.onDownloadUpdate = { box.downloadedUpdate += 1 }
            controller.onInstallUpdate = { box.installedUpdate += 1 }
            controller.onOpenReleasePage = { box.openedRelease += 1 }
            controller.onVersionSkipped = { _ in box.skippedVersion += 1 }
            controller.onScanLocalPlugins = {
                box.scannedPlugins += 1
                return ([], .unavailable())
            }
            controller.onRedetectToolchain = {
                box.redetectedToolchain += 1
                return (.unavailable(), 512)
            }
            controller.onCleanManagedToolchain = {
                box.cleanedToolchain += 1
                return (.unavailable(), 0)
            }
            controller.onFetchManagedToolchainDiskUsage = {
                box.fetchedDiskUsage += 1
                return 2_048
            }
            let dummyPlugin = CoverageViewsRenderSupport.makePluginSummary(
                id: AppUITestConstants.covPluginIdRunning,
                name: "测试插件",
                status: .running,
                approvalState: .approved,
                enabled: true
            )
            controller.onApprovePlugin = { _ in
                box.approvedPlugin += 1
                return dummyPlugin
            }
            controller.onSetPluginEnabled = { _, _ in
                box.toggledPlugin += 1
                return dummyPlugin
            }
            controller.onRemovePlugin = { _ in box.removedPlugin += 1 }
            controller.onOpenPluginsDirectory = { box.openedPluginsDir += 1 }
            controller.onFetchUserMemories = {
                box.fetchedMemories += 1
                return []
            }
            controller.onDeleteUserMemory = { _ in
                box.deletedMemory += 1
                return []
            }
            controller.onClearUserMemories = {
                box.clearedMemories += 1
                return []
            }
        }

        /// 逐项调用视图模型转发闭包并验证全部外部回调均准确触发。
        private func exerciseControllerCallbacks(
            _ controller: SettingsWindowController,
            flags: inout ControllerCallbackFlags
        ) async throws {
            let vm = controller.viewModel
            vm.onCommitPreferences?(vm.preferences)
            try vm.onSaveGeminiAPIKey?(AppUITestConstants.covGeminiTestKey)
            try vm.onDeleteGeminiAPIKey?()
            _ = await vm.onTestConnections?()
            _ = try await vm.onFetchLocalModels?(vm.preferences.ai)
            _ = vm.onFetchDiagnostics?()
            _ = vm.onExportDiagnosticsSummary?()
            vm.onOpenLogsDirectory?()
            vm.onCopyToClipboard?(AppUITestConstants.covDiagSummaryText)
            vm.onReopenOnboarding?()
            vm.onRefreshSignals?()
            vm.onRefreshAppearance?()
            _ = try await vm.onRestorePreviousWallpaper?()
            _ = await vm.onCheckPreviousWallpaper?()
            vm.onCheckForUpdates?()
            vm.onDownloadUpdate?()
            vm.onInstallUpdate?()
            vm.onOpenReleasePage?()
            vm.onVersionSkipped?(AppUITestConstants.covUpdateVersion)
            _ = await vm.onScanLocalPlugins?()
            _ = await vm.onRedetectToolchain?()
            _ = try await vm.onCleanManagedToolchain?()
            _ = await vm.onFetchManagedToolchainDiskUsage?()
            _ = try await vm.onApprovePlugin?(AppUITestConstants.covPluginIdRunning)
            _ = try await vm.onSetPluginEnabled?(AppUITestConstants.covPluginIdRunning, false)
            try await vm.onRemovePlugin?(AppUITestConstants.covPluginIdRunning)
            vm.onOpenPluginsDirectory?()
            _ = vm.onFetchUserMemories?()
            _ = try vm.onDeleteUserMemory?(AppUITestConstants.covMemoryKeyOne)
            _ = try vm.onClearUserMemories?()

            let box = try #require(flags.box)
            #expect(box.prefsChanged == 1)
            #expect(box.savedKey == 1)
            #expect(box.deletedKey == 1)
            #expect(box.testedConn == 1)
            #expect(box.fetchedModels == 1)
            #expect(box.openedLogs == 1)
            #expect(box.reopenedOnboarding == 1)
            #expect(box.refreshedSignals == 1)
            #expect(box.refreshedAppearance == 1)
            #expect(box.restoredWallpaper == 1)
            #expect(box.checkedUpdates == 1)
            #expect(box.downloadedUpdate == 1)
            #expect(box.installedUpdate == 1)
            #expect(box.openedRelease == 1)
            #expect(box.skippedVersion == 1)
            #expect(box.approvedPlugin == 1)
            #expect(box.toggledPlugin == 1)
            #expect(box.removedPlugin == 1)
            #expect(box.openedPluginsDir == 1)
            #expect(box.deletedMemory == 1)
            #expect(box.clearedMemories == 1)
        }

        /// 验证设置窗口展示、复用及激活防抖刷新权限与登录项状态流程。
        private func exerciseSettingsWindowReactivation(
            _ controller: SettingsWindowController,
            mock: MockSystemPermissionService
        ) async throws {
            let existing = Set(NSApplication.shared.windows.map(ObjectIdentifier.init))
            controller.showWindow(tab: .diagnostics)
            controller.showWindow(tab: .presets)
            let window = try #require(
                NSApplication.shared.windows.first {
                    !existing.contains(ObjectIdentifier($0)) && $0.title == AppConstants.settingsWindowTitle
                }
            )
            window.animationBehavior = .none
            defer {
                CoverageViewsRenderSupport.teardownOffscreenWindow(window)
            }
            let beforeRefreshCount = mock.recordedRefreshes().count
            NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: NSApplication.shared)
            NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window)
            CoverageViewsRenderSupport.pumpRunLoop(seconds: 0.05)
            let refreshedAfterDebounce = await CoverageViewsRenderSupport.waitUntil {
                CoverageViewsRenderSupport.pumpRunLoop(seconds: 0.015)
                return mock.recordedRefreshes().count >= beforeRefreshCount + 1
            }
            #expect(refreshedAfterDebounce)
        }
    }
}

/// 持有设置窗口控制器回调计数记录引用的轻量包装容器。
@MainActor
private struct ControllerCallbackFlags {
    var box: CallbackRecorderBox?
}

/// 记录 SettingsWindowController 各外部回调命中次数的可变引用计数器。
@MainActor
private final class CallbackRecorderBox {
    var prefsChanged = 0
    var savedKey = 0
    var deletedKey = 0
    var testedConn = 0
    var fetchedModels = 0
    var fetchedDiag = 0
    var exportedDiag = 0
    var openedLogs = 0
    var reopenedOnboarding = 0
    var refreshedSignals = 0
    var refreshedAppearance = 0
    var restoredWallpaper = 0
    var checkedWallpaper = 0
    var checkedUpdates = 0
    var downloadedUpdate = 0
    var installedUpdate = 0
    var openedRelease = 0
    var skippedVersion = 0
    var scannedPlugins = 0
    var redetectedToolchain = 0
    var cleanedToolchain = 0
    var fetchedDiskUsage = 0
    var approvedPlugin = 0
    var toggledPlugin = 0
    var removedPlugin = 0
    var openedPluginsDir = 0
    var fetchedMemories = 0
    var deletedMemory = 0
    var clearedMemories = 0
}
