// 扩展 DesktopStateService 维护 Rust 插件运行摘要、工具链状态、实时信号缓存与删除联动。
import Foundation

/// 为 DesktopStateService 扩展面向 Rust 插件扩展体系的内存快照同步与组件清理能力。
public extension DesktopStateService {
    /// 同步最新 Rust 插件摘要列表与工具链探测状态至内存权威快照。
    @discardableResult
    func updatePluginState(
        plugins: [RustPluginSummary],
        rustToolchain: RustToolchainStatus
    ) -> PluginStateChangedPayload {
        snapshot.plugins = plugins
        snapshot.rustToolchain = rustToolchain
        let validTopics = Set(plugins.flatMap(\.topics))
        snapshot.pluginSignals = snapshot.pluginSignals.filter { validTopics.contains($0.key) }
        snapshot.generatedAt = clock.nowTimestampMs()
        return PluginStateChangedPayload(plugins: plugins, rustToolchain: rustToolchain)
    }

    /// 仅当插件列表或工具链状态发生变化时更新内存权威快照并返回状态变更负载，否则返回空值。
    @discardableResult
    func updatePluginStateIfChanged(
        plugins: [RustPluginSummary],
        rustToolchain: RustToolchainStatus
    ) -> PluginStateChangedPayload? {
        guard plugins != snapshot.plugins || rustToolchain != snapshot.rustToolchain else {
            return nil
        }
        return updatePluginState(plugins: plugins, rustToolchain: rustToolchain)
    }

    /// 缓存单条插件实时信号帧并同步刷新归属插件摘要的最近信号毫秒时间戳。
    @discardableResult
    func updatePluginSignal(_ signal: PluginSignalData) -> PluginSignalData {
        snapshot.pluginSignals[signal.topic] = signal
        if let pluginId = PluginSignalTopicValidator.extractPluginId(from: signal.topic),
           let index = snapshot.plugins.firstIndex(where: { $0.id == pluginId }) {
            snapshot.plugins[index].lastSignalAt = signal.ts
        }
        snapshot.generatedAt = max(snapshot.generatedAt, signal.ts)
        return signal
    }

    /// 从内存快照移除指定插件与关联信号缓存，并按需删除或解绑持久化桌面组件。
    func removePluginData(pluginId: String, removeBoundWidgets: Bool) throws -> StateSnapshot {
        let timestampMs = clock.nowTimestampMs()
        snapshot.plugins.removeAll { $0.id == pluginId }
        let topicPrefix = "\(CoreConstants.pluginSignalTopicPrefix)\(pluginId)."
        snapshot.pluginSignals = snapshot.pluginSignals.filter { !$0.key.hasPrefix(topicPrefix) }
        if removeBoundWidgets {
            let boundIds = (snapshot.widgets + snapshot.archivedWidgets)
                .filter { $0.pluginId == pluginId }
                .map(\.id)
            for widgetId in boundIds {
                try widgetRepository.delete(id: widgetId)
            }
            snapshot.widgets.removeAll { $0.pluginId == pluginId }
            snapshot.archivedWidgets.removeAll { $0.pluginId == pluginId }
        }
        snapshot.generatedAt = timestampMs
        return snapshot
    }
}
