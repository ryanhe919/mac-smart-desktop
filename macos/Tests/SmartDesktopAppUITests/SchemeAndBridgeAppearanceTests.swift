// 验证 SmartDesktopSchemeHandler 受控资产安全攻防与 BridgeRouter 外观和背景图选图生图 RPC 路由。
import CoreGraphics
import Foundation
import ImageIO
import SmartDesktopApp
import SmartDesktopCore
import SmartDesktopLLM
import Testing
import WebKit

/// 收集异步 BridgeRouter 投递的外观与背景图资产 RPC 响应及事件 JSON 字符串。
@MainActor
private final class AsyncAppearanceBridgeSink: BridgeMessageSink {
    private(set) var rawMessages: [String] = []

    /// 记录单条投递给画布的序列化 Bridge JSON 消息。
    func sendBridgeJSON(_ json: String) {
        rawMessages.append(json)
    }

    /// 轮询等待异步消息条数达到预期阈值。
    func waitForCount(_ expected: Int) async {
        for _ in 0 ..< AppUITestConstants.asyncPollMaxIterations where rawMessages.count < expected {
            try? await Task.sleep(nanoseconds: AppUITestConstants.asyncPollStepNanoseconds)
        }
    }
}

/// 捕获 SmartDesktopSchemeHandler 写入的 HTTP 响应头、响应体与结束信号的虚拟任务桩。
private final class RecordingURLSchemeTask: NSObject, WKURLSchemeTask {
    let request: URLRequest
    private(set) var response: HTTPURLResponse?
    private(set) var receivedData = Data()
    private(set) var finished = false

    /// 使用目标 URL 初始化自定义协议响应捕获桩。
    init(url: URL) {
        request = URLRequest(url: url)
    }

    /// 记录处理器回写的 HTTP 响应对象。
    func didReceive(_ response: URLResponse) {
        self.response = response as? HTTPURLResponse
    }

    /// 累加处理器回写的响应字节数据。
    func didReceive(_ data: Data) {
        receivedData.append(data)
    }

    /// 标记本次自定义协议资源任务已完成。
    func didFinish() {
        finished = true
    }

    /// 标记本次自定义协议资源任务因错误终止。
    func didFailWithError(_ error: any Error) {
        finished = true
    }
}

/// 为 BridgeRouter 外观测试提供确定性生图字节响应的轻量双能测试提供者桩。
private final class AppearanceScriptedImageProvider: LLMProvider, ImageGeneratingProvider, @unchecked Sendable {
    let id: String
    let displayName: String
    private let imageData: Data

    /// 使用通道标识与合法图像字节初始化背景图生图桩。
    init(id: String, imageData: Data) {
        self.id = id
        displayName = id
        self.imageData = imageData
    }

    /// 占位文本推理方法（外观生图测试不调用文本补全）。
    func complete(_ request: LLMRequest) async throws -> LLMResponse {
        throw SmartDesktopError.llmUnavailable("Unused in appearance bridge test")
    }

    /// 校验并返回预置合法背景图像响应。
    func generateImage(_ request: LLMImageGenerationRequest) async throws -> LLMImageGenerationResponse {
        let validated = try WallpaperImageValidator.validate(imageData)
        return LLMImageGenerationResponse(
            providerId: id,
            modelName: "appearance-test-img",
            image: validated,
            summary: "ok",
            latencyMs: 5
        )
    }

    /// 返回固定就绪健康状态。
    func healthCheck() async -> ProviderHealth {
        ProviderHealth(id: id, displayName: displayName, status: .ready, detail: "ready")
    }
}

