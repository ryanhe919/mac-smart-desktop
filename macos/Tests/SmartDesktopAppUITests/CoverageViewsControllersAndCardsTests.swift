// 覆盖 OnboardingWindowController、SystemPermissionService、AIMemoryCardView 与 AppearanceWallpaperCard。
import AppKit
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import SwiftUI
import Testing
@testable import SmartDesktopApp

/// 为 CoverageViewsRoot 扩展引导向导窗口控制器、系统权限服务及记忆壁纸卡片测试套件。
extension CoverageViewsRoot {
    /// 验证引导向导窗口控制器全生命周期、系统权限服务非弹窗路径以及 AI 记忆与壁纸卡片视图。
    @Suite(.serialized)
    @MainActor
    struct ControllersAndCardsTests {
        /// 验证 OnboardingViewModel 全部步骤导航、目录增删去重、编辑器和感知开关、连通性测试与 OnboardingWindowController 生命周期。
        @Test
        func onboardingViewModelAndWindowControllerCompleteFullLifecycle() async {
            _ = NSApplication.shared
            CoverageViewsRenderSupport.preventAutomaticTermination()
            let permMock = MockSystemPermissionService(baseStates: MockSystemPermissionService.allGrantedStates())
            let defaultOnboardingVM = OnboardingViewModel(
                preferences: UserPreferences(workspaceRoots: []),
                permissionService: permMock
            )
            #expect(defaultOnboardingVM.currentStep == .workspace)
            defaultOnboardingVM.runConnectionTests()
            defaultOnboardingVM.runConnectionTests()
            _ = await CoverageViewsRenderSupport.waitUntil { !defaultOnboardingVM.isCheckingHealth }

            let initialPrefs = UserPreferences(workspaceRoots: [AppUITestConstants.settingsWorkspaceOne])
            let controller = OnboardingWindowController(preferences: initialPrefs, permissionService: permMock)
            let vm = controller.viewModel

            var completedPrefs: UserPreferences?
            var testConnCount = 0
            controller.onCompleteOnboarding = { completedPrefs = $0 }
            controller.onTestConnections = {
                testConnCount += 1
                return [ProviderHealth(id: "local", displayName: "Ollama", status: .ready, detail: "ok")]
            }

            vm.goBack()
            #expect(vm.currentStep == .workspace)
            vm.addWorkspacePaths([
                AppUITestConstants.covWorkspaceExtraPath,
                AppUITestConstants.covWorkspaceExtraPath,
                "",
            ])
            #expect(vm.preferences.workspaceRoots.contains(AppUITestConstants.covWorkspaceExtraPath))
            vm.removeWorkspacePath(AppUITestConstants.covWorkspaceExtraPath)
            #expect(!vm.preferences.workspaceRoots.contains(AppUITestConstants.covWorkspaceExtraPath))

            vm.setPreferredEditorTag(AppUITestConstants.settingsEditorCursorTag)
            #expect(vm.preferences.preferredEditorId == AppUITestConstants.settingsEditorCursorTag)
            vm.setPreferredEditorTag("")
            #expect(vm.preferences.preferredEditorId == nil)

            vm.setCollectorFlag(\.enableChrome, enabled: true)
            #expect(vm.preferences.enableChrome == true)

            vm.goNext()
            #expect(vm.currentStep == .ai)
            let healthLoaded = await CoverageViewsRenderSupport.waitUntil {
                !vm.isCheckingHealth && vm.providerHealths.count == 1
            }
            #expect(healthLoaded)
            #expect(testConnCount == 1)

            vm.goNext()
            #expect(vm.currentStep == .privacy)
            vm.goNext()
            #expect(vm.currentStep == .privacy)
            vm.goBack()
            #expect(vm.currentStep == .ai)

            let existingWindows = Set(NSApplication.shared.windows.map(ObjectIdentifier.init))
            controller.showWindow(preferences: initialPrefs)
            controller.showWindow()
            let onboardingWin = NSApplication.shared.windows.first {
                !existingWindows.contains(ObjectIdentifier($0)) && $0.title == AppConstants.onboardingWindowTitle
            }
            onboardingWin?.animationBehavior = .none
            defer {
                controller.closeWindow()
                if let onboardingWin {
                    CoverageViewsRenderSupport.teardownOffscreenWindow(onboardingWin)
                }
            }
            #expect(onboardingWin != nil)
            #expect(vm.currentStep == .workspace)

            vm.completeOnboarding()
            #expect(completedPrefs?.hasCompletedOnboarding == true)
            #expect(onboardingWin?.isVisible == false)
        }

