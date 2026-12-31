// 管理首次启动三步引导向导的状态模型、单实例原生窗口与工作区目录选择弹窗。
import AppKit
import Observation
import SmartDesktopCore
import SmartDesktopLLM
import SwiftUI

/// 为三步首次启动向导提供可观察步骤导航、草稿偏好管理与本机 AI 通道探测模型。
@MainActor
@Observable
public final class OnboardingViewModel {
    public var currentStep: OnboardingStep = .workspace
    public var preferences: UserPreferences
    public var resolvedAntigravityPath: String?
    public var resolvedCodexPath: String?
    public var providerHealths: [ProviderHealth] = []
    public var isCheckingHealth: Bool = false

    public var onPickWorkspaceDirectories: (() -> Void)?
    public var onTestConnections: (() async -> [ProviderHealth])?
    public var onFinish: ((UserPreferences) -> Void)?

    /// 使用初始用户偏好构造首次启动引导视图模型并预探测本机 CLI 路径。
    public init(preferences: UserPreferences = .defaultPreferences()) {
        self.preferences = preferences
        prefillDefaultWorkspaceIfEmpty()
        refreshDetectedCLIPaths()
    }

    /// 重新探测本机 Antigravity 与 Codex CLI 的实际可执行路径。
    public func refreshDetectedCLIPaths(locator: CLIBinaryLocator = CLIBinaryLocator()) {
        resolvedAntigravityPath = locator.locate(
            binaryName: LLMConstants.antigravityBinaryName,
            customPath: preferences.ai.antigravityPath
        )
        resolvedCodexPath = locator.locate(
            binaryName: LLMConstants.codexBinaryName,
            customPath: preferences.ai.codexPath
        )
    }

    /// 向导推进至下一步并在进入 AI 步骤时自动执行一次通道探测。
    public func goNext() {
        guard let next = OnboardingStep(rawValue: currentStep.rawValue + 1) else {
            return
        }
        currentStep = next
        if next == .ai, providerHealths.isEmpty {
            runConnectionTests()
        }
    }

    /// 向导返回至上一步骤。
    public func goBack() {
        guard let previous = OnboardingStep(rawValue: currentStep.rawValue - 1) else {
            return
        }
        currentStep = previous
    }

    /// 添加不重复的规范化工作区路径至引导草稿偏好。
    public func addWorkspacePaths(_ paths: [String]) {
        for rawPath in paths {
            let normalized = URL(fileURLWithPath: rawPath).standardizedFileURL.path
            if !normalized.isEmpty, !preferences.workspaceRoots.contains(normalized) {
                preferences.workspaceRoots.append(normalized)
            }
        }
    }

    /// 从引导草稿偏好中移除指定工作区目录路径。
    public func removeWorkspacePath(_ path: String) {
        preferences.workspaceRoots.removeAll { $0 == path }
    }

    /// 更新引导草稿偏好中的默认代码编辑器标识。
    public func setPreferredEditorTag(_ tag: String) {
        preferences.preferredEditorId = tag.isEmpty ? nil : tag
    }

    /// 更新引导草稿偏好中的单项本地感知采集器开关。
    public func setCollectorFlag(_ keyPath: WritableKeyPath<UserPreferences, Bool>, enabled: Bool) {
        preferences[keyPath: keyPath] = enabled
    }

    /// 异步探测本机 CLI 与本地模型通道实时健康状态并展示结果。
    public func runConnectionTests() {
        guard !isCheckingHealth else {
            return
        }
        isCheckingHealth = true
        refreshDetectedCLIPaths()
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            providerHealths = await onTestConnections?() ?? []
            isCheckingHealth = false
        }
    }

    /// 标记已完成首次启动向导并将确认后的用户偏好回调落盘。
    public func completeOnboarding() {
        var finalized = preferences
        finalized.hasCompletedOnboarding = true
        preferences = finalized
        onFinish?(finalized)
    }

    /// 在尚未选择工作区目录且默认 ~/Documents/Projects 存在时预填该路径。
    private func prefillDefaultWorkspaceIfEmpty() {
        guard preferences.workspaceRoots.isEmpty else {
            return
        }
        let candidate = ProjectDiscovery.defaultWorkspaceRoot()
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: candidate.path, isDirectory: &isDirectory), isDirectory.boolValue {
            preferences.workspaceRoots = [candidate.path]
        }
    }
}

/// 管理单实例首次启动向导窗口的展示、目录选择弹窗与完成落盘回调。
@MainActor
public final class OnboardingWindowController {
    public let viewModel: OnboardingViewModel
    public var onCompleteOnboarding: ((UserPreferences) -> Void)?
    public var onTestConnections: (() async -> [ProviderHealth])?
    private var window: NSWindow?

    /// 使用初始偏好初始化首次启动向导窗口控制器并绑定内部事件回调。
    public init(preferences: UserPreferences = .defaultPreferences()) {
        viewModel = OnboardingViewModel(preferences: preferences)
        viewModel.onPickWorkspaceDirectories = { [weak self] in
            self?.presentWorkspaceOpenPanel()
        }
        viewModel.onTestConnections = { [weak self] in
            await self?.onTestConnections?() ?? []
        }
        viewModel.onFinish = { [weak self] finalized in
            self?.onCompleteOnboarding?(finalized)
            self?.closeWindow()
        }
    }

    /// 以最新偏好重置到第一步并温和前置呈现首次启动引导窗口。
    public func showWindow(preferences: UserPreferences? = nil) {
        if let preferences {
            viewModel.preferences = preferences
        }
        viewModel.currentStep = .workspace
        viewModel.refreshDetectedCLIPaths()
        let target = ensureWindow()
        NSApplication.shared.activate()
        target.center()
        target.makeKeyAndOrderFront(nil)
    }

    /// 关闭当前展示中的首次启动引导窗口。
    public func closeWindow() {
        window?.orderOut(nil)
    }

    /// 调起系统原生 NSOpenPanel 供用户在向导第一步添加工作区项目目录。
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

    /// 懒加载承载三步引导向导视图的单实例原生窗口。
    private func ensureWindow() -> NSWindow {
        if let existing = window {
            return existing
        }
        let rect = NSRect(
            x: 0,
            y: 0,
            width: AppConstants.onboardingWindowWidth,
            height: AppConstants.onboardingWindowHeight
        )
        let newWindow = NSWindow(
            contentRect: rect,
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        newWindow.title = AppConstants.onboardingWindowTitle
        newWindow.titleVisibility = .hidden
        newWindow.titlebarAppearsTransparent = true
        newWindow.isMovableByWindowBackground = true
        newWindow.backgroundColor = NSColor(SettingsTheme.panel)
        newWindow.isReleasedWhenClosed = false
        newWindow.contentView = NSHostingView(rootView: OnboardingView(viewModel: viewModel))
        window = newWindow
        return newWindow
    }
}
