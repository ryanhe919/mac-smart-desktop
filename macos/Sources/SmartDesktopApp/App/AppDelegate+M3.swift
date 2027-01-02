// 扩展 AppDelegate 接入自动规划节律、休眠唤醒保鲜、独立 AI 简报调度、诊断与启动向导。
import AppKit
import Foundation
import OSLog
import SmartDesktopCore
import SmartDesktopLLM

/// 为 AppDelegate 扩展 M3 全自动上下文大脑调度、诊断对接与首次启动引导能力。
extension AppDelegate {
    /// 绑定设置页诊断面板数据源、日志目录入口、重新打开向导及首次启动向导回调。
    func bindM3Callbacks() {
        bindDiagnosticsCallbacks()
        settingsWindowController?.onReopenOnboarding = { [weak self] in
            self?.presentOnboardingWindow()
        }
        settingsWindowController?.onRefreshSignals = { [weak self] in
            guard let self, !self.isSensingPaused, let coordinator = self.collectorCoordinator else {
                return
            }
            Task { [weak self] in
                guard let self, !self.isSensingPaused else {
                    return
                }
                _ = await coordinator.refreshAllNow(topics: nil)
                await MainActor.run {
                    if !self.isSensingPaused {
                        self.scheduleAIContextBriefRefresh(force: true)
                    }
                    self.settingsWindowController?.viewModel.refreshDiagnostics()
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

    /// 绑定开发者诊断快照、带运行日志的脱敏摘要导出及打开本地日志目录回调。
    private func bindDiagnosticsCallbacks() {
        settingsWindowController?.onFetchDiagnostics = { [weak self] in
            let base = self?.diagnosticsRecorder?.snapshot() ?? .empty
            return DiagnosticsSnapshot(
                collectors: base.collectors,
                bridgeMessages: base.bridgeMessages,
                llmRoutes: base.llmRoutes,
                layoutDecisions: base.layoutDecisions,
                visualReviews: base.visualReviews,
                runtimeLogs: AppLogStore.shared.recentEntries()
            )
        }
        settingsWindowController?.onExportDiagnosticsSummary = { [weak self] in
            let signingSummary = self?.settingsWindowController?.viewModel.signingStatusSummary
            return self?.diagnosticsRecorder?.exportRedactedSummary(
                runtimeLogs: AppLogStore.shared.recentEntries(),
                logFilePath: CoreConstants.appLogHomeTildePath,
                signingStatusSummary: signingSummary
            ) ?? ""
        }
        settingsWindowController?.onOpenLogsDirectory = {
            let logsURL = AppLogStore.shared.logsDirectoryURL
            try? FileManager.default.createDirectory(at: logsURL, withIntermediateDirectories: true)
            NSWorkspace.shared.open(logsURL)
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

    /// 启动休眠唤醒监听、周期保鲜任务、开机自动规划调度并在首次非无头启动时呈现引导向导。
    func startM3Runtime(preferences: UserPreferences) {
        installWorkspaceSleepObservers()
        scheduleStartupAutoPlan()
        startPeriodicKeepFreshLoop()
        if !preferences.hasCompletedOnboarding, !Self.isRunningInHeadlessTestEnvironment() {
            presentOnboardingWindow()
        }
    }

    /// 停止并释放 M3 自动规划任务、AI 简报去抖与周期任务以及系统休眠唤醒观察者。
    func teardownM3Runtime() {
        startupPlanTask?.cancel()
        startupPlanTask = nil
        topProjectStabilityTask?.cancel()
        topProjectStabilityTask = nil
        pendingStabilityProjectId = nil
        contextBriefTask?.cancel()
        contextBriefTask = nil
        debouncedBriefTask?.cancel()
        debouncedBriefTask = nil
        periodicBriefTask?.cancel()
        periodicBriefTask = nil
        let center = NSWorkspace.shared.notificationCenter
        for observer in workspaceSleepObservers {
            center.removeObserver(observer)
        }
        workspaceSleepObservers.removeAll()
    }

    /// 先退出 HUD 态再以最新持久化偏好前置展示三步原生首次启动引导向导窗口。
    public func presentOnboardingWindow() {
        dismissHUDForNativeWindowIfNeeded()
        let current = stateService?.currentPreferences() ?? .defaultPreferences()
        onboardingWindowController?.showWindow(preferences: current)
    }

    /// 响应最新 Top 活跃项目变化，避免同项目重复重置五分钟计时并在冷却期满后安排补算重试。
    func observeTopProjectChange(topProjectId: String?) {
        guard let topProjectId, !topProjectId.isEmpty else {
            return
        }
        if triggerAutoPlanIfEligible(reason: .topProjectChanged, topProjectId: topProjectId) {
            pendingStabilityProjectId = nil
            topProjectStabilityTask?.cancel()
            topProjectStabilityTask = nil
            return
        }
        if pendingStabilityProjectId == topProjectId, topProjectStabilityTask != nil {
            return
        }
        scheduleStabilityTimer(for: topProjectId, delayMs: CoreConstants.topProjectStabilityMs)
    }

    /// 调度单次延迟稳定性检查，若到期仍处冷却期则自动预约一次冷却结束后的补算重试。
    private func scheduleStabilityTimer(for projectId: String, delayMs: Int64) {
        topProjectStabilityTask?.cancel()
        pendingStabilityProjectId = projectId
        let delayNanos = UInt64(max(0, delayMs)) * AppConstants.nanosecondsPerMillisecond
        topProjectStabilityTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: delayNanos)
            guard !Task.isCancelled, let self else {
                return
            }
            self.handleStabilityTimerFired(for: projectId)
        }
    }

    /// 处理稳定性或冷却重试定时器到期事件并确认当前主项目仍一致。
    private func handleStabilityTimerFired(for projectId: String) {
        topProjectStabilityTask = nil
        let currentTop = stateService?.currentSnapshot().signals.projectsRecent.items.first?.id
        guard currentTop == projectId else {
            pendingStabilityProjectId = nil
            return
        }
        if triggerAutoPlanIfEligible(reason: .topProjectChanged, topProjectId: projectId) {
            pendingStabilityProjectId = nil
            return
        }
        let nowMs = SystemClock().nowTimestampMs()
        let remainingCooldown = autoPlanner?.remainingCooldownMs(nowMs: nowMs) ?? 0
        if remainingCooldown > 0 {
            scheduleStabilityTimer(
                for: projectId,
                delayMs: remainingCooldown + AppConstants.autoPlanCooldownRetryBufferMs
            )
        } else {
            pendingStabilityProjectId = nil
        }
    }

    /// 评估自动规划触发节律并在条件满足时执行绕锁重排与原子落盘。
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
        if reason != .startup {
            scheduleAIContextBriefRefresh(force: true)
        }
        return true
    }

    /// 在首轮实时信号落稳或检测到重大上下文切换时按去抖策略调度 AI 简报刷新。
    func noteInitialOrSignificantSignal(hasMajorShift: Bool) {
        guard !isSensingPaused else {
            return
        }
        if !hasReceivedInitialSignal {
            hasReceivedInitialSignal = true
            scheduleDebouncedBriefRefresh(delayNanos: AppConstants.briefStartupDebounceNanos, force: true)
            return
        }
        if hasMajorShift {
            scheduleDebouncedBriefRefresh(delayNanos: AppConstants.briefSignificantChangeDebounceNanos, force: false)
        }
    }

    /// 在后台异步调用 ContextBriefService 生成脱敏上下文简报并静默落库与推送画布。
    func scheduleAIContextBriefRefresh(force: Bool = false) {
        guard let briefService = contextBriefService,
              let service = stateService,
              force || !isSensingPaused else {
            return
        }
        let nowMs = SystemClock().nowTimestampMs()
        if !force, nowMs - lastAIBriefRefreshAtMs < AppConstants.briefMinRefreshIntervalMs {
            return
        }
        lastAIBriefRefreshAtMs = nowMs
        let signals = service.currentSnapshot().signals
        let workSummary = service.currentWorkContextSummary()
        contextBriefTask?.cancel()
        contextBriefTask = Task { [weak self] in
            let brief = await briefService.generateBrief(
                projects: signals.projectsRecent.items,
                ports: signals.portsListening.items,
                inbox: signals.inboxRecent.items,
                chromeTabs: signals.chromeRecent.items,
                workContextDescription: workSummary,
                systemTime: signals.systemTime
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

    /// 取消未到期的去抖任务并在指定延迟后触发一次 AI 简报刷新。
    private func scheduleDebouncedBriefRefresh(delayNanos: UInt64, force: Bool) {
        debouncedBriefTask?.cancel()
        debouncedBriefTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: delayNanos)
            guard !Task.isCancelled, let self else {
                return
            }
            self.scheduleAIContextBriefRefresh(force: force)
        }
    }

    /// 启动每 20 分钟检查一次系统日期跨日与简报是否过期的轻量保鲜循环。
    private func startPeriodicKeepFreshLoop() {
        periodicBriefTask?.cancel()
        periodicBriefTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: AppConstants.briefPeriodicCheckIntervalNanos)
                guard !Task.isCancelled, let self else {
                    break
                }
                self.runPeriodicKeepFreshTick()
            }
        }
    }

    /// 执行单次周期保鲜检查：同步刷新系统时间并在桌面可见且简报过期时触发刷新。
    private func runPeriodicKeepFreshTick() {
        refreshAndPushSystemTimeIfNeeded(forcePush: false)
        guard isCanvasVisible, !isSensingPaused, let service = stateService else {
            return
        }
        let nowMs = SystemClock().nowTimestampMs()
        let briefAgeMs = max(0, nowMs - service.currentSnapshot().signals.contextBrief.generatedAt)
        if briefAgeMs >= CoreConstants.briefAIFreshnessTTLMs {
            scheduleAIContextBriefRefresh(force: false)
        }
    }

    /// 刷新状态服务中的 system.time 并在强制推送或自然日跨日时同步推送画布。
    private func refreshAndPushSystemTimeIfNeeded(forcePush: Bool) {
        guard let service = stateService else {
            return
        }
        let previousDate = service.currentSnapshot().signals.systemTime.isoDate
        let updated = service.refreshSystemTime()
        if forcePush || updated.isoDate != previousDate {
            bridgeRouter?.pushSignalUpdated(.systemTime(updated))
        }
    }

    /// 监听系统休眠与唤醒通知，在唤醒后同步刷新日期并按休眠时长分别触发排版与简报更新。
    private func installWorkspaceSleepObservers() {
        let center = NSWorkspace.shared.notificationCenter
        let willSleep = center.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.sleepStartedAtMs = SystemClock().nowTimestampMs()
                await self?.rustPluginHost?.setPaused(true)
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

    /// 计算本次系统休眠持续时长，刷新系统时间、恢复非暂停插件子进程并按独立阈值触发自动排版与 AI 简报保鲜。
    private func handleSystemDidWake() {
        let nowMs = SystemClock().nowTimestampMs()
        let durationMs = sleepStartedAtMs.map { max(0, nowMs - $0) } ?? 0
        sleepStartedAtMs = nil
        refreshAndPushSystemTimeIfNeeded(forcePush: true)
        let isGloballyPaused = isSensingPaused || (settingsWindowController?.viewModel.isSensingPaused ?? false)
        if !isGloballyPaused {
            Task { [weak self] in
                await self?.rustPluginHost?.setPaused(false)
            }
        }
        let didAutoPlan = triggerAutoPlanIfEligible(reason: .wakeAfterLongSleep, sleepDurationMs: durationMs)
        if !didAutoPlan, durationMs >= AppConstants.briefWakeRefreshThresholdMs {
            scheduleAIContextBriefRefresh(force: true)
        }
    }

    /// 启动后稍作延迟执行一次开机自动规划，AI 简报改由首轮实时信号落稳后触发避免读到旧快照。
    private func scheduleStartupAutoPlan() {
        startupPlanTask?.cancel()
        startupPlanTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: AppConstants.autoPlanStartupDelayNanos)
            guard !Task.isCancelled, let self else {
                return
            }
            _ = self.triggerAutoPlanIfEligible(reason: .startup)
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
