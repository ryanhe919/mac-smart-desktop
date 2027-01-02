// 扩展 RustPluginHost 实现宿主代管 KV、轮转运行日志读取、三版本快照零编译回滚与孤儿插件暂停。
import Foundation
import OSLog
import SmartDesktopCore

/// 为 RustPluginHost 扩展 KV 持久化、轮转日志、快照回滚与孤儿自动暂停运维能力。
extension RustPluginHost {
    /// 读取指定插件运行日志的最近若干行并指示是否存在历史截断。
    public func readPluginLogs(
        id: String,
        limit: Int = CollectorsConstants.pluginDefaultLogReadLimit
    ) async throws -> (lines: [String], truncated: Bool) {
        let dir = pluginDirectoryURL(for: id)
        guard summariesById[id] != nil || fileSystem.directoryExists(atPath: dir.path) else {
            throw SmartDesktopError.pluginNotFound("未找到插件 '\(id)'")
        }
        let clampedLimit = max(CoreConstants.pluginLogsMinLimit, min(limit, CoreConstants.pluginLogsMaxLimit))
        let logsDir = dir.appendingPathComponent(CollectorsConstants.pluginLogsDirName, isDirectory: true)
        let rotatedURL = logsDir.appendingPathComponent(CollectorsConstants.pluginLogRotatedFileName)
        let activeURL = logsDir.appendingPathComponent(CollectorsConstants.pluginLogFileName)
        var allLines: [String] = []
        if let rotatedText = try? String(contentsOf: rotatedURL, encoding: .utf8) {
            allLines.append(contentsOf: splitNonEmptyLines(rotatedText))
        }
        if let activeText = try? String(contentsOf: activeURL, encoding: .utf8) {
            allLines.append(contentsOf: splitNonEmptyLines(activeText))
        }
        let truncated = allLines.count > clampedLimit
        let tail = truncated ? Array(allLines.suffix(clampedLimit)) : allLines
        return (lines: tail, truncated: truncated)
    }

    /// 列出指定插件目录下按最新优先排序的全部可用快照标识。
    public func listPluginSnapshots(id: String) -> [String] {
        RustPluginCompiler.listSnapshotIds(in: pluginDirectoryURL(for: id))
    }

    /// 核验指定或最新快照源码哈希后通过先 unlink 再 move 原子回滚插件二进制并恢复运行。
    public func rollbackPlugin(id: String, snapshotId: String? = nil) async throws -> RustPluginSummary {
        let dir = pluginDirectoryURL(for: id)
        guard summariesById[id] != nil || fileSystem.directoryExists(atPath: dir.path) else {
            throw SmartDesktopError.pluginNotFound("未找到插件 '\(id)'")
        }
        let resolvedSnapshotId = try resolveTargetSnapshotId(pluginId: id, requested: snapshotId)
        let snapshotDir = dir
            .appendingPathComponent(CollectorsConstants.pluginSnapshotsDirName, isDirectory: true)
            .appendingPathComponent(resolvedSnapshotId, isDirectory: true)
        let verified = try verifySnapshotArtifacts(pluginId: id, snapshotDir: snapshotDir)
        await stopPluginProcess(id: id, reason: CollectorsConstants.pluginShutdownReasonRestart)
        do {
            try restoreSnapshotFiles(pluginId: id, from: snapshotDir, to: dir)
        } catch let domainError as SmartDesktopError {
            throw domainError
        } catch {
            throw SmartDesktopError.pluginRollbackFailed(
                "回滚插件 '\(id)' 快照文件失败：\(error.localizedDescription)"
            )
        }
        let updated = try applyRolledBackState(
            pluginId: id,
            manifest: verified.manifest,
            sourceHash: verified.sourceHash,
            snapshotId: resolvedSnapshotId,
            pluginDir: dir
        )
        if updated.approvalState == .approved, updated.enabled, !isPaused {
            try await startPluginProcess(id: id)
        }
        broadcastStateChanged()
        return summariesById[id] ?? updated
    }

