// 回归验证受保护目录拒绝复检恢复、首次引导增量合并与跳过以及应用更新分阶段失败、取消下载与跳过恢复。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopApp

/// 可动态切换受保护目录探测结果的线程安全原子状态盒。
private final class MutableFolderProbeBox: @unchecked Sendable {
    private let lock = NSLock()
    private var state: SystemPermissionState?

    /// 使用初始受保护目录探测状态初始化状态盒。
    init(_ initial: SystemPermissionState?) {
        state = initial
    }

    /// 更新后续受保护目录探测返回的状态值。
    func set(_ next: SystemPermissionState?) {
        lock.withLock { state = next }
    }

    /// 读取当前预设的受保护目录探测状态值。
    func current() -> SystemPermissionState? {
        lock.withLock { state }
    }
}

/// 挂起下载直至任务取消以便确定性验证 cancelDownload 状态机收敛的传输桩。
private final class CancellableUpdateTransport: UpdateHTTPTransport, @unchecked Sendable {
    private let releaseData: Data

    /// 使用预置检查接口 JSON 载荷初始化可取消下载传输桩。
    init(releaseData: Data) {
        self.releaseData = releaseData
    }

    /// 响应 GitHub 最新版本元数据请求。
    func fetchData(from request: URLRequest) async throws -> (Data, Int) {
        _ = request
        return (releaseData, AppUITestConstants.updateHTTPStatusOK)
    }

    /// 上报初始下载进度并挂起等待取消信号。
    func downloadFile(
        from request: URLRequest,
        maxBytes: Int64,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        _ = request
        _ = maxBytes
        onProgress(AppUITestConstants.updateHalfProgress)
        try await Task.sleep(nanoseconds: AppUITestConstants.auditUpdateCancelDelayNanos)
        throw CancellationError()
    }
}

/// 模拟无完全磁盘访问覆盖下按探针结果动态复检受保护目录状态的权限服务桩。
private final class ReprobingFolderPermissionStub: SystemPermissionProviding, @unchecked Sendable {
    private let probeBox: MutableFolderProbeBox

    /// 使用可变目录探针状态盒初始化复检权限服务桩。
    init(probeBox: MutableFolderProbeBox) {
        self.probeBox = probeBox
    }

    /// 返回无完全磁盘访问覆盖并对已决策受保护目录执行复检的权限快照。
    func refreshSnapshot(
        probedFolderStates: [SystemPermissionID: SystemPermissionState]
    ) -> SystemPermissionSnapshot {
        var states = MockSystemPermissionService.allGrantedStates()
        states[.fullDiskAccess] = .notDetermined
        for id in SystemPermissionID.allCases where id.isProtectedFolder {
            guard let previous = probedFolderStates[id] else {
                states[id] = .notDetermined
                continue
            }
            if previous == .denied || previous == .granted, let probed = probeBox.current() {
                states[id] = probed
            } else {
                states[id] = previous
            }
        }
        return SystemPermissionSnapshot(states: states, refreshedAtMs: AppUITestConstants.updateClockFixedMs)
    }

    /// 透传当前探针结果响应单步目录权限请求。
    func requestPermission(
        _ id: SystemPermissionID,
        currentState: SystemPermissionState
    ) async -> SystemPermissionState {
        _ = id
        return probeBox.current() ?? currentState
    }

    /// 空实现系统设置跳转以避免测试弹窗干扰。
    func openSystemSettings(for id: SystemPermissionID) {
        _ = id
    }
}

/// 覆盖权限拒绝复检恢复、引导增量合并跳过与应用更新分阶段失败/取消/跳过恢复的回归套件。
@Suite(.serialized)
@MainActor
struct PermissionsOnboardingAndUpdateRegressionTests {
    /// 验证 SystemPermissionService 的低层目录探针与被拒目录主动复检均能准确恢复为已授权。
    @Test
    func systemPermissionServiceReprobesDecidedFolderFromDeniedToGranted() async throws {
        let fakeHome = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(AppUITestConstants.auditReprobedFolderHomePrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: fakeHome, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: fakeHome) }

