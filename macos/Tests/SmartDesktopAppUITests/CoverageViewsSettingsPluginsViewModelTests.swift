// 覆盖 SettingsViewModel+Plugins 与 SettingsViewModel+Presets 全方法、错误降级与防重入路径。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopApp

/// 为 CoverageViewsRoot 扩展插件与方案设置视图模型测试套件。
extension CoverageViewsRoot {
    /// 验证 Rust 插件与方案管理两大 SettingsViewModel 扩展的全部状态流转、格式化与错误处理分支。
    @Suite(.serialized)
    @MainActor
    struct SettingsPluginsViewModelTests {
        /// 验证工具链状态更新、托管缓存字节格式化、异步磁盘刷新与防重入重新探测全路径。
        @Test
        func pluginViewModelUpdatesToolchainFormatsDiskUsageAndRedetects() async {
            let viewModel = CoverageViewsRenderSupport.makeSettingsViewModel()
            #expect(viewModel.formattedManagedToolchainDiskUsage == RustPluginSettingsText.toolchainManagedCacheEmpty)

            let readyToolchain = makeToolchain(available: true, source: .managed, wasmReady: true)
            viewModel.updatePluginState(
                plugins: [],
                toolchain: readyToolchain,
                managedDiskUsageBytes: -10
            )
            #expect(viewModel.managedToolchainDiskUsageBytes == 0)
            #expect(viewModel.formattedManagedToolchainDiskUsage == RustPluginSettingsText.toolchainManagedCacheEmpty)

            viewModel.updatePluginState(
                plugins: [],
                toolchain: readyToolchain,
                managedDiskUsageBytes: AppUITestConstants.covPluginCacheKBBytes
            )
            #expect(viewModel.formattedManagedToolchainDiskUsage.contains("KB"))

            viewModel.updatePluginState(
                plugins: [],
                toolchain: readyToolchain,
                managedDiskUsageBytes: AppUITestConstants.covPluginCacheMBBytes
            )
            #expect(viewModel.formattedManagedToolchainDiskUsage.contains("MB"))

            viewModel.refreshManagedToolchainDiskUsage()
            viewModel.onFetchManagedToolchainDiskUsage = { AppUITestConstants.covPluginCacheKBBytes }
            viewModel.refreshManagedToolchainDiskUsage()
            let diskRefreshed = await CoverageViewsRenderSupport.waitUntil {
                viewModel.managedToolchainDiskUsageBytes == AppUITestConstants.covPluginCacheKBBytes
            }
            #expect(diskRefreshed)

            viewModel.onRedetectToolchain = { (readyToolchain, AppUITestConstants.covPluginCacheMBBytes) }
            viewModel.redetectRustToolchain()
            viewModel.redetectRustToolchain()
            let redetectedReady = await CoverageViewsRenderSupport.waitUntil {
                !viewModel.isRedetectingToolchain
                    && viewModel.toolchainNotice == RustPluginSettingsText.toolchainRedetectedReadyNotice
                    && !viewModel.toolchainNoticeIsError
            }
            #expect(redetectedReady)

            let missingToolchain = makeToolchain(available: false, source: nil, wasmReady: false)
            viewModel.onRedetectToolchain = { (missingToolchain, 0) }
            viewModel.redetectRustToolchain()
            let redetectedMissing = await CoverageViewsRenderSupport.waitUntil {
                !viewModel.isRedetectingToolchain
                    && viewModel.toolchainNotice == RustPluginSettingsText.toolchainRedetectedMissingNotice
                    && viewModel.toolchainNoticeIsError
            }
            #expect(redetectedMissing)
        }

