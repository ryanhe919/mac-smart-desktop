// 扩展设置视图模型以管理运行态签名健康评估、绑定签名身份的目录授权持久化与权限刷新引导。
import Foundation
import SmartDesktopCore

/// 为 SettingsViewModel 扩展系统权限静默探测、运行态签名评估与单步引导授权动作。
public extension SettingsViewModel {
    /// 执行零弹窗被动权限检测，同步已决策目录复检结果、签名健康与异步探活加载生命周期。
    func refreshPermissions() {
        permissionRefreshIndicatorTask?.cancel()
        permissionRefreshIndicatorTask = nil
        isRefreshingPermissions = true
        refreshSigningHealthAndFolderPersistence()
        let snapshot = permissionService.refreshSnapshot(probedFolderStates: probedFolderStates)
        syncReprobedFolderStates(from: snapshot)
        permissions = snapshot
        clearPermissionGuideNoticeIfAllReady()
        let hasAsyncProbes = scheduleSilentBackgroundAutomationProbes(for: snapshot)
        if !hasAsyncProbes {
            scheduleRefreshIndicatorFinish()
        }
    }

    /// 仅在用户显式点击时针对单项权限执行单步主动授权，并在目录变更或冷启动超时时同步反馈。
    func requestPermission(_ id: SystemPermissionID) {
        guard requestingPermissionId == nil else {
            return
        }
        if id.supportsSilentBackgroundWakeup {
            backgroundPermissionProbeTask?.cancel()
            backgroundPermissionProbeTask = nil
            isRefreshingPermissions = false
        }
        let currentState = permissions.state(for: id)
        requestingPermissionId = id
        let service = permissionService
        Task { @MainActor [weak self] in
            let updatedState = await service.requestPermission(id, currentState: currentState)
            guard let self else {
                return
            }
            if id.isProtectedFolder {
                probedFolderStates[id] = updatedState
                folderPermissionStore.saveFolderStates(
                    probedFolderStates,
                    forIdentityKey: bundleSignature?.persistenceIdentityKey
                )
            } else if id.isAutomation, updatedState == .targetNotRunning {
                permissionGuideNotice = String(format: PermissionConstants.automationLaunchTimeoutFormat, id.title)
            }
            requestingPermissionId = nil
            refreshPermissions()
        }
    }

    /// 直接打开指定权限对应的 macOS 系统设置隐私子页面。
    func openPermissionSettings(for id: SystemPermissionID) {
        permissionService.openSystemSettings(for: id)
    }

    /// 按必需至推荐至联动应用顺位执行下一步单步引导授权并更新轻量反馈提示。
    func runGuidedPermissionStep() {
        guard let nextId = permissions.nextGuidedPermissionId else {
            permissionGuideNotice = PermissionConstants.hero.doneMsg
            return
        }
        permissionGuideNotice = String(format: PermissionConstants.hero.nextFmt, nextId.title)
        requestPermission(nextId)
    }

    /// 当全部已安装适用权限均已就绪时自动清空过期的权限引导提示文案。
    private func clearPermissionGuideNoticeIfAllReady() {
        if permissions.pendingBadgeCount == 0 {
            permissionGuideNotice = nil
        }
    }

    /// 将被动刷新中已决策目录复检得到的新状态同步写回内存缓存与绑定签名的持久化存储。
    private func syncReprobedFolderStates(from snapshot: SystemPermissionSnapshot) {
        guard snapshot.state(for: .fullDiskAccess) != .granted else {
            return
        }
        var didChange = false
        for id in SystemPermissionID.allCases where id.isProtectedFolder {
            guard let cached = probedFolderStates[id] else {
                continue
            }
            let fresh = snapshot.state(for: id)
            if fresh != cached, fresh == .granted || fresh == .denied {
                probedFolderStates[id] = fresh
                didChange = true
            }
        }
        if didChange {
            folderPermissionStore.saveFolderStates(
                probedFolderStates,
                forIdentityKey: bundleSignature?.persistenceIdentityKey
            )
        }
    }

    /// 在无挂起异步探活时短暂保留刷新指示态后收束为静息态，避免同步闪回造成假加载。
    private func scheduleRefreshIndicatorFinish() {
        let pulseNanos = PermissionConstants.refreshIndicatorPulseMs * AppConstants.nanosecondsPerMillisecond
        permissionRefreshIndicatorTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: pulseNanos)
            guard !Task.isCancelled, let self else {
                return
            }
            permissionRefreshIndicatorTask = nil
            if backgroundPermissionProbeTask == nil {
                isRefreshingPermissions = false
            }
        }
    }

    /// 同步评估当前运行包的代码签名健康度，并在签名变更或失效时自动清空旧目录授权缓存。
    private func refreshSigningHealthAndFolderPersistence() {
        let evaluated = signingInspector()
        signingHealth = evaluated.0
        bundleSignature = evaluated.1
        let currentKey = evaluated.1?.persistenceIdentityKey
        let identityChanged = hasEvaluatedSigningIdentity && lastSigningIdentityKey != currentKey
        if identityChanged {
            probedFolderStates.removeAll()
        }
        if !hasEvaluatedSigningIdentity || identityChanged {
            let restored = folderPermissionStore.loadGrantedFolderStates(forIdentityKey: currentKey)
            for (id, state) in restored where probedFolderStates[id] == nil {
                probedFolderStates[id] = state
            }
        } else if currentKey == nil {
            _ = folderPermissionStore.loadGrantedFolderStates(forIdentityKey: nil)
        }
        lastSigningIdentityKey = currentKey
        hasEvaluatedSigningIdentity = true
    }

    /// 为未运行的无界面系统服务安排静默后台唤醒探测并在全部收敛后结束刷新加载态。
    private func scheduleSilentBackgroundAutomationProbes(for snapshot: SystemPermissionSnapshot) -> Bool {
        let pendingIds = SystemPermissionID.allCases.filter {
            $0.supportsSilentBackgroundWakeup && snapshot.state(for: $0) == .targetNotRunning
        }
        backgroundPermissionProbeTask?.cancel()
        backgroundPermissionProbeTask = nil
        guard !pendingIds.isEmpty else {
            return false
        }
        let service = permissionService
        backgroundPermissionProbeTask = Task { @MainActor [weak self] in
            for id in pendingIds {
                let resolved = await service.probeBackgroundAutomationPassively(for: id)
                guard !Task.isCancelled, let self else {
                    return
                }
                if let resolved {
                    self.applyBackgroundPermissionProbeResult(resolved, for: id)
                }
            }
            guard !Task.isCancelled, let self else {
                return
            }
            self.backgroundPermissionProbeTask = nil
            self.clearPermissionGuideNoticeIfAllReady()
            self.isRefreshingPermissions = false
        }
        return true
    }

    /// 将单个无界面系统服务的后台静默探测结果合并写入当前最新权限快照。
    private func applyBackgroundPermissionProbeResult(
        _ state: SystemPermissionState,
        for id: SystemPermissionID
    ) {
        var mergedStates = permissions.states
        mergedStates[id] = state
        permissions = SystemPermissionSnapshot(
            states: mergedStates,
            refreshedAtMs: SystemClock().nowTimestampMs()
        )
    }
}