        /// 验证 SystemPermissionService 零弹窗被动探测、受保护目录读写与拒权映射、自动化请求与默认工具方法。
        @Test
        func systemPermissionServiceCoversPassiveSnapshotFolderAndAutomationPaths() async throws {
            let tempHome = try CoverageViewsRenderSupport.makeTempDirectory()
            defer {
                let desktopURL = tempHome.appendingPathComponent("Desktop", isDirectory: true)
                try? FileManager.default.setAttributes(
                    [.posixPermissions: AppUITestConstants.covFolderPermWritableMode],
                    ofItemAtPath: desktopURL.path
                )
                try? FileManager.default.removeItem(at: tempHome)
            }

            let downloadsURL = tempHome.appendingPathComponent("Downloads", isDirectory: true)
            let desktopURL = tempHome.appendingPathComponent("Desktop", isDirectory: true)
            try FileManager.default.createDirectory(at: downloadsURL, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: desktopURL, withIntermediateDirectories: true)
            try FileManager.default.setAttributes(
                [.posixPermissions: AppUITestConstants.covFolderPermDeniedMode],
                ofItemAtPath: desktopURL.path
            )

            let recorder = AutomationProbeRecorder(
                runningBundleIds: [PermissionConstants.bundleIds.finder],
                launchResult: true,
                passiveResponses: [.granted, .targetNotRunning],
                passiveFallback: .granted,
                activeResponse: .granted
            )
            let service = SystemPermissionService(homeDirectoryPath: tempHome.path, automationIO: recorder.makeIO())

            let snapshot = service.refreshSnapshot(probedFolderStates: [.folderDownloads: .granted])
            #expect(snapshot.state(for: .automationFinder) == .granted)
            #expect(snapshot.state(for: .automationITerm2) == .targetNotRunning)

            let satisfiedResult = await service.requestPermission(.folderDownloads, currentState: .granted)
            #expect(satisfiedResult == .granted)
            let downloadsResult = await service.requestPermission(.folderDownloads, currentState: .notDetermined)
            #expect(downloadsResult == .granted)
            let deniedResult = await service.requestPermission(.folderDesktop, currentState: .notDetermined)
            #expect(deniedResult == .denied)
            let missingResult = await service.requestPermission(.folderDocuments, currentState: .notDetermined)
            #expect(missingResult == .notDetermined)

            let alreadyGrantedAuto = await service.requestPermission(.automationFinder, currentState: .granted)
            #expect(alreadyGrantedAuto == .granted)
            let activeAuto = await service.requestPermission(.automationFinder, currentState: .notDetermined)
            #expect(activeAuto == .granted)

            let missingRecorder = AutomationProbeRecorder(resolvedAppURL: nil)
            let missingService = SystemPermissionService(homeDirectoryPath: tempHome.path, automationIO: missingRecorder.makeIO())
            let notInstalledAuto = await missingService.requestPermission(.automationITerm2, currentState: .notDetermined)
            #expect(notInstalledAuto == .notInstalled)

            let sentinelURL = tempHome.appendingPathComponent(AppUITestConstants.covFDASentinelRelPath)
            try FileManager.default.createDirectory(at: sentinelURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("sentinel".utf8).write(to: sentinelURL)
            let fdaSnapshot = service.refreshSnapshot(probedFolderStates: [:])
            #expect(fdaSnapshot.state(for: .fullDiskAccess) == .granted)
            #expect(fdaSnapshot.state(for: .folderDownloads) == .coveredByFullDiskAccess)

            #expect(SystemPermissionService.defaultIsAppRunning(bundleId: AppUITestConstants.covFakeBundleIdMissing) == false)
            #expect(
                SystemPermissionService.defaultResolveAppURL(
                    for: .automationITerm2,
                    bundleId: AppUITestConstants.covFakeBundleIdMissing
                ) == nil
            )
            #expect(
                SystemPermissionService.defaultResolveAppURL(
                    for: .automationSystemEvents,
                    bundleId: AppUITestConstants.covFakeBundleIdMissing
                )?.path == PermissionConstants.systemEventsAppPath
            )
            await SystemPermissionService.defaultPollSleepNanoseconds(AppUITestConstants.covShortSleepNs)
            let aeState = SystemPermissionService.determineAutomationStatus(
                bundleId: AppUITestConstants.covFakeBundleIdMissing,
                askUserIfNeeded: false
            )
            #expect(aeState == .targetNotRunning || aeState == .notDetermined)
        }

