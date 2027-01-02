// 定义全局 HUD 快捷键预设、用户偏好设置强类型模型及 SQLite 持久化仓储。
import Foundation

/// 标识原生设置面板支持切换的四组全局呼出 HUD 快捷键预设。
public enum HUDHotKeyPreset: String, Codable, Sendable, CaseIterable, Equatable, Identifiable {
    case optionSpace = "option_space"
    case controlSpace = "control_space"
    case optionShiftSpace = "option_shift_space"
    case commandShiftSpace = "command_shift_space"

    /// 返回用于列表与选择器绑定的稳定唯一标识。
    public var id: String {
        rawValue
    }

    /// 返回面向菜单栏与原生设置面板展示的快捷键符号文本。
    public var displayName: String {
        switch self {
        case .optionSpace:
            CoreConstants.hotKeyDisplayOptionSpace
        case .controlSpace:
            CoreConstants.hotKeyDisplayControlSpace
        case .optionShiftSpace:
            CoreConstants.hotKeyDisplayOptionShiftSpace
        case .commandShiftSpace:
            CoreConstants.hotKeyDisplayCommandShiftSpace
        }
    }

    /// 返回对应 Carbon 全局热键注册使用的虚拟键码。
    public var carbonKeyCode: UInt32 {
        CoreConstants.hotKeySpaceKeyCode
    }

    /// 返回对应 Carbon 全局热键注册使用的修饰键标志位。
    public var carbonModifiers: UInt32 {
        switch self {
        case .optionSpace:
            CoreConstants.hotKeyOptionModifier
        case .controlSpace:
            CoreConstants.hotKeyControlModifier
        case .optionShiftSpace:
            CoreConstants.hotKeyOptionShiftModifier
        case .commandShiftSpace:
            CoreConstants.hotKeyCommandShiftModifier
        }
    }
}

/// 标识原生设置面板支持切换的一键隐身全局快捷键预设及关闭态。
public enum StealthHotKeyPreset: String, Codable, Sendable, CaseIterable, Equatable, Identifiable {
    case optionShiftH = "option_shift_h"
    case controlOptionH = "control_option_h"
    case commandShiftH = "command_shift_h"
    case disabled

    /// 返回用于列表与选择器绑定的稳定唯一标识。
    public var id: String {
        rawValue
    }

    /// 返回面向菜单栏与原生设置面板展示的一键隐身快捷键符号文本。
    public var displayName: String {
        switch self {
        case .optionShiftH:
            CoreConstants.hotKeyDisplayOptionShiftH
        case .controlOptionH:
            CoreConstants.hotKeyDisplayControlOptionH
        case .commandShiftH:
            CoreConstants.hotKeyDisplayCommandShiftH
        case .disabled:
            CoreConstants.hotKeyDisplayDisabled
        }
    }

    /// 返回对应 Carbon 全局热键注册使用的虚拟键码，关闭时返回空值。
    public var carbonKeyCode: UInt32? {
        switch self {
        case .optionShiftH, .controlOptionH, .commandShiftH:
            CoreConstants.hotKeyHKeyCode
        case .disabled:
            nil
        }
    }

    /// 返回对应 Carbon 全局热键注册使用的修饰键标志位，关闭时返回空值。
    public var carbonModifiers: UInt32? {
        switch self {
        case .optionShiftH:
            CoreConstants.hotKeyOptionShiftModifier
        case .controlOptionH:
            CoreConstants.hotKeyControlOptionModifier
        case .commandShiftH:
            CoreConstants.hotKeyCommandShiftModifier
        case .disabled:
            nil
        }
    }
}

/// 封装持久化在 user_preferences 表中的工作区、编辑器、采集器开关、热键、多屏、隐私与 AI 配置。
public struct UserPreferences: Codable, Sendable, Equatable {
    public var workspaceRoots: [String]
    public var preferredEditorId: String?
    public var enableProjectGit: Bool
    public var enableDevPorts: Bool
    public var enableInbox: Bool
    public var enableActiveApp: Bool
    public var enableITerm2: Bool
    public var hudHotKeyPreset: HUDHotKeyPreset
    public var ai: AIProviderPreferences
    public var enableChrome: Bool
    public var hasCompletedOnboarding: Bool
    public var autoReplaceWallpaperOnBeautify: Bool
    public var stealthHotKeyPreset: StealthHotKeyPreset
    public var autoHideOnMirroring: Bool
    public var hudFollowsMouseScreen: Bool
    public var preferredDisplayId: UInt32?
    public var autoCheckUpdates: Bool
    public var skippedUpdateVersion: String?
    public var autoApproveAIPlugins: Bool
    public var defaultWidgetAppearance: WidgetAppearance?

