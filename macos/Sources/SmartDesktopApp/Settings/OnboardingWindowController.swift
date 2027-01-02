// 管理首次启动三步引导向导的单实例原生窗口、关闭兜底、并发偏好同步与完成衔接轻提示。
import AppKit
import SmartDesktopCore
import SmartDesktopLLM
import SwiftUI

/// 渲染引导完成或跳过后浮现于屏幕顶部的液态玻璃快捷唤起轻提示条。
private struct OnboardingCompletionHintView: View {
    let hotKeyDisplay: String
    let onDismiss: () -> Void

    /// 排布品牌火花图标、快捷键唤起提示文案与一键关闭按钮。
    var body: some View {
        let shape = Capsule()
        HStack(spacing: 10) {
            Image(systemName: AppConstants.statusBarSymbolActive)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(SettingsTheme.accentBlue)
            Text(String(format: SettingsText.onboardingCompletionHintFormat, hotKeyDisplay))
                .font(.system(size: SettingsMetrics.font.sub, weight: .medium))
                .foregroundStyle(SettingsTheme.ink)
                .lineLimit(1)
            Spacer(minLength: 4)
            Button(SettingsText.onboardingCompletionDismissButton, action: onDismiss)
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
        }
        .padding(.horizontal, 16)
        .frame(
            width: SettingsMetrics.onboardingCompletionToastWidth,
            height: SettingsMetrics.onboardingCompletionToastHeight
        )
        .background(.ultraThinMaterial, in: shape)
        .overlay(shape.strokeBorder(SettingsTheme.edge, lineWidth: SettingsMetrics.groupRimWidth))
        .shadow(color: Color.black.opacity(0.18), radius: 14, y: 6)
    }
}

/// 管理单实例首次启动向导窗口的展示、关闭兜底、并发偏好同步、目录选择弹窗与完成轻提示。
@MainActor
public final class OnboardingWindowController: NSObject, NSWindowDelegate {
    public let viewModel: OnboardingViewModel
    public var onCompleteOnboarding: ((UserPreferences) -> Void)?
    public var onTestConnections: (() async -> [ProviderHealth])?

    private var window: NSWindow?
    private var completionToastPanel: NSPanel?
    private var completionToastTask: Task<Void, Never>?
    private var isClosingProgrammatically: Bool = false
    private var didFinishCurrentSession: Bool = false
    private nonisolated(unsafe) var preferencesObserver: (any NSObjectProtocol)?

    /// 使用初始偏好与可选权限服务初始化首次启动向导窗口控制器并绑定回调与并发偏好监听。
    public init(
        preferences: UserPreferences = .defaultPreferences(),
        permissionService: any SystemPermissionProviding = SystemPermissionService()
    ) {
        viewModel = OnboardingViewModel(preferences: preferences, permissionService: permissionService)
        super.init()
        viewModel.onPickWorkspaceDirectories = { [weak self] in
            self?.presentWorkspaceOpenPanel()
        }
        viewModel.onTestConnections = { [weak self] in
            await self?.onTestConnections?() ?? []
        }
        viewModel.onFinish = { [weak self] finalized, showHint in
            self?.handleOnboardingFinished(finalized: finalized, showCompletionHint: showHint)
        }
        installPreferencesSyncObserver()
    }

    /// 销毁控制器前释放并发偏好同步通知监听与自动隐藏提示任务。
    deinit {
        completionToastTask?.cancel()
        if let preferencesObserver {
            NotificationCenter.default.removeObserver(preferencesObserver)
        }
    }

    /// 以最新偏好重置到第一步、清空过期健康结果并强制前台激活呈现首次启动引导窗口。
    public func showWindow(preferences: UserPreferences? = nil) {
        didFinishCurrentSession = false
        viewModel.resetForPresentation(with: preferences ?? viewModel.preferences)
        let target = ensureWindow()
        NSApplication.shared.activate(ignoringOtherApps: true)
        if target.isMiniaturized {
            target.deminiaturize(nil)
        }
        target.center()
        target.makeKeyAndOrderFront(nil)
    }

