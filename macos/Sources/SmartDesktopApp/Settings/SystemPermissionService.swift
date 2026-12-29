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
}

/// 基于 macOS TCC、Accessibility、CoreGraphics 与 AppleEvents 的默认权限服务实现。
public final class SystemPermissionService: SystemPermissionProviding {
    private let homeDirectoryPath: String
    private let logger = AppLogger.logger(for: .settings)

    /// 使用当前用户主目录路径初始化系统权限服务。
    public init(homeDirectoryPath: String = FileManager.default.homeDirectoryForCurrentUser.path) {
        self.homeDirectoryPath = homeDirectoryPath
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
            states[id] = fullDiskState == .granted
                ? .coveredByFullDiskAccess
                : (probedFolderStates[id] ?? .notDetermined)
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
        guard let bundleId = id.bundleIdentifier else {
            return .notInstalled
        }
        guard applicationURL(for: id, bundleId: bundleId) != nil else {
            return .notInstalled
        }
        let runningApps = NSRunningApplication.runningApplications(withBundleIdentifier: bundleId)
        guard !runningApps.isEmpty else {
            return .targetNotRunning
        }
        return Self.determineAutomationStatus(bundleId: bundleId, askUserIfNeeded: false)
    }

    /// 主动引导单项应用自动化授权，必要时后台启动未运行应用后于后台线程触发系统授权框。
    private func requestAutomationPermission(
        for id: SystemPermissionID,
        currentState: SystemPermissionState
    ) async -> SystemPermissionState {
        guard let bundleId = id.bundleIdentifier,
              let appURL = applicationURL(for: id, bundleId: bundleId) else {
            return .notInstalled
        }
        if currentState == .granted {
            return .granted
        }
        if currentState == .denied {
            openSystemSettings(for: id)
            return .denied
        }
        if currentState == .targetNotRunning {
            await launchApplicationInBackground(at: appURL)
        }
        return await Task.detached(priority: .userInitiated) {
            Self.determineAutomationStatus(bundleId: bundleId, askUserIfNeeded: true)
        }.value
    }

    /// 不抢占前台焦点地在后台启动目标自动化应用并短暂等待进程就绪。
    private func launchApplicationInBackground(at appURL: URL) async {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        configuration.hides = true
        do {
            _ = try await NSWorkspace.shared.openApplication(at: appURL, configuration: configuration)
            let delayNanos = SettingsMetrics.timing.launchMs * AppConstants.nanosecondsPerMillisecond
            try? await Task.sleep(nanoseconds: delayNanos)
        } catch {
            logger.error("Failed launching automation target: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// 解析目标应用安装包路径，系统事件默认回退至系统核心服务内置路径。
    private func applicationURL(for id: SystemPermissionID, bundleId: String) -> URL? {
        if let resolved = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) {
            return resolved
        }
        if id == .automationSystemEvents,
           FileManager.default.fileExists(atPath: PermissionConstants.systemEventsAppPath) {
            return URL(fileURLWithPath: PermissionConstants.systemEventsAppPath)
        }
        return nil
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
        if currentState == .denied {
            openSystemSettings(for: id)
            return .denied
        }
        guard let relativeName = id.folderRelativeName else {
            return .notDetermined
        }
        let targetPath = URL(fileURLWithPath: homeDirectoryPath, isDirectory: true)
            .appendingPathComponent(relativeName, isDirectory: true)
            .path
        do {
            _ = try FileManager.default.contentsOfDirectory(atPath: targetPath)
            return .granted
        } catch let error as NSError {
            return Self.mapFolderProbeError(error)
        }
    }

    /// 将目录读取错误映射为明确被拒或未确定权限状态。
    private static func mapFolderProbeError(_ error: NSError) -> SystemPermissionState {
        if error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoPermissionError {
            return .denied
        }
        if error.domain == NSPOSIXErrorDomain && (error.code == Int(EACCES) || error.code == Int(EPERM)) {
            return .denied
        }
        return .notDetermined
    }

    /// 调用 AppleEvents 系统接口查询或请求指定 Bundle ID 的自动化权限并安全释放描述符。
    private static func determineAutomationStatus(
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
