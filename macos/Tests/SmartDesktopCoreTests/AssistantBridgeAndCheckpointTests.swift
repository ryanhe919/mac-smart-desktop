// 验证对话助手跨端模型严格保留必填可空键及 DesktopStateService 磁盘与内存模式的原子检查点恢复。
import Foundation
import SmartDesktopCore
import Testing

/// 覆盖对话助手 Bridge 模型编解码契约、枚举完整性与双存储检查点原子回滚的测试套件。
@MainActor
struct AssistantBridgeAndCheckpointTests {
    /// 验证三十个 RPC 方法、九个事件主题与十七个对话工具及枚举总数与契约完全一致。
    @Test
    func assistantProtocolEnumsMatchSharedContractCounts() throws {
        #expect(BridgeMethod.allCases.count == CoreTestConstants.expectedRPCMethodCount)
        #expect(BridgeMethod.canvasEnterHUD.rawValue == "canvas.enterHUD")
        #expect(BridgeMethod.canvasClearPlannerStatus.rawValue == "canvas.clearPlannerStatus")
        #expect(BridgeEventTopic.allCases.count == CoreTestConstants.expectedEventTopicCount)
        #expect(AssistantToolName.allCases.count == CoreTestConstants.expectedAssistantToolCount)
        #expect(AssistantProgressPhase.allCases.count == CoreTestConstants.expectedAssistantPhaseCount)
        #expect(AssistantToolCallStatus.allCases.count == CoreTestConstants.expectedAssistantStatusCount)
        #expect(AssistantLockedOperation.allCases.count == CoreTestConstants.expectedLockedOperationCount)
        #expect(BridgeMethod.assistantSendMessage.rawValue == "assistant.sendMessage")
        #expect(BridgeMethod.assistantUndoTurn.rawValue == "assistant.undoTurn")
        #expect(BridgeMethod.assistantResetSession.rawValue == "assistant.resetSession")
        #expect(BridgeEventTopic.assistantProgress.rawValue == "assistant.progress")
        #expect(AssistantProgressPhase.thinkingDelta.rawValue == "thinking_delta")
        #expect(AssistantToolName.saveUserPreference.rawValue == "save_user_preference")
        #expect(AssistantToolName.editRustPluginWidget.rawValue == CoreTestConstants.assistantEditRustPluginToolRawValue)
        let encodedEditTool = try JSONEncoder().encode(AssistantToolName.editRustPluginWidget)
        #expect(String(data: encodedEditTool, encoding: .utf8) == "\"\(CoreTestConstants.assistantEditRustPluginToolRawValue)\"")
        #expect(try JSONDecoder().decode(AssistantToolName.self, from: encodedEditTool) == .editRustPluginWidget)
        #expect(DOMVisualIssueKind.sandboxRuntimeError.rawValue == "sandbox_runtime_error")
    }

    /// 验证 AssistantProgressPayload 编解码往返且空值键显式序列化为 JSON null。
    @Test
    func assistantProgressPayloadPreservesRequiredNullKeys() throws {
        let nilPayload = AssistantProgressPayload(
            sessionId: CoreTestConstants.assistantSessionId,
            turnId: CoreTestConstants.assistantTurnId,
            phase: .thinking,
            stepIndex: CoreTestConstants.assistantStepIndexZero,
            message: CoreTestConstants.assistantProgressText
        )
        let nilData = try JSONEncoder().encode(nilPayload)
        let nilJSON = try JSONDecoder().decode(JSONObject.self, from: nilData)
        #expect(nilJSON["tool"] == .null)
        #expect(nilJSON["callId"] == .null)
        #expect(nilJSON["errorCode"] == .null)
        #expect(try JSONDecoder().decode(AssistantProgressPayload.self, from: nilData) == nilPayload)

        let richPayload = AssistantProgressPayload(
            sessionId: CoreTestConstants.assistantSessionId,
            turnId: CoreTestConstants.assistantTurnId,
            phase: .toolError,
            stepIndex: CoreTestConstants.assistantStepIndexTwo,
            tool: .archiveWidgets,
            callId: CoreTestConstants.assistantCallId,
            message: CoreTestConstants.assistantProgressText,
            errorCode: .widgetLocked
        )
        let richData = try JSONEncoder().encode(richPayload)
        #expect(try JSONDecoder().decode(AssistantProgressPayload.self, from: richData) == richPayload)

        let emptyThinking = AssistantProgressPayload(
            sessionId: CoreTestConstants.assistantSessionId,
            turnId: CoreTestConstants.assistantTurnId,
            phase: .thinkingDelta,
            stepIndex: CoreTestConstants.assistantStepIndexZero,
            message: CoreTestConstants.assistantProgressText,
            thinking: ""
        )
        #expect(emptyThinking.thinking == nil)
        let emptyThinkingJSON = try JSONDecoder().decode(JSONObject.self, from: JSONEncoder().encode(emptyThinking))
        #expect(emptyThinkingJSON["thinking"] == nil)

        let overlongThinking = String(repeating: "思", count: CoreTestConstants.assistantThinkingOverMaxCount)
        let thinkingPayload = AssistantProgressPayload(
            sessionId: CoreTestConstants.assistantSessionId,
            turnId: CoreTestConstants.assistantTurnId,
            phase: .thinkingDelta,
            stepIndex: CoreTestConstants.assistantStepIndexTwo,
            message: CoreTestConstants.assistantProgressText,
            thinking: overlongThinking
        )
        let decodedThinking = try JSONDecoder().decode(
            AssistantProgressPayload.self,
            from: JSONEncoder().encode(thinkingPayload)
        )
        #expect(decodedThinking.phase == .thinkingDelta)
        #expect(decodedThinking.thinking?.count == CoreConstants.assistantMaxThinkingLength)
    }

