// 扩展 SettingsWindowController 绑定设置视图模型的偏好、AI、诊断、更新、插件与记忆回调。
import AppKit
import Foundation
import SmartDesktopCore
import SmartDesktopLLM

/// 为 SettingsWindowController 扩展全部视图模型业务回调转发逻辑。
extension SettingsWindowController {
    /// 将内部视图模型的偏好、工作区与 AI 通道回调转发至控制器对外闭包。
    func bindViewModelCallbacks() {
        viewModel.onCommitPreferences = { [weak self] updated in
            self?.onPreferencesChanged?(updated)
        }
        viewModel.onPickWorkspaceDirectories = { [weak self] in
            self?.presentWorkspaceOpenPanel()
        }
        viewModel.onSaveGeminiAPIKey = { [weak self] key in
            try self?.onSaveGeminiAPIKey?(key)
        }
        viewModel.onDeleteGeminiAPIKey = { [weak self] in
            try self?.onDeleteGeminiAPIKey?()
        }
        viewModel.onTestConnections = { [weak self] in
            await self?.onTestConnections?() ?? []
        }
        viewModel.onFetchLocalModels = { [weak self] prefs in
            try await self?.onFetchLocalModels?(prefs) ?? []
        }
        bindRuntimeCallbacks()
    }

    /// 将诊断导出、剪贴板、向导重开、感知刷新与外观刷新回调转发至外部闭包。
    private func bindRuntimeCallbacks() {
        viewModel.onFetchDiagnostics = { [weak self] in
            self?.onFetchDiagnostics?() ?? .empty
        }
        viewModel.onExportDiagnosticsSummary = { [weak self] in
            self?.onExportDiagnosticsSummary?() ?? ""
        }
        viewModel.onOpenLogsDirectory = { [weak self] in
            self?.onOpenLogsDirectory?()
        }
        viewModel.onCopyToClipboard = { text in
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
        viewModel.onReopenOnboarding = { [weak self] in
            self?.onReopenOnboarding?()
        }
        viewModel.onRefreshSignals = { [weak self] in
            self?.onRefreshSignals?()
        }
        viewModel.onRefreshAppearance = { [weak self] in
            self?.onRefreshAppearance?()
        }
        viewModel.onRestorePreviousWallpaper = { [weak self] in
            try await self?.onRestorePreviousWallpaper?() ?? false
        }
        viewModel.onCheckPreviousWallpaper = { [weak self] in
            await self?.onCheckPreviousWallpaper?() ?? false
        }
        bindUpdateCallbacks()
    }

    /// 将软件更新检查、下载、取消下载、重启安装、跳过版本与打开发布页回调转发至外部闭包。
    private func bindUpdateCallbacks() {
        viewModel.onCheckForUpdates = { [weak self] in
            self?.onCheckForUpdates?()
        }
        viewModel.onDownloadUpdate = { [weak self] in
            self?.onDownloadUpdate?()
        }
        viewModel.onCancelUpdateDownload = { [weak self] in
            self?.onCancelUpdateDownload?()
        }
        viewModel.onInstallUpdate = { [weak self] in
            self?.onInstallUpdate?()
        }
        viewModel.onOpenReleasePage = { [weak self] in
            self?.onOpenReleasePage?()
        }
        viewModel.onVersionSkipped = { [weak self] version in
            self?.onVersionSkipped?(version)
        }
        bindPluginCallbacks()
    }

    /// 将 Rust 插件扫描、工具链探测与托管缓存清理及生命周期操作回调转发至外部闭包。
    private func bindPluginCallbacks() {
        viewModel.onScanLocalPlugins = { [weak self] in
            await self?.onScanLocalPlugins?() ?? ([], .unavailable())
        }
        viewModel.onRedetectToolchain = { [weak self] in
            await self?.onRedetectToolchain?() ?? (.unavailable(), 0)
        }
        viewModel.onCleanManagedToolchain = { [weak self] in
            guard let handler = self?.onCleanManagedToolchain else {
                throw SmartDesktopError.internalError(AppConstants.bridgePluginHostUnavailableMessage)
            }
            return try await handler()
        }
        viewModel.onFetchManagedToolchainDiskUsage = { [weak self] in
            await self?.onFetchManagedToolchainDiskUsage?() ?? 0
        }
        viewModel.onApprovePlugin = { [weak self] id in
            guard let handler = self?.onApprovePlugin else {
                throw SmartDesktopError.internalError(AppConstants.bridgePluginHostUnavailableMessage)
            }
            return try await handler(id)
        }
        viewModel.onSetPluginEnabled = { [weak self] id, enabled in
            guard let handler = self?.onSetPluginEnabled else {
                throw SmartDesktopError.internalError(AppConstants.bridgePluginHostUnavailableMessage)
            }
            return try await handler(id, enabled)
        }
        viewModel.onRemovePlugin = { [weak self] id in
            try await self?.onRemovePlugin?(id)
        }
        viewModel.onOpenPluginsDirectory = { [weak self] in
            self?.onOpenPluginsDirectory?()
        }
        bindMemoryCallbacks()
    }

    /// 将 AI 偏好记忆读取、单条删除与一键清空回调转发至外部状态服务闭包。
    private func bindMemoryCallbacks() {
        viewModel.onFetchUserMemories = { [weak self] in
            self?.onFetchUserMemories?() ?? []
        }
        viewModel.onDeleteUserMemory = { [weak self] key in
            try self?.onDeleteUserMemory?(key) ?? []
        }
        viewModel.onClearUserMemories = { [weak self] in
            try self?.onClearUserMemories?() ?? []
        }
    }
}
