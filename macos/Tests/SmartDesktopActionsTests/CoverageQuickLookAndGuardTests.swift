// 覆盖 QuickLookPreviewController 边界解绑、宿主响应链回调及 ActionPathGuard 极端路径守卫场景。
import AppKit
import Foundation
import QuickLookUI
import SmartDesktopActions
import SmartDesktopCore
import Testing

/// 定义 QuickLook 与 ActionPathGuard 覆盖率补齐测试使用的集中常量。
private enum CoverageQuickLookConstants {
    static let tempDirPrefix: String = "sd-cov-ql-" // 临时路径守卫测试目录前缀
    static let sampleFileName: String = "preview.txt" // 临时预览常规文件名
    static let sampleFileContent: String = "preview payload" // 临时预览文件内容
    static let invalidPreviewIndex: Int = 1 // 超出单文件预览范围的索引边界值
    static let negativePreviewIndex: Int = -1 // 负数预览条目索引边界值
}

/// 替代系统 QLPreviewPanel 的轻量测试驱动桩，用于验证挂载与解绑边界。
@MainActor
private final class BoundaryPanelDriver: PreviewPanelDriver {
    var isVisible: Bool = false
    var previewDataSource: (any QLPreviewPanelDataSource)?
    var previewDelegate: AnyObject?
    var onUpdateController: ((BoundaryPanelDriver) -> Void)?
    private(set) var reloadCount: Int = 0
    private(set) var orderOutCount: Int = 0

    /// 触发控制权同步回调。
    func updateController() {
        onUpdateController?(self)
    }

    /// 累加数据源重载计数。
    func reloadData() {
        reloadCount += 1
    }

    /// 占位实现刷新当前预览条目。
    func refreshCurrentPreviewItem() {}

    /// 标记面板为可见状态。
    func orderFront(_: Any?) {
        isVisible = true
    }

    /// 标记面板为不可见状态并累加关闭计数。
    func orderOut(_: Any?) {
        isVisible = false
        orderOutCount += 1
    }
}

/// 模拟第三方预览面板数据源控制器，用于校验解绑时不会误清他人引用。
private final class ForeignPreviewController: NSObject, QLPreviewPanelDataSource {
    /// 返回零条目占位实现。
    nonisolated func numberOfPreviewItems(in _: QLPreviewPanel?) -> Int {
        0
    }

    /// 返回空条目占位实现。
    nonisolated func previewPanel(_: QLPreviewPanel?, previewItemAt _: Int) -> (any QLPreviewItem)? {
        nil
    }
}

/// 覆盖 QuickLookPreviewController 全部边界与 ActionPathGuard 剩余分支的测试套件。
@Suite(.serialized)
@MainActor
struct CoverageQuickLookAndGuardTests {
    /// 验证 attachController(to: nil) 与 detachController 覆盖空面板、自身解绑与第三方保护分支。
    @Test
    func attachAndDetachControllerHandleNilSelfAndForeignReferences() {
        let presenter = NativeQuickLookPresenter(panelProvider: { nil })
        presenter.attachController(to: nil)
        presenter.detachController(from: nil)

        let driver = BoundaryPanelDriver()
        presenter.attachController(to: driver)
        #expect(driver.previewDataSource === presenter)
        #expect(driver.previewDelegate === presenter)
        #expect(driver.reloadCount == 1)

        presenter.detachController(from: driver)
        #expect(driver.previewDataSource == nil)
        #expect(driver.previewDelegate == nil)

        let foreign = ForeignPreviewController()
        driver.previewDataSource = foreign
        driver.previewDelegate = foreign
        presenter.detachController(from: driver)
        #expect(driver.previewDataSource === foreign)
        #expect(driver.previewDelegate === foreign)
    }

