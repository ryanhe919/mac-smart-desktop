// 定义原生设置面板分页枚举及包含工作区、采集器、热键与 AI 通道的可观察视图模型。
import Foundation
import Observation
import SmartDesktopCore
import SmartDesktopLLM

/// 标识原生设置窗口顶部控制栏支持切换的三个主功能分页。
public enum SettingsTab: String, CaseIterable, Identifiable, Sendable {
    case general = "general"
    case ai = "ai"
    case diagnostics = "diagnostics"

    /// 返回用于分段选择器绑定的稳定唯一标识。
    public var id: String {
        rawValue
    }

    /// 返回面向原生设置界面展示的中文分页名称。
    public var displayName: String {
        switch self {
        case .general:
            AppConstants.settingsTabGeneral
        case .ai:
            AppConstants.settingsTabAI
        case .diagnostics:
            AppConstants.settingsTabDiagnostics
        }
    }
}

/// 为原生设置面板提供可观察的实时主题、窗口模式、感知状态、用户偏好、AI 与诊断状态模型。
@MainActor
@Observable
public final class SettingsViewModel {
    public var selectedTab: SettingsTab = .general
    public var theme: ThemeState
    public var windowMode: WindowMode
    public var isSensingPaused: Bool
    public var preferences: UserPreferences
    public var hasGeminiAPIKey: Bool
    public var resolvedAntigravityPath: String?
    public var resolvedCodexPath: String?
    public var providerHealths: [ProviderHealth] = []
    public var availableLocalModels: [String] = []
    public var isCheckingHealth: Bool = false
    public var isLoadingLocalModels: Bool = false
    public var aiStatusNotice: String?
    public var diagnostics: DiagnosticsSnapshot = .empty
    public var diagnosticsNotice: String?

    public var onCommitPreferences: ((UserPreferences) -> Void)?
    public var onPickWorkspaceDirectories: (() -> Void)?
    public var onSaveGeminiAPIKey: ((String) throws -> Void)?
    public var onDeleteGeminiAPIKey: (() throws -> Void)?
    public var onTestConnections: (() async -> [ProviderHealth])?
    public var onFetchLocalModels: ((AIProviderPreferences) async throws -> [String])?
    public var onFetchDiagnostics: (() -> DiagnosticsSnapshot)?
    public var onExportDiagnosticsSummary: (() -> String)?
    public var onCopyToClipboard: ((String) -> Void)?
    public var onReopenOnboarding: (() -> Void)?

    /// 使用初始主题、窗口模式、感知状态、用户偏好与密钥状态创建设置视图模型。
    public init(
        theme: ThemeState,
        windowMode: WindowMode,
        isSensingPaused: Bool = false,
        preferences: UserPreferences = .defaultPreferences(),
        hasGeminiAPIKey: Bool = false
    ) {
        self.theme = theme
        self.windowMode = windowMode
        self.isSensingPaused = isSensingPaused
        self.preferences = preferences
        self.hasGeminiAPIKey = hasGeminiAPIKey
        refreshDetectedCLIPaths()
    }

    /// 重新探测本机 Antigravity 与 Codex CLI 可执行文件的实际绝对路径。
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

    /// 添加不重复的规范化工作区路径并立即提交偏好变更。
    public func addWorkspacePaths(_ paths: [String]) {
        var next = preferences
        var changed = false
        for rawPath in paths {
            let normalized = URL(fileURLWithPath: rawPath).standardizedFileURL.path
            if !normalized.isEmpty && !next.workspaceRoots.contains(normalized) {
                next.workspaceRoots.append(normalized)
                changed = true
            }
        }
        if changed {
            commitPreferences(next)
        }
    }

    /// 从工作区列表中移除指定路径并立即提交偏好变更。
    public func removeWorkspacePath(_ path: String) {
        var next = preferences
        next.workspaceRoots.removeAll { $0 == path }
        commitPreferences(next)
    }

