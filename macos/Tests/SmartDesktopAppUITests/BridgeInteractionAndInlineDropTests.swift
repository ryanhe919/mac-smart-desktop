// 回归验证 canvas.enterHUD、canvas.clearPlannerStatus 与 widget.pickBackdropAsset(inline_data) 正负例。
import AppKit
import Foundation
import SmartDesktopApp
import SmartDesktopCore
import Testing

/// 在内存中收集异步 BridgeRouter 输出封包并提供轮询等待辅助的测试出口。
@MainActor
private final class AuditBridgeSink: BridgeMessageSink {
    private(set) var rawMessages: [String] = []

    /// 追加单条序列化的 Bridge JSON 字符串。
    func sendBridgeJSON(_ json: String) {
        rawMessages.append(json)
    }

    /// 轮询等待异步消息条数达到预期值以避免并发竞态。
    func waitForCount(_ expected: Int) async {
        for _ in 0 ..< AppUITestConstants.asyncPollMaxIterations where rawMessages.count < expected {
            try? await Task.sleep(nanoseconds: AppUITestConstants.asyncPollStepNanoseconds)
        }
    }
}

/// 追踪本地文件选择器是否被意外触发的线程安全计数盒。
private final class PickerInvocationCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count: Int = 0

    /// 递增本地文件选择器调用计数。
    func record() {
        lock.withLock { count += 1 }
    }

    /// 返回迄今本地文件选择器被触发的总次数。
    func total() -> Int {
        lock.withLock { count }
    }
}

/// 覆盖交互闭环新增三条桥接能力及拖图直传安全边界校验的测试套件。
@Suite(.serialized)
@MainActor
struct BridgeInteractionAndInlineDropTests {
    /// 验证 canvas.enterHUD 触发原生切 HUD 回调并拒绝未声明额外参数。
    @Test
    func bridgeRouterHandlesCanvasEnterHUDAndRejectsExtraParams() throws {
        let (store, tempDir) = try makeStoreAndTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let sink = AuditBridgeSink()
        let router = BridgeRouter(store: store)
        router.messageSink = sink
        var enterCount = 0
        router.onEnterHUD = { enterCount += 1 }

        router.handleIncomingJSON(
            #"{"kind":"request","id":"\#(AppUITestConstants.auditReqEnterHUDId)","method":"canvas.enterHUD","params":{}}"#
        )
        #expect(enterCount == 1)
        try #require(sink.rawMessages.count == 1)
        if case let .success(id, _) = try decodeResponse(sink.rawMessages[0]) {
            #expect(id == AppUITestConstants.auditReqEnterHUDId)
        } else {
            Issue.record("Expected canvas.enterHUD success response")
        }

        router.handleIncomingJSON(
            #"{"kind":"request","id":"\#(AppUITestConstants.auditReqEnterHUDInvalidId)","method":"canvas.enterHUD","params":{"unexpected":true}}"#
        )
        #expect(enterCount == 1)
        try #require(sink.rawMessages.count == 2)
        if case let .failure(_, error) = try decodeResponse(sink.rawMessages[1]) {
            #expect(error.code == .invalidParams)
        } else {
            Issue.record("Expected INVALID_PARAMS for extra canvas.enterHUD param")
        }
    }

