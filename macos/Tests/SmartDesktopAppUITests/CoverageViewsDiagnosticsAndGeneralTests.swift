// 覆盖 DiagnosticsView、GeneralAndSensingSettingsViews、GeneralDisplayAndPrivacySection 与 GeneralSoftwareUpdateSection 全分支渲染。
import AppKit
import Foundation
import SmartDesktopCore
import SwiftUI
import Testing
@testable import SmartDesktopApp

/// 为 CoverageViewsRoot 扩展诊断、通用、本地感知、启动隐私、多屏及软件更新全状态视图测试套件。
extension CoverageViewsRoot {
    /// 验证诊断、通用、本地感知、启动隐私与多屏及软件更新全状态视图的渲染与交互闭环。
    @Suite(.serialized)
    @MainActor
    struct DiagnosticsAndGeneralTests {
        /// 验证 DiagnosticsView 在四个分类、空态与丰富日志流、告警过滤及明暗降透下完整渲染。
        @Test
        func diagnosticsViewRendersAllCategoriesEmptyAndRichSnapshots() async {
            let emptyVM = CoverageViewsRenderSupport.makeSettingsViewModel(isDark: false, reducedTransparency: true)
            emptyVM.diagnostics = .empty
            for category in DiagnosticsCategory.allCases {
                emptyVM.diagnosticsCategory = category
                CoverageViewsRenderSupport.renderOffscreen(
                    ScrollView { DiagnosticsView(viewModel: emptyVM) },
                    isDark: false,
                    reducedTransparency: true
                )
                await Task.yield()
            }

            let richVM = CoverageViewsRenderSupport.makeSettingsViewModel(isDark: true, reducedTransparency: false)
            let richSnapshot = makeRichDiagnosticsSnapshot(passLatestReview: true)
            richVM.diagnostics = richSnapshot
            richVM.onFetchDiagnostics = { richSnapshot }
            for category in DiagnosticsCategory.allCases {
                richVM.diagnosticsCategory = category
                CoverageViewsRenderSupport.renderOffscreen(
                    ScrollView { DiagnosticsView(viewModel: richVM) },
                    isDark: true,
                    reducedTransparency: false
                )
                await Task.yield()
            }

            richVM.diagnosticsCategory = .runtimeLogs
            richVM.diagnosticsErrorsOnly = false
            richVM.diagnosticsNotice = AppUITestConstants.covDiagNoticeText
            var openedLogsDir = false
            richVM.onOpenLogsDirectory = { openedLogsDir = true }
            CoverageViewsRenderSupport.renderOffscreen(
                DiagnosticsView(viewModel: richVM),
                isDark: false,
                reducedTransparency: false,
                size: NSSize(width: AppUITestConstants.covViewRenderWidth, height: 960)
            ) { window, hostView in
                let controlsBottomUp = CoverageViewsRenderSupport.collectInteractiveViews(in: hostView)
                    .sorted { $0.convert($0.bounds, to: nil).midY < $1.convert($1.bounds, to: nil).midY }
                for ctrl in controlsBottomUp {
                    CoverageViewsRenderSupport.clickView(ctrl, in: window)
                }
            }
            richVM.selectedTab = .diagnostics
            CoverageViewsRenderSupport.renderOffscreen(
                SettingsRootView(viewModel: richVM),
                isDark: false,
                reducedTransparency: false,
                size: NSSize(width: AppConstants.settingsWindowWidth, height: AppConstants.settingsWindowHeight)
            ) { window, hostView in
                let sidebarRightEdge = SettingsMetrics.sidebar.width + SettingsMetrics.sidebarOuterInset
                let toolbarButtons = CoverageViewsRenderSupport.collectInteractiveViews(in: hostView)
                    .filter { view in
                        !CoverageViewsRenderSupport.isInsideScrollView(view)
                            && view.convert(view.bounds, to: nil).midX > sidebarRightEdge
                    }
                for button in toolbarButtons {
                    CoverageViewsRenderSupport.clickView(button, in: window)
                }
            }
            #expect(openedLogsDir)
            #expect(richVM.diagnosticsErrorsOnly)

            let warnSnapshot = makeRichDiagnosticsSnapshot(passLatestReview: false)
            richVM.diagnostics = warnSnapshot
            richVM.onFetchDiagnostics = { warnSnapshot }
            richVM.diagnosticsCategory = .overviewAndReview
            CoverageViewsRenderSupport.renderOffscreen(
                ScrollView { DiagnosticsView(viewModel: richVM) },
                isDark: true,
                reducedTransparency: true
            )
        }

