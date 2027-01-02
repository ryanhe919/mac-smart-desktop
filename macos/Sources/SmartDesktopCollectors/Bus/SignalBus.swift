// 定义采集器统一信号模型、采集器协议与支持多订阅和暂停控制的事件总线。
import Foundation
import SmartDesktopCore

/// 枚举本地感知采集层向核心状态服务发布的八类标准化实时信号与插件事件。
public enum CollectorSignal: Sendable, Equatable {
    case projectsUpdated([ProjectSignalItem])
    case portsUpdated([DevPortSignalItem])
    case inboxUpdated([InboxSignalItem])
    case activeAppChanged(bundleId: String, appName: String)
    case iTermSessionsUpdated(paths: Set<String>)
    case chromeTabsUpdated([ChromeTabSignalItem])
    case pluginSignalUpdated(PluginSignalData)
    case pluginStateChanged(PluginStateChangedPayload)
}

/// 抽象所有后台本地感知采集器的统一生命周期与手动刷新协议。
public protocol SignalCollector: AnyObject, Sendable {
    /// 返回采集器用于日志与诊断的稳定唯一标识。
    var collectorId: String { get }

    /// 启动后台监听或定时采集并通过回调持续发布实时信号。
    func start(emit: @escaping @Sendable (CollectorSignal) -> Void) async

    /// 停止监听任务并释放全部系统资源与通知观察者。
    func stop() async

    /// 立即触发一次非阻塞增量采集刷新。
    func refreshNow() async
}

/// 并发安全的异步广播事件总线，支持多消费者订阅以及全局暂停与恢复控制。
public final class SignalBus: @unchecked Sendable {
    private let lock = NSLock()
    private var continuations: [UUID: AsyncStream<CollectorSignal>.Continuation] = [:]
    private var paused: Bool = false

    /// 初始化本地感知信号事件总线。
    public init() {}

    /// 返回当前事件总线是否处于暂停投递状态。
    public var isPaused: Bool {
        lock.withLock { paused }
    }

    /// 切换事件总线的暂停或恢复状态，暂停期间忽略新发布的信号。
    public func setPaused(_ shouldPause: Bool) {
        lock.withLock { paused = shouldPause }
    }

    /// 创建一个独立接收后续所有非暂停信号的异步事件流订阅。
    public func subscribe() -> AsyncStream<CollectorSignal> {
        let token = UUID()
        return AsyncStream { continuation in
            lock.withLock {
                continuations[token] = continuation
            }
            continuation.onTermination = { [weak self] _ in
                self?.removeSubscriber(token)
            }
        }
    }

    /// 将单条采集信号广播至全部活跃订阅者，总线暂停期间仅放行插件生命周期控制状态变更事件。
    public func publish(_ signal: CollectorSignal) {
        let bypassPause = isPauseExemptControlSignal(signal)
        let snapshot = lock.withLock { () -> [AsyncStream<CollectorSignal>.Continuation] in
            guard !paused || bypassPause else {
                return []
            }
            return Array(continuations.values)
        }
        for continuation in snapshot {
            continuation.yield(signal)
        }
    }

    /// 判断信号是否为不受感知暂停阻塞的插件生命周期状态控制事件。
    private func isPauseExemptControlSignal(_ signal: CollectorSignal) -> Bool {
        if case .pluginStateChanged = signal {
            return true
        }
        return false
    }

    /// 关闭并清理全部活跃事件流订阅以配合应用安全退出。
    public func finishAll() {
        let active = lock.withLock { () -> [AsyncStream<CollectorSignal>.Continuation] in
            let all = Array(continuations.values)
            continuations.removeAll()
            return all
        }
        for continuation in active {
            continuation.finish()
        }
    }

    /// 从活跃订阅映射中移除已终止的订阅令牌。
    private func removeSubscriber(_ token: UUID) {
        lock.withLock {
            _ = continuations.removeValue(forKey: token)
        }
    }
}
