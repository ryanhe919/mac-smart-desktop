// 验证 BridgeRouter 的 canvas.reportLog 路由与边界校验以及 SettingsViewModel 运行日志分页与目录打开回调。
import Foundation
import SmartDesktopActions
import SmartDesktopCore
import Testing
@testable import SmartDesktopApp

/// 在内存中捕获 BridgeRouter 发出全部 JSON 响应封包的测试出口。
@MainActor
private final class CanvasLogBridgeSink: BridgeMessageSink {
    private(set) var rawMessages: [String] = []

    /// 记录路由器投递的单条 JSON 字符串响应封包。
    func sendBridgeJSON(_ json: String) {
        rawMessages.append(json)
    }

    /// 将最新收到的 JSON 封包解码为 BridgeResponse 以便断言。
    func decodeLastResponse() throws -> BridgeResponse {
        let last = try #require(rawMessages.last)
        return try JSONDecoder().decode(BridgeResponse.self, from: Data(last.utf8))
    }
}

/// 覆盖 canvas.reportLog 原生桥接落库边界与 SettingsViewModel 运行日志分类交互的集成测试套件。
@Suite(.serialized)
@MainActor
struct CanvasReportLogAndDiagnosticsUITests {
    /// 验证 BridgeRouter 记录合法 canvas.reportLog 至 AppLogStore.shared 并拒绝空作用域或超长字段。
    @Test
    func bridgeRouterRecordsValidCanvasReportLogAndRejectsInvalidBounds() throws {
        AppLogStore.shared.clearMemoryEntries()
        defer { AppLogStore.shared.clearMemoryEntries() }
        let (router, sink) = try makeBridgeHarness()

        let validParams = try JSONValue.encodeToObject(
            CanvasReportLogParams(
                level: .error,
                scope: AppUITestConstants.canvasReportLogScope,
                message: AppUITestConstants.canvasReportLogMessage,
                detail: AppUITestConstants.canvasReportLogDetail
            )
        )
        try sendCanvasReportLog(router, id: AppUITestConstants.reqCanvasReportLogId, params: validParams)
        try assertRecordedSuccess(sink, expectedId: AppUITestConstants.reqCanvasReportLogId)

        let canvasEntries = AppLogStore.shared.recentEntries(category: .canvas)
        let lastEntry = try #require(canvasEntries.last)
        #expect(lastEntry.level == .error)
        #expect(lastEntry.category == .canvas)
        #expect(lastEntry.message.contains(AppUITestConstants.canvasReportLogScope))
        #expect(lastEntry.message.contains(AppUITestConstants.canvasReportLogMessage))
        #expect(lastEntry.detail == AppUITestConstants.canvasReportLogDetail)

        let blankScopeParams = CanvasReportLogParams(
            level: .warn,
            scope: AppUITestConstants.canvasReportLogBlankScope,
            message: AppUITestConstants.canvasReportLogMessage
        )
        let overlongMsg = String(repeating: "m", count: AppUITestConstants.canvasReportLogOverlongMessageLen)
        let overlongMsgParams = CanvasReportLogParams(
            level: .warn,
            scope: AppUITestConstants.canvasReportLogScope,
            message: overlongMsg
        )
        let overlongDetail = String(repeating: "d", count: AppUITestConstants.canvasReportLogOverlongDetailLen)
        let overlongDetailParams = CanvasReportLogParams(
            level: .error,
            scope: AppUITestConstants.canvasReportLogScope,
            message: AppUITestConstants.canvasReportLogMessage,
            detail: overlongDetail
        )
        try sendAndAssertInvalid(router, sink: sink, id: AppUITestConstants.reqCanvasReportLogBadScopeId, params: blankScopeParams)
        try sendAndAssertInvalid(router, sink: sink, id: AppUITestConstants.reqCanvasReportLogBadMsgId, params: overlongMsgParams)
        try sendAndAssertInvalid(router, sink: sink, id: AppUITestConstants.reqCanvasReportLogBadDetailId, params: overlongDetailParams)
    }

