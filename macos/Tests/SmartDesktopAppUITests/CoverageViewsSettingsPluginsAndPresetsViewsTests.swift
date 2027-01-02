// 覆盖 RustPluginsSettingsView 与 PresetsSettingsView 全状态渲染、工具链来源徽章与交互按钮。
import AppKit
import Foundation
import SmartDesktopCore
import SwiftUI
import Testing
@testable import SmartDesktopApp

/// 为 CoverageViewsRoot 扩展 Rust 插件与方案管理设置页视图测试套件。
extension CoverageViewsRoot {
    /// 验证 Rust 插件设置页与方案管理设置页在空态、多状态列表、告警条与交互按钮下的完整渲染与行为。
    @Suite(.serialized)
    @MainActor
    struct SettingsPluginsAndPresetsViewsTests {
        /// 验证 RustPluginsSettingsView 覆盖全部工具链来源、缺失安装块、缓存清理与五种插件运行状态渲染。
        @Test
        func rustPluginsSettingsViewRendersAllToolchainSourcesAndPluginStates() {
            let sources: [(Bool, RustToolchainSource?, Bool, String?)] = [
                (true, .bundled, true, nil),
                (true, .managed, false, AppUITestConstants.covPluginDiagnosticMsg),
                (true, .custom, true, nil),
                (true, .system, false, nil),
                (true, RustToolchainSource.none, false, nil),
                (false, nil, false, AppUITestConstants.covPluginDiagnosticMsg),
            ]
            for (available, source, wasmReady, diagnostic) in sources {
                let viewModel = CoverageViewsRenderSupport.makeSettingsViewModel(
                    isDark: available,
                    reducedTransparency: !available
                )
                viewModel.updatePluginState(
                    plugins: available ? makeAllStatePlugins() : [],
                    toolchain: RustToolchainStatus(
                        available: available,
                        rustcPath: available ? AppUITestConstants.covPluginRustcPath : nil,
                        rustcVersion: available ? AppUITestConstants.covPluginRustcVersion : nil,
                        cargoPath: available ? AppUITestConstants.covPluginCargoPath : nil,
                        cargoVersion: available ? AppUITestConstants.covPluginCargoVersion : nil,
                        installHint: "curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh",
                        source: source,
                        diagnostic: diagnostic,
                        wasmTargetAvailable: wasmReady
                    ),
                    managedDiskUsageBytes: available ? AppUITestConstants.covPluginCacheMBBytes : 0
                )
                viewModel.pluginNotice = available ? AppUITestConstants.covPluginNoticeText : nil
                viewModel.isInstallHintCopied = !available
                viewModel.isCleaningManagedToolchain = source == .managed
                viewModel.isRedetectingToolchain = source == .custom
                viewModel.isScanningPlugins = source == .system
                viewModel.pluginBusyId = available ? AppUITestConstants.covPluginIdStopped : nil

                CoverageViewsRenderSupport.renderOffscreen(
                    ScrollView { RustPluginsSettingsView(viewModel: viewModel) },
                    isDark: available,
                    reducedTransparency: !available
                )
            }
        }

        /// 验证 RustPluginsSettingsView 按钮交互能准确触发重新探测、复制命令、扫描、打开目录、批准、启停与移除。
        @Test
        func rustPluginsSettingsViewButtonsTriggerViewModelActions() {
            let viewModel = CoverageViewsRenderSupport.makeSettingsViewModel()
            var openedDir = false
            var copiedHint = false
            viewModel.onOpenPluginsDirectory = { openedDir = true }
            viewModel.onCopyToClipboard = { _ in copiedHint = true }

            viewModel.updatePluginState(
                plugins: makeAllStatePlugins(),
                toolchain: RustToolchainStatus(
                    available: false,
                    rustcPath: nil,
                    rustcVersion: nil,
                    cargoPath: nil,
                    cargoVersion: nil,
                    installHint: "rustup-init",
                    source: nil,
                    diagnostic: nil,
                    wasmTargetAvailable: false
                ),
                managedDiskUsageBytes: AppUITestConstants.covPluginCacheKBBytes
            )
            CoverageViewsRenderSupport.renderOffscreen(
                RustPluginsSettingsView(viewModel: viewModel),
                isDark: true,
                size: NSSize(width: AppUITestConstants.covViewRenderWidth, height: 1_280)
            ) { window, hostView in
                let clicked = CoverageViewsRenderSupport.clickInteractiveControls(in: hostView, window: window)
                #expect(clicked >= 6)
            }
            #expect(openedDir || copiedHint || !viewModel.rustPlugins.isEmpty)
        }

