// 封装周期轮询采集器共享的息屏休眠监听、暂停门控与可取消定时刷新循环。
import AppKit
import Foundation

/// 管理周期型本地感知采集器的运行状态、息屏暂停监听与后台定时轮询任务。
final class PeriodicCollectorLoop: @unchecked Sendable {
    private let pollIntervalSeconds: TimeInterval
    private let lock = NSLock()

    private var pollTask: Task<Void, Never>?
    private var sleepObservers: [any NSObjectProtocol] = []
    private var isRunning: Bool = false
    private var isPaused: Bool = false
    private var isScreenAsleep: Bool = false

    /// 使用经下限钳制的轮询间隔秒数初始化周期采集循环调度器。
    init(pollIntervalSeconds: TimeInterval) {
        self.pollIntervalSeconds = pollIntervalSeconds
    }

    /// 在实例释放前取消后台轮询任务并移除全部息屏唤醒观察者。
    deinit {
        stop()
    }

    /// 返回当前采集器是否处于运行中、未暂停且亮屏允许执行刷新的活跃状态。
    var isActive: Bool {
        lock.withLock { isRunning && !isPaused && !isScreenAsleep }
    }

    /// 切换采集器暂停状态，暂停期间自动跳过周期轮询刷新。
    func setPaused(_ paused: Bool) {
        lock.withLock { isPaused = paused }
    }

    /// 标记运行态、挂载息屏休眠监听、立即执行首次刷新并启动周期后台轮询协程。
    func start(refresh: @escaping @Sendable () async -> Void) async {
        lock.withLock { isRunning = true }
        installSleepObservers(refresh: refresh)
        await refresh()
        startPollingLoop(refresh: refresh)
    }

    /// 标记停用态、取消周期轮询协程并清理全部系统息屏与唤醒观察者。
    func stop() {
        let resources = lock.withLock { () -> (Task<Void, Never>?, [any NSObjectProtocol]) in
            isRunning = false
            let task = pollTask
            let observers = sleepObservers
            pollTask = nil
            sleepObservers = []
            return (task, observers)
        }
        resources.0?.cancel()
        let center = NSWorkspace.shared.notificationCenter
        for observer in resources.1 {
            center.removeObserver(observer)
        }
    }

    /// 启动按固定间隔重复调用刷新回调的可取消后台协程。
    private func startPollingLoop(refresh: @escaping @Sendable () async -> Void) {
        let sleepNanos = UInt64(pollIntervalSeconds * Double(CollectorsConstants.nanosecondsPerSecond))
        let task = Task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: sleepNanos)
                guard !Task.isCancelled else {
                    break
                }
                await refresh()
            }
        }
        let result = lock.withLock { () -> (old: Task<Void, Never>?, keepNew: Bool) in
            let old = pollTask
            guard isRunning else {
                pollTask = nil
                return (old, false)
            }
            pollTask = task
            return (old, true)
        }
        result.old?.cancel()
        if !result.keepNew {
            task.cancel()
        }
    }

    /// 监听系统息屏、休眠与唤醒通知，息屏期暂停轮询并在亮屏唤醒后立即补刷一次。
    private func installSleepObservers(refresh: @escaping @Sendable () async -> Void) {
        let center = NSWorkspace.shared.notificationCenter
        let sleepNames: [NSNotification.Name] = [
            NSWorkspace.screensDidSleepNotification,
            NSWorkspace.willSleepNotification,
        ]
        let wakeNames: [NSNotification.Name] = [
            NSWorkspace.screensDidWakeNotification,
            NSWorkspace.didWakeNotification,
        ]
        var created: [any NSObjectProtocol] = []
        for name in sleepNames {
            created.append(center.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
                self?.lock.withLock { self?.isScreenAsleep = true }
            })
        }
        for name in wakeNames {
            created.append(center.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
                self?.lock.withLock { self?.isScreenAsleep = false }
                Task {
                    await refresh()
                }
            })
        }
        let previous = lock.withLock { () -> [any NSObjectProtocol] in
            let old = sleepObservers
            sleepObservers = created
            return old
        }
        for observer in previous {
            center.removeObserver(observer)
        }
    }
}
