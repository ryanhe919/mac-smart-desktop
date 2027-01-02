// 扩展 SettingsViewModel 封装 Rust 插件扫描、批准、启停、移除、打开目录与工具链命令复制动作。
import Foundation
import SmartDesktopCore

/// 为 SettingsViewModel 扩展 Rust 插件设置页的全部交互状态更新与外部回调调度能力。
public extension SettingsViewModel {
    /// 同步最新 Rust 插件摘要列表、本机工具链状态与可选托管缓存占用到设置视图模型。
    func updatePluginState(
        plugins: [RustPluginSummary],
        toolchain: RustToolchainStatus,
        managedDiskUsageBytes: Int64? = nil
    ) {
        rustPlugins = plugins
        rustToolchain = toolchain
        if let managedDiskUsageBytes {
            managedToolchainDiskUsageBytes = max(0, managedDiskUsageBytes)
        }
    }

    /// 返回面向设置页展示的托管工具链及缓存格式化磁盘占用文案。
    var formattedManagedToolchainDiskUsage: String {
        guard managedToolchainDiskUsageBytes > 0 else {
            return RustPluginSettingsText.toolchainManagedCacheEmpty
        }
        let bytes = Double(managedToolchainDiskUsageBytes)
        if bytes >= RustPluginSettingsText.toolchainDiskUsageBytesPerMB {
            let megabytes = bytes / RustPluginSettingsText.toolchainDiskUsageBytesPerMB
            return String(format: RustPluginSettingsText.toolchainDiskUsageMBFormat, megabytes)
        }
        let kilobytes = max(1.0, bytes / RustPluginSettingsText.toolchainDiskUsageBytesPerKB)
        return String(format: RustPluginSettingsText.toolchainDiskUsageKBFormat, kilobytes)
    }

    /// 异步刷新本地托管工具链与共享 Cargo 缓存目录的当前磁盘占用字节数。
    func refreshManagedToolchainDiskUsage() {
        guard let fetcher = onFetchManagedToolchainDiskUsage else {
            return
        }
        Task { @MainActor [weak self] in
            let bytes = await fetcher()
            self?.managedToolchainDiskUsageBytes = max(0, bytes)
        }
    }

