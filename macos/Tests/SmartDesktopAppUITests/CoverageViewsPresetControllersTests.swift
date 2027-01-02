// 覆盖 PresetWindowController 浮动窗口生命周期与 SettingsWindowController+Presets 回调接线。
import AppKit
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopApp

/// 为 CoverageViewsRoot 扩展方案窗口控制器与设置方案扩展测试套件。
extension CoverageViewsRoot {
    /// 验证 PresetWindowController 导出导入窗口生命周期与 SettingsWindowController+Presets 全部回调绑定。
    @Suite(.serialized)
    @MainActor
    struct PresetControllersTests {
        /// 验证 PresetWindowController 主题更新、导出弹窗展示、有效归档导入预览窗口展示与安全关闭释放。
        @Test
        func presetWindowControllerPresentsExportAndImportWindowsSafely() async throws {
            _ = NSApplication.shared
            let tempDir = try CoverageViewsRenderSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempDir) }

            let service = try PresetUITestSupport.makeInMemoryStateService()
            let widget = WidgetInstance(
                id: "w-ctrl-01",
                title: "控制器组件",
                source: .auto,
                status: .active,
                locked: false,
                sizeHint: .medium,
                grid: GridRect(x: 0, y: 0, w: 4, h: 2),
                priorityScore: 0.9,
                userPrompt: nil,
                capabilities: WidgetCapabilities(subscriptions: [], actions: [], storage: false),
                state: [:],
                version: 1,
                createdAt: AppUITestConstants.presetFixedClockMs,
                updatedAt: AppUITestConstants.presetFixedClockMs,
                lastInteractedAt: AppUITestConstants.presetFixedClockMs,
                payload: .schema(.quickNote(QuickNoteConfig(placeholder: "Ctrl", monospace: false, copyable: false)))
            )
            _ = try service.upsertGeneratedWidget(widget, isNew: true)
            let coordinator = PresetCoordinator(
                stateService: service,
                libraryStore: LocalPresetLibraryStore(directoryURL: tempDir.appendingPathComponent("Presets", isDirectory: true)),
                clock: PresetFixedClock(timestampMs: AppUITestConstants.presetFixedClockMs),
                appVersionProvider: { AppUITestConstants.covPresetVersion }
            )
            let archiveURL = tempDir.appendingPathComponent("valid-preview.sdpreset")
            _ = try await coordinator.exportToFile(
                request: PresetExportRequest(
                    name: AppUITestConstants.covPresetCustomName,
                    selectedWidgetIds: [widget.id]
                ),
                destinationURL: archiveURL
            )

            let existingWindows = Set(NSApplication.shared.windows.map(ObjectIdentifier.init))
            let controller = PresetWindowController(
                coordinator: coordinator,
                theme: CoverageViewsRenderSupport.makeTheme(appearance: .dark)
            )
            defer {
                for window in NSApplication.shared.windows where !existingWindows.contains(ObjectIdentifier(window)) {
                    window.animationBehavior = .none
                }
                controller.closeActiveWindow()
                for window in NSApplication.shared.windows where !existingWindows.contains(ObjectIdentifier(window)) {
                    CoverageViewsRenderSupport.teardownOffscreenWindow(window)
                }
            }

            controller.updateTheme(CoverageViewsRenderSupport.makeTheme(appearance: .light))
            controller.presentExportSheet(preselectedWidgetIds: [widget.id], defaultName: AppUITestConstants.covPresetCustomName)
            CoverageViewsRenderSupport.pumpRunLoop()
            let exportWindow = NSApplication.shared.windows.first {
                $0.title == AppConstants.presetExportWindowTitle && $0.isVisible
            }
            exportWindow?.animationBehavior = .none
            #expect(exportWindow != nil)