/// 覆盖 smartdesktop://assets 协议安全攻防与 BridgeRouter 外观 RPC 的测试套件。
@Suite
@MainActor
struct SchemeAndBridgeAppearanceTests {
    /// 验证合法 smartdesktop://assets/<validId> 返回正确 MIME 与不可变长期缓存响应头。
    @Test
    func schemeHandlerServesValidAssetWithMimeAndImmutableCacheControl() throws {
        let rootDir = try makeTempDir(prefix: AppUITestConstants.schemeTempDirPrefix)
        defer { try? FileManager.default.removeItem(at: rootDir) }
        let webpURL = rootDir.appendingPathComponent(AppUITestConstants.schemeValidWebPFilename)
        let pngURL = rootDir.appendingPathComponent(AppUITestConstants.schemeValidPNGFilename)
        let sampleBody = Data([0x52, 0x49, 0x46, 0x46, 0x01, 0x02, 0x03, 0x04])
        try sampleBody.write(to: webpURL)
        try sampleBody.write(to: pngURL)

        let handler = SmartDesktopSchemeHandler(assetsRootDirectory: rootDir)
        guard let reqWebP = URL(string: "smartdesktop://assets/\(AppUITestConstants.schemeValidWebPFilename)"),
              let reqPNG = URL(string: "smartdesktop://assets/\(AppUITestConstants.schemeValidPNGFilename)") else {
            Issue.record("Failed constructing valid scheme URLs")
            return
        }
        #expect(handler.resolveAssetURL(for: reqWebP) == .success(webpURL.standardizedFileURL.resolvingSymlinksInPath()))
        #expect(handler.resolveAssetURL(for: reqPNG) == .success(pngURL.standardizedFileURL.resolvingSymlinksInPath()))
        #expect(SmartDesktopSchemeHandler.mimeType(for: webpURL) == AppUITestConstants.schemeExpectedWebPMime)
        #expect(SmartDesktopSchemeHandler.mimeType(for: pngURL) == AppUITestConstants.schemeExpectedPNGMime)
        #expect(SmartDesktopSchemeHandler.cacheControlHeader(for: reqWebP) == AppConstants.schemeImmutableCacheControl)

        let task = RecordingURLSchemeTask(url: reqWebP)
        handler.webView(WKWebView(), start: task)
        #expect(task.finished)
        #expect(task.response?.statusCode == AppConstants.httpStatusOK)
        #expect(task.response?.value(forHTTPHeaderField: AppConstants.headerContentType) == AppUITestConstants.schemeExpectedWebPMime)
        #expect(task.response?.value(forHTTPHeaderField: AppConstants.headerCacheControl) == AppConstants.schemeImmutableCacheControl)
        #expect(task.receivedData == sampleBody)
    }

    /// 验证 smartdesktop://assets 严格拦截路径穿越、多段路径、query、fragment、非法扩展名与目录外软链接。
    @Test
    func schemeHandlerBlocksTraversalMultiSegmentQueryFragmentBadExtAndOutsideSymlink() throws {
        let baseDir = try makeTempDir(prefix: AppUITestConstants.schemeTempDirPrefix)
        defer { try? FileManager.default.removeItem(at: baseDir) }
        let assetsDir = baseDir.appendingPathComponent("assets", isDirectory: true)
        try FileManager.default.createDirectory(at: assetsDir, withIntermediateDirectories: true)
        let outsideSecret = baseDir.appendingPathComponent(AppUITestConstants.schemeOutsideSecretFilename)
        try Data("secret".utf8).write(to: outsideSecret)
        let symlinkURL = assetsDir.appendingPathComponent(AppUITestConstants.schemeSymlinkFilename)
        try FileManager.default.createSymbolicLink(at: symlinkURL, withDestinationURL: outsideSecret)

        let handler = SmartDesktopSchemeHandler(assetsRootDirectory: assetsDir)
        for rawURL in AppUITestConstants.schemeBlockedAssetURLs {
            guard let url = URL(string: rawURL) else {
                continue
            }
            #expect(handler.resolveAssetURL(for: url) == .failure(.forbidden))
        }
        guard let escapeURL = URL(string: "smartdesktop://assets/\(AppUITestConstants.schemeSymlinkFilename)") else {
            Issue.record("Failed building symlink URL")
            return
        }
        #expect(handler.resolveAssetURL(for: escapeURL) == .failure(.forbidden))

        let task = RecordingURLSchemeTask(url: escapeURL)
        handler.webView(WKWebView(), start: task)
        #expect(task.finished)
        #expect(task.response?.statusCode == AppConstants.httpStatusForbidden)
        #expect(task.receivedData.isEmpty)
    }