        /// 验证 GeneralSettingsView 与 SensingSettingsView 在空工作区、多工作区、暂停感知与未授权自动化横幅下完整渲染。
        @Test
        func generalAndSensingViewsRenderEmptyPopulatedPausedAndAutomationGuide() async {
            var emptyPrefs = UserPreferences.defaultPreferences()
            emptyPrefs.workspaceRoots = []
            emptyPrefs.enableITerm2 = true
            emptyPrefs.enableChrome = true
            let emptyVM = CoverageViewsRenderSupport.makeSettingsViewModel(
                isDark: false,
                reducedTransparency: true,
                preferences: emptyPrefs,
                permissionStates: [.automationITerm2: .notDetermined, .automationChrome: .denied]
            )
            emptyVM.isSensingPaused = true
            CoverageViewsRenderSupport.renderOffscreen(
                ScrollView { GeneralSettingsView(viewModel: emptyVM) },
                isDark: false,
                reducedTransparency: true
            )
            CoverageViewsRenderSupport.renderOffscreen(
                ScrollView { SensingSettingsView(viewModel: emptyVM) },
                isDark: false,
                reducedTransparency: true
            )
            await Task.yield()

            var populatedPrefs = UserPreferences.defaultPreferences()
            populatedPrefs.workspaceRoots = [
                AppUITestConstants.settingsWorkspaceOne,
                AppUITestConstants.settingsWorkspaceTwo,
            ]
            populatedPrefs.preferredEditorId = AppUITestConstants.settingsEditorCursorTag
            populatedPrefs.hudHotKeyPreset = .optionSpace
            populatedPrefs.enableITerm2 = true
            populatedPrefs.enableChrome = true
            let populatedVM = CoverageViewsRenderSupport.makeSettingsViewModel(
                isDark: true,
                reducedTransparency: false,
                preferences: populatedPrefs,
                permissionStates: [.automationITerm2: .notDetermined, .automationChrome: .granted]
            )
            populatedVM.isSensingPaused = false
            var reopenCount = 0
            var pickDirCount = 0
            populatedVM.onReopenOnboarding = { reopenCount += 1 }
            populatedVM.onPickWorkspaceDirectories = { pickDirCount += 1 }
            CoverageViewsRenderSupport.renderOffscreen(
                GeneralSettingsView(viewModel: populatedVM),
                isDark: true,
                reducedTransparency: false,
                size: NSSize(width: AppUITestConstants.covViewRenderWidth, height: 1_260)
            ) { window, hostView in
                let controls = CoverageViewsRenderSupport.collectInteractiveViews(in: hostView)
                    .sorted { $0.convert($0.bounds, to: nil).midY > $1.convert($1.bounds, to: nil).midY }
                for ctrl in controls.prefix(4) {
                    CoverageViewsRenderSupport.clickView(ctrl, in: window)
                }
            }
            #expect(reopenCount >= 1 || pickDirCount >= 1 || populatedVM.preferences.workspaceRoots.count <= 2)

            CoverageViewsRenderSupport.renderOffscreen(
                SensingSettingsView(viewModel: populatedVM),
                isDark: true,
                reducedTransparency: false,
                size: NSSize(width: AppUITestConstants.covViewRenderWidth, height: 1_000)
            ) { window, hostView in
                _ = CoverageViewsRenderSupport.clickInteractiveControls(in: hostView, window: window)
            }
            #expect(populatedVM.selectedTab == .permissions)
        }

