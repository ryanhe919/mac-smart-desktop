// 在单一信任边界对解码后的 PresetBundle 执行顶层结构、元数据、布局与小组件安全校验。
import CryptoKit
import Foundation

/// 封装通过 Step 1 与 Step 2 全量结构与完整性校验的方案包及原始归档条目集合。
public struct ValidatedPresetArchive: Sendable, Equatable {
    public let bundle: PresetBundle
    public let entries: [String: Data]

    /// 使用已校验方案根模型与归档条目字节映射初始化校验结果。
    public init(bundle: PresetBundle, entries: [String: Data]) {
        self.bundle = bundle
        self.entries = entries
    }
}

/// 在单一信任边界校验 .sdpreset 清单字段、组件载荷、安全动作、资产与插件源码 SHA-256 及图像魔数。
public enum PresetBundleValidator {
    /// 从归档字节表解码 preset.json 并执行全量结构、安全动作、资产、插件源码与壁纸完整性校验。
    public static func validate(
        entries: [String: Data],
        auditCargoManifests: Bool = true
    ) throws -> ValidatedPresetArchive {
        guard let manifestData = entries[CoreConstants.presetManifestEntryPath] else {
            throw SmartDesktopError.presetInvalidArchive("Preset archive is missing preset.json")
        }
        guard manifestData.count <= CoreConstants.presetMaxManifestBytes else {
            throw SmartDesktopError.presetInvalidArchive("preset.json exceeds 4 MB limit")
        }
        let bundle: PresetBundle
        do {
            bundle = try JSONDecoder().decode(PresetBundle.self, from: manifestData)
        } catch {
            throw SmartDesktopError.presetInvalidArchive("Invalid preset.json schema: \(error.localizedDescription)")
        }
        try validate(bundle: bundle, entries: entries, auditCargoManifests: auditCargoManifests)
        return ValidatedPresetArchive(bundle: bundle, entries: entries)
    }

    /// 校验已解码方案模型与归档字节集合之间的全部字段边界、哈希一致性与魔数约束。
    public static func validate(
        bundle: PresetBundle,
        entries: [String: Data],
        auditCargoManifests: Bool = true
    ) throws {
        guard bundle.schemaVersion == CoreConstants.presetSchemaVersionCurrent else {
            throw SmartDesktopError.presetInvalidArchive("Unsupported preset schemaVersion \(bundle.schemaVersion)")
        }
        try validateMetadata(bundle.metadata, hasWallpaper: bundle.wallpaper != nil)
        try validateLayout(bundle.layout)
        try validateWidgets(bundle.widgets)
        var declaredPaths: Set<String> = [CoreConstants.presetManifestEntryPath]
        try validateAssets(bundle.assets, entries: entries, declaredPaths: &declaredPaths)
        try validatePlugins(
            bundle.plugins,
            entries: entries,
            declaredPaths: &declaredPaths,
            auditCargoManifests: auditCargoManifests
        )
        try validateWallpaper(bundle.wallpaper, entries: entries, declaredPaths: &declaredPaths)
        for path in entries.keys where !declaredPaths.contains(path) {
            throw SmartDesktopError.presetInvalidArchive("Undeclared archive file '\(path)' rejected")
        }
    }