    /// 验证 AssistantExecutionStep 与 AssistantSendMessageResult.steps 正常往返编解码与空数组省略。
    @Test
    func assistantExecutionStepAndResultStepsRoundTripCorrectly() throws {
        let store = try makeMemoryStore()
        let snapshot = store.currentSnapshot()
        let summary = AssistantToolCallSummary(
            callId: CoreTestConstants.assistantCallId,
            tool: .designWidget,
            status: .completed,
            summary: CoreTestConstants.assistantToolSummaryText,
            affectedWidgetIds: [CoreTestConstants.expectedProjectPodsId]
        )
        let normalStep = AssistantExecutionStep(
            stepIndex: CoreTestConstants.assistantStepIndexTwo,
            title: CoreTestConstants.assistantStepTitleSample,
            thinking: CoreTestConstants.assistantThinkingSample,
            status: .completed,
            durationMs: CoreTestConstants.assistantStepDurationSampleMs,
            toolCalls: [summary],
            logs: [CoreTestConstants.assistantStepLogSample]
        )
        let normalResult = AssistantSendMessageResult(
            sessionId: CoreTestConstants.assistantSessionId,
            turnId: CoreTestConstants.assistantTurnId,
            reply: CoreTestConstants.assistantReplyText,
            toolCalls: [summary],
            canUndo: true,
            visualScore: CoreTestConstants.assistantVisualScore,
            pendingConfirmation: nil,
            steps: [normalStep],
            snapshot: snapshot
        )
        let normalData = try JSONEncoder().encode(normalResult)
        let decodedNormal = try JSONDecoder().decode(AssistantSendMessageResult.self, from: normalData)
        #expect(decodedNormal.steps == [normalStep])

        let emptyStepsResult = AssistantSendMessageResult(
            sessionId: CoreTestConstants.assistantSessionId,
            turnId: CoreTestConstants.assistantTurnId,
            reply: CoreTestConstants.assistantReplyText,
            toolCalls: [],
            canUndo: false,
            visualScore: nil,
            pendingConfirmation: nil,
            steps: [],
            snapshot: snapshot
        )
        let emptyStepsJSON = try JSONDecoder().decode(JSONObject.self, from: JSONEncoder().encode(emptyStepsResult))
        #expect(emptyStepsJSON["steps"] == nil)
    }

