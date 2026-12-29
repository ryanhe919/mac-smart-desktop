// 验证 NativeQuickLookPresenter 完整生命周期、响应链控制权保护、指针安全解绑与只读回退红线。
import AppKit
import Foundation
import QuickLookUI
import SmartDesktopActions
import SmartDesktopCore
import Testing

/// 记录 MockPreviewPanelDriver 接收到的预览面板生命周期方法调用事件。
private enum RecordedPanelCall: Equatable {
    case updateController
    case reloadData
    case refreshCurrentPreviewItem
    case orderFront
    case orderOut
}

/// 替代系统 QLPreviewPanel 的主线程测试驱动桩，以非持有引用精确模拟 assign 语义并记录解绑。
@MainActor
private final class MockPreviewPanelDriver: PreviewPanelDriver {
    var isVisible: Bool = false
    var onUpdateController: ((MockPreviewPanelDriver) -> Void)?
    private var unmanagedDataSource: Unmanaged<AnyObject>?
    private var unmanagedDelegate: Unmanaged<AnyObject>?
    private(set) var calls: [RecordedPanelCall] = []
    private(set) var dataSourceUnbindCount: Int = 0
    private(set) var delegateUnbindCount: Int = 0

    /// 指示驱动桩当前是否仍持有非空数据源指针，便于无解引用安全断言 deinit 清理结果。
    var hasDataSource: Bool {
        unmanagedDataSource != nil
    }

    /// 指示驱动桩当前是否仍持有非空代理指针，便于无解引用安全断言 deinit 清理结果。
    var hasDelegate: Bool {
        unmanagedDelegate != nil
    }

    /// 读写模拟系统 assign 非持有语义的预览数据源引用并统计显式置空次数。
    var previewDataSource: (any QLPreviewPanelDataSource)? {
        get { unmanagedDataSource?.takeUnretainedValue() as? any QLPreviewPanelDataSource }
        set {
            unmanagedDataSource = newValue.map { Unmanaged.passUnretained($0) }
            if newValue == nil {
                dataSourceUnbindCount += 1
            }
        }
    }

    /// 读写模拟系统 assign 非持有语义的预览代理引用并统计显式置空次数。
    var previewDelegate: AnyObject? {
        get { unmanagedDelegate?.takeUnretainedValue() }
        set {
            unmanagedDelegate = newValue.map { Unmanaged.passUnretained($0) }
            if newValue == nil {
                delegateUnbindCount += 1
            }
        }
    }

    /// 记录响应链控制权同步调用并触发外部注入的控制权模拟回调。
    func updateController() {
        calls.append(.updateController)
        onUpdateController?(self)
    }

    /// 记录面板重载预览数据源条目列表的调用。
    func reloadData() {
        calls.append(.reloadData)
    }

    /// 记录面板立即刷新当前可见预览条目的调用。
    func refreshCurrentPreviewItem() {
        calls.append(.refreshCurrentPreviewItem)
    }

    /// 模拟前置显示预览面板并将可见状态更新为真。
    func orderFront(_: Any?) {
        calls.append(.orderFront)
        isVisible = true
    }

    /// 模拟隐藏预览面板并将可见状态更新为假。
    func orderOut(_: Any?) {
        calls.append(.orderOut)
        isVisible = false
    }

    /// 清空已记录的面板方法调用序列以便分阶段断言。
    func resetCalls() {
        calls.removeAll()
    }
}

/// 模拟接管系统预览面板的其他控制器以验证不会发生跨控制器误清或覆写。
private final class OtherPreviewController: NSObject, QLPreviewPanelDataSource {
    /// 返回占位的零条预览项以遵循 QLPreviewPanelDataSource 协议。
    nonisolated func numberOfPreviewItems(in _: QLPreviewPanel?) -> Int {
        0
    }

    /// 返回空预览条目以遵循 QLPreviewPanelDataSource 协议。
    nonisolated func previewPanel(_: QLPreviewPanel?, previewItemAt _: Int) -> (any QLPreviewItem)? {
        nil
    }
}

