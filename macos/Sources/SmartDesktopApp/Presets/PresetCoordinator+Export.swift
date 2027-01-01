// 扩展 PresetCoordinator 实现桌面方案隐私扫描、白名单导出组装、入库与外部文件写入。
import Foundation
import SmartDesktopCollectors
import SmartDesktopCore
import SmartDesktopLLM

/// 为 PresetCoordinator 扩展默认隐私投影、状态敏感扫描与 .sdpreset 打包导出能力。
public extension PresetCoordinator {
    /// 扫描选定小组件的私有持久化状态，检测是否包含主目录路径、密钥令牌或隐私黑名单域名。
    func scanPrivateStateWarnings(
        for widgetIds: [String],
        includeArchived: Bool
    ) -> [String] {
        let snapshot = stateService.currentSnapshot()
        let selectedSet = Set(widgetIds)
        let activeMatches = snapshot.widgets.filter { selectedSet.contains($0.id) }
        let archivedMatches = includeArchived ? snapshot.archivedWidgets : []
        let redactor = PrivacyRedactor()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        var warnings: [String] = []
        for widget in activeMatches + archivedMatches where !widget.state.isEmpty {
            guard let data = try? encoder.encode(widget.state),
                  let raw = String(data: data, encoding: .utf8) else {
                continue
            }
            if redactor.redactText(raw) != raw {
                warnings.append(String(format: PresetSettingsText.exportStatePrivacyWarningFormat, widget.title))
            }
        }
        return warnings
    }

    /// 仅基于显式白名单投影打包桌面方案或子集为校验通过的 .sdpreset 归档字节数据。
    func buildExportArchive(
        request: PresetExportRequest
    ) async throws -> (data: Data, bundle: PresetBundle, suggestedFileName: String) {
        let trimmedName = request.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty, trimmedName.count <= CoreConstants.presetMaxNameLength else {
            throw SmartDesktopError.invalidParams(PresetSettingsText.exportNameLengthError)
        }
        let snapshot = stateService.currentSnapshot()
        let selection = try selectWidgetsForExport(request: request, snapshot: snapshot)
        let widgetEntries = buildPresetWidgetEntries(
            from: selection.widgets,
            includeState: request.includeWidgetState
        )
        let defaultAppearance = request.includeDefaultAppearance
            ? stateService.currentPreferences().defaultWidgetAppearance
            : nil
        var zipEntries: [PresetZipEntry] = []
        let assetEntries = await collectExportAssets(
            for: selection.widgets,
            defaultAppearance: defaultAppearance,
            zipEntries: &zipEntries
        )
        let pluginEntries = await collectExportPlugins(for: selection.widgets, zipEntries: &zipEntries)
        let wallpaperEntry = try await collectExportWallpaperIfRequested(
            includeWallpaper: request.includeWallpaper,
            theme: snapshot.theme,
            zipEntries: &zipEntries
        )
        let bundle = buildExportBundle(
            name: trimmedName,
            request: request,
            scope: selection.scope,
            grid: snapshot.grid,
            defaultAppearance: defaultAppearance,
            widgets: widgetEntries,
            plugins: pluginEntries,
            assets: assetEntries,
            wallpaper: wallpaperEntry
        )
        let archiveData = try finalizeValidatedArchive(bundle: bundle, extraEntries: zipEntries)
        return (archiveData, bundle, Self.makeSafeFileName(from: trimmedName))
    }

    /// 打包当前选择方案并原子落盘至本地方案库 ~/Library/Application Support/SmartDesktop/Presets。
    @discardableResult
    func exportToLocalLibrary(request: PresetExportRequest) async throws -> LocalPresetSummary {
        let built = try await buildExportArchive(request: request)
        let fileURL = try libraryStore.saveArchive(data: built.data, presetId: built.bundle.metadata.presetId)
        onLibraryStateChanged?()
        let cards = built.bundle.widgets
            .filter { $0.status == .active }
            .map(PresetPreviewCardItem.init(entry:))
        return LocalPresetSummary(
            presetId: built.bundle.metadata.presetId,
            name: built.bundle.metadata.name,
            description: built.bundle.metadata.description,
            author: built.bundle.metadata.author,
            tags: built.bundle.metadata.tags ?? [],
            scope: built.bundle.scope,
            widgetCount: built.bundle.widgets.count,
            pluginCount: built.bundle.plugins.count,
            hasWallpaper: built.bundle.metadata.includesWallpaper && built.bundle.wallpaper != nil,
            includesWidgetState: built.bundle.metadata.includesWidgetState,
            fileSizeBytes: Int64(built.data.count),
            createdAt: built.bundle.metadata.createdAt,
            updatedAt: built.bundle.metadata.updatedAt,
            fileURL: fileURL,
            previewGrid: built.bundle.layout.grid,
            previewCards: cards
        )
    }