    /// 验证 BridgeRouter 处理 widget.updateAppearance 更新、托管资产重模糊与非法参数拦截。
    @Test
    func bridgeRouterHandlesUpdateAppearanceAndRejectsInvalidParams() async throws {
        let (store, tempDir) = try makeStoreAndTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let assetStore = WidgetAssetStore(storageDirectory: tempDir)
        let seeded = try await assetStore.storeBackdropImage(
            data: makePNGBytes(),
            blurRadiusPx: AppUITestConstants.assetDefaultBlurPx
        )
        let sink = AsyncAppearanceBridgeSink()
        let router = BridgeRouter(store: store, assetStore: assetStore)
        router.messageSink = sink
        let widgetId = store.currentSnapshot().widgets[0].id

        let updateReq = #"{"kind":"request","id":"\#(AppUITestConstants.bridgeAppearanceReqUpdate)","method":"widget.updateAppearance","params":{"widgetId":"\#(widgetId)","appearance":{"preset":"frosted_photo","backdrop":{"kind":"image","image":{"source":"user_file","assetRef":"\#(seeded.assetRef)","blurRadiusPx":22}}}}}"#
        router.handleIncomingJSON(updateReq)
        await sink.waitForCount(1)
        try #require(sink.rawMessages.count == 1)
        let updateResp = try decodeResponse(sink.rawMessages[0])
        if case let .success(id, result) = updateResp {
            #expect(id == AppUITestConstants.bridgeAppearanceReqUpdate)
            let parsed = try JSONValue.decodeObject(WidgetUpdateAppearanceResult.self, from: result)
            #expect(parsed.widget.appearance?.preset == .frostedPhoto)
            #expect(parsed.snapshot.widgets.contains { $0.id == widgetId })
        } else {
            Issue.record("Expected widget.updateAppearance success")
        }

        let reblurReq = #"{"kind":"request","id":"\#(AppUITestConstants.bridgeAppearanceReqReblur)","method":"widget.updateAppearance","params":{"widgetId":"\#(widgetId)","appearance":{"preset":"frosted_photo","backdrop":{"kind":"image","image":{"source":"user_file","assetRef":"\#(seeded.assetRef)","blurRadiusPx":8}}}}}"#
        router.handleIncomingJSON(reblurReq)
        await sink.waitForCount(2)
        try #require(sink.rawMessages.count == 2)
        let reblurResp = try decodeResponse(sink.rawMessages[1])
        if case let .success(_, result) = reblurResp {
            let parsed = try JSONValue.decodeObject(WidgetUpdateAppearanceResult.self, from: result)
            let newRef = parsed.widget.appearance?.backdrop?.image?.assetRef ?? ""
            #expect(newRef.contains(AppUITestConstants.assetReblurTokenSuffix))
        } else {
            Issue.record("Expected reblur widget.updateAppearance success")
        }

        let invalidReq = #"{"kind":"request","id":"\#(AppUITestConstants.bridgeAppearanceReqInvalid)","method":"widget.updateAppearance","params":{"widgetId":"\#(widgetId)","appearance":{"preset":"frosted_photo","backdrop":{"kind":"image","image":{"source":"user_file","assetRef":"\#(seeded.assetRef)","scrimOpacityFloor":0.1}}}}}"#
        router.handleIncomingJSON(invalidReq)
        #expect(sink.rawMessages.count == 3)
        let invalidResp = try decodeResponse(sink.rawMessages[2])
        if case let .failure(_, error) = invalidResp {
            #expect(error.code == .invalidParams)
        } else {
            Issue.record("Expected INVALID_PARAMS failure for scrimOpacityFloor=0.1")
        }
    }

    /// 验证 BridgeRouter 处理 widget.pickBackdropAsset 的用户取消与本地选图成功两条路径。
    @Test
    func bridgeRouterHandlesPickBackdropAssetCancelAndFilePicker() async throws {
        let (store, tempDir) = try makeStoreAndTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let widgetId = store.currentSnapshot().widgets[0].id
        let pickedFile = tempDir.appendingPathComponent("picked-local.png")
        try makePNGBytes().write(to: pickedFile)

        let cancelSink = AsyncAppearanceBridgeSink()
        let cancelRouter = BridgeRouter(
            store: store,
            assetStore: WidgetAssetStore(storageDirectory: tempDir, localFilePicker: { nil })
        )
        cancelRouter.messageSink = cancelSink
        cancelRouter.handleIncomingJSON(
            #"{"kind":"request","id":"\#(AppUITestConstants.bridgeAppearanceReqPickCancel)","method":"widget.pickBackdropAsset","params":{"widgetId":"\#(widgetId)","mode":"file_picker"}}"#
        )
        await cancelSink.waitForCount(1)
        if case let .success(_, result) = try decodeResponse(cancelSink.rawMessages[0]) {
            let parsed = try JSONValue.decodeObject(WidgetPickBackdropAssetResult.self, from: result)
            #expect(parsed.cancelled)
            #expect(parsed.assetRef == nil)
        } else {
            Issue.record("Expected cancelled=true response")
        }

        let pickerSink = AsyncAppearanceBridgeSink()
        let pickerRouter = BridgeRouter(
            store: store,
            assetStore: WidgetAssetStore(storageDirectory: tempDir, localFilePicker: { pickedFile })
        )
        pickerRouter.messageSink = pickerSink
        pickerRouter.handleIncomingJSON(
            #"{"kind":"request","id":"\#(AppUITestConstants.bridgeAppearanceReqPickFile)","method":"widget.pickBackdropAsset","params":{"widgetId":"\#(widgetId)","mode":"file_picker","blurRadiusPx":16}}"#
        )
        await pickerSink.waitForCount(1)
        try #require(pickerSink.rawMessages.count == 1)
        if case let .success(_, result) = try decodeResponse(pickerSink.rawMessages[0]) {
            let parsed = try JSONValue.decodeObject(WidgetPickBackdropAssetResult.self, from: result)
            #expect(!parsed.cancelled)
            #expect(parsed.assetRef != nil)
            #expect(parsed.widget?.appearance?.backdrop?.image?.source == .userFile)
            #expect(parsed.snapshot != nil)
        } else {
            Issue.record("Expected file_picker success")
        }
    }

