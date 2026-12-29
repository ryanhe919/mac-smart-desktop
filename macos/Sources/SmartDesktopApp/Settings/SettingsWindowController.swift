// 管理原生 SwiftUI 设置窗口生命周期、工作区目录选择弹窗与用户偏好双向同步。
import AppKit
import Observation
import SmartDesktopCore
import SwiftUI

/// 为原生设置面板提供可观察的实时主题、窗口模式、感知状态与强类型用户偏好模型。
@MainActor
@Observable
public final class SettingsViewModel {
    public var theme: ThemeState
    public var windowMode: WindowMode
    public var isSensingPaused: Bool
    public var preferences: UserPreferences
    public var onCommitPreferences: ((UserPreferences) -> Void)?
    public var onPickWorkspaceDirectories: (() -> Void)?

    /// 使用初始主题、窗口模式、感知状态与用户偏好创建设置视图模型。
    public init(
        theme: ThemeState,
        windowMode: WindowMode,
        isSensingPaused: Bool = false,
        preferences: UserPreferences = .defaultPreferences()
    ) {
        self.theme = theme
        self.windowMode = windowMode
        self.isSensingPaused = isSensingPaused
        self.preferences = preferences
    }

    /// 添加不重复的规范化工作区路径并立即提交偏好变更。
    public func addWorkspacePaths(_ paths: [String]) {
        var next = preferences
        var changed = false
        for rawPath in paths {
            let normalized = URL(fileURLWithPath: rawPath).standardizedFileURL.path
            if !normalized.isEmpty && !next.workspaceRoots.contains(normalized) {
                next.workspaceRoots.append(normalized)
                changed = true
            }
        }
        if changed {
            commitPreferences(next)
        }
    }

    /// 从工作区列表中移除指定路径并立即提交偏好变更。
    public func removeWorkspacePath(_ path: String) {
        var next = preferences
        next.workspaceRoots.removeAll { $0 == path }
        commitPreferences(next)
    }

    /// 更新默认代码编辑器偏好并将空标记映射为自动探测空值。
    public func setPreferredEditorTag(_ tag: String) {
        var next = preferences
        next.preferredEditorId = tag.isEmpty ? nil : tag
        commitPreferences(next)
    }

    /// 更新全局 HUD 快捷键预设并立即提交偏好变更。
    public func setHotKeyPreset(_ preset: HUDHotKeyPreset) {
        var next = preferences
        next.hudHotKeyPreset = preset
        commitPreferences(next)
    }

    /// 更新单项本地采集器开关并立即提交偏好变更。
    public func setCollectorFlag(_ keyPath: WritableKeyPath<UserPreferences, Bool>, enabled: Bool) {
        var next = preferences
        next[keyPath: keyPath] = enabled
        commitPreferences(next)
    }

    /// 应用最新偏好配置到观察状态并通知外部持久化与采集协调回调。
    private func commitPreferences(_ next: UserPreferences) {
        guard next != preferences else {
            return
        }
        preferences = next
        onCommitPreferences?(next)
    }
}

/// 管理单实例原生 SwiftUI 设置窗口的展示、目录选择弹窗及配置更新回调。
@MainActor
public final class SettingsWindowController {
    public let viewModel: SettingsViewModel
    public var onPreferencesChanged: ((UserPreferences) -> Void)?
    private var window: NSWindow?

    /// 使用初始主题状态、窗口模式与用户偏好初始化原生设置窗口控制器。
    public init(
        theme: ThemeState = .defaultDark,
        windowMode: WindowMode = .desktop,
        preferences: UserPreferences = .defaultPreferences()
    ) {
        viewModel = SettingsViewModel(
            theme: theme,
            windowMode: windowMode,
            preferences: preferences
        )
        viewModel.onCommitPreferences = { [weak self] updated in
            self?.onPreferencesChanged?(updated)
        }
        viewModel.onPickWorkspaceDirectories = { [weak self] in
            self?.presentWorkspaceOpenPanel()
        }
    }

    /// 激活并前置展示原生设置窗口。
    public func showWindow() {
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

    /// 将最新持久化的用户偏好同步到设置窗口展示模型。
    public func updatePreferences(_ preferences: UserPreferences) {
        viewModel.preferences = preferences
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
