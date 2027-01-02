// 管理首次启动三步引导向导的可观察步骤导航、增量偏好合并、AI 通道探测与关键权限状态。
import Foundation
import Observation
import SmartDesktopCore
import SmartDesktopLLM

/// 标识首次启动引导第三步支持独立增量追踪修改状态的四项本地采集器开关。
public enum OnboardingCollectorFlag: Hashable, Sendable {
    case devPorts
    case inbox
    case iTerm2
    case chrome
}

/// 为三步首次启动向导提供可观察步骤导航、增量偏好合并、AI 通道探测与关键权限状态模型。
@MainActor
@Observable
public final class OnboardingViewModel {
    public var currentStep: OnboardingStep = .workspace
    public var preferences: UserPreferences
    public var resolvedAntigravityPath: String?
    public var resolvedCodexPath: String?
    public var providerHealths: [ProviderHealth] = []
    public var isCheckingHealth: Bool = false
    public var permissions: SystemPermissionSnapshot = .empty
    public var requestingPermissionId: SystemPermissionID?

    public var onPickWorkspaceDirectories: (() -> Void)?
    public var onTestConnections: (() async -> [ProviderHealth])?
    public var onFinish: ((UserPreferences, Bool) -> Void)?
    public var onOpenSettingsTab: ((SettingsTab) -> Void)?
    public var latestPreferencesProvider: (() -> UserPreferences)?

    private let permissionService: any SystemPermissionProviding
    private var latestKnownPreferences: UserPreferences
    private var didEditWorkspaceRoots: Bool = false
    private var didEditPreferredEditor: Bool = false
    private var didEditAIProvider: Bool = false
    private var editedCollectors: Set<OnboardingCollectorFlag> = []

    /// 使用初始用户偏好与可注入系统权限服务构造首次启动引导视图模型并预探测路径与权限。
    public init(
        preferences: UserPreferences = .defaultPreferences(),
        permissionService: any SystemPermissionProviding = SystemPermissionService()
    ) {
        self.preferences = preferences
        latestKnownPreferences = preferences
        self.permissionService = permissionService
        prefillDefaultWorkspaceIfEmpty()
        refreshDetectedCLIPaths()
        refreshPermissions()
    }

    /// 以最新持久化偏好重置向导状态、清空过期连通性探测结果并重新预探测路径与权限。
    public func resetForPresentation(with latestPreferences: UserPreferences) {
        preferences = latestPreferences
        latestKnownPreferences = latestPreferences
        didEditWorkspaceRoots = false
        didEditPreferredEditor = false
        didEditAIProvider = false
        editedCollectors.removeAll()
        currentStep = .workspace
        providerHealths = []
        isCheckingHealth = false
        requestingPermissionId = nil
        prefillDefaultWorkspaceIfEmpty()
        refreshDetectedCLIPaths()
        refreshPermissions()
    }

    /// 吸收用户在并发打开的设置窗口中提交的最新偏好作为增量合并基底，保留向导内未提交草稿。
    public func syncLatestPreferences(_ updated: UserPreferences) {
        latestKnownPreferences = updated
    }

    /// 重新探测本机 Antigravity 与 Codex CLI 的实际可执行路径。
    public func refreshDetectedCLIPaths(locator: CLIBinaryLocator = CLIBinaryLocator()) {
        resolvedAntigravityPath = locator.locate(
            binaryName: LLMConstants.antigravityBinaryName,
            customPath: preferences.ai.antigravityPath
        )
        resolvedCodexPath = locator.locate(
            binaryName: LLMConstants.codexBinaryName,
            customPath: preferences.ai.codexPath
        )
    }

    /// 执行零弹窗被动系统权限检测以在向导第三步展示关键权限实时就绪状态。
    public func refreshPermissions() {
        permissions = permissionService.refreshSnapshot(probedFolderStates: [:])
    }

    /// 在用户显式点击第三步授权按钮时触发单项权限引导并刷新状态。
    public func requestPermission(_ id: SystemPermissionID) {
        guard requestingPermissionId == nil else {
            return
        }
        let currentState = permissions.state(for: id)
        requestingPermissionId = id
        let service = permissionService
        Task { @MainActor [weak self] in
            _ = await service.requestPermission(id, currentState: currentState)
            guard let self else {
                return
            }
            requestingPermissionId = nil
            refreshPermissions()
        }
    }

    /// 向导推进至下一步，进入 AI 步骤自动检测连通性，进入权限步骤刷新实时权限状态。
    public func goNext() {
        guard let next = OnboardingStep(rawValue: currentStep.rawValue + 1) else {
            return
        }
        currentStep = next
        if next == .ai, providerHealths.isEmpty {
            runConnectionTests()
        } else if next == .privacy {
            refreshPermissions()
        }
    }

    /// 向导返回至上一步骤。
    public func goBack() {
        guard let previous = OnboardingStep(rawValue: currentStep.rawValue - 1) else {
            return
        }
        currentStep = previous
    }

