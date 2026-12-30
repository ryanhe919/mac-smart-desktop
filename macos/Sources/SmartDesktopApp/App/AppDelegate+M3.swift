// 扩展 AppDelegate 接入自动规划节律、休眠唤醒监听、AI 简报调度、诊断面板与启动向导。
import AppKit
import Foundation
import OSLog
import SmartDesktopCore
import SmartDesktopLLM

/// 为 AppDelegate 扩展 M3 全自动上下文大脑调度、诊断对接与首次启动引导能力。
extension AppDelegate {
    /// 绑定设置页诊断面板数据源、重新打开向导入口及首次启动向导完成与检测回调。
    func bindM3Callbacks() {
        settingsWindowController?.onFetchDiagnostics = { [weak self] in
            self?.diagnosticsRecorder?.snapshot() ?? .empty
        }
        settingsWindowController?.onExportDiagnosticsSummary = { [weak self] in
            self?.diagnosticsRecorder?.exportRedactedSummary() ?? ""
        }
        settingsWindowController?.onReopenOnboarding = { [weak self] in
            self?.presentOnboardingWindow()
        }
        settingsWindowController?.onRefreshSignals = { [weak self] in
            guard let self, let coordinator = self.collectorCoordinator else {
                return
            }
            Task { [weak self] in
                _ = await coordinator.refreshAllNow(topics: nil)
                await MainActor.run {
                    self?.settingsWindowController?.viewModel.refreshDiagnostics()
                }
            }
        }
        settingsWindowController?.onRefreshAppearance = { [weak self] in
            guard let self, let monitor = self.appearanceMonitor else {
                return
            }
            self.visualVerifier?.invalidateBackdropCache()
            monitor.refreshAndEmitIfNeeded()
            self.settingsWindowController?.updateTheme(monitor.currentTheme)
            self.settingsWindowController?.viewModel.refreshWallpaperRestoreState()
        }
        bindWallpaperCallbacks()
        onboardingWindowController?.onCompleteOnboarding = { [weak self] finalized in
            self?.handlePreferencesChanged(finalized)
        }
        onboardingWindowController?.onTestConnections = { [weak self] in
            guard let gateway = self?.llmGateway else {
                return []
            }
            return await gateway.healthCheckAll()
        }
    }

    /// 绑定壁纸替换后的即时主题重采样联动及设置窗口的恢复上一张壁纸回调。
    func bindWallpaperCallbacks() {
        if let desktopManager = wallpaperManager as? DesktopWallpaperManager {
            Task { [weak self] in
                await desktopManager.setOnWallpaperChanged { [weak self] appliedURL in
                    guard let self else {
                        return
                    }
                    self.visualVerifier?.invalidateBackdropCache()
                    self.appearanceMonitor?.refreshAndEmitIfNeeded(overrideWallpaperURL: appliedURL)
                    if let theme = self.appearanceMonitor?.currentTheme {
                        self.settingsWindowController?.updateTheme(theme)
                    }
                    self.settingsWindowController?.viewModel.refreshWallpaperRestoreState()
                }
            }
        }
        settingsWindowController?.onRestorePreviousWallpaper = { [weak self] in
            guard let manager = self?.wallpaperManager else {
                return false
            }
            return try await manager.restorePreviousWallpaper() != nil
        }
        settingsWindowController?.onCheckPreviousWallpaper = { [weak self] in
            await self?.wallpaperManager?.hasPreviousWallpaper() ?? false
        }
    }

    /// 启动休眠唤醒监听、延迟开机自动规划调度并在首次非无头启动时温和呈现引导向导。
    func startM3Runtime(preferences: UserPreferences) {
        installWorkspaceSleepObservers()
        scheduleStartupAutoPlan()
        if !preferences.hasCompletedOnboarding, !Self.isRunningInHeadlessTestEnvironment() {
            presentOnboardingWindow()
        }
    }

    /// 停止并释放 M3 自动规划任务、AI 简报任务与系统休眠唤醒观察者。
    func teardownM3Runtime() {
        startupPlanTask?.cancel()
        startupPlanTask = nil
        topProjectStabilityTask?.cancel()
        topProjectStabilityTask = nil
        contextBriefTask?.cancel()
        contextBriefTask = nil
        let center = NSWorkspace.shared.notificationCenter
        for observer in workspaceSleepObservers {
            center.removeObserver(observer)
        }
        workspaceSleepObservers.removeAll()
    }

    /// 以最新持久化偏好前置展示三步原生首次启动引导向导窗口。
    public func presentOnboardingWindow() {
        let current = stateService?.currentPreferences() ?? .defaultPreferences()
        onboardingWindowController?.showWindow(preferences: current)
    }

