// 扩展 PresetCoordinator 实现零信任归档审查 Step 1–3 与原子导入主流程编排。
import Foundation
import SmartDesktopCollectors
import SmartDesktopCore
import SmartDesktopLLM

/// 为 PresetCoordinator 扩展零信任归档安检、代码重审与导入执行编排入口。
public extension PresetCoordinator {
    /// 在后台线程读取磁盘受限字节并执行 Step 1–3 零信任归档安检、SHA-256 核对与静态代码重审。
    func inspectArchive(at url: URL) async throws -> PresetImportInspection {
        let (canonical, data) = try await Task.detached(priority: .userInitiated) {
            try Self.readBoundedArchiveFile(at: url)
        }.value
        return try await inspectArchive(data: data, sourceURL: canonical)
    }

    /// 对内存中的 .sdpreset 归档字节在后台线程执行 Step 1–3 零信任安检、代码重审与本地冲突探测。
    func inspectArchive(data: Data, sourceURL: URL? = nil) async throws -> PresetImportInspection {
        let localPlugins = await rustPluginHost?.listPlugins() ?? []
        let toolchainStatus = await rustPluginHost?.currentToolchainStatus() ?? .unavailable()
        let nowMs = clock.nowTimestampMs()
        let analyzed = try await Task.detached(priority: .userInitiated) {
            try Self.analyzeArchiveOffMainThread(
                data: data,
                localPlugins: localPlugins,
                nowMs: nowMs
            )
        }.value
        let snapshot = stateService.currentSnapshot()
        let lockedCount = snapshot.widgets.filter(\.locked).count
        let inspection = PresetImportInspection(
            sourceURL: sourceURL,
            archiveData: data,
            bundle: analyzed.bundle,
            widgets: analyzed.widgets,
            plugins: analyzed.plugins,
            toolchainAvailable: toolchainStatus.available,
            currentLockedWidgetCount: lockedCount,
            currentActiveWidgetCount: snapshot.widgets.count,
            wallpaperImageData: analyzed.wallpaperData
        )
        cacheImportEntries(analyzed.entries, for: inspection, isCargoManifestPreAudited: true)
        return inspection
    }

    /// 按用户在导入预览中的决策执行 Step 5：提交核心状态后立即落盘撤销点并同步画布，再执行非致命后置步骤。
    func applyImport(
        inspection: PresetImportInspection,
        request: PresetImportRequest
    ) async throws -> PresetImportApplyResult {
        recordImportWarnings([])
        let selectedWidgets = inspection.widgets.filter {
            $0.isSelectable && request.selectedWidgetKeys.contains($0.entry.presetWidgetKey)
        }
        guard !selectedWidgets.isEmpty else {
            throw SmartDesktopError.presetAuditFailed(PresetSettingsText.importNoSelectableWidgetError)
        }
        let resolvedEntries = try await resolveArchiveEntries(for: inspection)
        let previousSnapshot = stateService.currentSnapshot()
        let previousDefaultAppearance = stateService.currentPreferences().defaultWidgetAppearance
        let previousWallpaperPath = await wallpaperManager?.currentWallpaperPath()
        let nowMs = clock.nowTimestampMs()
        let core = try await executeCoreImportStage(
            selectedWidgets: selectedWidgets,
            inspection: inspection,
            request: request,
            entries: resolvedEntries.entries,
            isCargoManifestPreAudited: resolvedEntries.isCargoManifestPreAudited,
            previousSnapshot: previousSnapshot,
            nowMs: nowMs
        )
        let undoBase = PresetUndoSnapshot(
            capturedAtMs: nowMs,
            presetName: inspection.bundle.metadata.name,
            activeWidgets: previousSnapshot.widgets,
            archivedWidgets: previousSnapshot.archivedWidgets,
            defaultWidgetAppearance: previousDefaultAppearance,
            previousWallpaperPath: previousWallpaperPath,
            didReplaceWallpaper: false,
            overwrittenPluginSnapshots: core.pluginOutcome.overwrittenSnapshots
        )
        return await completeImportPostSteps(
            undoBase: undoBase,
            inspection: inspection,
            request: request,
            selectedWidgetCount: selectedWidgets.count,
            importedAssetCount: core.importedAssetCount,
            layoutPlan: core.layoutPlan,
            pluginOutcome: core.pluginOutcome
        )
    }

