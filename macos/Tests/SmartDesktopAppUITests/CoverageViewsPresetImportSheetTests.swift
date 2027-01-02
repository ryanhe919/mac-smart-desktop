// 覆盖 PresetImportSheetView 与分区子视图的零信任审查渲染、模式切换、勾选交互与导入撤销闭环。
import AppKit
import Foundation
import SmartDesktopCore
import SwiftUI
import Testing
@testable import SmartDesktopApp

/// 为 CoverageViewsRoot 扩展桌面方案导入预览弹窗视图测试套件。
extension CoverageViewsRoot {
    /// 验证桌面方案导入预览弹窗的全分支渲染、审计拦截原因、模式切换、执行导入与撤销反馈。
    @Suite(.serialized)
    @MainActor
    struct PresetImportSheetTests {
        /// 验证导入弹窗在来源本地库与外部文件、暗亮与降透、多类审计状态与插件矩阵下完整渲染。
        @Test
        func importSheetRendersFullAuditMatrixAndExtrasAcrossModes() throws {
            let tempDir = try CoverageViewsRenderSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempDir) }
            let coordinator = try makeCoordinator(tempDir: tempDir)
            let wallpaperData = try PresetUITestSupport.synthesizePNG(red: 0.15, green: 0.55, blue: 0.8)

            let fullInspection = makeRichInspection(
                scope: .widgetSubset,
                includeAppearance: true,
                wallpaperData: wallpaperData,
                includePlugins: true,
                lockedCount: 2
            )
            for isLocal in [false, true] {
                for isDark in [true, false] {
                    let sheet = PresetImportSheetView(
                        coordinator: coordinator,
                        inspection: fullInspection,
                        isFromLocalLibrary: isLocal,
                        themeBox: PresetThemeBox(theme: CoverageViewsRenderSupport.makeTheme(
                            appearance: isDark ? .dark : .light,
                            reducedTransparency: !isDark
                        )),
                        session: PresetSheetSessionState(),
                        onDismiss: {}
                    )
                    #expect(sheet.importMode == .mergeKeepExisting)
                    #expect(sheet.saveToLocalLibrary == !isLocal)
                    #expect(sheet.pluginConflictPolicies["plugin-conflict"] == .keepLocal)
                    CoverageViewsRenderSupport.renderOffscreen(
                        sheet,
                        isDark: isDark,
                        reducedTransparency: !isDark
                    )
                }
            }