    /// 响应最新 Top 活跃项目变化并在满五分钟稳定期后触发静默自动规划评估。
    func observeTopProjectChange(topProjectId: String?) {
        guard let topProjectId, !topProjectId.isEmpty else {
            return
        }
        if triggerAutoPlanIfEligible(reason: .topProjectChanged, topProjectId: topProjectId) {
            return
        }
        topProjectStabilityTask?.cancel()
        let delayNanos = UInt64(CoreConstants.topProjectStabilityMs) * AppConstants.nanosecondsPerMillisecond
        topProjectStabilityTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: delayNanos)
            guard !Task.isCancelled, let self else {
                return
            }
            let currentTop = stateService?.currentSnapshot().signals.projectsRecent.items.first?.id
            guard currentTop == topProjectId else {
                return
            }
            _ = triggerAutoPlanIfEligible(reason: .topProjectChanged, topProjectId: topProjectId)
        }
    }

    /// 评估自动规划触发节律并在条件满足时执行绕锁重排、原子落盘及 AI 简报静默刷新。
    @discardableResult
    func triggerAutoPlanIfEligible(
        reason: AutoPlanTrigger,
        topProjectId: String? = nil,
        sleepDurationMs: Int64 = 0
    ) -> Bool {
        guard let planner = autoPlanner,
              let service = stateService else {
            return false
        }
        let nowMs = SystemClock().nowTimestampMs()
        let snapshot = service.currentSnapshot()
        let resolvedTop = topProjectId ?? snapshot.signals.projectsRecent.items.first?.id
        guard planner.evaluateTrigger(
            reason: reason,
            nowMs: nowMs,
            topProjectId: resolvedTop,
            sleepDurationMs: sleepDurationMs
        ) else {
            return false
        }
        let outcome = planner.planDesktop(
            grid: snapshot.grid,
            widgets: snapshot.widgets + snapshot.archivedWidgets,
            nowMs: nowMs,
            activeSignalTopics: service.activeSignalTopics(),
            trigger: reason
        )
        if outcome.didChangeLayout {
            applyAutoPlanAndSync(outcome, service: service)
        }
        scheduleAIContextBriefRefresh()
        return true
    }

    /// 监听系统休眠与唤醒通知，在长休眠唤醒后交由 AutoPlanner 判断是否静默重排。
    private func installWorkspaceSleepObservers() {
        let center = NSWorkspace.shared.notificationCenter
        let willSleep = center.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.sleepStartedAtMs = SystemClock().nowTimestampMs()
            }
        }
        let didWake = center.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleSystemDidWake()
            }
        }
        workspaceSleepObservers = [willSleep, didWake]
    }

    /// 计算本次系统休眠持续毫秒数并在达到长休眠阈值时触发静默自动规划。
    private func handleSystemDidWake() {
        let nowMs = SystemClock().nowTimestampMs()
        let durationMs = sleepStartedAtMs.map { max(0, nowMs - $0) } ?? 0
        sleepStartedAtMs = nil
        _ = triggerAutoPlanIfEligible(reason: .wakeAfterLongSleep, sleepDurationMs: durationMs)
    }

    /// 启动后稍作延迟待首批本地感知信号到位再执行一次开机自动规划与简报刷新。
    private func scheduleStartupAutoPlan() {
        startupPlanTask?.cancel()
        startupPlanTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: AppConstants.autoPlanStartupDelayNanos)
            guard !Task.isCancelled, let self else {
                return
            }
            _ = triggerAutoPlanIfEligible(reason: .startup)
        }
    }

    /// 将自动规划结果原子落盘至 SQLite 并向 Web 画布推送最新全量状态快照。
    private func applyAutoPlanAndSync(_ outcome: AutoPlanOutcome, service: DesktopStateService) {
        do {
            let nextSnapshot = try service.applyAutoPlan(outcome)
            bridgeRouter?.pushStateSnapshot(nextSnapshot)
        } catch {
            logger.error("Failed persisting AutoPlanner layout: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// 在后台异步调用 ContextBriefService 生成脱敏上下文简报并静默落库与推送画布。
    private func scheduleAIContextBriefRefresh() {
        guard let briefService = contextBriefService, let service = stateService else {
            return
        }
        let signals = service.currentSnapshot().signals
        contextBriefTask?.cancel()
        contextBriefTask = Task { [weak self] in
            let brief = await briefService.generateBrief(
                projects: signals.projectsRecent.items,
                ports: signals.portsListening.items,
                inbox: signals.inboxRecent.items,
                chromeTabs: signals.chromeRecent.items
            )
            guard !Task.isCancelled else {
                return
            }
            await MainActor.run { [weak self] in
                guard let self, let activeService = self.stateService else {
                    return
                }
                let persisted = activeService.updateContextBrief(brief)
                self.bridgeRouter?.pushSignalUpdated(.contextBrief(persisted))
            }
        }
    }

    /// 检测当前进程是否处于单元测试或 CI 无头环境以避免意外弹出引导窗口或离屏渲染。
    static func isRunningInHeadlessTestEnvironment() -> Bool {
        let env = ProcessInfo.processInfo.environment
        if AppConstants.headlessEnvKeys.contains(where: { env[$0] != nil }) {
            return true
        }
        if ProcessInfo.processInfo.arguments.contains(AppConstants.headlessLaunchArgument) {
            return true
        }
        return NSClassFromString(AppConstants.xcTestCaseClassName) != nil
    }
}
