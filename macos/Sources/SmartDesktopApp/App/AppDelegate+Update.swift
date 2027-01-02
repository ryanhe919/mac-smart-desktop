// 扩展 AppDelegate 装配应用更新服务、绑定菜单栏与设置页更新回调及管理自动检查周期。
import AppKit
import Foundation
import SmartDesktopCore

/// 为 AppDelegate 扩展版本发布检查、状态栏与设置面板更新同步及后台周期检查调度能力。
extension AppDelegate {
    /// 装配默认配置的原生应用更新服务实例并绑定当前运行包的代码签名核验路径。
    func assembleUpdateService() {
        let currentBundleURL = Bundle.main.bundleURL
        updateService = AppUpdateService(
            bundleURL: currentBundleURL,
            installer: MacOSBundleUpdateInstaller(currentBundleURL: currentBundleURL)
        )
    }

    /// 绑定更新服务状态变更、重启退出、菜单栏检查入口与设置面板全部更新交互回调。
    func bindUpdateCallbacks() {
        guard let service = updateService else {
            return
        }
        let canSelfInstall = service.canSelfInstallUpdate
        settingsWindowController?.updateAppUpdateStatus(
            service.status,
            canSelfInstall: canSelfInstall,
            failureStage: service.lastFailureStage,
            failedRelease: service.lastFailedRelease
        )
        service.onStatusChanged = { [weak self] nextStatus in
            self?.handleUpdateStatusChanged(nextStatus)
        }
        service.onTerminateForRelaunch = {
            NSApplication.shared.terminate(nil)
        }
        statusBarController?.onCheckForUpdates = { [weak self] in
            self?.handleStatusBarCheckForUpdates()
        }
        settingsWindowController?.viewModel.onCheckForUpdates = { [weak self] in
            self?.triggerManualUpdateCheck()
        }
        settingsWindowController?.viewModel.onDownloadUpdate = { [weak self] in
            self?.updateService?.startDownloadAndPrepare()
        }
        settingsWindowController?.viewModel.onCancelUpdateDownload = { [weak self] in
            self?.updateService?.cancelDownload()
        }
        settingsWindowController?.viewModel.onInstallUpdate = { [weak self] in
            _ = self?.updateService?.installPreparedUpdateAndRelaunch()
        }
        settingsWindowController?.viewModel.onOpenReleasePage = { [weak self] in
            self?.updateService?.openReleasePage()
        }
        settingsWindowController?.viewModel.onVersionSkipped = { [weak self] version in
            self?.updateService?.markVersionSkipped(version)
        }
    }

    /// 在非无头与非测试环境下按持久化用户偏好启动后台自动静默更新检查。
    func startUpdateRuntime() {
        guard !NativeHapticFeedback.isHeadlessOrTestingEnvironment() else {
            return
        }
        updateService?.startAutomaticChecks(
            isEnabled: { [weak self] in
                self?.stateService?.currentPreferences().autoCheckUpdates ?? true
            },
            skippedVersion: { [weak self] in
                self?.stateService?.currentPreferences().skippedUpdateVersion
            }
        )
    }

    /// 在应用退出时停止后台自动检查更新定时任务。
    func teardownUpdateRuntime() {
        updateService?.stopAutomaticChecks()
    }

    /// 将最新更新状态同步至设置窗口并按新版本可用状态刷新菜单栏条目文案。
    private func handleUpdateStatusChanged(_ status: AppUpdateStatus) {
        let canSelfInstall = updateService?.canSelfInstallUpdate ?? false
        settingsWindowController?.updateAppUpdateStatus(
            status,
            canSelfInstall: canSelfInstall,
            failureStage: updateService?.lastFailureStage,
            failedRelease: updateService?.lastFailedRelease
        )
        statusBarController?.updateAvailableVersion(menuBarAvailableVersion(for: status))
    }

    /// 响应菜单栏点击检查更新条目，先退出 HUD 态再前置打开通用设置页并滚至更新区后触发手动检查。
    private func handleStatusBarCheckForUpdates() {
        dismissHUDForNativeWindowIfNeeded()
        settingsWindowController?.showWindow(tab: .general, scrollToUpdate: true)
        triggerManualUpdateCheck()
    }

    /// 异步触发一次忽略跳过版本限制的手动版本检查。
    private func triggerManualUpdateCheck() {
        Task { @MainActor [weak self] in
            await self?.updateService?.checkForUpdates(manual: true)
        }
    }

    /// 从更新状态机中提取需在菜单栏高亮提示的新版本号文本。
    private func menuBarAvailableVersion(for status: AppUpdateStatus) -> String? {
        switch status {
        case let .available(release), let .readyToInstall(release, _):
            release.version.description
        default:
            nil
        }
    }
}
