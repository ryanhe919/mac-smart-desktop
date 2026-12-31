// 扩展 RustPluginHost 提供 SQLite plugins 表与历史状态文件回退持久化、目录定位与摘要排序广播能力。
import Foundation
import SmartDesktopCore

/// 为 RustPluginHost 扩展插件状态持久化、哈希读取、路径解析与摘要广播辅助方法。
extension RustPluginHost {
    /// 向事件总线广播最新插件摘要列表与本机 Rust 工具链状态。
    func broadcastStateChanged() {
        let payload = PluginStateChangedPayload(plugins: sortedSummaries(), rustToolchain: toolchainStatus)
        signalBus.publish(.pluginStateChanged(payload))
    }

    /// 返回按创建时间与插件标识稳定排序的插件摘要数组。
    func sortedSummaries() -> [RustPluginSummary] {
        summariesById.values.sorted { lhs, rhs in
            if lhs.createdAt != rhs.createdAt {
                return lhs.createdAt < rhs.createdAt
            }
            return lhs.id < rhs.id
        }
    }

    /// 返回目标插件目录地址。
    func pluginDirectoryURL(for id: String) -> URL {
        pluginsDirectoryURL.appendingPathComponent(id, isDirectory: true)
    }

    /// 返回目标插件编译产物可执行文件地址。
    func binaryFileURL(for id: String) -> URL {
        pluginDirectoryURL(for: id)
            .appendingPathComponent(CollectorsConstants.pluginBinDirName, isDirectory: true)
            .appendingPathComponent(id, isDirectory: false)
    }

    /// 读取插件目录中的 source.sha256 哈希文本并校验其合法性。
    func readRecordedSourceHash(in dir: URL) -> String? {
        let hashURL = dir.appendingPathComponent(CollectorsConstants.pluginSourceHashFileName)
        guard let raw = try? String(contentsOf: hashURL, encoding: .utf8) else {
            return nil
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return PluginSignalTopicValidator.isValidSHA256Hex(trimmed) ? trimmed : nil
    }

    /// 优先从 SQLite plugins 表加载插件持久化状态，未注入仓储时回退读取 plugin-state.json。
    func loadPersistedState(pluginId: String, in dir: URL, fallbackNowMs: Int64) -> PersistedPluginState {
        if let repository = pluginRepository, let record = try? repository.fetch(id: pluginId) {
            configJSONById[pluginId] = record.configJSON
            if let overrideMs = record.intervalOverride {
                intervalOverrideById[pluginId] = overrideMs
            }
            if let snapshotId = record.activeSnapshotId {
                activeSnapshotIdById[pluginId] = snapshotId
            }
            return PersistedPluginState(
                approvalState: record.approvalState,
                enabled: record.enabled,
                createdAt: record.createdAt,
                updatedAt: record.updatedAt
            )
        }
        return readLegacyStateFile(in: dir) ?? PersistedPluginState(
            approvalState: .pending,
            enabled: false,
            createdAt: fallbackNowMs,
            updatedAt: fallbackNowMs
        )
    }

    /// 将当前插件摘要状态持久化至 SQLite plugins 表，未注入仓储时回退写回 plugin-state.json。
    func persistSummaryState(_ summary: RustPluginSummary) throws {
        if let repository = pluginRepository {
            let record = PluginPersistedRecord(
                id: summary.id,
                approvalState: summary.approvalState,
                enabled: summary.enabled,
                configJSON: configJSONById[summary.id] ?? CoreConstants.pluginDefaultConfigJSON,
                intervalOverride: intervalOverrideById[summary.id],
                approvedSHA256: summary.approvalState == .approved ? summary.sourceHash : nil,
                activeSnapshotId: activeSnapshotIdById[summary.id],
                lastError: summary.lastError,
                lastSignalAt: summary.lastSignalAt,
                createdAt: summary.createdAt,
                updatedAt: summary.updatedAt
            )
            try repository.upsert(record)
            return
        }
        let state = PersistedPluginState(
            approvalState: summary.approvalState,
            enabled: summary.enabled,
            createdAt: summary.createdAt,
            updatedAt: summary.updatedAt
        )
        let data = try JSONEncoder().encode(state)
        let stateURL = pluginDirectoryURL(for: summary.id)
            .appendingPathComponent(CollectorsConstants.pluginStateFileName)
        try data.write(to: stateURL, options: .atomic)
    }

    /// 读取历史磁盘目录中的 plugin-state.json 文件。
    private func readLegacyStateFile(in dir: URL) -> PersistedPluginState? {
        let stateURL = dir.appendingPathComponent(CollectorsConstants.pluginStateFileName)
        guard let data = try? Data(contentsOf: stateURL) else {
            return nil
        }
        return try? JSONDecoder().decode(PersistedPluginState.self, from: data)
    }
}
