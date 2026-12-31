// 覆盖系统事件后台静默唤醒白名单、零弹窗轮询收敛、视图模型取消竞态及空闲退出授权竞态的确定性测试。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopApp

/// 验证 System Events 后台静默唤醒探测、SettingsViewModel 异步合并防竞态与主动授权唤醒链路。
@Suite(.serialized)
@MainActor
struct SystemEventsPermissionProbeTests {
    /// 验证仅 System Events 纳入后台静默唤醒白名单且其余权限项短路返回空值且零外部 I/O 调用。
    @Test
    func silentBackgroundWakeupWhitelistIsolatesNonSystemEvents() async {
        let supported = SystemPermissionID.allCases.filter(\.supportsSilentBackgroundWakeup)
        #expect(supported.count == AppUITestConstants.systemEventsWhitelistCount)
        #expect(supported == [.automationSystemEvents])

        let recorder = AutomationProbeRecorder(
            runningBundleIds: [],
            launchResult: true,
            passiveResponses: [.granted]
        )
        let service = makePermissionService(with: recorder)
        let blockedIds: [SystemPermissionID] = [
            .automationITerm2,
            .automationChrome,
            .automationFinder,
            .accessibility,
        ]
        for id in blockedIds {
            let result = await service.probeBackgroundAutomationPassively(for: id)
            #expect(result == nil)
        }
        #expect(recorder.recordedLaunches().isEmpty)
        #expect(recorder.recordedDetermines().isEmpty)
        #expect(recorder.recordedSleeps().isEmpty)
    }

    /// 验证未运行的 System Events 经后台启动与两次轮询后在第三次收敛为三种真实状态且全程零弹窗。
    @Test
    func passiveBackgroundWakeupConvergesWithoutPromptAcrossStates() async {
        let expectedURL = URL(fileURLWithPath: AppUITestConstants.systemEventsFakeAppPath)
        let expectedSleepNanos = SettingsMetrics.backgroundLaunchPollIntervalMs * AppConstants.nanosecondsPerMillisecond
        let targetStates: [SystemPermissionState] = [.granted, .notDetermined, .denied]

        for expectedState in targetStates {
            let recorder = AutomationProbeRecorder(
                runningBundleIds: [],
                launchResult: true,
                passiveResponses: [.targetNotRunning, .targetNotRunning, expectedState]
            )
            let service = makePermissionService(with: recorder)
            let actual = await service.probeBackgroundAutomationPassively(for: .automationSystemEvents)
            let determines = recorder.recordedDetermines()

            #expect(actual == expectedState)
            #expect(recorder.recordedLaunches() == [expectedURL])
            #expect(determines.count == AppUITestConstants.systemEventsConvergeAttempts)
            #expect(determines.allSatisfy { $0.bundleId == PermissionConstants.bundleIds.systemEvents && !$0.askUserIfNeeded })
            #expect(recorder.recordedSleeps() == Array(repeating: expectedSleepNanos, count: AppUITestConstants.systemEventsConvergeSleeps))
        }
    }

    /// 验证 System Events 已处于运行态时不重复后台启动并直接以零弹窗模式返回真实状态。
    @Test
    func passiveBackgroundWakeupSkipsLaunchWhenAlreadyRunning() async {
        let targetStates: [SystemPermissionState] = [.granted, .notDetermined, .denied]
        for expectedState in targetStates {
            let recorder = AutomationProbeRecorder(
                runningBundleIds: [PermissionConstants.bundleIds.systemEvents],
                launchResult: true,
                passiveResponses: [expectedState]
            )
            let service = makePermissionService(with: recorder)
            let actual = await service.probeBackgroundAutomationPassively(for: .automationSystemEvents)
            let determines = recorder.recordedDetermines()

            #expect(actual == expectedState)
            #expect(recorder.recordedLaunches().isEmpty)
            #expect(recorder.recordedSleeps().isEmpty)
            #expect(determines.count == AppUITestConstants.systemEventsSingleLaunchCount)
            #expect(determines.first?.bundleId == PermissionConstants.bundleIds.systemEvents)
            #expect(determines.first?.askUserIfNeeded == false)
        }
    }

