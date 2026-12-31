// 验证沙箱静态安全审计攻防、固定单通道网关路由隔离与自修正重试、生成服务绕锁落位与 M1 偏好向后兼容。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 按预设结果队列响应并记录收到请求明细的线程安全大模型提供者测试桩。
private final class ScriptedLLMProvider: LLMProvider, @unchecked Sendable {
    let id: String
    let displayName: String

    private let lock = NSLock()
    private var scriptedOutcomes: [Result<String, SmartDesktopError>]
    private var capturedRequests: [LLMRequest] = []
    private let health: ProviderHealth

    /// 使用标识、展示名、预设结果队列与健康检查结果初始化测试提供者。
    init(
        id: String,
        displayName: String,
        outcomes: [Result<String, SmartDesktopError>] = [],
        status: ProviderHealthStatus = .ready
    ) {
        self.id = id
        self.displayName = displayName
        scriptedOutcomes = outcomes
        health = ProviderHealth(id: id, displayName: displayName, status: status, detail: status.rawValue)
    }

    /// 记录入站请求并弹出下一条预设结果或抛出预设领域错误。
    func complete(_ request: LLMRequest) async throws -> LLMResponse {
        let outcome = lock.withLock { () -> Result<String, SmartDesktopError> in
            capturedRequests.append(request)
            if scriptedOutcomes.isEmpty {
                return .failure(.llmUnavailable("\(id) has no scripted outcome"))
            }
            return scriptedOutcomes.removeFirst()
        }
        switch outcome {
        case let .success(content):
            return LLMResponse(
                providerId: id,
                modelName: "\(id)-model",
                content: content,
                latencyMs: LLMTestConstants.scriptedLatencyMs
            )
        case let .failure(error):
            throw error
        }
    }

    /// 返回构造时预设的通道健康状态。
    func healthCheck() async -> ProviderHealth {
        health
    }

    /// 返回迄今接收到的全部推理请求快照。
    func requests() -> [LLMRequest] {
        lock.withLock { capturedRequests }
    }
}

/// 在内存中线程安全收集生成服务推送的全部规划器状态事件。
@MainActor
private final class PlannerStatusRecorder {
    private(set) var events: [PlannerStatusPayload] = []

    /// 记录单条规划器状态更新载荷。
    func record(_ status: PlannerStatusPayload) {
        events.append(status)
    }
}

/// 覆盖 SandboxCodeAuditor、LLMGateway、WidgetGenerationService 与偏好兼容解码的测试套件。
@Suite
@MainActor
struct GatewayAndAuditorTests {
    /// 验证 SandboxCodeAuditor 逐类拦截全部 22 类危险标签/外网/逃逸载荷及未声明动作与订阅。
    @Test
    func sandboxCodeAuditorBlocksAllForbiddenPayloadsAndUndeclaredCapabilities() {
        let auditor = SandboxCodeAuditor()
        let baseCaps = WidgetCapabilities(subscriptions: [.systemTime], actions: [.copyText], storage: false)
        let ts = LLMTestConstants.auditTimestampMs
        for entry in LLMTestConstants.forbiddenSandboxPayloads {
            let result = auditor.audit(html: entry.html, capabilities: baseCaps, auditedAtMs: ts)
            #expect(!result.passed && result.metadata == nil)
            #expect(result.violations.contains { $0.rule == entry.rule })
        }
        let capabilityCases: [(String, String)] = [
            (LLMTestConstants.undeclaredActionHTML, LLMTestConstants.ruleUndeclaredAction),
            (LLMTestConstants.undeclaredObjectActionHTML, LLMTestConstants.ruleUndeclaredAction),
            (LLMTestConstants.undeclaredSubscriptionHTML, LLMTestConstants.ruleUndeclaredSubscription),
            (String(repeating: LLMTestConstants.oversizedFillChar, count: LLMTestConstants.oversizedHTMLByteCount), LLMTestConstants.ruleHTMLTooLarge),
        ]
        for (html, expectedRule) in capabilityCases {
            let res = auditor.audit(html: html, capabilities: baseCaps, auditedAtMs: ts)
            #expect(!res.passed)
            #expect(res.violations.contains { $0.rule == expectedRule })
        }
    }

