// 扩展 SettingsWindowController 绑定「方案管理」分页状态同步与本地方案库动作回调。
import Foundation
import SmartDesktopCore

/// 为 SettingsWindowController 扩展方案管理状态更新与设置页回调转发逻辑。
public extension SettingsWindowController {
    /// 同步最新本地方案库列表与内存可撤销状态到设置窗口视图模型。
    func updatePresetsState(
        presets: [LocalPresetSummary],
        canUndo: Bool,
        lastImportedName: String?
    ) {
        viewModel.updatePresetsState(
            presets: presets,
            canUndo: canUndo,
            lastImportedName: lastImportedName
        )
    }

    /// 将视图模型的本地方案库拉取、导出、导入、应用、重命名、分享、删除与撤销回调绑定至外部协调器。
    func bindPresetCallbacks(
        onFetchState: @escaping () -> (presets: [LocalPresetSummary], canUndo: Bool, lastImportedName: String?),
        onOpenExport: @escaping (String?) -> Void,
        onOpenImport: @escaping () -> Void,
        onApply: @escaping (LocalPresetSummary) -> Void,
        onRename: @escaping (String, String) throws -> Void,
        onExportFile: @escaping (LocalPresetSummary) throws -> URL?,
        onShare: @escaping (LocalPresetSummary) -> Void,
        onDelete: @escaping (String) throws -> Void,
        onUndo: @escaping () async throws -> Void
    ) {
        viewModel.onFetchPresetsState = onFetchState
        viewModel.onOpenExportPresetSheet = onOpenExport
        viewModel.onOpenImportPresetPanel = onOpenImport
        viewModel.onApplyLocalPreset = onApply
        viewModel.onRenameLocalPreset = onRename
        viewModel.onExportLocalPreset = onExportFile
        viewModel.onShareLocalPreset = onShare
        viewModel.onDeleteLocalPreset = onDelete
        viewModel.onUndoLastPresetImport = onUndo
        viewModel.refreshLocalPresets()
    }
}