    /// 验证 canvas.clearPlannerStatus 归零权威错误状态后，后续 canvas.ready 快照不再复活旧错误。
    @Test
    func bridgeRouterClearPlannerStatusPreventsStaleErrorRevivalOnSubsequentSnapshot() throws {
        let (store, tempDir) = try makeStoreAndTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        _ = store.updatePlannerStatus(
            PlannerStatusPayload(
                state: .error,
                requestId: AppUITestConstants.auditStaleErrorReqId,
                targetWidgetId: nil,
                message: AppUITestConstants.auditStaleErrorMessage,
                errorCode: .llmUnavailable
            )
        )
        #expect(store.currentSnapshot().plannerStatus.state == .error)

        let sink = AuditBridgeSink()
        let router = BridgeRouter(store: store)
        router.messageSink = sink

        router.handleIncomingJSON(
            #"{"kind":"request","id":"\#(AppUITestConstants.auditReqClearPlannerId)","method":"canvas.clearPlannerStatus"}"#
        )
        router.handleIncomingJSON(
            #"{"kind":"request","id":"\#(AppUITestConstants.auditReqReadyAfterClearId)","method":"canvas.ready","params":{}}"#
        )
        try #require(sink.rawMessages.count == 2)
        if case let .success(_, payload) = try decodeResponse(sink.rawMessages[1]) {
            let snapshot = try JSONValue.decodeObject(StateSnapshot.self, from: payload)
            #expect(snapshot.plannerStatus.state == .idle)
            #expect(snapshot.plannerStatus.message == nil)
            #expect(snapshot.plannerStatus.errorCode == nil)
        } else {
            Issue.record("Expected canvas.ready snapshot after clearPlannerStatus")
        }
    }

    /// 验证 widget.pickBackdropAsset(inline_data) 合法图预烘焙落盘且绝不弹出原生选图面板。
    @Test
    func bridgeRouterPickBackdropInlineDataPrebakesValidImageWithoutFilePicker() async throws {
        let (store, tempDir) = try makeStoreAndTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let pickerCounter = PickerInvocationCounter()
        let assetStore = WidgetAssetStore(
            storageDirectory: tempDir,
            localFilePicker: {
                pickerCounter.record()
                return nil
            }
        )
        let sink = AuditBridgeSink()
        let router = BridgeRouter(store: store, assetStore: assetStore)
        router.messageSink = sink
        let widgetId = store.currentSnapshot().widgets[0].id
        let validBase64 = try makeValidPNGData().base64EncodedString()

        try sendPickInlineRequest(
            router,
            id: AppUITestConstants.auditReqInlineValidId,
            widgetId: widgetId,
            base64: validBase64,
            fileName: AppUITestConstants.auditInlineFileName
        )
        await sink.waitForCount(1)
        try #require(sink.rawMessages.count == 1)
        #expect(pickerCounter.total() == 0)

        if case let .success(id, result) = try decodeResponse(sink.rawMessages[0]) {
            #expect(id == AppUITestConstants.auditReqInlineValidId)
            let parsed = try JSONValue.decodeObject(WidgetPickBackdropAssetResult.self, from: result)
            #expect(!parsed.cancelled)
            #expect(parsed.assetRef != nil)
            #expect(parsed.widget?.appearance?.preset == .frostedPhoto)
            #expect(parsed.widget?.appearance?.backdrop?.image?.source == .userFile)
            #expect(parsed.snapshot != nil)
        } else {
            Issue.record("Expected inline_data pickBackdropAsset success")
        }
    }

    /// 验证 inline_data 空值、非法 Base64、体积越界与伪魔数全部被拦截且永不弹出选图面板。
    @Test
    func bridgeRouterPickBackdropInlineDataRejectsInvalidPayloadsWithoutFilePicker() async throws {
        let (store, tempDir) = try makeStoreAndTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let pickerCounter = PickerInvocationCounter()
        let assetStore = WidgetAssetStore(
            storageDirectory: tempDir,
            localFilePicker: {
                pickerCounter.record()
                return nil
            }
        )
        let sink = AuditBridgeSink()
        let router = BridgeRouter(store: store, assetStore: assetStore)
        router.messageSink = sink
        let widgetId = store.currentSnapshot().widgets[0].id

        let invalidSyncCases: [(String, String?)] = [
            (AppUITestConstants.auditReqInlineEmptyId, ""),
            (AppUITestConstants.auditReqInlineBadB64Id, AppUITestConstants.auditInlineInvalidBase64),
            (
                AppUITestConstants.auditReqInlineTooSmallId,
                Data(repeating: 0x41, count: AppUITestConstants.auditInlineTooSmallBytes).base64EncodedString()
            ),
            (
                AppUITestConstants.auditReqInlineTooLargeId,
                String(
                    repeating: "A",
                    count: CoreConstants.widgetAssetInlineMaxBase64Length
                        + AppUITestConstants.auditInlineOverMaxBase64ExtraChars
                )
            ),
        ]
        for (reqId, rawBase64) in invalidSyncCases {
            try sendPickInlineRequest(router, id: reqId, widgetId: widgetId, base64: rawBase64)
        }
        try #require(sink.rawMessages.count == invalidSyncCases.count)
        for raw in sink.rawMessages {
            if case let .failure(_, error) = try decodeResponse(raw) {
                #expect(error.code == .invalidParams)
            } else {
                Issue.record("Expected INVALID_PARAMS for malformed inline_data payload")
            }
        }

        let fakeMagicBase64 = Data(repeating: 0x58, count: AppUITestConstants.auditInlineFakeMagicBytes)
            .base64EncodedString()
        try sendPickInlineRequest(
            router,
            id: AppUITestConstants.auditReqInlineFakeMagicId,
            widgetId: widgetId,
            base64: fakeMagicBase64
        )
        await sink.waitForCount(invalidSyncCases.count + 1)
        try #require(sink.rawMessages.count == invalidSyncCases.count + 1)
        if case let .failure(_, error) = try decodeResponse(sink.rawMessages[invalidSyncCases.count]) {
            #expect(error.code == .invalidParams || error.code == .actionFailed)
        } else {
            Issue.record("Expected rejection for fake image magic bytes")
        }
        #expect(pickerCounter.total() == 0)
    }