    /// 依次落盘引用的背景图资产、受检插件源码与适配后的桌面组件布局并返回核心提交摘要。
    private func executeCoreImportStage(
        selectedWidgets: [PresetInspectedWidget],
        inspection: PresetImportInspection,
        request: PresetImportRequest,
        entries: [String: Data],
        isCargoManifestPreAudited: Bool,
        previousSnapshot: StateSnapshot,
        nowMs: Int64
    ) async throws -> (
        importedAssetCount: Int,
        pluginOutcome: PluginImportOutcome,
        layoutPlan: PresetAdaptedLayoutPlan
    ) {
        let appliedAppearance = request.applyDefaultAppearance ? inspection.bundle.layout.defaultWidgetAppearance : nil
        let importedAssetCount = try await importReferencedAssets(
            bundle: inspection.bundle,
            entries: entries,
            selectedWidgets: selectedWidgets,
            defaultAppearance: appliedAppearance
        )
        let pluginOutcome = try await installSelectedPlugins(
            inspection: inspection,
            request: request,
            selectedWidgets: selectedWidgets,
            entries: entries,
            isCargoManifestPreAudited: isCargoManifestPreAudited,
            nowMs: nowMs
        )
        let layoutPlan = try commitAdaptedWidgets(
            selectedWidgets: selectedWidgets,
            inspection: inspection,
            request: request,
            previousSnapshot: previousSnapshot,
            nowMs: nowMs
        )
        return (importedAssetCount, pluginOutcome, layoutPlan)
    }

    /// 核心变更落盘后先记录内存撤销点并广播画布，再独立捕获可选壁纸与入库异常为非致命提醒。
    private func completeImportPostSteps(
        undoBase: PresetUndoSnapshot,
        inspection: PresetImportInspection,
        request: PresetImportRequest,
        selectedWidgetCount: Int,
        importedAssetCount: Int,
        layoutPlan: PresetAdaptedLayoutPlan,
        pluginOutcome: PluginImportOutcome
    ) async -> PresetImportApplyResult {
        recordUndoSnapshot(undoBase)
        onPreferencesUpdated?(stateService.currentPreferences())
        onSnapshotUpdated?(stateService.currentSnapshot())

        var warnings: [String] = []
        let appliedWallpaper = await applyWallpaperNonFatally(
            inspection: inspection,
            request: request,
            warnings: &warnings
        )
        if appliedWallpaper {
            recordUndoSnapshot(withWallpaperReplaced(undoBase))
        }
        let savedPresetId = saveImportedArchiveNonFatally(
            inspection: inspection,
            request: request,
            warnings: &warnings
        )
        onLibraryStateChanged?()
        recordImportWarnings(warnings)
        return PresetImportApplyResult(
            importedWidgetCount: selectedWidgetCount,
            archivedPreviousCount: layoutPlan.archivedPreviousCount,
            overflowArchivedCount: layoutPlan.overflowArchivedCount,
            importedAssetCount: importedAssetCount,
            installedPluginIds: pluginOutcome.installedIds,
            reusedPluginIds: pluginOutcome.reusedIds,
            pendingToolchainPluginIds: pluginOutcome.pendingToolchainIds,
            appliedWallpaper: appliedWallpaper,
            savedLibraryPresetId: savedPresetId,
            snapshot: stateService.currentSnapshot()
        )
    }

