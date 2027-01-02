// 在显式配置预览导出环境变量时通过原生窗口离屏渲染六分页双外观及降透 2x PNG 截图。
import AppKit
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import SwiftUI
import Testing
@testable import SmartDesktopApp

/// 覆盖原生设置窗口全部六大分页暗亮双外观与降低透明度降级态离屏出图的预览导出套件。
@Suite(.serialized)
@MainActor
struct SettingsPreviewExportTests {
    /// 当环境变量 SD_EXPORT_SETTINGS_PREVIEWS 非空时导出十三张 2x 离屏渲染 PNG 预览图。
    @Test
    func exportSettingsWindowPreviewsWhenEnvConfigured() throws {
        let env = ProcessInfo.processInfo.environment
        guard let rawDir = env[AppUITestConstants.settingsPreviewEnvKey],
              !rawDir.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return
        }
        _ = NSApplication.shared
        let outputDir = URL(fileURLWithPath: rawDir, isDirectory: true)
        try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

        var exportedURLs: [URL] = []
        for (index, tab) in SettingsTab.allCases.enumerated() {
            let prefix = String(format: "%02d-%@", index + 1, tab.rawValue)
            let darkURL = outputDir.appendingPathComponent(
                "\(prefix)-\(AppUITestConstants.settingsPreviewDarkSuffix).\(AppUITestConstants.settingsPreviewPNGExt)"
            )
            let lightURL = outputDir.appendingPathComponent(
                "\(prefix)-\(AppUITestConstants.settingsPreviewLightSuffix).\(AppUITestConstants.settingsPreviewPNGExt)"
            )
            try renderPreview(tab: tab, isDark: true, reducedTransparency: false, destination: darkURL)
            try renderPreview(tab: tab, isDark: false, reducedTransparency: false, destination: lightURL)
            exportedURLs.append(darkURL)
            exportedURLs.append(lightURL)
        }