    /// 按与 RustPluginCompiler.computeSourceHash 完全一致的确定性算法计算插件源码 SHA-256 摘要。
    public static func computePluginSourceHash(
        buildKind: PluginBuildKind,
        sourceFilesByRelativePath: [String: Data]
    ) throws -> String {
        switch buildKind {
        case .rustcSingle:
            guard let mainData = sourceFilesByRelativePath[CoreConstants.presetPluginMainSourcePath] else {
                throw SmartDesktopError.presetInvalidArchive("Single-file plugin is missing src/main.rs")
            }
            return sha256Hex(of: mainData)
        case .cargo:
            guard sourceFilesByRelativePath[CoreConstants.presetPluginCargoTomlFileName] != nil else {
                throw SmartDesktopError.presetInvalidArchive("Cargo plugin is missing Cargo.toml")
            }
            let hasRustSource = sourceFilesByRelativePath.keys.contains {
                $0.hasPrefix(CoreConstants.presetPluginSourcePrefix)
                    && $0.hasSuffix(CoreConstants.presetPluginRustExtension)
            }
            guard hasRustSource else {
                throw SmartDesktopError.presetInvalidArchive("Cargo plugin requires at least one src/*.rs file")
            }
            let hashablePaths = sourceFilesByRelativePath.keys
                .filter { path in
                    path == CoreConstants.presetPluginCargoTomlFileName
                        || (path.hasPrefix(CoreConstants.presetPluginSourcePrefix)
                            && path.hasSuffix(CoreConstants.presetPluginRustExtension))
                }
                .sorted()
            var hasher = SHA256()
            for relativePath in hashablePaths {
                guard let fileData = sourceFilesByRelativePath[relativePath] else {
                    continue
                }
                hasher.update(data: Data(relativePath.utf8))
                hasher.update(data: Data([0]))
                hasher.update(data: fileData)
                hasher.update(data: Data([0]))
            }
            let digest = hasher.finalize()
            return digest.map { String(format: CoreConstants.presetSHA256ByteHexFormat, $0) }.joined()
        }
    }