    /// 验证 AssistantExecutionStep 与 AssistantSendMessageResult.steps 对越界字段执行安全边界钳制。
    @Test
    func assistantExecutionStepAndResultStepsClampBoundaryValues() throws {
        let store = try makeMemoryStore()
        let snapshot = store.currentSnapshot()
        let overflowLogs = [""] + (0 ..< CoreTestConstants.assistantStepOverflowLogsCount).map {
            "\(CoreTestConstants.assistantStepLogSample)-\($0)"
        }
        let clampedStep = AssistantExecutionStep(
            stepIndex: CoreTestConstants.assistantStepOverMaxIndex,
            title: "",
            thinking: String(repeating: "想", count: CoreTestConstants.assistantThinkingOverMaxCount),
            status: .failed,
            durationMs: CoreTestConstants.assistantStepOverMaxDurationMs,
            toolCalls: [],
            logs: overflowLogs
        )
        #expect(clampedStep.stepIndex == CoreConstants.assistantMaxStepIndex)
        #expect(clampedStep.title == nil)
        #expect(clampedStep.thinking?.count == CoreConstants.assistantMaxThinkingLength)
        #expect(clampedStep.durationMs == CoreConstants.assistantMaxStepDurationMs)
        #expect(clampedStep.logs?.count == CoreConstants.assistantMaxStepLogs)

        let negativeDurationStep = AssistantExecutionStep(
            stepIndex: -3,
            status: .skippedLocked,
            durationMs: CoreTestConstants.assistantStepNegativeDurationMs,
            logs: ["", ""]
        )
        #expect(negativeDurationStep.stepIndex == 0)
        #expect(negativeDurationStep.durationMs == 0)
        #expect(negativeDurationStep.logs == nil)

        let overflowSteps = (0 ..< CoreTestConstants.assistantResultOverflowStepsCount).map { idx in
            AssistantExecutionStep(stepIndex: idx, status: .completed)
        }
        let clampedResult = AssistantSendMessageResult(
            sessionId: CoreTestConstants.assistantSessionId,
            turnId: CoreTestConstants.assistantTurnId,
            reply: CoreTestConstants.assistantReplyText,
            toolCalls: [],
            canUndo: false,
            visualScore: nil,
            pendingConfirmation: nil,
            steps: overflowSteps,
            snapshot: snapshot
        )
        #expect(clampedResult.steps?.count == CoreConstants.assistantMaxSteps)
    }

    /// 验证 AssistantSendMessageResult 在 suggestions 为空或缺失时省略该键并在非空时完整往返编解码。
    @Test
    func assistantSendMessageResultPreservesNullKeysAndSuggestionsCompatibility() throws {
        let store = try makeMemoryStore()
        let snapshot = store.currentSnapshot()
        let minimal = AssistantSendMessageResult(
            sessionId: CoreTestConstants.assistantSessionId,
            turnId: CoreTestConstants.assistantTurnId,
            reply: CoreTestConstants.assistantReplyText,
            toolCalls: [],
            canUndo: false,
            visualScore: nil,
            pendingConfirmation: nil,
            suggestions: nil,
            snapshot: snapshot
        )
        let minimalData = try JSONEncoder().encode(minimal)
        let minimalJSON = try JSONDecoder().decode(JSONObject.self, from: minimalData)
        #expect(minimalJSON["visualScore"] == .null)
        #expect(minimalJSON["pendingConfirmation"] == .null)
        #expect(minimalJSON["suggestions"] == nil)
        #expect(try JSONDecoder().decode(AssistantSendMessageResult.self, from: minimalData) == minimal)

        let emptySuggestions = AssistantSendMessageResult(
            sessionId: CoreTestConstants.assistantSessionId,
            turnId: CoreTestConstants.assistantTurnId,
            reply: CoreTestConstants.assistantReplyText,
            toolCalls: [],
            canUndo: false,
            visualScore: nil,
            pendingConfirmation: nil,
            suggestions: [],
            snapshot: snapshot
        )
        #expect(emptySuggestions.suggestions == nil)
        let emptyData = try JSONEncoder().encode(emptySuggestions)
        let emptyJSON = try JSONDecoder().decode(JSONObject.self, from: emptyData)
        #expect(emptyJSON["suggestions"] == nil)

        let rich = makeRichSendMessageResult(snapshot: snapshot)
        let richData = try JSONEncoder().encode(rich)
        let richJSON = try JSONDecoder().decode(JSONObject.self, from: richData)
        #expect(richJSON["suggestions"] != nil)
        let decodedRich = try JSONDecoder().decode(AssistantSendMessageResult.self, from: richData)
        #expect(decodedRich == rich)
        #expect(decodedRich.suggestions?.count == 2)
    }

