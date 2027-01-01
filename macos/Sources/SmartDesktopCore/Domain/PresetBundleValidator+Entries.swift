// 扩展 PresetBundleValidator 执行方案包内背景图资产、纯文本 Rust 插件源码与可选壁纸完整性核对。
import Foundation

/// 为 PresetBundleValidator 扩展资产、插件源码哈希与壁纸条目的字节级完整性校验逻辑。
extension PresetBundleValidator {
    /// 校验全部背景图资产及可选低清原图的归档存在性、字节数、SHA-256 与图像魔数。
    static func validateAssets(
        _ assets: [PresetAssetEntry],
        entries: [String: Data],
        declaredPaths: inout Set<String>
    ) throws {
        guard assets.count <= CoreConstants.presetMaxAssetsCount else {
            throw SmartDesktopError.presetInvalidArchive("Preset assets count exceeds 64")
        }
        var seenRefs: Set<String> = []
        for asset in assets {
            guard matchesRegex(CoreConstants.widgetAssetIdRegexPattern, in: asset.assetRef),
                  seenRefs.insert(asset.assetRef).inserted,
                  asset.archivePath == "\(CoreConstants.presetAssetsPathPrefix)\(asset.assetRef)",
                  CoreConstants.presetAllowedAssetMimeTypes.contains(asset.mimeType),
                  PluginSignalTopicValidator.isValidSHA256Hex(asset.sha256),
                  asset.sizeBytes >= CoreConstants.presetMinAssetBytes,
                  asset.sizeBytes <= CoreConstants.presetMaxAssetBytes else {
                throw SmartDesktopError.presetInvalidArchive("Invalid preset asset descriptor '\(asset.assetRef)'")
            }
            guard let bytes = entries[asset.archivePath],
                  bytes.count == asset.sizeBytes,
                  sha256Hex(of: bytes) == asset.sha256,
                  matchesImageMagic(bytes, mimeType: asset.mimeType) else {
                throw SmartDesktopError.presetInvalidArchive("Preset asset integrity mismatch for '\(asset.assetRef)'")
            }
            declaredPaths.insert(asset.archivePath)
            try validateRawAssetIfPresent(asset, entries: entries, declaredPaths: &declaredPaths)
        }
    }

    /// 校验方案内全部纯文本 Rust 插件条目的 manifest.json、白名单源码文件与确定性源码 SHA-256。
    static func validatePlugins(
        _ plugins: [PresetPluginEntry],
        entries: [String: Data],
        declaredPaths: inout Set<String>,
        auditCargoManifests: Bool
    ) throws {
        guard plugins.count <= CoreConstants.presetMaxPluginsCount else {
            throw SmartDesktopError.presetInvalidArchive("Preset plugins count exceeds 32")
        }
        var seenIds: Set<String> = []
        for plugin in plugins {
            guard seenIds.insert(plugin.id).inserted else {
                throw SmartDesktopError.presetInvalidArchive("Duplicate preset plugin id '\(plugin.id)'")
            }
            try validateSinglePlugin(
                plugin,
                entries: entries,
                declaredPaths: &declaredPaths,
                auditCargoManifests: auditCargoManifests
            )
        }
    }

    /// 校验可选桌面壁纸的路径规范、1 KB 到 8 MB 体积区间、SHA-256、图像魔数与预览元数据。
    static func validateWallpaper(
        _ wallpaper: PresetWallpaperEntry?,
        entries: [String: Data],
        declaredPaths: inout Set<String>
    ) throws {
        guard let wallpaper else {
            return
        }
        guard matchesRegex(CoreConstants.presetWallpaperEntryRegexPattern, in: wallpaper.archivePath),
              CoreConstants.presetAllowedAssetMimeTypes.contains(wallpaper.mimeType),
              PluginSignalTopicValidator.isValidSHA256Hex(wallpaper.sha256),
              wallpaper.sizeBytes >= CoreConstants.presetMinWallpaperBytes,
              wallpaper.sizeBytes <= CoreConstants.presetMaxWallpaperBytes else {
            throw SmartDesktopError.presetInvalidArchive("Invalid preset wallpaper metadata")
        }
        if let lum = wallpaper.wallpaperLuminance,
           !WidgetAppearanceValidator.isInRange(
               lum,
               min: CoreConstants.widgetBackdropMinLuminance,
               max: CoreConstants.widgetBackdropMaxLuminance
           ) {
            throw SmartDesktopError.presetInvalidArchive("Invalid preset wallpaperLuminance")
        }
        if let dominant = wallpaper.dominantColor, !WidgetAppearanceValidator.isValidHexColor(dominant) {
            throw SmartDesktopError.presetInvalidArchive("Invalid preset wallpaper dominantColor")
        }
        guard let bytes = entries[wallpaper.archivePath],
              bytes.count == wallpaper.sizeBytes,
              sha256Hex(of: bytes) == wallpaper.sha256,
              matchesImageMagic(bytes, mimeType: wallpaper.mimeType) else {
            throw SmartDesktopError.presetInvalidArchive("Preset wallpaper integrity or magic header mismatch")
        }
        declaredPaths.insert(wallpaper.archivePath)
    }

