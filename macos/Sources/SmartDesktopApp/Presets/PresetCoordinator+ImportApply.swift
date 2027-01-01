// 扩展 PresetCoordinator 执行导入落盘阶段的资产导入、强制待批准插件安装、布局提交与撤销快照记录。
import Foundation
import SmartDesktopCollectors
import SmartDesktopCore

/// 汇总方案导入过程中插件复用、本地安装、待工具链就绪、覆盖快照与延迟配置回写结果。
struct PluginImportOutcome {
    var installedIds: [String] = []
    var reusedIds: [String] = []
    var pendingToolchainIds: [String] = []
    var overwrittenSnapshots: [String: String] = [:]
    var deferredConfigUpdates: [(pluginId: String, config: JSONObject)] = []
}

/// 为 PresetCoordinator 扩展导入 Step 5 各子步骤的原子落盘辅助方法。
extension PresetCoordinator {
    /// 仅将选中组件与默认外观实际引用的背景图及低清原图受控落盘至 WidgetAssetStore。
    func importReferencedAssets(
        bundle: PresetBundle,
        entries: [String: Data],
        selectedWidgets: [PresetInspectedWidget],
        defaultAppearance: WidgetAppearance?
    ) async throws -> Int {
        guard let assetStore = widgetAssetStore, !bundle.assets.isEmpty else {
            return 0
        }
        var neededRefs = Set(selectedWidgets.compactMap { $0.entry.appearance?.referencedBackdropAssetRef })
        if let defaultRef = defaultAppearance?.referencedBackdropAssetRef {
            neededRefs.insert(defaultRef)
        }
        var importedCount = 0
        for asset in bundle.assets where neededRefs.contains(asset.assetRef) {
            guard let bytes = entries[asset.archivePath] else {
                continue
            }
            let rawName = asset.rawArchivePath.map { URL(fileURLWithPath: $0).lastPathComponent }
            let rawBytes = asset.rawArchivePath.flatMap { entries[$0] }
            try await assetStore.importValidatedPresetAsset(
                assetRef: asset.assetRef,
                data: bytes,
                mimeType: asset.mimeType,
                rawFilename: rawName,
                rawData: rawBytes
            )
            importedCount += 1
        }
        return importedCount
    }

    /// 处理选中组件绑定的 Rust 插件：同哈希复用、覆盖前必建快照、强制待批准忽略 autoApproveAIPlugins。
    func installSelectedPlugins(
        inspection: PresetImportInspection,
        request: PresetImportRequest,
        selectedWidgets: [PresetInspectedWidget],
        entries: [String: Data],
        nowMs: Int64
    ) async throws -> PluginImportOutcome {
        guard let host = rustPluginHost else {
            return PluginImportOutcome()
        }
        let neededIds = Set(selectedWidgets.compactMap(\.entry.pluginId))
        let candidates = inspection.plugins.filter { neededIds.contains($0.entry.id) && $0.auditStatus.isPassed }
        guard !candidates.isEmpty else {
            return PluginImportOutcome()
        }
        var outcome = PluginImportOutcome()
        var needsRescan = false
        for inspected in candidates {
            let result = try await installSinglePlugin(
                inspected: inspected,
                request: request,
                toolchainAvailable: inspection.toolchainAvailable,
                entries: entries,
                host: host,
                nowMs: nowMs,
                outcome: &outcome
            )
            if result {
                needsRescan = true
            }
        }
        await syncPluginsAfterImport(
            host: host,
            needsRescan: needsRescan,
            deferredConfigUpdates: outcome.deferredConfigUpdates
        )
        return outcome
    }

    /// 将选中的已审计组件转换为全新本地 ID 实例、按模式适配排布并原子写入 SQLite。
    func commitAdaptedWidgets(
        selectedWidgets: [PresetInspectedWidget],
        inspection: PresetImportInspection,
        request: PresetImportRequest,
        previousSnapshot: StateSnapshot,
        nowMs: Int64
    ) throws -> PresetAdaptedLayoutPlan {
        var existingIds = Set((previousSnapshot.widgets + previousSnapshot.archivedWidgets).map(\.id))
        let minted: [WidgetInstance] = selectedWidgets.compactMap { inspected in
            buildImportedWidgetInstance(
                inspected: inspected,
                newId: PresetLayoutAdapter.makeUniqueWidgetId(existingIds: &existingIds),
                nowMs: nowMs
            )
        }
        let plan: PresetAdaptedLayoutPlan = switch request.importMode {
        case .replaceArchiveExisting:
            PresetLayoutAdapter.buildReplacementPlan(
                importedWidgets: minted,
                existingActive: previousSnapshot.widgets,
                existingArchived: previousSnapshot.archivedWidgets,
                sourceGrid: inspection.bundle.layout.grid,
                targetGrid: previousSnapshot.grid,
                timestampMs: nowMs,
                layoutSolver: stateService.layoutSolver
            )
        case .mergeKeepExisting:
            PresetLayoutAdapter.buildMergePlan(
                importedWidgets: minted,
                existingActive: previousSnapshot.widgets,
                existingArchived: previousSnapshot.archivedWidgets,
                sourceGrid: inspection.bundle.layout.grid,
                targetGrid: previousSnapshot.grid,
                timestampMs: nowMs,
                layoutSolver: stateService.layoutSolver
            )
        }
        let hasBundleDefault = inspection.bundle.layout.defaultWidgetAppearance != nil
        try stateService.applyPresetImport(
            activeWidgets: plan.activeWidgets,
            archivedWidgets: plan.archivedWidgets,
            updateDefaultWidgetAppearance: request.applyDefaultAppearance && hasBundleDefault,
            defaultWidgetAppearance: inspection.bundle.layout.defaultWidgetAppearance
        )
        return plan
    }