    /// 验证后台启动失败、未安装应用路径为空及连续十二次轮询仍未就绪时的精确回退与休眠次数。
    @Test
    func passiveBackgroundWakeupHandlesLaunchFailureMissingAppAndPollExhaustion() async {
        let launchFailedRecorder = AutomationProbeRecorder(runningBundleIds: [], launchResult: false)
        let launchFailedResult = await makePermissionService(with: launchFailedRecorder)
            .probeBackgroundAutomationPassively(for: .automationSystemEvents)
        #expect(launchFailedResult == .targetNotRunning)
        #expect(launchFailedRecorder.recordedLaunches().count == AppUITestConstants.systemEventsSingleLaunchCount)
        #expect(launchFailedRecorder.recordedDetermines().isEmpty)
        #expect(launchFailedRecorder.recordedSleeps().isEmpty)

        let missingAppRecorder = AutomationProbeRecorder(runningBundleIds: [], resolvedAppURL: nil)
        let missingAppResult = await makePermissionService(with: missingAppRecorder)
            .probeBackgroundAutomationPassively(for: .automationSystemEvents)
        #expect(missingAppResult == .notInstalled)
        #expect(missingAppRecorder.recordedLaunches().isEmpty)
        #expect(missingAppRecorder.recordedDetermines().isEmpty)

        let exhaustedRecorder = AutomationProbeRecorder(
            runningBundleIds: [],
            launchResult: true,
            passiveResponses: [],
            passiveFallback: .targetNotRunning
        )
        let exhaustedResult = await makePermissionService(with: exhaustedRecorder)
            .probeBackgroundAutomationPassively(for: .automationSystemEvents)
        let determines = exhaustedRecorder.recordedDetermines()
        #expect(exhaustedResult == .targetNotRunning)
        #expect(determines.count == SettingsMetrics.backgroundLaunchMaxPollAttempts)
        #expect(determines.allSatisfy { !$0.askUserIfNeeded })
        #expect(exhaustedRecorder.recordedSleeps().count == AppUITestConstants.systemEventsExhaustedSleeps)
    }

    /// 验证刷新返回系统事件未运行时自动异步回填授权状态并同步更新计数、徽章与引导顺位。
    @Test
    func settingsViewModelMergesBackgroundProbeAndUpdatesSummaryCounts() async {
        let gate = SuspendedProbeGate()
        let mock = MockSystemPermissionService(
            baseStates: makeSystemEventsPendingStates(),
            backgroundProbeHandler: { id in await gate.suspend(for: id) }
        )
        let viewModel = makeSettingsViewModel(permissionService: mock)
        let probeTask = viewModel.backgroundPermissionProbeTask

        await gate.waitForEntryCount(AppUITestConstants.systemEventsSingleLaunchCount)
        #expect(viewModel.permissions.state(for: .automationSystemEvents) == .targetNotRunning)
        #expect(viewModel.permissions.grantedCount == AppUITestConstants.systemEventsInitialGrantedCount)
        #expect(viewModel.permissions.pendingBadgeCount == AppUITestConstants.systemEventsInitialPendingCount)
        #expect(viewModel.permissions.nextGuidedPermissionId == .automationSystemEvents)

        gate.resume(at: 0, with: .granted)
        await probeTask?.value

        #expect(mock.recordedBackgroundProbes() == [.automationSystemEvents])
        #expect(mock.recordedRequests().isEmpty)
        #expect(viewModel.permissions.state(for: .automationSystemEvents) == .granted)
        #expect(viewModel.permissions.state(for: .screenRecording) == .notDetermined)
        #expect(viewModel.permissions.state(for: .accessibility) == .granted)
        #expect(viewModel.permissions.state(for: .folderDownloads) == .coveredByFullDiskAccess)
        #expect(viewModel.permissions.grantedCount == AppUITestConstants.systemEventsResolvedGrantedCount)
        #expect(viewModel.permissions.pendingBadgeCount == AppUITestConstants.systemEventsResolvedPendingCount)
        #expect(viewModel.permissions.nextGuidedPermissionId == .screenRecording)
    }