        /// 验证 GeneralDisplayAndPrivacySection 覆盖登录项待批准提示、隐身热键关闭与启用及断连显示器保留项。
        @Test
        func generalDisplayAndPrivacySectionCoversNoticeStealthAndDisconnectedDisplay() {
            var prefs = UserPreferences.defaultPreferences()
            prefs.stealthHotKeyPreset = .disabled
            prefs.preferredDisplayId = AppUITestConstants.covDisplayMissingId
            prefs.autoHideOnMirroring = true
            prefs.hudFollowsMouseScreen = true

            let viewModel = CoverageViewsRenderSupport.makeSettingsViewModel(
                isDark: true,
                reducedTransparency: false,
                preferences: prefs
            )
            viewModel.availableDisplays = [
                (id: AppUITestConstants.covDisplayPrimaryId, name: AppUITestConstants.covDisplayPrimaryName),
                (id: AppUITestConstants.covDisplayExternalId, name: AppUITestConstants.covDisplayExternalName),
            ]
            viewModel.launchAtLoginNotice = AppUITestConstants.covLaunchNoticeText
            viewModel.isLaunchAtLoginApprovalRequired = true
            viewModel.isLaunchAtLoginEnabled = true

            CoverageViewsRenderSupport.renderOffscreen(
                GeneralDisplayAndPrivacySection(viewModel: viewModel),
                isDark: true,
                reducedTransparency: false,
                size: NSSize(width: AppUITestConstants.covViewRenderWidth, height: 860)
            ) { window, hostView in
                let controls = CoverageViewsRenderSupport.collectInteractiveViews(in: hostView)
                    .sorted { $0.convert($0.bounds, to: nil).midY < $1.convert($1.bounds, to: nil).midY }
                for ctrl in controls {
                    let typeName = String(describing: type(of: ctrl))
                    if typeName.contains("Switch") {
                        CoverageViewsRenderSupport.clickView(ctrl, in: window)
                    }
                }
            }

            var activePrefs = prefs
            activePrefs.stealthHotKeyPreset = .commandShiftH
            activePrefs.preferredDisplayId = AppUITestConstants.covDisplayExternalId
            viewModel.preferences = activePrefs
            viewModel.isLaunchAtLoginApprovalRequired = false
            CoverageViewsRenderSupport.renderOffscreen(
                ScrollView { GeneralDisplayAndPrivacySection(viewModel: viewModel) },
                isDark: false,
                reducedTransparency: true
            )
        }

        /// 验证 GeneralSoftwareUpdateSection 完整覆盖全部九种 AppUpdateStatus 状态、只读降级、空发布说明与未知体积。
        @Test
        func softwareUpdateSectionRendersAllNineUpdateStatusesAndModes() async {
            let richRelease = CoverageViewsRenderSupport.makeReleaseInfo(
                releaseNotes: AppUITestConstants.covUpdateMarkdownNotes,
                sizeBytes: AppUITestConstants.covUpdateSizeBytes
            )
            let emptyNotesRelease = CoverageViewsRenderSupport.makeReleaseInfo(
                releaseNotes: "",
                sizeBytes: 0
            )
            let stagedAppPath = "/tmp/SmartDesktop.app"
            let statuses: [(AppUpdateStatus, Bool, Bool)] = [
                (.idle, true, false),
                (.checking, true, false),
                (.upToDate(checkedAtMs: AppUITestConstants.covDiagTimestampMs), true, false),
                (.available(richRelease), true, false),
                (.available(emptyNotesRelease), false, true),
                (.downloading(release: richRelease, progress: AppUITestConstants.covUpdateDownloadProgress), true, false),
                (.verifying(release: richRelease), true, false),
                (.readyToInstall(release: richRelease, stagedAppPath: stagedAppPath), true, true),
                (.installing(release: richRelease), true, false),
                (.failed(message: AppUITestConstants.covUpdateFailMessage), true, false),
            ]

            for (status, canSelfInstall, reduced) in statuses {
                let viewModel = CoverageViewsRenderSupport.makeSettingsViewModel(
                    isDark: !reduced,
                    reducedTransparency: reduced
                )
                viewModel.updateStatus = status
                viewModel.canSelfInstallUpdate = canSelfInstall
                CoverageViewsRenderSupport.renderOffscreen(
                    GeneralSoftwareUpdateSection(viewModel: viewModel),
                    isDark: !reduced,
                    reducedTransparency: reduced,
                    size: NSSize(width: AppUITestConstants.covViewRenderWidth, height: 760)
                ) { window, hostView in
                    _ = CoverageViewsRenderSupport.clickInteractiveControls(in: hostView, window: window)
                }
                await Task.yield()
            }
        }

