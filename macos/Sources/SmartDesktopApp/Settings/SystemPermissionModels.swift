// 定义 macOS 十项系统权限标识、五态权限模型与就绪度汇总快照模型。
import Foundation
import SmartDesktopCore

/// 标识系统权限分页中的三大功能分组。
public enum SystemPermissionGroup: String, CaseIterable, Sendable {
    case core
    case automation
    case files
}

/// 标识 SmartDesktop 涉及的十项 macOS 系统隐私与自动化权限。
public enum SystemPermissionID: String, CaseIterable, Identifiable, Hashable, Sendable {
    case accessibility
    case screenRecording = "screen_recording"
    case automationITerm2 = "automation_iterm2"
    case automationChrome = "automation_chrome"
    case automationFinder = "automation_finder"
    case automationSystemEvents = "automation_system_events"
    case fullDiskAccess = "full_disk_access"
    case folderDownloads = "folder_downloads"
    case folderDesktop = "folder_desktop"
    case folderDocuments = "folder_documents"

    /// 返回用于列表与字典索引的稳定唯一权限标识。
    public var id: String {
        rawValue
    }

    /// 返回该权限归属的系统权限界面分组。
    public var group: SystemPermissionGroup {
        meta.group
    }

    /// 返回面向用户展示的中文权限标题。
    public var title: String {
        meta.title
    }

    /// 返回说明该权限业务用途的中文副标题。
    public var subtitle: String {
        meta.subtitle
    }

    /// 返回该权限行对应的 SF Symbol 图标名。
    public var sfSymbol: String {
        meta.sfSymbol
    }

    /// 返回该权限方标顶亮至底饱和渐变十六进制色对。
    public var gradientHexes: (UInt32, UInt32) {
        meta.gradientHexes
    }

    /// 返回可选的权限重要度微标签文案。
    public var microTag: String? {
        meta.microTag
    }

    /// 返回自动化目标应用的 Bundle Identifier，非自动化项返回空值。
    public var bundleIdentifier: String? {
        meta.bundleIdentifier
    }

    /// 返回对应受保护用户目录相对主目录的名称，非目录项返回空值。
    public var folderRelativeName: String? {
        meta.folderRelativeName
    }

    /// 返回直达 macOS 系统设置对应隐私子页面的深链地址。
    public var settingsURLString: String {
        meta.settingsURLString
    }

    /// 返回该权限是否属于保护目录分项。
    public var isProtectedFolder: Bool {
        folderRelativeName != nil
    }

    /// 返回该权限是否属于 AppleEvents 自动化分项。
    public var isAutomation: Bool {
        group == .automation
    }

    /// 返回该权限目标是否属于允许后台静默唤醒探测的无界面系统服务。
    public var supportsSilentBackgroundWakeup: Bool {
        self == .automationSystemEvents
    }

    /// 封装单项系统权限静态元数据，避免重复分支判断。
    private struct Meta: Sendable {
        let group: SystemPermissionGroup
        let title: String
        let subtitle: String
        let sfSymbol: String
        let gradientHexes: (UInt32, UInt32)
        let microTag: String?
        let bundleIdentifier: String?
        let folderRelativeName: String?
        let settingsURLString: String
    }

    /// 从静态表读取当前权限项对应的元数据记录。
    private var meta: Meta {
        Self.metaTable[self] ?? Self.fallbackMeta
    }

    private static let fallbackMeta = Meta(
        group: .core,
        title: PermissionConstants.items.axT,
        subtitle: PermissionConstants.items.axS,
        sfSymbol: "accessibility",
        gradientHexes: SettingsColors.grads.perm,
        microTag: nil,
        bundleIdentifier: nil,
        folderRelativeName: nil,
        settingsURLString: PermissionConstants.settingsURLs.ax
    )