    /// 更新默认代码编辑器偏好并将空标记映射为自动探测空值。
    public func setPreferredEditorTag(_ tag: String) {
        var next = preferences
        next.preferredEditorId = tag.isEmpty ? nil : tag
        commitPreferences(next)
    }

    /// 更新全局 HUD 快捷键预设并立即提交偏好变更。
    public func setHotKeyPreset(_ preset: HUDHotKeyPreset) {
        var next = preferences
        next.hudHotKeyPreset = preset
        commitPreferences(next)
    }

    /// 更新单项本地采集器开关并立即提交偏好变更。
    public func setCollectorFlag(_ keyPath: WritableKeyPath<UserPreferences, Bool>, enabled: Bool) {
        var next = preferences
        next[keyPath: keyPath] = enabled
        commitPreferences(next)
    }

    /// 更新 AI 路由偏好字段、刷新 CLI 路径探测并立即提交持久化与网关热重载。
    public func updateAIPreferences(_ mutate: (inout AIProviderPreferences) -> Void) {
        var next = preferences
        mutate(&next.ai)
        commitPreferences(next)
        refreshDetectedCLIPaths()
    }

    /// 将用户输入的新 API Key 写入 macOS Keychain 并更新非明文就绪状态提示。
    public func saveGeminiAPIKey(_ rawKey: String) -> Bool {
        let trimmed = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return false
        }
        do {
            try onSaveGeminiAPIKey?(trimmed)
            hasGeminiAPIKey = true
            aiStatusNotice = AppConstants.settingsAIKeySavedNotice
            return true
        } catch {
            aiStatusNotice = error.localizedDescription
            return false
        }
    }

    /// 从 macOS Keychain 清除已保存的 Google AI Studio API Key 并刷新状态提示。
    public func deleteGeminiAPIKey() {
        do {
            try onDeleteGeminiAPIKey?()
            hasGeminiAPIKey = false
            aiStatusNotice = AppConstants.settingsAIKeyClearedNotice
        } catch {
            aiStatusNotice = error.localizedDescription
        }
    }

    /// 异步触发全部四个 AI 通道连通性检测并更新实时健康状态列表。
    public func runConnectionTests() {
        guard !isCheckingHealth else {
            return
        }
        isCheckingHealth = true
        aiStatusNotice = nil
        refreshDetectedCLIPaths()
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            let results = await self.onTestConnections?() ?? []
            self.providerHealths = results
            self.isCheckingHealth = false
        }
    }

    /// 异步从当前配置的本地模型端点拉取已安装模型列表供用户点选。
    public func fetchLocalModels() {
        guard !isLoadingLocalModels else {
            return
        }
        isLoadingLocalModels = true
        aiStatusNotice = nil
        let currentAI = preferences.ai
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            do {
                let models = try await self.onFetchLocalModels?(currentAI) ?? []
                self.availableLocalModels = models
                self.aiStatusNotice = models.isEmpty
                    ? AppConstants.settingsAILocalModelsEmptyNotice
                    : String(format: AppConstants.settingsAILocalModelsLoadedFormat, models.count)
            } catch let error as SmartDesktopError {
                self.aiStatusNotice = error.userMessage
            } catch {
                self.aiStatusNotice = error.localizedDescription
            }
            self.isLoadingLocalModels = false
        }
    }

    /// 立即拉取最新开发者诊断快照供诊断分页展示。
    public func refreshDiagnostics() {
        diagnostics = onFetchDiagnostics?() ?? .empty
        diagnosticsNotice = nil
    }

    /// 导出脱敏诊断排查摘要并复制到剪贴板，同时显示确认反馈提示。
    public func copyRedactedDiagnosticsSummary() {
        let summary = onExportDiagnosticsSummary?() ?? ""
        onCopyToClipboard?(summary)
        diagnosticsNotice = AppConstants.diagnosticsCopiedNotice
    }

    /// 应用最新偏好配置到观察状态并通知外部持久化与网关热更新回调。
    private func commitPreferences(_ next: UserPreferences) {
        guard next != preferences else {
            return
        }
        preferences = next
        onCommitPreferences?(next)
    }
}