    /// 校验可选低清未模糊原图缓存的三元组完整性、PNG 魔数与 SHA-256 哈希。
    private static func validateRawAssetIfPresent(
        _ asset: PresetAssetEntry,
        entries: [String: Data],
        declaredPaths: inout Set<String>
    ) throws {
        let hasAny = asset.rawArchivePath != nil || asset.rawSha256 != nil || asset.rawSizeBytes != nil
        guard hasAny else {
            return
        }
        guard let rawPath = asset.rawArchivePath,
              let rawSha = asset.rawSha256,
              let rawSize = asset.rawSizeBytes,
              matchesRegex(CoreConstants.presetRawAssetEntryRegexPattern, in: rawPath),
              PluginSignalTopicValidator.isValidSHA256Hex(rawSha),
              rawSize >= CoreConstants.presetMinAssetBytes,
              rawSize <= CoreConstants.presetMaxAssetBytes,
              let rawBytes = entries[rawPath],
              rawBytes.count == rawSize,
              sha256Hex(of: rawBytes) == rawSha,
              matchesImageMagic(rawBytes, mimeType: CoreConstants.wallpaperPNGMimeType) else {
            throw SmartDesktopError.presetInvalidArchive("Invalid raw backdrop cache for asset '\(asset.assetRef)'")
        }
        declaredPaths.insert(rawPath)
    }

    /// 校验单个 Rust 插件的元数据边界、归档清单文件、全部源码文件及重算 SHA-256 一致性。
    private static func validateSinglePlugin(
        _ plugin: PresetPluginEntry,
        entries: [String: Data],
        declaredPaths: inout Set<String>,
        auditCargoManifests: Bool
    ) throws {
        try validatePluginMetadata(plugin)
        try validatePluginManifestConsistency(plugin, entries: entries, declaredPaths: &declaredPaths)
        let sourceMap = try collectAndValidatePluginSources(
            plugin,
            entries: entries,
            declaredPaths: &declaredPaths
        )
        if plugin.buildKind == .cargo {
            try validateCargoPluginStructureAndAudit(
                plugin: plugin,
                sourceMap: sourceMap,
                auditCargoManifests: auditCargoManifests
            )
        }
        let recomputedHash = try computePluginSourceHash(
            buildKind: plugin.buildKind,
            sourceFilesByRelativePath: sourceMap
        )
        guard recomputedHash == plugin.sourceSha256 else {
            throw SmartDesktopError.presetInvalidArchive("Plugin '\(plugin.id)' sourceSha256 mismatch")
        }
    }

    /// 校验归档内 manifest.json 与 PresetPluginEntry 的全部核心安全元数据完全一致。
    private static func validatePluginManifestConsistency(
        _ plugin: PresetPluginEntry,
        entries: [String: Data],
        declaredPaths: inout Set<String>
    ) throws {
        let manifestPath = "\(plugin.archiveDir)/\(CoreConstants.presetPluginManifestFileName)"
        guard let manifestBytes = entries[manifestPath],
              let decodedManifest = try? JSONDecoder().decode(RustPluginManifest.self, from: manifestBytes),
              decodedManifest.id == plugin.id,
              decodedManifest.buildKind == plugin.buildKind,
              decodedManifest.topics == plugin.topics,
              decodedManifest.permissions == plugin.permissions,
              decodedManifest.intervalMs == plugin.intervalMs,
              decodedManifest.version == plugin.version else {
            throw SmartDesktopError.presetInvalidArchive("Missing or inconsistent manifest.json for '\(plugin.id)'")
        }
        declaredPaths.insert(manifestPath)
    }