        /// 验证 AIMemoryCardView 与 AppearanceWallpaperCard 在空态、多条记录、恢复中及反馈提示态下完整渲染。
        @Test
        func aiMemoryCardAndAppearanceWallpaperCardRenderAllStates() async {
            let emptyVM = CoverageViewsRenderSupport.makeSettingsViewModel(isDark: false, reducedTransparency: true)
            emptyVM.userMemories = []
            emptyVM.userMemoryNotice = nil
            emptyVM.canRestorePreviousWallpaper = false
            emptyVM.wallpaperNotice = nil
            CoverageViewsRenderSupport.renderOffscreen(
                VStack(spacing: 12) {
                    AIMemoryCardView(viewModel: emptyVM)
                    AppearanceWallpaperCard(viewModel: emptyVM)
                },
                isDark: false,
                reducedTransparency: true
            )

            let richVM = CoverageViewsRenderSupport.makeSettingsViewModel(isDark: true, reducedTransparency: false)
            let memories = [
                UserMemoryItem(
                    key: AppUITestConstants.covMemoryKeyOne,
                    value: AppUITestConstants.covMemoryValOne,
                    updatedAt: AppUITestConstants.covPresetUpdatedAtMs
                ),
                UserMemoryItem(
                    key: AppUITestConstants.covMemoryKeyTwo,
                    value: AppUITestConstants.covMemoryValTwo,
                    updatedAt: AppUITestConstants.covPresetUpdatedAtMs
                ),
            ]
            richVM.userMemories = memories
            richVM.onFetchUserMemories = { memories }
            richVM.userMemoryNotice = AppUITestConstants.covMemoryNoticeText
            richVM.canRestorePreviousWallpaper = false
            richVM.wallpaperNotice = AppUITestConstants.covWallpaperNoticeText
            var deletedKeys: [String] = []
            var clearedAll = false
            var restoredWallpaperCount = 0
            richVM.onDeleteUserMemory = { key in
                deletedKeys.append(key)
                return []
            }
            richVM.onClearUserMemories = {
                clearedAll = true
                return []
            }
            richVM.onRestorePreviousWallpaper = {
                restoredWallpaperCount += 1
                return true
            }
            CoverageViewsRenderSupport.renderOffscreen(
                VStack(spacing: 12) {
                    AIMemoryCardView(viewModel: richVM)
                    AppearanceWallpaperCard(viewModel: richVM)
                },
                isDark: true,
                reducedTransparency: false,
                size: NSSize(width: AppUITestConstants.covViewRenderWidth, height: 760)
            ) { window, hostView in
                let controlsBottomUp = CoverageViewsRenderSupport.collectInteractiveViews(in: hostView)
                    .sorted { $0.convert($0.bounds, to: nil).midY < $1.convert($1.bounds, to: nil).midY }
                for ctrl in controlsBottomUp {
                    CoverageViewsRenderSupport.clickView(ctrl, in: window)
                }
            }
            #expect(clearedAll || !deletedKeys.isEmpty)

            richVM.canRestorePreviousWallpaper = true
            richVM.isRestoringWallpaper = false
            CoverageViewsRenderSupport.renderOffscreen(
                AppearanceWallpaperCard(viewModel: richVM),
                isDark: true,
                size: NSSize(width: AppUITestConstants.covViewRenderWidth, height: 420)
            ) { window, hostView in
                _ = CoverageViewsRenderSupport.clickInteractiveControls(in: hostView, window: window)
            }
            let wallpaperRestored = await CoverageViewsRenderSupport.waitUntil {
                restoredWallpaperCount >= 1 || !richVM.isRestoringWallpaper
            }
            #expect(wallpaperRestored)

            richVM.isRestoringWallpaper = true
            richVM.wallpaperNotice = nil
            CoverageViewsRenderSupport.renderOffscreen(
                AppearanceWallpaperCard(viewModel: richVM),
                isDark: false,
                reducedTransparency: true
            )
        }
    }
}
