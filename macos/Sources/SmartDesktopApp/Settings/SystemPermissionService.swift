// 实现 macOS 系统权限零弹窗被动静默检测、单步主动授权与系统设置深链跳转服务。
import AppKit
import ApplicationServices
import CoreGraphics
import Darwin
import Foundation
import OSLog
import SmartDesktopCore

/// 抽象系统权限静默探测、单步主动授权与系统设置深链跳转的外部系统边界协议。
public protocol SystemPermissionProviding: Sendable {
    /// 执行零弹窗的被动只读权限探测并返回十项权限的完整状态快照。
    func refreshSnapshot(
        probedFolderStates: [SystemPermissionID: SystemPermissionState]
    ) -> SystemPermissionSnapshot

    /// 仅在用户显式点击时针对单项权限执行单步授权请求或打开对应系统设置页。
    func requestPermission(
        _ id: SystemPermissionID,
        currentState: SystemPermissionState
    ) async -> SystemPermissionState

    /// 直接打开单项权限对应的 macOS 系统设置隐私与安全性子页面。
    func openSystemSettings(for id: SystemPermissionID)

    /// 在不触发任何系统授权弹窗的前提下，静默后台唤醒无界面系统服务并探测其真实自动化权限状态。
    func probeBackgroundAutomationPassively(for id: SystemPermissionID) async -> SystemPermissionState?
}

/// 为系统权限服务协议提供精简测试替身兼容的默认后台探测实现。
public extension SystemPermissionProviding {
    /// 默认不执行无界面系统服务后台静默唤醒探测并返回空值。
    func probeBackgroundAutomationPassively(for id: SystemPermissionID) async -> SystemPermissionState? {
        nil
    }
}

/// 封装自动化权限与受保护目录探测依赖的外部系统进程、文件系统、应用查询与轮询休眠闭包集合。
struct AutomationProbeIO: Sendable {
    let isAppRunning: @Sendable (String) -> Bool
    let resolveAppURL: @Sendable (SystemPermissionID, String) -> URL?
    let launchBackgroundApp: @Sendable (URL) async -> Bool
    let determineAutomation: @Sendable (String, Bool) -> SystemPermissionState
    let pollSleepNanoseconds: @Sendable (UInt64) async -> Void
    let probeDecidedFolder: @Sendable (String) -> SystemPermissionState?

    /// 使用真实 macOS 生产默认实现或可替换闭包初始化自动化与目录探测外部 I/O 边界。
    init(
        isAppRunning: @escaping @Sendable (String) -> Bool = SystemPermissionService.defaultIsAppRunning,
        resolveAppURL: @escaping @Sendable (SystemPermissionID, String) -> URL? = SystemPermissionService.defaultResolveAppURL,
        launchBackgroundApp: @escaping @Sendable (URL) async -> Bool = SystemPermissionService.defaultLaunchBackgroundApp,
        determineAutomation: @escaping @Sendable (String, Bool) -> SystemPermissionState = SystemPermissionService.determineAutomationStatus,
        pollSleepNanoseconds: @escaping @Sendable (UInt64) async -> Void = SystemPermissionService.defaultPollSleepNanoseconds,
        probeDecidedFolder: @escaping @Sendable (String) -> SystemPermissionState? = SystemPermissionService.defaultProbeDecidedFolder
    ) {
        self.isAppRunning = isAppRunning
        self.resolveAppURL = resolveAppURL
        self.launchBackgroundApp = launchBackgroundApp
        self.determineAutomation = determineAutomation
        self.pollSleepNanoseconds = pollSleepNanoseconds
        self.probeDecidedFolder = probeDecidedFolder
    }
}

/// 基于 macOS TCC、Accessibility、CoreGraphics 与 AppleEvents 的默认权限服务实现。
public final class SystemPermissionService: SystemPermissionProviding {
    private let homeDirectoryPath: String
    private let automationIO: AutomationProbeIO
    private static let logger = AppLogger.logger(for: .settings)

    /// 使用当前用户主目录路径初始化系统权限服务。
    public convenience init(homeDirectoryPath: String = FileManager.default.homeDirectoryForCurrentUser.path) {
        self.init(homeDirectoryPath: homeDirectoryPath, automationIO: AutomationProbeIO())
    }