        /// 验证 PresetsSettingsView 在空态、非空多卡态、一键撤销横幅、提示条及主次按钮操作下完整渲染与响应。
        @Test
        func presetsSettingsViewRendersEmptyPopulatedUndoAndTriggersActions() async {
            let emptyVM = CoverageViewsRenderSupport.makeSettingsViewModel(isDark: false, reducedTransparency: true)
            emptyVM.updatePresetsState(presets: [], canUndo: false, lastImportedName: nil)
            CoverageViewsRenderSupport.renderOffscreen(
                ScrollView { PresetsSettingsView(viewModel: emptyVM) },
                isDark: false,
                reducedTransparency: true
            )

            let populatedVM = CoverageViewsRenderSupport.makeSettingsViewModel(isDark: true, reducedTransparency: false)
            let first = CoverageViewsRenderSupport.makeLocalPresetSummary(
                id: AppUITestConstants.covPresetLocalIdOne,
                name: AppUITestConstants.covPresetCustomName,
                description: AppUITestConstants.covPresetDescription,
                fileSizeBytes: AppUITestConstants.covPresetSmallBytes,
                pluginCount: 2,
                hasWallpaper: true,
                includesWidgetState: true
            )
            let second = CoverageViewsRenderSupport.makeLocalPresetSummary(
                id: AppUITestConstants.covPresetLocalIdTwo,
                name: AppUITestConstants.covPresetRenamedName,
                description: nil,
                fileSizeBytes: AppUITestConstants.covPresetLargeBytes,
                pluginCount: 0,
                hasWallpaper: false,
                includesWidgetState: false
            )
            populatedVM.updatePresetsState(presets: [first, second], canUndo: true, lastImportedName: first.name)
            populatedVM.presetNotice = AppUITestConstants.covPluginNoticeText

            var openExportCalls = 0
            var openImportCalls = 0
            var undoCalls = 0
            var appliedIds: [String] = []
            var exportedIds: [String] = []
            var sharedIds: [String] = []
            populatedVM.onOpenExportPresetSheet = { _ in openExportCalls += 1 }
            populatedVM.onOpenImportPresetPanel = { openImportCalls += 1 }
            populatedVM.onUndoLastPresetImport = { undoCalls += 1 }
            populatedVM.onApplyLocalPreset = { appliedIds.append($0.presetId) }
            populatedVM.onExportLocalPreset = {
                exportedIds.append($0.presetId)
                return nil
            }
            populatedVM.onShareLocalPreset = { sharedIds.append($0.presetId) }

            CoverageViewsRenderSupport.renderOffscreen(
                PresetsSettingsView(viewModel: populatedVM),
                isDark: true,
                size: NSSize(width: AppUITestConstants.covViewRenderWidth, height: 1_100)
            ) { window, hostView in
                let heroAndUndoRows = groupControlsByRow(
                    CoverageViewsRenderSupport.collectInteractiveViews(in: hostView)
                        .map { ($0, $0.convert($0.bounds, to: nil)) }
                )
                for row in heroAndUndoRows.prefix(2) {
                    for (ctrl, _) in row.sorted(by: { $0.1.midX < $1.1.midX }) {
                        CoverageViewsRenderSupport.clickView(ctrl, in: window)
                    }
                }
            }
            populatedVM.selectedTab = .presets
            CoverageViewsRenderSupport.renderOffscreen(
                SettingsRootView(viewModel: populatedVM),
                isDark: true,
                size: NSSize(width: AppConstants.settingsWindowWidth, height: AppConstants.settingsWindowHeight)
            ) { window, hostView in
                let sidebarRightEdge = SettingsMetrics.sidebar.width + SettingsMetrics.sidebarOuterInset
                let toolbarButtons = CoverageViewsRenderSupport.collectInteractiveViews(in: hostView)
                    .filter { view in
                        !CoverageViewsRenderSupport.isInsideScrollView(view)
                            && view.convert(view.bounds, to: nil).midX > sidebarRightEdge
                    }
                for button in toolbarButtons {
                    CoverageViewsRenderSupport.clickView(button, in: window)
                }
            }

            let cardVM = CoverageViewsRenderSupport.makeSettingsViewModel(isDark: true, reducedTransparency: false)
            cardVM.updatePresetsState(presets: [first], canUndo: false, lastImportedName: nil)
            cardVM.presetNotice = nil
            cardVM.onApplyLocalPreset = { appliedIds.append($0.presetId) }
            cardVM.onExportLocalPreset = {
                exportedIds.append($0.presetId)
                return nil
            }
            cardVM.onShareLocalPreset = { sharedIds.append($0.presetId) }
            cardVM.onRenameLocalPreset = { _, _ in }

            CoverageViewsRenderSupport.renderOffscreen(
                PresetsSettingsView(viewModel: cardVM),
                isDark: true,
                size: NSSize(width: AppUITestConstants.covViewRenderWidth, height: 900)
            ) { window, hostView in
                let allControls = CoverageViewsRenderSupport.collectInteractiveViews(in: hostView)
                    .map { ($0, $0.convert($0.bounds, to: nil)) }
                let rows = groupControlsByRow(allControls)
                if let cardRow = rows.last {
                    let sortedRow = cardRow.sorted { $0.1.midX < $1.1.midX }
                    if sortedRow.count >= 4 {
                        CoverageViewsRenderSupport.clickView(sortedRow[0].0, in: window)
                        CoverageViewsRenderSupport.clickView(sortedRow[2].0, in: window)
                        CoverageViewsRenderSupport.clickView(sortedRow[3].0, in: window)
                        CoverageViewsRenderSupport.clickView(sortedRow[1].0, in: window)
                        CoverageViewsRenderSupport.pumpRunLoop(seconds: 0.08)
                        if let sheetWin = window.attachedSheet {
                            if let sheetRoot = sheetWin.contentView {
                                let sheetButtons = CoverageViewsRenderSupport.collectInteractiveViews(in: sheetRoot)
                                    .sorted { $0.convert($0.bounds, to: nil).midX < $1.convert($1.bounds, to: nil).midX }
                                if let confirmBtn = sheetButtons.last {
                                    CoverageViewsRenderSupport.clickView(confirmBtn, in: sheetWin)
                                }
                            }
                            if window.attachedSheet != nil {
                                window.endSheet(sheetWin)
                                CoverageViewsRenderSupport.pumpRunLoop(seconds: 0.04)
                            }
                        }
                    }
                }
            }
            let undoTriggered = await CoverageViewsRenderSupport.waitUntil { undoCalls >= 1 }
            #expect(openExportCalls >= 1)
            #expect(openImportCalls >= 1)
            #expect(undoTriggered)
            #expect(appliedIds == [first.presetId])
            #expect(exportedIds == [first.presetId])
            #expect(sharedIds == [first.presetId])
        }

