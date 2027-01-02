// 验证 BridgeRouter 对受控安全动作、状态持久化与组件归档恢复删除全链路的端到端路由。
import Foundation
import SmartDesktopActions
import SmartDesktopApp
import SmartDesktopCore
import Testing

/// 在内存中捕获 BridgeRouter 发出全部 JSON 响应与事件的测试出口。
@MainActor
private final class LifecycleBridgeSink: BridgeMessageSink {
    private(set) var rawMessages: [String] = []

    /// 记录路由器投递的单条 JSON 字符串封包。
    func sendBridgeJSON(_ json: String) {
        rawMessages.append(json)
    }

    /// 将最新收到的封包解码为 BridgeResponse 以便断言。
    func decodeLastResponse() throws -> BridgeResponse {
        let last = try #require(rawMessages.last)
        return try JSONDecoder().decode(BridgeResponse.self, from: Data(last.utf8))
    }
}

/// 替代真实系统工作区调用以记录已校验安全动作的测试执行桩。
@MainActor
private final class MockSafeActionExecutor: SafeActionExecuting {
    private(set) var executedActions: [ValidatedSafeAction] = []
    var injectedError: SmartDesktopError?

    /// 记录传入的已校验强类型安全动作并在配置异常时抛出模拟错误。
    func execute(_ action: ValidatedSafeAction) throws {
        if let injectedError {
            throw injectedError
        }
        executedActions.append(action)
    }
}

