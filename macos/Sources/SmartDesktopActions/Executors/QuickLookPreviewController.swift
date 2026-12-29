// 封装基于系统 QLPreviewPanel 的原生 Quick Look 只读悬浮预览控制器、驱动协议与响应链宿主。
import AppKit
import Foundation
import OSLog
import QuickLookUI
import SmartDesktopCore

/// 抽象展示本地文件原生只读快速预览面板的外部系统交互接口。
@MainActor
public protocol QuickLookPresenting: AnyObject {
    /// 展示指定本地文件的只读快速预览，同一文件重复触发时可关闭预览面板。
    func previewFile(at fileURL: URL) throws
}

/// 抽象可测试的 Quick Look 悬浮预览面板外部 I/O 驱动接口。
@MainActor
public protocol PreviewPanelDriver: AnyObject {
    /// 指示预览面板当前是否处于可见状态。
    var isVisible: Bool { get }
    /// 读写绑定至预览面板的条目数据源对象。
    var previewDataSource: (any QLPreviewPanelDataSource)? { get set }
    /// 读写绑定至预览面板的事件代理对象。
    var previewDelegate: AnyObject? { get set }
    /// 通知预览面板沿响应链重新查找并同步当前控制者。
    func updateController()
    /// 通知预览面板重新拉取数据源条目列表。
    func reloadData()
    /// 通知预览面板立即刷新当前展示的预览条目内容。
    func refreshCurrentPreviewItem()
    /// 在不夺取宿主响应链键焦点的前提下前置展示预览面板。
    func orderFront(_ sender: Any?)
    /// 隐藏当前正在展示的预览面板。
    func orderOut(_ sender: Any?)
}

/// 使系统共享 QLPreviewPanel 遵循可注入测试的 PreviewPanelDriver 接口。
extension QLPreviewPanel: PreviewPanelDriver {
    /// 桥接读写底层 QLPreviewPanel 的数据源属性。
    public var previewDataSource: (any QLPreviewPanelDataSource)? {
        get { dataSource }
        set { dataSource = newValue }
    }

    /// 桥接读写底层 QLPreviewPanel 的代理属性。
    public var previewDelegate: AnyObject? {
        get { delegate }
        set { delegate = newValue }
    }
}

/// 基于系统共享 QLPreviewPanel 与轻量隐形响应链宿主实现无 Dock 应用的原生文件只读预览。
@MainActor
public final class NativeQuickLookPresenter: NSObject, QuickLookPresenting {
    private let panelProvider: @MainActor () -> (any PreviewPanelDriver)?
    private let fallbackOpener: @MainActor (URL) -> Bool
    private let logger = AppLogger.logger(for: .actions)
    private var currentFileURL: URL?
    private nonisolated(unsafe) weak var controlledPanel: (any PreviewPanelDriver)?
    private nonisolated(unsafe) var hostWindow: QuickLookHostWindow?

    /// 使用可选面板提供闭包与只读回退定位闭包初始化原生 Quick Look 预览器。
    public init(
        panelProvider: @escaping @MainActor () -> (any PreviewPanelDriver)? = { QLPreviewPanel.shared() },
        fallbackOpener: @escaping @MainActor (URL) -> Bool = {
            NSWorkspace.shared.activateFileViewerSelecting([$0])
            return true
        }
    ) {
        self.panelProvider = panelProvider
        self.fallbackOpener = fallbackOpener
        super.init()
    }

    /// 销毁控制器前安全解绑面板非托管数据源与代理指针并关闭隐形宿主窗口。
    deinit {
        let panel = controlledPanel
        let host = hostWindow
        let identity = ObjectIdentifier(self)
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                Self.unbindPanelReferences(from: panel, matching: identity)
                host?.orderOut(nil)
                host?.close()
            }
        }
    }

    /// 预览指定本地文件；同一文件已打开时关闭面板，新文件时即时刷新，无面板时安全回退 Finder 定位。
    public func previewFile(at fileURL: URL) throws {
        let normalizedURL = fileURL.standardizedFileURL
        guard let panel = panelProvider() else {
            try openWithFallback(normalizedURL)
            return
        }
        if panel.isVisible, currentFileURL == normalizedURL {
            dismissPreview(panel: panel)
            return
        }
        currentFileURL = normalizedURL
        presentPreview(panel: panel)
    }

    /// 供响应链宿主在接管面板控制权时登记当前受控面板并绑定数据源与代理。
    public func attachController(to panel: (any PreviewPanelDriver)?) {
        guard let panel else {
            return
        }
        controlledPanel = panel
        panel.previewDataSource = self
        panel.previewDelegate = self
        panel.reloadData()
    }

    /// 供响应链宿主在交回面板控制权时安全解绑数据源与代理并隐去辅助宿主窗口。
    public func detachController(from panel: (any PreviewPanelDriver)?) {
        if let panel {
            Self.unbindPanelReferences(from: panel, matching: ObjectIdentifier(self))
            if controlledPanel === panel {
                controlledPanel = nil
            }
        }
        hostWindow?.orderOut(nil)
    }

    /// 激活轻量响应链主窗口、同步面板控制权并以不抢焦点方式前置展示或刷新预览面板。
    private func presentPreview(panel: any PreviewPanelDriver) {
        let wasVisible = panel.isVisible
        let host = ensureHostWindow()
        NSApplication.shared.activate()
        host.makeKeyAndOrderFront(nil)
        host.makeMain()
        panel.updateController()
        if controlledPanel === panel {
            panel.previewDataSource = self
            panel.previewDelegate = self
            panel.reloadData()
            if wasVisible {
                panel.refreshCurrentPreviewItem()
            }
        }
        panel.orderFront(nil)
        if wasVisible {
            logger.info("Refreshed Quick Look preview for switched file")
        } else {
            logger.info("Presented Quick Look preview panel")
        }
    }

    /// 关闭当前正在展示的预览面板、安全解绑非托管引用并隐藏隐形宿主窗口。
    private func dismissPreview(panel: any PreviewPanelDriver) {
        Self.unbindPanelReferences(from: panel, matching: ObjectIdentifier(self))
        if controlledPanel === panel {
            controlledPanel = nil
        }
        panel.orderOut(nil)
        hostWindow?.orderOut(nil)
        currentFileURL = nil
        logger.info("Closed Quick Look preview for active file")
    }

    /// 在系统无法提供共享预览面板时调用只读回退处理器并在显式失败时抛出领域错误。
    private func openWithFallback(_ fileURL: URL) throws {
        guard fallbackOpener(fileURL) else {
            throw SmartDesktopError.actionFailed(ActionsConstants.quickLookFallbackFailureMessage)
        }
        logger.info("Revealed file via read-only Quick Look fallback")
    }

    /// 懒加载用于支撑无 Dock 应用 Quick Look 响应链的轻量隐形宿主窗口。
    private func ensureHostWindow() -> QuickLookHostWindow {
        if let existing = hostWindow {
            return existing
        }
        let window = QuickLookHostWindow(presenter: self)
        hostWindow = window
        return window
    }

    /// 仅当面板数据源或代理仍指向目标控制器身份时将其安全置空，杜绝野指针。
    private static func unbindPanelReferences(
        from panel: (any PreviewPanelDriver)?,
        matching identity: ObjectIdentifier
    ) {
        if let dataSource = panel?.previewDataSource, ObjectIdentifier(dataSource) == identity {
            panel?.previewDataSource = nil
        }
        if let delegate = panel?.previewDelegate, ObjectIdentifier(delegate) == identity {
            panel?.previewDelegate = nil
        }
    }
}

