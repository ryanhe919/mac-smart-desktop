// 封装基于 macOS ServiceManagement SMAppService 的登录时自动启动状态查询、幂等切换与系统设置跳转。
import Foundation
import OSLog
import ServiceManagement
import SmartDesktopCore

/// 表示当前应用在 macOS 系统登录项中的真实注册与审批状态。
public enum LaunchAtLoginStatus: String, Sendable, Equatable {
    case enabled
    case requiresApproval
    case notRegistered
    case unavailable
}

/// 抽象读取、切换 macOS 登录项开机自启状态及打开系统登录项设置的外部服务接口。
public protocol LaunchAtLoginManaging: Sendable {
    /// 返回当前应用在系统登录项中的真实注册与审批状态。
    var status: LaunchAtLoginStatus { get }

    /// 返回当前应用是否已向系统注册并启用登录时自动启动。
    var isEnabled: Bool { get }

    /// 启用或停用当前应用的 macOS 登录时自动启动配置并返回真实状态。
    @discardableResult
    func setEnabled(_ enabled: Bool) throws -> LaunchAtLoginStatus

    /// 打开 macOS 系统设置的登录项管理页面以供用户手动批准。
    func openSystemSettingsLoginItems()
}

/// 为 LaunchAtLoginManaging 提供基于真实状态派生的默认启用状态属性。
public extension LaunchAtLoginManaging {
    /// 仅当登录项状态为已启用时返回真。
    var isEnabled: Bool {
        status == .enabled
    }
}

/// 基于 ServiceManagement.SMAppService.mainApp 实现的系统登录项管理服务。
public struct SystemLaunchAtLoginService: LaunchAtLoginManaging {
    private let logger = AppLogger.logger(for: .core)

    /// 初始化系统登录时自动启动管理服务。
    public init() {}

    /// 查询系统主应用登录项真实状态，非应用包调试环境安全返回不可用。
    public var status: LaunchAtLoginStatus {
        guard isRunningAsAppBundle() else {
            return .unavailable
        }
        return Self.mapSystemStatus(SMAppService.mainApp.status)
    }

    /// 幂等注册或注销主应用登录项并返回真实状态，非应用包或系统拒绝时抛出清晰领域错误。
    @discardableResult
    public func setEnabled(_ enabled: Bool) throws -> LaunchAtLoginStatus {
        guard isRunningAsAppBundle() else {
            throw SmartDesktopError.actionFailed(AppConstants.launchAtLoginRequiresAppBundleMessage)
        }
        let rawStatus = SMAppService.mainApp.status
        if let shortCircuited = shortCircuitStatus(for: enabled, rawStatus: rawStatus) {
            return shortCircuited
        }
        return try applySystemRegistration(enabled: enabled)
    }

    /// 打开 macOS「系统设置 → 通用 → 登录项」以供用户手动批准自启项。
    public func openSystemSettingsLoginItems() {
        SMAppService.openSystemSettingsLoginItems()
    }

    /// 将 ServiceManagement 系统状态枚举无损映射为领域层 LaunchAtLoginStatus。
    static func mapSystemStatus(_ rawStatus: SMAppService.Status) -> LaunchAtLoginStatus {
        switch rawStatus {
        case .enabled:
            .enabled
        case .requiresApproval:
            .requiresApproval
        case .notRegistered:
            .notRegistered
        case .notFound:
            .unavailable
        @unknown default:
            .unavailable
        }
    }

    /// 在目标状态已满足或无需注销时执行幂等短路以避免系统接口报错。
    private func shortCircuitStatus(
        for enabled: Bool,
        rawStatus: SMAppService.Status
    ) -> LaunchAtLoginStatus? {
        if enabled {
            if rawStatus == .enabled {
                return .enabled
            }
            if rawStatus == .requiresApproval {
                return .requiresApproval
            }
            return nil
        }
        if rawStatus == .notRegistered || rawStatus == .notFound {
            return .notRegistered
        }
        return nil
    }

    /// 向系统 SMAppService.mainApp 执行实际注册或注销并返回更新后的真实状态。
    private func applySystemRegistration(enabled: Bool) throws -> LaunchAtLoginStatus {
        do {
            if enabled {
                try SMAppService.mainApp.register()
                logger.info("Registered SmartDesktop launch at login item")
            } else {
                try SMAppService.mainApp.unregister()
                logger.info("Unregistered SmartDesktop launch at login item")
            }
            return status
        } catch {
            if enabled, status == .requiresApproval {
                logger.info("Launch at login registration requires system settings approval")
                return .requiresApproval
            }
            logger.error("Failed updating launch at login: \(error.localizedDescription, privacy: .public)")
            throw SmartDesktopError.actionFailed(
                "\(AppConstants.launchAtLoginFailedPrefix)\(error.localizedDescription)"
            )
        }
    }

    /// 判断当前运行进程是否位于标准 .app 应用程序包内。
    private func isRunningAsAppBundle() -> Bool {
        Bundle.main.bundleURL.pathExtension.lowercased() == AppConstants.appBundleExtension
    }
}
