// 验证 PresetCoordinator 导出隐私脱敏、资产/壁纸往返、一键撤销与 BridgeRouter preset.exportWidgets 边界。
import Foundation
import SmartDesktopApp
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 在内存中收集同步与异步 BridgeRouter 下发的 JSON 响应字符串。
@MainActor
private final class PresetBridgeSink: BridgeMessageSink {
    private(set) var rawMessages: [String] = []

    /// 记录单条发往画布的 Bridge JSON 响应。
    func sendBridgeJSON(_ json: String) {
        rawMessages.append(json)
    }
}

/// 覆盖 PresetCoordinator 隐私边界、资产/壁纸往返、一键撤销及 BridgeRouter preset.exportWidgets 校验的测试套件。
@Suite
@MainActor
struct PresetCoordinatorAndBridgeTests {
    /// 验证默认剥离组件私有状态、不泄露工作区偏好，开启 includeWidgetState 时检出隐私告警，并剥离脱敏插件配置。
    @Test
    func enforcesPrivacyBoundariesRedactsWarningsAndSanitizesPluginConfigOnExport() async throws {
        let tempDir = try PresetUITestSupport.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let service = try PresetUITestSupport.makeInMemoryStateService()
        var prefs = service.currentPreferences()
        prefs.workspaceRoots = [AppUITestConstants.presetExportWorkspaceSecret]
        prefs.autoApproveAIPlugins = true
        _ = try service.updatePreferences(prefs)

        let pluginsRoot = tempDir.appendingPathComponent("plugins", isDirectory: true)
        let seeded = try PresetUITestSupport.seedLocalPluginOnDisk(
            pluginsRoot: pluginsRoot,
            rustSource: AppUITestConstants.presetSafeRustSourceV1,
            includeForbiddenRuntimeFiles: true
        )
        let pluginSummary = PresetUITestSupport.makePluginSummary(
            manifest: seeded.manifest,
            sourceHash: seeded.sourceHash,
            config: [
                "logPath": .string(AppUITestConstants.presetPluginPathConfigValue),
                "note": .string(AppUITestConstants.presetPluginSecretConfigValue),
            ]
        )
        let host = PresetStubPluginHost(
            pluginsDirectoryURL: pluginsRoot,
            plugins: [pluginSummary],
            toolchain: PresetUITestSupport.makeToolchain(available: true)
        )
        let coordinator = PresetCoordinator(
            stateService: service,
            libraryStore: LocalPresetLibraryStore(directoryURL: tempDir.appendingPathComponent("Presets", isDirectory: true)),
            rustPluginHost: host,
            clock: PresetFixedClock(timestampMs: AppUITestConstants.presetFixedClockMs),
            appVersionProvider: { AppUITestConstants.presetAppVersion }
        )

        let noteWidget = makeNoteWidgetWithSensitiveState()
        let sandboxWidget = makeBoundSandboxWidget(assetRef: nil)
        _ = try service.upsertGeneratedWidget(noteWidget, isNew: true)
        _ = try service.upsertGeneratedWidget(sandboxWidget, isNew: true)

        let warnings = coordinator.scanPrivateStateWarnings(
            for: [noteWidget.id, sandboxWidget.id],
            includeArchived: false
        )
        #expect(warnings.count == 1)

        let defaultBuilt = try await coordinator.buildExportArchive(
            request: PresetExportRequest(
                name: AppUITestConstants.presetExportName,
                selectedWidgetIds: [noteWidget.id, sandboxWidget.id],
                includeWidgetState: false
            )
        )
        #expect(!defaultBuilt.bundle.metadata.includesWidgetState)
        #expect(defaultBuilt.bundle.widgets.allSatisfy { $0.state.isEmpty })
        let defaultEntries = try PresetZipArchive.read(data: defaultBuilt.data)
        let manifestText = String(data: defaultEntries[CoreConstants.presetManifestEntryPath] ?? Data(), encoding: .utf8) ?? ""
        #expect(!manifestText.contains(AppUITestConstants.presetExportWorkspaceSecret))
        #expect(!manifestText.contains(AppUITestConstants.presetPluginPathConfigValue))
        #expect(!manifestText.contains("AIzaSyTestSecretTokenValue"))
        #expect(defaultEntries.keys.allSatisfy { !$0.contains("/bin/") && !$0.contains("/data/") })

        let exportedPlugin = try #require(defaultBuilt.bundle.plugins.first)
        #expect(exportedPlugin.sanitizedConfig?["logPath"] == nil)
        if case let .string(redactedNote) = exportedPlugin.sanitizedConfig?["note"] {
            #expect(redactedNote != AppUITestConstants.presetPluginSecretConfigValue)
        } else {
            Issue.record("Expected sanitized non-path plugin config string")
        }

        let withStateBuilt = try await coordinator.buildExportArchive(
            request: PresetExportRequest(
                name: AppUITestConstants.presetExportName,
                selectedWidgetIds: [noteWidget.id],
                includeWidgetState: true
            )
        )
        #expect(withStateBuilt.bundle.metadata.includesWidgetState)
        #expect(withStateBuilt.bundle.widgets.first?.state["content"] == .string(AppUITestConstants.presetSensitiveNoteSecret))
    }