/// 实现系统 Quick Look 预览面板数据源协议以提供当前单文件预览条目。
extension NativeQuickLookPresenter: QLPreviewPanelDataSource {
    /// 返回当前单文件预览面板包含的预览条目数量。
    public nonisolated func numberOfPreviewItems(in panel: QLPreviewPanel?) -> Int {
        MainActor.assumeIsolated {
            currentFileURL == nil ? 0 : 1
        }
    }

    /// 返回当前预览索引对应的本地文件 Quick Look 预览条目对象。
    public nonisolated func previewPanel(
        _ panel: QLPreviewPanel?,
        previewItemAt index: Int
    ) -> (any QLPreviewItem)? {
        let resolvedURL: URL? = MainActor.assumeIsolated {
            index == 0 ? currentFileURL : nil
        }
        return resolvedURL.map { $0 as NSURL }
    }
}

/// 实现系统 Quick Look 预览面板代理协议以在面板关闭时安全清理非托管引用与宿主窗口。
extension NativeQuickLookPresenter: QLPreviewPanelDelegate {
    /// 响应预览面板关闭通知并同步解绑数据源与代理、清理宿主窗口与当前文件引用。
    public func windowWillClose(_ notification: Notification) {
        let identity = ObjectIdentifier(self)
        if let closingPanel = notification.object as? any PreviewPanelDriver {
            Self.unbindPanelReferences(from: closingPanel, matching: identity)
            if controlledPanel === closingPanel {
                controlledPanel = nil
            }
        }
        if let activePanel = controlledPanel {
            Self.unbindPanelReferences(from: activePanel, matching: identity)
            controlledPanel = nil
        }
        hostWindow?.orderOut(nil)
        currentFileURL = nil
    }
}

/// 为无 Dock 辅助应用提供稳定 Quick Look 响应链主窗口控制权的轻量离屏透明宿主窗口。
@MainActor
private final class QuickLookHostWindow: NSWindow {
    private weak var presenter: NativeQuickLookPresenter?

    /// 使用归属预览控制器初始化离屏全透明无边框响应链宿主窗口。
    init(presenter: NativeQuickLookPresenter) {
        self.presenter = presenter
        let rect = NSRect(
            x: ActionsConstants.quickLookHostOriginOffset,
            y: ActionsConstants.quickLookHostOriginOffset,
            width: ActionsConstants.quickLookHostFrameSize,
            height: ActionsConstants.quickLookHostFrameSize
        )
        super.init(
            contentRect: rect,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        alphaValue = 0
        hasShadow = false
        isReleasedWhenClosed = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]
    }

    /// 允许隐形宿主窗口成为键窗口以承接 Quick Look 响应链查询。
    override var canBecomeKey: Bool {
        true
    }

    /// 允许隐形宿主窗口成为主窗口以稳固持有 Quick Look 面板响应链控制权。
    override var canBecomeMain: Bool {
        true
    }

    /// 声明接受系统共享 QLPreviewPanel 的响应链控制权。
    override nonisolated func acceptsPreviewPanelControl(_ panel: QLPreviewPanel?) -> Bool {
        true
    }

    /// 接管共享 QLPreviewPanel 控制权并委托预览控制器挂载数据源与代理。
    override nonisolated func beginPreviewPanelControl(_ panel: QLPreviewPanel?) {
        MainActor.assumeIsolated {
            presenter?.attachController(to: panel)
        }
    }

    /// 交回共享 QLPreviewPanel 控制权并通知预览控制器安全解绑数据源与隐去宿主。
    override nonisolated func endPreviewPanelControl(_ panel: QLPreviewPanel?) {
        MainActor.assumeIsolated {
            presenter?.detachController(from: panel)
        }
    }
}