    /// 验证旧后台探测挂起期间再次刷新已获授权快照时取消旧任务并拒绝过时结果覆写。
    @Test
    func settingsViewModelCancelsStaleProbeWhenRefreshResolvesGranted() async {
        let gate = SuspendedProbeGate()
        let mock = MockSystemPermissionService(
            baseStates: makeSystemEventsPendingStates(),
            backgroundProbeHandler: { id in await gate.suspend(for: id) }
        )
        let viewModel = makeSettingsViewModel(permissionService: mock)
        let staleTask = viewModel.backgroundPermissionProbeTask

        await gate.waitForEntryCount(AppUITestConstants.systemEventsSingleLaunchCount)
        var grantedStates = makeSystemEventsPendingStates()
        grantedStates[.automationSystemEvents] = .granted
        mock.setBaseStates(grantedStates)
        viewModel.refreshPermissions()

        #expect(viewModel.permissions.state(for: .automationSystemEvents) == .granted)
        #expect(viewModel.backgroundPermissionProbeTask == nil)

        gate.resume(at: 0, with: .denied)
        await staleTask?.value

        #expect(viewModel.permissions.state(for: .automationSystemEvents) == .granted)
        #expect(viewModel.permissions.grantedCount == AppUITestConstants.systemEventsResolvedGrantedCount)
    }

    /// 验证旧后台探测挂起期间发起新一轮刷新探测时仅采纳最新任务结果而不被旧任务覆写。
    @Test
    func settingsViewModelCancelsStaleProbeWhenSubsequentRefreshStartsNewProbe() async {
        let gate = SuspendedProbeGate()
        let mock = MockSystemPermissionService(
            baseStates: makeSystemEventsPendingStates(),
            backgroundProbeHandler: { id in await gate.suspend(for: id) }
        )
        let viewModel = makeSettingsViewModel(permissionService: mock)
        let firstTask = viewModel.backgroundPermissionProbeTask

        await gate.waitForEntryCount(AppUITestConstants.systemEventsSingleLaunchCount)
        viewModel.refreshPermissions()
        let secondTask = viewModel.backgroundPermissionProbeTask
        await gate.waitForEntryCount(AppUITestConstants.systemEventsDoubleRefreshProbeCount)

        gate.resume(at: 0, with: .denied)
        await firstTask?.value
        #expect(viewModel.permissions.state(for: .automationSystemEvents) == .targetNotRunning)

        gate.resume(at: 1, with: .granted)
        await secondTask?.value
        #expect(viewModel.permissions.state(for: .automationSystemEvents) == .granted)
        #expect(mock.recordedBackgroundProbes().count == AppUITestConstants.systemEventsDoubleRefreshProbeCount)
    }

    /// 验证旧后台探测挂起期间主动请求系统事件授权时立即取消旧任务并防止过时结果覆写。
    @Test
    func settingsViewModelCancelsStaleProbeWhenExplicitRequestRuns() async {
        let gate = SuspendedProbeGate()
        let mock = MockSystemPermissionService(
            baseStates: makeSystemEventsPendingStates(),
            requestResults: [.automationSystemEvents: .granted],
            backgroundProbeHandler: { id in await gate.suspend(for: id) }
        )
        let viewModel = makeSettingsViewModel(permissionService: mock)
        let staleTask = viewModel.backgroundPermissionProbeTask

        await gate.waitForEntryCount(AppUITestConstants.systemEventsSingleLaunchCount)
        viewModel.requestPermission(.automationSystemEvents)
        await waitUntilRequestIdle(viewModel)

        #expect(viewModel.permissions.state(for: .automationSystemEvents) == .granted)
        gate.resume(at: 0, with: .denied)
        await staleTask?.value

        #expect(viewModel.permissions.state(for: .automationSystemEvents) == .granted)
        #expect(mock.recordedRequests().first?.0 == .automationSystemEvents)
    }

