// 扩展 M0SnapshotStore 支持内存态组件外观换肤、全桌同步与背景图资产引用汇总。
import Foundation

/// 为 M0SnapshotStore 扩展组件级外观更新与资产引用集查询实现。
public extension M0SnapshotStore {
    /// 校验并更新内存态单卡或全桌活跃组件外观，可选更新默认新建外观并返回最新快照。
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
        let timestampMs = Self.timestampMs(from: nowProvider())
        if applyToAll {
            for index in snapshot.widgets.indices {
                snapshot.widgets[index].appearance = validated
                snapshot.widgets[index].updatedAt = timestampMs
                snapshot.widgets[index].lastInteractedAt = timestampMs
                snapshot.widgets[index].version += 1
            }
        } else {
            snapshot.widgets[targetIndex].appearance = validated
            snapshot.widgets[targetIndex].updatedAt = timestampMs
            snapshot.widgets[targetIndex].lastInteractedAt = timestampMs
            snapshot.widgets[targetIndex].version += 1
        }
        if setAsDefault {
            defaultWidgetAppearance = validated
        }
        snapshot.generatedAt = timestampMs
        return (snapshot.widgets[targetIndex], snapshot)
    }

    /// 汇总当前内存快照活跃组件、历史抽屉与默认外观中引用的背景图资产标识集合。
    func referencedWidgetAssetRefs() -> Set<String> {
        var refs = Set(
            (snapshot.widgets + snapshot.archivedWidgets)
                .compactMap { $0.appearance?.referencedBackdropAssetRef }
        )
        if let defaultRef = defaultWidgetAppearance?.referencedBackdropAssetRef {
            refs.insert(defaultRef)
        }
        return refs
    }
}