/// 覆盖 BridgeRouter 生命周期方法与安全动作路由边界的集成测试套件。
@Suite(.serialized)
@MainActor
struct BridgeLifecycleAndActionTests {
    /// 验证 action.invoke 经能力白名单与路径守卫校验后交由注入执行器而不触发真实系统应用。
    @Test
    func bridgeRouterRoutesSafeActionsThroughGuardAndMockExecutor() throws {
        let tempRoot = try createTempProjectDirectory()
        defer { try? FileManager.default.removeItem(at: tempRoot) }
        let (router, sink, executor) = try makeHarness(authorizedRoots: [tempRoot])

        try sendAction(router, widgetId: M1SeedConstants.projectPodsId, action: .revealInFinder(filePath: tempRoot.path))
        try assertExecutedSuccess(sink)
        try sendAction(router, widgetId: M1SeedConstants.projectPodsId, action: .openInChrome(url: AppUITestConstants.validHTTPSURL))
        try assertExecutedSuccess(sink)
        try sendAction(router, widgetId: M1SeedConstants.quickNoteId, action: .copyText(text: AppUITestConstants.sampleCopyText))
        try assertExecutedSuccess(sink)

        let expectedCanonicalDir = tempRoot.standardizedFileURL.resolvingSymlinksInPath()
        let expectedURL = try #require(URL(string: AppUITestConstants.validHTTPSURL))
        #expect(executor.executedActions == [
            .revealInFinder(targetURL: expectedCanonicalDir, isDirectory: true),
            .openInChrome(url: expectedURL),
            .copyText(text: AppUITestConstants.sampleCopyText),
        ])
    }

    /// 验证 action.invoke 对越权能力、非法协议、相对路径与缺失组件返回对应领域错误码且零执行。
    @Test
    func bridgeRouterRejectsUnauthorizedAndUnsafeActionRequests() throws {
        let tempRoot = try createTempProjectDirectory()
        defer { try? FileManager.default.removeItem(at: tempRoot) }
        let (router, sink, executor) = try makeHarness(authorizedRoots: [tempRoot])

        try sendAction(router, widgetId: M1SeedConstants.quickNoteId, action: .revealInFinder(filePath: tempRoot.path))
        try assertFailure(sink, expectedId: AppUITestConstants.reqActionId, expectedCode: .capabilityDenied)

        try sendAction(router, widgetId: M1SeedConstants.projectPodsId, action: .openInChrome(url: AppUITestConstants.forbiddenJavascriptURL))
        try assertFailure(sink, expectedId: AppUITestConstants.reqActionId, expectedCode: .actionForbidden)

        try sendAction(router, widgetId: M1SeedConstants.projectPodsId, action: .revealInFinder(filePath: AppUITestConstants.forbiddenRelativePath))
        try assertFailure(sink, expectedId: AppUITestConstants.reqActionId, expectedCode: .actionForbidden)

        try sendAction(router, widgetId: AppUITestConstants.unknownWidgetId, action: .copyText(text: AppUITestConstants.sampleCopyText))
        try assertFailure(sink, expectedId: AppUITestConstants.reqActionId, expectedCode: .widgetNotFound)

        #expect(executor.executedActions.isEmpty)
    }

    /// 验证 widget.updateState 仅允许已声明存储权限的组件回写私有状态并拒绝只读组件。
    @Test
    func bridgeRouterRoutesWidgetUpdateStateAndEnforcesStorageCapability() throws {
        let (router, sink, _) = try makeHarness()
        let patch: JSONObject = [CoreConstants.quickNoteStateKey: .string(AppUITestConstants.updatedQuickNoteContent)]
        let validParams = try JSONValue.encodeToObject(
            WidgetUpdateStateParams(widgetId: M1SeedConstants.quickNoteId, state: patch)
        )
        try sendRequest(router, id: AppUITestConstants.reqUpdateStateId, method: .widgetUpdateState, params: validParams)
        try assertSuccess(sink, expectedId: AppUITestConstants.reqUpdateStateId) { result in
            let decoded = try JSONValue.decodeObject(WidgetUpdateStateResult.self, from: result)
            #expect(decoded.widgetId == M1SeedConstants.quickNoteId)
            #expect(decoded.updatedAt > 0)
        }

        let deniedParams = try JSONValue.encodeToObject(
            WidgetUpdateStateParams(widgetId: M1SeedConstants.projectPodsId, state: patch)
        )
        try sendRequest(router, id: AppUITestConstants.reqUpdateStateId, method: .widgetUpdateState, params: deniedParams)
        try assertFailure(sink, expectedId: AppUITestConstants.reqUpdateStateId, expectedCode: .capabilityDenied)
    }

    /// 验证 widget.archive、widget.restore 与 widget.delete 经由 BridgeRouter 的完整闭环与错误码。
    @Test
    func bridgeRouterRoutesArchiveRestoreAndDeleteLifecycle() throws {
        let (router, sink, _) = try makeHarness()
        let targetId = M1SeedConstants.projectPodsId

        let archiveParams = try JSONValue.encodeToObject(WidgetArchiveParams(widgetId: targetId))
        try sendRequest(router, id: AppUITestConstants.reqArchiveId, method: .widgetArchive, params: archiveParams)
        try assertSuccess(sink, expectedId: AppUITestConstants.reqArchiveId) { result in
            let archived = try JSONValue.decodeObject(WidgetArchiveResult.self, from: result)
            #expect(archived.snapshot.archivedWidgets.contains { $0.id == targetId })
            #expect(!archived.snapshot.widgets.contains { $0.id == targetId })
        }

        let restoreParams = try JSONValue.encodeToObject(WidgetRestoreParams(widgetId: targetId, locked: true))
        try sendRequest(router, id: AppUITestConstants.reqRestoreId, method: .widgetRestore, params: restoreParams)
        try assertSuccess(sink, expectedId: AppUITestConstants.reqRestoreId) { result in
            let restored = try JSONValue.decodeObject(WidgetRestoreResult.self, from: result)
            #expect(restored.widgetId == targetId)
            #expect(restored.snapshot.widgets.first { $0.id == targetId }?.locked == true)
            #expect(restored.snapshot.archivedWidgets.isEmpty)
        }

        let deleteParams = try JSONValue.encodeToObject(WidgetDeleteParams(widgetId: targetId))
        try sendRequest(router, id: AppUITestConstants.reqDeleteId, method: .widgetDelete, params: deleteParams)
        try assertSuccess(sink, expectedId: AppUITestConstants.reqDeleteId) { result in
            let deleted = try JSONValue.decodeObject(WidgetDeleteResult.self, from: result)
            #expect(!deleted.snapshot.widgets.contains { $0.id == targetId })
        }

        let missingDelete = try JSONValue.encodeToObject(WidgetDeleteParams(widgetId: AppUITestConstants.unknownWidgetId))
        try sendRequest(router, id: AppUITestConstants.reqDeleteId, method: .widgetDelete, params: missingDelete)
        try assertFailure(sink, expectedId: AppUITestConstants.reqDeleteId, expectedCode: .widgetNotFound)
    }

    /// 构造连接内存存储、路径守卫与 Mock 动作执行器的 BridgeRouter 测试夹具。
    private func makeHarness(
        authorizedRoots: [URL] = []
    ) throws -> (BridgeRouter, LifecycleBridgeSink, MockSafeActionExecutor) {
        let fixedDate = Date(timeIntervalSince1970: AppUITestConstants.clockSeconds)
        let utc = try #require(TimeZone(identifier: AppUITestConstants.utcTimeZoneIdentifier))
        let store = try DesktopStateService(
            database: SQLiteDatabase.inMemory(),
            clock: PresetFixedClock(timestampMs: SystemClock.timestampMs(from: fixedDate)),
            timeZoneProvider: { utc }
        )
        let executor = MockSafeActionExecutor()
        let router = BridgeRouter(
            store: store,
            actionGuard: ActionPathGuard(authorizedRoots: authorizedRoots),
            actionExecutor: executor,
            nowProvider: { fixedDate }
        )
        let sink = LifecycleBridgeSink()
        router.messageSink = sink
        return (router, sink, executor)
    }

    /// 创建用于安全动作路径存在性验证的临时目录。
    private func createTempProjectDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(AppUITestConstants.actionTempPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// 构造并发送单条 action.invoke RPC 请求封包。
    private func sendAction(_ router: BridgeRouter, widgetId: String, action: SafeAction) throws {
        let params = try JSONValue.encodeToObject(ActionInvokeParams(widgetId: widgetId, action: action))
        try sendRequest(router, id: AppUITestConstants.reqActionId, method: .actionInvoke, params: params)
    }

    /// 序列化并向路由器投递指定方法与参数的 BridgeRequest JSON。
    private func sendRequest(
        _ router: BridgeRouter,
        id: String,
        method: BridgeMethod,
        params: JSONObject?
    ) throws {
        let request = BridgeRequest(id: id, method: method.rawValue, params: params)
        let data = try JSONEncoder().encode(request)
        try router.handleIncomingJSON(#require(String(data: data, encoding: .utf8)))
    }

    /// 断言最新响应为 action.invoke 成功执行封包。
    private func assertExecutedSuccess(_ sink: LifecycleBridgeSink) throws {
        try assertSuccess(sink, expectedId: AppUITestConstants.reqActionId) { result in
            let decoded = try JSONValue.decodeObject(ActionInvokeResult.self, from: result)
            #expect(decoded.executed == true)
        }
    }

    /// 断言最新响应为指定标识成功封包并执行回调验证结果负载。
    private func assertSuccess(
        _ sink: LifecycleBridgeSink,
        expectedId: String,
        verify: (JSONObject) throws -> Void
    ) throws {
        let response = try sink.decodeLastResponse()
        switch response {
        case let .success(id, result):
            #expect(id == expectedId)
            try verify(result)
        case let .failure(id, error):
            Issue.record("Expected success for '\(expectedId)', got failure '\(id)': \(error.code.rawValue)")
        }
    }

    /// 断言最新响应为指定标识与预期错误码的失败封包。
    private func assertFailure(
        _ sink: LifecycleBridgeSink,
        expectedId: String,
        expectedCode: BridgeErrorCode
    ) throws {
        let response = try sink.decodeLastResponse()
        switch response {
        case let .failure(id, error):
            #expect(id == expectedId)
            #expect(error.code == expectedCode)
        case let .success(id, _):
            Issue.record("Expected failure '\(expectedCode.rawValue)' for '\(expectedId)', got success '\(id)'")
        }
    }
}