    /// 验证对话助手三条 RPC 参数、撤销结果与重置结果模型无损编解码往返。
    @Test
    func assistantRPCParamsUndoAndResetModelsRoundTrip() throws {
        let store = try makeMemoryStore()
        let sendParams = AssistantSendMessageParams(
            sessionId: CoreTestConstants.assistantSessionId,
            message: CoreTestConstants.assistantMessageText,
            focusedWidgetId: CoreTestConstants.expectedQuickNoteId,
            confirmLockedIds: [CoreTestConstants.expectedProjectPodsId]
        )
        let sendData = try JSONEncoder().encode(sendParams)
        #expect(try JSONDecoder().decode(AssistantSendMessageParams.self, from: sendData) == sendParams)

        let undoParams = AssistantUndoTurnParams(
            sessionId: CoreTestConstants.assistantSessionId,
            turnId: CoreTestConstants.assistantTurnId
        )
        let undoData = try JSONEncoder().encode(undoParams)
        #expect(try JSONDecoder().decode(AssistantUndoTurnParams.self, from: undoData) == undoParams)

        let undoResult = AssistantUndoTurnResult(
            sessionId: CoreTestConstants.assistantSessionId,
            undoneTurnId: CoreTestConstants.assistantTurnId,
            reply: CoreTestConstants.assistantUndoReplyText,
            canUndo: false,
            snapshot: store.currentSnapshot()
        )
        let undoResultData = try JSONEncoder().encode(undoResult)
        #expect(try JSONDecoder().decode(AssistantUndoTurnResult.self, from: undoResultData) == undoResult)

        let resetParams = AssistantResetSessionParams(sessionId: CoreTestConstants.assistantSessionId)
        let resetResult = AssistantResetSessionResult(sessionId: CoreTestConstants.assistantSessionId)
        let resetParamsData = try JSONEncoder().encode(resetParams)
        let resetResultData = try JSONEncoder().encode(resetResult)
        #expect(try JSONDecoder().decode(AssistantResetSessionParams.self, from: resetParamsData) == resetParams)
        #expect(try JSONDecoder().decode(AssistantResetSessionResult.self, from: resetResultData) == resetResult)
        #expect(resetResult.cleared == true)
    }

    /// 验证 DesktopStateService.restoreCheckpoint 在磁盘 SQLite 中原子恢复已归档与删除项并清除新组件。
    @Test
    func desktopStateServiceRestoreCheckpointRollsBackSQLiteAtomically() throws {
        let dir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let dbURL = dir.appendingPathComponent(CoreTestConstants.checkpointDBFileName)
        let timeZone = try #require(TimeZone(identifier: CoreTestConstants.testTimeZoneIdentifier))
        let clock = AutoPlanTestClock(initialMs: CoreTestConstants.initialClockMs)

        let checkpoint = try mutateAndRestoreSQLiteCheckpoint(dbURL: dbURL, clock: clock, timeZone: timeZone)
        let reopenedDB = try SQLiteDatabase(url: dbURL)
        let reopened = try DesktopStateService(database: reopenedDB, clock: clock, timeZoneProvider: { timeZone })
        let persisted = reopened.currentSnapshot()

        #expect(Set(persisted.widgets.map(\.id)) == Set(checkpoint.activeWidgets.map(\.id)))
        #expect(persisted.archivedWidgets.isEmpty)
        #expect(reopened.widget(id: CoreTestConstants.checkpointNewWidgetId) == nil)
        #expect(reopened.widget(id: M1SeedConstants.devPortsId)?.status == .active)
        #expect(reopened.widget(id: M1SeedConstants.inboxDockId)?.status == .active)
    }

    /// 验证内存 SQLite 模式下 DesktopStateService.restoreCheckpoint 原子还原变更前活跃与历史组件并更新时间戳。
    @Test
    func inMemoryDesktopStateServiceRestoreCheckpointRevertsArchiveDeleteAndInsert() throws {
        let store = try makeMemoryStore()
        let before = store.currentSnapshot()
        let checkpoint = DesktopCheckpoint(
            activeWidgets: before.widgets,
            archivedWidgets: before.archivedWidgets,
            capturedAtMs: CoreTestConstants.initialClockMs
        )
        _ = try store.archiveWidget(widgetId: M1SeedConstants.projectPodsId)
        _ = try store.deleteWidget(widgetId: M1SeedConstants.quickNoteId)
        let created = makePostCheckpointWidget(timestampMs: CoreTestConstants.advancedClockMs)
        _ = try store.upsertGeneratedWidget(created, isNew: true)
        #expect(store.widget(id: CoreTestConstants.checkpointNewWidgetId) != nil)

        let restored = try store.restoreCheckpoint(
            checkpoint,
            updatedAtMs: CoreTestConstants.checkpointUpdatedAtMs
        )
        #expect(restored.widgets == checkpoint.activeWidgets)
        #expect(restored.archivedWidgets == checkpoint.archivedWidgets)
        #expect(restored.generatedAt == CoreTestConstants.checkpointUpdatedAtMs)
        #expect(store.widget(id: CoreTestConstants.checkpointNewWidgetId) == nil)
    }