    /// 打包当前选择方案并原子写入用户指定的外部 .sdpreset 文件路径。
    @discardableResult
    func exportToFile(request: PresetExportRequest, destinationURL: URL) async throws -> URL {
        let built = try await buildExportArchive(request: request)
        do {
            try built.data.write(to: destinationURL, options: .atomic)
        } catch {
            throw SmartDesktopError.actionFailed("\(PresetSettingsText.exportWriteFailedPrefix)\(error.localizedDescription)")
        }
        return destinationURL
    }

    /// 组装方案包根模型、时间戳、唯一 presetId 与显式隐私披露元数据。
    private func buildExportBundle(
        name: String,
        request: PresetExportRequest,
        scope: PresetScope,
        grid: GridConfig,
        defaultAppearance: WidgetAppearance?,
        widgets: [PresetWidgetEntry],
        plugins: [PresetPluginEntry],
        assets: [PresetAssetEntry],
        wallpaper: PresetWallpaperEntry?
    ) -> PresetBundle {
        let nowMs = clock.nowTimestampMs()
        let presetId = resolveExportPresetId(request: request, fallbackName: name)
        let metadata = buildExportMetadata(
            presetId: presetId,
            name: name,
            request: request,
            nowMs: nowMs,
            hasWallpaper: wallpaper != nil
        )
        return PresetBundle(
            schemaVersion: CoreConstants.presetSchemaVersionCurrent,
            scope: scope,
            metadata: metadata,
            layout: PresetLayout(grid: grid, defaultWidgetAppearance: defaultAppearance),
            widgets: widgets,
            plugins: plugins,
            assets: assets,
            wallpaper: wallpaper
        )
    }

    /// 根据选中标识与历史抽屉开关筛选待导出小组件列表并确定整桌或子集粒度。
    private func selectWidgetsForExport(
        request: PresetExportRequest,
        snapshot: StateSnapshot
    ) throws -> (widgets: [WidgetInstance], scope: PresetScope) {
        let selectedSet = Set(request.selectedWidgetIds)
        let activeSelected = snapshot.widgets.filter { selectedSet.contains($0.id) }
        let archivedIncluded = request.includeArchivedWidgets ? snapshot.archivedWidgets : []
        let combined = Array((activeSelected + archivedIncluded).prefix(CoreConstants.presetMaxWidgetsCount))
        guard !combined.isEmpty else {
            throw SmartDesktopError.invalidParams(PresetSettingsText.exportNoWidgetSelectedError)
        }
        let allActiveIds = Set(snapshot.widgets.map(\.id))
        let isFullDesktop = !allActiveIds.isEmpty && allActiveIds.isSubset(of: selectedSet)
        return (combined, isFullDesktop ? .desktopPreset : .widgetSubset)
    }

    /// 将本地小组件实例投影为不包含本机 ID、版本号、时间戳与沙箱审计字段的可移植条目。
    private func buildPresetWidgetEntries(
        from widgets: [WidgetInstance],
        includeState: Bool
    ) -> [PresetWidgetEntry] {
        var usedKeys: Set<String> = []
        return widgets.enumerated().map { index, widget in
            let key = makeUniqueWidgetKey(from: widget.id, fallbackIndex: index + 1, used: &usedKeys)
            let payload: PresetWidgetPayload = switch widget.payload {
            case let .schema(spec):
                .schema(spec)
            case let .sandbox(sandbox):
                .sandbox(sandbox.html)
            }
            let clampedScore = min(
                CoreConstants.presetMaxPriorityScore,
                max(CoreConstants.presetMinPriorityScore, widget.priorityScore)
            )
            return PresetWidgetEntry(
                presetWidgetKey: key,
                title: String(widget.title.prefix(CoreConstants.presetMaxNameLength)),
                source: widget.source,
                status: widget.status,
                locked: widget.locked,
                sizeHint: widget.sizeHint,
                grid: widget.grid,
                priorityScore: clampedScore,
                userPrompt: widget.userPrompt.map { String($0.prefix(CoreConstants.presetMaxUserPromptLength)) },
                pluginId: widget.pluginId,
                capabilities: widget.capabilities,
                state: includeState ? widget.state : [:],
                appearance: widget.appearance,
                payload: payload
            )
        }
    }