    /// 程序化关闭当前展示中的首次启动引导窗口而不触发额外跳过兜底。
    public func closeWindow() {
        isClosingProgrammatically = true
        window?.orderOut(nil)
        isClosingProgrammatically = false
    }

    /// 响应用户点击红叉关闭引导窗：若尚未完成首次引导则自动记住已跳过以防下次反复强弹。
    public func windowWillClose(_ notification: Notification) {
        guard !isClosingProgrammatically,
              !didFinishCurrentSession,
              !viewModel.preferences.hasCompletedOnboarding else {
            return
        }
        viewModel.skipOnboarding(showCompletionHint: false)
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

    /// 提交增量合并后的用户偏好、关闭引导窗并在非无头环境下展示快捷唤起轻提示条。
    private func handleOnboardingFinished(finalized: UserPreferences, showCompletionHint: Bool) {
        didFinishCurrentSession = true
        onCompleteOnboarding?(finalized)
        closeWindow()
        if showCompletionHint, !AppDelegate.isRunningInHeadlessTestEnvironment() {
            presentCompletionHintPanel(hotKeyDisplay: finalized.hudHotKeyPreset.displayName)
        }
    }

    /// 在屏幕顶部展示不抢占焦点的液态玻璃快捷唤起轻提示条并于数秒后自动淡出关闭。
    private func presentCompletionHintPanel(hotKeyDisplay: String) {
        dismissCompletionHintPanel()
        let width = SettingsMetrics.onboardingCompletionToastWidth
        let height = SettingsMetrics.onboardingCompletionToastHeight
        let screenFrame = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: AppConstants.defaultWindowWidth, height: AppConstants.defaultWindowHeight)
        let origin = NSPoint(
            x: screenFrame.midX - width / 2,
            y: screenFrame.maxY - height - SettingsMetrics.onboardingCompletionToastTopOffset
        )
        let panel = NSPanel(
            contentRect: NSRect(origin: origin, size: NSSize(width: width, height: height)),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .floating
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces, .transient]
        panel.contentView = NSHostingView(
            rootView: OnboardingCompletionHintView(hotKeyDisplay: hotKeyDisplay) { [weak self] in
                self?.dismissCompletionHintPanel()
            }
        )
        completionToastPanel = panel
        panel.orderFrontRegardless()
        let hideNanos = SettingsMetrics.onboardingCompletionToastAutoHideMs * AppConstants.nanosecondsPerMillisecond
        completionToastTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: hideNanos)
            guard !Task.isCancelled else {
                return
            }
            self?.dismissCompletionHintPanel()
        }
    }

    /// 关闭并清理当前可见的引导完成快捷唤起提示条及自动隐藏任务。
    private func dismissCompletionHintPanel() {
        completionToastTask?.cancel()
        completionToastTask = nil
        completionToastPanel?.orderOut(nil)
        completionToastPanel = nil
    }

    /// 订阅设置窗口偏好同步广播以在引导打开期间保持最新合并基底不丢失并发改动。
    private func installPreferencesSyncObserver() {
        preferencesObserver = NotificationCenter.default.addObserver(
            forName: Notification.Name(SettingsMetrics.preferencesSyncedNotificationName),
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let updated = notification.object as? UserPreferences else {
                return
            }
            Task { @MainActor [weak self] in
                self?.viewModel.syncLatestPreferences(updated)
            }
        }
    }

    /// 懒加载对齐 SettingsWindowController 顶栏安全区的单实例首次启动引导窗口。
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
        newWindow.delegate = self
        let containerView = NSView(frame: rect)
        let hostingView = NSHostingView(rootView: OnboardingView(viewModel: viewModel))
        hostingView.sizingOptions = []
        hostingView.frame = containerView.bounds
        hostingView.autoresizingMask = [.width, .height]
        containerView.addSubview(hostingView)
        newWindow.contentView = containerView
        window = newWindow
        return newWindow
    }
}