        #expect(SystemPermissionService.defaultProbeDecidedFolder(atPath: fakeHome.path) == .granted)
        let missingPath = fakeHome.appendingPathComponent(AppUITestConstants.auditMissingFolderSubpath).path
        #expect(SystemPermissionService.defaultProbeDecidedFolder(atPath: missingPath) == nil)

        let probeBox = MutableFolderProbeBox(.denied)
        let service = SystemPermissionService(
            homeDirectoryPath: fakeHome.path,
            automationIO: AutomationProbeIO(
                isAppRunning: { _ in false },
                resolveAppURL: { _, _ in nil },
                launchBackgroundApp: { _ in false },
                determineAutomation: { _, _ in .notInstalled },
                pollSleepNanoseconds: { _ in },
                probeDecidedFolder: { _ in probeBox.current() }
            )
        )

        let initialSnap = service.refreshSnapshot(probedFolderStates: [.folderDownloads: .denied])
        if initialSnap.state(for: .fullDiskAccess) == .granted {
            #expect(initialSnap.state(for: .folderDownloads) == .coveredByFullDiskAccess)
        } else {
            #expect(initialSnap.state(for: .folderDownloads) == .denied)
            probeBox.set(.granted)
            let recoveredSnap = service.refreshSnapshot(probedFolderStates: [.folderDownloads: .denied])
            #expect(recoveredSnap.state(for: .folderDownloads) == .granted)
        }

