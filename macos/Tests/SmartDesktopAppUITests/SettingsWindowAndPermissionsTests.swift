// 覆盖原生设置窗口配置、六分页视图模型闭环、系统权限状态机及零弹窗隔离的确定性测试。
import AppKit
import Foundation
import SmartDesktopCore
import SwiftUI
import Testing
@testable import SmartDesktopApp

/// 覆盖系统权限模型状态机、零弹窗检测隔离、六分页闭环、窗口配置与权限描述的测试套件。
@Suite(.serialized)
@MainActor
struct SettingsWindowAndPermissionsTests {
    /// 验证未安装项排除计数、完全磁盘访问自动覆盖目录及关键缺失判定规则。
    @Test
    func permissionSnapshotCountsCoverageAndCriticalMissing() throws {
        let partial = SystemPermissionSnapshot(states: [
            .accessibility: .granted, .screenRecording: .notDetermined,
            .automationITerm2: .notInstalled, .automationChrome: .notInstalled,
            .automationFinder: .granted, .automationSystemEvents: .targetNotRunning,
            .fullDiskAccess: .granted, .folderDownloads: .coveredByFullDiskAccess,
            .folderDesktop: .coveredByFullDiskAccess, .folderDocuments: .coveredByFullDiskAccess,
        ])
        #expect(partial.totalCount == AppUITestConstants.permTotalWithTwoMissing)
        #expect(partial.grantedCount == 6)
        #expect(partial.pendingBadgeCount == 2)
        #expect(partial.hasCriticalMissing == false)

        #expect(SystemPermissionSnapshot(states: [.accessibility: .notDetermined]).hasCriticalMissing == true)
        #expect(
            SystemPermissionSnapshot(states: [.accessibility: .granted, .automationChrome: .denied])
                .hasCriticalMissing == true
        )

