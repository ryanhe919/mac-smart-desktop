// 回归验证 Phase 2 核心层单遍 Bridge 编解码、插件去重、温启动零回写与简报来源识别契约。
import Foundation
import SmartDesktopCore
import Testing

/// 提供可按需推进毫秒时间戳的确定性核心层测试时钟。
private final class Phase2CoreMutableClock: ClockProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var currentMs: Int64

    /// 使用初始 Unix 毫秒时间戳初始化可变确定性时钟。
    init(initialMs: Int64) {
        currentMs = initialMs
    }

    /// 推进内部时钟至指定毫秒时间戳。
    func set(_ timestampMs: Int64) {
        lock.withLock { currentMs = timestampMs }
    }

    /// 返回当前毫秒时间戳对应的 Date 对象。
    func now() -> Date {
        let ms = nowTimestampMs()
        return Date(timeIntervalSince1970: Double(ms) / CoreConstants.millisecondsPerSecond)
    }

    /// 返回当前设置的 Unix 毫秒整数时间戳。
    func nowTimestampMs() -> Int64 {
        lock.withLock { currentMs }
    }
}

/// 覆盖 DF-07 与 DF-11 核心领域数据流与性能加固行为的单元测试套件。
@Suite
struct Phase2CoreDataflowTests {
    /// 验证 BridgeTypedResponse 与 BridgeTypedEvent 的线缆 JSON 与标准封包完全等价。
    @Test
    func typedBridgeEnvelopesMatchWireParityWithStandardEnvelopes() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let decoder = JSONDecoder()

        let resultPayload = CanvasReportLogResult(recorded: true)
        let typedRespData = try encoder.encode(
            BridgeTypedResponse(id: CoreTestConstants.phase2ReqId, result: resultPayload)
        )
        let legacyRespData = try encoder.encode(
            BridgeResponse.success(id: CoreTestConstants.phase2ReqId, payload: resultPayload)
        )
        #expect(typedRespData == legacyRespData)
        #expect(try decoder.decode(BridgeResponse.self, from: typedRespData) == decoder.decode(BridgeResponse.self, from: legacyRespData))

