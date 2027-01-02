// 托管独立浮动 Apple Liquid Glass 方案导出与导入预览窗口供全入口统一拉起。
import AppKit
import Observation
import SmartDesktopCore
import SwiftUI

/// 为已打开的方案导出与导入浮动窗口提供实时响应系统外观与无障碍变更的可观察主题包装盒。
@MainActor
@Observable
final class PresetThemeBox {
    var theme: ThemeState

    /// 使用初始桌面主题状态初始化可观察主题包装盒。
    init(theme: ThemeState) {
        self.theme = theme
    }
}

/// 跟踪当前浮动方案弹窗的异步执行忙态与表单未提交草稿标记以防误关或粗暴覆写。
@MainActor
final class PresetSheetSessionState {
    var isBusy: Bool = false
    var hasUncommittedChanges: Bool = false
}

/// 渲染后台零信任解压与静态安全审计期间展示的轻量液态玻璃加载视图。
private struct PresetInspectLoadingView: View {
    let themeBox: PresetThemeBox

    @Environment(\.accessibilityReduceTransparency) private var systemReducedTransparency
    @Environment(\.accessibilityReduceMotion) private var systemReducedMotion

    /// 居中排布安全盾牌图标、加载指示器与零信任审查说明文案。
    var body: some View {
        let reducedTrans = systemReducedTransparency || themeBox.theme.reducedTransparency
        let reducedMot = systemReducedMotion || themeBox.theme.reducedMotion
        VStack(spacing: 14) {
            SettingsHeroIconTile(
                symbol: PresetSettingsText.symbolCheckShield,
                tint: SettingsTheme.accentBlue
            )
            ProgressView()
                .controlSize(.regular)
            Text(PresetSettingsText.inspectLoadingTitle)
                .font(.system(size: SettingsMetrics.font.hero, weight: .semibold))
                .foregroundStyle(SettingsTheme.ink)
            Text(PresetSettingsText.inspectLoadingSubtitle)
                .font(.system(size: SettingsMetrics.font.sub))
                .foregroundStyle(SettingsTheme.detail)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
        }
        .padding(AppConstants.settingsContentPadding)
        .frame(
            minWidth: AppConstants.presetSheetWindowMinWidth,
            idealWidth: AppConstants.presetSheetWindowWidth,
            minHeight: AppConstants.presetSheetWindowMinHeight,
            idealHeight: AppConstants.presetSheetWindowHeight
        )
        .background { SettingsTheme.panel.ignoresSafeArea() }
        .ignoresSafeArea(.container, edges: .top)
        .environment(\.sdReducedTransparency, reducedTrans)
        .environment(\.sdReducedMotion, reducedMot)
    }
}

/// 管理方案导出与零信任导入预览浮动窗口的创建、实时主题联动、安全切换与关闭释放。
@MainActor
public final class PresetWindowController: NSObject, NSWindowDelegate {
    public let coordinator: PresetCoordinator
    private let themeBox: PresetThemeBox
    private var activeWindow: NSWindow?
    private var activeSession: PresetSheetSessionState?
    private var isInspectingArchive: Bool = false
    private nonisolated(unsafe) var inspectionTask: Task<Void, Never>?

    /// 使用方案协调器与当前桌面主题状态初始化浮动方案窗口控制器。
    public init(coordinator: PresetCoordinator, theme: ThemeState = .defaultDark) {
        self.coordinator = coordinator
        themeBox = PresetThemeBox(theme: theme)
        super.init()
    }

    /// 销毁控制器前取消尚未完成的后台归档安检任务。
    deinit {
        inspectionTask?.cancel()
    }

    /// 实时同步最新系统外观、强调色与无障碍状态并即时刷新任何已打开的方案弹窗。
    public func updateTheme(_ theme: ThemeState) {
        themeBox.theme = theme
    }