    /// 编码并投递 widget.pickBackdropAsset(mode="inline_data") 桥接请求封包。
    private func sendPickInlineRequest(
        _ router: BridgeRouter,
        id: String,
        widgetId: String,
        base64: String?,
        fileName: String? = nil
    ) throws {
        var params: JSONObject = [
            "widgetId": .string(widgetId),
            "mode": .string(WidgetBackdropPickMode.inlineData.rawValue),
        ]
        if let base64 {
            params["imageDataBase64"] = .string(base64)
        }
        if let fileName {
            params["fileName"] = .string(fileName)
        }
        let req = BridgeRequest(id: id, method: BridgeMethod.widgetPickBackdropAsset.rawValue, params: params)
        let data = try JSONEncoder().encode(req)
        try router.handleIncomingJSON(#require(String(data: data, encoding: .utf8)))
    }

    /// 构造内存 DesktopStateService 与隔离临时资产目录。
    private func makeStoreAndTempDir() throws -> (DesktopStateService, URL) {
        let db = try SQLiteDatabase.inMemory()
        let utc = try #require(TimeZone(identifier: AppUITestConstants.utcTimeZoneIdentifier))
        let service = try DesktopStateService(database: db, timeZoneProvider: { utc })
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(AppUITestConstants.assetStoreTempDirPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        return (service, tempDir)
    }

    /// 合成超过 1KB 体积门槛的合法多彩 PNG 图像字节夹具。
    private func makeValidPNGData() throws -> Data {
        let edge = AppUITestConstants.assetOpticalSampleEdge
        var pixels = [UInt8](repeating: 255, count: edge * edge * 4)
        for y in 0 ..< edge {
            for x in 0 ..< edge {
                let offset = (y * edge + x) * 4
                pixels[offset] = UInt8((x * 5 + y * 3) & 0xFF)
                pixels[offset + 1] = UInt8((x * 2 + y * 7) & 0xFF)
                pixels[offset + 2] = UInt8((x * 11 + y) & 0xFF)
            }
        }
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let provider = try #require(CGDataProvider(data: Data(pixels) as CFData))
        let cgImage = try #require(
            CGImage(
                width: edge,
                height: edge,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: edge * 4,
                space: colorSpace,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: provider,
                decode: nil,
                shouldInterpolate: false,
                intent: .defaultIntent
            )
        )
        let rep = NSBitmapImageRep(cgImage: cgImage)
        return try #require(rep.representation(using: .png, properties: [:]))
    }

    /// 解码单条序列化的 Bridge 响应封包。
    private func decodeResponse(_ rawJSON: String) throws -> BridgeResponse {
        try JSONDecoder().decode(BridgeResponse.self, from: Data(rawJSON.utf8))
    }
}