        probeBox.set(.granted)
        let recoveredOnRequest = await service.requestPermission(.folderDownloads, currentState: .denied)
        #expect(recoveredOnRequest == .granted)
    }

    /// 验证 SettingsViewModel 刷新权限时将复检恢复的受保护目录状态同步回内存缓存与持久化存储。
    @Test
    func settingsViewModelSyncsRecoveredDeniedFolderToCacheAndPersistence() throws {
        let suiteName = "\(AppUITestConstants.permPersistSuitePrefix)\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let probeBox = MutableFolderProbeBox(.denied)
        let stub = ReprobingFolderPermissionStub(probeBox: probeBox)
        let signature = BundleCodeSignature(
            isAdHoc: false,
            teamIdentifier: nil,
            leafCertificateSHA1: AppUITestConstants.permPersistLeafSHA1Primary,
            designatedRequirement: AppUITestConstants.permPersistFixedDR
        )
        let viewModel = SettingsViewModel(
            theme: .defaultDark,
            windowMode: .desktop,
            permissionService: stub,
            homeDirectoryPath: AppUITestConstants.settingsFakeHomePath,
            signingInspector: { (.fixedCertificate, signature) },
            persistedFolderDefaults: defaults
        )
        viewModel.probedFolderStates[.folderDownloads] = .denied
        viewModel.refreshPermissions()
        #expect(viewModel.permissions.state(for: .folderDownloads) == .denied)
        #expect(viewModel.probedFolderStates[.folderDownloads] == .denied)

        probeBox.set(.granted)
        viewModel.refreshPermissions()
        #expect(viewModel.permissions.state(for: .folderDownloads) == .granted)
        #expect(viewModel.probedFolderStates[.folderDownloads] == .granted)
        #expect(defaults.dictionary(forKey: PermissionConstants.persistedFolderGrantsDefaultsKey) != nil)
    }

    /// 验证 OnboardingViewModel 仅增量合并已改动字段不覆盖并发设置修改，且跳过仅置 hasCompletedOnboarding。
    @Test
    func onboardingIncrementalMergePreservesConcurrentEditsAndSkipPreservesPreferences() {
        let permMock = MockSystemPermissionService(baseStates: MockSystemPermissionService.allGrantedStates())
        let initialPrefs = UserPreferences(
            workspaceRoots: [AppUITestConstants.auditOnboardingWorkspaceA],
            preferredEditorId: nil,
            hudHotKeyPreset: .optionSpace,
            hasCompletedOnboarding: false,
            autoHideOnMirroring: true
        )
        var latestSaved = initialPrefs
        let viewModel = OnboardingViewModel(preferences: initialPrefs, permissionService: permMock)
        viewModel.latestPreferencesProvider = { latestSaved }

        latestSaved.autoHideOnMirroring = false
        latestSaved.hudHotKeyPreset = .commandShiftSpace
        viewModel.setPreferredEditorTag(AppUITestConstants.auditOnboardingEditorTag)

        var finishedPrefs: UserPreferences?
        viewModel.onFinish = { (merged: UserPreferences, _: Bool) in finishedPrefs = merged }
        viewModel.completeOnboarding()

        #expect(finishedPrefs?.hasCompletedOnboarding == true)
        #expect(finishedPrefs?.preferredEditorId == AppUITestConstants.auditOnboardingEditorTag)
        #expect(finishedPrefs?.autoHideOnMirroring == false)
        #expect(finishedPrefs?.hudHotKeyPreset == .commandShiftSpace)
        #expect(finishedPrefs?.workspaceRoots == [AppUITestConstants.auditOnboardingWorkspaceA])

        let skipBase = UserPreferences(
            workspaceRoots: [AppUITestConstants.auditOnboardingWorkspaceB],
            preferredEditorId: AppUITestConstants.auditOnboardingEditorTag,
            enableDevPorts: false,
            hasCompletedOnboarding: false
        )
        let skipVM = OnboardingViewModel(preferences: skipBase, permissionService: permMock)
        skipVM.latestPreferencesProvider = { skipBase }
        skipVM.setCollectorFlag(\.enableDevPorts, enabled: true)
        var skippedPrefs: UserPreferences?
        var skippedShowHint: Bool?
        skipVM.onFinish = { merged, showHint in
            skippedPrefs = merged
            skippedShowHint = showHint
        }
        skipVM.skipOnboarding(showCompletionHint: false)

        #expect(skippedPrefs?.hasCompletedOnboarding == true)
        #expect(skippedPrefs?.enableDevPorts == false)
        #expect(skippedPrefs?.workspaceRoots == [AppUITestConstants.auditOnboardingWorkspaceB])
        #expect(skippedShowHint == false)
    }

    /// 验证 AppUpdateService 精准区分检查、下载与验签失败阶段并在下载/验签失败后仍保留目标发布页链接。
    @Test
    func appUpdateServiceClassifiesStagedFailuresAndPreservesReleasePageURL() async throws {
        let payload = Data(AppUITestConstants.updatePayloadBytesText.utf8)
        let badHashReleaseJSON = try UpdateTestFixtures.makeReleaseJSON(
            inlineSHA256: AppUITestConstants.auditUpdateBadSHA256
        )
        let transport = MockUpdateHTTPTransport(downloadPayload: payload) { _ in
            (Data(), AppUITestConstants.auditUpdateCheckFailStatus)
        }
        let service = AppUpdateService(
            currentVersion: SemanticVersion(major: 0, minor: 1, patch: 0),
            architecture: .arm64,
            transport: transport,
            installer: MockAppUpdateInstaller(),
            clock: FixedUpdateClock(timestampMs: AppUITestConstants.updateClockFixedMs)
        )
        var openedURLs: [URL] = []
        service.onOpenExternalURL = { openedURLs.append($0) }

        await service.checkForUpdates(manual: true)
        #expect(service.lastFailureStage == .check)
        #expect(service.lastFailedRelease == nil)

        transport.setFetchHandler { _ in (badHashReleaseJSON, AppUITestConstants.updateHTTPStatusOK) }
        await service.checkForUpdates(manual: true)
        guard case .available = service.status else {
            Issue.record("Expected available release before download failure test")
            return
        }

        transport.setDownloadResult(
            payload: payload,
            error: SmartDesktopError.actionFailed("simulated download timeout")
        )
        await service.downloadAndPrepareUpdate()
        #expect(service.lastFailureStage == .download)
        #expect(service.lastFailedRelease?.htmlURL.absoluteString == AppUITestConstants.updateReleaseHTMLURL)
        service.openReleasePage()
        #expect(openedURLs.last?.absoluteString == AppUITestConstants.updateReleaseHTMLURL)

        transport.setDownloadResult(payload: payload, error: nil)
        await service.downloadAndPrepareUpdate()
        #expect(service.lastFailureStage == .verify)
        #expect(service.lastFailedRelease?.htmlURL.absoluteString == AppUITestConstants.updateReleaseHTMLURL)
        service.openReleasePage()
        #expect(openedURLs.last?.absoluteString == AppUITestConstants.updateReleaseHTMLURL)
    }

    /// 验证下载进行中调用 cancelDownload 平滑收敛回可用态并保留待更新发布信息。
    @Test
    func appUpdateServiceCancelsInFlightDownloadBackToAvailable() async throws {
        let service = try makeCancellableUpdateService()
        await service.checkForUpdates(manual: true)
        service.startDownloadAndPrepare()
        for _ in 0 ..< AppUITestConstants.auditUpdatePollMaxSteps {
            if case .downloading = service.status {
                break
            }
            try? await Task.sleep(nanoseconds: AppUITestConstants.auditUpdatePollStepNanos)
        }
        guard case .downloading = service.status else {
            Issue.record("Expected service to enter downloading state before cancellation")
            return
        }
        service.cancelDownload()
        guard case let .available(recoveredRelease) = service.status else {
            Issue.record("Expected cancelDownload to return status to available")
            return
        }
        #expect(recoveredRelease.htmlURL.absoluteString == AppUITestConstants.updateReleaseHTMLURL)
    }

    /// 验证跳过更新版本与恢复提醒闭环准确写入、清除 skippedUpdateVersion 并触发重新检查。
    @Test
    func settingsViewModelSkipsAndRestoresSkippedUpdateVersion() async throws {
        let service = try makeCancellableUpdateService()
        await service.checkForUpdates(manual: true)
        guard case let .available(release) = service.status else {
            Issue.record("Expected available release before skip test")
            return
        }
        let permMock = MockSystemPermissionService(baseStates: MockSystemPermissionService.allGrantedStates())
        let viewModel = SettingsViewModel(
            theme: .defaultDark,
            windowMode: .desktop,
            permissionService: permMock,
            homeDirectoryPath: AppUITestConstants.settingsFakeHomePath,
            signingInspector: { (.notAppBundle, nil) }
        )
        var checkTriggeredCount = 0
        viewModel.onVersionSkipped = { version in service.markVersionSkipped(version) }
        viewModel.onCheckForUpdates = { checkTriggeredCount += 1 }
        viewModel.updateStatus = .available(release)

        viewModel.skipAvailableUpdateVersion()
        #expect(viewModel.preferences.skippedUpdateVersion == release.version.description)
        guard case .upToDate = service.status else {
            Issue.record("Expected markVersionSkipped to move status to upToDate")
            return
        }

        viewModel.restoreSkippedUpdateVersion()
        #expect(viewModel.preferences.skippedUpdateVersion == nil)
        #expect(checkTriggeredCount == 1)
    }

    /// 构造带可取消下载传输桩的隔离应用更新服务测试实例。
    private func makeCancellableUpdateService() throws -> AppUpdateService {
        let payload = Data(AppUITestConstants.updatePayloadBytesText.utf8)
        let validJSON = try UpdateTestFixtures.makeReleaseJSON(
            inlineSHA256: UpdateTestFixtures.sha256Hex(of: payload)
        )
        return AppUpdateService(
            currentVersion: SemanticVersion(major: 0, minor: 1, patch: 0),
            architecture: .arm64,
            transport: CancellableUpdateTransport(releaseData: validJSON),
            installer: MockAppUpdateInstaller(),
            clock: FixedUpdateClock(timestampMs: AppUITestConstants.updateClockFixedMs)
        )
    }
}