    /// 在磁盘 SQLite 服务上执行归档、删除、新建再调用检查点恢复并返回原始检查点快照。
    private func mutateAndRestoreSQLiteCheckpoint(
        dbURL: URL,
        clock: any ClockProtocol,
        timeZone: TimeZone
    ) throws -> DesktopCheckpoint {
        let database = try SQLiteDatabase(url: dbURL)
        let service = try DesktopStateService(database: database, clock: clock, timeZoneProvider: { timeZone })
        let initial = service.currentSnapshot()
        let checkpoint = DesktopCheckpoint(
            activeWidgets: initial.widgets,
            archivedWidgets: initial.archivedWidgets,
            capturedAtMs: CoreTestConstants.initialClockMs
        )
        _ = try service.archiveWidget(widgetId: M1SeedConstants.devPortsId)
        _ = try service.deleteWidget(widgetId: M1SeedConstants.inboxDockId)
        let added = makePostCheckpointWidget(timestampMs: CoreTestConstants.advancedClockMs)
        _ = try service.upsertGeneratedWidget(added, isNew: true)
        #expect(service.widget(id: CoreTestConstants.checkpointNewWidgetId) != nil)

        let restored = try service.restoreCheckpoint(
            checkpoint,
            updatedAtMs: CoreTestConstants.checkpointUpdatedAtMs
        )
        #expect(restored.widgets == checkpoint.activeWidgets)
        #expect(restored.archivedWidgets == checkpoint.archivedWidgets)
        #expect(restored.generatedAt == CoreTestConstants.checkpointUpdatedAtMs)
        return checkpoint
    }

    /// 构造包含工具摘要、视觉分与涉锁二次确认对象的完整对话响应测试样本。
    private func makeRichSendMessageResult(snapshot: StateSnapshot) -> AssistantSendMessageResult {
        let summary = AssistantToolCallSummary(
            callId: CoreTestConstants.assistantCallId,
            tool: .archiveWidgets,
            status: .skippedLocked,
            summary: CoreTestConstants.assistantToolSummaryText,
            affectedWidgetIds: [CoreTestConstants.expectedProjectPodsId]
        )
        let confirmation = AssistantLockedConfirmation(
            operation: .archive,
            widgetIds: [CoreTestConstants.expectedProjectPodsId],
            widgetTitles: ["活跃项目"],
            promptText: CoreTestConstants.assistantConfirmPromptText
        )
        let suggestions = [
            AssistantSuggestedAction(
                label: CoreTestConstants.suggestionFirstLabel,
                prompt: CoreTestConstants.suggestionFirstPrompt
            ),
            AssistantSuggestedAction(
                label: CoreTestConstants.suggestionSecondLabel,
                prompt: CoreTestConstants.suggestionSecondPrompt
            ),
        ]
        return AssistantSendMessageResult(
            sessionId: CoreTestConstants.assistantSessionId,
            turnId: CoreTestConstants.assistantTurnId,
            reply: CoreTestConstants.assistantReplyText,
            toolCalls: [summary],
            canUndo: true,
            visualScore: CoreTestConstants.assistantVisualScore,
            pendingConfirmation: confirmation,
            suggestions: suggestions,
            snapshot: snapshot
        )
    }

    /// 构造检查点之后新建用于验证回滚清除的临时小组件实例。
    private func makePostCheckpointWidget(timestampMs: Int64) -> WidgetInstance {
        WidgetInstance(
            id: CoreTestConstants.checkpointNewWidgetId,
            title: CoreTestConstants.checkpointNewWidgetTitle,
            source: .userPrompt,
            status: .active,
            locked: false,
            sizeHint: .small,
            grid: GridRect(x: 4, y: 0, w: 2, h: 2),
            priorityScore: 0.9,
            userPrompt: CoreTestConstants.assistantMessageText,
            capabilities: WidgetCapabilities(subscriptions: [], actions: [], storage: true),
            state: [:],
            version: 1,
            createdAt: timestampMs,
            updatedAt: timestampMs,
            lastInteractedAt: timestampMs,
            payload: .schema(
                .quickNote(QuickNoteConfig(placeholder: "tmp", monospace: false, copyable: true))
            )
        )
    }

    /// 构造带固定时钟的内存 SQLite 状态服务夹具。
    private func makeMemoryStore() throws -> DesktopStateService {
        let clock = AutoPlanTestClock(initialMs: CoreTestConstants.initialClockMs)
        let timeZone = try #require(TimeZone(identifier: CoreTestConstants.testTimeZoneIdentifier))
        return try DesktopStateService(
            database: SQLiteDatabase.inMemory(),
            clock: clock,
            timeZoneProvider: { timeZone }
        )
    }

    /// 创建用于磁盘 SQLite 检查点回滚测试的独立临时目录。
    private func makeTempDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(CoreTestConstants.checkpointDirPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
}