    /// 验证预烘焙背景图 + .raw-<sha16>.png 资产与可选壁纸完整导出导入，且 undoLastImport 原子还原组件外观与壁纸。
    @Test
    func roundTripsBackdropAssetsAndWallpaperAndRestoresEverythingOnUndo() async throws {
        let tempDir = try PresetUITestSupport.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let sourceAssetsDir = tempDir.appendingPathComponent("src-assets", isDirectory: true)
        let targetAssetsDir = tempDir.appendingPathComponent("dst-assets", isDirectory: true)
        let sourceAssetStore = WidgetAssetStore(storageDirectory: sourceAssetsDir)
        let targetAssetStore = WidgetAssetStore(storageDirectory: targetAssetsDir)

        let sourceBackdropPNG = try PresetUITestSupport.synthesizePNG(red: 0.12, green: 0.34, blue: 0.78)
        let storedAsset = try await sourceAssetStore.storeBackdropImage(
            data: sourceBackdropPNG,
            blurRadiusPx: AppUITestConstants.presetAssetBlurPx
        )

        let exportWallpaperURL = tempDir.appendingPathComponent("export-wall.png")
        let exportWallpaperBytes = try PresetUITestSupport.synthesizePNG(
            red: 0.15,
            green: 0.2,
            blue: 0.45,
            minimumBytes: CoreConstants.presetMinWallpaperBytes + 512
        )
        try exportWallpaperBytes.write(to: exportWallpaperURL, options: .atomic)

        let sourceService = try PresetUITestSupport.makeInMemoryStateService()
        var sourcePrefs = sourceService.currentPreferences()
        sourcePrefs.defaultWidgetAppearance = WidgetAppearance(preset: .auroraMesh, inkMode: .auto)
        _ = try sourceService.updatePreferences(sourcePrefs)
        let styledSandbox = makeBoundSandboxWidget(assetRef: storedAsset.assetRef, pluginId: nil)
        _ = try sourceService.upsertGeneratedWidget(styledSandbox, isNew: true)

        let sourceWallpaper = PresetStubWallpaperManager(
            initialWallpaperPath: exportWallpaperURL.path,
            outputDirectory: tempDir.appendingPathComponent("src-walls", isDirectory: true)
        )
        let exporter = PresetCoordinator(
            stateService: sourceService,
            libraryStore: LocalPresetLibraryStore(directoryURL: tempDir.appendingPathComponent("src-presets", isDirectory: true)),
            widgetAssetStore: sourceAssetStore,
            wallpaperManager: sourceWallpaper,
            clock: PresetFixedClock(timestampMs: AppUITestConstants.presetFixedClockMs)
        )
        let built = try await exporter.buildExportArchive(
            request: PresetExportRequest(
                name: AppUITestConstants.presetExportName,
                selectedWidgetIds: [styledSandbox.id],
                includeDefaultAppearance: true,
                includeWallpaper: true
            )
        )
        #expect(built.bundle.assets.count == 1)
        #expect(built.bundle.assets.first?.rawArchivePath != nil)
        #expect(built.bundle.metadata.includesWallpaper)
        #expect(built.bundle.wallpaper != nil)

        let targetService = try PresetUITestSupport.makeInMemoryStateService()
        let originalTargetAppearance = WidgetAppearance(preset: .warmPaper, inkMode: .forceDark)
        var targetPrefs = targetService.currentPreferences()
        targetPrefs.defaultWidgetAppearance = originalTargetAppearance
        _ = try targetService.updatePreferences(targetPrefs)
        let originalTargetWidgetIds = Set(targetService.currentSnapshot().widgets.map(\.id))

        let originalWallpaperURL = tempDir.appendingPathComponent("original-target-wall.png")
        try exportWallpaperBytes.write(to: originalWallpaperURL, options: .atomic)
        let targetWallpaper = PresetStubWallpaperManager(
            initialWallpaperPath: originalWallpaperURL.path,
            outputDirectory: tempDir.appendingPathComponent("dst-walls", isDirectory: true)
        )
        let importer = PresetCoordinator(
            stateService: targetService,
            libraryStore: LocalPresetLibraryStore(directoryURL: tempDir.appendingPathComponent("dst-presets", isDirectory: true)),
            widgetAssetStore: targetAssetStore,
            wallpaperManager: targetWallpaper,
            clock: PresetFixedClock(timestampMs: AppUITestConstants.presetImportClockMs)
        )

        let inspection = try await importer.inspectArchive(data: built.data)
        let applyResult = try await importer.applyImport(
            inspection: inspection,
            request: PresetImportRequest(
                selectedWidgetKeys: Set(inspection.widgets.map(\.id)),
                importMode: .replaceArchiveExisting,
                applyDefaultAppearance: true,
                applyWallpaper: true,
                saveToLocalLibrary: true
            )
        )
        #expect(applyResult.importedAssetCount == 1)
        #expect(applyResult.appliedWallpaper)
        #expect(applyResult.savedLibraryPresetId != nil)
        #expect(importer.canUndoLastImport)
        #expect(targetService.currentPreferences().defaultWidgetAppearance == WidgetAppearance(preset: .auroraMesh, inkMode: .auto))
        #expect(await targetWallpaper.currentWallpaperPath() != originalWallpaperURL.path)

        let importedAssetURL = targetAssetsDir.appendingPathComponent(storedAsset.assetRef)
        let rawHash = String(storedAsset.assetRef.prefix(AppConstants.widgetAssetHashHexLength))
        let importedRawURL = targetAssetsDir.appendingPathComponent(
            "\(AppConstants.widgetAssetRawFilePrefix)\(rawHash).\(AppConstants.widgetAssetRawFileExtension)"
        )
        #expect(FileManager.default.fileExists(atPath: importedAssetURL.path))
        #expect(FileManager.default.fileExists(atPath: importedRawURL.path))
        let reblurred = try await targetAssetStore.reblurBackdropAsset(
            assetRef: storedAsset.assetRef,
            blurRadiusPx: AppUITestConstants.presetAssetReblurTargetPx
        )
        #expect(reblurred.assetRef.hasPrefix(rawHash))

        let restoredSnapshot = try await importer.undoLastImport()
        #expect(restoredSnapshot != nil)
        #expect(!importer.canUndoLastImport)
        #expect(Set(targetService.currentSnapshot().widgets.map(\.id)) == originalTargetWidgetIds)
        #expect(targetService.currentPreferences().defaultWidgetAppearance == originalTargetAppearance)
        #expect(await targetWallpaper.currentWallpaperPath() == originalWallpaperURL.path)
    }