    /// 使用自定义主目录路径与外部自动化探测 I/O 边界初始化系统权限服务。
    init(
        homeDirectoryPath: String = FileManager.default.homeDirectoryForCurrentUser.path,
        automationIO: AutomationProbeIO
    ) {
        self.homeDirectoryPath = homeDirectoryPath
        self.automationIO = automationIO
    }

    /// 静默检测全部十项系统权限当前状态，严禁触发任何系统 TCC 或目录弹窗。
    public func refreshSnapshot(
        probedFolderStates: [SystemPermissionID: SystemPermissionState]
    ) -> SystemPermissionSnapshot {
        var states: [SystemPermissionID: SystemPermissionState] = [:]
        states[.accessibility] = AXIsProcessTrusted() ? .granted : .notDetermined
        states[.screenRecording] = CGPreflightScreenCaptureAccess() ? .granted : .notDetermined
        for id in SystemPermissionID.allCases where id.isAutomation {
            states[id] = probeAutomationPassively(for: id)
        }
        let fullDiskState = probeFullDiskAccessPassively()
        states[.fullDiskAccess] = fullDiskState
        for id in SystemPermissionID.allCases where id.isProtectedFolder {
            states[id] = resolveProtectedFolderState(
                for: id,
                fullDiskState: fullDiskState,
                previousState: probedFolderStates[id]
            )
        }
        return SystemPermissionSnapshot(states: states, refreshedAtMs: SystemClock().nowTimestampMs())
    }

    /// 按权限类型执行单步主动授权或深链跳转，并将阻塞型 AppleEvents 卸载至后台线程。
    public func requestPermission(
        _ id: SystemPermissionID,
        currentState: SystemPermissionState
    ) async -> SystemPermissionState {
        switch id {
        case .accessibility:
            return requestAccessibilityPermission()
        case .screenRecording:
            return requestScreenRecordingPermission()
        case .automationITerm2, .automationChrome, .automationFinder, .automationSystemEvents:
            return await requestAutomationPermission(for: id, currentState: currentState)
        case .fullDiskAccess:
            openSystemSettings(for: .fullDiskAccess)
            return probeFullDiskAccessPassively()
        case .folderDownloads, .folderDesktop, .folderDocuments:
            return requestProtectedFolderPermission(for: id, currentState: currentState)
        }
    }