    /// 独立捕获可选壁纸应用错误并汇总为非致命提醒，绝不令已生效的核心桌面导入回退失败。
    private func applyWallpaperNonFatally(
        inspection: PresetImportInspection,
        request: PresetImportRequest,
        warnings: inout [String]
    ) async -> Bool {
        do {
            return try await applyWallpaperIfRequested(inspection: inspection, request: request)
        } catch let domainError as SmartDesktopError {
            warnings.append("\(PresetSettingsText.importWallpaperWarningPrefix)\(domainError.userMessage)")
            logger.warning("Non-fatal wallpaper failure after preset import: \(domainError.userMessage, privacy: .public)")
            return false
        } catch {
            warnings.append("\(PresetSettingsText.importWallpaperWarningPrefix)\(error.localizedDescription)")
            logger.warning("Non-fatal wallpaper failure after preset import: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    /// 独立捕获同步入库错误并汇总为非致命提醒，绝不掩盖已完成的组件导入与撤销能力。
    private func saveImportedArchiveNonFatally(
        inspection: PresetImportInspection,
        request: PresetImportRequest,
        warnings: inout [String]
    ) -> String? {
        do {
            return try saveImportedArchiveToLibraryIfRequested(inspection: inspection, request: request)
        } catch let domainError as SmartDesktopError {
            warnings.append("\(PresetSettingsText.importLibrarySaveWarningPrefix)\(domainError.userMessage)")
            logger.warning("Non-fatal preset library save failure: \(domainError.userMessage, privacy: .public)")
            return nil
        } catch {
            warnings.append("\(PresetSettingsText.importLibrarySaveWarningPrefix)\(error.localizedDescription)")
            logger.warning("Non-fatal preset library save failure: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// 在后台线程校验磁盘归档文件类型与体积上限并读取原始压缩字节。
    private nonisolated static func readBoundedArchiveFile(at url: URL) throws -> (URL, Data) {
        let canonical = url.resolvingSymlinksInPath().standardizedFileURL
        let values = try? canonical.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values?.isRegularFile == true else {
            throw SmartDesktopError.presetInvalidArchive(PresetSettingsText.importNotRegularFileError)
        }
        guard let size = values?.fileSize, size > 0, size <= CoreConstants.presetMaxArchiveBytes else {
            throw SmartDesktopError.presetInvalidArchive(PresetSettingsText.importOversizedArchiveError)
        }
        do {
            return try (canonical, Data(contentsOf: canonical))
        } catch {
            throw SmartDesktopError.presetInvalidArchive(
                "\(PresetSettingsText.importReadArchiveFailedPrefix)\(error.localizedDescription)"
            )
        }
    }

    /// 优先命中安检阶段缓存的解压条目与预审标记，未命中时在后台线程异步解压并标记待复审。
    private func resolveArchiveEntries(
        for inspection: PresetImportInspection
    ) async throws -> (entries: [String: Data], isCargoManifestPreAudited: Bool) {
        if let cached = cachedImportEntries(matching: inspection) {
            return cached
        }
        let archiveData = inspection.archiveData
        let entries = try await Task.detached(priority: .userInitiated) {
            try PresetZipArchive.read(data: archiveData)
        }.value
        cacheImportEntries(entries, for: inspection, isCargoManifestPreAudited: false)
        return (entries, false)
    }

    /// 在后台线程完成 ZIP 解压、归档结构校验、SHA-256 核对与 Rust/沙箱全量静态代码审计。
    private nonisolated static func analyzeArchiveOffMainThread(
        data: Data,
        localPlugins: [RustPluginSummary],
        nowMs: Int64
    ) throws -> (
        entries: [String: Data],
        bundle: PresetBundle,
        widgets: [PresetInspectedWidget],
        plugins: [PresetInspectedPlugin],
        wallpaperData: Data?
    ) {
        let entries = try PresetZipArchive.read(data: data)
        let validated = try PresetBundleValidator.validate(entries: entries, auditCargoManifests: false)
        let bundle = validated.bundle
        let inspectedPlugins = inspectPlugins(bundle.plugins, entries: entries, localPlugins: localPlugins)
        let blockedPluginIds = Set(inspectedPlugins.filter { !$0.auditStatus.isPassed }.map(\.entry.id))
        let inspectedWidgets = inspectWidgets(
            bundle.widgets,
            blockedPluginIds: blockedPluginIds,
            nowMs: nowMs
        )
        guard inspectedWidgets.contains(where: \.isSelectable) else {
            throw SmartDesktopError.presetAuditFailed(PresetSettingsText.importAllWidgetsBlockedError)
        }
        let wallpaperData = bundle.wallpaper.flatMap { entries[$0.archivePath] }
        return (entries, bundle, inspectedWidgets, inspectedPlugins, wallpaperData)
    }

    /// 返回标记壁纸已替换的撤销快照副本以便后续步骤失败时仍能还原旧壁纸。
    private func withWallpaperReplaced(_ undoBase: PresetUndoSnapshot) -> PresetUndoSnapshot {
        PresetUndoSnapshot(
            capturedAtMs: undoBase.capturedAtMs,
            presetName: undoBase.presetName,
            activeWidgets: undoBase.activeWidgets,
            archivedWidgets: undoBase.archivedWidgets,
            defaultWidgetAppearance: undoBase.defaultWidgetAppearance,
            previousWallpaperPath: undoBase.previousWallpaperPath,
            didReplaceWallpaper: true,
            overwrittenPluginSnapshots: undoBase.overwrittenPluginSnapshots
        )
    }

    /// 当用户勾选应用壁纸且方案包含合法壁纸数据时经 DesktopWallpaperManager 校验并应用。
    private func applyWallpaperIfRequested(
        inspection: PresetImportInspection,
        request: PresetImportRequest
    ) async throws -> Bool {
        guard request.applyWallpaper,
              let wallpaperData = inspection.wallpaperImageData,
              let manager = wallpaperManager else {
            return false
        }
        let validated = try WallpaperImageValidator.validate(wallpaperData)
        _ = try await manager.applyGeneratedWallpaper(validated)
        return true
    }

    /// 当用户勾选同步保存到本地方案库时为归档分配不重名 ID 并原子写入 Presets 目录。
    private func saveImportedArchiveToLibraryIfRequested(
        inspection: PresetImportInspection,
        request: PresetImportRequest
    ) throws -> String? {
        guard request.saveToLocalLibrary else {
            return nil
        }
        let targetId = libraryStore.makeUniquePresetId(suggestedBase: inspection.bundle.metadata.presetId)
        try libraryStore.saveArchive(data: inspection.archiveData, presetId: targetId)
        return targetId
    }

    /// 对方案包内全部 Rust 插件源码与 Cargo.toml 逐项执行静态安全审计并比对本机同名插件哈希状态。
    private nonisolated static func inspectPlugins(
        _ plugins: [PresetPluginEntry],
        entries: [String: Data],
        localPlugins: [RustPluginSummary]
    ) -> [PresetInspectedPlugin] {
        let localById = Dictionary(uniqueKeysWithValues: localPlugins.map { ($0.id, $0) })
        let auditor = RustCodeAuditor()
        return plugins.map { plugin in
            var violations = auditCargoPluginManifestIfNeeded(plugin, entries: entries)
            violations.append(contentsOf: auditRustPluginSources(plugin, entries: entries, auditor: auditor))
            let auditStatus: PresetPluginAuditStatus = violations.isEmpty ? .passed : .blocked(reasons: violations)
            let localState: PresetPluginLocalState
            if let existing = localById[plugin.id] {
                localState = existing.sourceHash == plugin.sourceSha256
                    ? .sameHashReuse
                    : .conflictDifferentSource(localHash: existing.sourceHash)
            } else {
                localState = .newPlugin
            }
            return PresetInspectedPlugin(entry: plugin, auditStatus: auditStatus, localState: localState)
        }
    }

    /// 对 Cargo 插件的 Cargo.toml 执行构建脚本与依赖白名单审计以便在导入预览弹窗标红展示。
    private nonisolated static func auditCargoPluginManifestIfNeeded(
        _ plugin: PresetPluginEntry,
        entries: [String: Data]
    ) -> [String] {
        guard plugin.buildKind == .cargo else {
            return []
        }
        let cargoPath = "\(plugin.archiveDir)/\(CoreConstants.presetPluginCargoTomlFileName)"
        guard let raw = entries[cargoPath], let cargoText = String(data: raw, encoding: .utf8) else {
            return ["\(PresetSettingsText.importCargoAuditPrefix)\(PresetSettingsText.importMissingCargoManifestReason)"]
        }
        return PresetBundleValidator.auditCargoManifest(cargoText).map {
            "\(PresetSettingsText.importCargoAuditPrefix)\($0)"
        }
    }

    /// 遍历插件全部 .rs 纯文本源码执行 RustCodeAuditor 词法全审并确认 Cargo 插件至少含一份源码。
    private nonisolated static func auditRustPluginSources(
        _ plugin: PresetPluginEntry,
        entries: [String: Data],
        auditor: RustCodeAuditor
    ) -> [String] {
        let rustFiles = plugin.sourceFiles.filter { $0.hasSuffix(CoreConstants.presetPluginRustExtension) }
        if plugin.buildKind == .cargo, rustFiles.isEmpty {
            return [PresetSettingsText.importMissingCargoRustSourceReason]
        }
        var violations: [String] = []
        for relativePath in rustFiles {
            let fullPath = "\(plugin.archiveDir)/\(relativePath)"
            guard let raw = entries[fullPath], let source = String(data: raw, encoding: .utf8) else {
                violations.append(String(format: PresetSettingsText.importMissingSourceFileFormat, relativePath))
                continue
            }
            let result = auditor.audit(source: source, permissions: plugin.permissions)
            if !result.passed {
                violations.append(contentsOf: result.violations.map { "[\(relativePath)] \($0.message)" })
            }
        }
        return violations
    }

    /// 对方案包内全部小组件执行本地零信任重审（沙箱强制重跑 SandboxCodeAuditor 并重算哈希）。
    private nonisolated static func inspectWidgets(
        _ widgets: [PresetWidgetEntry],
        blockedPluginIds: Set<String>,
        nowMs: Int64
    ) -> [PresetInspectedWidget] {
        let sandboxAuditor = SandboxCodeAuditor()
        return widgets.map { entry in
            let isPluginBlocked = entry.pluginId.map { blockedPluginIds.contains($0) } ?? false
            switch entry.payload {
            case .schema:
                return PresetInspectedWidget(
                    entry: entry,
                    auditStatus: .passed,
                    auditedSandboxMetadata: nil,
                    hasPrivateState: !entry.state.isEmpty,
                    boundPluginBlocked: isPluginBlocked
                )
            case let .sandbox(html):
                let result = sandboxAuditor.audit(
                    html: html,
                    capabilities: entry.capabilities,
                    auditedAtMs: nowMs
                )
                let status: PresetWidgetAuditStatus = result.passed
                    ? .passed
                    : .blocked(reasons: result.violations.map(\.message))
                return PresetInspectedWidget(
                    entry: entry,
                    auditStatus: status,
                    auditedSandboxMetadata: result.metadata,
                    hasPrivateState: !entry.state.isEmpty,
                    boundPluginBlocked: isPluginBlocked
                )
            }
        }
    }
}