    /// 验证使用协议默认后台探测扩展返回空值的精简桩时权限快照完整保持原状。
    @Test
    func settingsViewModelKeepsSnapshotUnchangedForDefaultProtocolExtension() async {
        let initialStates = makeSystemEventsPendingStates()
        let stub = MinimalDefaultPermissionStub(states: initialStates)
        let directProbeResult = await stub.probeBackgroundAutomationPassively(for: .automationSystemEvents)
        #expect(directProbeResult == nil)

        let viewModel = makeSettingsViewModel(permissionService: stub)
        let probeTask = viewModel.backgroundPermissionProbeTask
        let snapshotStatesBefore = viewModel.permissions.states
        await probeTask?.value

        #expect(viewModel.permissions.states == snapshotStatesBefore)
        #expect(viewModel.permissions.state(for: .automationSystemEvents) == .targetNotRunning)
        #expect(viewModel.permissions.grantedCount == AppUITestConstants.systemEventsInitialGrantedCount)
    }

    /// 验证目标未决策但空闲退出时主动请求先后台唤醒并被动轮询就绪后再以弹窗模式完成授权。
    @Test
    func requestAutomationPermissionLaunchesAndPollsIdleAppBeforePrompting() async {
        let expectedURL = URL(fileURLWithPath: AppUITestConstants.systemEventsFakeAppPath)
        let recorder = AutomationProbeRecorder(
            runningBundleIds: [],
            launchResult: true,
            passiveResponses: [.targetNotRunning, .notDetermined],
            activeResponse: .granted
        )
        let service = makePermissionService(with: recorder)
        let resolved = await service.requestPermission(.automationSystemEvents, currentState: .notDetermined)
        let determines = recorder.recordedDetermines()

        #expect(resolved == .granted)
        #expect(recorder.recordedLaunches() == [expectedURL])
        #expect(recorder.recordedSleeps().count == AppUITestConstants.systemEventsIdleRaceSleepCount)
        #expect(determines.count == AppUITestConstants.systemEventsIdleRaceDetermineCount)
        #expect(determines.allSatisfy { $0.bundleId == PermissionConstants.bundleIds.systemEvents })
        #expect(determines.map(\.askUserIfNeeded) == [false, false, true])
    }

    /// 验证目标空闲退出且后台唤醒失败时直接返回未运行并严禁调用弹窗模式权限判定。
    @Test
    func requestAutomationPermissionReturnsNotRunningWithoutPromptWhenLaunchFails() async {
        let recorder = AutomationProbeRecorder(
            runningBundleIds: [],
            launchResult: false,
            activeResponse: .granted
        )
        let service = makePermissionService(with: recorder)
        let resolved = await service.requestPermission(.automationSystemEvents, currentState: .notDetermined)

        #expect(resolved == .targetNotRunning)
        #expect(recorder.recordedLaunches().count == AppUITestConstants.systemEventsSingleLaunchCount)
        #expect(recorder.recordedDetermines().isEmpty)
        #expect(recorder.recordedSleeps().isEmpty)
    }

    /// 使用注入的自动化探测记录器构造隔离外部系统调用的权限服务实例。
    private func makePermissionService(with recorder: AutomationProbeRecorder) -> SystemPermissionService {
        SystemPermissionService(
            homeDirectoryPath: AppUITestConstants.settingsFakeHomePath,
            automationIO: recorder.makeIO()
        )
    }

    /// 构造注入指定权限服务的原生设置视图模型实例。
    private func makeSettingsViewModel(
        permissionService: any SystemPermissionProviding
    ) -> SettingsViewModel {
        SettingsViewModel(
            theme: .defaultDark,
            windowMode: .desktop,
            permissionService: permissionService,
            homeDirectoryPath: AppUITestConstants.settingsFakeHomePath
        )
    }

    /// 构造系统事件未运行且屏幕录制未决、其余权限项全部已就绪的标准权限状态映射。
    private func makeSystemEventsPendingStates() -> [SystemPermissionID: SystemPermissionState] {
        var states = MockSystemPermissionService.allGrantedStates()
        states[.automationSystemEvents] = .targetNotRunning
        states[.screenRecording] = .notDetermined
        return states
    }

    /// 轮询等待视图模型异步单步权限请求流程收尾并清空忙碌标记。
    private func waitUntilRequestIdle(_ viewModel: SettingsViewModel) async {
        for _ in 0 ..< AppUITestConstants.settingsAsyncPollLimit where viewModel.requestingPermissionId != nil {
            try? await Task.sleep(nanoseconds: AppUITestConstants.settingsWindowZeroWaitNanos)
        }
    }
}