    /// 使用全部偏好字段初始化强类型用户偏好配置模型。
    public init(
        workspaceRoots: [String],
        preferredEditorId: String? = nil,
        enableProjectGit: Bool = true,
        enableDevPorts: Bool = true,
        enableInbox: Bool = true,
        enableActiveApp: Bool = true,
        enableITerm2: Bool = false,
        hudHotKeyPreset: HUDHotKeyPreset = .optionSpace,
        ai: AIProviderPreferences = .defaultPreferences,
        enableChrome: Bool = false,
        hasCompletedOnboarding: Bool = false,
        autoReplaceWallpaperOnBeautify: Bool = true,
        stealthHotKeyPreset: StealthHotKeyPreset = .optionShiftH,
        autoHideOnMirroring: Bool = true,
        hudFollowsMouseScreen: Bool = true,
        preferredDisplayId: UInt32? = nil,
        autoCheckUpdates: Bool = true,
        skippedUpdateVersion: String? = nil,
        autoApproveAIPlugins: Bool = false,
        defaultWidgetAppearance: WidgetAppearance? = nil
    ) {
        self.workspaceRoots = workspaceRoots
        self.preferredEditorId = preferredEditorId
        self.enableProjectGit = enableProjectGit
        self.enableDevPorts = enableDevPorts
        self.enableInbox = enableInbox
        self.enableActiveApp = enableActiveApp
        self.enableITerm2 = enableITerm2
        self.hudHotKeyPreset = hudHotKeyPreset
        self.ai = ai
        self.enableChrome = enableChrome
        self.hasCompletedOnboarding = hasCompletedOnboarding
        self.autoReplaceWallpaperOnBeautify = autoReplaceWallpaperOnBeautify
        self.stealthHotKeyPreset = stealthHotKeyPreset
        self.autoHideOnMirroring = autoHideOnMirroring
        self.hudFollowsMouseScreen = hudFollowsMouseScreen
        self.preferredDisplayId = preferredDisplayId
        self.autoCheckUpdates = autoCheckUpdates
        self.skippedUpdateVersion = skippedUpdateVersion
        self.autoApproveAIPlugins = autoApproveAIPlugins
        self.defaultWidgetAppearance = defaultWidgetAppearance
    }

