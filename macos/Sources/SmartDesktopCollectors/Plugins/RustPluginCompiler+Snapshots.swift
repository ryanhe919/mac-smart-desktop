// 扩展 RustPluginCompiler 提供覆盖编译前自动快照备份、产物完整性哈希与三份快照 FIFO 清理能力。
import CryptoKit
import Foundation
import SmartDesktopCore

/// 为 RustPluginCompiler 扩展版本快照创建、列表查询、产物完整性哈希与旧快照清理逻辑。
public extension RustPluginCompiler {
    /// 计算编译产物二进制或 WASM 字节码与 manifest.json 组合的确定性 SHA-256 十六进制摘要。
    static func computeArtifactHash(
        pluginDir: URL,
        pluginId: String,
        executionEngine: PluginExecutionEngine
    ) throws -> String {
        let manifestURL = pluginDir.appendingPathComponent(CollectorsConstants.pluginManifestFileName)
        let binDir = pluginDir.appendingPathComponent(CollectorsConstants.pluginBinDirName, isDirectory: true)
        let artifactURL = executionEngine == .wasm
            ? Self.wasmArtifactURL(in: binDir, pluginId: pluginId)
            : binDir.appendingPathComponent(pluginId, isDirectory: false)
        let manifestData = try Data(contentsOf: manifestURL)
        let artifactData = try Data(contentsOf: artifactURL)
        var hasher = SHA256()
        hasher.update(data: manifestData)
        hasher.update(data: Data([0]))
        hasher.update(data: Data(executionEngine.rawValue.utf8))
        hasher.update(data: Data([0]))
        hasher.update(data: artifactData)
        return CoreHashing.sha256Hex(of: hasher.finalize())
    }

    /// 若插件目录已存在完整清单、哈希与可执行产物则备份至 snapshots/<timestampMs>-<hash8>/ 并按 FIFO 裁剪。
    @discardableResult
    static func createSnapshotIfExisting(
        pluginDir: URL,
        pluginId: String,
        timestampMs: Int64 = SystemClock().nowTimestampMs()
    ) throws -> String? {
        let fm = FileManager.default
        let manifestURL = pluginDir.appendingPathComponent(CollectorsConstants.pluginManifestFileName)
        let hashURL = pluginDir.appendingPathComponent(CollectorsConstants.pluginSourceHashFileName)
        let srcURL = pluginDir.appendingPathComponent(CollectorsConstants.pluginSourceDirName, isDirectory: true)
        let binDir = pluginDir.appendingPathComponent(CollectorsConstants.pluginBinDirName, isDirectory: true)
        let nativeBinURL = binDir.appendingPathComponent(pluginId, isDirectory: false)
        let wasmBinURL = Self.wasmArtifactURL(in: binDir, pluginId: pluginId)
        let hasArtifact = fm.isExecutableFile(atPath: nativeBinURL.path) || fm.fileExists(atPath: wasmBinURL.path)
        guard fm.fileExists(atPath: manifestURL.path),
              fm.fileExists(atPath: hashURL.path),
              fm.fileExists(atPath: srcURL.path),
              hasArtifact,
              let rawHash = try? String(contentsOf: hashURL, encoding: .utf8) else {
            return nil
        }
        let hash = rawHash.trimmingCharacters(in: .whitespacesAndNewlines)
        guard PluginSignalTopicValidator.isValidSHA256Hex(hash) else {
            return nil
        }
        let snapshotId = "\(timestampMs)-\(hash.prefix(CollectorsConstants.pluginSnapshotHashPrefixLength))"
        let snapshotsRoot = pluginDir.appendingPathComponent(CollectorsConstants.pluginSnapshotsDirName, isDirectory: true)
        let snapshotDir = snapshotsRoot.appendingPathComponent(snapshotId, isDirectory: true)
        if fm.fileExists(atPath: snapshotDir.path) {
            return snapshotId
        }
        try copyArtifactsToSnapshot(
            pluginDir: pluginDir,
            pluginId: pluginId,
            snapshotDir: snapshotDir,
            fileManager: fm
        )
        try pruneSnapshotsFIFO(in: snapshotsRoot, maxCount: CollectorsConstants.pluginMaxSnapshots, fileManager: fm)
        return snapshotId
    }

    /// 列出指定插件目录下按名称降序排列（最新优先）的全部历史快照标识。
    static func listSnapshotIds(in pluginDir: URL) -> [String] {
        let snapshotsRoot = pluginDir.appendingPathComponent(CollectorsConstants.pluginSnapshotsDirName, isDirectory: true)
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: snapshotsRoot,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        return entries
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .map(\.lastPathComponent)
            .sorted(by: >)
    }

    /// 将当前插件的清单、哈希、源码目录、可选 Cargo.toml 与可执行产物复制至目标快照目录。
    private static func copyArtifactsToSnapshot(
        pluginDir: URL,
        pluginId: String,
        snapshotDir: URL,
        fileManager fm: FileManager
    ) throws {
        let snapshotBinDir = snapshotDir.appendingPathComponent(CollectorsConstants.pluginBinDirName, isDirectory: true)
        try fm.createDirectory(at: snapshotBinDir, withIntermediateDirectories: true)
        let manifestSrc = pluginDir.appendingPathComponent(CollectorsConstants.pluginManifestFileName)
        let hashSrc = pluginDir.appendingPathComponent(CollectorsConstants.pluginSourceHashFileName)
        let srcDir = pluginDir.appendingPathComponent(CollectorsConstants.pluginSourceDirName, isDirectory: true)
        let binDir = pluginDir.appendingPathComponent(CollectorsConstants.pluginBinDirName, isDirectory: true)
        let nativeBinSrc = binDir.appendingPathComponent(pluginId, isDirectory: false)
        let wasmBinSrc = Self.wasmArtifactURL(in: binDir, pluginId: pluginId)
        try fm.copyItem(at: manifestSrc, to: snapshotDir.appendingPathComponent(CollectorsConstants.pluginManifestFileName))
        try fm.copyItem(at: hashSrc, to: snapshotDir.appendingPathComponent(CollectorsConstants.pluginSourceHashFileName))
        try fm.copyItem(at: srcDir, to: snapshotDir.appendingPathComponent(CollectorsConstants.pluginSourceDirName, isDirectory: true))
        if fm.fileExists(atPath: wasmBinSrc.path) {
            try fm.copyItem(at: wasmBinSrc, to: Self.wasmArtifactURL(in: snapshotBinDir, pluginId: pluginId))
        }
        if fm.fileExists(atPath: nativeBinSrc.path) {
            try fm.copyItem(at: nativeBinSrc, to: snapshotBinDir.appendingPathComponent(pluginId, isDirectory: false))
        }
        let cargoToml = pluginDir.appendingPathComponent(CollectorsConstants.pluginCargoManifestFileName)
        if fm.fileExists(atPath: cargoToml.path) {
            try fm.copyItem(at: cargoToml, to: snapshotDir.appendingPathComponent(CollectorsConstants.pluginCargoManifestFileName))
        }
    }

    /// 按时间戳升序 FIFO 清理超出最大份数上限的历史快照目录。
    private static func pruneSnapshotsFIFO(
        in snapshotsRoot: URL,
        maxCount: Int,
        fileManager fm: FileManager
    ) throws {
        let entries = try fm.contentsOfDirectory(
            at: snapshotsRoot,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )
        let sorted = entries
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        guard sorted.count > maxCount else {
            return
        }
        let excess = sorted.prefix(sorted.count - maxCount)
        for oldDir in excess {
            try? fm.removeItem(at: oldDir)
        }
    }
}