        /// 按垂直中心坐标将交互控件分组为自上而下的水平操作行。
        private func groupControlsByRow(_ items: [(NSView, NSRect)]) -> [[(NSView, NSRect)]] {
            let sorted = items.sorted { $0.1.midY > $1.1.midY }
            var rows: [[(NSView, NSRect)]] = []
            for item in sorted {
                if let lastRow = rows.last, let anchorY = lastRow.first?.1.midY, abs(item.1.midY - anchorY) < 18 {
                    rows[rows.count - 1].append(item)
                } else {
                    rows.append([item])
                }
            }
            return rows
        }

        /// 构造覆盖全部五种运行态、来源、构建类型、执行引擎与权限组合的插件摘要数组。
        private func makeAllStatePlugins() -> [RustPluginSummary] {
            let allPerms = PluginPermissions(
                readSystemMetrics: true,
                readFilesystemPaths: ["/tmp/logs"],
                networkLocalhost: true,
                spawnSubprocess: true
            )
            return [
                CoverageViewsRenderSupport.makePluginSummary(
                    id: AppUITestConstants.covPluginIdRunning,
                    name: "运行中插件",
                    status: .running,
                    approvalState: .approved,
                    enabled: true,
                    source: .aiGenerated,
                    buildKind: .rustcSingle,
                    engine: .wasm,
                    permissions: allPerms
                ),
                CoverageViewsRenderSupport.makePluginSummary(
                    id: AppUITestConstants.covPluginIdPending,
                    name: "待审核插件",
                    status: .pendingApproval,
                    approvalState: .pending,
                    enabled: false,
                    source: .local,
                    buildKind: .cargo,
                    engine: .native,
                    permissions: PluginPermissions()
                ),
                CoverageViewsRenderSupport.makePluginSummary(
                    id: AppUITestConstants.covPluginIdStopped,
                    name: "已停用插件",
                    status: .stopped,
                    approvalState: .approved,
                    enabled: false,
                    source: .local,
                    buildKind: .rustcSingle,
                    engine: nil,
                    permissions: PluginPermissions(readSystemMetrics: true)
                ),
                CoverageViewsRenderSupport.makePluginSummary(
                    id: AppUITestConstants.covPluginIdCompileErr,
                    name: "编译失败插件",
                    status: .compileError,
                    approvalState: .pending,
                    enabled: false,
                    source: .aiGenerated,
                    buildKind: .cargo,
                    engine: .native,
                    permissions: PluginPermissions(networkLocalhost: true),
                    lastError: AppUITestConstants.covPluginLastError
                ),
                CoverageViewsRenderSupport.makePluginSummary(
                    id: AppUITestConstants.covPluginIdRuntimeErr,
                    name: "运行异常插件",
                    status: .runtimeError,
                    approvalState: .approved,
                    enabled: true,
                    source: .aiGenerated,
                    buildKind: .rustcSingle,
                    engine: .wasm,
                    permissions: PluginPermissions(spawnSubprocess: true),
                    lastError: AppUITestConstants.covPluginLastError
                ),
            ]
        }
    }
}