    /// 兼容不含新增壁纸、隐私、多屏、ai、Chrome 与引导标记的旧版持久化 JSON 并在缺失时回退安全默认值。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        workspaceRoots = try container.decode([String].self, forKey: .workspaceRoots)
        preferredEditorId = try container.decodeIfPresent(String.self, forKey: .preferredEditorId)
        enableProjectGit = try container.decode(Bool.self, forKey: .enableProjectGit)
        enableDevPorts = try container.decode(Bool.self, forKey: .enableDevPorts)
        enableInbox = try container.decode(Bool.self, forKey: .enableInbox)
        enableActiveApp = try container.decode(Bool.self, forKey: .enableActiveApp)
        enableITerm2 = try container.decode(Bool.self, forKey: .enableITerm2)
        hudHotKeyPreset = try container.decode(HUDHotKeyPreset.self, forKey: .hudHotKeyPreset)
        ai = try container.decodeIfPresent(AIProviderPreferences.self, forKey: .ai) ?? .defaultPreferences
        enableChrome = try container.decodeIfPresent(Bool.self, forKey: .enableChrome) ?? false
        hasCompletedOnboarding = try container.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding) ?? false
        autoReplaceWallpaperOnBeautify = try container.decodeIfPresent(
            Bool.self,
            forKey: .autoReplaceWallpaperOnBeautify
        ) ?? true
        stealthHotKeyPreset = try container.decodeIfPresent(
            StealthHotKeyPreset.self,
            forKey: .stealthHotKeyPreset
        ) ?? .optionShiftH
        autoHideOnMirroring = try container.decodeIfPresent(Bool.self, forKey: .autoHideOnMirroring) ?? true
        hudFollowsMouseScreen = try container.decodeIfPresent(Bool.self, forKey: .hudFollowsMouseScreen) ?? true
        preferredDisplayId = try container.decodeIfPresent(UInt32.self, forKey: .preferredDisplayId)
        autoCheckUpdates = try container.decodeIfPresent(Bool.self, forKey: .autoCheckUpdates) ?? true
        skippedUpdateVersion = try container.decodeIfPresent(String.self, forKey: .skippedUpdateVersion)
        autoApproveAIPlugins = try container.decodeIfPresent(Bool.self, forKey: .autoApproveAIPlugins) ?? false
        defaultWidgetAppearance = try container.decodeIfPresent(
            WidgetAppearance.self,
            forKey: .defaultWidgetAppearance
        )
    }

    /// 构造默认关闭 iTerm2 与 Chrome 自动化权限且按需包含默认工作区的初始偏好配置。
    public static func defaultPreferences(defaultWorkspaceRoot: String? = nil) -> UserPreferences {
        let roots: [String]
        if let defaultWorkspaceRoot, !defaultWorkspaceRoot.isEmpty {
            roots = [defaultWorkspaceRoot]
        } else {
            let candidate = ProjectDiscovery.defaultWorkspaceRoot()
            var isDirectory: ObjCBool = false
            let exists = FileManager.default.fileExists(atPath: candidate.path, isDirectory: &isDirectory)
                && isDirectory.boolValue
            roots = exists ? [candidate.path] : []
        }
        return UserPreferences(
            workspaceRoots: roots,
            preferredEditorId: nil,
            enableProjectGit: true,
            enableDevPorts: true,
            enableInbox: true,
            enableActiveApp: true,
            enableITerm2: false,
            hudHotKeyPreset: .optionSpace,
            ai: .defaultPreferences,
            enableChrome: false,
            hasCompletedOnboarding: false,
            autoReplaceWallpaperOnBeautify: true,
            stealthHotKeyPreset: .optionShiftH,
            autoHideOnMirroring: true,
            hudFollowsMouseScreen: true,
            preferredDisplayId: nil,
            autoCheckUpdates: true,
            skippedUpdateVersion: nil,
            autoApproveAIPlugins: false
        )
    }
}

/// 负责在 SQLite user_preferences 表中持久化读取与保存用户强类型偏好配置。
public struct PreferencesRepository: Sendable {
    private let database: SQLiteDatabase

    /// 使用底层 SQLite 数据库实例初始化偏好配置仓储。
    public init(database: SQLiteDatabase) {
        self.database = database
    }

    /// 读取已持久化的用户偏好配置，数据库中尚无记录时返回空值。
    public func loadIfPresent() throws -> UserPreferences? {
        let rows = try database.query(
            Self.selectSQL,
            bindings: [.text(CoreConstants.preferencesRecordKey)]
        ) { row in
            try row.requiredString(at: 0)
        }
        guard let rawJSON = rows.first else {
            return nil
        }
        return try JSONDecoder().decode(UserPreferences.self, from: Data(rawJSON.utf8))
    }

    /// 读取持久化用户偏好配置，尚未持久化时返回默认偏好配置。
    public func load(defaultWorkspaceRoot: String? = nil) throws -> UserPreferences {
        if let persisted = try loadIfPresent() {
            return persisted
        }
        return UserPreferences.defaultPreferences(defaultWorkspaceRoot: defaultWorkspaceRoot)
    }

    /// 将强类型用户偏好配置编码为 JSON 并持久化写入 user_preferences 表。
    public func save(_ preferences: UserPreferences, updatedAt: Int64) throws {
        let data = try JSONEncoder().encode(preferences)
        guard let rawJSON = String(data: data, encoding: .utf8) else {
            throw SmartDesktopError.internalError("Failed encoding UserPreferences to UTF-8")
        }
        _ = try database.runStatement(
            Self.upsertSQL,
            bindings: [
                .text(CoreConstants.preferencesRecordKey),
                .text(rawJSON),
                .integer(updatedAt),
            ]
        )
    }

    private static let selectSQL = "SELECT value_json FROM user_preferences WHERE key = ?;"
    private static let upsertSQL = """
    INSERT INTO user_preferences (key, value_json, updated_at)
    VALUES (?, ?, ?)
    ON CONFLICT(key) DO UPDATE SET
        value_json = excluded.value_json,
        updated_at = excluded.updated_at;
    """
}
