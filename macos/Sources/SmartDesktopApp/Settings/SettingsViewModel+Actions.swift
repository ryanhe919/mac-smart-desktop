// 扩展设置视图模型，封装权限检测与引导、偏好提交、AI 通道探测与诊断复制动作。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM

/// 为 SettingsViewModel 扩展全部业务交互命令与外部回调调度方法。
public extension SettingsViewModel {
    /// 执行零弹窗的被动静默权限检测并刷新全页权限快照与徽章计数。
    func refreshPermissions() {
        isRefreshingPermissions = true
        let snapshot = permissionService.refreshSnapshot(probedFolderStates: probedFolderStates)
        permissions = snapshot
        isRefreshingPermissions = false
        scheduleSilentBackgroundAutomationProbes(for: snapshot)
    }

    /// 仅在用户显式点击时执行单项权限的主动单步授权请求并在结束后静默刷新状态。
    func requestPermission(_ id: SystemPermissionID) {
        guard requestingPermissionId == nil else {
            return
        }
        if id.supportsSilentBackgroundWakeup {
            backgroundPermissionProbeTask?.cancel()
            backgroundPermissionProbeTask = nil
        }
        let currentState = permissions.state(for: id)
        requestingPermissionId = id
        let service = permissionService
        Task { @MainActor [weak self] in
            let updatedState = await service.requestPermission(id, currentState: currentState)
            guard let self else {
                return
            }
            if id.isProtectedFolder {
                probedFolderStates[id] = updatedState
            }
            requestingPermissionId = nil
            refreshPermissions()
        }
    }

    /// 直接打开指定权限对应的 macOS 系统设置隐私子页面。
    func openPermissionSettings(for id: SystemPermissionID) {
        permissionService.openSystemSettings(for: id)
    }

    /// 按必需至推荐至联动应用顺位执行下一步单步引导授权并更新轻量反馈提示。
    func runGuidedPermissionStep() {
        guard let nextId = permissions.nextGuidedPermissionId else {
            permissionGuideNotice = PermissionConstants.hero.doneMsg
            return
        }
        permissionGuideNotice = String(format: PermissionConstants.hero.nextFmt, nextId.title)
        requestPermission(nextId)
    }

    /// 触发本地信号采集器立即刷新并同步更新最新诊断快照。
    func refreshSignalsNow() {
        onRefreshSignals?()
        refreshDiagnostics()
    }

    /// 触发原生外观监听器立即重采样系统主题、壁纸与无障碍状态。
    func refreshAppearanceNow() {
        onRefreshAppearance?()
        refreshWallpaperRestoreState()
    }

    /// 更新美化终检不搭配时自动生图替换壁纸开关并立即提交偏好变更。
    func setAutoReplaceWallpaperOnBeautify(_ enabled: Bool) {
        var next = preferences
        next.autoReplaceWallpaperOnBeautify = enabled
        commitPreferences(next)
    }