    /// 验证 BridgeRouter 对 preset.exportWidgets 的正参（省略/空对象/单多 ID）与负参（空/重复/>64/未知键）边界校验。
    @Test
    func validatesPresetExportWidgetsRPCAtBridgeRouterBoundary() throws {
        let store = try PresetUITestSupport.makeInMemoryStateService()
        let sink = PresetBridgeSink()
        let router = BridgeRouter(store: store)
        router.messageSink = sink
        var receivedSelections: [[String]?] = []
        router.onExportPresetWidgets = { ids in
            receivedSelections.append(ids)
        }

        let validRequests = [
            #"{"kind":"request","id":"\#(AppUITestConstants.presetBridgeReqExportEmpty)","method":"preset.exportWidgets"}"#,
            #"{"kind":"request","id":"\#(AppUITestConstants.presetBridgeReqExportEmptyObj)","method":"preset.exportWidgets","params":{}}"#,
            #"{"kind":"request","id":"\#(AppUITestConstants.presetBridgeReqExportSingle)","method":"preset.exportWidgets","params":{"widgetIds":["w-1"]}}"#,
            #"{"kind":"request","id":"\#(AppUITestConstants.presetBridgeReqExportMulti)","method":"preset.exportWidgets","params":{"widgetIds":["w-1","w-2"]}}"#,
        ]
        for raw in validRequests {
            router.handleIncomingJSON(raw)
        }
        #expect(sink.rawMessages.count == validRequests.count)
        for msg in sink.rawMessages {
            let decoded = try JSONDecoder().decode(BridgeResponse.self, from: Data(msg.utf8))
            if case let .success(_, result) = decoded {
                #expect(result["opened"] == .bool(true))
            } else {
                Issue.record("Expected preset.exportWidgets success response")
            }
        }
        #expect(receivedSelections.count == 4)
        #expect(receivedSelections[0] == nil)
        #expect(receivedSelections[1] == nil)
        #expect(receivedSelections[2] == ["w-1"])
        #expect(receivedSelections[3] == ["w-1", "w-2"])

        let overMaxIdsJSON = (1 ... AppUITestConstants.presetBridgeOverMaxIdsCount)
            .map { "\"w-\($0)\"" }
            .joined(separator: ",")
        let invalidRequests = [
            #"{"kind":"request","id":"req-bad-empty","method":"preset.exportWidgets","params":{"widgetIds":[]}}"#,
            #"{"kind":"request","id":"req-bad-dup","method":"preset.exportWidgets","params":{"widgetIds":["w-1","w-1"]}}"#,
            #"{"kind":"request","id":"req-bad-over","method":"preset.exportWidgets","params":{"widgetIds":[\#(overMaxIdsJSON)]}}"#,
            #"{"kind":"request","id":"req-bad-extra","method":"preset.exportWidgets","params":{"unexpected":true}}"#,
        ]
        let startIndex = sink.rawMessages.count
        for raw in invalidRequests {
            router.handleIncomingJSON(raw)
        }
        #expect(sink.rawMessages.count == startIndex + invalidRequests.count)
        for idx in startIndex ..< sink.rawMessages.count {
            let decoded = try JSONDecoder().decode(BridgeResponse.self, from: Data(sink.rawMessages[idx].utf8))
            if case let .failure(_, error) = decoded {
                #expect(error.code == .invalidParams)
            } else {
                Issue.record("Expected INVALID_PARAMS for malformed preset.exportWidgets")
            }
        }
        #expect(receivedSelections.count == 4)
    }