    private static let metaTable: [SystemPermissionID: Meta] = [
        .accessibility: Meta(
            group: .core, title: PermissionConstants.items.axT, subtitle: PermissionConstants.items.axS,
            sfSymbol: "accessibility", gradientHexes: SettingsColors.grads.perm,
            microTag: PermissionConstants.tags.req, bundleIdentifier: nil, folderRelativeName: nil,
            settingsURLString: PermissionConstants.settingsURLs.ax
        ),
        .screenRecording: Meta(
            group: .core, title: PermissionConstants.items.scrT, subtitle: PermissionConstants.items.scrS,
            sfSymbol: "rectangle.dashed.badge.record", gradientHexes: SettingsColors.grads.ai,
            microTag: PermissionConstants.tags.opt, bundleIdentifier: nil, folderRelativeName: nil,
            settingsURLString: PermissionConstants.settingsURLs.scr
        ),
        .automationITerm2: Meta(
            group: .automation, title: PermissionConstants.items.itT, subtitle: PermissionConstants.items.itS,
            sfSymbol: "terminal.fill", gradientHexes: SettingsColors.grads.term,
            microTag: nil, bundleIdentifier: PermissionConstants.bundleIds.iterm2, folderRelativeName: nil,
            settingsURLString: PermissionConstants.settingsURLs.auto
        ),
        .automationChrome: Meta(
            group: .automation, title: PermissionConstants.items.chT, subtitle: PermissionConstants.items.chS,
            sfSymbol: "globe", gradientHexes: SettingsColors.grads.appear,
            microTag: nil, bundleIdentifier: PermissionConstants.bundleIds.chrome, folderRelativeName: nil,
            settingsURLString: PermissionConstants.settingsURLs.auto
        ),
        .automationFinder: Meta(
            group: .automation, title: PermissionConstants.items.fiT, subtitle: PermissionConstants.items.fiS,
            sfSymbol: "folder.fill", gradientHexes: SettingsColors.grads.finder,
            microTag: nil, bundleIdentifier: PermissionConstants.bundleIds.finder, folderRelativeName: nil,
            settingsURLString: PermissionConstants.settingsURLs.auto
        ),
        .automationSystemEvents: Meta(
            group: .automation, title: PermissionConstants.items.syT, subtitle: PermissionConstants.items.syS,
            sfSymbol: "gearshape.2.fill", gradientHexes: SettingsColors.grads.general,
            microTag: nil, bundleIdentifier: PermissionConstants.bundleIds.systemEvents, folderRelativeName: nil,
            settingsURLString: PermissionConstants.settingsURLs.auto
        ),
        .fullDiskAccess: Meta(
            group: .files, title: PermissionConstants.items.fdaT, subtitle: PermissionConstants.items.fdaS,
            sfSymbol: "internaldrive.fill", gradientHexes: SettingsColors.grads.fda,
            microTag: PermissionConstants.tags.rec, bundleIdentifier: nil, folderRelativeName: nil,
            settingsURLString: PermissionConstants.settingsURLs.fda
        ),
        .folderDownloads: Meta(
            group: .files, title: PermissionConstants.items.dlT, subtitle: PermissionConstants.items.dlS,
            sfSymbol: "arrow.down.circle.fill", gradientHexes: SettingsColors.grads.inbox,
            microTag: nil, bundleIdentifier: nil, folderRelativeName: PermissionConstants.folders.downloads,
            settingsURLString: PermissionConstants.settingsURLs.files
        ),
        .folderDesktop: Meta(
            group: .files, title: PermissionConstants.items.dkT, subtitle: PermissionConstants.items.dkS,
            sfSymbol: "menubar.dock.rectangle", gradientHexes: SettingsColors.grads.desktop,
            microTag: nil, bundleIdentifier: nil, folderRelativeName: PermissionConstants.folders.desktop,
            settingsURLString: PermissionConstants.settingsURLs.files
        ),
        .folderDocuments: Meta(
            group: .files, title: PermissionConstants.items.dcT, subtitle: PermissionConstants.items.dcS,
            sfSymbol: "doc.text.fill", gradientHexes: SettingsColors.grads.docs,
            microTag: nil, bundleIdentifier: nil, folderRelativeName: PermissionConstants.folders.documents,
            settingsURLString: PermissionConstants.settingsURLs.files
        ),
    ]
}

/// 标识单项 macOS 系统权限经探测或授权后的六种强类型状态。
public enum SystemPermissionState: String, Codable, Sendable, Equatable {
    case granted
    case coveredByFullDiskAccess = "covered_by_full_disk_access"
    case notDetermined = "not_determined"
    case denied
    case targetNotRunning = "target_not_running"
    case notInstalled = "not_installed"