            let minimalInspection = makeRichInspection(
                scope: .desktopPreset,
                includeAppearance: false,
                wallpaperData: nil,
                includePlugins: false,
                lockedCount: 0
            )
            let minimalSheet = PresetImportSheetView(
                coordinator: coordinator,
                inspection: minimalInspection,
                isFromLocalLibrary: true,
                themeBox: PresetThemeBox(theme: CoverageViewsRenderSupport.makeTheme(appearance: .light)),
                session: PresetSheetSessionState(),
                onDismiss: {}
            )
            #expect(minimalSheet.importMode == .replaceArchiveExisting)
            CoverageViewsRenderSupport.renderOffscreen(minimalSheet, isDark: false)
        }

        /// 验证导入弹窗真实触发模式切换、组件勾选及端到端导入应用与一键撤销闭环。
        @Test
        func importSheetAppliesValidArchiveAndExecutesUndoFlow() async throws {
            let tempDir = try CoverageViewsRenderSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempDir) }
            let coordinator = try makeCoordinator(tempDir: tempDir)
            let builtArchive = try await buildValidArchive(tempDir: tempDir)
            let inspection = try await coordinator.inspectArchive(data: builtArchive.data, sourceURL: nil)

            var dismissed = false
            let sheet = PresetImportSheetView(
                coordinator: coordinator,
                inspection: inspection,
                isFromLocalLibrary: false,
                themeBox: PresetThemeBox(theme: CoverageViewsRenderSupport.makeTheme(appearance: .dark)),
                session: PresetSheetSessionState()
            ) {
                dismissed = true
            }
            CoverageViewsRenderSupport.renderOffscreen(
                sheet,
                isDark: true,
                size: NSSize(width: AppUITestConstants.covViewRenderWidth, height: AppConstants.presetSheetWindowHeight)
            ) { window, hostView in
                let scrollControls = CoverageViewsRenderSupport.collectInteractiveViews(in: hostView)
                    .filter { CoverageViewsRenderSupport.isInsideScrollView($0) }
                for ctrl in scrollControls {
                    CoverageViewsRenderSupport.clickView(ctrl, in: window)
                    CoverageViewsRenderSupport.clickView(ctrl, in: window)
                }
                let footerControls = CoverageViewsRenderSupport.collectInteractiveViews(in: hostView)
                    .filter { !CoverageViewsRenderSupport.isInsideScrollView($0) }
                    .sorted { $0.convert($0.bounds, to: nil).midX < $1.convert($1.bounds, to: nil).midX }
                if let applyBtn = footerControls.last {
                    CoverageViewsRenderSupport.clickView(applyBtn, in: window)
                    CoverageViewsRenderSupport.pumpRunLoop(seconds: 0.25)
                }
                let postImportScroll = CoverageViewsRenderSupport.collectInteractiveViews(in: hostView)
                    .filter { CoverageViewsRenderSupport.isInsideScrollView($0) }
                    .sorted { $0.convert($0.bounds, to: nil).midY > $1.convert($1.bounds, to: nil).midY }
                if let undoBtn = postImportScroll.first {
                    CoverageViewsRenderSupport.clickView(undoBtn, in: window)
                    CoverageViewsRenderSupport.pumpRunLoop(seconds: 0.2)
                }
                if !dismissed, let doneBtn = footerControls.first {
                    CoverageViewsRenderSupport.clickView(doneBtn, in: window)
                }
            }
            let finished = await CoverageViewsRenderSupport.waitUntil {
                dismissed || !coordinator.stateService.currentSnapshot().widgets.isEmpty
            }
            #expect(dismissed)
            #expect(finished)
        }

        /// 验证导入成功横幅（含可撤销按钮）、导入错误横幅及分区子视图在暗亮降透下完整渲染。
        @Test
        func importSheetRendersSuccessAndErrorBannersDirectly() throws {
            let tempDir = try CoverageViewsRenderSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempDir) }
            let coordinator = try makeCoordinator(tempDir: tempDir)
            let snapshot = coordinator.stateService.currentSnapshot()
            coordinator.recordUndoSnapshot(
                PresetUndoSnapshot(
                    capturedAtMs: AppUITestConstants.presetFixedClockMs,
                    presetName: AppUITestConstants.covPresetCustomName,
                    activeWidgets: snapshot.widgets,
                    archivedWidgets: snapshot.archivedWidgets,
                    defaultWidgetAppearance: nil,
                    previousWallpaperPath: nil,
                    didReplaceWallpaper: false,
                    overwrittenPluginSnapshots: [:]
                )
            )
            let inspection = makeRichInspection(
                scope: .desktopPreset,
                includeAppearance: true,
                wallpaperData: nil,
                includePlugins: false,
                lockedCount: 1
            )
            let result = PresetImportApplyResult(
                importedWidgetCount: 2,
                archivedPreviousCount: 1,
                overflowArchivedCount: 0,
                importedAssetCount: 0,
                installedPluginIds: [],
                reusedPluginIds: [],
                pendingToolchainPluginIds: [],
                appliedWallpaper: false,
                savedLibraryPresetId: AppUITestConstants.covPresetLocalIdOne,
                snapshot: snapshot
            )
            let probe = ImportBannerProbeView(
                coordinator: coordinator,
                inspection: inspection,
                applyResult: result,
                theme: CoverageViewsRenderSupport.makeTheme(appearance: .dark)
            )
            CoverageViewsRenderSupport.renderOffscreen(probe, isDark: true)
            CoverageViewsRenderSupport.renderOffscreen(probe, isDark: false, reducedTransparency: true)
        }

        /// 构造内存状态服务与本地方案库目录对应的方案协调器实例。
        private func makeCoordinator(tempDir: URL) throws -> PresetCoordinator {
            let service = try PresetUITestSupport.makeInMemoryStateService()
            return PresetCoordinator(
                stateService: service,
                libraryStore: LocalPresetLibraryStore(directoryURL: tempDir.appendingPathComponent("Presets", isDirectory: true)),
                clock: PresetFixedClock(timestampMs: AppUITestConstants.presetImportClockMs),
                appVersionProvider: { AppUITestConstants.covPresetVersion }
            )
        }

        /// 构造一份真实可经零信任安检与落盘应用的 .sdpreset 方案归档。
        private func buildValidArchive(tempDir: URL) async throws -> (data: Data, bundle: PresetBundle, suggestedFileName: String) {
            let sourceService = try PresetUITestSupport.makeInMemoryStateService()
            let widget = WidgetInstance(
                id: "w-import-source-01",
                title: "导入目标卡",
                source: .auto,
                status: .active,
                locked: false,
                sizeHint: .medium,
                grid: GridRect(x: 0, y: 0, w: 4, h: 2),
                priorityScore: 0.9,
                userPrompt: nil,
                capabilities: WidgetCapabilities(subscriptions: [], actions: [], storage: false),
                state: [:],
                version: 1,
                createdAt: AppUITestConstants.presetFixedClockMs,
                updatedAt: AppUITestConstants.presetFixedClockMs,
                lastInteractedAt: AppUITestConstants.presetFixedClockMs,
                payload: .schema(.quickNote(QuickNoteConfig(placeholder: "Import", monospace: false, copyable: true)))
            )
            _ = try sourceService.upsertGeneratedWidget(widget, isNew: true)
            let sourceCoord = PresetCoordinator(
                stateService: sourceService,
                libraryStore: LocalPresetLibraryStore(directoryURL: tempDir.appendingPathComponent("SrcPresets", isDirectory: true)),
                clock: PresetFixedClock(timestampMs: AppUITestConstants.presetFixedClockMs),
                appVersionProvider: { AppUITestConstants.covPresetVersion }
            )
            return try await sourceCoord.buildExportArchive(
                request: PresetExportRequest(
                    name: AppUITestConstants.covPresetCustomName,
                    description: AppUITestConstants.covPresetDescription,
                    author: AppUITestConstants.covPresetAuthor,
                    selectedWidgetIds: [widget.id]
                )
            )
        }

        /// 构造包含通过、沙箱拦截、绑定插件拦截、私有数据、多类插件与可选壁纸的审查报告夹具。
        private func makeRichInspection(
            scope: PresetScope,
            includeAppearance: Bool,
            wallpaperData: Data?,
            includePlugins: Bool,
            lockedCount: Int
        ) -> PresetImportInspection {
            let emptyCaps = WidgetCapabilities(subscriptions: [], actions: [], storage: false)
            let passedSchema = PresetWidgetEntry(
                presetWidgetKey: "k-schema-ok",
                title: "安全声明卡",
                source: .auto,
                status: .active,
                locked: false,
                sizeHint: .medium,
                grid: GridRect(x: 0, y: 0, w: 4, h: 2),
                priorityScore: 0.9,
                userPrompt: nil,
                pluginId: nil,
                capabilities: emptyCaps,
                state: ["note": .string("hello")],
                appearance: WidgetAppearance(preset: .warmPaper),
                payload: .schema(.quickNote(QuickNoteConfig(placeholder: "Safe", monospace: true, copyable: true)))
            )
            let blockedSandbox = PresetWidgetEntry(
                presetWidgetKey: "k-sandbox-blocked",
                title: "拦截沙箱卡",
                source: .userPrompt,
                status: .active,
                locked: false,
                sizeHint: .medium,
                grid: GridRect(x: 4, y: 0, w: 4, h: 2),
                priorityScore: 0.8,
                userPrompt: nil,
                pluginId: nil,
                capabilities: emptyCaps,
                state: [:],
                appearance: nil,
                payload: .sandbox(AppUITestConstants.presetMaliciousFetchHTML)
            )
            let blockedPluginBound = PresetWidgetEntry(
                presetWidgetKey: "k-plugin-blocked",
                title: "绑定拦截插件卡",
                source: .userPrompt,
                status: .active,
                locked: false,
                sizeHint: .small,
                grid: GridRect(x: 8, y: 0, w: 4, h: 2),
                priorityScore: 0.7,
                userPrompt: nil,
                pluginId: "plugin-blocked",
                capabilities: emptyCaps,
                state: [:],
                appearance: nil,
                payload: .sandbox(AppUITestConstants.presetSafeSandboxHTML)
            )
            let inspectedWidgets = [
                PresetInspectedWidget(
                    entry: passedSchema,
                    auditStatus: .passed,
                    auditedSandboxMetadata: nil,
                    hasPrivateState: true,
                    boundPluginBlocked: false
                ),
                PresetInspectedWidget(
                    entry: blockedSandbox,
                    auditStatus: .blocked(reasons: [AppUITestConstants.covPresetBlockedReason]),
                    auditedSandboxMetadata: nil,
                    hasPrivateState: false,
                    boundPluginBlocked: false
                ),
                PresetInspectedWidget(
                    entry: blockedPluginBound,
                    auditStatus: .passed,
                    auditedSandboxMetadata: nil,
                    hasPrivateState: false,
                    boundPluginBlocked: true
                ),
            ]
            let inspectedPlugins: [PresetInspectedPlugin] = includePlugins ? [
                PresetInspectedPlugin(
                    entry: PresetPluginEntry(
                        id: "plugin-conflict",
                        name: "冲突遥测",
                        description: "同名异源码冲突测试",
                        version: "1.0.0",
                        buildKind: .rustcSingle,
                        topics: ["plugin.conflict.metrics"],
                        permissions: PluginPermissions(readSystemMetrics: true),
                        intervalMs: 5_000,
                        sourceSha256: AppUITestConstants.covUpdateSHA256,
                        archiveDir: "plugins/plugin-conflict",
                        sourceFiles: ["main.rs"]
                    ),
                    auditStatus: .passed,
                    localState: .conflictDifferentSource(localHash: "local-hash-001")
                ),
            ] : []
            let metadata = PresetMetadata(
                presetId: AppUITestConstants.covPresetLocalIdOne,
                name: AppUITestConstants.covPresetCustomName,
                description: AppUITestConstants.covPresetDescription,
                author: AppUITestConstants.covPresetAuthor,
                createdAt: AppUITestConstants.presetFixedClockMs,
                updatedAt: AppUITestConstants.presetFixedClockMs,
                sourceAppVersion: AppUITestConstants.covPresetVersion,
                includesWidgetState: true,
                includesWallpaper: wallpaperData != nil
            )
            let bundle = PresetBundle(
                schemaVersion: CoreConstants.presetSchemaVersionCurrent,
                scope: scope,
                metadata: metadata,
                layout: PresetLayout(
                    grid: CoverageViewsRenderSupport.makeStandardGrid(),
                    defaultWidgetAppearance: includeAppearance ? WidgetAppearance(preset: .auroraMesh) : nil
                ),
                widgets: [passedSchema, blockedSandbox, blockedPluginBound],
                plugins: inspectedPlugins.map(\.entry),
                assets: [],
                wallpaper: nil
            )
            return PresetImportInspection(
                sourceURL: nil,
                archiveData: Data(),
                bundle: bundle,
                widgets: inspectedWidgets,
                plugins: inspectedPlugins,
                toolchainAvailable: false,
                currentLockedWidgetCount: lockedCount,
                currentActiveWidgetCount: 2,
                wallpaperImageData: wallpaperData
            )
        }
    }
}

/// 包装渲染 PresetImportSheetView 成功横幅与失败横幅的测试宿主视图。
private struct ImportBannerProbeView: View {
    let coordinator: PresetCoordinator
    let inspection: PresetImportInspection
    let applyResult: PresetImportApplyResult
    let theme: ThemeState

    /// 纵向组合导入成功横幅、导入失败横幅与核心审查分区视图。
    var body: some View {
        let baseSheet = PresetImportSheetView(
            coordinator: coordinator,
            inspection: inspection,
            isFromLocalLibrary: false,
            themeBox: PresetThemeBox(theme: theme),
            session: PresetSheetSessionState(),
            onDismiss: {}
        )
        VStack(alignment: .leading, spacing: 12) {
            baseSheet.importSuccessBanner(result: applyResult)
            baseSheet.errorBanner(message: AppUITestConstants.covPresetErrorMessage)
            baseSheet.overviewHeroCard
            baseSheet.importModeSection
            baseSheet.widgetAuditSection
            baseSheet.extraOptionsSection
        }
        .padding(12)
    }
}
