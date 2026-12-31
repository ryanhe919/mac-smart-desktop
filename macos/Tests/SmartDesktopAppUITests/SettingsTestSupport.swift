// 提供原生设置与系统权限测试共用的权限桩、后台探测记录器及同步闸门辅助类型。
import Foundation
@testable import SmartDesktopApp

/// 替代真实系统 TCC 与 AppleEvents 接口以记录探测、请求和跳转调用的线程安全权限桩。
final class MockSystemPermissionService: SystemPermissionProviding, @unchecked Sendable {
    private let lock = NSLock()
    private var baseStates: [SystemPermissionID: SystemPermissionState]
    private var requestResults: [SystemPermissionID: SystemPermissionState]
    private var backgroundProbeHandler: (@Sendable (SystemPermissionID) async -> SystemPermissionState?)?
    private var refreshCalls: [[SystemPermissionID: SystemPermissionState]] = []
    private var requestedItems: [(SystemPermissionID, SystemPermissionState)] = []
    private var openedSettingsIds: [SystemPermissionID] = []
    private var backgroundProbedIds: [SystemPermissionID] = []

    /// 使用基础权限状态映射、单项请求结果表与可选后台静默探测闭包初始化权限测试桩。
    init(
        baseStates: [SystemPermissionID: SystemPermissionState] = [:],
        requestResults: [SystemPermissionID: SystemPermissionState] = [:],
        backgroundProbeHandler: (@Sendable (SystemPermissionID) async -> SystemPermissionState?)? = nil
    ) {
        self.baseStates = baseStates
        self.requestResults = requestResults
        self.backgroundProbeHandler = backgroundProbeHandler
    }

    /// 更新后续被动探测返回的基础权限状态映射。
    func setBaseStates(_ nextStates: [SystemPermissionID: SystemPermissionState]) {
        lock.withLock { baseStates = nextStates }
    }

    /// 记录被动静默探测调用并融合完全磁盘访问覆盖逻辑与已探测目录状态返回快照。
    func refreshSnapshot(
        probedFolderStates: [SystemPermissionID: SystemPermissionState]
    ) -> SystemPermissionSnapshot {
        lock.withLock {
            refreshCalls.append(probedFolderStates)
            var merged = baseStates
            let fdaGranted = merged[.fullDiskAccess] == .granted
            for id in SystemPermissionID.allCases where id.isProtectedFolder {
                merged[id] = fdaGranted
                    ? .coveredByFullDiskAccess
                    : (probedFolderStates[id] ?? merged[id] ?? .notDetermined)
            }
            return SystemPermissionSnapshot(
                states: merged,
                refreshedAtMs: AppUITestConstants.permSnapshotTimestampMs
            )
        }
    }

    /// 记录用户显式触发的单步权限请求并返回预设的新权限状态。
    func requestPermission(
        _ id: SystemPermissionID,
        currentState: SystemPermissionState
    ) async -> SystemPermissionState {
        lock.withLock {
            requestedItems.append((id, currentState))
            let resolved = requestResults[id] ?? .granted
            baseStates[id] = resolved
            return resolved
        }
    }

    /// 记录打开 macOS 系统设置对应隐私子页面的调用。
    func openSystemSettings(for id: SystemPermissionID) {
        lock.withLock { openedSettingsIds.append(id) }
    }

    /// 记录后台静默唤醒探测调用并委托给测试注入的异步处理闭包。
    func probeBackgroundAutomationPassively(
        for id: SystemPermissionID
    ) async -> SystemPermissionState? {
        let handler: (@Sendable (SystemPermissionID) async -> SystemPermissionState?)? = lock.withLock {
            backgroundProbedIds.append(id)
            return backgroundProbeHandler
        }
        guard let handler else {
            return nil
        }
        return await handler(id)
    }

    /// 返回迄今被动探测调用接收的目录状态历史记录。
    func recordedRefreshes() -> [[SystemPermissionID: SystemPermissionState]] {
        lock.withLock { refreshCalls }
    }

    /// 返回迄今主动权限请求记录列表。
    func recordedRequests() -> [(SystemPermissionID, SystemPermissionState)] {
        lock.withLock { requestedItems }
    }

    /// 返回迄今直接跳转系统设置页的权限标识列表。
    func recordedSettingsOpens() -> [SystemPermissionID] {
        lock.withLock { openedSettingsIds }
    }

    /// 返回迄今被调度的后台静默唤醒探测权限标识记录。
    func recordedBackgroundProbes() -> [SystemPermissionID] {
        lock.withLock { backgroundProbedIds }
    }

    /// 构造全部十项系统权限均处于已授权状态的标准状态字典。
    static func allGrantedStates() -> [SystemPermissionID: SystemPermissionState] {
        Dictionary(uniqueKeysWithValues: SystemPermissionID.allCases.map { ($0, SystemPermissionState.granted) })
    }
}

/// 仅实现协议必选方法以验证 SystemPermissionProviding 默认后台探测扩展返回空值的精简测试桩。
struct MinimalDefaultPermissionStub: SystemPermissionProviding {
    let states: [SystemPermissionID: SystemPermissionState]