            controller.presentImportPreview(from: archiveURL, isFromLocalLibrary: true)
            let importAppeared = await CoverageViewsRenderSupport.waitUntil {
                NSApplication.shared.windows.contains {
                    $0.title == AppConstants.presetImportWindowTitle && $0.isVisible
                }
            }
            #expect(importAppeared)
            for window in NSApplication.shared.windows where !existingWindows.contains(ObjectIdentifier(window)) {
                window.animationBehavior = .none
                if let contentView = window.contentView {
                    CoverageViewsRenderSupport.stopProgressIndicators(in: contentView)
                }
            }
            controller.closeActiveWindow()
            controller.closeActiveWindow()
            let stillVisible = NSApplication.shared.windows.contains {
                ($0.title == AppConstants.presetExportWindowTitle || $0.title == AppConstants.presetImportWindowTitle)
                    && $0.isVisible
            }
            #expect(!stillVisible)
        }

        /// 验证 SettingsWindowController+Presets 的状态同步与全部九项回调绑定及转发准确无误。
        @Test
        func settingsWindowControllerPresetsExtensionSynchronizesAndForwardsCallbacks() async {
            let mock = MockSystemPermissionService(baseStates: MockSystemPermissionService.allGrantedStates())
            let controller = SettingsWindowController(permissionService: mock)
            defer { controller.teardown() }

            let summary = CoverageViewsRenderSupport.makeLocalPresetSummary(
                id: AppUITestConstants.covPresetLocalIdOne,
                name: AppUITestConstants.covPresetCustomName
            )
            let exportURL = URL(fileURLWithPath: "/tmp/\(AppUITestConstants.covPresetExportedFileName)")

            var openedExportDefaultName: String?
            var openedImportCount = 0
            var appliedIds: [String] = []
            var renamedPairs: [(String, String)] = []
            var exportedIds: [String] = []
            var sharedIds: [String] = []
            var deletedIds: [String] = []
            var undoCount = 0

            controller.bindPresetCallbacks(
                onFetchState: { ([summary], true, summary.name) },
                onOpenExport: { openedExportDefaultName = $0 },
                onOpenImport: { openedImportCount += 1 },
                onApply: { appliedIds.append($0.presetId) },
                onRename: { id, newName in renamedPairs.append((id, newName)) },
                onExportFile: { item in
                    exportedIds.append(item.presetId)
                    return exportURL
                },
                onShare: { sharedIds.append($0.presetId) },
                onDelete: { deletedIds.append($0) },
                onUndo: { undoCount += 1 }
            )

            #expect(controller.viewModel.localPresets == [summary])
            #expect(controller.viewModel.canUndoLastPresetImport == true)
            #expect(controller.viewModel.lastImportedPresetName == summary.name)

            controller.updatePresetsState(presets: [], canUndo: false, lastImportedName: nil)
            #expect(controller.viewModel.localPresets.isEmpty)
            #expect(controller.viewModel.canUndoLastPresetImport == false)

            controller.viewModel.openExportPresetSheet(defaultName: AppUITestConstants.covPresetCustomName)
            controller.viewModel.openImportPresetPanel()
            controller.viewModel.applyLocalPreset(summary)
            controller.viewModel.renameLocalPreset(id: summary.presetId, newName: AppUITestConstants.covPresetRenamedName)
            controller.viewModel.exportLocalPreset(summary)
            controller.viewModel.shareLocalPreset(summary)
            controller.viewModel.deleteLocalPreset(id: summary.presetId)
            controller.viewModel.undoLastPresetImport()

            let undoDone = await CoverageViewsRenderSupport.waitUntil {
                undoCount == 1 && !controller.viewModel.isUndoingPresetImport
            }
            #expect(openedExportDefaultName == AppUITestConstants.covPresetCustomName)
            #expect(openedImportCount == 1)
            #expect(appliedIds == [summary.presetId])
            #expect(renamedPairs.count == 1)
            #expect(renamedPairs[0].1 == AppUITestConstants.covPresetRenamedName)
            #expect(exportedIds == [summary.presetId])
            #expect(sharedIds == [summary.presetId])
            #expect(deletedIds == [summary.presetId])
            #expect(undoDone)
        }
    }
}
