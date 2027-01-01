// 托管独立浮动 Apple Liquid Glass 方案导出与导入预览窗口供全入口统一拉起。
import AppKit
import SmartDesktopCore
import SwiftUI

/// 管理方案导出与零信任导入预览浮动窗口的创建、展示、错误提示与关闭回收。
@MainActor
public final class PresetWindowController {
    public let coordinator: PresetCoordinator
    private var currentTheme: ThemeState
    private var activeWindow: NSWindow?

    /// 使用方案协调器与当前桌面主题状态初始化浮动方案窗口控制器。
    public init(coordinator: PresetCoordinator, theme: ThemeState = .defaultDark) {
        self.coordinator = coordinator
        currentTheme = theme
    }

    /// 同步最新系统外观、强调色与无障碍状态供后续打开的方案弹窗继承。
    public func updateTheme(_ theme: ThemeState) {
        currentTheme = theme
    }

    /// 打开桌面方案导出弹窗，支持可选预选组件列表（用于右键单卡导出）与预填名称。
    public func presentExportSheet(
        preselectedWidgetIds: [String]? = nil,
        defaultName: String? = nil
    ) {
        let rootView = PresetExportSheetView(
            coordinator: coordinator,
            theme: currentTheme,
            preselectedWidgetIds: preselectedWidgetIds,
            defaultName: defaultName
        ) { [weak self] in
            self?.closeActiveWindow()
        }
        presentFloatingWindow(
            title: AppConstants.presetExportWindowTitle,
            rootView: rootView
        )
    }

    /// 拉起原生文件选择面板让用户选取 .sdpreset 方案文件并进入零信任安检与预览弹窗。
    public func presentImportOpenPanel() {
        guard let selectedURL = coordinator.presentOpenPanel() else {
            return
        }
        presentImportPreview(from: selectedURL, isFromLocalLibrary: false)
    }

    /// 对指定 .sdpreset 文件异步运行 Step 1–3 零信任安检，通过后展示导入预览弹窗，失败弹窗报错。
    public func presentImportPreview(from url: URL, isFromLocalLibrary: Bool = false) {
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            do {
                let inspection = try await coordinator.inspectArchive(at: url)
                let rootView = PresetImportSheetView(
                    coordinator: coordinator,
                    inspection: inspection,
                    isFromLocalLibrary: isFromLocalLibrary,
                    theme: currentTheme
                ) { [weak self] in
                    self?.closeActiveWindow()
                }
                presentFloatingWindow(
                    title: AppConstants.presetImportWindowTitle,
                    rootView: rootView
                )
            } catch let domainError as SmartDesktopError {
                presentAlert(title: PresetSettingsText.importAlertTitle, message: domainError.userMessage)
            } catch {
                presentAlert(title: PresetSettingsText.importAlertTitle, message: error.localizedDescription)
            }
        }
    }

    /// 关闭并释放当前已打开的方案导出或导入浮动窗口。
    public func closeActiveWindow() {
        activeWindow?.close()
        activeWindow = nil
    }

    /// 创建并前置显示采用统一暗亮面板底色的独立浮动方案窗口。
    private func presentFloatingWindow(title: String, rootView: some View) {
        activeWindow?.close()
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
        window.titlebarAppearsTransparent = true
        window.backgroundColor = NSColor(SettingsTheme.panel)
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(
            width: AppConstants.presetSheetWindowMinWidth,
            height: AppConstants.presetSheetWindowMinHeight
        )
        let hosting = NSHostingView(rootView: rootView)
        hosting.frame = rect
        hosting.autoresizingMask = [.width, .height]
        window.contentView = hosting
        activeWindow = window
        NSApplication.shared.activate(ignoringOtherApps: true)
        window.center()
        window.makeKeyAndOrderFront(nil)
    }

    /// 在归档安检或全量审计拦截时弹出清晰安全的 macOS 原生告警提示框。
    private func presentAlert(title: String, message: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: PresetSettingsText.exportDoneBtn)
        NSApplication.shared.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