    /// 验证 SettingsViewModel 支持切换运行日志分类、仅看告警错误筛选及触发打开日志目录回调。
    @Test
    func settingsViewModelSupportsRuntimeLogsTabAndOpenLogsCallback() {
        let viewModel = SettingsViewModel(
            theme: ThemeState.defaultDark,
            windowMode: .desktop,
            permissionService: MockSystemPermissionService(baseStates: MockSystemPermissionService.allGrantedStates())
        )
        var openLogsCallCount = 0
        let sampleLogs = [
            AppLogEntry(
                timestampMs: AppUITestConstants.diagnosticsSampleTimestampMs,
                level: .info,
                category: .core,
                message: AppUITestConstants.diagnosticsSampleInfoMsg
            ),
            AppLogEntry(
                timestampMs: AppUITestConstants.diagnosticsSampleTimestampMs + 1_000,
                level: .error,
                category: .canvas,
                message: AppUITestConstants.diagnosticsSampleErrorMsg
            ),
        ]
        viewModel.onFetchDiagnostics = {
            DiagnosticsSnapshot(
                collectors: [],
                bridgeMessages: [],
                llmRoutes: [],
                layoutDecisions: [],
                visualReviews: [],
                runtimeLogs: sampleLogs
            )
        }
        viewModel.onOpenLogsDirectory = {
            openLogsCallCount += 1
        }

        #expect(DiagnosticsCategory.allCases.count == AppUITestConstants.diagnosticsExpectedCategoryCount)
        #expect(DiagnosticsCategory.allCases.contains(.runtimeLogs))
        #expect(!DiagnosticsCategory.runtimeLogs.displayName.isEmpty)
        #expect(viewModel.diagnosticsErrorsOnly == false)

        viewModel.diagnosticsCategory = .runtimeLogs
        viewModel.diagnosticsErrorsOnly = true
        viewModel.refreshDiagnostics()
        viewModel.openLogsDirectory()

        #expect(viewModel.diagnosticsCategory == .runtimeLogs)
        #expect(viewModel.diagnosticsErrorsOnly == true)
        #expect(viewModel.diagnostics.runtimeLogs == sampleLogs)
        #expect(openLogsCallCount == 1)
    }

    /// 构造连接内存快照存储与捕获出口的 BridgeRouter 测试夹具。
    private func makeBridgeHarness() throws -> (BridgeRouter, CanvasLogBridgeSink) {
        let fixedDate = Date(timeIntervalSince1970: AppUITestConstants.clockSeconds)
        let utc = try #require(TimeZone(identifier: AppUITestConstants.utcTimeZoneIdentifier))
        let store = try DesktopStateService(
            database: SQLiteDatabase.inMemory(),
            clock: PresetFixedClock(timestampMs: SystemClock.timestampMs(from: fixedDate)),
            timeZoneProvider: { utc }
        )
        let router = BridgeRouter(
            store: store,
            actionGuard: ActionPathGuard(authorizedRoots: []),
            nowProvider: { fixedDate }
        )
        let sink = CanvasLogBridgeSink()
        router.messageSink = sink
        return (router, sink)
    }

    /// 编码并向 BridgeRouter 投递单条 canvas.reportLog 请求 JSON 封包。
    private func sendCanvasReportLog(
        _ router: BridgeRouter,
        id: String,
        params: JSONObject
    ) throws {
        let request = BridgeRequest(id: id, method: BridgeMethod.canvasReportLog.rawValue, params: params)
        let data = try JSONEncoder().encode(request)
        let json = try #require(String(data: data, encoding: .utf8))
        router.handleIncomingJSON(json)
    }

    /// 断言最新桥接响应为指定编号且返回 recorded == true 的成功封包。
    private func assertRecordedSuccess(_ sink: CanvasLogBridgeSink, expectedId: String) throws {
        let response = try sink.decodeLastResponse()
        switch response {
        case let .success(id, result):
            #expect(id == expectedId)
            let decoded = try JSONValue.decodeObject(CanvasReportLogResult.self, from: result)
            #expect(decoded.recorded == true)
        case let .failure(id, error):
            Issue.record("Expected success for '\(expectedId)', got failure '\(id)': \(error.code.rawValue)")
        }
    }

    /// 发送非法边界参数的 canvas.reportLog 请求并断言返回 INVALID_PARAMS 错误。
    private func sendAndAssertInvalid(
        _ router: BridgeRouter,
        sink: CanvasLogBridgeSink,
        id: String,
        params: CanvasReportLogParams
    ) throws {
        let encoded = try JSONValue.encodeToObject(params)
        try sendCanvasReportLog(router, id: id, params: encoded)
        try assertInvalidParams(sink, expectedId: id)
    }

    /// 断言最新桥接响应为指定编号的 INVALID_PARAMS 失败封包。
    private func assertInvalidParams(_ sink: CanvasLogBridgeSink, expectedId: String) throws {
        let response = try sink.decodeLastResponse()
        switch response {
        case let .failure(id, error):
            #expect(id == expectedId)
            #expect(error.code == .invalidParams)
        case let .success(id, _):
            Issue.record("Expected INVALID_PARAMS failure for '\(expectedId)', got success '\(id)'")
        }
    }
}