    /// 打开桌面方案导出弹窗，支持可选预选组件列表与默认名称，并保护进行中的未提交窗口。
    public func presentExportSheet(
        preselectedWidgetIds: [String]? = nil,
        defaultName: String? = nil
    ) {
        guardCanReplaceActiveWindow { [weak self] in
            guard let self else {
                return
            }
            let session = PresetSheetSessionState()
            let rootView = PresetExportSheetView(
                coordinator: coordinator,
                themeBox: themeBox,
                session: session,
                preselectedWidgetIds: preselectedWidgetIds,
                defaultName: defaultName,
                hostWindowProvider: { [weak self] in self?.activeWindow },
                onDismiss: { [weak self] in
                    self?.closeActiveWindow()
                }
            )
            presentFloatingWindow(
                title: AppConstants.presetExportWindowTitle,
                session: session,
                rootView: rootView
            )
        }
    }

    /// 优先以窗口 Sheet 形态拉起原生文件选择面板让用户选取 .sdpreset 文件并进入安全审查。
    public func presentImportOpenPanel() {
        guard !isInspectingArchive else {
            focusActiveWindow()
            return
        }
        guardCanReplaceActiveWindow { [weak self] in
            guard let self else {
                return
            }
            Task { @MainActor [weak self] in
                guard let self else {
                    return
                }
                let hostWindow = activeWindow ?? NSApp.keyWindow
                guard let selectedURL = await coordinator.presentOpenPanelAsync(hostWindow: hostWindow) else {
                    return
                }
                presentImportPreview(from: selectedURL, isFromLocalLibrary: false)
            }
        }
    }

    /// 防重入地在后台线程运行 Step 1–3 零信任安检，期间展示轻量加载态，通过后切入预览弹窗。
    public func presentImportPreview(from url: URL, isFromLocalLibrary: Bool = false) {
        guard !isInspectingArchive else {
            focusActiveWindow()
            return
        }
        guardCanReplaceActiveWindow { [weak self] in
            self?.startImportInspection(url: url, isFromLocalLibrary: isFromLocalLibrary)
        }
    }

