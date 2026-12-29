// 监听 macOS 前台应用激活通知以纯事件驱动方式采集活跃应用切换记录。
import AppKit
import Foundation
import SmartDesktopCore

/// 零轮询开销的前台活跃应用切换感知采集器。
public final class ActiveAppCollector: SignalCollector, @unchecked Sendable {
    public let collectorId: String = CollectorsConstants.collectorIdActiveApp

    private let lock = NSLock()
    private var emitHandler: (@Sendable (CollectorSignal) -> Void)?
    private var activationObserver: (any NSObjectProtocol)?
    private var isPaused: Bool = false
    private var isRunning: Bool = false

    /// 初始化前台活跃应用切换采集器。
    public init() {}

    /// 注册 NSWorkspace 应用激活通知观察者并立即上报当前前台应用。
    public func start(emit: @escaping @Sendable (CollectorSignal) -> Void) async {
        lock.withLock {
            emitHandler = emit
            isRunning = true
        }
        installObserver()
        await refreshNow()
    }

    /// 移除应用激活通知观察者并停止后续信号发布。
    public func stop() async {
        let observer = lock.withLock { () -> (any NSObjectProtocol)? in
            isRunning = false
            emitHandler = nil
            let current = activationObserver
            activationObserver = nil
            return current
        }
        if let observer {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
    }

    /// 切换采集器暂停状态，暂停期间忽略应用切换通知。
    public func setPaused(_ paused: Bool) {
        lock.withLock { isPaused = paused }
    }

    /// 读取并上报当前最前端活跃应用的包标识与本地化名称。
    public func refreshNow() async {
        guard let frontmost = NSWorkspace.shared.frontmostApplication else {
            return
        }
        emitApplication(frontmost)
    }

    /// 向 NSWorkspace 通知中心注册应用切换监听回调。
    private func installObserver() {
        let observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: nil
        ) { [weak self] notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
                return
            }
            self?.emitApplication(app)
        }
        let previous = lock.withLock { () -> (any NSObjectProtocol)? in
            let old = activationObserver
            activationObserver = observer
            return old
        }
        if let previous {
            NSWorkspace.shared.notificationCenter.removeObserver(previous)
        }
    }

    /// 从运行中的应用对象提取标识与名称并在运行非暂停态下发布事件。
    private func emitApplication(_ app: NSRunningApplication) {
        let context = lock.withLock { () -> (emit: (@Sendable (CollectorSignal) -> Void)?, active: Bool) in
            (emitHandler, isRunning && !isPaused)
        }
        guard context.active, let emit = context.emit else {
            return
        }
        let bundleId = app.bundleIdentifier ?? ""
        let appName = app.localizedName ?? bundleId
        guard !bundleId.isEmpty || !appName.isEmpty else {
            return
        }
        emit(.activeAppChanged(bundleId: bundleId, appName: appName))
    }
}
