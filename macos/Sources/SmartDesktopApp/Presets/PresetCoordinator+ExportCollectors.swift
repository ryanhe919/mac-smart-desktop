// 扩展 PresetCoordinator 采集导出所需的受控背景图资产、纯文本 Rust 插件源码与可选桌面壁纸。
import Foundation
import SmartDesktopCollectors
import SmartDesktopCore
import SmartDesktopLLM

/// 为 PresetCoordinator 扩展背景图资产、纯文本插件源码脱敏与壁纸打包采集逻辑。
extension PresetCoordinator {
    /// 采集导出组件与默认外观引用的自定义背景图资产及可选低清未模糊原图缓存。
    func collectExportAssets(
        for widgets: [WidgetInstance],
        defaultAppearance: WidgetAppearance?,
        zipEntries: inout [PresetZipEntry]
    ) async -> [PresetAssetEntry] {
        guard let assetStore = widgetAssetStore else {
            return []
        }
        let assetRefs = extractCustomBackdropAssetRefs(widgets: widgets, defaultAppearance: defaultAppearance)
        var results: [PresetAssetEntry] = []
        var addedRawPaths: Set<String> = []
        for assetRef in assetRefs.prefix(CoreConstants.presetMaxAssetsCount) {
            guard let exported = await assetStore.readAssetForPresetExport(assetRef: assetRef) else {
                continue
            }
            let archivePath = "\(CoreConstants.presetAssetsPathPrefix)\(exported.assetRef)"
            zipEntries.append(PresetZipEntry(path: archivePath, data: exported.data))
            var rawArchivePath: String?
            var rawSha: String?
            var rawSize: Int?
            if let rawName = exported.rawFilename, let rawBytes = exported.rawData {
                let candidateRawPath = "\(CoreConstants.presetAssetsPathPrefix)\(rawName)"
                if addedRawPaths.insert(candidateRawPath.lowercased()).inserted {
                    zipEntries.append(PresetZipEntry(path: candidateRawPath, data: rawBytes))
                }
                rawArchivePath = candidateRawPath
                rawSha = PresetBundleValidator.sha256Hex(of: rawBytes)
                rawSize = rawBytes.count
            }
            results.append(
                PresetAssetEntry(
                    assetRef: exported.assetRef,
                    archivePath: archivePath,
                    sha256: PresetBundleValidator.sha256Hex(of: exported.data),
                    mimeType: exported.mimeType,
                    sizeBytes: exported.data.count,
                    rawArchivePath: rawArchivePath,
                    rawSha256: rawSha,
                    rawSizeBytes: rawSize
                )
            )
        }
        return results
    }

    /// 采集导出组件绑定的 Rust 插件纯文本源码、清单与经隐私脱敏的非敏感配置（绝不含二进制）。
    func collectExportPlugins(
        for widgets: [WidgetInstance],
        zipEntries: inout [PresetZipEntry]
    ) async -> [PresetPluginEntry] {
        guard let host = rustPluginHost else {
            return []
        }
        let summaries = await host.listPlugins()
        let summariesById = Dictionary(uniqueKeysWithValues: summaries.map { ($0.id, $0) })
        var seenIds: Set<String> = []
        var entries: [PresetPluginEntry] = []
        for pluginId in widgets.compactMap(\.pluginId) {
            guard seenIds.insert(pluginId).inserted,
                  PluginSignalTopicValidator.isValidPluginId(pluginId),
                  entries.count < CoreConstants.presetMaxPluginsCount else {
                continue
            }
            if let built = buildExportedPluginEntry(
                pluginId: pluginId,
                pluginsRoot: host.pluginsDirectoryURL,
                summary: summariesById[pluginId],
                zipEntries: &zipEntries
            ) {
                entries.append(built)
            }
        }
        return entries
    }

    /// 当用户显式勾选壁纸时校验当前系统壁纸体积在 1 KB 到 8 MB 之间且具备有效栅格图像魔数并打包。
    func collectExportWallpaperIfRequested(
        includeWallpaper: Bool,
        theme: ThemeState,
        zipEntries: inout [PresetZipEntry]
    ) async throws -> PresetWallpaperEntry? {
        guard includeWallpaper else {
            return nil
        }
        guard let path = await wallpaperManager?.currentWallpaperPath(), !path.isEmpty else {
            throw SmartDesktopError.actionFailed(PresetSettingsText.exportWallpaperMissingPathError)
        }
        let data = try readBoundedWallpaperData(at: URL(fileURLWithPath: path).resolvingSymlinksInPath())
        let validated: ValidatedWallpaperImage
        do {
            validated = try WallpaperImageValidator.validate(data)
        } catch {
            throw SmartDesktopError.presetInvalidArchive(PresetSettingsText.exportWallpaperFormatError)
        }
        let archivePath = "\(CoreConstants.presetWallpaperEntryPrefix)\(validated.fileExtension)"
        zipEntries.append(PresetZipEntry(path: archivePath, data: validated.data))
        return PresetWallpaperEntry(
            archivePath: archivePath,
            sha256: PresetBundleValidator.sha256Hex(of: validated.data),
            mimeType: validated.mimeType,
            sizeBytes: validated.data.count,
            wallpaperTone: theme.wallpaperTone,
            wallpaperLuminance: theme.wallpaperLuminance,
            dominantColor: nil
        )
    }