    /// 异步刷新当前是否记录有可一键恢复的上一张桌面壁纸状态。
    func refreshWallpaperRestoreState() {
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            self.canRestorePreviousWallpaper = await self.onCheckPreviousWallpaper?() ?? false
        }
    }

    /// 异步触发恢复上一张桌面壁纸并更新轻提示文案与可恢复按钮可用态。
    func restorePreviousWallpaper() {
        guard !isRestoringWallpaper else {
            return
        }
        isRestoringWallpaper = true
        wallpaperNotice = nil
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            do {
                let restored = try await self.onRestorePreviousWallpaper?() ?? false
                self.wallpaperNotice = restored
                    ? WallpaperSettingsText.restoredNotice
                    : WallpaperSettingsText.restoreEmptyNotice
            } catch let error as SmartDesktopError {
                self.wallpaperNotice = error.userMessage
            } catch {
                self.wallpaperNotice = error.localizedDescription
            }
            self.canRestorePreviousWallpaper = await self.onCheckPreviousWallpaper?() ?? false
            self.isRestoringWallpaper = false
        }
    }

    /// 重新探测本机 Antigravity 与 Codex CLI 可执行文件的实际绝对路径。
    func refreshDetectedCLIPaths(locator: CLIBinaryLocator = CLIBinaryLocator()) {
        resolvedAntigravityPath = locator.locate(
            binaryName: LLMConstants.antigravityBinaryName,
            customPath: preferences.ai.antigravityPath
        )
        resolvedCodexPath = locator.locate(
            binaryName: LLMConstants.codexBinaryName,
            customPath: preferences.ai.codexPath
        )
    }

    /// 添加不重复的规范化工作区路径并立即提交偏好变更。
    func addWorkspacePaths(_ paths: [String]) {
        var next = preferences
        var changed = false
        for rawPath in paths {
            let normalized = URL(fileURLWithPath: rawPath).standardizedFileURL.path
            if !normalized.isEmpty, !next.workspaceRoots.contains(normalized) {
                next.workspaceRoots.append(normalized)
                changed = true
            }
        }
        if changed {
            commitPreferences(next)
        }
    }

    /// 从工作区列表中移除指定路径并立即提交偏好变更。
    func removeWorkspacePath(_ path: String) {
        var next = preferences
        next.workspaceRoots.removeAll { $0 == path }
        commitPreferences(next)
    }

    /// 更新默认代码编辑器偏好并将空标记映射为自动探测空值。
    func setPreferredEditorTag(_ tag: String) {
        var next = preferences
        next.preferredEditorId = tag.isEmpty ? nil : tag
        commitPreferences(next)
    }

    /// 更新全局 HUD 快捷键预设并立即提交偏好变更。
    func setHotKeyPreset(_ preset: HUDHotKeyPreset) {
        var next = preferences
        next.hudHotKeyPreset = preset
        commitPreferences(next)
    }

    /// 从登录项服务同步当前开机自启开关、待系统批准标记与引导提示文案。
    func refreshLaunchAtLoginStatus() {
        applyLaunchAtLoginStatus(launchAtLoginService.status)
    }

    /// 切换登录时自动启动状态，处理待批准提示并在调用失败时回滚开关与展示轻量错误提示。
    func setLaunchAtLogin(_ enabled: Bool) {
        launchAtLoginNotice = nil
        do {
            let updatedStatus = try launchAtLoginService.setEnabled(enabled)
            applyLaunchAtLoginStatus(updatedStatus)
        } catch let domainError as SmartDesktopError {
            applyLaunchAtLoginStatus(launchAtLoginService.status)
            launchAtLoginNotice = domainError.userMessage
        } catch {
            applyLaunchAtLoginStatus(launchAtLoginService.status)
            launchAtLoginNotice = error.localizedDescription
        }
    }

    /// 打开 macOS 系统设置的登录项管理页面以供用户批准开机自启。
    func openLoginItemsSettings() {
        launchAtLoginService.openSystemSettingsLoginItems()
    }

    /// 更新当前已连接显示器标识与名称列表供多屏选择器展示。
    func updateAvailableDisplays(_ displays: [(id: UInt32, name: String)]) {
        availableDisplays = displays
    }

    /// 从无头显示器描述符列表同步当前可选显示器标识与名称列表。
    func updateAvailableDisplays(from screens: [ScreenDescriptor]) {
        availableDisplays = screens.map { (id: $0.displayId, name: $0.name) }
    }

    /// 更新全局一键隐身快捷键预设并立即提交偏好变更。
    func setStealthHotKeyPreset(_ preset: StealthHotKeyPreset) {
        var next = preferences
        next.stealthHotKeyPreset = preset
        commitPreferences(next)
    }

    /// 更新外接镜像或投屏时自动隐身开关并立即提交偏好变更。
    func setAutoHideOnMirroring(_ enabled: Bool) {
        var next = preferences
        next.autoHideOnMirroring = enabled
        commitPreferences(next)
    }

    /// 更新 HUD 浮现是否跟随当前鼠标所在显示器的策略并立即提交偏好变更。
    func setHUDFollowsMouseScreen(_ enabled: Bool) {
        var next = preferences
        next.hudFollowsMouseScreen = enabled
        commitPreferences(next)
    }

    /// 更新桌面画布优先绑定的显示器标识并立即提交偏好变更。
    func setPreferredDisplayId(_ displayId: UInt32?) {
        var next = preferences
        next.preferredDisplayId = displayId
        commitPreferences(next)
    }

    /// 更新后台静默自动检查新版本开关并立即提交偏好变更。
    func setAutoCheckUpdates(_ enabled: Bool) {
        var next = preferences
        next.autoCheckUpdates = enabled
        commitPreferences(next)
    }

    /// 记录当前发现的可更新版本为已跳过版本，提交偏好并通知更新服务同步状态。
    func skipAvailableUpdateVersion() {
        guard case let .available(release) = updateStatus else {
            return
        }
        let versionText = release.version.description
        var next = preferences
        next.skippedUpdateVersion = versionText
        commitPreferences(next)
        onVersionSkipped?(versionText)
    }

    /// 触发手动立即检查 GitHub Releases 最新正式版本。
    func checkForUpdatesNow() {
        onCheckForUpdates?()
    }

    /// 触发下载并校验准备当前发现的新版本安装包。
    func downloadUpdateNow() {
        onDownloadUpdate?()
    }

    /// 触发原地替换应用包并重启至已校验就绪的新版本。
    func installPreparedUpdateNow() {
        onInstallUpdate?()
    }

    /// 在系统默认浏览器中打开当前新版本或项目 GitHub 发布页。
    func openUpdateReleasePage() {
        onOpenReleasePage?()
    }

    /// 更新单项本地采集器开关并立即提交偏好变更。
    func setCollectorFlag(_ keyPath: WritableKeyPath<UserPreferences, Bool>, enabled: Bool) {
        var next = preferences
        next[keyPath: keyPath] = enabled
        commitPreferences(next)
    }

    /// 更新 AI 路由偏好字段、刷新 CLI 路径探测并立即提交持久化与网关热重载。
    func updateAIPreferences(_ mutate: (inout AIProviderPreferences) -> Void) {
        var next = preferences
        mutate(&next.ai)
        commitPreferences(next)
        refreshDetectedCLIPaths()
    }

    /// 将用户输入的新 API Key 写入 macOS Keychain 并更新非明文就绪状态提示。
    func saveGeminiAPIKey(_ rawKey: String) -> Bool {
        let trimmed = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return false
        }
        do {
            try onSaveGeminiAPIKey?(trimmed)
            hasGeminiAPIKey = true
            aiStatusNotice = AppConstants.settingsAIKeySavedNotice
            return true
        } catch {
            aiStatusNotice = error.localizedDescription
            return false
        }
    }

    /// 从 macOS Keychain 清除已保存的 Google AI Studio API Key 并刷新状态提示。
    func deleteGeminiAPIKey() {
        do {
            try onDeleteGeminiAPIKey?()
            hasGeminiAPIKey = false
            aiStatusNotice = AppConstants.settingsAIKeyClearedNotice
        } catch {
            aiStatusNotice = error.localizedDescription
        }
    }

    /// 异步触发全部四个 AI 通道连通性检测并更新实时健康状态列表。
    func runConnectionTests() {
        guard !isCheckingHealth else {
            return
        }
        isCheckingHealth = true
        aiStatusNotice = nil
        refreshDetectedCLIPaths()
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            let results = await onTestConnections?() ?? []
            providerHealths = results
            isCheckingHealth = false
        }
    }

    /// 异步从当前配置的本地模型端点拉取已安装模型列表供用户点选。
    func fetchLocalModels() {
        guard !isLoadingLocalModels else {
            return
        }
        isLoadingLocalModels = true
        aiStatusNotice = nil
        let currentAI = preferences.ai
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            do {
                let models = try await onFetchLocalModels?(currentAI) ?? []
                availableLocalModels = models
                aiStatusNotice = models.isEmpty
                    ? AppConstants.settingsAILocalModelsEmptyNotice
                    : String(format: AppConstants.settingsAILocalModelsLoadedFormat, models.count)
            } catch let error as SmartDesktopError {
                self.aiStatusNotice = error.userMessage
            } catch {
                aiStatusNotice = error.localizedDescription
            }
            isLoadingLocalModels = false
        }
    }

    /// 立即拉取最新开发者诊断快照供诊断分页展示。
    func refreshDiagnostics() {
        diagnostics = onFetchDiagnostics?() ?? .empty
        diagnosticsNotice = nil
    }

    /// 在 Finder 中打开本地持久化运行日志目录。
    func openLogsDirectory() {
        onOpenLogsDirectory?()
    }

    /// 导出脱敏诊断排查摘要并复制到剪贴板，同时触发持续 1500ms 的已复制反馈。
    func copyRedactedDiagnosticsSummary() {
        let summary = onExportDiagnosticsSummary?() ?? ""
        onCopyToClipboard?(summary)
        diagnosticsNotice = AppConstants.diagnosticsCopiedNotice
        isDiagnosticsCopied = true
        copyResetTask?.cancel()
        let delayNanos = SettingsMetrics.timing.copyMs * AppConstants.nanosecondsPerMillisecond
        copyResetTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: delayNanos)
            guard !Task.isCancelled else {
                return
            }
            self?.isDiagnosticsCopied = false
        }
    }

    /// 为未运行的无界面系统服务安排静默后台唤醒探测并在完成后合并刷新权限快照。
    private func scheduleSilentBackgroundAutomationProbes(for snapshot: SystemPermissionSnapshot) {
        let pendingIds = SystemPermissionID.allCases.filter {
            $0.supportsSilentBackgroundWakeup && snapshot.state(for: $0) == .targetNotRunning
        }
        backgroundPermissionProbeTask?.cancel()
        backgroundPermissionProbeTask = nil
        guard !pendingIds.isEmpty else {
            return
        }
        let service = permissionService
        backgroundPermissionProbeTask = Task { @MainActor [weak self] in
            for id in pendingIds {
                let resolved = await service.probeBackgroundAutomationPassively(for: id)
                guard !Task.isCancelled, let self else {
                    return
                }
                if let resolved {
                    self.applyBackgroundPermissionProbeResult(resolved, for: id)
                }
            }
            if !Task.isCancelled {
                self?.backgroundPermissionProbeTask = nil
            }
        }
    }

    /// 将单个无界面系统服务的后台静默探测结果合并写入当前最新权限快照。
    private func applyBackgroundPermissionProbeResult(
        _ state: SystemPermissionState,
        for id: SystemPermissionID
    ) {
        var mergedStates = permissions.states
        mergedStates[id] = state
        permissions = SystemPermissionSnapshot(
            states: mergedStates,
            refreshedAtMs: SystemClock().nowTimestampMs()
        )
    }

    /// 应用最新偏好配置到观察状态并通知外部持久化与网关热更新回调。
    private func commitPreferences(_ next: UserPreferences) {
        guard next != preferences else {
            return
        }
        preferences = next
        onCommitPreferences?(next)
    }
}