    /// 验证合法 Liquid Glass 沙箱 HTML 通过审计并生成 64 位小写十六进制 SHA-256 摘要。
    @Test
    func sandboxCodeAuditorPassesValidLiquidGlassHTMLWithSHA256Hash() throws {
        let auditor = SandboxCodeAuditor()
        let caps = WidgetCapabilities(subscriptions: [.systemTime], actions: [.copyText], storage: false)
        let result = auditor.audit(
            html: LLMTestConstants.validSandboxHTML,
            capabilities: caps,
            auditedAtMs: LLMTestConstants.auditTimestampMs
        )
        let metadata = try #require(result.metadata)
        let regex = try NSRegularExpression(pattern: LLMTestConstants.sha256LowerHexPattern)
        let range = NSRange(metadata.contentHash.startIndex ..< metadata.contentHash.endIndex, in: metadata.contentHash)

        #expect(result.passed)
        #expect(result.violations.isEmpty)
        #expect(metadata.bundleVersion == CoreConstants.sandboxBundleVersionCurrent)
        #expect(metadata.cspProfile == CoreConstants.sandboxStrictCSPProfile)
        #expect(metadata.auditedAt == LLMTestConstants.auditTimestampMs)
        #expect(metadata.contentHash.count == LLMTestConstants.expectedSHA256Length)
        #expect(regex.firstMatch(in: metadata.contentHash, range: range) != nil)
        #expect(metadata.contentHash == SandboxCodeAuditor.sha256Hex(of: LLMTestConstants.validSandboxHTML))
    }

    /// 验证 local 与 gemini 固定单选通道的严格隔离，失败直接报错且绝不触发其他通道。
    @Test
    func llmGatewayEnforcesStrictRouteIsolationForLocalAndCloudModes() async throws {
        let (gateway, agy, codex, local, gemini) = makeFourProviderGateway(selectedProvider: .local)
        #expect(await gateway.orderedProviders(for: .widgetSchemaGen).map(\.id) == [LLMConstants.providerIdLocal])
        do {
            _ = try await gateway.complete(makeSimpleRequest())
            Issue.record("Expected local provider to fail without calling CLI or cloud providers")
        } catch let error as SmartDesktopError {
            #expect(error.code == .llmUnavailable)
        }
        #expect(agy.requests().isEmpty)
        #expect(codex.requests().isEmpty)
        #expect(gemini.requests().isEmpty)
        #expect(local.requests().count == 1)

        await gateway.updatePreferences(AIProviderPreferences(selectedProvider: .gemini))
        #expect(await gateway.orderedProviders(for: .widgetSandboxCodeGen).map(\.id) == [LLMConstants.providerIdGemini])
        let cloudResp = try await gateway.complete(makeSimpleRequest())
        #expect(cloudResp.providerId == LLMConstants.providerIdGemini)
        #expect(agy.requests().isEmpty)
    }