    /// 安装单个经审计的 Rust 插件（Cargo 插件严禁在批准前自动编译，单文件编译失败不触发二次重编）。
    private func installSinglePlugin(
        inspected: PresetInspectedPlugin,
        request: PresetImportRequest,
        toolchainAvailable: Bool,
        entries: [String: Data],
        host: any RustPluginHosting,
        nowMs: Int64,
        outcome: inout PluginImportOutcome
    ) async throws -> Bool {
        let plugin = inspected.entry
        if shouldReuseExistingPlugin(inspected: inspected, request: request) {
            outcome.reusedIds.append(plugin.id)
            return false
        }
        let pluginDir = host.pluginsDirectoryURL.appendingPathComponent(plugin.id, isDirectory: true)
        if let snapshotId = try? RustPluginCompiler.createSnapshotIfExisting(
            pluginDir: pluginDir,
            pluginId: plugin.id,
            timestampMs: nowMs
        ) {
            outcome.overwrittenSnapshots[plugin.id] = snapshotId
        }
        let manifest = try writeImportedPluginFiles(plugin: plugin, entries: entries, pluginDir: pluginDir)
        if plugin.buildKind == .cargo {
            recordDeferredCargoImportOutcome(
                plugin: plugin,
                toolchainAvailable: toolchainAvailable,
                outcome: &outcome
            )
            return true
        }
        if toolchainAvailable, let compiler = rustPluginCompiler {
            let compiled = await compileAndRegisterPendingPlugin(
                manifest: manifest,
                plugin: plugin,
                compiler: compiler,
                host: host
            )
            if compiled {
                outcome.installedIds.append(plugin.id)
            } else {
                outcome.pendingToolchainIds.append(plugin.id)
            }
            return false
        }
        outcome.pendingToolchainIds.append(plugin.id)
        return true
    }

    /// 记录延迟至批准时才编译的 Cargo 插件落盘结果及待扫描后应用的脱敏配置。
    private func recordDeferredCargoImportOutcome(
        plugin: PresetPluginEntry,
        toolchainAvailable: Bool,
        outcome: inout PluginImportOutcome
    ) {
        if toolchainAvailable {
            outcome.installedIds.append(plugin.id)
        } else {
            outcome.pendingToolchainIds.append(plugin.id)
        }
        if let sanitizedConfig = plugin.sanitizedConfig, !sanitizedConfig.isEmpty {
            outcome.deferredConfigUpdates.append((pluginId: plugin.id, config: sanitizedConfig))
        }
    }

    /// 在插件落盘后按需扫描并应用延迟脱敏配置，随后通知组合根同步画布与设置页。
    private func syncPluginsAfterImport(
        host: any RustPluginHosting,
        needsRescan: Bool,
        deferredConfigUpdates: [(pluginId: String, config: JSONObject)]
    ) async {
        let toolchain: RustToolchainStatus
        if needsRescan {
            let scan = await host.scanLocalPlugins()
            toolchain = scan.toolchain
            for item in deferredConfigUpdates {
                _ = try? await host.updatePluginConfig(id: item.pluginId, config: item.config, intervalMs: nil)
            }
            let finalPlugins = deferredConfigUpdates.isEmpty ? scan.plugins : await host.listPlugins()
            onPluginStateUpdated?(finalPlugins, toolchain)
        } else {
            let plugins = await host.listPlugins()
            toolchain = await host.currentToolchainStatus()
            onPluginStateUpdated?(plugins, toolchain)
        }
    }

    /// 判断待导入插件是否应自动复用或按用户冲突决策保留本机版本。
    private func shouldReuseExistingPlugin(
        inspected: PresetInspectedPlugin,
        request: PresetImportRequest
    ) -> Bool {
        switch inspected.localState {
        case .sameHashReuse:
            return true
        case .conflictDifferentSource:
            return (request.pluginConflictPolicies[inspected.entry.id] ?? .keepLocal) == .keepLocal
        case .newPlugin:
            return false
        }
    }

