// 覆盖原生 AI 设置本地模型拉取切换、状态提示更新及通道待配置流转的确定性测试。
import AppKit
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import SwiftUI
import Testing
@testable import SmartDesktopApp

/// 覆盖 SettingsViewModel 本地模型拉取与切换、aiStatusNotice 更新及 .misconfigured 流转的测试套件。
@Suite(.serialized)
@MainActor
struct SettingsAILocalModelFlowTests {
    /// 验证拉取本地模型列表更新可选模型与状态提示、支持点选切换并准确处理空列表与异常。
    @Test
    func fetchLocalModelsUpdatesModelsNoticeAndSwitchesSelection() async {
        let viewModel = makeSettingsViewModel()
        var capturedPrefs: [AIProviderPreferences] = []
        var committedPrefs: [UserPreferences] = []
        viewModel.aiStatusNotice = AppUITestConstants.settingsTestNoticeSeed
        viewModel.onCommitPreferences = { committedPrefs.append($0) }
        viewModel.onFetchLocalModels = { aiPrefs in
            capturedPrefs.append(aiPrefs)
            return AppUITestConstants.settingsLocalModelsFixture
        }

        viewModel.fetchLocalModels()
        await waitUntilLocalModelsIdle(viewModel)
        #expect(viewModel.isLoadingLocalModels == false)
        #expect(capturedPrefs.last == viewModel.preferences.ai)
        #expect(viewModel.availableLocalModels == AppUITestConstants.settingsLocalModelsFixture)
        #expect(
            viewModel.aiStatusNotice
                == String(
                    format: AppConstants.settingsAILocalModelsLoadedFormat,
                    AppUITestConstants.settingsLocalModelsFixture.count
                )
        )

        viewModel.updateAIPreferences { $0.localModel = AppUITestConstants.settingsLocalModelAlternative }
        #expect(viewModel.preferences.ai.localModel == AppUITestConstants.settingsLocalModelAlternative)
        #expect(committedPrefs.last?.ai.localModel == AppUITestConstants.settingsLocalModelAlternative)