    /// 验证 windowWillClose 收到空对象或其他窗口通知时仍解绑内部持有的 controlledPanel。
    @Test
    func windowWillCloseUnbindsActiveControlledPanelWhenNotificationObjectDiffers() throws {
        _ = NSApplication.shared
        let fileURL = URL(fileURLWithPath: ActionsTestConstants.sampleQuickLookFilePath)
        let driver = BoundaryPanelDriver()
        let presenter = NativeQuickLookPresenter(panelProvider: { driver })
        driver.onUpdateController = { [weak presenter] panel in
            presenter?.attachController(to: panel)
        }

        try presenter.previewFile(at: fileURL)
        #expect(driver.previewDataSource === presenter)
        #expect(presenter.numberOfPreviewItems(in: nil) == 1)
        #expect(presenter.previewPanel(nil, previewItemAt: CoverageQuickLookConstants.invalidPreviewIndex) == nil)
        #expect(presenter.previewPanel(nil, previewItemAt: CoverageQuickLookConstants.negativePreviewIndex) == nil)

        presenter.windowWillClose(Notification(name: NSWindow.willCloseNotification, object: nil))
        #expect(driver.previewDataSource == nil)
        #expect(driver.previewDelegate == nil)
        #expect(presenter.numberOfPreviewItems(in: nil) == 0)
        #expect(presenter.previewPanel(nil, previewItemAt: 0) == nil)
    }

    /// 验证隐形宿主窗口响应链三回调 accepts/begin/endPreviewPanelControl 与 QLPreviewPanel 桥接属性。
    @Test
    func hostWindowResponderCallbacksAndSharedPanelBridgePropertiesWorkSafely() throws {
        _ = NSApplication.shared
        let fileURL = URL(fileURLWithPath: ActionsTestConstants.sampleQuickLookFilePath)
        let driver = BoundaryPanelDriver()
        let presenter = NativeQuickLookPresenter(panelProvider: { driver })
        driver.onUpdateController = { [weak presenter] panel in
            presenter?.attachController(to: panel)
        }

        try presenter.previewFile(at: fileURL)
        if let hostWindow = NSApplication.shared.windows.first(where: { $0.alphaValue == 0 && $0.level == .floating }) {
            #expect(hostWindow.canBecomeKey == true)
            #expect(hostWindow.canBecomeMain == true)
            #expect(hostWindow.acceptsPreviewPanelControl(nil) == true)
            hostWindow.beginPreviewPanelControl(nil)
            hostWindow.endPreviewPanelControl(nil)
        }

        if let sharedPanel = QLPreviewPanel.shared() {
            let previousDataSource = sharedPanel.previewDataSource
            let previousDelegate = sharedPanel.previewDelegate
            sharedPanel.previewDataSource = presenter
            sharedPanel.previewDelegate = presenter
            #expect(sharedPanel.previewDataSource === presenter)
            #expect(sharedPanel.previewDelegate === presenter)
            sharedPanel.previewDataSource = previousDataSource
            sharedPanel.previewDelegate = previousDelegate
        }
    }

    /// 验证默认初始化的 NativeQuickLookPresenter 构造器与空授权根目录 ActionPathGuard 边界。
    @Test
    func defaultInitPresenterAndUnrestrictedActionPathGuardWorkAsExpected() throws {
        let defaultPresenter = NativeQuickLookPresenter()
        #expect(defaultPresenter.numberOfPreviewItems(in: nil) == 0)

        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(CoverageQuickLookConstants.tempDirPrefix + UUID().uuidString, isDirectory: true)
        let file = root.appendingPathComponent(CoverageQuickLookConstants.sampleFileName)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data(CoverageQuickLookConstants.sampleFileContent.utf8).write(to: file)

        let defaultGuard = ActionPathGuard()
        #expect {
            _ = try defaultGuard.validatePath(root.path, expectedKind: .directory)
        } throws: { error in
            (error as? SmartDesktopError)?.code == .actionForbidden
        }
        #expect {
            _ = try defaultGuard.validatePath(file.path, expectedKind: .regularFile)
        } throws: { error in
            (error as? SmartDesktopError)?.code == .actionForbidden
        }

        let unrestrictedGuard = ActionPathGuard(allowUnrestrictedPaths: true)
        let validatedDir = try unrestrictedGuard.validatePath(root.path, expectedKind: .directory)
        #expect(validatedDir.isDirectory == true)
        let validatedFile = try unrestrictedGuard.validatePath(file.path, expectedKind: .regularFile)
        #expect(validatedFile.isDirectory == false)

        let trailingSlashRoot = URL(fileURLWithPath: root.path + "/")
        let trailingGuard = ActionPathGuard(authorizedRoots: [trailingSlashRoot])
        let validatedInside = try trailingGuard.validatePath(file.path, expectedKind: .fileOrDirectory)
        #expect(validatedInside.url == file.resolvingSymlinksInPath())
    }
}
