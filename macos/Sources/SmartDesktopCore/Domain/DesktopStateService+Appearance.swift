// 扩展 DesktopStateService 支持单卡与全桌外观换肤、默认外观持久化及背景图资产引用汇总。
import Foundation

/// 为 DesktopStateService 扩展组件级外观持久化与孤儿资产引用集查询能力。
public extension DesktopStateService {
    /// 校验并持久化更新单卡或全桌活跃组件外观，可选写入新建默认外观偏好并返回最新快照。
    func updateWidgetAppearance(
        id: String,
        appearance: WidgetAppearance?,
        applyToAll: Bool,
        setAsDefault: Bool
    ) throws -> (widget: WidgetInstance, snapshot: StateSnapshot) {
        guard let targetIndex = snapshot.widgets.firstIndex(where: { $0.id == id }) else {
            throw SmartDesktopError.widgetNotFound("Widget '\(id)' not found")
        }
        let validated = try appearance.map(WidgetAppearanceValidator.validated)
        let timestampMs = clock.nowTimestampMs()
        if applyToAll {
            try applyAppearanceToAllActiveWidgets(validated, timestampMs: timestampMs)
        } else {
            try applyAppearanceToSingleWidget(at: targetIndex, appearance: validated, timestampMs: timestampMs)
        }
        if setAsDefault {
            var updatedPrefs = preferences
            updatedPrefs.defaultWidgetAppearance = validated
            try updatePreferences(updatedPrefs)
        }
        snapshot.generatedAt = timestampMs
        return (snapshot.widgets[targetIndex], snapshot)
    }

    /// 汇总当前全部活跃组件、历史抽屉与默认外观偏好中引用的背景图资产标识集合。
    func referencedWidgetAssetRefs() -> Set<String> {
        var refs = Set(
            (snapshot.widgets + snapshot.archivedWidgets)
                .compactMap { $0.appearance?.referencedBackdropAssetRef }
        )
        if let defaultRef = preferences.defaultWidgetAppearance?.referencedBackdropAssetRef {
            refs.insert(defaultRef)
        }
        return refs
    }

    /// 将目标外观原子写入单个活跃组件并同步持久化至 SQLite。
    private func applyAppearanceToSingleWidget(
        at index: Int,
        appearance: WidgetAppearance?,
        timestampMs: Int64
    ) throws {
        var updated = snapshot.widgets[index]
        updated.appearance = appearance
        updated.updatedAt = timestampMs
        updated.lastInteractedAt = timestampMs
        updated.version += 1
        try widgetRepository.upsert(updated)
        snapshot.widgets[index] = updated
    }

    /// 将目标外观批量应用至全部活跃桌面组件并在单事务内落盘 SQLite。
    private func applyAppearanceToAllActiveWidgets(
        _ appearance: WidgetAppearance?,
        timestampMs: Int64
    ) throws {
        let updatedWidgets = snapshot.widgets.map { item -> WidgetInstance in
            var copy = item
            copy.appearance = appearance
            copy.updatedAt = timestampMs
            copy.lastInteractedAt = timestampMs
            copy.version += 1
            return copy
        }
        try widgetRepository.upsertBatch(updatedWidgets)
        snapshot.widgets = updatedWidgets
    }
}