    /// 添加不重复的规范化工作区路径至引导草稿偏好并标记已修改。
    public func addWorkspacePaths(_ paths: [String]) {
        for rawPath in paths {
            let normalized = URL(fileURLWithPath: rawPath).standardizedFileURL.path
            if !normalized.isEmpty, !preferences.workspaceRoots.contains(normalized) {
                preferences.workspaceRoots.append(normalized)
                didEditWorkspaceRoots = true
            }
        }
    }

    /// 从引导草稿偏好中移除指定工作区目录路径并标记已修改。
    public func removeWorkspacePath(_ path: String) {
        let before = preferences.workspaceRoots.count
        preferences.workspaceRoots.removeAll { $0 == path }
        if preferences.workspaceRoots.count != before {
            didEditWorkspaceRoots = true
        }
    }

    /// 更新引导草稿偏好中的默认代码编辑器标识并标记已修改。
    public func setPreferredEditorTag(_ tag: String) {
        preferences.preferredEditorId = tag.isEmpty ? nil : tag
        didEditPreferredEditor = true
    }

    /// 在引导第二步单选固定 AI 通道并标记已修改。
    public func setSelectedAIProvider(_ choice: AIProviderChoice) {
        preferences.ai.selectedProvider = choice
        didEditAIProvider = true
    }

    /// 更新引导草稿偏好中的单项本地感知采集器开关并记录修改项。
    public func setCollectorFlag(_ keyPath: WritableKeyPath<UserPreferences, Bool>, enabled: Bool) {
        preferences[keyPath: keyPath] = enabled
        if keyPath == \.enableDevPorts {
            editedCollectors.insert(.devPorts)
        } else if keyPath == \.enableInbox {
            editedCollectors.insert(.inbox)
        } else if keyPath == \.enableITerm2 {
            editedCollectors.insert(.iTerm2)
        } else if keyPath == \.enableChrome {
            editedCollectors.insert(.chrome)
        }
    }

    /// 异步探测本机 CLI 与本地模型通道实时健康状态并展示结果。
    public func runConnectionTests() {
        guard !isCheckingHealth else {
            return
        }
        isCheckingHealth = true
        refreshDetectedCLIPaths()
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            providerHealths = await onTestConnections?() ?? []
            isCheckingHealth = false
        }
    }

    /// 跳转打开原生设置窗口的指定分页（如 AI 配置或系统权限页）。
    public func openSettingsTab(_ tab: SettingsTab) {
        if let onOpenSettingsTab {
            onOpenSettingsTab(tab)
            return
        }
        NotificationCenter.default.post(
            name: Notification.Name(SettingsMetrics.openSettingsTabNotificationName),
            object: nil,
            userInfo: [SettingsMetrics.openSettingsTabUserInfoKey: tab.rawValue]
        )
    }

    /// 仅将向导内实际改动过的字段增量合并至最新偏好后落盘，绝不覆盖并发修改的其他设置。
    public func completeOnboarding() {
        var merged = latestPreferencesProvider?() ?? latestKnownPreferences
        if didEditWorkspaceRoots {
            merged.workspaceRoots = preferences.workspaceRoots
        }
        if didEditPreferredEditor {
            merged.preferredEditorId = preferences.preferredEditorId
        }
        if didEditAIProvider {
            merged.ai.selectedProvider = preferences.ai.selectedProvider
        }
        applyEditedCollectors(into: &merged)
        merged.hasCompletedOnboarding = true
        preferences = merged
        latestKnownPreferences = merged
        onFinish?(merged, true)
    }

    /// 跳过引导并仅将 hasCompletedOnboarding 置为真，避免覆盖任何既有偏好或下次启动反复强弹。
    public func skipOnboarding(showCompletionHint: Bool = true) {
        var merged = latestPreferencesProvider?() ?? latestKnownPreferences
        merged.hasCompletedOnboarding = true
        preferences = merged
        latestKnownPreferences = merged
        onFinish?(merged, showCompletionHint)
    }

    /// 将用户在引导第三步明确改动过的采集器开关逐项合入最新偏好副本。
    private func applyEditedCollectors(into target: inout UserPreferences) {
        if editedCollectors.contains(.devPorts) {
            target.enableDevPorts = preferences.enableDevPorts
        }
        if editedCollectors.contains(.inbox) {
            target.enableInbox = preferences.enableInbox
        }
        if editedCollectors.contains(.iTerm2) {
            target.enableITerm2 = preferences.enableITerm2
        }
        if editedCollectors.contains(.chrome) {
            target.enableChrome = preferences.enableChrome
        }
    }

    /// 在尚未选择工作区目录且默认 ~/Documents/Projects 存在时预填该路径并标记为待提交修改。
    private func prefillDefaultWorkspaceIfEmpty() {
        guard preferences.workspaceRoots.isEmpty else {
            return
        }
        let candidate = ProjectDiscovery.defaultWorkspaceRoot()
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: candidate.path, isDirectory: &isDirectory), isDirectory.boolValue {
            preferences.workspaceRoots = [candidate.path]
            didEditWorkspaceRoots = true
        }
    }
}
