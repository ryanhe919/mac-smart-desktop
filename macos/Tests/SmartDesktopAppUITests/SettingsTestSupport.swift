// 提供原生设置与系统权限测试共用的 MockSystemPermissionService 桩与状态构造方法。
import Foundation
@testable import SmartDesktopApp

/// 替代真实系统 TCC 与 AppleEvents 接口以记录探测、请求和跳转调用的线程安全权限桩。
final class MockSystemPermissionService: SystemPermissionProviding, @unchecked Sendable {
    private let lock = NSLock()
    private var baseStates: [SystemPermissionID: SystemPermissionState]
    private var requestResults: [SystemPermissionID: SystemPermissionState]
    private var refreshCalls: [[SystemPermissionID: SystemPermissionState]] = []
    private var requestedItems: [(SystemPermissionID, SystemPermissionState)] = []
    private var openedSettingsIds: [SystemPermissionID] = []

    /// 使用基础权限状态映射和单项请求结果表初始化权限测试桩。
    init(
        baseStates: [SystemPermissionID: SystemPermissionState] = [:],
        requestResults: [SystemPermissionID: SystemPermissionState] = [:]
    ) {
        self.baseStates = baseStates
        self.requestResults = requestResults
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

    /// 构造全部十项系统权限均处于已授权状态的标准状态字典。
    static func allGrantedStates() -> [SystemPermissionID: SystemPermissionState] {
        Dictionary(uniqueKeysWithValues: SystemPermissionID.allCases.map { ($0, SystemPermissionState.granted) })
    }
}