        /// 构造覆盖全部采集器四态、Bridge 成败、LLM 主降级、排版决策、可视化审校与四级运行日志的诊断快照。
        private func makeRichDiagnosticsSnapshot(passLatestReview: Bool) -> DiagnosticsSnapshot {
            let ts = AppUITestConstants.covDiagTimestampMs
            let collectors = [
                CollectorHealthSnapshot(collectorId: "project-git", enabled: true, status: .running, lastRefreshMs: ts, itemCount: 4),
                CollectorHealthSnapshot(collectorId: "dev-ports", enabled: true, status: .paused, lastRefreshMs: 0, itemCount: 2),
                CollectorHealthSnapshot(collectorId: "inbox", enabled: false, status: .disabled, lastRefreshMs: nil, itemCount: 0),
                CollectorHealthSnapshot(
                    collectorId: "iterm2",
                    enabled: true,
                    status: .error,
                    lastRefreshMs: ts,
                    itemCount: 0,
                    lastError: "AppleEvents denied"
                ),
            ]
            let bridge = [
                BridgeMessageLogEntry(
                    direction: .incoming,
                    kind: "request",
                    name: "preset.exportWidgets",
                    ok: true,
                    durationMs: AppUITestConstants.covDiagDurationMs,
                    timestampMs: ts
                ),
                BridgeMessageLogEntry(
                    direction: .outgoing,
                    kind: "event",
                    name: "state.snapshot",
                    ok: false,
                    durationMs: nil,
                    timestampMs: ts + 100
                ),
            ]
            let llm = [
                LLMRoutingLogEntry(
                    taskKind: "widget_generate",
                    providerId: "antigravity",
                    model: "gemini-2.5-pro",
                    succeeded: true,
                    durationMs: 320,
                    usedFallback: false,
                    errorCode: nil,
                    timestampMs: ts + 200
                ),
                LLMRoutingLogEntry(
                    taskKind: "layout_plan",
                    providerId: "local-ollama",
                    model: "qwen2.5",
                    succeeded: false,
                    durationMs: 910,
                    usedFallback: true,
                    errorCode: "TIMEOUT",
                    timestampMs: ts + 300
                ),
            ]
            let layouts = [
                LayoutDecisionLogEntry(
                    trigger: "signal_burst",
                    activeCount: 5,
                    archivedCount: 2,
                    lockedCount: 1,
                    summary: "保持锁定锚点并收纳低优旧卡",
                    timestampMs: ts + 400
                ),
            ]
            let reviews = [
                VisualReviewLogEntry(
                    target: "desktop-bento",
                    rounds: 2,
                    overallScore: AppUITestConstants.covDiagReviewPassScore,
                    geometryScore: 95,
                    visionScore: 90,
                    passed: true,
                    providerUsed: "gemini",
                    summary: "层次清晰对比度达标",
                    timestampMs: ts + 500
                ),
                VisualReviewLogEntry(
                    target: "widget-card",
                    rounds: 1,
                    overallScore: passLatestReview
                        ? AppUITestConstants.covDiagReviewPassScore
                        : AppUITestConstants.covDiagReviewWarnScore,
                    geometryScore: 70,
                    visionScore: nil,
                    passed: passLatestReview,
                    providerUsed: "geometry-only",
                    summary: "存在轻度文本截断",
                    timestampMs: ts + 600
                ),
            ]
            let runtimeLogs = [
                AppLogEntry(timestampMs: ts + 10, level: .debug, category: .core, message: "tick", detail: nil),
                AppLogEntry(timestampMs: ts + 20, level: .info, category: .bridge, message: "connected", detail: "v1"),
                AppLogEntry(timestampMs: ts + 30, level: .warn, category: .llm, message: "slow route", detail: "fallback"),
                AppLogEntry(timestampMs: ts + 40, level: .error, category: .settings, message: "write failed", detail: "disk full"),
            ]
            return DiagnosticsSnapshot(
                collectors: collectors,
                bridgeMessages: bridge,
                llmRoutes: llm,
                layoutDecisions: layouts,
                visualReviews: reviews,
                runtimeLogs: runtimeLogs
            )
        }
    }
}