    /// 计算输入字节缓冲区的 64 位小写十六进制 SHA-256 摘要。
    public static func sha256Hex(of data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: CoreConstants.presetSHA256ByteHexFormat, $0) }.joined()
    }

    /// 校验栅格图像字节头是否匹配声明的 PNG、JPEG 或 WebP MIME 类型。
    public static func matchesImageMagic(_ data: Data, mimeType: String) -> Bool {
        switch mimeType {
        case CoreConstants.wallpaperPNGMimeType:
            return hasPrefix(CoreConstants.wallpaperPNGMagicBytes, at: 0, in: data)
        case CoreConstants.wallpaperJPEGMimeType:
            return hasPrefix(CoreConstants.wallpaperJPEGMagicBytes, at: 0, in: data)
        case CoreConstants.wallpaperWebPMimeType:
            return data.count >= CoreConstants.wallpaperWebPMinHeaderBytes
                && hasPrefix(CoreConstants.wallpaperWebPRIFFMagicBytes, at: 0, in: data)
                && hasPrefix(
                    CoreConstants.wallpaperWebPTypeMagicBytes,
                    at: CoreConstants.wallpaperWebPTypeOffset,
                    in: data
                )
        default:
            return false
        }
    }

    /// 校验方案标识正则、标题简介署名长度、标签唯一性、时间戳与壁纸披露标志一致性。
    private static func validateMetadata(_ metadata: PresetMetadata, hasWallpaper: Bool) throws {
        guard matchesRegex(CoreConstants.presetIdRegexPattern, in: metadata.presetId) else {
            throw SmartDesktopError.presetInvalidArchive("Invalid metadata.presetId '\(metadata.presetId)'")
        }
        let trimmedName = metadata.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty, metadata.name.count <= CoreConstants.presetMaxNameLength else {
            throw SmartDesktopError.presetInvalidArchive("metadata.name length is out of bounds")
        }
        if let description = metadata.description, description.count > CoreConstants.presetMaxDescriptionLength {
            throw SmartDesktopError.presetInvalidArchive("metadata.description exceeds 400 characters")
        }
        if let author = metadata.author, author.count > CoreConstants.presetMaxAuthorLength {
            throw SmartDesktopError.presetInvalidArchive("metadata.author exceeds 64 characters")
        }
        try validateTags(metadata.tags)
        guard metadata.createdAt >= 0,
              metadata.updatedAt >= 0,
              !metadata.sourceAppVersion.isEmpty,
              metadata.sourceAppVersion.count <= CoreConstants.presetMaxSourceAppVersionLength else {
            throw SmartDesktopError.presetInvalidArchive("Invalid preset timestamps or sourceAppVersion")
        }
        guard metadata.includesWallpaper == hasWallpaper else {
            throw SmartDesktopError.presetInvalidArchive("metadata.includesWallpaper disagrees with wallpaper entry")
        }
    }

    /// 校验可选方案标签的数量上限、单标签长度与去重约束。
    private static func validateTags(_ tags: [String]?) throws {
        guard let tags else {
            return
        }
        guard tags.count <= CoreConstants.presetMaxTagsCount else {
            throw SmartDesktopError.presetInvalidArchive("metadata.tags exceeds 8 items")
        }
        var seen: Set<String> = []
        for tag in tags {
            guard !tag.isEmpty, tag.count <= CoreConstants.presetMaxTagLength, seen.insert(tag).inserted else {
                throw SmartDesktopError.presetInvalidArchive("Invalid or duplicate preset tag '\(tag)'")
            }
        }
    }

    /// 校验方案源桌面网格维度与可选默认组件外观配置的边界合法性。
    private static func validateLayout(_ layout: PresetLayout) throws {
        let grid = layout.grid
        guard grid.columns >= CoreConstants.presetGridMinColumns,
              grid.columns <= CoreConstants.presetGridMaxColumns,
              grid.rows >= CoreConstants.presetGridMinRows,
              grid.rows <= CoreConstants.presetGridMaxRows,
              grid.cellGapPx >= CoreConstants.presetGridMinCellGapPx,
              grid.cellGapPx <= CoreConstants.presetGridMaxCellGapPx,
              grid.safePaddingPx >= CoreConstants.presetGridMinSafePaddingPx,
              grid.safePaddingPx <= CoreConstants.presetGridMaxSafePaddingPx,
              grid.maxCoverageRatio.isFinite,
              grid.maxCoverageRatio > CoreConstants.presetMinPriorityScore,
              grid.maxCoverageRatio <= CoreConstants.presetMaxPriorityScore else {
            throw SmartDesktopError.presetInvalidArchive("Invalid layout.grid dimensions or coverage ratio")
        }
        if let defaultAppearance = layout.defaultWidgetAppearance {
            do {
                _ = try WidgetAppearanceValidator.validated(defaultAppearance)
            } catch {
                throw SmartDesktopError.presetInvalidArchive("Invalid layout.defaultWidgetAppearance")
            }
        }
    }

    /// 校验方案内小组件数量、唯一键、外观、插件绑定及安全动作白名单。
    private static func validateWidgets(_ widgets: [PresetWidgetEntry]) throws {
        guard widgets.count >= CoreConstants.presetMinWidgetsCount,
              widgets.count <= CoreConstants.presetMaxWidgetsCount else {
            throw SmartDesktopError.presetInvalidArchive("Preset widgets count must be between 1 and 64")
        }
        var seenKeys: Set<String> = []
        for widget in widgets {
            guard matchesRegex(CoreConstants.presetWidgetKeyRegexPattern, in: widget.presetWidgetKey),
                  seenKeys.insert(widget.presetWidgetKey).inserted else {
                throw SmartDesktopError.presetInvalidArchive("Invalid or duplicate presetWidgetKey")
            }
            try validateSingleWidget(widget)
        }
    }

    /// 校验单张小组件标题、分数、可选插件标识、外观配置与互斥渲染负载合法性。
    private static func validateSingleWidget(_ widget: PresetWidgetEntry) throws {
        let trimmedTitle = widget.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty, widget.title.count <= CoreConstants.presetMaxNameLength else {
            throw SmartDesktopError.presetInvalidArchive("Widget title length is out of bounds")
        }
        guard WidgetAppearanceValidator.isInRange(
            widget.priorityScore,
            min: CoreConstants.presetMinPriorityScore,
            max: CoreConstants.presetMaxPriorityScore
        ) else {
            throw SmartDesktopError.presetInvalidArchive("Widget priorityScore is out of 0...1 range")
        }
        if let prompt = widget.userPrompt, prompt.count > CoreConstants.presetMaxUserPromptLength {
            throw SmartDesktopError.presetInvalidArchive("Widget userPrompt exceeds 1000 characters")
        }
        if let pluginId = widget.pluginId, !PluginSignalTopicValidator.isValidPluginId(pluginId) {
            throw SmartDesktopError.presetInvalidArchive("Invalid widget pluginId '\(pluginId)'")
        }
        if let pluginSubs = widget.capabilities.pluginSubscriptions {
            for topic in pluginSubs where !PluginSignalTopicValidator.isValidPluginSignalTopic(topic) {
                throw SmartDesktopError.presetInvalidArchive("Invalid widget plugin subscription '\(topic)'")
            }
        }
        if let appearance = widget.appearance {
            do {
                _ = try WidgetAppearanceValidator.validated(appearance)
            } catch {
                throw SmartDesktopError.presetInvalidArchive("Invalid widget appearance configuration")
            }
        }
        try validateWidgetPayload(widget.payload)
    }

    /// 校验组件负载中声明式积木内嵌动作或沙箱原始 HTML 字节长度上限。
    private static func validateWidgetPayload(_ payload: PresetWidgetPayload) throws {
        switch payload {
        case let .schema(spec):
            if case let .blocks(root) = spec {
                try validateBlockActions(root)
            }
        case let .sandbox(html):
            let trimmed = html.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, html.utf8.count <= CoreConstants.presetMaxSandboxHTMLBytes else {
                throw SmartDesktopError.presetInvalidArchive("Sandbox widget HTML is empty or exceeds 64 KB")
            }
        }
    }

    /// 递归检查声明式积木树内全部 SafeAction，拦截 javascript:、file: 与路径穿越。
    private static func validateBlockActions(_ node: BlockNode) throws {
        switch node {
        case let .stack(block):
            for child in block.children {
                try validateBlockActions(child)
            }
        case let .list(block):
            for item in block.items {
                if let action = item.action {
                    try validateSafeAction(action)
                }
            }
        case let .buttonRow(block):
            for button in block.buttons {
                try validateSafeAction(button.action)
            }
        case .header, .metric, .badge, .progress, .markdown:
            break
        }
    }

    /// 校验单条 SafeAction 的 URL 协议白名单或本地路径防穿越约束。
    private static func validateSafeAction(_ action: SafeAction) throws {
        switch action {
        case let .openInChrome(urlString):
            guard let url = URL(string: urlString),
                  let scheme = url.scheme?.lowercased(),
                  CoreConstants.presetAllowedChromeSchemes.contains(scheme) else {
                throw SmartDesktopError.presetInvalidArchive("Forbidden URL scheme in preset action")
            }
        case let .openProjectEditor(path, _),
             let .openInITerm2(path),
             let .revealInFinder(path),
             let .quickLookFile(path):
            guard !path.contains("\0"), !path.split(separator: "/").contains("..") else {
                throw SmartDesktopError.presetInvalidArchive("Unsafe path rejected in preset action")
            }
        case .copyText:
            break
        }
    }

    /// 校验指定偏移处的字节序列是否精确匹配目标魔数签名。
    static func hasPrefix(_ signature: [UInt8], at offset: Int, in data: Data) -> Bool {
        guard offset >= 0, data.count >= offset + signature.count else {
            return false
        }
        let start = data.index(data.startIndex, offsetBy: offset)
        for (idx, expected) in signature.enumerated() where data[data.index(start, offsetBy: idx)] != expected {
            return false
        }
        return true
    }

    /// 判断目标文本是否匹配指定正则表达式模式。
    static func matchesRegex(_ pattern: String, in text: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }
}
