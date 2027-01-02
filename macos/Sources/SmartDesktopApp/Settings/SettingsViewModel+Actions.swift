// 扩展设置视图模型，封装偏好提交、AI 通道探测、软件更新与诊断复制动作。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM

/// 为 SettingsViewModel 扩展全部业务交互命令与外部回调调度方法。
public extension SettingsViewModel {
    /// 触发本地信号采集器立即刷新、同步最新诊断快照并提供轻量加载与完成反馈。
    func refreshSignalsNow() {
        isRefreshingSignals = true
        sensingRefreshNotice = SettingsText.sensingRefreshedNotice
        onRefreshSignals?()
        refreshDiagnostics()
        signalsRefreshPulseTask?.cancel()
        let pulseNanos = SettingsMetrics.toolbarRefreshPulseMs * AppConstants.nanosecondsPerMillisecond
        signalsRefreshPulseTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: pulseNanos)
            guard !Task.isCancelled, let self else {
                return
            }
            self.isRefreshingSignals = false
        }
    }

    /// 触发原生外观监听器立即重采样系统主题、壁纸与无障碍状态并提供轻量加载反馈。
    func refreshAppearanceNow() {
        isRefreshingAppearance = true
        appearanceRefreshNotice = SettingsText.appearanceRefreshedNotice
        onRefreshAppearance?()
        refreshWallpaperRestoreState()
        appearanceRefreshPulseTask?.cancel()
        let pulseNanos = SettingsMetrics.toolbarRefreshPulseMs * AppConstants.nanosecondsPerMillisecond
        appearanceRefreshPulseTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: pulseNanos)
            guard !Task.isCancelled, let self else {
                return
            }
            self.isRefreshingAppearance = false
        }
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

    /// 异步触发恢复上一张桌面壁纸并更新轻提示文案、语义错误标记与可恢复按钮可用态。
    func restorePreviousWallpaper() {
        guard !isRestoringWallpaper else {
            return
        }
        isRestoringWallpaper = true
        wallpaperNotice = nil
        wallpaperNoticeIsError = false
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            do {
                let restored = try await self.onRestorePreviousWallpaper?() ?? false
                self.wallpaperNoticeIsError = false
                self.wallpaperNotice = restored
                    ? WallpaperSettingsText.restoredNotice
                    : WallpaperSettingsText.restoreEmptyNotice
            } catch let error as SmartDesktopError {
                self.wallpaperNoticeIsError = true
                self.wallpaperNotice = error.userMessage
            } catch {
                self.wallpaperNoticeIsError = true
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

    /// 清除已跳过版本标记并立即发起一次手动版本检查以恢复新版本提醒。
    func restoreSkippedUpdateVersion() {
        var next = preferences
        next.skippedUpdateVersion = nil
        commitPreferences(next)
        checkForUpdatesNow()
    }

    /// 触发手动立即检查 GitHub Releases 最新正式版本。
    func checkForUpdatesNow() {
        onCheckForUpdates?()
    }

    /// 触发下载并校验准备当前发现的新版本安装包。
    func downloadUpdateNow() {
        onDownloadUpdate?()
    }

    /// 取消当前正在进行的更新压缩包下载任务。
    func cancelUpdateDownload() {
        onCancelUpdateDownload?()
    }

    /// 触发原地替换应用包并重启至已校验就绪的新版本。
    func installPreparedUpdateNow() {
        onInstallUpdate?()
    }

    /// 在系统默认浏览器中打开当前新版本或项目 GitHub 发布页。
    func openUpdateReleasePage() {
        onOpenReleasePage?()
    }

    /// 更新单项本地采集器开关、提交偏好并立即刷新诊断在线数。
    func setCollectorFlag(_ keyPath: WritableKeyPath<UserPreferences, Bool>, enabled: Bool) {
        var next = preferences
        next[keyPath: keyPath] = enabled
        commitPreferences(next)
        refreshDiagnostics()
    }

    /// 切换本地模型接口协议，清空过期待选模型列表并在地址为默认占位值时同步切换。
    func setLocalProtocol(_ nextProtocol: LocalLLMProtocol) {
        availableLocalModels = []
        localModelNotice = nil
        localModelNoticeIsError = false
        let defaultEndpoints = Set(LocalLLMProtocol.allCases.map(\.endpointPlaceholder))
        updateAIPreferences { ai in
            let trimmedURL = ai.localBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedURL.isEmpty || defaultEndpoints.contains(trimmedURL) {
                ai.localBaseURL = nextProtocol.endpointPlaceholder
            }
            ai.localProtocol = nextProtocol
        }
    }

    /// 更新 AI 路由偏好字段，仅在 CLI 自定义路径变化时重扫可执行路径并立即提交持久化与网关热重载。
    func updateAIPreferences(_ mutate: (inout AIProviderPreferences) -> Void) {
        var next = preferences
        mutate(&next.ai)
        let cliPathsChanged = next.ai.antigravityPath != preferences.ai.antigravityPath
            || next.ai.codexPath != preferences.ai.codexPath
        commitPreferences(next)
        if cliPathsChanged {
            refreshDetectedCLIPaths()
        }
    }

    /// 将用户输入的新 API Key 写入 macOS Keychain 并同步更新全局与钥匙串就近状态提示。
    func saveGeminiAPIKey(_ rawKey: String) -> Bool {
        let trimmed = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return false
        }
        do {
            try onSaveGeminiAPIKey?(trimmed)
            hasGeminiAPIKey = true
            aiStatusNotice = AppConstants.settingsAIKeySavedNotice
            cloudKeyNotice = AppConstants.settingsAIKeySavedNotice
            cloudKeyNoticeIsError = false
            return true
        } catch {
            aiStatusNotice = error.localizedDescription
            cloudKeyNotice = error.localizedDescription
            cloudKeyNoticeIsError = true
            return false
        }
    }

    /// 从 macOS Keychain 清除已保存的 Google AI Studio API Key 并刷新就近与全局状态提示。
    func deleteGeminiAPIKey() {
        do {
            try onDeleteGeminiAPIKey?()
            hasGeminiAPIKey = false
            aiStatusNotice = AppConstants.settingsAIKeyClearedNotice
            cloudKeyNotice = AppConstants.settingsAIKeyClearedNotice
            cloudKeyNoticeIsError = false
        } catch {
            aiStatusNotice = error.localizedDescription
            cloudKeyNotice = error.localizedDescription
            cloudKeyNoticeIsError = true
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

    /// 异步从当前配置的本地模型端点拉取已安装模型列表并就近更新成功或错误反馈。
    func fetchLocalModels() {
        guard !isLoadingLocalModels else {
            return
        }
        isLoadingLocalModels = true
        aiStatusNotice = nil
        localModelNotice = nil
        localModelNoticeIsError = false
        let currentAI = preferences.ai
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            do {
                let models = try await onFetchLocalModels?(currentAI) ?? []
                availableLocalModels = models
                let message = models.isEmpty
                    ? AppConstants.settingsAILocalModelsEmptyNotice
                    : String(format: AppConstants.settingsAILocalModelsLoadedFormat, models.count)
                aiStatusNotice = message
                localModelNotice = message
                localModelNoticeIsError = false
            } catch let error as SmartDesktopError {
                self.aiStatusNotice = error.userMessage
                self.localModelNotice = error.userMessage
                self.localModelNoticeIsError = true
            } catch {
                aiStatusNotice = error.localizedDescription
                localModelNotice = error.localizedDescription
                localModelNoticeIsError = true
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

    /// 应用最新偏好配置到观察状态、广播偏好同步通知并通知外部持久化与网关热更新回调。
    func commitPreferences(_ next: UserPreferences) {
        guard next != preferences else {
            return
        }
        preferences = next
        onCommitPreferences?(next)
        NotificationCenter.default.post(
            name: Notification.Name(SettingsMetrics.preferencesSyncedNotificationName),
            object: next
        )
    }
}