/// 覆盖 NativeQuickLookPresenter 全生命周期、未授权保护、安全解绑与只读回退的测试套件。
@Suite(.serialized)
@MainActor
struct NativeQuickLookPresenterTests {
    /// 验证首次呈现先同步控制权、挂载数据源与代理、重载数据并以不抢焦点方式 orderFront。
    @Test
    func firstPresentationAttachesControllerReloadsAndOrdersFront() throws {
        _ = NSApplication.shared
        let fileURL = URL(fileURLWithPath: ActionsTestConstants.sampleQuickLookFilePath)
        let (presenter, driver) = makeAttachedHarness()

        try presenter.previewFile(at: fileURL)

        #expect(driver.isVisible == true)
        #expect(driver.previewDataSource === presenter)
        #expect(driver.previewDelegate === presenter)
        #expect(driver.calls.first == .updateController)
        #expect(driver.calls.contains(.reloadData))
        #expect(driver.calls.last == .orderFront)
        #expect(!driver.calls.contains(.refreshCurrentPreviewItem))
        #expect(presenter.numberOfPreviewItems(in: nil) == 1)
        #expect(presenter.previewPanel(nil, previewItemAt: 0)?.previewItemURL == fileURL.standardizedFileURL)
    }

    /// 验证 updateController 未授予控制权时绝不篡改面板上既有的 previewDataSource 与 previewDelegate。
    @Test
    func uncontrolledUpdateDoesNotOverwriteExistingDataSourceOrDelegate() throws {
        _ = NSApplication.shared
        let fileURL = URL(fileURLWithPath: ActionsTestConstants.sampleQuickLookFilePath)
        let other = OtherPreviewController()
        let driver = MockPreviewPanelDriver()
        driver.previewDataSource = other
        driver.previewDelegate = other
        let presenter = NativeQuickLookPresenter(panelProvider: { driver })

        try presenter.previewFile(at: fileURL)

        #expect(driver.previewDataSource === other)
        #expect(driver.previewDelegate === other)
        #expect(driver.calls == [.updateController, .orderFront])
    }

    /// 验证已可见态切换新文件时依次触发 updateController、reloadData、refreshCurrentPreviewItem 与 orderFront。
    @Test
    func switchingFileWhileVisibleRefreshesCurrentPreviewItem() throws {
        _ = NSApplication.shared
        let firstURL = URL(fileURLWithPath: ActionsTestConstants.sampleQuickLookFilePath)
        let secondURL = URL(fileURLWithPath: ActionsTestConstants.sampleQuickLookSecondFilePath)
        let (presenter, driver) = makeAttachedHarness()

        try presenter.previewFile(at: firstURL)
        driver.resetCalls()
        try presenter.previewFile(at: secondURL)

        #expect(driver.isVisible == true)
        #expect(driver.calls == [.updateController, .reloadData, .reloadData, .refreshCurrentPreviewItem, .orderFront])
        #expect(presenter.previewPanel(nil, previewItemAt: 0)?.previewItemURL == secondURL.standardizedFileURL)
    }

    /// 验证对已可见的同一文件再次触发预览时调用 orderOut 并解绑归属自身的数据源与代理。
    @Test
    func togglingSameFileWhileVisibleOrdersOutAndUnbindsSelfReferences() throws {
        _ = NSApplication.shared
        let rawURL = URL(fileURLWithPath: ActionsTestConstants.sampleQuickLookFilePath)
        let (presenter, driver) = makeAttachedHarness()

        try presenter.previewFile(at: rawURL)
        driver.resetCalls()
        try presenter.previewFile(at: rawURL.standardizedFileURL)

        #expect(driver.isVisible == false)
        #expect(driver.calls == [.orderOut])
        #expect(driver.previewDataSource == nil)
        #expect(driver.previewDelegate == nil)
        #expect(presenter.numberOfPreviewItems(in: nil) == 0)
    }