        /// 验证清理托管工具链缓存的成功、SmartDesktopError、普通 Error 与防重入分支。
        @Test
        func pluginViewModelCleanManagedToolchainHandlesSuccessAndErrors() async {
            let viewModel = CoverageViewsRenderSupport.makeSettingsViewModel()
            let readyToolchain = makeToolchain(available: true, source: .system, wasmReady: false)

            viewModel.onCleanManagedToolchain = { (readyToolchain, 0) }
            viewModel.cleanManagedToolchainCache()
            viewModel.cleanManagedToolchainCache()
            let cleaned = await CoverageViewsRenderSupport.waitUntil {
                !viewModel.isCleaningManagedToolchain
                    && viewModel.toolchainNotice == RustPluginSettingsText.toolchainCacheCleanedNotice
                    && !viewModel.toolchainNoticeIsError
            }
            #expect(cleaned)

            viewModel.onCleanManagedToolchain = {
                throw SmartDesktopError.internalError(AppUITestConstants.covPluginErrorMsg)
            }
            viewModel.cleanManagedToolchainCache()
            let domainFailed = await CoverageViewsRenderSupport.waitUntil {
                !viewModel.isCleaningManagedToolchain
                    && viewModel.toolchainNotice == SmartDesktopError.internalError(AppUITestConstants.covPluginErrorMsg).userMessage
                    && viewModel.toolchainNoticeIsError
            }
            #expect(domainFailed)

            viewModel.onCleanManagedToolchain = {
                throw NSError(domain: "QA", code: 500, userInfo: [NSLocalizedDescriptionKey: AppUITestConstants.covPluginErrorMsg])
            }
            viewModel.cleanManagedToolchainCache()
            let genericFailed = await CoverageViewsRenderSupport.waitUntil {
                !viewModel.isCleaningManagedToolchain
                    && viewModel.toolchainNotice == AppUITestConstants.covPluginErrorMsg
                    && viewModel.toolchainNoticeIsError
            }
            #expect(genericFailed)
        }

        /// 验证插件自动批准切换、剪贴板安装命令复制、打开目录、扫描、批准、启停、移除及异常恢复。
        @Test
        func pluginViewModelManagesLifecycleActionsAndErrors() async {
            let viewModel = CoverageViewsRenderSupport.makeSettingsViewModel()
            var committedAutoApprove: [Bool] = []
            var copiedTexts: [String] = []
            var openedDirs = 0
            viewModel.onCommitPreferences = { committedAutoApprove.append($0.autoApproveAIPlugins) }
            viewModel.onCopyToClipboard = { copiedTexts.append($0) }
            viewModel.onOpenPluginsDirectory = { openedDirs += 1 }

            viewModel.setAutoApproveAIPlugins(true)
            viewModel.setAutoApproveAIPlugins(true)
            viewModel.setAutoApproveAIPlugins(false)
            #expect(committedAutoApprove == [true, false])

            viewModel.copyRustInstallHint()
            viewModel.copyRustInstallHint()
            #expect(viewModel.isInstallHintCopied == true)
            #expect(copiedTexts.count == 2)
            viewModel.openPluginsDirectory()
            #expect(openedDirs == 1)

            let pending = CoverageViewsRenderSupport.makePluginSummary(
                id: AppUITestConstants.covPluginIdPending,
                name: "待审核插件",
                status: .pendingApproval,
                approvalState: .pending,
                enabled: false
            )
            let running = CoverageViewsRenderSupport.makePluginSummary(
                id: AppUITestConstants.covPluginIdPending,
                name: "待审核插件",
                status: .running,
                approvalState: .approved,
                enabled: true
            )
            let appended = CoverageViewsRenderSupport.makePluginSummary(
                id: AppUITestConstants.covPluginIdAppended,
                name: "新增替换插件",
                status: .stopped,
                approvalState: .approved,
                enabled: false
            )
            let readyToolchain = makeToolchain(available: true, source: .bundled, wasmReady: true)

            viewModel.onScanLocalPlugins = { ([pending], readyToolchain) }
            viewModel.scanLocalPlugins()
            viewModel.scanLocalPlugins()
            let scanned = await CoverageViewsRenderSupport.waitUntil {
                !viewModel.isScanningPlugins && viewModel.rustPlugins == [pending]
            }
            #expect(scanned)

            viewModel.onApprovePlugin = { _ in running }
            viewModel.approvePlugin(id: pending.id)
            viewModel.approvePlugin(id: pending.id)
            let approved = await CoverageViewsRenderSupport.waitUntil {
                viewModel.pluginBusyId == nil && viewModel.rustPlugins.first?.status == .running
            }
            #expect(approved)

            viewModel.onApprovePlugin = { _ in throw SmartDesktopError.internalError(AppUITestConstants.covPluginErrorMsg) }
            viewModel.approvePlugin(id: pending.id)
            _ = await CoverageViewsRenderSupport.waitUntil { viewModel.pluginBusyId == nil }
            #expect(viewModel.pluginNotice == SmartDesktopError.internalError(AppUITestConstants.covPluginErrorMsg).userMessage)

            viewModel.onApprovePlugin = { _ in
                throw NSError(domain: "QA", code: 501, userInfo: [NSLocalizedDescriptionKey: AppUITestConstants.covPluginErrorMsg])
            }
            viewModel.approvePlugin(id: pending.id)
            _ = await CoverageViewsRenderSupport.waitUntil { viewModel.pluginBusyId == nil }
            #expect(viewModel.pluginNotice == AppUITestConstants.covPluginErrorMsg)

            viewModel.onSetPluginEnabled = { _, _ in appended }
            viewModel.setPluginEnabled(id: appended.id, enabled: false)
            let toggled = await CoverageViewsRenderSupport.waitUntil {
                viewModel.pluginBusyId == nil && viewModel.rustPlugins.contains { $0.id == appended.id }
            }
            #expect(toggled)

            viewModel.onSetPluginEnabled = { _, _ in throw SmartDesktopError.internalError(AppUITestConstants.covPluginErrorMsg) }
            viewModel.setPluginEnabled(id: pending.id, enabled: false)
            _ = await CoverageViewsRenderSupport.waitUntil { viewModel.pluginBusyId == nil }
            #expect(viewModel.pluginNotice != nil)

            viewModel.onSetPluginEnabled = { _, _ in
                throw NSError(domain: "QA", code: 502, userInfo: [NSLocalizedDescriptionKey: AppUITestConstants.covPluginErrorMsg])
            }
            viewModel.setPluginEnabled(id: pending.id, enabled: true)
            _ = await CoverageViewsRenderSupport.waitUntil { viewModel.pluginBusyId == nil }
            #expect(viewModel.pluginNotice == AppUITestConstants.covPluginErrorMsg)

            viewModel.onRemovePlugin = { _ in }
            viewModel.removePlugin(id: appended.id)
            let removed = await CoverageViewsRenderSupport.waitUntil {
                viewModel.pluginBusyId == nil && !viewModel.rustPlugins.contains { $0.id == appended.id }
            }
            #expect(removed)

            viewModel.onRemovePlugin = { _ in throw SmartDesktopError.internalError(AppUITestConstants.covPluginErrorMsg) }
            viewModel.removePlugin(id: pending.id)
            _ = await CoverageViewsRenderSupport.waitUntil { viewModel.pluginBusyId == nil }
            #expect(viewModel.pluginNotice == SmartDesktopError.internalError(AppUITestConstants.covPluginErrorMsg).userMessage)

            viewModel.onRemovePlugin = { _ in
                throw NSError(domain: "QA", code: 503, userInfo: [NSLocalizedDescriptionKey: AppUITestConstants.covPluginErrorMsg])
            }
            viewModel.removePlugin(id: pending.id)
            _ = await CoverageViewsRenderSupport.waitUntil { viewModel.pluginBusyId == nil }
            #expect(viewModel.pluginNotice == AppUITestConstants.covPluginErrorMsg)
        }