        verifySnapshotModelDerivesFullDiskCoverage()
        try verifyFullDiskAccessOverridesFoldersPassively()
    }

    /// 验证一键引导顺位严格遵循核心、磁盘、运行中联动、未运行联动到录屏并在覆盖目录后收束为空。
    @Test
    func permissionSnapshotGuidedOrderAndAutomationGate() {
        var states = Dictionary(
            uniqueKeysWithValues: SystemPermissionID.allCases.map { ($0, SystemPermissionState.notDetermined) }
        )
        states[.automationITerm2] = .notInstalled
        states[.automationChrome] = .targetNotRunning
        states[.automationFinder] = .denied
        states[.automationSystemEvents] = .notDetermined

        let expectedSteps: [SystemPermissionID] = [
            .accessibility, .fullDiskAccess, .automationFinder, .automationSystemEvents,
            .automationChrome, .screenRecording,
        ]
        for expectedNext in expectedSteps {
            #expect(SystemPermissionSnapshot(states: states).nextGuidedPermissionId == expectedNext)
            states[expectedNext] = .granted
        }
        #expect(SystemPermissionSnapshot(states: states).nextGuidedPermissionId == nil)

        verifyUngrantedAutomationFlagMatrix()
    }

    /// 验证初始化与静默刷新零弹窗请求，且主动请求、分步引导与设置跳转准确派发更新状态。
    @Test
    func settingsViewModelIsolatesPassiveRefreshFromExplicitRequests() async throws {
        let mock = makePartialPermissionMock()
        let viewModel = SettingsViewModel(
            theme: .defaultDark,
            windowMode: .desktop,
            permissionService: mock,
            homeDirectoryPath: AppUITestConstants.settingsFakeHomePath
        )

        #expect(mock.recordedRefreshes().count == 1)
        #expect(mock.recordedRequests().isEmpty)
        #expect(mock.recordedSettingsOpens().isEmpty)

        viewModel.refreshPermissions()
        #expect(mock.recordedRefreshes().count == 2)
        #expect(mock.recordedRequests().isEmpty)

        viewModel.openPermissionSettings(for: .fullDiskAccess)
        #expect(mock.recordedSettingsOpens() == [.fullDiskAccess])
        #expect(mock.recordedRequests().isEmpty)

        try await verifyGuidedStepAndFolderProbeState(viewModel: viewModel, mock: mock)
    }

    /// 验证六大分页分组、键盘上下导航边界、偏好提交、诊断复制与主动刷新业务闭环。
    @Test
    func settingsViewModelDrivesSixTabsPreferencesAndDiagnosticsCallbacks() {
        let mock = MockSystemPermissionService(baseStates: MockSystemPermissionService.allGrantedStates())
        let viewModel = SettingsViewModel(
            theme: .defaultDark,
            windowMode: .desktop,
            permissionService: mock,
            homeDirectoryPath: AppUITestConstants.settingsFakeHomePath
        )

        verifyTabMetadataAndKeyboardBounds(viewModel: viewModel)
        verifyWorkspaceAndPreferenceMutations(viewModel: viewModel)
        verifyDiagnosticsCopyAndRefreshCallbacks(viewModel: viewModel)
    }

    /// 验证设置窗口控制器原生窗口尺寸样式配置与全部六分页和三步引导视图无崩溃渲染。
    @Test
    func settingsWindowControllerConfiguresNativeWindowAndHostsAllViews() throws {
        _ = NSApplication.shared
        NSWindow.removeFrame(usingName: AppConstants.settingsWindowAutosaveName)
        let mock = MockSystemPermissionService(baseStates: MockSystemPermissionService.allGrantedStates())
        let controller = SettingsWindowController(
            theme: .defaultDark,
            windowMode: .desktop,
            preferences: UserPreferences(workspaceRoots: [AppUITestConstants.settingsWorkspaceOne]),
            hasGeminiAPIKey: true,
            permissionService: mock
        )
        let existingWindows = Set(NSApplication.shared.windows.map(ObjectIdentifier.init))
        controller.showWindow()
        let window = try #require(
            NSApplication.shared.windows.first {
                !existingWindows.contains(ObjectIdentifier($0))
                    && $0.title == AppConstants.settingsWindowTitle
            }
        )
        window.animationBehavior = .none
        defer {
            controller.teardown()
            CoverageViewsRenderSupport.teardownOffscreenWindow(window)
        }

        assertSettingsWindowGeometryAndStyle(window)
        #expect(mock.recordedRequests().isEmpty)
        verifyAllSettingsTabsAndOnboardingLayout(viewModel: controller.viewModel)
    }

    /// 验证原生应用 Info.plist 包含全部五项必需且非空的隐私权限用途描述文案。
    @Test
    func infoPlistContainsAllRequiredPermissionUsageDescriptions() throws {
        var current = URL(fileURLWithPath: #filePath)
        for _ in 0 ..< AppUITestConstants.repoRootParentDepth {
            current = current.deletingLastPathComponent()
        }
        let plistURL = current.appendingPathComponent(AppUITestConstants.infoPlistRelativePath)
        let parsed = try PropertyListSerialization.propertyList(from: Data(contentsOf: plistURL), format: nil)
        let dict = try #require(parsed as? [String: Any])
        let requiredKeys = [
            AppUITestConstants.appleEventsUsageDescriptionKey,
            AppUITestConstants.downloadsFolderUsageKey,
            AppUITestConstants.desktopFolderUsageKey,
            AppUITestConstants.documentsFolderUsageKey,
            AppUITestConstants.screenCaptureUsageKey,
        ]
        for key in requiredKeys {
            let value = try #require(dict[key] as? String)
            #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    /// 构造包含部分未授权与目录待探测状态的权限隔离测试桩。
    private func makePartialPermissionMock() -> MockSystemPermissionService {
        MockSystemPermissionService(
            baseStates: [
                .accessibility: .notDetermined, .screenRecording: .granted,
                .automationITerm2: .notInstalled, .automationChrome: .granted,
                .automationFinder: .granted, .automationSystemEvents: .granted,
                .fullDiskAccess: .notDetermined, .folderDownloads: .notDetermined,
                .folderDesktop: .granted, .folderDocuments: .granted,
            ],
            requestResults: [
                .accessibility: .granted,
                .fullDiskAccess: .notDetermined,
                .folderDownloads: .granted,
            ]
        )
    }

    /// 验证直接构造快照时模型层自动派生完全磁盘访问目录覆盖且关键缺失与引导顺位自洽。
    private func verifySnapshotModelDerivesFullDiskCoverage() {
        let snapshot = SystemPermissionSnapshot(states: [
            .accessibility: .granted, .screenRecording: .granted,
            .automationITerm2: .granted, .automationChrome: .granted,
            .automationFinder: .granted, .automationSystemEvents: .granted,
            .fullDiskAccess: .granted, .folderDownloads: .denied, .folderDesktop: .notDetermined,
        ])
        #expect(snapshot.state(for: .folderDownloads) == .coveredByFullDiskAccess)
        #expect(snapshot.state(for: .folderDesktop) == .coveredByFullDiskAccess)
        #expect(snapshot.state(for: .folderDocuments) == .coveredByFullDiskAccess)
        #expect(snapshot.grantedCount == AppUITestConstants.permTotalAllInstalled)
        #expect(snapshot.pendingBadgeCount == 0)
        #expect(snapshot.hasCriticalMissing == false)
        #expect(snapshot.nextGuidedPermissionId == nil)
    }

    /// 使用临时哨兵主目录验证完全磁盘访问已授权时三大受保护目录自动覆写为已覆盖状态。
    private func verifyFullDiskAccessOverridesFoldersPassively() throws {
        let fm = FileManager.default
        let fakeHome = fm.temporaryDirectory.appendingPathComponent(
            "\(AppUITestConstants.permFDASentinelTempPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        defer { try? fm.removeItem(at: fakeHome) }
        let sentinelRelative = try #require(PermissionConstants.fdaUserSentinels.first)
        let sentinelURL = fakeHome.appendingPathComponent(sentinelRelative)
        try fm.createDirectory(at: sentinelURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try AppUITestConstants.permFDASentinelBody.write(to: sentinelURL, atomically: true, encoding: .utf8)

        let service = SystemPermissionService(
            homeDirectoryPath: fakeHome.path,
            automationIO: AutomationProbeRecorder().makeIO()
        )
        let snapshot = service.refreshSnapshot(
            probedFolderStates: [.folderDownloads: .denied, .folderDesktop: .notDetermined]
        )
        #expect(snapshot.state(for: .fullDiskAccess) == .granted)
        #expect(snapshot.state(for: .folderDownloads) == .coveredByFullDiskAccess)
        #expect(snapshot.state(for: .folderDesktop) == .coveredByFullDiskAccess)
        #expect(snapshot.state(for: .folderDocuments) == .coveredByFullDiskAccess)
    }

    /// 核验仅在用户显式启用对应联动开关且权限未授权时返回存在未授自动化权限。
    private func verifyUngrantedAutomationFlagMatrix() {
        let ungranted = SystemPermissionSnapshot(states: [
            .automationITerm2: .notDetermined,
            .automationChrome: .targetNotRunning,
        ])
        let bothOff = UserPreferences(workspaceRoots: [], enableITerm2: false, enableChrome: false)
        let onlyITerm = UserPreferences(workspaceRoots: [], enableITerm2: true, enableChrome: false)
        let onlyChrome = UserPreferences(workspaceRoots: [], enableITerm2: false, enableChrome: true)
        #expect(ungranted.hasUngrantedAutomation(for: bothOff) == false)
        #expect(ungranted.hasUngrantedAutomation(for: onlyITerm) == true)
        #expect(ungranted.hasUngrantedAutomation(for: onlyChrome) == true)

        let satisfied = SystemPermissionSnapshot(states: [
            .automationITerm2: .granted,
            .automationChrome: .notInstalled,
        ])
        let bothOn = UserPreferences(workspaceRoots: [], enableITerm2: true, enableChrome: true)
        #expect(satisfied.hasUngrantedAutomation(for: bothOn) == false)
    }

    /// 核验单步引导、受保护目录主动探测记录以及全部就绪后不重复请求的隔离行为。
    private func verifyGuidedStepAndFolderProbeState(
        viewModel: SettingsViewModel,
        mock: MockSystemPermissionService
    ) async throws {
        viewModel.runGuidedPermissionStep()
        await waitUntilPermissionIdle(viewModel)
        #expect(viewModel.permissionGuideNotice?.contains(SystemPermissionID.accessibility.title) == true)
        #expect(mock.recordedRequests().first?.0 == .accessibility)
        #expect(viewModel.permissions.state(for: .accessibility) == .granted)

        viewModel.requestPermission(.folderDownloads)
        await waitUntilPermissionIdle(viewModel)
        #expect(viewModel.probedFolderStates[.folderDownloads] == .granted)
        #expect(mock.recordedRefreshes().last?[.folderDownloads] == .granted)

        mock.setBaseStates(MockSystemPermissionService.allGrantedStates())
        viewModel.refreshPermissions()
        let requestCountBeforeDone = mock.recordedRequests().count
        viewModel.runGuidedPermissionStep()
        #expect(viewModel.permissionGuideNotice == PermissionConstants.hero.doneMsg)
        #expect(mock.recordedRequests().count == requestCountBeforeDone)
    }

    /// 核验八大分页主高级分组标记与键盘上下方向键越界钳制行为。
    private func verifyTabMetadataAndKeyboardBounds(viewModel: SettingsViewModel) {
        #expect(SettingsTab.allCases == [.general, .sensing, .permissions, .ai, .plugins, .appearance, .presets, .diagnostics])
        #expect(SettingsTab.allCases.count == AppUITestConstants.settingsTabCount)
        #expect(SettingsTab.primaryTabs.count == AppUITestConstants.settingsPrimaryTabCount)
        #expect(SettingsTab.advancedTabs == [.diagnostics])
        #expect(SettingsTab.advancedTabs.count == AppUITestConstants.settingsAdvancedTabCount)
        for tab in SettingsTab.allCases {
            #expect(tab.isAdvanced == (tab == .diagnostics))
            #expect(!tab.displayName.isEmpty)
            #expect(!tab.subtitle.isEmpty)
            #expect(!tab.sfSymbol.isEmpty)
        }

        viewModel.selectedTab = .general
        viewModel.selectAdjacentTab(offset: -1)
        #expect(viewModel.selectedTab == .general)
        for expected in SettingsTab.allCases.dropFirst() {
            viewModel.selectAdjacentTab(offset: 1)
            #expect(viewModel.selectedTab == expected)
        }
        viewModel.selectAdjacentTab(offset: 1)
        #expect(viewModel.selectedTab == .diagnostics)
        viewModel.selectAdjacentTab(offset: -1)
        #expect(viewModel.selectedTab == .presets)
    }

    /// 核验工作区去重增删、主目录缩写及编辑器热键采集器与 AI 路由偏好提交回调。
    private func verifyWorkspaceAndPreferenceMutations(viewModel: SettingsViewModel) {
        var committed: [UserPreferences] = []
        viewModel.onCommitPreferences = { committed.append($0) }

        #expect(
            viewModel.abbreviatedHomePath(AppUITestConstants.settingsFakeHomePath)
                == AppUITestConstants.settingsAbbrevHome
        )
        #expect(
            viewModel.abbreviatedHomePath(AppUITestConstants.settingsWorkspaceOne)
                == AppUITestConstants.settingsAbbrevWorkspaceOne
        )
        #expect(
            viewModel.abbreviatedHomePath(AppUITestConstants.settingsWorkspaceOutside)
                == AppUITestConstants.settingsWorkspaceOutside
        )

        viewModel.preferences.workspaceRoots = []
        viewModel.addWorkspacePaths([
            AppUITestConstants.settingsWorkspaceOne,
            AppUITestConstants.settingsWorkspaceDuplicate,
            AppUITestConstants.settingsWorkspaceTwo,
        ])
        #expect(viewModel.preferences.workspaceRoots == [
            AppUITestConstants.settingsWorkspaceOne,
            AppUITestConstants.settingsWorkspaceTwo,
        ])
        viewModel.removeWorkspacePath(AppUITestConstants.settingsWorkspaceTwo)
        #expect(viewModel.preferences.workspaceRoots == [AppUITestConstants.settingsWorkspaceOne])

        viewModel.setPreferredEditorTag(AppUITestConstants.settingsEditorCursorTag)
        #expect(viewModel.preferences.preferredEditorId == AppUITestConstants.settingsEditorCursorTag)
        viewModel.setPreferredEditorTag(AppConstants.settingsEditorAutoTag)
        #expect(viewModel.preferences.preferredEditorId == nil)

        viewModel.setHotKeyPreset(.commandShiftSpace)
        #expect(viewModel.preferences.hudHotKeyPreset == .commandShiftSpace)
        verifyCollectorAndAIMutations(viewModel: viewModel)
        #expect(committed.last == viewModel.preferences)
    }

    /// 核验六项本地采集器开关与 AI 路由偏好变更均同步更新状态并计入启用总数。
    private func verifyCollectorAndAIMutations(viewModel: SettingsViewModel) {
        let keyPaths: [WritableKeyPath<UserPreferences, Bool>] = [
            \.enableProjectGit, \.enableDevPorts, \.enableInbox,
            \.enableActiveApp, \.enableITerm2, \.enableChrome,
        ]
        for keyPath in keyPaths {
            viewModel.setCollectorFlag(keyPath, enabled: true)
        }
        #expect(viewModel.enabledCollectorCount == AppUITestConstants.settingsAllCollectorsCount)
        viewModel.setCollectorFlag(\.enableChrome, enabled: false)
        #expect(viewModel.enabledCollectorCount == AppUITestConstants.settingsAllCollectorsCount - 1)

        viewModel.updateAIPreferences { ai in
            ai.selectedProvider = .local
            ai.localModel = AppUITestConstants.settingsLocalModelSelected
        }
        #expect(viewModel.preferences.ai.selectedProvider == .local)
        #expect(viewModel.preferences.ai.localModel == AppUITestConstants.settingsLocalModelSelected)
    }

    /// 核验脱敏诊断摘要复制、信号立即刷新与外观立即刷新回调及视图状态更新。
    private func verifyDiagnosticsCopyAndRefreshCallbacks(viewModel: SettingsViewModel) {
        var copiedText: String?
        var signalRefreshCount = 0
        var appearanceRefreshCount = 0
        let sampleDiagnostics = DiagnosticsSnapshot(
            collectors: [
                CollectorHealthSnapshot(
                    collectorId: AppUITestConstants.settingsDiagSamples.colGit,
                    enabled: true,
                    status: .running,
                    lastRefreshMs: AppUITestConstants.permSnapshotTimestampMs,
                    itemCount: AppUITestConstants.settingsDiagCollectorItems
                ),
            ],
            bridgeMessages: [],
            llmRoutes: [],
            layoutDecisions: []
        )
        viewModel.onExportDiagnosticsSummary = { AppUITestConstants.settingsRedactedDiagSummary }
        viewModel.onCopyToClipboard = { copiedText = $0 }
        viewModel.onRefreshSignals = { signalRefreshCount += 1 }
        viewModel.onFetchDiagnostics = { sampleDiagnostics }
        viewModel.onRefreshAppearance = { appearanceRefreshCount += 1 }

        viewModel.copyRedactedDiagnosticsSummary()
        #expect(copiedText == AppUITestConstants.settingsRedactedDiagSummary)
        #expect(viewModel.isDiagnosticsCopied == true)
        #expect(viewModel.diagnosticsNotice == AppConstants.diagnosticsCopiedNotice)

        viewModel.refreshSignalsNow()
        #expect(signalRefreshCount == 1)
        #expect(viewModel.diagnostics == sampleDiagnostics)

        viewModel.refreshAppearanceNow()
        #expect(appearanceRefreshCount == 1)
    }

    /// 断言原生设置窗口满足默认尺寸、最小尺寸与全高透明标题栏样式契约。
    private func assertSettingsWindowGeometryAndStyle(_ window: NSWindow) {
        let expectedSize = NSSize(width: AppConstants.settingsWindowWidth, height: AppConstants.settingsWindowHeight)
        let expectedMinSize = NSSize(
            width: SettingsMetrics.windowMinSize.width,
            height: SettingsMetrics.windowMinSize.height
        )
        #expect(window.frame.size == expectedSize)
        #expect(window.minSize == expectedMinSize)
        #expect(window.styleMask.contains(.titled))
        #expect(window.styleMask.contains(.closable))
        #expect(window.styleMask.contains(.miniaturizable))
        #expect(window.styleMask.contains(.resizable))
        #expect(window.styleMask.contains(.fullSizeContentView))
        #expect(window.titleVisibility == .hidden)
        #expect(window.titlebarAppearsTransparent == true)
        #expect(window.isMovableByWindowBackground == true)
    }

    /// 在 NSHostingView 中依次承载全部六大设置分页与三步引导视图并验证布局稳定无崩溃。
    private func verifyAllSettingsTabsAndOnboardingLayout(viewModel: SettingsViewModel) {
        let hostSize = NSSize(width: AppConstants.settingsWindowWidth, height: AppConstants.settingsWindowHeight)
        for tab in SettingsTab.allCases {
            viewModel.selectedTab = tab
            let host = NSHostingView(rootView: SettingsRootView(viewModel: viewModel))
            host.frame = NSRect(origin: .zero, size: hostSize)
            host.layoutSubtreeIfNeeded()
            CoverageViewsRenderSupport.stopProgressIndicators(in: host)
            #expect(host.frame.width == AppConstants.settingsWindowWidth)
            #expect(host.frame.height == AppConstants.settingsWindowHeight)
        }

        let onboardingMock = MockSystemPermissionService(baseStates: MockSystemPermissionService.allGrantedStates())
        let onboardingVM = OnboardingViewModel(
            preferences: UserPreferences(workspaceRoots: [AppUITestConstants.settingsWorkspaceOne]),
            permissionService: onboardingMock
        )
        let onboardingSize = NSSize(width: AppConstants.onboardingWindowWidth, height: AppConstants.onboardingWindowHeight)
        for step in OnboardingStep.allCases {
            onboardingVM.currentStep = step
            let host = NSHostingView(rootView: OnboardingView(viewModel: onboardingVM))
            host.frame = NSRect(origin: .zero, size: onboardingSize)
            host.layoutSubtreeIfNeeded()
            CoverageViewsRenderSupport.stopProgressIndicators(in: host)
            #expect(host.frame.width == AppConstants.onboardingWindowWidth)
            #expect(host.frame.height == AppConstants.onboardingWindowHeight)
        }
    }

    /// 轮询等待异步单步权限请求完成并重置请求占位标识。
    private func waitUntilPermissionIdle(_ viewModel: SettingsViewModel) async {
        for _ in 0 ..< AppUITestConstants.settingsAsyncPollLimit where viewModel.requestingPermissionId != nil {
            try? await Task.sleep(nanoseconds: AppUITestConstants.settingsWindowZeroWaitNanos)
        }
    }
}