    /// 解析导出使用的规范唯一 presetId（优先尊重覆盖值，否则基于方案名生成无冲突 ID）。
    private func resolveExportPresetId(request: PresetExportRequest, fallbackName: String) -> String {
        if let override = request.presetIdOverride,
           override.range(of: CoreConstants.presetIdRegexPattern, options: .regularExpression) != nil {
            return override
        }
        return libraryStore.makeUniquePresetId(suggestedBase: fallbackName)
    }

    /// 组装符合契约长度上限与隐私披露约束的 PresetMetadata。
    private func buildExportMetadata(
        presetId: String,
        name: String,
        request: PresetExportRequest,
        nowMs: Int64,
        hasWallpaper: Bool
    ) -> PresetMetadata {
        let trimmedDesc = request.description?.trimmingCharacters(in: .whitespacesAndNewlines)
        let desc: String? = if let trimmedDesc, !trimmedDesc.isEmpty {
            String(trimmedDesc.prefix(CoreConstants.presetMaxDescriptionLength))
        } else {
            nil
        }
        let trimmedAuthor = request.author?.trimmingCharacters(in: .whitespacesAndNewlines)
        let author: String? = if let trimmedAuthor, !trimmedAuthor.isEmpty {
            String(trimmedAuthor.prefix(CoreConstants.presetMaxAuthorLength))
        } else {
            nil
        }
        var seenTags: Set<String> = []
        let tags = request.tags
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && $0.count <= CoreConstants.presetMaxTagLength && seenTags.insert($0).inserted }
            .prefix(CoreConstants.presetMaxTagsCount)
        return PresetMetadata(
            presetId: presetId,
            name: name,
            description: desc,
            author: author,
            tags: tags.isEmpty ? nil : Array(tags),
            createdAt: nowMs,
            updatedAt: nowMs,
            sourceAppVersion: String(appVersionProvider().prefix(CoreConstants.presetMaxSourceAppVersionLength)),
            includesWidgetState: request.includeWidgetState,
            includesWallpaper: hasWallpaper
        )
    }

    /// 序列化 preset.json、打包为标准 ZIP 并立即回环自检确保导出归档 100% 满足导入安检门。
    private func finalizeValidatedArchive(
        bundle: PresetBundle,
        extraEntries: [PresetZipEntry]
    ) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let manifestData = try encoder.encode(bundle)
        var allEntries = extraEntries
        allEntries.append(PresetZipEntry(path: CoreConstants.presetManifestEntryPath, data: manifestData))
        let archiveData = try PresetZipArchive.write(entries: allEntries)
        let readBack = try PresetZipArchive.read(data: archiveData)
        _ = try PresetBundleValidator.validate(entries: readBack)
        return archiveData
    }

    /// 基于原组件 ID 清洗出符合 presetWidgetKey 规范且包内唯一的稳定组件键。
    private func makeUniqueWidgetKey(from rawId: String, fallbackIndex: Int, used: inout Set<String>) -> String {
        let allowed = CharacterSet(charactersIn: CoreConstants.presetWidgetKeyAllowedChars)
        let filtered = String(rawId.unicodeScalars.filter { allowed.contains($0) })
        let base = if filtered.range(
            of: CoreConstants.presetWidgetKeyRegexPattern,
            options: .regularExpression
        ) != nil {
            String(filtered.prefix(CoreConstants.presetWidgetKeyMaxBaseLength))
        } else {
            "\(CoreConstants.presetWidgetKeyFallbackPrefix)\(fallbackIndex)"
        }
        if used.insert(base).inserted {
            return base
        }
        for suffix in CoreConstants.presetIdDisambiguationMin ... CoreConstants.presetIdDisambiguationMax {
            let candidate = "\(base)-\(suffix)"
            if used.insert(candidate).inserted {
                return candidate
            }
        }
        let shortId = UUID().uuidString.prefix(CoreConstants.presetWidgetKeyUUIDSuffixLength)
        let fallback = "\(CoreConstants.presetWidgetKeyFallbackPrefix)\(fallbackIndex)-\(shortId)"
        used.insert(fallback)
        return fallback
    }
}