    /// 读盘前校验系统壁纸常规文件属性与 1 KB 到 8 MB 体积边界后再读取图像字节。
    private func readBoundedWallpaperData(at fileURL: URL) throws -> Data {
        let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values?.isRegularFile == true,
              let fileSize = values?.fileSize,
              fileSize >= CoreConstants.presetMinWallpaperBytes,
              fileSize <= CoreConstants.presetMaxWallpaperBytes else {
            throw SmartDesktopError.presetInvalidArchive(PresetSettingsText.exportWallpaperSizeError)
        }
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch {
            throw SmartDesktopError.actionFailed(
                "\(PresetSettingsText.exportWallpaperReadFailedPrefix)\(error.localizedDescription)"
            )
        }
        guard data.count >= CoreConstants.presetMinWallpaperBytes,
              data.count <= CoreConstants.presetMaxWallpaperBytes else {
            throw SmartDesktopError.presetInvalidArchive(PresetSettingsText.exportWallpaperSizeError)
        }
        return data
    }

    /// 从导出组件与默认外观中提取去重后的 user_file 与 ai_generated 背景图资产引用列表。
    private func extractCustomBackdropAssetRefs(
        widgets: [WidgetInstance],
        defaultAppearance: WidgetAppearance?
    ) -> [String] {
        var assetRefs: [String] = []
        var seen: Set<String> = []
        let allAppearances = widgets.compactMap(\.appearance) + [defaultAppearance].compactMap(\.self)
        for appearance in allAppearances {
            guard appearance.backdrop?.kind == .image,
                  let image = appearance.backdrop?.image,
                  image.source == .userFile || image.source == .aiGenerated,
                  seen.insert(image.assetRef).inserted else {
                continue
            }
            assetRefs.append(image.assetRef)
        }
        return assetRefs
    }

    /// 从本地插件目录按白名单收集纯文本源码与清单，剔除 path 字段并经 PrivacyRedactor 脱敏配置。
    private func buildExportedPluginEntry(
        pluginId: String,
        pluginsRoot: URL,
        summary: RustPluginSummary?,
        zipEntries: inout [PresetZipEntry]
    ) -> PresetPluginEntry? {
        let pluginDir = pluginsRoot.appendingPathComponent(pluginId, isDirectory: true)
        guard let manifest = loadContainedPluginManifest(pluginId: pluginId, in: pluginDir) else {
            return nil
        }
        let sourceMap = collectAllowlistedPluginSources(in: pluginDir, buildKind: manifest.buildKind)
        guard !sourceMap.isEmpty,
              let sourceSha = try? PresetBundleValidator.computePluginSourceHash(
                  buildKind: manifest.buildKind,
                  sourceFilesByRelativePath: sourceMap
              ) else {
            return nil
        }
        let archiveDir = "\(CoreConstants.presetPluginsPathPrefix)\(pluginId)"
        guard let sortedFiles = appendExportedPluginZipEntries(
            manifest: manifest,
            sourceMap: sourceMap,
            archiveDir: archiveDir,
            zipEntries: &zipEntries
        ) else {
            return nil
        }
        let sanitized = sanitizePluginConfig(summary?.config, schema: manifest.configSchema)
        return PresetPluginEntry(
            id: manifest.id,
            name: manifest.name,
            description: manifest.description,
            version: manifest.version,
            buildKind: manifest.buildKind,
            topics: manifest.topics,
            permissions: manifest.permissions,
            intervalMs: manifest.intervalMs,
            commands: manifest.commands,
            configSchema: manifest.configSchema,
            sanitizedConfig: sanitized,
            samplePayloads: manifest.samplePayloads,
            executionEngine: manifest.executionEngine,
            sourceSha256: sourceSha,
            archiveDir: archiveDir,
            sourceFiles: sortedFiles
        )
    }

    /// 在确认 manifest.json 严格位于插件目录内部且大小合规后解码 RustPluginManifest。
    private func loadContainedPluginManifest(pluginId: String, in pluginDir: URL) -> RustPluginManifest? {
        let resolvedRoot = pluginDir.standardizedFileURL.resolvingSymlinksInPath()
        let rootPrefix = resolvedRoot.path.hasSuffix("/") ? resolvedRoot.path : "\(resolvedRoot.path)/"
        let candidate = resolvedRoot.appendingPathComponent(CoreConstants.presetPluginManifestFileName)
        guard let raw = readContainedUTF8File(at: candidate, rootPrefix: rootPrefix),
              let manifest = try? JSONDecoder().decode(RustPluginManifest.self, from: raw),
              manifest.id == pluginId else {
            return nil
        }
        return manifest
    }

