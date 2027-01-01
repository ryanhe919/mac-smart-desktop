// 扩展 DesktopStateService 支持桌面方案导入与内存撤销快照的原子化 SQLite 落盘与回滚。
import Foundation

/// 为 DesktopStateService 扩展方案包原子提交与一键安全撤销快照恢复能力。
public extension DesktopStateService {
    /// 原子替换 SQLite 组件集合并按需同步更新新建默认组件外观偏好后刷新权威快照。
    @discardableResult
    func applyPresetImport(
        activeWidgets: [WidgetInstance],
        archivedWidgets: [WidgetInstance],
        updateDefaultWidgetAppearance: Bool = false,
        defaultWidgetAppearance: WidgetAppearance? = nil
    ) throws -> StateSnapshot {
        let validatedAppearance = try updateDefaultWidgetAppearance
            ? defaultWidgetAppearance.map(WidgetAppearanceValidator.validated)
            : nil
        let previousAll = snapshot.widgets + snapshot.archivedWidgets
        let timestampMs = clock.nowTimestampMs()
        try widgetRepository.replaceAll(with: activeWidgets + archivedWidgets)
        if updateDefaultWidgetAppearance {
            var nextPreferences = preferences
            nextPreferences.defaultWidgetAppearance = validatedAppearance
            do {
                try preferencesRepository.save(nextPreferences, updatedAt: timestampMs)
                preferences = nextPreferences
            } catch {
                try? widgetRepository.replaceAll(with: previousAll)
                throw error
            }
        }
        snapshot.widgets = activeWidgets
        snapshot.archivedWidgets = archivedWidgets
        snapshot.generatedAt = timestampMs
        return snapshot
    }

    /// 根据导入前拍取的内存撤销快照原子回滚全部桌面组件与默认组件外观偏好。
    @discardableResult
    func restorePresetUndoSnapshot(_ undoSnapshot: PresetUndoSnapshot) throws -> StateSnapshot {
        try applyPresetImport(
            activeWidgets: undoSnapshot.activeWidgets,
            archivedWidgets: undoSnapshot.archivedWidgets,
            updateDefaultWidgetAppearance: true,
            defaultWidgetAppearance: undoSnapshot.defaultWidgetAppearance
        )
    }
}
