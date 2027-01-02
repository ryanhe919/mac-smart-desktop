// 验证 SEC-H4/H5/M5/M6/L3 的 Rust 与沙箱审计、美化复锁、Gemini 路径守卫、超长流式脱敏与本地端点安全。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopLLM

/// 提供可手动推进毫秒时间戳以触发流式思考节流窗口的确定性时钟测试桩。
private final class MutableSecurityTestClock: ClockProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var currentMs: Int64

    /// 使用起始毫秒时间戳初始化可变时钟桩。
    init(startMs: Int64) {
        currentMs = startMs
    }

    /// 向前推进指定毫秒数。
    func advance(byMs delta: Int64) {
        lock.withLock { currentMs += delta }
    }

    /// 返回当前模拟毫秒时间戳对应的 Date 实例。
    func now() -> Date {
        Date(timeIntervalSince1970: Double(nowTimestampMs()) / 1_000.0)
    }

    /// 返回当前模拟 Unix 毫秒时间戳。
    func nowTimestampMs() -> Int64 {
        lock.withLock { currentMs }
    }
}

/// 断言网络传输在非法模型或非回环端点校验失败时绝不发起任何外部请求记录桩。
private final class CountingHTTPTransport: HTTPTransportProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private(set) var sendCount: Int = 0

    /// 记录发送次数并返回成功模拟 JSON 响应。
    func send(_ request: URLRequest) async throws -> HTTPResponsePayload {
        lock.withLock { sendCount += 1 }
        return HTTPResponsePayload(statusCode: 200, data: Data("{\"models\":[]}".utf8))
    }

    /// 线程安全读取累计发起的 HTTP 请求次数。
    func totalRequests() -> Int {
        lock.withLock { sendCount }
    }
}

/// 覆盖阶段一 LLM 安全加固各项高危与中低危防线的回归测试套件。
@Suite
struct Phase1LLMSecurityTests {
    /// 验证 SEC-H4：RustCodeAuditor 拦截宏包含、路径属性、Unicode 转义、危险导入、类型别名、动态写模式、非回环 UDP/URL 与危险命令。
    @Test
    func rustCodeAuditorBlocksAllPhase1BypassVectors() {
        let auditor = RustCodeAuditor()
        let fullPerms = PluginPermissions(
            readSystemMetrics: true,
            networkLocalhost: true,
            spawnSubprocess: true
        )
        let deniedSamples: [(source: String, expectedRule: String)] = [
            (LLMTestConstants.secRustIncludeStrBypass, "forbidden_include_macro"),
            (LLMTestConstants.secRustPathAttrBypass, "forbidden_path_attr"),
            (LLMTestConstants.secRustUnicodeEscapeShBypass, "dangerous_subprocess"),
            (LLMTestConstants.secRustDirectFsWriteImport, "forbidden_dangerous_import"),
            (LLMTestConstants.secRustTypeAliasCommand, "forbidden_type_alias"),
            (LLMTestConstants.secRustOpenOptionsDynamicWrite, "forbidden_open_options_write"),
            (LLMTestConstants.secRustUdpNonLoopbackSendTo, "non_loopback_network"),
            (LLMTestConstants.secRustUserinfoURLBypass, "external_http_url"),
            (LLMTestConstants.secRustDangerousSecurityCmd, "dangerous_subprocess"),
            (LLMTestConstants.secRustDangerousOpenCmd, "dangerous_subprocess"),
        ]
        for sample in deniedSamples {
            let result = auditor.audit(source: sample.source, permissions: fullPerms)
            #expect(!result.passed, "Expected violation \(sample.expectedRule)")
            #expect(
                result.violations.contains { $0.rule == sample.expectedRule },
                "Missing expected rule \(sample.expectedRule); got \(result.violations.map(\.rule))"
            )
        }