    /// 校验单文件与 Cargo 插件的源码路径集合白名单、UTF-8 编码并登记已声明路径。
    private static func collectAndValidatePluginSources(
        _ plugin: PresetPluginEntry,
        entries: [String: Data],
        declaredPaths: inout Set<String>
    ) throws -> [String: Data] {
        if plugin.buildKind == .rustcSingle {
            guard plugin.sourceFiles == [CoreConstants.presetPluginMainSourcePath] else {
                throw SmartDesktopError.presetInvalidArchive(
                    "Single-file plugin '\(plugin.id)' sourceFiles must be strictly [\"src/main.rs\"]"
                )
            }
        }
        var sourceMap: [String: Data] = [:]
        var seenFiles: Set<String> = []
        for relativePath in plugin.sourceFiles {
            guard matchesRegex(CoreConstants.presetPluginSourceFileRegexPattern, in: relativePath),
                  seenFiles.insert(relativePath.lowercased()).inserted else {
                throw SmartDesktopError.presetInvalidArchive("Invalid plugin source file '\(relativePath)'")
            }
            let fullPath = "\(plugin.archiveDir)/\(relativePath)"
            guard let fileData = entries[fullPath], String(data: fileData, encoding: .utf8) != nil else {
                throw SmartDesktopError.presetInvalidArchive("Missing or non-UTF8 plugin source '\(fullPath)'")
            }
            sourceMap[relativePath] = fileData
            declaredPaths.insert(fullPath)
        }
        return sourceMap
    }

    /// 校验 Cargo 插件必须包含 Cargo.toml 与至少一个 src/*.rs，并按需执行 Cargo.toml 安全审计。
    private static func validateCargoPluginStructureAndAudit(
        plugin: PresetPluginEntry,
        sourceMap: [String: Data],
        auditCargoManifests: Bool
    ) throws {
        guard let cargoData = sourceMap[CoreConstants.presetPluginCargoTomlFileName],
              let cargoText = String(data: cargoData, encoding: .utf8) else {
            throw SmartDesktopError.presetInvalidArchive("Cargo plugin '\(plugin.id)' is missing Cargo.toml")
        }
        let hasRustSource = sourceMap.keys.contains {
            $0.hasPrefix(CoreConstants.presetPluginSourcePrefix)
                && $0.hasSuffix(CoreConstants.presetPluginRustExtension)
        }
        guard hasRustSource else {
            throw SmartDesktopError.presetInvalidArchive(
                "Cargo plugin '\(plugin.id)' requires at least one src/*.rs file"
            )
        }
        guard auditCargoManifests else {
            return
        }
        let violations = auditCargoManifest(cargoText)
        guard violations.isEmpty else {
            throw SmartDesktopError.presetInvalidArchive(
                "Unsafe Cargo.toml in plugin '\(plugin.id)': \(violations.joined(separator: "; "))"
            )
        }
    }

    /// 校验单个 Rust 插件条目的标识符、主题命名空间、间隔、路径与源码列表数量上限。
    private static func validatePluginMetadata(_ plugin: PresetPluginEntry) throws {
        guard PluginSignalTopicValidator.isValidPluginId(plugin.id),
              !plugin.name.isEmpty, plugin.name.count <= CoreConstants.pluginMaxNameLength,
              !plugin.description.isEmpty, plugin.description.count <= CoreConstants.pluginMaxDescriptionLength,
              !plugin.version.isEmpty, plugin.version.count <= CoreConstants.pluginMaxVersionLength,
              !plugin.topics.isEmpty,
              plugin.intervalMs >= CoreConstants.pluginMinIntervalMs,
              plugin.intervalMs <= CoreConstants.pluginMaxIntervalMs,
              plugin.archiveDir == "\(CoreConstants.presetPluginsPathPrefix)\(plugin.id)",
              PluginSignalTopicValidator.isValidSHA256Hex(plugin.sourceSha256),
              !plugin.sourceFiles.isEmpty,
              plugin.sourceFiles.count <= CoreConstants.presetMaxPluginSourceFiles else {
            throw SmartDesktopError.presetInvalidArchive("Invalid preset plugin metadata for '\(plugin.id)'")
        }
        var seenTopics: Set<String> = []
        for topic in plugin.topics {
            guard PluginSignalTopicValidator.isTopic(topic, ownedBy: plugin.id),
                  seenTopics.insert(topic).inserted else {
                throw SmartDesktopError.presetInvalidArchive("Invalid plugin topic '\(topic)' for '\(plugin.id)'")
            }
        }
    }
}
