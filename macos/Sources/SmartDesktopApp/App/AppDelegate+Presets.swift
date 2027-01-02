// 扩展 AppDelegate 装配本地方案库、方案协调器与浮动弹窗，接入菜单栏、设置页、Bridge 与访达双击导入。
import AppKit
import Foundation
import SmartDesktopCore

/// 为 AppDelegate 扩展 .sdpreset 桌面方案运行时装配、全入口接线与访达文件打开处理。
extension AppDelegate {
    /// 返回当前装配的桌面方案导出与零信任导入协调器实例。
    public var presetCoordinator: PresetCoordinator? {
        presetWindowController?.coordinator
    }

    /// 响应 macOS 访达双击或拖入应用图标的 .sdpreset 文件，校验扩展名后拉起零信任导入预览。
    @objc public func application(_ sender: NSApplication, open urls: [URL]) {
        let presetURLs = urls.filter {
            $0.pathExtension.lowercased() == CoreConstants.presetFileExtension
        }
        guard !presetURLs.isEmpty else {
            return
        }
        guard let controller = presetWindowController else {
            pendingOpenedPresetURLs.append(contentsOf: presetURLs)
            return
        }
        if let firstURL = presetURLs.first {
            dismissHUDForNativeWindowIfNeeded()
            controller.presentImportPreview(from: firstURL, isFromLocalLibrary: false)
        }
    }

    /// 构建 LocalPresetLibraryStore、PresetCoordinator 与 PresetWindowController 并挂载撤销资产保护。
    func assemblePresetRuntime() {
        guard let service = stateService else {
            return
        }
        let libraryStore = LocalPresetLibraryStore()
        let coordinator = PresetCoordinator(
            stateService: service,
            libraryStore: libraryStore,
            widgetAssetStore: widgetAssetStore,
            wallpaperManager: wallpaperManager,
            rustPluginHost: rustPluginHost,
            rustPluginCompiler: rustPluginCompiler
        )
        let theme = appearanceMonitor?.currentTheme ?? service.currentSnapshot().theme
        presetWindowController = PresetWindowController(coordinator: coordinator, theme: theme)
        extendBridgeProtectedAssetRefsProvider(coordinator: coordinator)
    }

    /// 绑定方案协调器输出、菜单栏导出导入、Bridge 右键单卡导出与设置「方案管理」分页回调。
    func bindPresetCallbacks() {
        guard let controller = presetWindowController else {
            return
        }
        let coordinator = controller.coordinator
        coordinator.onSnapshotUpdated = { [weak self] snapshot in
            self?.bridgeRouter?.pushStateSnapshot(snapshot)
        }
        coordinator.onPluginStateUpdated = { [weak self] plugins, toolchain in
            self?.syncPluginStateToStoreAndCanvas(plugins: plugins, toolchain: toolchain)
        }
        coordinator.onPreferencesUpdated = { [weak self] updated in
            self?.settingsWindowController?.updatePreferences(updated)
        }
        coordinator.onLibraryStateChanged = { [weak self] in
            self?.syncPresetsStateToSettings()
        }
        statusBarController?.onExportPreset = { [weak self] in
            self?.dismissHUDForNativeWindowIfNeeded()
            self?.presetWindowController?.presentExportSheet()
        }
        statusBarController?.onImportPreset = { [weak self] in
            self?.dismissHUDForNativeWindowIfNeeded()
            self?.presetWindowController?.presentImportOpenPanel()
        }
        bridgeRouter?.onExportPresetWidgets = { [weak self] widgetIds in
            self?.dismissHUDForNativeWindowIfNeeded()
            self?.presetWindowController?.presentExportSheet(preselectedWidgetIds: widgetIds)
        }
        bindSettingsPresetCallbacks(controller: controller, coordinator: coordinator)
        syncPresetsStateToSettings()
    }

    /// 在冷启动模块装配就绪后消费启动前通过访达双击排队传入的 .sdpreset 文件。
    func drainPendingOpenedPresetURLs() {
        guard let firstURL = pendingOpenedPresetURLs.first,
              let controller = presetWindowController else {
            return
        }
        pendingOpenedPresetURLs.removeAll()
        dismissHUDForNativeWindowIfNeeded()
        controller.presentImportPreview(from: firstURL, isFromLocalLibrary: false)
    }

    /// 将最新本地方案库列表与内存可撤销导入状态同步到原生设置窗口。
    func syncPresetsStateToSettings() {
        guard let coordinator = presetCoordinator else {
            return
        }
        settingsWindowController?.updatePresetsState(
            presets: coordinator.listLocalPresets(),
            canUndo: coordinator.canUndoLastImport,
            lastImportedName: coordinator.lastImportedPresetName
        )
    }

    /// 将设置窗口「方案管理」分页的全部操作回调连接到方案协调器与浮动窗口控制器。
    private func bindSettingsPresetCallbacks(
        controller: PresetWindowController,
        coordinator: PresetCoordinator
    ) {
        settingsWindowController?.bindPresetCallbacks(
            onFetchState: { [weak coordinator] in
                guard let coordinator else {
                    return ([], false, nil)
                }
                return (
                    coordinator.listLocalPresets(),
                    coordinator.canUndoLastImport,
                    coordinator.lastImportedPresetName
                )
            },
            onOpenExport: { [weak self, weak controller] defaultName in
                self?.dismissHUDForNativeWindowIfNeeded()
                controller?.presentExportSheet(preselectedWidgetIds: nil, defaultName: defaultName)
            },
            onOpenImport: { [weak self, weak controller] in
                self?.dismissHUDForNativeWindowIfNeeded()
                controller?.presentImportOpenPanel()
            },
            onApply: { [weak self, weak controller] summary in
                self?.dismissHUDForNativeWindowIfNeeded()
                controller?.presentImportPreview(from: summary.fileURL, isFromLocalLibrary: true)
            },
            onRename: { [weak coordinator] presetId, newName in
                _ = try coordinator?.renameLocalPreset(presetId: presetId, newName: newName)
            },
            onExportFile: { [weak coordinator] summary in
                try coordinator?.exportLocalPresetWithSavePanel(
                    presetId: summary.presetId,
                    suggestedName: summary.name
                )
            },
            onShare: { [weak coordinator] summary in
                coordinator?.sharePresetFile(at: summary.fileURL)
            },
            onDelete: { [weak coordinator] presetId in
                try coordinator?.deleteLocalPreset(presetId: presetId)
            },
            onUndo: { [weak coordinator] in
                _ = try await coordinator?.undoLastImport()
            }
        )
    }

    /// 将方案内存撤销快照引用的背景图资产并入 Bridge 孤儿清理保护集防止误删。
    private func extendBridgeProtectedAssetRefsProvider(coordinator: PresetCoordinator) {
        guard let router = bridgeRouter else {
            return
        }
        let existingProvider = router.extraReferencedAssetRefsProvider
        router.extraReferencedAssetRefsProvider = { [weak coordinator] in
            let baseRefs = await existingProvider?() ?? []
            let undoRefs = await MainActor.run {
                coordinator?.protectedAssetRefs() ?? []
            }
            return baseRefs.union(undoRefs)
        }
    }
}