    /// 验证 antigravity 与 codex 固定单选通道绝不跨通道降级且跨任务类型始终保持唯一选中通道。
    @Test
    func llmGatewayEnforcesFixedSingleProviderWithoutFallbackAcrossCLIProviders() async throws {
        let (gateway, agy, codex, local, gemini) = makeFourProviderGateway(selectedProvider: .antigravity)
        #expect(await gateway.orderedProviders(for: .widgetSchemaGen).map(\.id) == [
            LLMConstants.providerIdAntigravity,
        ])
        do {
            _ = try await gateway.complete(makeSimpleRequest())
            Issue.record("Expected antigravity provider to fail directly without switching to codex")
        } catch let error as SmartDesktopError {
            #expect(error.code == .llmUnavailable)
        }
        #expect(agy.requests().count == 1)
        #expect(codex.requests().isEmpty)
        #expect(local.requests().isEmpty)
        #expect(gemini.requests().isEmpty)

        await gateway.updatePreferences(AIProviderPreferences(selectedProvider: .codex))
        #expect(await gateway.orderedProviders(for: .contextSummarize).map(\.id) == [
            LLMConstants.providerIdCodex,
        ])
        #expect(await gateway.orderedProviders(for: .widgetSandboxCodeGen).map(\.id) == [
            LLMConstants.providerIdCodex,
        ])
        let codexResp = try await gateway.complete(makeSimpleRequest())
        #expect(codexResp.providerId == LLMConstants.providerIdCodex)
        #expect(codex.requests().count == 1)
        #expect(gemini.requests().isEmpty)
    }

    /// 验证结构化解析或沙箱审计失败时最多执行两轮带错自修正重试，耗尽抛出 llmInvalidOutput。
    @Test
    func llmGatewaySelfCorrectsUpToTwoRetriesAndThrowsOnExhaustion() async throws {
        let service = try makeStateService()
        let snapshot = service.currentSnapshot()
        let context = WidgetPromptContext(userPrompt: LLMTestConstants.sandboxPromptText, snapshot: snapshot)

        let recoveringProvider = ScriptedLLMProvider(
            id: LLMConstants.providerIdAntigravity,
            displayName: LLMConstants.providerNameAntigravity,
            outcomes: [
                .success(LLMTestConstants.malformedDraftJSON),
                .success(LLMTestConstants.unsafeSandboxDraftJSON),
                .success(LLMTestConstants.validSandboxDraftJSON),
            ]
        )
        let recoveringGateway = makeCLIOnlyGateway(primary: recoveringProvider)
        let verified = try await recoveringGateway.generateVerifiedDraft(context: context)
        #expect(verified.draft.renderMode == .sandbox)
        #expect(recoveringProvider.requests().count == LLMTestConstants.expectedMaxAttempts)
        #expect(recoveringProvider.requests()[2].userPrompt.contains(LLMTestConstants.ruleNetworkFetch))

        let failingProvider = ScriptedLLMProvider(
            id: LLMConstants.providerIdAntigravity,
            displayName: LLMConstants.providerNameAntigravity,
            outcomes: [
                .success(LLMTestConstants.unsafeSandboxDraftJSON),
                .success(LLMTestConstants.unsafeSandboxDraftJSON),
                .success(LLMTestConstants.unsafeSandboxDraftJSON),
            ]
        )
        let failingGateway = makeCLIOnlyGateway(primary: failingProvider)
        do {
            _ = try await failingGateway.generateVerifiedDraft(context: context)
            Issue.record("Expected llmInvalidOutput after exhausting 2 self-correction retries")
        } catch let error as SmartDesktopError {
            #expect(error.code == .llmInvalidOutput)
        }
        #expect(failingProvider.requests().count == LLMTestConstants.expectedMaxAttempts)
    }

    /// 验证 WidgetGenerationService 新建 Schema 与沙箱组件绕开全部锁定锚点且新组件默认不锁定。
    @Test
    func widgetGenerationServicePlacesNewSchemaAndSandboxAvoidingLockedAnchors() async throws {
        let stateService = try makeStateService()
        _ = try stateService.setLocked(widgetId: M1SeedConstants.projectPodsId, locked: true)
        _ = try stateService.setLocked(widgetId: M1SeedConstants.quickNoteId, locked: true)
        let lockedBefore = captureLockedSnapshots(in: stateService)
        #expect(!lockedBefore.isEmpty)
        let provider = ScriptedLLMProvider(
            id: LLMConstants.providerIdAntigravity,
            displayName: LLMConstants.providerNameAntigravity,
            outcomes: [
                .success(LLMTestConstants.validSchemaDraftJSON),
                .success(LLMTestConstants.validSandboxDraftJSON),
            ]
        )
        let generation = WidgetGenerationService(store: stateService, gateway: makeCLIOnlyGateway(primary: provider))
        let recorder = PlannerStatusRecorder()

        let schemaResult = try await generation.handlePrompt(
            requestId: LLMTestConstants.promptRequestId,
            params: WidgetSubmitPromptParams(prompt: LLMTestConstants.schemaPromptText),
            onStatus: { recorder.record($0) }
        )
        #expect(recorder.events.map(\.state) == [.thinking, .generating, .ready])
        #expect(stateService.widget(id: schemaResult.widgetId)?.renderMode == .schema)
        #expect(stateService.widget(id: schemaResult.widgetId)?.locked == false)

        let sandboxResult = try await generation.handlePrompt(
            requestId: LLMTestConstants.promptRequestId,
            params: WidgetSubmitPromptParams(prompt: LLMTestConstants.sandboxPromptText),
            onStatus: { _ in }
        )
        #expect(stateService.widget(id: sandboxResult.widgetId)?.renderMode == .sandbox)
        #expect(stateService.widget(id: sandboxResult.widgetId)?.locked == false)
        #expect(!hasOverlappingRects(stateService.currentSnapshot().widgets.map(\.grid)))
        try assertLockedSnapshotsUnchanged(lockedBefore, in: stateService)
    }

    /// 验证原位微调已锁定目标组件时严格保持原坐标与锁定状态不变并递增版本号。
    @Test
    func widgetGenerationServicePreservesGridAndLockStateOnInPlaceTweak() async throws {
        let stateService = try makeStateService()
        _ = try stateService.setLocked(widgetId: M1SeedConstants.quickNoteId, locked: true)
        let targetBefore = try #require(stateService.widget(id: M1SeedConstants.quickNoteId))
        let provider = ScriptedLLMProvider(
            id: LLMConstants.providerIdAntigravity,
            displayName: LLMConstants.providerNameAntigravity,
            outcomes: [.success(LLMTestConstants.tweakedSchemaDraftJSON)]
        )
        let generation = WidgetGenerationService(store: stateService, gateway: makeCLIOnlyGateway(primary: provider))
        let tweakResult = try await generation.handlePrompt(
            requestId: LLMTestConstants.promptRequestId,
            params: WidgetSubmitPromptParams(
                prompt: LLMTestConstants.tweakPromptText,
                targetWidgetId: M1SeedConstants.quickNoteId
            ),
            onStatus: { _ in }
        )
        let targetAfter = try #require(tweakResult.snapshot.widgets.first { $0.id == M1SeedConstants.quickNoteId })
        #expect(targetAfter.grid == targetBefore.grid)
        #expect(targetAfter.locked == true)
        #expect(targetAfter.version == targetBefore.version + 1)
        #expect(targetAfter.title == LLMTestConstants.tweakedExpectedTitle)
    }

    /// 验证全网格均被锁定组件占满时新建生成组件抛出 layoutNoSpace 并推送 error 规划状态。
    @Test
    func upsertGeneratedWidgetThrowsLayoutNoSpaceWhenGridFilledWithLockedAnchors() async throws {
        let stateService = try makeStateService()
        for existing in stateService.currentSnapshot().widgets {
            _ = try stateService.deleteWidget(widgetId: existing.id)
        }
        let fullLockWidget = WidgetInstance(
            id: LLMTestConstants.fullLockWidgetId,
            title: LLMTestConstants.fullLockWidgetTitle,
            source: .userPrompt,
            status: .active,
            locked: true,
            sizeHint: .large,
            grid: GridRect(x: 0, y: 0, w: CoreConstants.defaultGridColumns, h: CoreConstants.defaultGridRows),
            priorityScore: LLMTestConstants.fullLockPriority,
            userPrompt: nil,
            capabilities: WidgetCapabilities(subscriptions: [], actions: [], storage: false),
            state: [:],
            version: LLMTestConstants.initialWidgetVersion,
            createdAt: LLMTestConstants.auditTimestampMs,
            updatedAt: LLMTestConstants.auditTimestampMs,
            lastInteractedAt: LLMTestConstants.auditTimestampMs,
            payload: .schema(.quickNote(QuickNoteConfig(placeholder: "", monospace: false, copyable: false)))
        )
        try stateService.widgetRepository.upsert(fullLockWidget)
        let reloaded = try DesktopStateService(database: stateService.database)

        let provider = ScriptedLLMProvider(
            id: LLMConstants.providerIdAntigravity,
            displayName: LLMConstants.providerNameAntigravity,
            outcomes: [.success(LLMTestConstants.validSchemaDraftJSON)]
        )
        let generation = WidgetGenerationService(store: reloaded, gateway: makeCLIOnlyGateway(primary: provider))
        let recorder = PlannerStatusRecorder()
        do {
            _ = try await generation.handlePrompt(
                requestId: LLMTestConstants.promptRequestId,
                params: WidgetSubmitPromptParams(prompt: LLMTestConstants.schemaPromptText),
                onStatus: { recorder.record($0) }
            )
            Issue.record("Expected layoutNoSpace when grid is completely filled by locked widget")
        } catch let error as SmartDesktopError {
            #expect(error.code == .layoutNoSpace)
        }
        #expect(recorder.events.last?.state == .error)
        #expect(recorder.events.last?.errorCode == .layoutNoSpace)
    }

    /// 验证缺失 ai 字段的旧版 M1 UserPreferences JSON 可向后兼容解码并回填默认 AI 偏好。
    @Test
    func legacyM1UserPreferencesJSONDecodesWithDefaultAIProviderPreferences() throws {
        let data = Data(LLMTestConstants.legacyM1PreferencesJSON.utf8)
        let decoded = try JSONDecoder().decode(UserPreferences.self, from: data)
        #expect(decoded.workspaceRoots == [LLMTestConstants.legacyWorkspaceRoot])
        #expect(decoded.preferredEditorId == LLMTestConstants.legacyPreferredEditor)
        #expect(decoded.hudHotKeyPreset == .controlSpace)
        #expect(decoded.ai == .defaultPreferences)
    }

    /// 构造挂载四类脚本化提供者的网关夹具供固定单通道隔离用例复用。
    private func makeFourProviderGateway(
        selectedProvider: AIProviderChoice
    ) -> (LLMGateway, ScriptedLLMProvider, ScriptedLLMProvider, ScriptedLLMProvider, ScriptedLLMProvider) {
        let agy = makeScripted(LLMConstants.providerIdAntigravity, [.failure(.llmUnavailable(LLMTestConstants.offlineAgyReason))])
        let codex = makeScripted(LLMConstants.providerIdCodex, [.success(LLMTestConstants.validSchemaDraftJSON)])
        let local = makeScripted(LLMConstants.providerIdLocal, [.failure(.llmUnavailable(LLMTestConstants.offlineLocalReason))])
        let gemini = makeScripted(LLMConstants.providerIdGemini, [.success(LLMTestConstants.validSchemaDraftJSON)])
        let gateway = LLMGateway(
            preferences: AIProviderPreferences(selectedProvider: selectedProvider),
            antigravityProvider: agy,
            codexProvider: codex,
            localProvider: local,
            geminiProvider: gemini
        )
        return (gateway, agy, codex, local, gemini)
    }

    /// 按通道标识与结果队列快速构造脚本化提供者桩实例。
    private func makeScripted(
        _ id: String,
        _ outcomes: [Result<String, SmartDesktopError>]
    ) -> ScriptedLLMProvider {
        ScriptedLLMProvider(id: id, displayName: id, outcomes: outcomes)
    }

    /// 捕获当前桌面全部已锁定组件的网格位置与版本号快照。
    private func captureLockedSnapshots(in service: DesktopStateService) -> [String: (GridRect, Int)] {
        Dictionary(
            uniqueKeysWithValues: service.currentSnapshot().widgets
                .filter(\.locked)
                .map { ($0.id, ($0.grid, $0.version)) }
        )
    }

    /// 断言先前捕获的全部已锁定组件在重排或新增后坐标、锁态与版本均纹丝不动。
    private func assertLockedSnapshotsUnchanged(
        _ expected: [String: (GridRect, Int)],
        in service: DesktopStateService
    ) throws {
        for (id, original) in expected {
            let current = try #require(service.widget(id: id))
            #expect(current.grid == original.0)
            #expect(current.locked)
            #expect(current.version == original.1)
        }
    }

    /// 构造使用内存 SQLite 与确定性 UTC 时区的权威桌面状态服务测试实例。
    private func makeStateService() throws -> DesktopStateService {
        let db = try SQLiteDatabase.inMemory()
        let tz = try #require(TimeZone(identifier: LLMTestConstants.utcTimeZoneIdentifier))
        return try DesktopStateService(database: db, timeZoneProvider: { tz })
    }

    /// 构造以单个预设提供者为固定单选通道的网关测试实例。
    private func makeCLIOnlyGateway(primary: ScriptedLLMProvider) -> LLMGateway {
        let unused = ScriptedLLMProvider(
            id: LLMTestConstants.unusedProviderId,
            displayName: LLMTestConstants.unusedProviderName,
            outcomes: []
        )
        return LLMGateway(
            preferences: AIProviderPreferences(selectedProvider: .antigravity),
            antigravityProvider: primary,
            codexProvider: unused,
            localProvider: unused,
            geminiProvider: unused
        )
    }

    /// 构造用于网关路由隔离验证的最小推理请求。
    private func makeSimpleRequest() -> LLMRequest {
        LLMRequest(
            taskKind: .widgetSchemaGen,
            systemPrompt: LLMTestConstants.sampleSystemPrompt,
            userPrompt: LLMTestConstants.sampleUserPrompt
        )
    }

    /// 检测网格矩形集合中是否存在任意一对面积重叠的矩形。
    private func hasOverlappingRects(_ rects: [GridRect]) -> Bool {
        for i in 0 ..< rects.count {
            for j in (i + 1) ..< rects.count {
                let a = rects[i]
                let b = rects[j]
                if a.x < b.x + b.w, a.x + a.w > b.x, a.y < b.y + b.h, a.y + a.h > b.y {
                    return true
                }
            }
        }
        return false
    }
}