        let safeOpen = auditor.audit(
            source: LLMTestConstants.secRustOpenOptionsReadOnlyFalse,
            permissions: PluginPermissions()
        )
        #expect(safeOpen.passed)
    }

    /// 验证 SEC-H5：同轮先解锁再通过 beautify_or_edit_widget 缩放初始锁定组件时被 LockedWidgetGuard 拦截并自动复锁。
    @MainActor
    @Test
    func beautifyOrEditWidgetRelocksBypassedLockedWidgetOnResizeAttempt() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let lockedClock = makeAgentClockWidget(locked: true)
        _ = try store.upsertGeneratedWidget(lockedClock, isNew: true)
        _ = try store.setLocked(widgetId: lockedClock.id, locked: true)
        let originalGrid = try #require(store.widget(id: lockedClock.id)?.grid)
        #expect(store.widget(id: lockedClock.id)?.locked == true)

        let unlockCall = makeAgentToolCallDict(
            callId: "c-unlock",
            tool: .setWidgetLock,
            arguments: ["widgetIds": [lockedClock.id], "locked": false]
        )
        let beautifyCall = makeAgentToolCallDict(
            callId: "c-beautify",
            tool: .beautifyOrEditWidget,
            arguments: [
                "widgetId": lockedClock.id,
                "prompt": "刷新样式并扩大尺寸",
                "targetGrid": ["x": originalGrid.x, "y": originalGrid.y, "w": 4, "h": 3],
            ]
        )
        let step1 = try encodeAgentStepJSON(toolCalls: [unlockCall, beautifyCall], finishAfterTools: true)
        let step2 = try encodeAgentStepJSON(finalReply: "已保留锁定保护，请确认后再调整尺寸。")
        let genPayload = try encodeBeautifySandboxGenerationJSON()
        let (gateway, _) = makeAgentGateway(
            stepOutputs: [.success(step1), .success(step2)],
            generationOutputs: [.success(genPayload)]
        )
        let agent = DesktopAgentService(store: store, gateway: gateway)
        let turn = try await sendAgentTurn(service: agent, message: "美化并放大时钟组件")

        let persisted = try #require(store.widget(id: lockedClock.id))
        #expect(persisted.locked == true)
        #expect(persisted.grid == originalGrid)
        #expect(turn.result.pendingConfirmation?.widgetIds.contains(lockedClock.id) == true)
        #expect(turn.result.toolCalls.contains { $0.tool == .beautifyOrEditWidget && $0.status == .skippedLocked })
    }

    /// 验证 SEC-M5：SandboxCodeAuditor 拦截未声明 pluginCommands、<meta> 标签与 location.href 导航跳转。
    @Test
    func sandboxCodeAuditorBlocksUndeclaredPluginCommandsMetaTagsAndLocationNavigation() {
        let auditor = SandboxCodeAuditor()
        let caps = WidgetCapabilities(subscriptions: [], pluginCommands: ["refresh"], actions: [], storage: false)

        let undeclared = auditor.audit(
            html: LLMTestConstants.secSandboxUndeclaredCommandHTML,
            capabilities: caps,
            auditedAtMs: LLMTestConstants.auditTimestampMs
        )
        #expect(!undeclared.passed)
        #expect(undeclared.violations.contains { $0.rule == "undeclared_plugin_command" })

        let metaResult = auditor.audit(
            html: LLMTestConstants.secSandboxMetaTagHTML,
            capabilities: caps,
            auditedAtMs: LLMTestConstants.auditTimestampMs
        )
        #expect(!metaResult.passed)
        #expect(metaResult.violations.contains { $0.rule == "forbidden_meta" })

        let navResult = auditor.audit(
            html: LLMTestConstants.secSandboxLocationNavHTML,
            capabilities: caps,
            auditedAtMs: LLMTestConstants.auditTimestampMs
        )
        #expect(!navResult.passed)
        #expect(navResult.violations.contains { $0.rule == "forbidden_location_navigation" })
    }

    /// 验证 SEC-M6：GeminiAPIProvider 拒绝含路径穿越与查询串的模型名且发起零次外部 HTTP 请求。
    @Test
    func geminiAPIProviderRejectsPathTraversalModelNamesWithoutSendingHTTP() async {
        let credStore = StaticCoverageCredentialStore(geminiKey: LLMTestConstants.secGeminiTestAPIKey)
        for badModel in LLMTestConstants.secGeminiTraversalModels {
            let transport = CountingHTTPTransport()
            let provider = GeminiAPIProvider(
                credentialStore: credStore,
                fastModel: badModel,
                proModel: badModel,
                transport: transport
            )
            let health = await provider.healthCheck()
            #expect(health.status == .misconfigured)
            #expect(transport.totalRequests() == 0)

            let req = LLMRequest(
                taskKind: .agentStep,
                systemPrompt: "sys",
                userPrompt: "hi",
                preferredModel: badModel
            )
            do {
                _ = try await provider.complete(req)
                Issue.record("Expected llmUnavailable for traversal model \(badModel)")
            } catch let error as SmartDesktopError {
                #expect(error.code == .llmUnavailable)
            } catch {
                Issue.record("Unexpected error type: \(error)")
            }
            #expect(transport.totalRequests() == 0)
        }
    }

    /// 验证 SEC-M6：AgentThinkingStreamCoordinator 对跨分片超 64 字符密文执行续尾吞弃脱敏，流式与终态均零明文泄露。
    @Test
    func thinkingStreamCoordinatorRedactsChunkedSecretLongerThan64Chars() async {
        let clock = MutableSecurityTestClock(startMs: LLMTestConstants.secStreamClockStartMs)
        let emitted = LockedProgressCollector()
        let coordinator = AgentThinkingStreamCoordinator(
            sessionId: "s-sec",
            turnId: "t-sec",
            stepIndex: 0,
            redactor: PrivacyRedactor(),
            clock: clock,
            onProgress: { payload in
                emitted.append(payload)
            }
        )

        coordinator.handle(.thinkingDelta(LLMTestConstants.secLongSecretChunk1))
        clock.advance(byMs: LLMTestConstants.secStreamClockStepMs)
        coordinator.handle(.thinkingDelta(LLMTestConstants.secLongSecretChunk2))
        let result = await coordinator.finishAndCollect()

        let streamedText = emitted.snapshot().compactMap(\.thinking).joined()
        #expect(!streamedText.contains(LLMTestConstants.secLongSecretLeakedNeedle))
        #expect(streamedText.contains("done."))
        let finalThinking = result.thinking ?? ""
        #expect(!finalThinking.contains(LLMTestConstants.secLongSecretLeakedNeedle))
    }

    /// 验证 SEC-L3：LocalLLMProvider 拒绝非回环明文 http:// 端点并允许环回 HTTP 与远程 HTTPS 端点。
    @Test
    func localLLMProviderRejectsNonLoopbackPlainHTTPAndAllowsLoopbackOrHTTPS() throws {
        for badURL in LLMTestConstants.secLocalNonLoopbackHTTPURLs {
            let provider = LocalLLMProvider(protocolKind: .openAICompatible, baseURL: badURL)
            #expect {
                _ = try provider.makeEndpointURL(forModels: false)
            } throws: { error in
                (error as? SmartDesktopError)?.code == .llmUnavailable
            }
        }

        let loopback = LocalLLMProvider(protocolKind: .ollama, baseURL: LLMTestConstants.secLocalLoopbackHTTPURL)
        #expect(try loopback.makeEndpointURL(forModels: false).host == "127.0.0.1")

        let remoteHTTPS = LocalLLMProvider(
            protocolKind: .openAICompatible,
            baseURL: LLMTestConstants.secLocalRemoteHTTPSURL
        )
        #expect(try remoteHTTPS.makeEndpointURL(forModels: false).scheme == "https")
    }

    /// 编码用于 beautify_or_edit_widget 回归测试的合法沙箱组件生成 JSON 载荷。
    private func encodeBeautifySandboxGenerationJSON() throws -> String {
        let payload: [String: Any] = [
            "title": LLMTestConstants.agentClockWidgetTitle,
            "renderMode": "sandbox",
            "sizeHint": "S",
            "capabilities": [
                "subscriptions": ["system.time"],
                "actions": [],
                "storage": false,
            ],
            "sandboxHtml": LLMTestConstants.secBeautifyEditedHTML,
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)
        guard let text = String(data: data, encoding: .utf8) else {
            throw SmartDesktopError.internalError("Failed encoding beautify sandbox JSON")
        }
        return text
    }
}

/// 线程安全收集异步主线程进度回调中的 AssistantProgressPayload 列表。
private final class LockedProgressCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var payloads: [AssistantProgressPayload] = []

    /// 追加单条进度载荷。
    func append(_ payload: AssistantProgressPayload) {
        lock.withLock { payloads.append(payload) }
    }

    /// 返回当前已收集的全部进度载荷快照。
    func snapshot() -> [AssistantProgressPayload] {
        lock.withLock { payloads }
    }
}