    /// 异步重新执行四级 Rust 工具链探测并在工具链卡片就近反馈结果，与扫描清理操作互斥。
    func redetectRustToolchain() {
        guard !isRedetectingToolchain, !isCleaningManagedToolchain, !isScanningPlugins else {
            return
        }
        isRedetectingToolchain = true
        toolchainNotice = nil
        toolchainNoticeIsError = false
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            if let result = await onRedetectToolchain?() {
                rustToolchain = result.toolchain
                managedToolchainDiskUsageBytes = max(0, result.diskUsageBytes)
                toolchainNotice = result.toolchain.available
                    ? RustPluginSettingsText.toolchainRedetectedReadyNotice
                    : RustPluginSettingsText.toolchainRedetectedMissingNotice
                toolchainNoticeIsError = !result.toolchain.available
            }
            isRedetectingToolchain = false
        }
    }

    /// 异步一键清理本地托管 Rust 工具链及共享 Cargo 缓存并就近更新成功或错误语义提示。
    func cleanManagedToolchainCache() {
        guard !isCleaningManagedToolchain, !isRedetectingToolchain, !isScanningPlugins, pluginBusyId == nil else {
            return
        }
        isCleaningManagedToolchain = true
        toolchainNotice = nil
        toolchainNoticeIsError = false
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            do {
                if let result = try await onCleanManagedToolchain?() {
                    rustToolchain = result.toolchain
                    managedToolchainDiskUsageBytes = max(0, result.diskUsageBytes)
                    toolchainNotice = RustPluginSettingsText.toolchainCacheCleanedNotice
                    toolchainNoticeIsError = false
                }
            } catch let error as SmartDesktopError {
                toolchainNotice = error.userMessage
                toolchainNoticeIsError = true
            } catch {
                toolchainNotice = error.localizedDescription
                toolchainNoticeIsError = true
            }
            isCleaningManagedToolchain = false
        }
    }

    /// 切换开发者自动批准并运行 AI 编译 Rust 插件开关并立即持久化偏好。
    func setAutoApproveAIPlugins(_ enabled: Bool) {
        var next = preferences
        next.autoApproveAIPlugins = enabled
        guard next != preferences else {
            return
        }
        preferences = next
        onCommitPreferences?(next)
    }

    /// 将标准 rustup 安装命令复制到系统剪贴板并展示短暂已复制反馈。
    func copyRustInstallHint() {
        onCopyToClipboard?(rustToolchain.installHint)
        isInstallHintCopied = true
        installHintCopyResetTask?.cancel()
        let delayNanos = SettingsMetrics.timing.copyMs * AppConstants.nanosecondsPerMillisecond
        installHintCopyResetTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: delayNanos)
            guard !Task.isCancelled else {
                return
            }
            self?.isInstallHintCopied = false
        }
    }

    /// 异步触发重新探测本机 Rust 工具链并扫描编译本地 Plugins 目录，与工具链清理和单卡变更互斥。
    func scanLocalPlugins() {
        guard !isScanningPlugins, !isRedetectingToolchain, !isCleaningManagedToolchain, pluginBusyId == nil else {
            return
        }
        isScanningPlugins = true
        pluginNotice = nil
        pluginNoticeIsError = false
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            if let result = await onScanLocalPlugins?() {
                rustPlugins = result.plugins
                rustToolchain = result.toolchain
                pluginNotice = String(format: RustPluginSettingsText.scanDoneFormat, result.plugins.count)
                pluginNoticeIsError = false
            }
            isScanningPlugins = false
        }
    }

    /// 异步批准指定待审核 Rust 插件并立即拉起运行，并发忙态下自动互斥保护。
    func approvePlugin(id: String) {
        guard pluginBusyId == nil, !isScanningPlugins, !isCleaningManagedToolchain else {
            return
        }
        pluginBusyId = id
        pluginNotice = nil
        pluginNoticeIsError = false
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            do {
                if let updated = try await onApprovePlugin?(id) {
                    replacePluginSummary(updated)
                }
            } catch let error as SmartDesktopError {
                pluginNotice = error.userMessage
                pluginNoticeIsError = true
            } catch {
                pluginNotice = error.localizedDescription
                pluginNoticeIsError = true
            }
            pluginBusyId = nil
        }
    }

    /// 异步切换已批准 Rust 插件的启用或停用状态，并发忙态下自动互斥保护。
    func setPluginEnabled(id: String, enabled: Bool) {
        guard pluginBusyId == nil, !isScanningPlugins, !isCleaningManagedToolchain else {
            return
        }
        pluginBusyId = id
        pluginNotice = nil
        pluginNoticeIsError = false
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            do {
                if let updated = try await onSetPluginEnabled?(id, enabled) {
                    replacePluginSummary(updated)
                }
            } catch let error as SmartDesktopError {
                pluginNotice = error.userMessage
                pluginNoticeIsError = true
            } catch {
                pluginNotice = error.localizedDescription
                pluginNoticeIsError = true
            }
            pluginBusyId = nil
        }
    }

    /// 异步停止并彻底移除指定 Rust 插件及其磁盘目录，并发忙态下自动互斥保护。
    func removePlugin(id: String) {
        guard pluginBusyId == nil, !isScanningPlugins, !isCleaningManagedToolchain else {
            return
        }
        pluginBusyId = id
        pluginNotice = nil
        pluginNoticeIsError = false
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            do {
                try await onRemovePlugin?(id)
                rustPlugins.removeAll { $0.id == id }
            } catch let error as SmartDesktopError {
                pluginNotice = error.userMessage
                pluginNoticeIsError = true
            } catch {
                pluginNotice = error.localizedDescription
                pluginNoticeIsError = true
            }
            pluginBusyId = nil
        }
    }

    /// 在 Finder 中打开本地 SmartDesktop Plugins 目录。
    func openPluginsDirectory() {
        onOpenPluginsDirectory?()
    }

    /// 在本地列表中原地替换单条更新后的插件摘要记录。
    private func replacePluginSummary(_ updated: RustPluginSummary) {
        if let index = rustPlugins.firstIndex(where: { $0.id == updated.id }) {
            rustPlugins[index] = updated
        } else {
            rustPlugins.append(updated)
        }
    }
}
