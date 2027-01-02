// 覆盖 PresetExportSheetView 与分区子视图的初始化推断、勾选互动、隐私告警与入库闭环。
import AppKit
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import SwiftUI
import Testing
@testable import SmartDesktopApp

/// 为 CoverageViewsRoot 扩展桌面方案导出弹窗视图测试套件。
extension CoverageViewsRoot {
    /// 验证桌面方案导出弹窗的初始名称推断、逐卡勾选、隐私告警、成功与失败横幅及入库动作。
    @Suite(.serialized)
    @MainActor
    struct PresetExportSheetTests {
        /// 验证导出弹窗按预选卡数量、无效预选与自定义名称准确推断默认方案名并无崩溃渲染各分区。
        @Test
        func exportSheetInitializesNamesAndRendersAllSections() throws {
            let tempDir = try CoverageViewsRenderSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempDir) }
            let coordinator = try makeSeededCoordinator(tempDir: tempDir)
            let activeWidgets = coordinator.stateService.currentSnapshot().widgets
            let activeIds = activeWidgets.map(\.id)
            #expect(activeIds.count >= 2)

            let cases: [([String]?, String?, String, Bool)] = [
                (nil, AppUITestConstants.covPresetCustomName, AppUITestConstants.covPresetCustomName, true),
                ([activeIds[0]], nil, activeWidgets[0].title, false),
                ([activeIds[0], activeIds[1]], nil, PresetSettingsText.libraryDefaultSubsetName, true),
                (["nonexistent-id"], nil, PresetSettingsText.libraryDefaultDesktopName, false),
            ]
            for (preselected, defaultName, expectedName, isDark) in cases {
                let theme = CoverageViewsRenderSupport.makeTheme(
                    appearance: isDark ? .dark : .light,
                    reducedTransparency: !isDark
                )
                let sheet = PresetExportSheetView(
                    coordinator: coordinator,
                    themeBox: PresetThemeBox(theme: theme),
                    session: PresetSheetSessionState(),
                    preselectedWidgetIds: preselected,
                    defaultName: defaultName,
                    onDismiss: {}
                )
                #expect(sheet.name == expectedName)
                CoverageViewsRenderSupport.renderOffscreen(
                    sheet,
                    isDark: isDark,
                    reducedTransparency: !isDark
                )
            }
        }

        /// 验证在方案导出弹窗中全选、清空、逐卡切换、保存到本地方案库及取消关闭按钮的真实交互闭环。
        @Test
        func exportSheetInteractiveSelectionAndSaveToLibraryFlow() async throws {
            let tempDir = try CoverageViewsRenderSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempDir) }
            let coordinator = try makeSeededCoordinator(tempDir: tempDir)
            var dismissed = false
            let sheet = PresetExportSheetView(
                coordinator: coordinator,
                themeBox: PresetThemeBox(theme: CoverageViewsRenderSupport.makeTheme(appearance: .dark)),
                session: PresetSheetSessionState(),
                preselectedWidgetIds: nil,
                defaultName: AppUITestConstants.covPresetCustomName,
                onDismiss: {}
            )
            CoverageViewsRenderSupport.renderOffscreen(
                sheet,
                isDark: true,
                size: NSSize(width: AppUITestConstants.covViewRenderWidth, height: 1_450)
            ) { window, hostView in
                let scrollControls = CoverageViewsRenderSupport.collectInteractiveViews(in: hostView)
                    .filter { CoverageViewsRenderSupport.isInsideScrollView($0) }
                for ctrl in scrollControls {
                    CoverageViewsRenderSupport.clickView(ctrl, in: window)
                }
                let refreshedScroll = CoverageViewsRenderSupport.collectInteractiveViews(in: hostView)
                    .filter { CoverageViewsRenderSupport.isInsideScrollView($0) }
                    .map { ($0, $0.convert($0.bounds, to: nil)) }
                    .sorted { $0.1.midY > $1.1.midY }
                if let selectAllCtrl = refreshedScroll.first(where: { $0.1.midX > 500 && $0.1.width < 90 }) {
                    CoverageViewsRenderSupport.clickView(selectAllCtrl.0, in: window)
                }
                let footerControls = CoverageViewsRenderSupport.collectInteractiveViews(in: hostView)
                    .filter { !CoverageViewsRenderSupport.isInsideScrollView($0) }
                    .sorted { $0.convert($0.bounds, to: nil).midX < $1.convert($1.bounds, to: nil).midX }
                if footerControls.count >= 3 {
                    CoverageViewsRenderSupport.clickView(footerControls[1], in: window)
                    CoverageViewsRenderSupport.pumpRunLoop(seconds: 0.12)
                }
            }

            let cleanService = try PresetUITestSupport.makeInMemoryStateService()
            let cleanCoordinator = PresetCoordinator(
                stateService: cleanService,
                libraryStore: LocalPresetLibraryStore(directoryURL: tempDir.appendingPathComponent("CleanPresets", isDirectory: true)),
                clock: PresetFixedClock(timestampMs: AppUITestConstants.presetFixedClockMs),
                appVersionProvider: { AppUITestConstants.covPresetVersion }
            )
            let cleanSession = PresetSheetSessionState()
            let cleanSheet = PresetExportSheetView(
                coordinator: cleanCoordinator,
                themeBox: PresetThemeBox(theme: CoverageViewsRenderSupport.makeTheme(appearance: .light)),
                session: cleanSession,
                preselectedWidgetIds: nil,
                defaultName: AppUITestConstants.covPresetCustomName
            ) {
                dismissed = true
            }
            await CoverageViewsRenderSupport.renderOffscreenAsync(
                cleanSheet,
                isDark: false,
                size: NSSize(width: AppUITestConstants.covViewRenderWidth, height: AppConstants.presetSheetWindowHeight)
            ) { window, hostView in
                let footerControls = CoverageViewsRenderSupport.collectInteractiveViews(in: hostView)
                    .filter { !CoverageViewsRenderSupport.isInsideScrollView($0) }
                    .sorted { $0.convert($0.bounds, to: nil).midX < $1.convert($1.bounds, to: nil).midX }
                if footerControls.count >= 3 {
                    CoverageViewsRenderSupport.clickView(footerControls[1], in: window)
                    _ = await CoverageViewsRenderSupport.waitUntil {
                        !cleanCoordinator.listLocalPresets().isEmpty && !cleanSession.isBusy
                    }
                    CoverageViewsRenderSupport.pumpRunLoop(seconds: AppUITestConstants.covViewRunLoopTickSeconds)
                    window.layoutIfNeeded()
                    hostView.layoutSubtreeIfNeeded()
                }
                let updatedFooter = CoverageViewsRenderSupport.collectInteractiveViews(in: hostView)
                    .filter { !CoverageViewsRenderSupport.isInsideScrollView($0) }
                    .map { ($0, $0.convert($0.bounds, to: nil)) }
                    .sorted { lhs, rhs in
                        if abs(lhs.1.midY - rhs.1.midY) > AppUITestConstants.covRowBandTolerancePx {
                            return lhs.1.midY < rhs.1.midY
                        }
                        return lhs.1.midX < rhs.1.midX
                    }
                if let cancelOrDone = updatedFooter.first?.0 {
                    CoverageViewsRenderSupport.clickView(cancelOrDone, in: window)
                }
            }
            let cleanSaved = await CoverageViewsRenderSupport.waitUntil {
                !cleanCoordinator.listLocalPresets().isEmpty
            }
            #expect(dismissed)
            #expect(cleanSaved)
        }

        /// 验证导出弹窗包含敏感私有数据时渲染隐私告警卡片，且成功与失败横幅子视图完整渲染。
        @Test
        func exportSheetRendersPrivacyWarningSuccessAndErrorBanners() throws {
            let tempDir = try CoverageViewsRenderSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempDir) }
            let coordinator = try makeSeededCoordinator(tempDir: tempDir)
            let dummyURL = tempDir.appendingPathComponent(AppUITestConstants.covPresetExportedFileName)
            try Data("demo".utf8).write(to: dummyURL)

            let helper = ExportBannerProbeView(
                coordinator: coordinator,
                theme: CoverageViewsRenderSupport.makeTheme(appearance: .dark),
                sampleFileURL: dummyURL
            )
            CoverageViewsRenderSupport.renderOffscreen(
                helper,
                isDark: true,
                size: NSSize(width: AppUITestConstants.covViewRenderWidth, height: 1_400)
            ) { window, hostView in
                let switches = CoverageViewsRenderSupport.collectInteractiveViews(in: hostView)
                    .filter { String(describing: type(of: $0)).contains("Switch") }
                for sw in switches {
                    CoverageViewsRenderSupport.clickView(sw, in: window)
                }
            }
            CoverageViewsRenderSupport.renderOffscreen(
                helper,
                isDark: false,
                reducedTransparency: true,
                size: NSSize(width: AppUITestConstants.covViewRenderWidth, height: 1_400)
            )

            let warnings = coordinator.scanPrivateStateWarnings(
                for: coordinator.stateService.currentSnapshot().widgets.map(\.id),
                includeArchived: true
            )
            #expect(!warnings.isEmpty)
        }

        /// 构造预置活跃沙箱/声明式小组件（含敏感便签、插件与背景图引用）及归档小组件的方案协调器。
        private func makeSeededCoordinator(tempDir: URL) throws -> PresetCoordinator {
            let service = try PresetUITestSupport.makeInMemoryStateService()
            let noteWidget = WidgetInstance(
                id: AppUITestConstants.presetSchemaWidgetId,
                title: "敏感备忘录",
                source: .auto,
                status: .active,
                locked: false,
                sizeHint: .medium,
                grid: GridRect(x: 0, y: 0, w: 4, h: 2),
                priorityScore: 0.9,
                userPrompt: nil,
                capabilities: WidgetCapabilities(subscriptions: [], actions: [], storage: true),
                state: ["content": .string(AppUITestConstants.presetSensitiveNoteSecret)],
                version: 1,
                createdAt: AppUITestConstants.presetFixedClockMs,
                updatedAt: AppUITestConstants.presetFixedClockMs,
                lastInteractedAt: AppUITestConstants.presetFixedClockMs,
                payload: .schema(.quickNote(QuickNoteConfig(placeholder: "Notes", monospace: true, copyable: true)))
            )
            let sandboxMeta = SandboxMetadata(
                bundleVersion: CoreConstants.sandboxBundleVersionCurrent,
                html: AppUITestConstants.presetSafeSandboxHTML,
                cspProfile: CoreConstants.sandboxStrictCSPProfile,
                auditedAt: AppUITestConstants.presetFixedClockMs,
                contentHash: SandboxCodeAuditor.sha256Hex(of: AppUITestConstants.presetSafeSandboxHTML)
            )
            let sandboxWidget = WidgetInstance(
                id: AppUITestConstants.presetSandboxWidgetId,
                title: "遥测沙箱",
                source: .userPrompt,
                status: .active,
                locked: true,
                sizeHint: .medium,
                grid: GridRect(x: 4, y: 0, w: 4, h: 2),
                priorityScore: 0.85,
                userPrompt: "telemetry",
                pluginId: AppUITestConstants.presetPluginId,
                capabilities: WidgetCapabilities(
                    subscriptions: [],
                    pluginSubscriptions: [AppUITestConstants.presetPluginTopic],
                    actions: [.copyText],
                    storage: false
                ),
                state: [:],
                appearance: WidgetAppearance(
                    preset: .frostedPhoto,
                    backdrop: WidgetBackdropConfig(
                        kind: .image,
                        image: WidgetBackdropImageConfig(source: .userFile, assetRef: "asset-bg-01", scrimOpacityFloor: 0.25)
                    )
                ),
                version: 1,
                createdAt: AppUITestConstants.presetFixedClockMs,
                updatedAt: AppUITestConstants.presetFixedClockMs,
                lastInteractedAt: AppUITestConstants.presetFixedClockMs,
                payload: .sandbox(sandboxMeta)
            )
            let archivedWidget = WidgetInstance(
                id: "w-archived-export-01",
                title: "归档旧卡",
                source: .auto,
                status: .archived,
                locked: false,
                sizeHint: .small,
                grid: GridRect(x: 8, y: 0, w: 3, h: 2),
                priorityScore: 0.4,
                userPrompt: nil,
                capabilities: WidgetCapabilities(subscriptions: [], actions: [], storage: false),
                state: [:],
                version: 1,
                createdAt: AppUITestConstants.presetFixedClockMs,
                updatedAt: AppUITestConstants.presetFixedClockMs,
                lastInteractedAt: AppUITestConstants.presetFixedClockMs,
                payload: .schema(.quickNote(QuickNoteConfig(placeholder: "Archived", monospace: false, copyable: false)))
            )
            _ = try service.upsertGeneratedWidget(noteWidget, isNew: true)
            _ = try service.upsertGeneratedWidget(sandboxWidget, isNew: true)
            _ = try service.upsertGeneratedWidget(archivedWidget, isNew: true)
            return PresetCoordinator(
                stateService: service,
                libraryStore: LocalPresetLibraryStore(directoryURL: tempDir.appendingPathComponent("Presets", isDirectory: true)),
                clock: PresetFixedClock(timestampMs: AppUITestConstants.presetFixedClockMs),
                appVersionProvider: { AppUITestConstants.covPresetVersion }
            )
        }
    }
}

/// 包装渲染 PresetExportSheetView 的成功横幅、失败横幅与开启私有数据扫描态选项分区的测试宿主视图。
private struct ExportBannerProbeView: View {
    let coordinator: PresetCoordinator
    let theme: ThemeState
    let sampleFileURL: URL

    /// 纵向组合导出成功横幅、失败横幅与隐私告警开启状态的选项区。
    var body: some View {
        let baseSheet = PresetExportSheetView(
            coordinator: coordinator,
            themeBox: PresetThemeBox(theme: theme),
            session: PresetSheetSessionState(),
            preselectedWidgetIds: nil,
            defaultName: AppUITestConstants.covPresetCustomName,
            onDismiss: {}
        )
        VStack(alignment: .leading, spacing: 12) {
            baseSheet.exportSuccessBanner(fileURL: sampleFileURL)
            baseSheet.errorBanner(message: AppUITestConstants.covPresetErrorMessage)
            baseSheet.privacyPromiseBanner
            baseSheet.metadataSection
            baseSheet.widgetSelectionSection
            baseSheet.optionsSection
        }
        .padding(12)
    }
}