    /// 返回当前权限状态是否已满足运行需求。
    public var isSatisfied: Bool {
        self == .granted || self == .coveredByFullDiskAccess
    }

    /// 返回该权限在当前本机环境中是否适用并计入就绪度统计。
    public var isApplicable: Bool {
        self != .notInstalled
    }
}

/// 聚合十项系统权限最新探测状态并提供就绪计数、徽章与引导顺位统计。
public struct SystemPermissionSnapshot: Sendable, Equatable {
    public let states: [SystemPermissionID: SystemPermissionState]
    public let refreshedAtMs: Int64

    /// 返回尚未探测时的默认空权限状态快照。
    public static let empty = SystemPermissionSnapshot(states: [:], refreshedAtMs: 0)

    /// 使用权限状态映射表与毫秒级刷新时间戳初始化权限快照。
    public init(states: [SystemPermissionID: SystemPermissionState], refreshedAtMs: Int64 = 0) {
        self.states = states
        self.refreshedAtMs = refreshedAtMs
    }

    /// 返回指定权限项的当前状态，完全磁盘访问已授权时自动派生受保护目录为已覆盖态。
    public func state(for id: SystemPermissionID) -> SystemPermissionState {
        if id.isProtectedFolder, states[.fullDiskAccess] == .granted {
            return .coveredByFullDiskAccess
        }
        return states[id] ?? .notDetermined
    }

    /// 返回当前本机已安装且纳入就绪度计算的权限标识列表。
    public var applicablePermissions: [SystemPermissionID] {
        SystemPermissionID.allCases.filter { state(for: $0).isApplicable }
    }

    /// 返回当前已就绪或已被完全磁盘访问覆盖的权限数量。
    public var grantedCount: Int {
        applicablePermissions.filter { state(for: $0).isSatisfied }.count
    }

    /// 返回当前本机纳入统计的全部适用权限总数。
    public var totalCount: Int {
        applicablePermissions.count
    }

    /// 返回区间为 0 至 1 的权限就绪进度比例。
    public var progressRatio: Double {
        guard totalCount > 0 else {
            return 1.0
        }
        return Double(grantedCount) / Double(totalCount)
    }

    /// 返回侧边栏未授权数字微徽章应展示的待处理权限总数。
    public var pendingBadgeCount: Int {
        max(0, totalCount - grantedCount)
    }

    /// 返回是否缺失必需核心权限或存在被显式拒绝的权限项。
    public var hasCriticalMissing: Bool {
        if !state(for: .accessibility).isSatisfied {
            return true
        }
        return applicablePermissions.contains { state(for: $0) == .denied }
    }

    /// 按必需、推荐、已运行联动应用、未运行联动应用、可选核心与目录顺序返回下一引导项。
    public var nextGuidedPermissionId: SystemPermissionID? {
        if !state(for: .accessibility).isSatisfied {
            return .accessibility
        }
        if !state(for: .fullDiskAccess).isSatisfied {
            return .fullDiskAccess
        }
        let automationIds = SystemPermissionID.allCases.filter(\.isAutomation)
        if let runningPending = automationIds.first(where: {
            let current = state(for: $0)
            return current == .notDetermined || current == .denied
        }) {
            return runningPending
        }
        if let stoppedApp = automationIds.first(where: { state(for: $0) == .targetNotRunning }) {
            return stoppedApp
        }
        if !state(for: .screenRecording).isSatisfied {
            return .screenRecording
        }
        return SystemPermissionID.allCases.first {
            $0.isProtectedFolder && !state(for: $0).isSatisfied
        }
    }

    /// 判断当前偏好中已开启的 iTerm2 或 Chrome 联动是否存在未授予自动化权限项。
    public func hasUngrantedAutomation(for preferences: UserPreferences) -> Bool {
        let iTermNeeds = preferences.enableITerm2 && needsAutomationGrant(.automationITerm2)
        let chromeNeeds = preferences.enableChrome && needsAutomationGrant(.automationChrome)
        return iTermNeeds || chromeNeeds
    }

    /// 判断单项自动化权限是否已安装但尚未获得系统授权。
    private func needsAutomationGrant(_ id: SystemPermissionID) -> Bool {
        let current = state(for: id)
        return current.isApplicable && !current.isSatisfied
    }
}