    /// 返回基于预置权限字典构造的只读权限状态快照。
    func refreshSnapshot(
        probedFolderStates: [SystemPermissionID: SystemPermissionState]
    ) -> SystemPermissionSnapshot {
        SystemPermissionSnapshot(
            states: states,
            refreshedAtMs: AppUITestConstants.permSnapshotTimestampMs
        )
    }

    /// 直接回传当前权限状态而不触发任何系统交互。
    func requestPermission(
        _ id: SystemPermissionID,
        currentState: SystemPermissionState
    ) async -> SystemPermissionState {
        currentState
    }

    /// 空操作占位实现，不打开任何真实系统设置页面。
    func openSystemSettings(for id: SystemPermissionID) {}
}

/// 记录自动化权限探测中每次外部进程查询、后台启动、权限判定与轮询休眠调用的线程安全记录器。
final class AutomationProbeRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private let runningBundleIds: Set<String>
    private let resolvedAppURL: URL?
    private let launchResult: Bool
    private var passiveQueue: [SystemPermissionState]
    private let passiveFallback: SystemPermissionState
    private let activeResponse: SystemPermissionState
    private var launches: [URL] = []
    private var determines: [(bundleId: String, askUserIfNeeded: Bool)] = []
    private var sleeps: [UInt64] = []

    /// 使用可配置的运行状态、应用路径、启动结果与分模式探测响应初始化记录器。
    init(
        runningBundleIds: Set<String> = [],
        resolvedAppURL: URL? = URL(fileURLWithPath: AppUITestConstants.systemEventsFakeAppPath),
        launchResult: Bool = true,
        passiveResponses: [SystemPermissionState] = [],
        passiveFallback: SystemPermissionState = .targetNotRunning,
        activeResponse: SystemPermissionState = .granted
    ) {
        self.runningBundleIds = runningBundleIds
        self.resolvedAppURL = resolvedAppURL
        self.launchResult = launchResult
        passiveQueue = passiveResponses
        self.passiveFallback = passiveFallback
        self.activeResponse = activeResponse
    }

    /// 构造注入至 SystemPermissionService 的确定性外部自动化探测 I/O 边界对象。
    func makeIO() -> AutomationProbeIO {
        AutomationProbeIO(
            isAppRunning: { [self] bundleId in
                lock.withLock { runningBundleIds.contains(bundleId) }
            },
            resolveAppURL: { [self] _, _ in
                lock.withLock { resolvedAppURL }
            },
            launchBackgroundApp: { [self] appURL in
                lock.withLock {
                    launches.append(appURL)
                    return launchResult
                }
            },
            determineAutomation: { [self] bundleId, askUserIfNeeded in
                lock.withLock {
                    determines.append((bundleId: bundleId, askUserIfNeeded: askUserIfNeeded))
                    if askUserIfNeeded {
                        return activeResponse
                    }
                    if passiveQueue.isEmpty {
                        return passiveFallback
                    }
                    return passiveQueue.removeFirst()
                }
            },
            pollSleepNanoseconds: { [self] nanoseconds in
                lock.withLock { sleeps.append(nanoseconds) }
            }
        )
    }

    /// 返回迄今记录的全部后台应用启动地址列表。
    func recordedLaunches() -> [URL] {
        lock.withLock { launches }
    }

    /// 返回迄今记录的全部 AppleEvents 自动化权限查询参数序列。
    func recordedDetermines() -> [(bundleId: String, askUserIfNeeded: Bool)] {
        lock.withLock { determines }
    }

    /// 返回迄今记录的全部轮询休眠纳秒时长列表。
    func recordedSleeps() -> [UInt64] {
        lock.withLock { sleeps }
    }
}

/// 通过可控续体队列在并发测试中精确挂起并按序唤醒异步后台权限探测的线程安全闸门。
final class SuspendedProbeGate: @unchecked Sendable {
    private let lock = NSLock()
    private var continuations: [CheckedContinuation<SystemPermissionState?, Never>?] = []
    private var enteredIds: [SystemPermissionID] = []

    /// 挂起当前后台探测调用并将续体登记到有序队列等待测试显式放行。
    func suspend(for id: SystemPermissionID) async -> SystemPermissionState? {
        await withCheckedContinuation { continuation in
            lock.withLock {
                enteredIds.append(id)
                continuations.append(continuation)
            }
        }
    }

    /// 返回迄今已进入挂起点的权限标识顺序列表。
    func recordedEntries() -> [SystemPermissionID] {
        lock.withLock { enteredIds }
    }

    /// 轮询等待直至至少指定数量的后台探测调用已进入挂起点。
    func waitForEntryCount(_ count: Int) async {
        for _ in 0 ..< AppUITestConstants.systemEventsGatePollMaxAttempts {
            if recordedEntries().count >= count {
                return
            }
            try? await Task.sleep(nanoseconds: AppUITestConstants.systemEventsGatePollStepNanos)
        }
    }

    /// 仅一次唤醒指定索引处的挂起续体并回传预设探测状态。
    func resume(at index: Int, with state: SystemPermissionState?) {
        let target: CheckedContinuation<SystemPermissionState?, Never>? = lock.withLock {
            guard index < continuations.count else {
                return nil
            }
            let pending = continuations[index]
            continuations[index] = nil
            return pending
        }
        target?.resume(returning: state)
    }
}