    /// 展示加载态浮动窗口并异步调度后台零信任归档安检与预览切换或错误弹窗反馈。
    private func startImportInspection(url: URL, isFromLocalLibrary: Bool) {
        isInspectingArchive = true
        let loadingSession = PresetSheetSessionState()
        loadingSession.isBusy = true
        presentFloatingWindow(
            title: AppConstants.presetImportWindowTitle,
            session: loadingSession,
            rootView: PresetInspectLoadingView(themeBox: themeBox)
        )
        inspectionTask?.cancel()
        inspectionTask = Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            defer {
                isInspectingArchive = false
                inspectionTask = nil
            }
            await runImportInspection(url: url, isFromLocalLibrary: isFromLocalLibrary)
        }
    }

    /// 执行归档零信任安检并根据结果切入导入预览窗口或关闭加载态弹出诊断告警。
    private func runImportInspection(url: URL, isFromLocalLibrary: Bool) async {
        do {
            let inspection = try await coordinator.inspectArchive(at: url)
            guard !Task.isCancelled else {
                return
            }
            presentImportInspectionSheet(inspection: inspection, isFromLocalLibrary: isFromLocalLibrary)
        } catch is CancellationError {
            return
        } catch let domainError as SmartDesktopError {
            guard !Task.isCancelled else {
                return
            }
            closeActiveWindow()
            presentAlert(title: PresetSettingsText.importAlertTitle, message: domainError.userMessage)
        } catch {
            guard !Task.isCancelled else {
                return
            }
            closeActiveWindow()
            presentAlert(title: PresetSettingsText.importAlertTitle, message: error.localizedDescription)
        }
    }

    /// 在浮动窗口中承载已完成安检的方案导入预览与确认视图。
    private func presentImportInspectionSheet(inspection: PresetImportInspection, isFromLocalLibrary: Bool) {
        let session = PresetSheetSessionState()
        let rootView = PresetImportSheetView(
            coordinator: coordinator,
            inspection: inspection,
            isFromLocalLibrary: isFromLocalLibrary,
            themeBox: themeBox,
            session: session
        ) { [weak self] in
            self?.closeActiveWindow()
        }
        presentFloatingWindow(
            title: AppConstants.presetImportWindowTitle,
            session: session,
            rootView: rootView
        )
    }

    /// 显式关闭并彻底释放当前已打开的方案浮动窗口、后台安检任务及解压归档缓存。
    public func closeActiveWindow() {
        inspectionTask?.cancel()
        inspectionTask = nil
        isInspectingArchive = false
        let closingWindow = activeWindow
        activeSession?.isBusy = false
        activeWindow = nil
        activeSession = nil
        coordinator.clearCachedImportEntries()
        closingWindow?.delegate = nil
        closingWindow?.close()
    }

    /// 在窗口执行异步导出、导入、撤销或后台审查期间阻止误点红叉销毁进行中任务。
    public func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard sender === activeWindow else {
            return true
        }
        return !(activeSession?.isBusy ?? false) && !isInspectingArchive
    }

    /// 响应用户点击红叉关闭窗口，彻底清空强引用与解压条目缓存以释放方案归档内存。
    public func windowWillClose(_ notification: Notification) {
        guard let closedWindow = notification.object as? NSWindow,
              closedWindow === activeWindow else {
            return
        }
        activeWindow = nil
        activeSession = nil
        coordinator.clearCachedImportEntries()
    }

    /// 检查当前是否已有工作中或存在未提交草稿的方案弹窗，必要时激活原窗或二次确认后切换。
    private func guardCanReplaceActiveWindow(then action: @escaping @MainActor () -> Void) {
        if activeSession?.isBusy == true || isInspectingArchive {
            focusActiveWindow()
            return
        }
        guard let existingWindow = activeWindow,
              activeSession?.hasUncommittedChanges == true else {
            action()
            return
        }
        focusActiveWindow()
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = PresetSettingsText.switchWindowConfirmTitle
        alert.informativeText = PresetSettingsText.switchWindowConfirmMsg
        alert.addButton(withTitle: PresetSettingsText.switchWindowKeepAction)
        alert.addButton(withTitle: PresetSettingsText.switchWindowConfirmAction)
        alert.beginSheetModal(for: existingWindow) { response in
            guard response == .alertSecondButtonReturn else {
                return
            }
            Task { @MainActor in
                action()
            }
        }
    }

    /// 将现有浮动方案窗口强制激活并置顶显示，若处于最小化态则自动还原。
    private func focusActiveWindow() {
        guard let existing = activeWindow else {
            return
        }
        NSApplication.shared.activate(ignoringOtherApps: true)
        if existing.isMiniaturized {
            existing.deminiaturize(nil)
        }
        existing.makeKeyAndOrderFront(nil)
    }

    /// 创建并前置显示隐藏重复标题栏、支持背景拖移的独立浮动方案窗口。
    private func presentFloatingWindow(
        title: String,
        session: PresetSheetSessionState,
        rootView: some View
    ) {
        let previousWindow = activeWindow
        let rect = NSRect(
            x: 0,
            y: 0,
            width: AppConstants.presetSheetWindowWidth,
            height: AppConstants.presetSheetWindowHeight
        )
        let window = NSWindow(
            contentRect: rect,
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = title
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.backgroundColor = NSColor(SettingsTheme.panel)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentMinSize = NSSize(
            width: AppConstants.presetSheetWindowMinWidth,
            height: AppConstants.presetSheetWindowMinHeight
        )
        let containerView = NSView(frame: rect)
        let hosting = NSHostingView(rootView: rootView)
        hosting.sizingOptions = []
        hosting.frame = containerView.bounds
        hosting.autoresizingMask = [.width, .height]
        containerView.addSubview(hosting)
        window.contentView = containerView
        activeWindow = window
        activeSession = session
        previousWindow?.delegate = nil
        previousWindow?.close()
        NSApplication.shared.activate(ignoringOtherApps: true)
        window.center()
        window.makeKeyAndOrderFront(nil)
    }

    /// 在归档安检或全量审计拦截时弹出清晰的 macOS 原生告警提示框。
    private func presentAlert(title: String, message: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: PresetSettingsText.alertDismissBtn)
        NSApplication.shared.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