    /// 自动暂停不再被任何活跃桌面小组件引用的已启用 AI 生成孤儿插件以节电。
    @discardableResult
    public func pauseOrphanPluginsIfNeeded(referencedPluginIds: Set<String>) async -> [String] {
        var pausedIds: [String] = []
        let nowMs = clock.nowTimestampMs()
        for (pluginId, var summary) in summariesById {
            guard summary.source == .aiGenerated,
                  summary.approvalState == .approved,
                  summary.enabled,
                  !referencedPluginIds.contains(pluginId) else {
                continue
            }
            await stopPluginProcess(id: pluginId, reason: CollectorsConstants.pluginShutdownReasonDisabled)
            summary.enabled = false
            summary.status = .stopped
            summary.updatedAt = nowMs
            summariesById[pluginId] = summary
            try? persistSummaryState(summary)
            pausedIds.append(pluginId)
        }
        if !pausedIds.isEmpty {
            broadcastStateChanged()
        }
        return pausedIds.sorted()
    }

    /// 从磁盘 data/kv.json 加载或返回内存缓存的插件 KV 字典。
    func loadPluginKV(id: String) -> [String: JSONValue] {
        if let cached = kvStoreById[id] {
            return cached
        }
        let kvURL = pluginKVFileURL(for: id)
        guard let data = try? Data(contentsOf: kvURL),
              data.count <= CollectorsConstants.pluginKVMaxTotalBytes,
              let decoded = try? JSONDecoder().decode([String: JSONValue].self, from: data),
              decoded.count <= CollectorsConstants.pluginKVMaxKeys else {
            kvStoreById[id] = [:]
            return [:]
        }
        kvStoreById[id] = decoded
        return decoded
    }

    /// 校验键数量与总 64KB 体积配额后更新内存 KV 并安排防抖原子落盘。
    func handleKVSet(pluginId: String, key: String, value: JSONValue) {
        var store = loadPluginKV(id: pluginId)
        let isNewKey = store[key] == nil
        guard !isNewKey || store.count < CollectorsConstants.pluginKVMaxKeys else {
            appendPluginLog(
                pluginId: pluginId,
                level: "warn",
                message: "KV quota exceeded: max \(CollectorsConstants.pluginKVMaxKeys) keys",
                ts: clock.nowTimestampMs()
            )
            return
        }
        store[key] = value
        guard let encoded = try? JSONEncoder().encode(store),
              encoded.count <= CollectorsConstants.pluginKVMaxTotalBytes else {
            appendPluginLog(
                pluginId: pluginId,
                level: "warn",
                message: "KV quota exceeded: serialized payload exceeds 64KB",
                ts: clock.nowTimestampMs()
            )
            return
        }
        kvStoreById[pluginId] = store
        scheduleKVFlush(pluginId: pluginId)
    }

    /// 从内存 KV 移除目标键并安排防抖原子落盘。
    func handleKVDelete(pluginId: String, key: String) {
        var store = loadPluginKV(id: pluginId)
        guard store.removeValue(forKey: key) != nil else {
            return
        }
        kvStoreById[pluginId] = store
        scheduleKVFlush(pluginId: pluginId)
    }

    /// 立即取消防抖任务并将指定插件的托管 KV 原子写入 data/kv.json。
    func flushPluginKVNow(pluginId: String) {
        kvFlushTasksById[pluginId]?.cancel()
        kvFlushTasksById.removeValue(forKey: pluginId)
        guard let store = kvStoreById[pluginId] else {
            return
        }
        writeKVToDisk(store: store, pluginId: pluginId)
    }

    /// 立即刷盘所有待写入的插件托管 KV 数据以防休眠或退出丢数据。
    func flushAllPluginKVNow() {
        let pendingIds = Set(kvFlushTasksById.keys).union(kvStoreById.keys)
        for pluginId in pendingIds {
            flushPluginKVNow(pluginId: pluginId)
        }
    }

    /// 在每秒 20 行限流保护下将单条插件日志追加至轮转文件 logs/plugin.log（总上限 512KB）。
    func appendPluginLog(pluginId: String, level: String, message: String, ts: Int64) {
        let secondBucket = ts / Int64(CoreConstants.millisecondsPerSecond)
        let current = logRateById[pluginId]
        if let current, current.secondBucket == secondBucket {
            guard current.count < CollectorsConstants.pluginLogMaxLinesPerSecond else {
                return
            }
            logRateById[pluginId] = (secondBucket, current.count + 1)
        } else {
            logRateById[pluginId] = (secondBucket, 1)
        }
        let line = formatLogLine(level: level, message: message, ts: ts)
        writeRotatedLogLine(line, pluginId: pluginId)
    }

