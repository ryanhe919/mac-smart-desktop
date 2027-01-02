// 覆盖 AppDelegate 的 Rust 插件、桌面方案与应用更新三大扩展回调及异常分支。
import AppKit
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopApp

/// 验证 AppDelegate 插件、方案与更新扩展的正常编排与依赖缺失错误处理。
@MainActor
extension CoverageCoreRoot {
    /// 验证 AppDelegate 插件、方案与应用更新扩展测试套件。
    @Suite(.serialized)
    @MainActor
    struct AppDelegatePluginsPresetsUpdateTests {
        /// 验证插件设置回调在宿主缺失时返回空状态或抛出明确领域错误，宿主存在时完整执行。
        @Test("AppDelegate plugin callbacks cover nil host errors and real isolated lifecycle")
        func pluginCallbacksLifecycleAndErrors() async throws {
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            let (delegate, _, sink) = try CoverageCoreSupport.makeIsolatedAppDelegate(tempRoot: tempRoot)
            defer { CoverageCoreSupport.teardown(delegate) }
            delegate.bindPluginSettingsCallbacks()
            let savedHost = delegate.rustPluginHost
            delegate.rustPluginHost = nil
            let emptyScan = await delegate.settingsWindowController?.viewModel.onScanLocalPlugins?()
            #expect(emptyScan?.0.isEmpty == true)
            let emptyDetect = await delegate.settingsWindowController?.viewModel.onRedetectToolchain?()
            #expect(emptyDetect?.1 == 0)
            await #expect(throws: SmartDesktopError.self) {
                _ = try await delegate.settingsWindowController?.viewModel.onCleanManagedToolchain?()
            }
            await #expect(throws: SmartDesktopError.self) {
                _ = try await delegate.settingsWindowController?.viewModel.onApprovePlugin?(AppUITestConstants.covCorePluginId)
            }
            await #expect(throws: SmartDesktopError.self) {
                _ = try await delegate.settingsWindowController?.viewModel.onSetPluginEnabled?(
                    AppUITestConstants.covCorePluginId,
                    true
                )
            }
            await #expect(throws: SmartDesktopError.self) {
                try await delegate.settingsWindowController?.viewModel.onRemovePlugin?(AppUITestConstants.covCorePluginId)
            }
            delegate.rustPluginHost = savedHost
            let realScan = await delegate.settingsWindowController?.viewModel.onScanLocalPlugins?()
            #expect(realScan != nil)
            let redetect = await delegate.settingsWindowController?.viewModel.onRedetectToolchain?()
            #expect(redetect != nil)
            let cleaned = try await delegate.settingsWindowController?.viewModel.onCleanManagedToolchain?()
            #expect(cleaned?.1 == 0)
            let usage = await delegate.settingsWindowController?.viewModel.onFetchManagedToolchainDiskUsage?() ?? -1
            #expect(usage == 0)
            await #expect(throws: Error.self) {
                _ = try await delegate.settingsWindowController?.viewModel.onApprovePlugin?(
                    AppUITestConstants.covCoreMissingPluginId
                )
            }
            await #expect(throws: Error.self) {
                _ = try await delegate.settingsWindowController?.viewModel.onSetPluginEnabled?(
                    AppUITestConstants.covCoreMissingPluginId,
                    false
                )
            }
            await #expect(throws: Error.self) {
                try await delegate.settingsWindowController?.viewModel.onRemovePlugin?(AppUITestConstants.covCoreMissingPluginId)
            }
            let countBeforeStart = sink.sentJSONs.count
            delegate.startPluginRuntime()
            let pushed = await CoverageCoreSupport.waitUntil { sink.sentJSONs.count > countBeforeStart }
            #expect(pushed)
        }

        /// 验证方案扩展支持访达文件排队与消费、导出回调、撤销保护集扩展与本地方案删除错误。
        @Test("AppDelegate preset callbacks handle Finder open URLs, pending queue, and sync")
        func presetCallbacksOpenURLsAndSync() async throws {
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            let (delegate, service, sink) = try CoverageCoreSupport.makeIsolatedAppDelegate(tempRoot: tempRoot)
            defer {
                delegate.presetWindowController?.closeActiveWindow()
                CoverageCoreSupport.teardown(delegate)
            }
            let ignoredURL = tempRoot.appendingPathComponent(AppUITestConstants.covCoreNonPresetFileName)
            let presetURL = tempRoot.appendingPathComponent(AppUITestConstants.covCorePresetFileName)
            let savedController = delegate.presetWindowController
            delegate.presetWindowController = nil
            #expect(delegate.presetCoordinator == nil)
            delegate.bindPresetCallbacks()
            delegate.syncPresetsStateToSettings()
            delegate.application(NSApplication.shared, open: [ignoredURL])
            #expect(delegate.pendingOpenedPresetURLs.isEmpty)
            delegate.application(NSApplication.shared, open: [presetURL])
            #expect(delegate.pendingOpenedPresetURLs == [presetURL])
            delegate.presetWindowController = savedController
            #expect(delegate.presetCoordinator != nil)
            delegate.bindPresetCallbacks()
            delegate.drainPendingOpenedPresetURLs()
            #expect(delegate.pendingOpenedPresetURLs.isEmpty)
            delegate.presetWindowController?.closeActiveWindow()
            delegate.application(NSApplication.shared, open: [presetURL])
            delegate.presetWindowController?.closeActiveWindow()
            delegate.presetCoordinator?.onSnapshotUpdated?(service.currentSnapshot())
            #expect(!sink.sentJSONs.isEmpty)
            delegate.presetCoordinator?.onPluginStateUpdated?([], .unavailable())
            delegate.presetCoordinator?.onPreferencesUpdated?(service.currentPreferences())
            delegate.presetCoordinator?.onLibraryStateChanged?()
            delegate.bridgeRouter?.onExportPresetWidgets?([])
            delegate.presetWindowController?.closeActiveWindow()
            delegate.statusBarController?.onExportPreset?()
            delegate.presetWindowController?.closeActiveWindow()
            #expect(throws: Error.self) {
                try delegate.presetCoordinator?.deleteLocalPreset(presetId: AppUITestConstants.covCoreMissingPresetId)
            }
            let undoResult = try await delegate.presetCoordinator?.undoLastImport()
            #expect(undoResult == nil)
        }

        /// 验证更新扩展装配、回调绑定、状态同步菜单栏、手动检查、跳过版本与退出清理。
        @Test("AppDelegate update callbacks sync status, run manual check, download, and skip")
        func updateCallbacksAndStatusSync() async throws {
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            let releaseJSON = try UpdateTestFixtures.makeReleaseJSON(tag: "v\(AppUITestConstants.covCoreUpdateVersionNew)")
            let transport = MockUpdateHTTPTransport { _ in
                (releaseJSON, AppUITestConstants.covCoreUpdateHTTPStatusOK)
            }
            let (delegate, _, _) = try CoverageCoreSupport.makeIsolatedAppDelegate(
                tempRoot: tempRoot,
                updateTransport: transport
            )
            defer { CoverageCoreSupport.teardown(delegate) }
            let isolatedUpdate = delegate.updateService
            delegate.updateService = nil
            delegate.bindUpdateCallbacks()
            delegate.assembleUpdateService()
            #expect(delegate.updateService != nil)
            delegate.updateService = isolatedUpdate
            delegate.bindUpdateCallbacks()
            delegate.startUpdateRuntime()
            delegate.settingsWindowController?.viewModel.onCheckForUpdates?()
            let availableReached = await CoverageCoreSupport.waitUntil {
                guard let status = delegate.updateService?.status else {
                    return false
                }
                if case .available = status {
                    return true
                }
                return false
            }
            #expect(availableReached)
            delegate.settingsWindowController?.viewModel.onVersionSkipped?(AppUITestConstants.covCoreUpdateSkipVersion)
            let isSkippedUpToDate: Bool = {
                guard let status = delegate.updateService?.status else {
                    return false
                }
                if case .upToDate = status {
                    return true
                }
                return false
            }()
            #expect(isSkippedUpToDate)
            delegate.settingsWindowController?.viewModel.onInstallUpdate?()
            delegate.settingsWindowController?.viewModel.onCheckForUpdates?()
            let availableAgain = await CoverageCoreSupport.waitUntil {
                guard let status = delegate.updateService?.status else {
                    return false
                }
                if case .available = status {
                    return true
                }
                return false
            }
            #expect(availableAgain)
            delegate.settingsWindowController?.viewModel.onDownloadUpdate?()
            let downloadProcessed = await CoverageCoreSupport.waitUntil {
                guard let status = delegate.updateService?.status else {
                    return false
                }
                if case .failed = status {
                    return true
                }
                return false
            }
            #expect(downloadProcessed)
            delegate.statusBarController?.onCheckForUpdates?()
            delegate.settingsWindowController?.teardown()
            delegate.teardownUpdateRuntime()
        }
    }
}