    /// 验证 BridgeRouter 处理 widget.pickBackdropAsset 的 ai_generate 生图与光学落盘路径。
    @Test
    func bridgeRouterHandlesPickBackdropAssetAIGenerate() async throws {
        let (store, tempDir) = try makeStoreAndTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let widgetId = store.currentSnapshot().widgets[0].id
        let imageProvider = try AppearanceScriptedImageProvider(
            id: AppUITestConstants.bridgeAppearanceProviderId,
            imageData: makePNGBytes()
        )
        let gateway = LLMGateway(
            preferences: AIProviderPreferences(selectedProvider: .antigravity),
            antigravityProvider: imageProvider,
            codexProvider: imageProvider,
            localProvider: imageProvider,
            geminiProvider: imageProvider
        )
        let sink = AsyncAppearanceBridgeSink()
        let router = BridgeRouter(
            store: store,
            assetStore: WidgetAssetStore(storageDirectory: tempDir),
            llmGateway: gateway
        )
        router.messageSink = sink

        router.handleIncomingJSON(
            #"{"kind":"request","id":"\#(AppUITestConstants.bridgeAppearanceReqPickAI)","method":"widget.pickBackdropAsset","params":{"widgetId":"\#(widgetId)","mode":"ai_generate","prompt":"\#(AppUITestConstants.bridgeAppearanceAIPrompt)"}}"#
        )
        await sink.waitForCount(1)
        try #require(sink.rawMessages.count == 1)
        if case let .success(_, result) = try decodeResponse(sink.rawMessages[0]) {
            let parsed = try JSONValue.decodeObject(WidgetPickBackdropAssetResult.self, from: result)
            #expect(!parsed.cancelled)
            #expect(parsed.assetRef != nil)
            #expect(parsed.widget?.appearance?.preset == .frostedPhoto)
            #expect(parsed.widget?.appearance?.backdrop?.image?.source == .aiGenerated)
            #expect(parsed.widget?.appearance?.backdrop?.image?.prompt == AppUITestConstants.bridgeAppearanceAIPrompt)
            #expect(parsed.snapshot != nil)
        } else {
            Issue.record("Expected ai_generate success")
        }
    }

    /// 构造内存桌面状态服务与隔离临时目录夹具。
    private func makeStoreAndTempDir() throws -> (DesktopStateService, URL) {
        let db = try SQLiteDatabase.inMemory()
        guard let utc = TimeZone(identifier: AppUITestConstants.utcTimeZoneIdentifier) else {
            throw SmartDesktopError.internalError("Missing UTC timezone")
        }
        let service = try DesktopStateService(database: db, timeZoneProvider: { utc })
        let tempDir = try makeTempDir(prefix: AppUITestConstants.assetStoreTempDirPrefix)
        return (service, tempDir)
    }

    /// 创建指定前缀的隔离临时目录。
    private func makeTempDir(prefix: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(prefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// 合成用于桥接背景图摄取与壁纸体积校验测试的合法多彩 PNG 字节（体积确保大于 1 KB）。
    private func makePNGBytes() throws -> Data {
        let edge = AppUITestConstants.assetOpticalSampleEdge
        var pixels = [UInt8](repeating: 255, count: edge * edge * 4)
        for y in 0 ..< edge {
            for x in 0 ..< edge {
                let offset = (y * edge + x) * 4
                pixels[offset] = UInt8((x * 13 + y * 7) & 0xFF)
                pixels[offset + 1] = UInt8((x * 5 ^ y * 19) & 0xFF)
                pixels[offset + 2] = UInt8((120 + ((x * y) & 0x7F)) & 0xFF)
            }
        }
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                  data: &pixels,
                  width: edge,
                  height: edge,
                  bitsPerComponent: 8,
                  bytesPerRow: edge * 4,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ),
              let img = ctx.makeImage() else {
            throw SmartDesktopError.internalError("Failed making test CGImage")
        }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, AppConstants.widgetAssetPNGUTI as CFString, 1, nil) else {
            throw SmartDesktopError.internalError("Failed creating PNG destination")
        }
        CGImageDestinationAddImage(dest, img, nil)
        guard CGImageDestinationFinalize(dest) else {
            throw SmartDesktopError.internalError("Failed finalizing PNG")
        }
        return out as Data
    }

    /// 解码单条序列化 Bridge 响应封包。
    private func decodeResponse(_ rawJSON: String) throws -> BridgeResponse {
        try JSONDecoder().decode(BridgeResponse.self, from: Data(rawJSON.utf8))
    }
}