        let reducedURL = outputDir.appendingPathComponent(AppUITestConstants.settingsPreviewReducedTransFile)
        try renderPreview(tab: .permissions, isDark: false, reducedTransparency: true, destination: reducedURL)
        exportedURLs.append(reducedURL)
        try exportedURLs.append(contentsOf: exportFullHeightPreviews(to: outputDir))
        #expect(exportedURLs.count == AppUITestConstants.settingsPreviewExpectedCount)
    }

    /// 额外导出权限与 AI 长分页的加高全景截图以覆盖折叠下方的三步指引与模型胶囊。
    private func exportFullHeightPreviews(to outputDir: URL) throws -> [URL] {
        let fullSpecs: [(SettingsTab, Bool, String)] = [
            (.permissions, true, AppUITestConstants.settingsPreviewFullPermDarkFile),
            (.permissions, false, AppUITestConstants.settingsPreviewFullPermLightFile),
            (.ai, true, AppUITestConstants.settingsPreviewFullAIDarkFile),
            (.ai, false, AppUITestConstants.settingsPreviewFullAILightFile),
        ]
        var urls: [URL] = []
        for (tab, isDark, fileName) in fullSpecs {
            let url = outputDir.appendingPathComponent(fileName)
            try renderPreview(
                tab: tab,
                isDark: isDark,
                reducedTransparency: false,
                height: AppUITestConstants.settingsPreviewFullHeight,
                destination: url
            )
            urls.append(url)
        }
        return urls
    }

    /// 构造配置好暗亮外观与降透状态的离屏原生窗口并渲染写出单张 2x PNG 预览图。
    private func renderPreview(
        tab: SettingsTab,
        isDark: Bool,
        reducedTransparency: Bool,
        height: CGFloat = AppConstants.settingsWindowHeight,
        destination: URL
    ) throws {
        let viewModel = makeFixtureViewModel(tab: tab, isDark: isDark, reducedTransparency: reducedTransparency)
        let window = makeOffscreenSettingsWindow(viewModel: viewModel, isDark: isDark, height: height)
        defer {
            CoverageViewsRenderSupport.teardownOffscreenWindow(window)
        }
        window.orderFront(nil)
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(AppUITestConstants.settingsPreviewRunLoopSeconds))
        window.displayIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(AppUITestConstants.settingsPreviewRunLoopSeconds))

        let captureView = try #require(window.contentView?.superview ?? window.contentView)
        let pngData = try captureRetinaPNG(of: captureView)
        #expect(pngData.count > AppUITestConstants.settingsPreviewMinPNGBytes)
        let magic = Array(pngData.prefix(AppUITestConstants.offscreenPNGMagicHeader.count))
        #expect(magic == AppUITestConstants.offscreenPNGMagicHeader)
        try pngData.write(to: destination, options: .atomic)
    }

    /// 创建与 SettingsWindowController 样式完全一致的离屏原生设置宿主窗口。
    private func makeOffscreenSettingsWindow(
        viewModel: SettingsViewModel,
        isDark: Bool,
        height: CGFloat
    ) -> NSWindow {
        let rect = NSRect(
            x: AppUITestConstants.settingsPreviewOffscreenOrigin,
            y: AppUITestConstants.settingsPreviewOffscreenOrigin,
            width: AppConstants.settingsWindowWidth,
            height: height
        )
        let window = NSWindow(
            contentRect: rect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = AppConstants.settingsWindowTitle
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.animationBehavior = .none
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        let rootView = SettingsRootView(viewModel: viewModel).preferredColorScheme(isDark ? .dark : .light)
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.frame = NSRect(
            origin: .zero,
            size: NSSize(width: AppConstants.settingsWindowWidth, height: height)
        )
        window.contentView = hostingView
        return window
    }

    /// 将目标 AppKit 视图按 2x Retina 像素密度栅格化并编码为无损 PNG 数据。
    private func captureRetinaPNG(of view: NSView) throws -> Data {
        let bounds = view.bounds
        let scale = AppUITestConstants.settingsPreviewScale
        let pixelWidth = max(1, Int((bounds.width * scale).rounded()))
        let pixelHeight = max(1, Int((bounds.height * scale).rounded()))
        let bitmap = try #require(
            NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: pixelWidth,
                pixelsHigh: pixelHeight,
                bitsPerSample: AppConstants.bitsPerComponentRGBA,
                samplesPerPixel: AppConstants.bytesPerPixelRGBA,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: 0,
                bitsPerPixel: 0
            )
        )
        bitmap.size = bounds.size
        view.cacheDisplay(in: bounds, to: bitmap)
        return try #require(bitmap.representation(using: .png, properties: [:]))
    }

    /// 组装包含双工作区、五态权限、模型胶囊与审校诊断数据的确定性预览视图模型。
    private func makeFixtureViewModel(
        tab: SettingsTab,
        isDark: Bool,
        reducedTransparency: Bool
    ) -> SettingsViewModel {
        let theme = ThemeState(
            appearance: isDark ? .dark : .light,
            accentColor: AppUITestConstants.settingsPreviewAccentHex,
            wallpaperTone: isDark ? .dark : .light,
            wallpaperLuminance: isDark
                ? AppUITestConstants.settingsPreviewDarkLuminance
                : AppUITestConstants.settingsPreviewLightLuminance,
            reducedTransparency: reducedTransparency,
            reducedMotion: reducedTransparency
        )
        let diagnostics = makeFixtureDiagnostics()
        let viewModel = SettingsViewModel(
            theme: theme,
            windowMode: .desktop,
            isSensingPaused: false,
            preferences: makeFixturePreferences(),
            hasGeminiAPIKey: true,
            permissionService: MockSystemPermissionService(baseStates: fixturePermissionStates()),
            homeDirectoryPath: AppUITestConstants.settingsFakeHomePath
        )
        viewModel.selectedTab = tab
        viewModel.resolvedAntigravityPath = AppUITestConstants.settingsAntigravityPath
        viewModel.resolvedCodexPath = nil
        viewModel.availableLocalModels = AppUITestConstants.settingsLocalModelsFixture
        viewModel.providerHealths = makeFixtureProviderHealths()
        viewModel.diagnostics = diagnostics
        viewModel.onFetchDiagnostics = { diagnostics }
        return viewModel
    }

    /// 构造包含双工作区、光标编辑器、全感知开关与本地模型偏好的预览用户配置。
    private func makeFixturePreferences() -> UserPreferences {
        var aiPrefs = AIProviderPreferences.defaultPreferences
        aiPrefs.localModel = AppUITestConstants.settingsLocalModelSelected
        return UserPreferences(
            workspaceRoots: [
                AppUITestConstants.settingsWorkspaceOne,
                AppUITestConstants.settingsWorkspaceTwo,
            ],
            preferredEditorId: AppUITestConstants.settingsEditorCursorTag,
            enableProjectGit: true,
            enableDevPorts: true,
            enableInbox: true,
            enableActiveApp: true,
            enableITerm2: true,
            hudHotKeyPreset: .optionSpace,
            ai: aiPrefs,
            enableChrome: true,
            hasCompletedOnboarding: true
        )
    }

    /// 构造覆盖已授权、待授权、已拒绝与未运行状态的十项系统权限预览夹具。
    private func fixturePermissionStates() -> [SystemPermissionID: SystemPermissionState] {
        [
            .accessibility: .granted,
            .screenRecording: .notDetermined,
            .automationITerm2: .granted,
            .automationChrome: .denied,
            .automationFinder: .notDetermined,
            .automationSystemEvents: .targetNotRunning,
            .fullDiskAccess: .notDetermined,
            .folderDownloads: .granted,
            .folderDesktop: .notDetermined,
            .folderDocuments: .notDetermined,
        ]
    }

    /// 构造覆盖订阅 CLI、本地模型与云端 API 四通道的连通性预览夹具列表。
    private func makeFixtureProviderHealths() -> [ProviderHealth] {
        let p = AppUITestConstants.settingsDiagProviders
        return [
            ProviderHealth(
                id: p.agyId,
                displayName: p.agyName,
                status: .ready,
                detail: p.agyDetail,
                resolvedBinaryPath: AppUITestConstants.settingsAntigravityPath
            ),
            ProviderHealth(id: p.codexId, displayName: p.codexName, status: .unavailable, detail: p.codexDetail),
            ProviderHealth(id: p.localId, displayName: p.localName, status: .ready, detail: p.localDetail),
            ProviderHealth(id: p.cloudId, displayName: p.cloudName, status: .ready, detail: p.cloudDetail),
        ]
    }

    /// 构造包含在线采集器、通信、模型路由、排版与高分视觉审校的确定性诊断快照夹具。
    private func makeFixtureDiagnostics() -> DiagnosticsSnapshot {
        let s = AppUITestConstants.settingsDiagSamples
        let ts = AppUITestConstants.permSnapshotTimestampMs
        let bridge = BridgeMessageLogEntry(
            direction: .incoming, kind: s.bridgeKind, name: s.bridgeMethod,
            ok: true, durationMs: AppUITestConstants.settingsDiagBridgeDurationMs, timestampMs: ts
        )
        let llm = LLMRoutingLogEntry(
            taskKind: s.taskKind, providerId: AppUITestConstants.settingsDiagProviders.agyId,
            model: AppUITestConstants.settingsLocalModelSelected, succeeded: true,
            durationMs: AppUITestConstants.settingsDiagDurationMs, usedFallback: false, timestampMs: ts
        )
        let layout = LayoutDecisionLogEntry(
            trigger: s.trigger, activeCount: AppUITestConstants.settingsDiagActiveCount,
            archivedCount: AppUITestConstants.settingsDiagArchivedCount,
            lockedCount: AppUITestConstants.settingsDiagLockedCount, summary: s.layoutSummary, timestampMs: ts
        )
        let review = VisualReviewLogEntry(
            target: s.target, rounds: AppUITestConstants.settingsDiagReviewRounds,
            overallScore: AppUITestConstants.settingsDiagOverallScore,
            geometryScore: AppUITestConstants.settingsDiagGeometryScore,
            visionScore: AppUITestConstants.settingsDiagVisionScore, passed: true,
            providerUsed: AppUITestConstants.settingsDiagProviders.agyId, summary: s.reviewSummary, timestampMs: ts
        )
        return DiagnosticsSnapshot(
            collectors: makeFixtureCollectors(timestampMs: ts),
            bridgeMessages: [bridge], llmRoutes: [llm], layoutDecisions: [layout], visualReviews: [review]
        )
    }

    /// 构造六项本地采集器在线与暂停状态的诊断健康快照数组。
    private func makeFixtureCollectors(timestampMs: Int64) -> [CollectorHealthSnapshot] {
        let s = AppUITestConstants.settingsDiagSamples
        return [
            makeCollector(s.colGit, status: .running, ts: timestampMs),
            makeCollector(s.colPort, status: .running, ts: timestampMs),
            makeCollector(s.colInbox, status: .running, ts: timestampMs),
            makeCollector(s.colApp, status: .running, ts: timestampMs),
            makeCollector(s.colTerm, status: .running, ts: timestampMs),
            makeCollector(s.colChrome, status: .paused, ts: timestampMs),
        ]
    }

    /// 构造单条确定性本地采集器诊断健康快照记录。
    private func makeCollector(
        _ id: String,
        status: CollectorHealthStatus,
        ts: Int64
    ) -> CollectorHealthSnapshot {
        CollectorHealthSnapshot(
            collectorId: id,
            enabled: true,
            status: status,
            lastRefreshMs: ts,
            itemCount: AppUITestConstants.settingsDiagCollectorItems
        )
    }
}