    /// 打开对应权限项所在的 macOS 系统设置隐私与安全性子面板。
    public func openSystemSettings(for id: SystemPermissionID) {
        guard let url = URL(string: id.settingsURLString) else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    /// 在不触发系统弹窗的前提下静默后台唤醒无界面系统服务并探测其真实自动化权限状态。
    public func probeBackgroundAutomationPassively(
        for id: SystemPermissionID
    ) async -> SystemPermissionState? {
        guard id.supportsSilentBackgroundWakeup else {
            return nil
        }
        guard let bundleId = id.bundleIdentifier,
              let appURL = automationIO.resolveAppURL(id, bundleId) else {
            return .notInstalled
        }
        if automationIO.isAppRunning(bundleId) {
            let determine = automationIO.determineAutomation
            return await Task.detached(priority: .utility) {
                determine(bundleId, false)
            }.value
        }
        let launched = await automationIO.launchBackgroundApp(appURL)
        guard launched else {
            return .targetNotRunning
        }
        return await pollPassiveAutomationStatus(bundleId: bundleId)
    }

    /// 触发辅助功能系统提示并深链至隐私与安全性辅助功能面板。
    private func requestAccessibilityPermission() -> SystemPermissionState {
        let options = [PermissionConstants.axPromptOptionKey: true] as CFDictionary
        let trusted = AXIsProcessTrustedWithOptions(options)
        openSystemSettings(for: .accessibility)
        return trusted ? .granted : .notDetermined
    }

    /// 触发屏幕录制权限登记并深链至隐私与安全性屏幕录制面板。
    private func requestScreenRecordingPermission() -> SystemPermissionState {
        let granted = CGRequestScreenCaptureAccess()
        openSystemSettings(for: .screenRecording)
        return granted ? .granted : .notDetermined
    }

    /// 仅在目标应用已安装且正在运行时以不弹窗模式查询 AppleEvents 自动化授权状态。
    private func probeAutomationPassively(for id: SystemPermissionID) -> SystemPermissionState {
        guard let bundleId = id.bundleIdentifier,
              automationIO.resolveAppURL(id, bundleId) != nil else {
            return .notInstalled
        }
        guard automationIO.isAppRunning(bundleId) else {
            return .targetNotRunning
        }
        return automationIO.determineAutomation(bundleId, false)
    }

    /// 主动引导单项应用自动化授权，必要时后台启动未运行应用并待就绪后于后台线程触发系统授权框。
    private func requestAutomationPermission(
        for id: SystemPermissionID,
        currentState: SystemPermissionState
    ) async -> SystemPermissionState {
        guard let bundleId = id.bundleIdentifier,
              let appURL = automationIO.resolveAppURL(id, bundleId) else {
            return .notInstalled
        }
        if currentState == .granted {
            return .granted
        }
        if currentState == .denied {
            openSystemSettings(for: id)
            return .denied
        }
        if currentState == .targetNotRunning || !automationIO.isAppRunning(bundleId) {
            let launched = await automationIO.launchBackgroundApp(appURL)
            guard launched else {
                return .targetNotRunning
            }
            _ = await pollPassiveAutomationStatus(
                bundleId: bundleId,
                intervalMs: PermissionConstants.interactiveLaunchPollIntervalMs,
                maxAttempts: PermissionConstants.interactiveLaunchMaxPollAttempts
            )
        }
        let determine = automationIO.determineAutomation
        return await Task.detached(priority: .userInitiated) {
            determine(bundleId, true)
        }.value
    }

    /// 在后台线程按指定间隔与次数被动轮询已唤醒目标的自动化权限直至进程就绪或超时。
    private func pollPassiveAutomationStatus(
        bundleId: String,
        intervalMs: UInt64 = SettingsMetrics.backgroundLaunchPollIntervalMs,
        maxAttempts: Int = SettingsMetrics.backgroundLaunchMaxPollAttempts
    ) async -> SystemPermissionState {
        let determine = automationIO.determineAutomation
        let sleepNanos = intervalMs * AppConstants.nanosecondsPerMillisecond
        for attempt in 0 ..< maxAttempts {
            if Task.isCancelled {
                return .targetNotRunning
            }
            let state = await Task.detached(priority: .utility) {
                determine(bundleId, false)
            }.value
            if state != .targetNotRunning {
                return state
            }
            if attempt + 1 < maxAttempts {
                await automationIO.pollSleepNanoseconds(sleepNanos)
            }
        }
        return .targetNotRunning
    }

    /// 查询指定 Bundle Identifier 对应的目标应用当前是否处于运行状态。
    static func defaultIsAppRunning(bundleId: String) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleId).isEmpty
    }

    /// 解析目标应用安装包路径，系统事件默认回退至系统核心服务内置路径。
    static func defaultResolveAppURL(for id: SystemPermissionID, bundleId: String) -> URL? {
        if let resolved = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) {
            return resolved
        }
        if id == .automationSystemEvents,
           FileManager.default.fileExists(atPath: PermissionConstants.systemEventsAppPath) {
            return URL(fileURLWithPath: PermissionConstants.systemEventsAppPath)
        }
        return nil
    }

    /// 不抢占前台焦点地在后台静默启动目标自动化应用并返回启动是否成功。
    static func defaultLaunchBackgroundApp(at appURL: URL) async -> Bool {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        configuration.hides = true
        do {
            _ = try await NSWorkspace.shared.openApplication(at: appURL, configuration: configuration)
            return true
        } catch {
            logger.error("Failed launching automation target: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    /// 按指定纳秒时长异步挂起以控制后台服务就绪轮询节奏。
    static func defaultPollSleepNanoseconds(_ nanoseconds: UInt64) async {
        try? await Task.sleep(nanoseconds: nanoseconds)
    }

    /// 以 O(1) 轻量目录描述符探活已决策受保护目录的可读性，仅对真实存在的目录返回授权或拒绝状态。
    static func defaultProbeDecidedFolder(atPath path: String) -> SystemPermissionState? {
        errno = 0
        guard let dir = Darwin.opendir(path) else {
            let code = errno
            if code == EPERM || code == EACCES {
                return .denied
            }
            return nil
        }
        defer {
            Darwin.closedir(dir)
        }
        errno = 0
        _ = Darwin.readdir(dir)
        let readErr = errno
        if readErr == EPERM || readErr == EACCES {
            return .denied
        }
        return .granted
    }

    /// 结合完全磁盘访问覆盖规则与已决策目录无弹窗真实可达性复检解析单项目录权限状态。
    private func resolveProtectedFolderState(
        for id: SystemPermissionID,
        fullDiskState: SystemPermissionState,
        previousState: SystemPermissionState?
    ) -> SystemPermissionState {
        if fullDiskState == .granted {
            return .coveredByFullDiskAccess
        }
        guard let previousState else {
            return .notDetermined
        }
        guard previousState == .denied || previousState == .granted,
              let targetPath = protectedFolderPath(for: id),
              let probed = automationIO.probeDecidedFolder(targetPath) else {
            return previousState
        }
        return probed
    }

    /// 构造受保护目录在当前用户主目录下的规范绝对路径。
    private func protectedFolderPath(for id: SystemPermissionID) -> String? {
        guard let relativeName = id.folderRelativeName else {
            return nil
        }
        return URL(fileURLWithPath: homeDirectoryPath, isDirectory: true)
            .appendingPathComponent(relativeName, isDirectory: true)
            .path
    }

    /// 使用低层只读文件描述符探测受保护系统哨兵文件以零弹窗判定完全磁盘访问权限。
    private func probeFullDiskAccessPassively() -> SystemPermissionState {
        let homeURL = URL(fileURLWithPath: homeDirectoryPath, isDirectory: true)
        let userPaths = PermissionConstants.fdaUserSentinels.map {
            homeURL.appendingPathComponent($0).path
        }
        for path in userPaths + PermissionConstants.fdaSystemSentinels {
            let descriptor = Darwin.open(path, O_RDONLY)
            if descriptor >= 0 {
                Darwin.close(descriptor)
                return .granted
            }
        }
        return .notDetermined
    }

    /// 仅在用户主动点击时探测单个受保护用户目录以触发系统目录授权弹窗或直达设置页。
    private func requestProtectedFolderPermission(
        for id: SystemPermissionID,
        currentState: SystemPermissionState
    ) -> SystemPermissionState {
        if currentState.isSatisfied {
            return currentState
        }
        guard let targetPath = protectedFolderPath(for: id) else {
            return .notDetermined
        }
        if currentState == .denied {
            if automationIO.probeDecidedFolder(targetPath) == .granted {
                return .granted
            }
            openSystemSettings(for: id)
            return .denied
        }
        do {
            _ = try FileManager.default.contentsOfDirectory(atPath: targetPath)
            return .granted
        } catch let error as NSError {
            return Self.mapFolderProbeError(error)
        }
    }

    /// 将目录读取错误映射为明确被拒或未确定权限状态。
    private static func mapFolderProbeError(_ error: NSError) -> SystemPermissionState {
        if error.domain == NSCocoaErrorDomain, error.code == NSFileReadNoPermissionError {
            return .denied
        }
        if error.domain == NSPOSIXErrorDomain, error.code == Int(EACCES) || error.code == Int(EPERM) {
            return .denied
        }
        return .notDetermined
    }

    /// 调用 AppleEvents 系统接口查询或请求指定 Bundle ID 的自动化权限并安全释放描述符。
    static func determineAutomationStatus(
        bundleId: String,
        askUserIfNeeded: Bool
    ) -> SystemPermissionState {
        var addressDesc = AEAddressDesc()
        let bytes = Array(bundleId.utf8)
        let created = bytes.withUnsafeBytes { rawBuffer in
            AECreateDesc(
                DescType(typeApplicationBundleID),
                rawBuffer.baseAddress,
                rawBuffer.count,
                &addressDesc
            )
        }
        guard created == noErr else {
            return .notDetermined
        }
        defer {
            AEDisposeDesc(&addressDesc)
        }
        let status = AEDeterminePermissionToAutomateTarget(
            &addressDesc,
            AEEventClass(typeWildCard),
            AEEventID(typeWildCard),
            askUserIfNeeded
        )
        return mapAutomationOSStatus(status)
    }

    /// 将 AEDeterminePermissionToAutomateTarget 返回的状态码映射为强类型权限状态。
    private static func mapAutomationOSStatus(_ status: OSStatus) -> SystemPermissionState {
        if status == noErr {
            return .granted
        }
        if status == OSStatus(errAEEventNotPermitted) {
            return .denied
        }
        if status == OSStatus(errAEEventWouldRequireUserConsent) {
            return .notDetermined
        }
        if status == OSStatus(procNotFound) {
            return .targetNotRunning
        }
        return .notDetermined
    }
}