    /// 构造包含敏感文本私有状态的速记便签组件实例。
    private func makeNoteWidgetWithSensitiveState() -> WidgetInstance {
        WidgetInstance(
            id: AppUITestConstants.presetSchemaWidgetId,
            title: "隐私便签",
            source: .auto,
            status: .active,
            locked: false,
            sizeHint: .small,
            grid: GridRect(x: 0, y: 5, w: 2, h: 2),
            priorityScore: 0.7,
            userPrompt: nil,
            capabilities: WidgetCapabilities(subscriptions: [], actions: [], storage: true),
            state: ["content": .string(AppUITestConstants.presetSensitiveNoteSecret)],
            version: 1,
            createdAt: AppUITestConstants.presetFixedClockMs,
            updatedAt: AppUITestConstants.presetFixedClockMs,
            lastInteractedAt: AppUITestConstants.presetFixedClockMs,
            payload: .schema(.quickNote(QuickNoteConfig(placeholder: "Notes", monospace: true, copyable: true)))
        )
    }

    /// 构造可选绑定背景图资产与 Rust 插件的合法沙箱组件实例。
    private func makeBoundSandboxWidget(
        assetRef: String?,
        pluginId: String? = AppUITestConstants.presetPluginId
    ) -> WidgetInstance {
        let appearance: WidgetAppearance? = assetRef.map { ref in
            WidgetAppearance(
                preset: .frostedPhoto,
                backdrop: WidgetBackdropConfig(
                    kind: .image,
                    image: WidgetBackdropImageConfig(source: .userFile, assetRef: ref, scrimOpacityFloor: 0.25)
                )
            )
        }
        let sandbox = SandboxMetadata(
            bundleVersion: CoreConstants.sandboxBundleVersionCurrent,
            html: AppUITestConstants.presetSafeSandboxHTML,
            cspProfile: CoreConstants.sandboxStrictCSPProfile,
            auditedAt: AppUITestConstants.presetFixedClockMs,
            contentHash: SandboxCodeAuditor.sha256Hex(of: AppUITestConstants.presetSafeSandboxHTML)
        )
        return WidgetInstance(
            id: AppUITestConstants.presetSandboxWidgetId,
            title: "温控沙箱",
            source: .userPrompt,
            status: .active,
            locked: false,
            sizeHint: .medium,
            grid: GridRect(x: 4, y: 0, w: 4, h: 2),
            priorityScore: 0.9,
            userPrompt: "thermal",
            pluginId: pluginId,
            capabilities: WidgetCapabilities(
                subscriptions: [],
                pluginSubscriptions: pluginId == nil ? nil : [AppUITestConstants.presetPluginTopic],
                actions: [.copyText],
                storage: false
            ),
            state: [:],
            appearance: appearance,
            version: 1,
            createdAt: AppUITestConstants.presetFixedClockMs,
            updatedAt: AppUITestConstants.presetFixedClockMs,
            lastInteractedAt: AppUITestConstants.presetFixedClockMs,
            payload: .sandbox(sandbox)
        )
    }
}