    /// 将持久化 configJSON 文本解码为通用 JSON 对象字典，解码失败时返回空对象。
    func decodeConfigObject(_ rawJSON: String?) -> JSONObject {
        guard let rawJSON,
              let data = rawJSON.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(JSONObject.self, from: data) else {
            return [:]
        }
        return decoded
    }

    /// 安排 500ms 防抖异步任务将内存 KV 原子落盘。
    private func scheduleKVFlush(pluginId: String) {
        kvFlushTasksById[pluginId]?.cancel()
        let delayNanos = CollectorsConstants.pluginKVFlushDebounceMs * 1_000_000
        kvFlushTasksById[pluginId] = Task { [weak self] in
            try? await Task.sleep(nanoseconds: delayNanos)
            guard !Task.isCancelled else {
                return
            }
            await self?.flushPluginKVNow(pluginId: pluginId)
        }
    }

    /// 将插件 KV 字典原子写入 <pluginDir>/data/kv.json。
    private func writeKVToDisk(store: [String: JSONValue], pluginId: String) {
        let pluginDir = pluginDirectoryURL(for: pluginId)
        guard fileSystem.directoryExists(atPath: pluginDir.path) else {
            return
        }
        let dataDir = pluginDir.appendingPathComponent(CollectorsConstants.pluginDataDirName, isDirectory: true)
        try? fileSystem.createDirectory(at: dataDir)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(store) else {
            return
        }
        try? data.write(to: pluginKVFileURL(for: pluginId), options: .atomic)
    }

    /// 返回目标插件 data/kv.json 文件地址。
    private func pluginKVFileURL(for pluginId: String) -> URL {
        pluginDirectoryURL(for: pluginId)
            .appendingPathComponent(CollectorsConstants.pluginDataDirName, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.pluginKVFileName, isDirectory: false)
    }

    /// 格式化并脱敏单条插件运行日志行。
    private func formatLogLine(level: String, message: String, ts: Int64) -> String {
        let sanitizedHome = homeDirectoryPath.isEmpty
            ? message
            : message.replacingOccurrences(of: homeDirectoryPath, with: "~")
        let singleLine = sanitizedHome
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
        let clipped = String(singleLine.prefix(CollectorsConstants.pluginLogMaxLineChars))
        return "[\(ts)] [\(level.uppercased())] \(clipped)\n"
    }