        /// 验证 SettingsViewModel+Presets 的刷新、重命名、导出、分享、删除、撤销、格式化及全部错误路径。
        @Test
        func presetsViewModelHandlesAllActionsFormattingAndErrors() async {
            let viewModel = CoverageViewsRenderSupport.makeSettingsViewModel()
            let smallPreset = CoverageViewsRenderSupport.makeLocalPresetSummary(
                id: AppUITestConstants.covPresetLocalIdOne,
                name: AppUITestConstants.covPresetCustomName,
                fileSizeBytes: AppUITestConstants.covPresetSmallBytes
            )
            let largePreset = CoverageViewsRenderSupport.makeLocalPresetSummary(
                id: AppUITestConstants.covPresetLocalIdTwo,
                name: AppUITestConstants.covPresetRenamedName,
                fileSizeBytes: AppUITestConstants.covPresetLargeBytes
            )
            #expect(viewModel.formattedPresetSizeAndDate(smallPreset).contains("KB"))
            #expect(viewModel.formattedPresetSizeAndDate(largePreset).contains("MB"))

            viewModel.refreshLocalPresets()
            viewModel.onFetchPresetsState = { ([smallPreset, largePreset], true, smallPreset.name) }
            viewModel.refreshLocalPresets()
            #expect(viewModel.localPresets.count == 2)
            #expect(viewModel.canUndoLastPresetImport == true)

            var renamedTo: String?
            viewModel.onRenameLocalPreset = { _, newName in renamedTo = newName }
            viewModel.renameLocalPreset(id: smallPreset.presetId, newName: "  \(AppUITestConstants.covPresetRenamedName)  ")
            #expect(renamedTo?.contains(AppUITestConstants.covPresetRenamedName) == true)
            #expect(viewModel.presetNotice?.contains(AppUITestConstants.covPresetRenamedName) == true)

            viewModel.onRenameLocalPreset = { _, _ in throw SmartDesktopError.presetInvalidArchive(AppUITestConstants.covPresetErrorMessage) }
            viewModel.renameLocalPreset(id: smallPreset.presetId, newName: "x")
            #expect(viewModel.presetNotice == SmartDesktopError.presetInvalidArchive(AppUITestConstants.covPresetErrorMessage).userMessage)

            viewModel.onRenameLocalPreset = { _, _ in
                throw NSError(domain: "QA", code: 601, userInfo: [NSLocalizedDescriptionKey: AppUITestConstants.covPresetErrorMessage])
            }
            viewModel.renameLocalPreset(id: smallPreset.presetId, newName: "x")
            #expect(viewModel.presetNotice == AppUITestConstants.covPresetErrorMessage)

            viewModel.onExportLocalPreset = { _ in nil }
            viewModel.exportLocalPreset(smallPreset)
            #expect(viewModel.presetNotice == nil)

            viewModel.onExportLocalPreset = { _ in URL(fileURLWithPath: "/tmp/\(AppUITestConstants.covPresetExportedFileName)") }
            viewModel.exportLocalPreset(smallPreset)
            #expect(viewModel.presetNotice?.contains(AppUITestConstants.covPresetExportedFileName) == true)

            viewModel.onExportLocalPreset = { _ in throw SmartDesktopError.presetInvalidArchive(AppUITestConstants.covPresetErrorMessage) }
            viewModel.exportLocalPreset(smallPreset)
            #expect(viewModel.presetNotice != nil)

            viewModel.onExportLocalPreset = { _ in
                throw NSError(domain: "QA", code: 602, userInfo: [NSLocalizedDescriptionKey: AppUITestConstants.covPresetErrorMessage])
            }
            viewModel.exportLocalPreset(smallPreset)
            #expect(viewModel.presetNotice == AppUITestConstants.covPresetErrorMessage)

            viewModel.onDeleteLocalPreset = { _ in throw SmartDesktopError.presetInvalidArchive(AppUITestConstants.covPresetErrorMessage) }
            viewModel.deleteLocalPreset(id: smallPreset.presetId)
            #expect(viewModel.presetNotice != nil)

            viewModel.onDeleteLocalPreset = { _ in
                throw NSError(domain: "QA", code: 603, userInfo: [NSLocalizedDescriptionKey: AppUITestConstants.covPresetErrorMessage])
            }
            viewModel.deleteLocalPreset(id: smallPreset.presetId)
            #expect(viewModel.presetNotice == AppUITestConstants.covPresetErrorMessage)

            viewModel.onUndoLastPresetImport = {}
            viewModel.undoLastPresetImport()
            viewModel.undoLastPresetImport()
            let undoOk = await CoverageViewsRenderSupport.waitUntil {
                !viewModel.isUndoingPresetImport && viewModel.presetNotice == PresetSettingsText.undoBannerSuccessNotice
            }
            #expect(undoOk)

            viewModel.onUndoLastPresetImport = { throw SmartDesktopError.presetInvalidArchive(AppUITestConstants.covPresetErrorMessage) }
            viewModel.undoLastPresetImport()
            _ = await CoverageViewsRenderSupport.waitUntil { !viewModel.isUndoingPresetImport }
            #expect(viewModel.presetNotice != nil)

            viewModel.onUndoLastPresetImport = {
                throw NSError(domain: "QA", code: 604, userInfo: [NSLocalizedDescriptionKey: AppUITestConstants.covPresetErrorMessage])
            }
            viewModel.undoLastPresetImport()
            _ = await CoverageViewsRenderSupport.waitUntil { !viewModel.isUndoingPresetImport }
            #expect(viewModel.presetNotice == AppUITestConstants.covPresetErrorMessage)
        }

        /// 构造指定可用态、来源层级与 WASM 就绪状态的 RustToolchainStatus 夹具。
        private func makeToolchain(
            available: Bool,
            source: RustToolchainSource?,
            wasmReady: Bool
        ) -> RustToolchainStatus {
            RustToolchainStatus(
                available: available,
                rustcPath: available ? AppUITestConstants.covPluginRustcPath : nil,
                rustcVersion: available ? AppUITestConstants.covPluginRustcVersion : nil,
                cargoPath: available ? AppUITestConstants.covPluginCargoPath : nil,
                cargoVersion: available ? AppUITestConstants.covPluginCargoVersion : nil,
                installHint: "curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh",
                source: source,
                diagnostic: available ? nil : AppUITestConstants.covPluginDiagnosticMsg,
                wasmTargetAvailable: wasmReady
            )
        }
    }
}
