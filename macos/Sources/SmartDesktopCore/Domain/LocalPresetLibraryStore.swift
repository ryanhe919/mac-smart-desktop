// 管理 ~/Library/Application Support/SmartDesktop/Presets 下的统一文件式 .sdpreset 本地方案库。
import Foundation
import OSLog

/// 负责本地方案库目录中 .sdpreset 归档文件的安全列举、原子保存、重命名与删除。
public struct LocalPresetLibraryStore: Sendable {
    public let directoryURL: URL

    /// 使用默认或可注入自定义方案库根目录初始化本地方案库存储服务。
    public init(directoryURL: URL = LocalPresetLibraryStore.defaultDirectoryURL()) {
        self.directoryURL = directoryURL
    }

    /// 返回生产默认本地方案库目录 ~/Library/Application Support/SmartDesktop/Presets。
    public static func defaultDirectoryURL() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
                CoreConstants.presetAppSupportFallbackRelativePath
            )
        return appSupport
            .appendingPathComponent(CoreConstants.applicationSupportDirectoryName, isDirectory: true)
            .appendingPathComponent(CoreConstants.presetsDirectoryName, isDirectory: true)
    }

    /// 校验 presetId 合法性与防符号链接穿越前缀后返回规范方案归档文件地址。
    public func presetFileURL(for presetId: String) throws -> URL {
        guard presetId.range(of: CoreConstants.presetIdRegexPattern, options: .regularExpression) != nil else {
            throw SmartDesktopError.presetInvalidArchive("Invalid presetId '\(presetId)'")
        }
        let resolvedRoot = directoryURL.standardizedFileURL.resolvingSymlinksInPath()
        let filename = "\(presetId).\(CoreConstants.presetFileExtension)"
        let candidate = resolvedRoot.appendingPathComponent(filename, isDirectory: false)
        let canonical = candidate.standardizedFileURL.resolvingSymlinksInPath()
        let rootPrefix = resolvedRoot.path.hasSuffix("/") ? resolvedRoot.path : "\(resolvedRoot.path)/"
        guard canonical.path.hasPrefix(rootPrefix),
              canonical.lastPathComponent == filename else {
            throw SmartDesktopError.presetInvalidArchive("Preset path escapes local library directory")
        }
        return canonical
    }

    /// 枚举本地方案库全部合法 .sdpreset 文件，仅按需读取 preset.json 并按更新时间降序返回摘要。
    public func listPresets() -> [LocalPresetSummary] {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        var summaries: [LocalPresetSummary] = []
        for url in urls where url.pathExtension.lowercased() == CoreConstants.presetFileExtension {
            if let summary = loadSummaryIfValid(at: url) {
                summaries.append(summary)
            }
        }
        return summaries.sorted { lhs, rhs in
            if lhs.updatedAt != rhs.updatedAt {
                return lhs.updatedAt > rhs.updatedAt
            }
            return lhs.presetId < rhs.presetId
        }
    }

    /// 在校验目录存在性与归档路径安全后将 .sdpreset 字节数据原子落盘至本地方案库。
    @discardableResult
    public func saveArchive(data: Data, presetId: String) throws -> URL {
        guard data.count <= CoreConstants.presetMaxArchiveBytes else {
            throw SmartDesktopError.presetInvalidArchive("Preset archive exceeds 32 MB size limit")
        }
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        let targetURL = try presetFileURL(for: presetId)
        do {
            try data.write(to: targetURL, options: .atomic)
        } catch {
            throw SmartDesktopError.actionFailed("Failed writing preset archive: \(error.localizedDescription)")
        }
        return targetURL
    }

    /// 在内存中更新指定本地方案 preset.json 的名称与更新时间并原子重写整个 .sdpreset 归档。
    public func renamePreset(
        presetId: String,
        newName: String,
        nowMs: Int64
    ) throws -> LocalPresetSummary {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= CoreConstants.presetMaxNameLength else {
            throw SmartDesktopError.invalidParams("Preset name must be between 1 and 80 characters")
        }
        let fileURL = try presetFileURL(for: presetId)
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            throw SmartDesktopError.presetInvalidArchive("Preset '\(presetId)' does not exist")
        }
        let rawArchive = try readBoundedArchiveData(at: fileURL)
        var entries = try PresetZipArchive.read(data: rawArchive)
        let validated = try PresetBundleValidator.validate(entries: entries)
        var updatedBundle = validated.bundle
        updatedBundle.metadata.name = trimmed
        updatedBundle.metadata.updatedAt = max(0, nowMs)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        entries[CoreConstants.presetManifestEntryPath] = try encoder.encode(updatedBundle)
        let zipEntries = entries.map { PresetZipEntry(path: $0.key, data: $0.value) }
        let updatedData = try PresetZipArchive.write(entries: zipEntries)
        try updatedData.write(to: fileURL, options: .atomic)
        return makeSummary(bundle: updatedBundle, fileURL: fileURL, fileSizeBytes: Int64(updatedData.count))
    }

    /// 校验目标路径在受控目录内后安全删除指定本地方案文件。
    public func deletePreset(presetId: String) throws {
        let fileURL = try presetFileURL(for: presetId)
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            throw SmartDesktopError.presetInvalidArchive("Preset '\(presetId)' not found")
        }
        do {
            try FileManager.default.removeItem(at: fileURL)
        } catch {
            throw SmartDesktopError.actionFailed("Failed deleting preset: \(error.localizedDescription)")
        }
    }

    /// 基于用户输入名称或推荐前缀生成合法且在本地方案库内不重名的 ASCII presetId。
    public func makeUniquePresetId(suggestedBase: String) -> String {
        let sanitized = Self.sanitizePresetIdStem(suggestedBase)
        let fm = FileManager.default
        if let firstURL = try? presetFileURL(for: sanitized), !fm.fileExists(atPath: firstURL.path) {
            return sanitized
        }
        let truncated = String(sanitized.prefix(CoreConstants.presetIdMaxIndexedStemLength))
        for suffix in CoreConstants.presetIdDisambiguationMin ... CoreConstants.presetIdDisambiguationMax {
            let candidate = "\(truncated)-\(suffix)"
            if let url = try? presetFileURL(for: candidate), !fm.fileExists(atPath: url.path) {
                return candidate
            }
        }
        let shortId = UUID().uuidString
            .replacingOccurrences(of: "-", with: "")
            .lowercased()
            .prefix(CoreConstants.presetShortUUIDLength)
        return "\(CoreConstants.presetDefaultIdPrefix)\(shortId)"
    }

    /// 从任意标题清洗出满足 presetId 正则约束的规范化 ASCII 文件名主干。
    public static func sanitizePresetIdStem(_ raw: String) -> String {
        let lowered = raw.lowercased()
        var scalars: [UnicodeScalar] = []
        var previousDash = false
        for scalar in lowered.unicodeScalars {
            let isAlnum = (scalar.value >= CoreConstants.presetASCIIDigitMin
                && scalar.value <= CoreConstants.presetASCIIDigitMax)
                || (scalar.value >= CoreConstants.presetASCIILowerMin
                    && scalar.value <= CoreConstants.presetASCIILowerMax)
            if isAlnum {
                scalars.append(scalar)
                previousDash = false
            } else if !scalars.isEmpty, !previousDash {
                scalars.append("-")
                previousDash = true
            }
        }
        while scalars.last == "-" {
            scalars.removeLast()
        }
        let candidate = String(String.UnicodeScalarView(scalars).prefix(CoreConstants.presetMaxIdLength))
        if candidate.range(of: CoreConstants.presetIdRegexPattern, options: .regularExpression) != nil {
            return candidate
        }
        let shortId = UUID().uuidString
            .replacingOccurrences(of: "-", with: "")
            .lowercased()
            .prefix(CoreConstants.presetShortUUIDLength)
        return "\(CoreConstants.presetDefaultIdPrefix)\(shortId)"
    }

    /// 读盘前校验常规文件与 32 MB 体积上限后再加载方案归档字节。
    private func readBoundedArchiveData(at fileURL: URL) throws -> Data {
        let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard values?.isRegularFile == true,
              values?.isSymbolicLink != true,
              let fileSize = values?.fileSize,
              fileSize > 0,
              fileSize <= CoreConstants.presetMaxArchiveBytes else {
            throw SmartDesktopError.presetInvalidArchive("Preset archive exceeds 32 MB size limit or is invalid")
        }
        return try Data(contentsOf: fileURL)
    }

    /// 轻量解压并读取单个本地方案文件的 preset.json 构建列表摘要，损坏文件记录告警并跳过。
    private func loadSummaryIfValid(at url: URL) -> LocalPresetSummary? {
        let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard values?.isRegularFile == true,
              values?.isSymbolicLink != true,
              let fileSize = values?.fileSize,
              fileSize > 0,
              fileSize <= CoreConstants.presetMaxArchiveBytes else {
            return nil
        }
        let stem = url.deletingPathExtension().lastPathComponent
        guard let safeURL = try? presetFileURL(for: stem) else {
            return nil
        }
        do {
            let data = try readBoundedArchiveData(at: safeURL)
            let manifestData = try PresetZipArchive.readEntry(
                named: CoreConstants.presetManifestEntryPath,
                from: data
            )
            let bundle = try JSONDecoder().decode(PresetBundle.self, from: manifestData)
            return makeSummary(bundle: bundle, fileURL: safeURL, fileSizeBytes: Int64(data.count))
        } catch {
            AppLogger.warning(
                category: .core,
                "Skipped invalid local preset archive '\(url.lastPathComponent)'",
                detail: error.localizedDescription
            )
            return nil
        }
    }

    /// 将解码后的方案根模型与文件元数据投影为 LocalPresetSummary。
    private func makeSummary(
        bundle: PresetBundle,
        fileURL: URL,
        fileSizeBytes: Int64
    ) -> LocalPresetSummary {
        let stem = fileURL.deletingPathExtension().lastPathComponent
        let cards = bundle.widgets
            .filter { $0.status == .active }
            .map(PresetPreviewCardItem.init(entry:))
        return LocalPresetSummary(
            presetId: stem,
            name: bundle.metadata.name,
            description: bundle.metadata.description,
            author: bundle.metadata.author,
            tags: bundle.metadata.tags ?? [],
            scope: bundle.scope,
            widgetCount: bundle.widgets.count,
            pluginCount: bundle.plugins.count,
            hasWallpaper: bundle.metadata.includesWallpaper && bundle.wallpaper != nil,
            includesWidgetState: bundle.metadata.includesWidgetState,
            fileSizeBytes: fileSizeBytes,
            createdAt: bundle.metadata.createdAt,
            updatedAt: bundle.metadata.updatedAt,
            fileURL: fileURL,
            previewGrid: bundle.layout.grid,
            previewCards: cards
        )
    }
}