    /// 按单文件 256KB 上限自动轮转 plugin.log -> plugin.log.1 并追加日志字节。
    private func writeRotatedLogLine(_ line: String, pluginId: String) {
        let pluginDir = pluginDirectoryURL(for: pluginId)
        guard fileSystem.directoryExists(atPath: pluginDir.path) else {
            return
        }
        let logsDir = pluginDir.appendingPathComponent(CollectorsConstants.pluginLogsDirName, isDirectory: true)
        try? fileSystem.createDirectory(at: logsDir)
        let activeURL = logsDir.appendingPathComponent(CollectorsConstants.pluginLogFileName)
        let rotatedURL = logsDir.appendingPathComponent(CollectorsConstants.pluginLogRotatedFileName)
        let lineData = Data(line.utf8)
        let fm = FileManager.default
        let currentSize = (try? fm.attributesOfItem(atPath: activeURL.path)[.size] as? Int) ?? 0
        if currentSize + lineData.count > CollectorsConstants.pluginLogSingleFileMaxBytes {
            if fm.fileExists(atPath: rotatedURL.path) {
                try? fm.removeItem(at: rotatedURL)
            }
            if fm.fileExists(atPath: activeURL.path) {
                try? fm.moveItem(at: activeURL, to: rotatedURL)
            }
        }
        if !fm.fileExists(atPath: activeURL.path) {
            fm.createFile(atPath: activeURL.path, contents: lineData)
            return
        }
        if let handle = try? FileHandle(forWritingTo: activeURL) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: lineData)
        }
    }

    /// 解析目标回滚快照标识，未显式传入时默认取最新可用快照。
    private func resolveTargetSnapshotId(pluginId: String, requested: String?) throws -> String {
        let available = listPluginSnapshots(id: pluginId)
        if let requested, !requested.isEmpty {
            guard available.contains(requested) else {
                throw SmartDesktopError.pluginRollbackFailed("未找到插件 '\(pluginId)' 的快照 '\(requested)'")
            }
            return requested
        }
        guard let latest = available.first else {
            throw SmartDesktopError.pluginRollbackFailed("插件 '\(pluginId)' 没有可回滚的历史快照")
        }
        return latest
    }

    /// 校验目标快照目录的清单、源码哈希完整性与原生或 WASM 编译产物存在性。
    private func verifySnapshotArtifacts(
        pluginId: String,
        snapshotDir: URL
    ) throws -> (manifest: RustPluginManifest, sourceHash: String) {
        let manifestURL = snapshotDir.appendingPathComponent(CollectorsConstants.pluginManifestFileName)
        let snapshotBinDir = snapshotDir.appendingPathComponent(CollectorsConstants.pluginBinDirName, isDirectory: true)
        let nativeURL = snapshotBinDir.appendingPathComponent(pluginId, isDirectory: false)
        let wasmURL = RustPluginCompiler.wasmArtifactURL(in: snapshotBinDir, pluginId: pluginId)
        guard let manifestData = try? Data(contentsOf: manifestURL),
              let manifest = try? JSONDecoder().decode(RustPluginManifest.self, from: manifestData),
              manifest.id == pluginId else {
            throw SmartDesktopError.pluginRollbackFailed("快照清单无效或与插件标识不匹配")
        }
        let hasArtifact = FileManager.default.isExecutableFile(atPath: nativeURL.path)
            || FileManager.default.fileExists(atPath: wasmURL.path)
        guard hasArtifact else {
            throw SmartDesktopError.pluginRollbackFailed("快照缺少可执行二进制或 WASM 产物")
        }
        let recordedHash = readRecordedSourceHash(in: snapshotDir)
        let computedHash = try? RustPluginCompiler.computeSourceHash(pluginDir: snapshotDir, buildKind: manifest.buildKind)
        guard let recordedHash, let computedHash, recordedHash == computedHash else {
            throw SmartDesktopError.pluginRollbackFailed("快照源码哈希校验失败，拒绝回滚")
        }
        return (manifest, recordedHash)
    }

    /// 将已校验快照的清单、哈希、源码与可执行二进制原子恢复至插件主目录（先 unlink 旧 bin 再 move）。
    private func restoreSnapshotFiles(pluginId: String, from snapshotDir: URL, to pluginDir: URL) throws {
        let fm = FileManager.default
        try replaceItem(
            from: snapshotDir.appendingPathComponent(CollectorsConstants.pluginManifestFileName),
            to: pluginDir.appendingPathComponent(CollectorsConstants.pluginManifestFileName),
            fileManager: fm
        )
        try replaceItem(
            from: snapshotDir.appendingPathComponent(CollectorsConstants.pluginSourceHashFileName),
            to: pluginDir.appendingPathComponent(CollectorsConstants.pluginSourceHashFileName),
            fileManager: fm
        )
        try replaceItem(
            from: snapshotDir.appendingPathComponent(CollectorsConstants.pluginSourceDirName, isDirectory: true),
            to: pluginDir.appendingPathComponent(CollectorsConstants.pluginSourceDirName, isDirectory: true),
            fileManager: fm
        )
        let snapshotCargo = snapshotDir.appendingPathComponent(CollectorsConstants.pluginCargoManifestFileName)
        if fm.fileExists(atPath: snapshotCargo.path) {
            try replaceItem(
                from: snapshotCargo,
                to: pluginDir.appendingPathComponent(CollectorsConstants.pluginCargoManifestFileName),
                fileManager: fm
            )
        }
        try installBinaryUnlinkThenMove(pluginId: pluginId, from: snapshotDir, to: pluginDir, fileManager: fm)
    }

    /// 先拷贝快照产物至临时文件，再先 unlink 旧产物并原子 move 就位，兼容原生二进制与 WASM 字节码。
    private func installBinaryUnlinkThenMove(
        pluginId: String,
        from snapshotDir: URL,
        to pluginDir: URL,
        fileManager fm: FileManager
    ) throws {
        let binDir = pluginDir.appendingPathComponent(CollectorsConstants.pluginBinDirName, isDirectory: true)
        try fileSystem.createDirectory(at: binDir)
        let snapBinDir = snapshotDir.appendingPathComponent(CollectorsConstants.pluginBinDirName, isDirectory: true)
        let isWasm = fm.fileExists(atPath: RustPluginCompiler.wasmArtifactURL(in: snapBinDir, pluginId: pluginId).path)
        let sourceBin = isWasm
            ? RustPluginCompiler.wasmArtifactURL(in: snapBinDir, pluginId: pluginId)
            : snapBinDir.appendingPathComponent(pluginId, isDirectory: false)
        let targetBin = isWasm
            ? RustPluginCompiler.wasmArtifactURL(in: binDir, pluginId: pluginId)
            : binDir.appendingPathComponent(pluginId, isDirectory: false)
        let oppositeBin = isWasm
            ? binDir.appendingPathComponent(pluginId, isDirectory: false)
            : RustPluginCompiler.wasmArtifactURL(in: binDir, pluginId: pluginId)
        try? fm.removeItem(at: oppositeBin)
        let tempBin = targetBin.appendingPathExtension(String(CollectorsConstants.pluginTempBinarySuffix.dropFirst()))
        if fm.fileExists(atPath: tempBin.path) {
            try fm.removeItem(at: tempBin)
        }
        try fm.copyItem(at: sourceBin, to: tempBin)
        if fm.fileExists(atPath: targetBin.path) {
            try fm.removeItem(at: targetBin)
        }
        try fm.moveItem(at: tempBin, to: targetBin)
        let mode = isWasm ? CollectorsConstants.pluginWasmPosixMode : CollectorsConstants.pluginExecutablePosixMode
        try fm.setAttributes([.posixPermissions: mode], ofItemAtPath: targetBin.path)
    }

    /// 用源路径条目替换目标路径条目并保留源快照文件完好。
    private func replaceItem(from source: URL, to target: URL, fileManager fm: FileManager) throws {
        if fm.fileExists(atPath: target.path) {
            try fm.removeItem(at: target)
        }
        try fm.copyItem(at: source, to: target)
    }

    /// 使用回滚后的清单、哈希与快照标识更新内存摘要并持久化至 SQLite。
    private func applyRolledBackState(
        pluginId: String,
        manifest: RustPluginManifest,
        sourceHash: String,
        snapshotId: String,
        pluginDir: URL
    ) throws -> RustPluginSummary {
        let nowMs = clock.nowTimestampMs()
        let existing = summariesById[pluginId]
        let preview = RustPluginCompiler.readSourcePreview(pluginDir: pluginDir)
        let approval = existing?.approvalState ?? .approved
        let enabled = existing?.enabled ?? false
        var updated = RustPluginSummary(
            id: manifest.id,
            name: manifest.name,
            description: manifest.description,
            version: manifest.version,
            buildKind: manifest.buildKind,
            source: manifest.source,
            topics: manifest.topics,
            permissions: manifest.permissions,
            intervalMs: intervalOverrideById[pluginId] ?? manifest.intervalMs,
            approvalState: approval,
            enabled: enabled,
            status: approval == .approved ? .stopped : .pendingApproval,
            sourceHash: sourceHash,
            sourcePreview: preview,
            lastError: nil,
            lastSignalAt: existing?.lastSignalAt,
            createdAt: existing?.createdAt ?? nowMs,
            updatedAt: nowMs
        )
        enrichSummary(&updated, manifest: manifest)
        manifestsById[pluginId] = manifest
        summariesById[pluginId] = updated
        restartCountsById[pluginId] = 0
        if approval == .approved {
            try recordApprovedIntegrityHashes(pluginId: pluginId, manifest: manifest, sourceHash: sourceHash)
        } else {
            clearApprovedIntegrityHashes(id: pluginId)
        }
        try persistSummaryState(updated, activeSnapshotId: snapshotId)
        return updated
    }

    /// 将日志文件内容按换行拆分为非空行数组。
    private func splitNonEmptyLines(_ text: String) -> [String] {
        text.split(whereSeparator: \.isNewline).map(String.init)
    }
}
