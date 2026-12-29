// 管理单实例原生 SwiftUI 设置窗口生命周期、工作区目录弹窗与 AI 通道配置回调。
import AppKit
import SmartDesktopCore
import SmartDesktopLLM
import SwiftUI

/// 管理单实例原生 SwiftUI 设置窗口的展示、目录选择弹窗及配置与 AI 检测回调。
@MainActor
public final class SettingsWindowController {
    public let viewModel: SettingsViewModel
    public var onPreferencesChanged: ((UserPreferences) -> Void)?
    public var onSaveGeminiAPIKey: ((String) throws -> Void)?
    public var onDeleteGeminiAPIKey: (() throws -> Void)?
    public var onTestConnections: (() async -> [ProviderHealth])?
    public var onFetchLocalModels: ((AIProviderPreferences) async throws -> [String])?
    public var onFetchDiagnostics: (() -> DiagnosticsSnapshot)?
    public var onExportDiagnosticsSummary: (() -> String)?
    public var onReopenOnboarding: (() -> Void)?
    private var window: NSWindow?

    /// 使用初始主题状态、窗口模式、用户偏好与密钥存在状态初始化设置窗口控制器。
    public init(
        theme: ThemeState = .defaultDark,
        windowMode: WindowMode = .desktop,
        preferences: UserPreferences = .defaultPreferences(),
        hasGeminiAPIKey: Bool = false
    ) {
        viewModel = SettingsViewModel(
            theme: theme,
            windowMode: windowMode,
            preferences: preferences,
            hasGeminiAPIKey: hasGeminiAPIKey
        )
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
        viewModel.onFetchDiagnostics = { [weak self] in
            self?.onFetchDiagnostics?() ?? .empty
        }
        viewModel.onExportDiagnosticsSummary = { [weak self] in
            self?.onExportDiagnosticsSummary?() ?? ""
        }
        viewModel.onCopyToClipboard = { text in
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
        viewModel.onReopenOnboarding = { [weak self] in
            self?.onReopenOnboarding?()
        }
    }

    /// 刷新 CLI 探测与诊断状态并激活前置展示原生设置窗口。
    public func showWindow() {
        viewModel.refreshDetectedCLIPaths()
        viewModel.refreshDiagnostics()
        let targetWindow = ensureWindow()
        NSApplication.shared.activate()
        targetWindow.center()
        targetWindow.makeKeyAndOrderFront(nil)
    }

    /// 将最新采样的主题状态同步到设置窗口展示模型。
    public func updateTheme(_ theme: ThemeState) {
        viewModel.theme = theme
    }

    /// 将最新窗口双态模式同步到设置窗口展示模型。
    public func updateWindowMode(_ mode: WindowMode) {
        viewModel.windowMode = mode
    }

    /// 将菜单栏感知暂停状态同步到设置窗口展示模型。
    public func updateSensingPaused(_ paused: Bool) {
        viewModel.isSensingPaused = paused
    }

    /// 将最新持久化的用户偏好同步到设置窗口展示模型并刷新 CLI 探测路径。
    public func updatePreferences(_ preferences: UserPreferences) {
        viewModel.preferences = preferences
        viewModel.refreshDetectedCLIPaths()
    }

    /// 更新设置窗口展示的 Keychain 云端密钥配置存在状态。
    public func updateHasGeminiAPIKey(_ hasKey: Bool) {
        viewModel.hasGeminiAPIKey = hasKey
    }

    /// 调起系统原生 NSOpenPanel 选择一个或多个工作区项目目录。
    public func presentWorkspaceOpenPanel() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.canCreateDirectories = false
        panel.message = AppConstants.settingsWorkspacePanelMessage
        panel.prompt = AppConstants.settingsWorkspacePanelPrompt
        if let hostWindow = window {
            panel.beginSheetModal(for: hostWindow) { [weak self] response in
                guard response == .OK else {
                    return
                }
                Task { @MainActor in
                    self?.viewModel.addWorkspacePaths(panel.urls.map(\.path))
                }
            }
            return
        }
        if panel.runModal() == .OK {
            viewModel.addWorkspacePaths(panel.urls.map(\.path))
        }
    }

    /// 懒加载并复用承载 SwiftUI 设置主视图的标准原生窗口。
    private func ensureWindow() -> NSWindow {
        if let existing = window {
            return existing
        }
        let rect = NSRect(
            x: 0,
            y: 0,
            width: AppConstants.settingsWindowWidth,
            height: AppConstants.settingsWindowHeight
        )
        let newWindow = NSWindow(
            contentRect: rect,
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        newWindow.title = AppConstants.settingsWindowTitle
        newWindow.titlebarAppearsTransparent = true
        newWindow.isReleasedWhenClosed = false
        newWindow.contentView = NSHostingView(rootView: SettingsRootView(viewModel: viewModel))
        window = newWindow
        return newWindow
    }
}