    /// 清理旧构建产物与旧源码后向受控插件目录写入导入的 manifest.json 与纯文本源码。
    private func writeImportedPluginFiles(
        plugin: PresetPluginEntry,
        entries: [String: Data],
        pluginDir: URL
    ) throws -> RustPluginManifest {
        if plugin.buildKind == .cargo {
            let cargoPath = "\(plugin.archiveDir)/\(CoreConstants.presetPluginCargoTomlFileName)"
            guard let cargoData = entries[cargoPath],
                  let cargoText = String(data: cargoData, encoding: .utf8),
                  PresetBundleValidator.auditCargoManifest(cargoText).isEmpty else {
                throw SmartDesktopError.presetAuditFailed(PresetSettingsText.importMissingCargoManifestReason)
            }
        }
        let fm = FileManager.default
        cleanStalePluginFiles(in: pluginDir, fileManager: fm)
        try fm.createDirectory(at: pluginDir, withIntermediateDirectories: true)
        let manifest = makeImportedPluginManifest(from: plugin)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let manifestData = try encoder.encode(manifest)
        try manifestData.write(
            to: pluginDir.appendingPathComponent(CoreConstants.presetPluginManifestFileName),
            options: .atomic
        )
        for relativePath in plugin.sourceFiles {
            guard let fileData = entries["\(plugin.archiveDir)/\(relativePath)"] else {
                continue
            }
            let targetURL = pluginDir.appendingPathComponent(relativePath, isDirectory: false)
            try fm.createDirectory(at: targetURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fileData.write(to: targetURL, options: .atomic)
        }
        return manifest
    }

    /// 从方案包插件条目构建本地落盘使用的 RustPluginManifest 元数据。
    private func makeImportedPluginManifest(from plugin: PresetPluginEntry) -> RustPluginManifest {
        RustPluginManifest(
            id: plugin.id,
            name: plugin.name,
            description: plugin.description,
            version: plugin.version,
            buildKind: plugin.buildKind,
            source: .local,
            topics: plugin.topics,
            permissions: plugin.permissions,
            intervalMs: plugin.intervalMs,
            commands: plugin.commands,
            configSchema: plugin.configSchema,
            samplePayloads: plugin.samplePayloads,
            executionEngine: plugin.executionEngine
        )
    }

    /// 覆盖插件前彻底清除旧 bin/、source.sha256、src/、Cargo.toml 与 Cargo.lock 以杜绝残留文件。
    private func cleanStalePluginFiles(in pluginDir: URL, fileManager fm: FileManager) {
        let staleItems: [URL] = [
            pluginDir.appendingPathComponent(CollectorsConstants.pluginBinDirName, isDirectory: true),
            pluginDir.appendingPathComponent(CollectorsConstants.pluginSourceHashFileName, isDirectory: false),
            pluginDir.appendingPathComponent(CoreConstants.presetPluginSourceDirName, isDirectory: true),
            pluginDir.appendingPathComponent(CoreConstants.presetPluginCargoTomlFileName, isDirectory: false),
            pluginDir.appendingPathComponent(CoreConstants.presetPluginCargoLockFileName, isDirectory: false),
        ]
        for itemURL in staleItems where fm.fileExists(atPath: itemURL.path) {
            try? fm.removeItem(at: itemURL)
        }
    }

    /// 本地编译导入插件源码并强制以 autoApprove: false 注册（绝不遵循 autoApproveAIPlugins）。
    private func compileAndRegisterPendingPlugin(
        manifest: RustPluginManifest,
        plugin: PresetPluginEntry,
        compiler: any RustPluginCompiling,
        host: any RustPluginHosting
    ) async -> Bool {
        do {
            let output = try await compiler.compile(RustPluginCompileRequest(manifest: manifest, rustSource: nil))
            _ = try await host.registerCompiledPlugin(output, autoApprove: false)
            if let sanitizedConfig = plugin.sanitizedConfig, !sanitizedConfig.isEmpty {
                _ = try? await host.updatePluginConfig(id: plugin.id, config: sanitizedConfig, intervalMs: nil)
            }
            return true
        } catch {
            AppLogger.warning(
                category: .plugin,
                "Imported preset plugin '\(plugin.id)' compile failed; retained source for preview",
                detail: error.localizedDescription
            )
            return false
        }
    }

    /// 从通过静态安全审计的方案组件条目构造具备全新本地标识的权威 WidgetInstance。
    private func buildImportedWidgetInstance(
        inspected: PresetInspectedWidget,
        newId: String,
        nowMs: Int64
    ) -> WidgetInstance? {
        let entry = inspected.entry
        let payload: WidgetPayload
        switch entry.payload {
        case let .schema(spec):
            payload = .schema(spec)
        case .sandbox:
            guard let audited = inspected.auditedSandboxMetadata else {
                return nil
            }
            payload = .sandbox(audited)
        }
        return WidgetInstance(
            id: newId,
            title: entry.title,
            source: entry.source,
            status: entry.status,
            locked: entry.locked,
            sizeHint: entry.sizeHint,
            grid: entry.grid,
            priorityScore: entry.priorityScore,
            userPrompt: entry.userPrompt,
            pluginId: entry.pluginId,
            capabilities: entry.capabilities,
            state: entry.state,
            appearance: entry.appearance,
            version: CoreConstants.generatedWidgetInitialVersion,
            createdAt: nowMs,
            updatedAt: nowMs,
            lastInteractedAt: nowMs,
            payload: payload
        )
    }
}