    /// 将规范化 manifest.json 与全部排序源码条目追加到待打包 ZIP 列表并返回文件名列表。
    private func appendExportedPluginZipEntries(
        manifest: RustPluginManifest,
        sourceMap: [String: Data],
        archiveDir: String,
        zipEntries: inout [PresetZipEntry]
    ) -> [String]? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let normalizedManifestData = try? encoder.encode(manifest) else {
            return nil
        }
        zipEntries.append(
            PresetZipEntry(
                path: "\(archiveDir)/\(CoreConstants.presetPluginManifestFileName)",
                data: normalizedManifestData
            )
        )
        let sortedFiles = sourceMap.keys.sorted()
        for relativePath in sortedFiles {
            if let fileData = sourceMap[relativePath] {
                zipEntries.append(PresetZipEntry(path: "\(archiveDir)/\(relativePath)", data: fileData))
            }
        }
        return sortedFiles
    }

    /// 按白名单枚举插件目录下的纯文本源码（src/**/*.rs 与可选 Cargo.toml/Cargo.lock），跳过所有产物与数据目录。
    private func collectAllowlistedPluginSources(
        in pluginDir: URL,
        buildKind: PluginBuildKind
    ) -> [String: Data] {
        let resolvedRoot = pluginDir.standardizedFileURL.resolvingSymlinksInPath()
        let rootPrefix = resolvedRoot.path.hasSuffix("/") ? resolvedRoot.path : "\(resolvedRoot.path)/"
        var files: [String: Data] = [:]
        if buildKind == .cargo {
            let cargoFiles = [
                CoreConstants.presetPluginCargoTomlFileName,
                CoreConstants.presetPluginCargoLockFileName,
            ]
            for manifestName in cargoFiles {
                let candidate = resolvedRoot.appendingPathComponent(manifestName)
                if let data = readContainedUTF8File(at: candidate, rootPrefix: rootPrefix) {
                    files[manifestName] = data
                }
            }
        }
        let srcDir = resolvedRoot.appendingPathComponent(CoreConstants.presetPluginSourceDirName, isDirectory: true)
        if let enumerator = FileManager.default.enumerator(at: srcDir, includingPropertiesForKeys: [.isRegularFileKey]) {
            for case let fileURL as URL in enumerator
                where fileURL.pathExtension == CoreConstants.presetPluginRustFileExtension {
                let canonical = fileURL.standardizedFileURL.resolvingSymlinksInPath()
                guard canonical.path.hasPrefix(rootPrefix) else {
                    continue
                }
                let relative = String(canonical.path.dropFirst(rootPrefix.count))
                guard relative.range(of: CoreConstants.presetPluginSourceFileRegexPattern, options: .regularExpression) != nil,
                      let data = readContainedUTF8File(at: canonical, rootPrefix: rootPrefix) else {
                    continue
                }
                files[relative] = data
                if files.count >= CoreConstants.presetMaxPluginSourceFiles {
                    break
                }
            }
        }
        return files
    }

    /// 校验候选文件经软链解析仍在插件根目录前缀内、大小合规且为有效 UTF-8 文本后读取其字节。
    private func readContainedUTF8File(at fileURL: URL, rootPrefix: String) -> Data? {
        let canonical = fileURL.standardizedFileURL.resolvingSymlinksInPath()
        guard canonical.path.hasPrefix(rootPrefix) else {
            return nil
        }
        let values = try? canonical.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values?.isRegularFile == true,
              let fileSize = values?.fileSize,
              fileSize <= CoreConstants.presetMaxSingleEntryBytes,
              let data = try? Data(contentsOf: canonical),
              String(data: data, encoding: .utf8) != nil else {
            return nil
        }
        return data
    }

    /// 移除插件配置中所有 path 类型字段并对剩余字符串值递归执行 PrivacyRedactor 脱敏。
    private func sanitizePluginConfig(_ config: JSONObject?, schema: [PluginFieldSpec]?) -> JSONObject? {
        guard let config, !config.isEmpty else {
            return nil
        }
        let pathKeys = Set((schema ?? []).filter { $0.type == .path }.map(\.key))
        let redactor = PrivacyRedactor()
        var sanitized: JSONObject = [:]
        for (key, value) in config where !pathKeys.contains(key) {
            sanitized[key] = redactJSONValue(value, using: redactor)
        }
        return sanitized.isEmpty ? nil : sanitized
    }

    /// 递归对 JSONValue 中全部字符串节点执行隐私脱敏。
    private func redactJSONValue(_ value: JSONValue, using redactor: PrivacyRedactor) -> JSONValue {
        switch value {
        case let .string(text):
            return .string(redactor.redactText(text))
        case let .array(items):
            return .array(items.map { redactJSONValue($0, using: redactor) })
        case let .object(dict):
            var next: JSONObject = [:]
            for (k, v) in dict {
                next[k] = redactJSONValue(v, using: redactor)
            }
            return .object(next)
        case .null, .bool, .int, .double:
            return value
        }
    }
}
