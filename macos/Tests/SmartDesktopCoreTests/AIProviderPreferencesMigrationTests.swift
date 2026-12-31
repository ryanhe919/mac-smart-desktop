// 验证 AIProviderPreferences 固定单选通道默认配置、历史路由 JSON 自动迁移与新字段纯净编解码。
import Foundation
import SmartDesktopCore
import Testing

/// 覆盖 AIProviderPreferences 历史路由迁移矩阵与新字段编码契约的单元测试套件。
@Suite
struct AIProviderPreferencesMigrationTests {
    /// 验证 AIProviderChoice 仅包含四个固定通道且默认配置稳定选用 Antigravity。
    @Test
    func defaultPreferencesUseAntigravityAndExposeFourFixedProviderChoices() {
        #expect(AIProviderChoice.allCases.count == CoreTestConstants.fixedProviderExpectedCaseCount)
        #expect(AIProviderChoice.allCases == [.antigravity, .codex, .local, .gemini])
        #expect(AIProviderChoice.allCases.map(\.id) == AIProviderChoice.allCases.map(\.rawValue))
        #expect(AIProviderPreferences.defaultPreferences.selectedProvider == .antigravity)
    }

    /// 验证历史状态库中的 routeMode 与 primaryCLI 组合按既定矩阵准确迁移为固定单选通道。
    @Test
    func decodesLegacyRouteModeAndPrimaryCLIMigrationsAccurately() throws {
        let localMigrated = try decodePrefs(from: CoreTestConstants.legacyLocalOnlyJSON)
        #expect(localMigrated.selectedProvider == .local)
        #expect(localMigrated.localModel == CoreTestConstants.legacyLocalModelOverride)

        let cloudMigrated = try decodePrefs(from: CoreTestConstants.legacyCloudOnlyJSON)
        #expect(cloudMigrated.selectedProvider == .gemini)

        let cliCodex = try decodePrefs(from: CoreTestConstants.legacyCLIOnlyCodexJSON)
        #expect(cliCodex.selectedProvider == .codex)

        let hybridCodex = try decodePrefs(from: CoreTestConstants.legacyHybridCodexJSON)
        #expect(hybridCodex.selectedProvider == .codex)

        let cliAgy = try decodePrefs(from: CoreTestConstants.legacyCLIOnlyAgyJSON)
        #expect(cliAgy.selectedProvider == .antigravity)

        let hybridDefault = try decodePrefs(from: CoreTestConstants.legacyHybridDefaultJSON)
        #expect(hybridDefault.selectedProvider == .antigravity)

        let explicitOverride = try decodePrefs(from: CoreTestConstants.explicitSelectedOverridesLegacyJSON)
        #expect(explicitOverride.selectedProvider == .codex)
    }

    /// 验证新版 AIProviderPreferences 编码输出 selectedProvider、绝不输出旧字段且可无损往返解码。
    @Test
    func encodesOnlySelectedProviderWithoutLegacyFieldsAndRoundTripsLosslessly() throws {
        let original = AIProviderPreferences(
            selectedProvider: .gemini,
            antigravityPath: CoreTestConstants.customAntigravityPath,
            antigravityModel: CoreTestConstants.customAntigravityModel,
            codexPath: CoreTestConstants.customCodexPath,
            codexModel: CoreTestConstants.customCodexModel,
            localProtocol: .openAICompatible,
            localBaseURL: CoreTestConstants.customLocalBaseURL,
            localModel: CoreTestConstants.customLocalModel,
            geminiFastModel: CoreTestConstants.customGeminiFastModel,
            geminiProModel: CoreTestConstants.customGeminiProModel,
            geminiImageModel: CoreTestConstants.customGeminiImageModel
        )
        let encoded = try JSONEncoder().encode(original)
        let object = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])

        #expect(object[CoreTestConstants.fixedProviderFieldKey] as? String == AIProviderChoice.gemini.rawValue)
        #expect(object[CoreTestConstants.legacyRouteModeFieldKey] == nil)
        #expect(object[CoreTestConstants.legacyPrimaryCLIFieldKey] == nil)

        let decoded = try JSONDecoder().decode(AIProviderPreferences.self, from: encoded)
        #expect(decoded == original)
    }

    /// 验证 LocalLLMProtocol 四协议完整编解码往返且未知历史协议值安全回退为 ollama。
    @Test
    func localLLMProtocolSupportsFourProtocolsAndFallsBackToOllamaOnUnknownValue() throws {
        #expect(LocalLLMProtocol.allCases.count == CoreTestConstants.localProtocolExpectedCaseCount)
        #expect(
            LocalLLMProtocol.allCases == [
                .ollama,
                .openAICompatible,
                .openAIResponses,
                .anthropicCompatible,
            ]
        )
        #expect(LocalLLMProtocol.allCases.map(\.rawValue) == [
            "ollama",
            "openai_compatible",
            "openai_responses",
            "anthropic_compatible",
        ])

        for proto in LocalLLMProtocol.allCases {
            let prefs = AIProviderPreferences(selectedProvider: .local, localProtocol: proto)
            let data = try JSONEncoder().encode(prefs)
            let decoded = try JSONDecoder().decode(AIProviderPreferences.self, from: data)
            #expect(decoded.localProtocol == proto)
            #expect(decoded.selectedProvider == .local)
        }

        let fallback = try decodePrefs(from: CoreTestConstants.unknownLocalProtocolJSON)
        #expect(fallback.selectedProvider == .local)
        #expect(fallback.localProtocol == .ollama)
    }

    /// 将 UTF-8 JSON 字符串解码为 AIProviderPreferences 测试样本。
    private func decodePrefs(from json: String) throws -> AIProviderPreferences {
        try JSONDecoder().decode(AIProviderPreferences.self, from: Data(json.utf8))
    }
}