    /// 验证 windowWillClose 仅解绑属于自身的面板引用，绝不误清其他控制器的指针。
    @Test
    func windowWillCloseUnbindsSelfAndPreservesOtherController() throws {
        _ = NSApplication.shared
        let fileURL = URL(fileURLWithPath: ActionsTestConstants.sampleQuickLookFilePath)
        let (presenter, driver) = makeAttachedHarness()
        try presenter.previewFile(at: fileURL)

        presenter.windowWillClose(Notification(name: NSWindow.willCloseNotification, object: driver))
        #expect(driver.previewDataSource == nil)
        #expect(driver.previewDelegate == nil)
        #expect(presenter.numberOfPreviewItems(in: nil) == 0)

        let other = OtherPreviewController()
        let (secondPresenter, secondDriver) = makeAttachedHarness()
        try secondPresenter.previewFile(at: fileURL)
        secondDriver.previewDataSource = other
        secondDriver.previewDelegate = other

        secondPresenter.windowWillClose(Notification(name: NSWindow.willCloseNotification, object: secondDriver))
        #expect(secondDriver.previewDataSource === other)
        #expect(secondDriver.previewDelegate === other)
    }

    /// 验证 deinit 自动置空归属自身的面板数据源与代理且绝不误清已切换至他人的指针。
    @Test
    func deinitUnbindsOwnedReferencesAndPreservesOtherController() throws {
        _ = NSApplication.shared
        let fileURL = URL(fileURLWithPath: ActionsTestConstants.sampleQuickLookFilePath)
        let ownedDriver = MockPreviewPanelDriver()
        try presentAndReleasePresenter(on: ownedDriver, fileURL: fileURL, takeoverBy: nil)
        #expect(ownedDriver.hasDataSource == false)
        #expect(ownedDriver.hasDelegate == false)
        #expect(ownedDriver.dataSourceUnbindCount == 1)
        #expect(ownedDriver.delegateUnbindCount == 1)

        let other = OtherPreviewController()
        let sharedDriver = MockPreviewPanelDriver()
        try presentAndReleasePresenter(on: sharedDriver, fileURL: fileURL, takeoverBy: other)
        #expect(sharedDriver.previewDataSource === other)
        #expect(sharedDriver.previewDelegate === other)
        #expect(sharedDriver.dataSourceUnbindCount == 0)
        #expect(sharedDriver.delegateUnbindCount == 0)
    }

    /// 验证系统无共享预览面板时走只读回退不执行文件，回退显式失败时抛出 actionFailed 错误。
    @Test
    func nilPanelUsesReadOnlyFallbackAndThrowsWhenFallbackReturnsFalse() throws {
        let rawURL = URL(fileURLWithPath: ActionsTestConstants.sampleQuickLookFilePath)
        var fallbackOpened: [URL] = []
        let successPresenter = NativeQuickLookPresenter(
            panelProvider: { nil },
            fallbackOpener: { url in
                fallbackOpened.append(url)
                return true
            }
        )
        try successPresenter.previewFile(at: rawURL)
        #expect(fallbackOpened == [rawURL.standardizedFileURL])

        let failingPresenter = NativeQuickLookPresenter(
            panelProvider: { nil },
            fallbackOpener: { _ in false }
        )
        #expect {
            try failingPresenter.previewFile(at: rawURL)
        } throws: { error in
            guard let domainError = error as? SmartDesktopError else {
                return false
            }
            return domainError.code == .actionFailed
                && domainError.userMessage == ActionsConstants.quickLookFallbackFailureMessage
        }
    }

    /// 构造并在 updateController 回调中自动授权挂载控制权的预览器与面板驱动夹具。
    private func makeAttachedHarness() -> (NativeQuickLookPresenter, MockPreviewPanelDriver) {
        let driver = MockPreviewPanelDriver()
        let presenter = NativeQuickLookPresenter(panelProvider: { driver })
        driver.onUpdateController = { [weak presenter] panel in
            presenter?.attachController(to: panel)
        }
        return (presenter, driver)
    }

    /// 在局部作用域内完成预览挂载、可选接管并销毁预览器以触发 deinit 安全解绑校验。
    private func presentAndReleasePresenter(
        on driver: MockPreviewPanelDriver,
        fileURL: URL,
        takeoverBy other: OtherPreviewController?
    ) throws {
        var presenter: NativeQuickLookPresenter? = NativeQuickLookPresenter(panelProvider: { driver })
        driver.onUpdateController = { [weak presenter] panel in
            presenter?.attachController(to: panel)
        }
        try presenter?.previewFile(at: fileURL)
        #expect(driver.previewDataSource === presenter)
        if let other {
            driver.previewDataSource = other
            driver.previewDelegate = other
        }
        driver.onUpdateController = nil
        presenter = nil
    }
}