        let eventPayload = CanvasCommandPayload(command: .enterEditMode)
        let typedEventData = try encoder.encode(
            BridgeTypedEvent(
                topic: .canvasCommand,
                payload: eventPayload,
                ts: CoreTestConstants.phase2EventTsMs
            )
        )
        let legacyEventData = try encoder.encode(
            BridgeEvent.make(
                topic: .canvasCommand,
                payload: eventPayload,
                ts: CoreTestConstants.phase2EventTsMs
            )
        )
        #expect(typedEventData == legacyEventData)
        #expect(try decoder.decode(BridgeEvent.self, from: typedEventData) == decoder.decode(BridgeEvent.self, from: legacyEventData))
    }

    /// 验证 BridgeRequestHeader 严格校验协议头合法性及 BridgeTypedRequest 单遍解码强类型入参。
    @Test
    func requestHeaderValidationAndTypedRequestSinglePassDecode() throws {
        let decoder = JSONDecoder()
        let validRaw = """
        {"kind":"request","id":"\(CoreTestConstants.phase2ReqId)","method":"canvas.updateHitRegions","params":{"regions":[{"id":"\(CoreTestConstants.phase2HitRegionId)","x":\(CoreTestConstants.phase2HitRegionX),"y":\(CoreTestConstants.phase2HitRegionY),"width":\(CoreTestConstants.phase2HitRegionWidth),"height":\(CoreTestConstants.phase2HitRegionHeight)}],"isDragging":true}}
        """
        let validData = Data(validRaw.utf8)

        let header = try decoder.decode(BridgeRequestHeader.self, from: validData)
        #expect(header.kind == CoreConstants.bridgeEnvelopeRequestKind)
        #expect(header.id == CoreTestConstants.phase2ReqId)
        #expect(header.method == BridgeMethod.canvasUpdateHitRegions.rawValue)

        let typedRequest = try decoder.decode(
            BridgeTypedRequest<CanvasUpdateHitRegionsParams>.self,
            from: validData
        )
        #expect(typedRequest.id == CoreTestConstants.phase2ReqId)
        #expect(typedRequest.params.isDragging)
        #expect(typedRequest.params.regions.count == 1)
        #expect(typedRequest.params.regions[0].id == CoreTestConstants.phase2HitRegionId)
        #expect(typedRequest.params.regions[0].width == CoreTestConstants.phase2HitRegionWidth)

        let overlongId = String(
            repeating: CoreTestConstants.overlongIdCharacter,
            count: CoreConstants.maxRequestIdLength + 1
        )
        let invalidHeaders = [
            #"{"kind":"\#(CoreTestConstants.phase2InvalidHeaderKind)","id":"\#(CoreTestConstants.phase2ReqId)","method":"canvas.ready"}"#,
            #"{"kind":"request","id":"","method":"canvas.ready"}"#,
            #"{"kind":"request","id":"\#(overlongId)","method":"canvas.ready"}"#,
            #"{"kind":"request","id":"\#(CoreTestConstants.phase2ReqId)","method":"\#(CoreTestConstants.phase2InvalidHeaderMethod)"}"#,
        ]
        for raw in invalidHeaders {
            #expect(throws: DecodingError.self) {
                _ = try decoder.decode(BridgeRequestHeader.self, from: Data(raw.utf8))
            }
        }
    }

    /// 验证 updatePluginStateIfChanged 在真实变更时返回载荷且在重复等价写入时返回 nil 跳过冗余刷新。
    @Test
    @MainActor
    func updatePluginStateIfChangedReturnsPayloadOnlyOnActualMutation() throws {
        let clock = Phase2CoreMutableClock(initialMs: CoreTestConstants.phase2InitialPrefsTimestampMs)
        let service = try DesktopStateService(database: SQLiteDatabase.inMemory(), clock: clock)
        let plugin = makeSamplePlugin(enabled: false)
        let toolchain = makeSampleToolchain(available: true)

        clock.set(CoreTestConstants.phase2InitialPrefsTimestampMs + CoreTestConstants.phase2PluginClockStepMs)
        let first = service.updatePluginStateIfChanged(plugins: [plugin], rustToolchain: toolchain)
        #expect(first != nil)
        let firstGeneratedAt = service.currentSnapshot().generatedAt
        #expect(firstGeneratedAt == CoreTestConstants.phase2InitialPrefsTimestampMs + CoreTestConstants.phase2PluginClockStepMs)

        clock.set(firstGeneratedAt + CoreTestConstants.phase2PluginClockStepMs)
        let duplicate = service.updatePluginStateIfChanged(plugins: [plugin], rustToolchain: toolchain)
        #expect(duplicate == nil)
        #expect(service.currentSnapshot().generatedAt == firstGeneratedAt)

        let enabledPlugin = makeSamplePlugin(enabled: true)
        let mutated = service.updatePluginStateIfChanged(plugins: [enabledPlugin], rustToolchain: toolchain)
        #expect(mutated?.plugins.first?.enabled == true)
        #expect(service.currentSnapshot().generatedAt == firstGeneratedAt + CoreTestConstants.phase2PluginClockStepMs)

        let unavailableToolchain = makeSampleToolchain(available: false)
        let toolchainMutated = service.updatePluginStateIfChanged(
            plugins: [enabledPlugin],
            rustToolchain: unavailableToolchain
        )
        #expect(toolchainMutated?.rustToolchain.available == false)
    }

    /// 验证 DesktopStateService 温启动读取已有偏好时不回写 user_preferences 行，仅冷启动时落盘默认偏好。
    @Test
    @MainActor
    func desktopStateServiceWarmStartDoesNotRewritePersistedPreferences() throws {
        let database = try SQLiteDatabase.inMemory()
        let prefsRepo = PreferencesRepository(database: database)
        let customPrefs = UserPreferences(
            workspaceRoots: [CoreTestConstants.phase2CustomWorkspaceRoot],
            hasCompletedOnboarding: true
        )
        try prefsRepo.save(customPrefs, updatedAt: CoreTestConstants.phase2InitialPrefsTimestampMs)

        let warmClock = Phase2CoreMutableClock(initialMs: CoreTestConstants.phase2WarmStartTimestampMs)
        let warmService = try DesktopStateService(database: database, clock: warmClock)
        #expect(warmService.currentPreferences() == customPrefs)

        let persistedTimestamps = try database.query(
            CoreTestConstants.phase2SelectPrefsUpdatedAtSQL,
            bindings: [.text(CoreConstants.preferencesRecordKey)]
        ) { row in
            row.requiredInt64(at: 0)
        }
        #expect(persistedTimestamps == [CoreTestConstants.phase2InitialPrefsTimestampMs])

        let coldDatabase = try SQLiteDatabase.inMemory()
        _ = try DesktopStateService(database: coldDatabase, clock: warmClock)
        let coldTimestamps = try coldDatabase.query(
            CoreTestConstants.phase2SelectPrefsUpdatedAtSQL,
            bindings: [.text(CoreConstants.preferencesRecordKey)]
        ) { row in
            row.requiredInt64(at: 0)
        }
        #expect(coldTimestamps == [CoreTestConstants.phase2WarmStartTimestampMs])
    }

    /// 验证 ActivityRepository 按持久化模型标识准确还原规则引擎、本地模型与各类云端模型来源模式。
    @Test
    func activityRepositoryMapsPersistedModelUsedToExpectedSourceMode() throws {
        let database = try SQLiteDatabase.inMemory()
        let repo = ActivityRepository(database: database)
        let cases: [(model: String, expected: ContextSourceMode)] = [
            (CoreConstants.contextBriefRuleModelId, .rule),
            (CoreTestConstants.phase2LocalModelQwen, .localLLM),
            (CoreTestConstants.phase2CloudModelGemini, .cloudLLM),
            (CoreTestConstants.phase2CloudModelClaude, .cloudLLM),
            (CoreTestConstants.phase2CloudModelGPT, .cloudLLM),
            (CoreTestConstants.phase2CloudModelCodex, .cloudLLM),
        ]

        for (index, item) in cases.enumerated() {
            let timestampMs = CoreTestConstants.phase2BriefBaseTsMs
                + Int64(index) * CoreTestConstants.phase2BriefTsStepMs
            let brief = ContextBriefData(
                summary: CoreTestConstants.phase2BriefSummary,
                workstreams: [],
                sourceMode: .rule,
                generatedAt: timestampMs
            )
            try repo.saveContextSnapshot(brief, modelUsed: item.model)
            let latest = try repo.fetchLatestContextSnapshot()
            let fetched = try #require(latest)
            #expect(fetched.sourceMode == item.expected)
        }
    }

    /// 构造用于插件状态去重断言的示例 RustPluginSummary。
    private func makeSamplePlugin(enabled: Bool) -> RustPluginSummary {
        RustPluginSummary(
            id: CoreTestConstants.phase2PluginId,
            name: CoreTestConstants.phase2PluginName,
            description: CoreTestConstants.phase2PluginDesc,
            version: CoreConstants.pluginDefaultVersion,
            buildKind: .rustcSingle,
            source: .aiGenerated,
            topics: [CoreTestConstants.phase2PluginTopic],
            permissions: PluginPermissions(readSystemMetrics: true),
            intervalMs: CoreConstants.pluginDefaultIntervalMs,
            approvalState: .approved,
            enabled: enabled,
            status: enabled ? .running : .stopped,
            sourceHash: CoreTestConstants.phase2PluginHash,
            sourcePreview: "fn main() {}",
            lastError: nil,
            lastSignalAt: nil,
            createdAt: CoreTestConstants.phase2InitialPrefsTimestampMs,
            updatedAt: CoreTestConstants.phase2InitialPrefsTimestampMs
        )
    }

    /// 构造用于插件状态去重断言的示例 RustToolchainStatus。
    private func makeSampleToolchain(available: Bool) -> RustToolchainStatus {
        RustToolchainStatus(
            available: available,
            rustcPath: available ? CoreTestConstants.phase2RustcPath : nil,
            rustcVersion: available ? CoreTestConstants.phase2RustcVersion : nil,
            cargoPath: nil,
            cargoVersion: nil,
            installHint: CoreConstants.rustupInstallHint,
            checkedAt: CoreTestConstants.phase2InitialPrefsTimestampMs
        )
    }
}