        await verifyFetchLocalModelsEmptyAndErrors(viewModel: viewModel)
    }

    /// 验证本地模型健康检查返回待配置后可就地拉取、切换模型并复测恢复为就绪状态且视图稳定渲染。
    @Test
    func healthCheckMisconfiguredFlowSupportsInPlaceFetchSwitchAndRecovery() async throws {
        _ = NSApplication.shared
        var initialPrefs = UserPreferences.defaultPreferences()
        initialPrefs.ai.selectedProvider = .local
        initialPrefs.ai.localModel = AppUITestConstants.settingsLocalMissingModel
        let viewModel = makeSettingsViewModel(preferences: initialPrefs)
        var committedModels: [String] = []
        viewModel.selectedTab = .ai
        viewModel.aiStatusNotice = AppUITestConstants.settingsTestNoticeSeed
        viewModel.onCommitPreferences = { committedModels.append($0.ai.localModel) }
        viewModel.onFetchLocalModels = { _ in AppUITestConstants.settingsLocalModelsFixture }
        viewModel.onTestConnections = {
            Self.makeDynamicProviderHealths(configuredModel: viewModel.preferences.ai.localModel)
        }

        viewModel.runConnectionTests()
        await waitUntilHealthCheckIdle(viewModel)
        #expect(viewModel.isCheckingHealth == false)
        #expect(viewModel.aiStatusNotice == nil)
        let misconfiguredHealth = try #require(
            viewModel.providerHealths.first { $0.id == LLMConstants.providerIdLocal }
        )
        #expect(misconfiguredHealth.status == .misconfigured)
        #expect(misconfiguredHealth.detail.contains(AppUITestConstants.settingsLocalMissingModel))
        assertAISettingsTabRenders(viewModel: viewModel)

        try await verifyInPlaceFetchAndRecovery(viewModel: viewModel, committedModels: { committedModels })
    }

    /// 验证云端 API Key 空白拦截、去空保存、清除与钥匙串异常均正确更新状态标记与提示文本。
    @Test
    func apiKeyMutationsAndErrorsUpdateKeychainFlagAndStatusNotice() {
        let viewModel = makeSettingsViewModel()
        var savedKeys: [String] = []
        var deleteCount = 0
        viewModel.onSaveGeminiAPIKey = { savedKeys.append($0) }
        viewModel.onDeleteGeminiAPIKey = { deleteCount += 1 }

        #expect(viewModel.saveGeminiAPIKey(AppUITestConstants.settingsBlankAPIKey) == false)
        #expect(savedKeys.isEmpty)
        #expect(viewModel.hasGeminiAPIKey == false)
        #expect(viewModel.aiStatusNotice == nil)

        #expect(viewModel.saveGeminiAPIKey(AppUITestConstants.settingsPaddedAPIKey) == true)
        #expect(savedKeys == [AppUITestConstants.settingsTestAPIKey])
        #expect(viewModel.hasGeminiAPIKey == true)
        #expect(viewModel.aiStatusNotice == AppConstants.settingsAIKeySavedNotice)

        viewModel.deleteGeminiAPIKey()
        #expect(deleteCount == 1)
        #expect(viewModel.hasGeminiAPIKey == false)
        #expect(viewModel.aiStatusNotice == AppConstants.settingsAIKeyClearedNotice)

        verifyAPIKeyErrorNotices(viewModel: viewModel)
    }

    /// 构造注入全授权权限桩的设置视图模型供 AI 状态流转测试复用。
    private func makeSettingsViewModel(
        preferences: UserPreferences = .defaultPreferences()
    ) -> SettingsViewModel {
        let mock = MockSystemPermissionService(baseStates: MockSystemPermissionService.allGrantedStates())
        return SettingsViewModel(
            theme: .defaultDark,
            windowMode: .desktop,
            preferences: preferences,
            hasGeminiAPIKey: false,
            permissionService: mock,
            homeDirectoryPath: AppUITestConstants.settingsFakeHomePath
        )
    }

    /// 验证拉取本地模型遇到空列表、领域错误与通用错误时的状态重置与提示更新。
    private func verifyFetchLocalModelsEmptyAndErrors(viewModel: SettingsViewModel) async {
        viewModel.onFetchLocalModels = { _ in [] }
        viewModel.fetchLocalModels()
        await waitUntilLocalModelsIdle(viewModel)
        #expect(viewModel.availableLocalModels.isEmpty)
        #expect(viewModel.aiStatusNotice == AppConstants.settingsAILocalModelsEmptyNotice)

        let domainError = SmartDesktopError.llmUnavailable(AppUITestConstants.settingsLocalFetchErrorDetail)
        viewModel.onFetchLocalModels = { _ in throw domainError }
        viewModel.fetchLocalModels()
        await waitUntilLocalModelsIdle(viewModel)
        #expect(viewModel.isLoadingLocalModels == false)
        #expect(viewModel.aiStatusNotice == domainError.userMessage)

        let genericError = makeTestNSError(description: AppUITestConstants.settingsGenericErrorDescription)
        viewModel.onFetchLocalModels = { _ in throw genericError }
        viewModel.fetchLocalModels()
        await waitUntilLocalModelsIdle(viewModel)
        #expect(viewModel.isLoadingLocalModels == false)
        #expect(viewModel.aiStatusNotice == AppUITestConstants.settingsGenericErrorDescription)
    }

    /// 验证待配置态下就地拉取模型、点选切换后提交偏好并复测通道恢复为就绪的完整闭环。
    private func verifyInPlaceFetchAndRecovery(
        viewModel: SettingsViewModel,
        committedModels: () -> [String]
    ) async throws {
        viewModel.fetchLocalModels()
        await waitUntilLocalModelsIdle(viewModel)
        #expect(viewModel.availableLocalModels == AppUITestConstants.settingsLocalModelsFixture)
        #expect(
            viewModel.aiStatusNotice
                == String(
                    format: AppConstants.settingsAILocalModelsLoadedFormat,
                    AppUITestConstants.settingsLocalModelsFixture.count
                )
        )
        assertAISettingsTabRenders(viewModel: viewModel)

        viewModel.updateAIPreferences { $0.localModel = AppUITestConstants.settingsLocalModelSelected }
        #expect(committedModels().last == AppUITestConstants.settingsLocalModelSelected)

        viewModel.runConnectionTests()
        await waitUntilHealthCheckIdle(viewModel)
        #expect(viewModel.aiStatusNotice == nil)
        let recoveredHealth = try #require(
            viewModel.providerHealths.first { $0.id == LLMConstants.providerIdLocal }
        )
        #expect(recoveredHealth.status == .ready)
        assertAISettingsTabRenders(viewModel: viewModel)
    }

    /// 验证钥匙串保存与清除抛出异常时保留原密钥存在态并输出错误提示。
    private func verifyAPIKeyErrorNotices(viewModel: SettingsViewModel) {
        let keychainError = makeTestNSError(description: AppUITestConstants.settingsKeychainErrorDescription)
        viewModel.onSaveGeminiAPIKey = { _ in throw keychainError }
        #expect(viewModel.saveGeminiAPIKey(AppUITestConstants.settingsTestAPIKey) == false)
        #expect(viewModel.hasGeminiAPIKey == false)
        #expect(viewModel.aiStatusNotice == AppUITestConstants.settingsKeychainErrorDescription)

        viewModel.hasGeminiAPIKey = true
        viewModel.onDeleteGeminiAPIKey = { throw keychainError }
        viewModel.deleteGeminiAPIKey()
        #expect(viewModel.hasGeminiAPIKey == true)
        #expect(viewModel.aiStatusNotice == AppUITestConstants.settingsKeychainErrorDescription)
    }

    /// 按当前配置的本地模型名构造模拟待配置或就绪状态的通道健康检查结果列表。
    private static func makeDynamicProviderHealths(configuredModel: String) -> [ProviderHealth] {
        let installed = AppUITestConstants.settingsLocalModelsFixture
        let localHealth: ProviderHealth
        if installed.contains(configuredModel) {
            localHealth = ProviderHealth(
                id: LLMConstants.providerIdLocal,
                displayName: LLMConstants.providerNameLocalOllama,
                status: .ready,
                detail: AppUITestConstants.settingsDiagProviders.localDetail
            )
        } else {
            let preview = installed
                .prefix(LLMConstants.localHealthPreviewModelLimit)
                .joined(separator: AppUITestConstants.settingsModelPreviewSeparator)
            let detail = String(format: LLMConstants.healthDetailModelMissingFormat, configuredModel, preview)
            localHealth = ProviderHealth(
                id: LLMConstants.providerIdLocal,
                displayName: LLMConstants.providerNameLocalOllama,
                status: .misconfigured,
                detail: detail
            )
        }
        return [
            ProviderHealth(
                id: LLMConstants.providerIdAntigravity,
                displayName: LLMConstants.providerNameAntigravity,
                status: .unavailable,
                detail: LLMConstants.healthDetailBinaryMissing
            ),
            localHealth,
        ]
    }

    /// 在 NSHostingView 中渲染 AI 设置分页并验证当前健康态与就地模型胶囊布局无崩溃。
    private func assertAISettingsTabRenders(viewModel: SettingsViewModel) {
        let hostSize = NSSize(width: AppConstants.settingsWindowWidth, height: AppConstants.settingsWindowHeight)
        let host = NSHostingView(rootView: SettingsRootView(viewModel: viewModel))
        host.frame = NSRect(origin: .zero, size: hostSize)
        host.layoutSubtreeIfNeeded()
        CoverageViewsRenderSupport.stopProgressIndicators(in: host)
        #expect(host.frame.width == AppConstants.settingsWindowWidth)
        #expect(host.frame.height == AppConstants.settingsWindowHeight)
    }

    /// 构造带自定义本地化描述文本的确定性通用错误对象。
    private func makeTestNSError(description: String) -> NSError {
        NSError(
            domain: AppUITestConstants.settingsGenericErrorDomain,
            code: AppUITestConstants.settingsGenericErrorCode,
            userInfo: [NSLocalizedDescriptionKey: description]
        )
    }

    /// 轮询等待异步本地模型拉取任务完成并重置加载状态。
    private func waitUntilLocalModelsIdle(_ viewModel: SettingsViewModel) async {
        for _ in 0 ..< AppUITestConstants.settingsAsyncPollLimit where viewModel.isLoadingLocalModels {
            try? await Task.sleep(nanoseconds: AppUITestConstants.settingsWindowZeroWaitNanos)
        }
    }

    /// 轮询等待异步通道健康检查任务完成并重置检测状态。
    private func waitUntilHealthCheckIdle(_ viewModel: SettingsViewModel) async {
        for _ in 0 ..< AppUITestConstants.settingsAsyncPollLimit where viewModel.isCheckingHealth {
            try? await Task.sleep(nanoseconds: AppUITestConstants.settingsWindowZeroWaitNanos)
        }
    }
}
