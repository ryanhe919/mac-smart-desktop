// 验证共享桌面快照夹具、Bridge 封包互斥契约与领域错误码的 Swift 编解码一致性。
import Foundation
import SmartDesktopCore
import Testing

/// 覆盖 StateSnapshot 跨端往返序列化、RPC 封包契约及领域错误码映射测试。
@Suite
struct BridgeModelsTests {
    /// 验证真实桌面快照夹具可无损解码为 StateSnapshot 并完整核验组件、信号、网格与主题。
    @Test
    func realFixtureDecodesAndRoundTripsLosslessly() throws {
        let fixtureData = try Data(contentsOf: resolveFixtureURL())
        let snapshot = try JSONDecoder().decode(StateSnapshot.self, from: fixtureData)

        verifyFixtureGridAndTheme(snapshot)
        try verifyFixtureWidgets(snapshot)
        verifyFixtureSignals(snapshot)

        let reencodedData = try JSONEncoder().encode(snapshot)
        let redecoded = try JSONDecoder().decode(StateSnapshot.self, from: reencodedData)
        #expect(redecoded == snapshot)
        try verifySerializedContractInvariants(reencodedData)
    }

    /// 验证 BridgeRequest 编解码往返及对非法封包类型、超长标识与非法方法格式的拦截。
    @Test
    func bridgeRequestEncodingAndValidation() throws {
        let params: JSONObject = ["widgetId": .string(CoreTestConstants.expectedQuickNoteId), "locked": .bool(true)]
        let request = BridgeRequest(
            id: CoreTestConstants.sampleRequestId,
            method: BridgeMethod.widgetSetLocked.rawValue,
            params: params
        )
        let encoded = try JSONEncoder().encode(request)
        let decoded = try JSONDecoder().decode(BridgeRequest.self, from: encoded)
        #expect(decoded == request)

        let noParamsJSON = """
        {"kind":"request","id":"\(CoreTestConstants.sampleRequestId)","method":"canvas.ready"}
        """
        let decodedNoParams = try JSONDecoder().decode(BridgeRequest.self, from: Data(noParamsJSON.utf8))
        #expect(decodedNoParams.params == nil)

        let overlongId = String(
            repeating: CoreTestConstants.overlongIdCharacter,
            count: CoreConstants.maxRequestIdLength + 1
        )
        let invalidPayloads = [
            """
            {"kind":"\(CoreTestConstants.invalidEnvelopeKind)","id":"1","method":"canvas.ready"}
            """,
            """
            {"kind":"request","id":"","method":"canvas.ready"}
            """,
            """
            {"kind":"request","id":"\(overlongId)","method":"canvas.ready"}
            """,
            """
            {"kind":"request","id":"1","method":"\(CoreTestConstants.invalidMethodName)"}
            """,
        ]
        for raw in invalidPayloads {
            #expect(throws: DecodingError.self) {
                _ = try JSONDecoder().decode(BridgeRequest.self, from: Data(raw.utf8))
            }
        }
    }

    /// 验证 BridgeResponse 成功与失败分支编解码及 ok 与 result/error 的严格互斥校验。
    @Test
    func bridgeResponseMutualExclusionAndRoundTrip() throws {
        let success = try BridgeResponse.success(
            id: CoreTestConstants.sampleResponseId,
            payload: WindowModeChangedPayload(mode: .hud)
        )
        let successData = try JSONEncoder().encode(success)
        let successObject = try JSONDecoder().decode(JSONObject.self, from: successData)
        #expect(successObject["ok"] == .bool(true))
        #expect(successObject["result"] != nil)
        #expect(successObject["error"] == nil)
        #expect(try JSONDecoder().decode(BridgeResponse.self, from: successData) == success)

        let failurePayload = BridgeErrorPayload(
            code: .widgetNotFound,
            message: CoreTestConstants.sampleErrorMessage
        )
        let failure = BridgeResponse.failure(id: CoreTestConstants.sampleResponseId, error: failurePayload)
        let failureData = try JSONEncoder().encode(failure)
        let failureObject = try JSONDecoder().decode(JSONObject.self, from: failureData)
        #expect(failureObject["ok"] == .bool(false))
        #expect(failureObject["error"] != nil)
        #expect(failureObject["result"] == nil)
        #expect(try JSONDecoder().decode(BridgeResponse.self, from: failureData) == failure)

        let conflictingPayloads = [
            """
            {"kind":"response","id":"1","ok":true,"result":{},"error":{"code":"INTERNAL_ERROR","message":"x"}}
            """,
            """
            {"kind":"response","id":"1","ok":false,"result":{},"error":{"code":"INTERNAL_ERROR","message":"x"}}
            """,
            """
            {"kind":"\(CoreTestConstants.invalidEnvelopeKind)","id":"1","ok":true,"result":{}}
            """,
        ]
        for raw in conflictingPayloads {
            #expect(throws: DecodingError.self) {
                _ = try JSONDecoder().decode(BridgeResponse.self, from: Data(raw.utf8))
            }
        }
    }

    /// 验证 BridgeEvent 封装往返、信号增量更新编解码与非法类型或负时间戳拦截。
    @Test
    func bridgeEventEncodingAndValidation() throws {
        let systemTime = SystemTimeData(
            now: CoreTestConstants.sampleEventTimestampMs,
            timezone: CoreTestConstants.expectedFixtureTimezone,
            isoDate: CoreTestConstants.expectedFixtureIsoDate
        )
        let event = try BridgeEvent.make(
            topic: .signalUpdated,
            payload: SignalUpdatedPayload.systemTime(systemTime),
            ts: CoreTestConstants.sampleEventTimestampMs
        )
        let encoded = try JSONEncoder().encode(event)
        let decoded = try JSONDecoder().decode(BridgeEvent.self, from: encoded)
        #expect(decoded == event)

        let signalPayload = try JSONValue.decodeObject(SignalUpdatedPayload.self, from: decoded.payload)
        #expect(signalPayload == .systemTime(systemTime))

        let invalidEvents = [
            """
            {"kind":"\(CoreTestConstants.invalidEnvelopeKind)","topic":"theme.updated","payload":{},"ts":0}
            """,
            """
            {"kind":"event","topic":"theme.updated","payload":{},"ts":\(CoreTestConstants.negativeEventTimestampMs)}
            """,
        ]
        for raw in invalidEvents {
            #expect(throws: DecodingError.self) {
                _ = try JSONDecoder().decode(BridgeEvent.self, from: Data(raw.utf8))
            }
        }
    }

    /// 验证全部 19 个 SmartDesktopError 领域错误案例完整一一映射至 BridgeErrorCode。
    @Test
    func smartDesktopErrorMapsAllNineteenBridgeErrorCodes() {
        let message = CoreTestConstants.sampleErrorMessage
        let pairs: [(SmartDesktopError, BridgeErrorCode)] = [
            (.invalidParams(message), .invalidParams),
            (.unknownMethod(message), .unknownMethod),
            (.widgetNotFound(message), .widgetNotFound),
            (.widgetLocked(message), .widgetLocked),
            (.layoutNoSpace(message), .layoutNoSpace),
            (.capabilityDenied(message), .capabilityDenied),
            (.actionForbidden(message), .actionForbidden),
            (.actionFailed(message), .actionFailed),
            (.llmUnavailable(message), .llmUnavailable),
            (.llmInvalidOutput(message), .llmInvalidOutput),
            (.rustToolchainMissing(message), .rustToolchainMissing),
            (.pluginCompileFailed(message), .pluginCompileFailed),
            (.pluginAuditFailed(message), .pluginAuditFailed),
            (.pluginNotFound(message), .pluginNotFound),
            (.pluginNotRunning(message), .pluginNotRunning),
            (.pluginCommandTimeout(message), .pluginCommandTimeout),
            (.pluginCommandFailed(message), .pluginCommandFailed),
            (.pluginRollbackFailed(message), .pluginRollbackFailed),
            (.presetInvalidArchive(message), .presetInvalidArchive),
            (.presetAuditFailed(message), .presetAuditFailed),
            (.internalError(message), .internalError),
        ]

        #expect(BridgeErrorCode.allCases.count == CoreTestConstants.expectedErrorCodeCount)
        #expect(pairs.count == CoreTestConstants.expectedErrorCodeCount)
        #expect(Set(pairs.map(\.1)) == Set(BridgeErrorCode.allCases))
        for (domainError, expectedCode) in pairs {
            #expect(domainError.code == expectedCode)
            #expect(domainError.userMessage == message)
            #expect(domainError.bridgeError == BridgeErrorPayload(code: expectedCode, message: message))
        }
    }

    /// 验证热区、网格矩形、沙箱元数据与组件负载互斥等边界负例解码拦截。
    @Test
    func negativeDomainModelDecodingConstraints() {
        let invalidHitRegion = """
        {"x":0,"y":0,"width":-1,"height":10}
        """
        #expect(throws: DecodingError.self) {
            _ = try JSONDecoder().decode(HitRegion.self, from: Data(invalidHitRegion.utf8))
        }

        let invalidGridRect = """
        {"x":0,"y":0,"w":0,"h":2}
        """
        #expect(throws: DecodingError.self) {
            _ = try JSONDecoder().decode(GridRect.self, from: Data(invalidGridRect.utf8))
        }

        let invalidSandbox = """
        {"bundleVersion":1,"html":"<div/>","cspProfile":"\(CoreTestConstants.invalidCSPProfile)",\
        "auditedAt":1,"contentHash":"\(CoreTestConstants.sampleSandboxHash)"}
        """
        #expect(throws: DecodingError.self) {
            _ = try JSONDecoder().decode(SandboxMetadata.self, from: Data(invalidSandbox.utf8))
        }

        let invalidSchema = """
        {"schemaVersion":\(CoreTestConstants.invalidSchemaVersion),"template":"quick_note",\
        "config":{"placeholder":"","monospace":true,"copyable":true}}
        """
        #expect(throws: DecodingError.self) {
            _ = try JSONDecoder().decode(SchemaSpec.self, from: Data(invalidSchema.utf8))
        }
    }

    /// 验证 HitRegion 新增可选玻璃属性往返编解码、旧版四字段兼容与越界值拦截。
    @Test
    func hitRegionOptionalGlassAttributesCompatibilityAndBounds() throws {
        let styles: [(HitRegionGlassStyle, Double)] = [
            (.clear, CoreTestConstants.hitRegionWidgetCornerRadius),
            (.regular, CoreTestConstants.hitRegionMenuCornerRadius),
            (.none, CoreTestConstants.hitRegionZeroCornerRadius),
        ]
        for (style, radius) in styles {
            let region = HitRegion(
                x: CoreTestConstants.primaryRegionX,
                y: CoreTestConstants.primaryRegionY,
                width: CoreTestConstants.primaryRegionWidth,
                height: CoreTestConstants.primaryRegionHeight,
                id: CoreTestConstants.hitRegionSampleId,
                cornerRadius: radius,
                glassStyle: style
            )
            let encoded = try JSONEncoder().encode(region)
            let decoded = try JSONDecoder().decode(HitRegion.self, from: encoded)
            #expect(decoded == region)
        }

        let legacyJSON = """
        {"x":\(CoreTestConstants.primaryRegionX),"y":\(CoreTestConstants.primaryRegionY),\
        "width":\(CoreTestConstants.primaryRegionWidth),"height":\(CoreTestConstants.primaryRegionHeight)}
        """
        let legacyDecoded = try JSONDecoder().decode(HitRegion.self, from: Data(legacyJSON.utf8))
        #expect(legacyDecoded.id == nil)
        #expect(legacyDecoded.cornerRadius == nil)
        #expect(legacyDecoded.glassStyle == nil)
        #expect(legacyDecoded.tintColor == nil)
        #expect(legacyDecoded.isHovered == nil)

        try verifyRejectedHitRegionOptionalPayloads()
    }

    /// 验证 HitRegion 的 tintColor 大小写六位色值、isHovered 三态往返与非法微染色拦截。
    @Test
    func hitRegionTintColorAndHoverValidation() throws {
        let validSamples: [(String?, Bool?)] = [
            (CoreTestConstants.hitRegionValidUpperTintHex, true),
            (CoreTestConstants.hitRegionValidLowerTintHex, false),
            (nil, nil),
        ]
        for (tint, hovered) in validSamples {
            let region = HitRegion(
                x: CoreTestConstants.primaryRegionX,
                y: CoreTestConstants.primaryRegionY,
                width: CoreTestConstants.primaryRegionWidth,
                height: CoreTestConstants.primaryRegionHeight,
                id: CoreTestConstants.hitRegionSampleId,
                cornerRadius: CoreTestConstants.hitRegionWidgetCornerRadius,
                glassStyle: .clear,
                tintColor: tint,
                isHovered: hovered
            )
            let encoded = try JSONEncoder().encode(region)
            let decoded = try JSONDecoder().decode(HitRegion.self, from: encoded)
            #expect(decoded == region)
        }

        let invalidTints = [
            CoreTestConstants.hitRegionInvalidShortHex,
            CoreTestConstants.hitRegionInvalidLongHex,
            CoreTestConstants.hitRegionInvalidMissingHashHex,
            CoreTestConstants.hitRegionInvalidNonHexChars,
            CoreTestConstants.hitRegionInvalidTrailingNewlineHex,
        ]
        for invalidTint in invalidTints {
            let invalidRegion = HitRegion(
                x: CoreTestConstants.primaryRegionX,
                y: CoreTestConstants.primaryRegionY,
                width: CoreTestConstants.primaryRegionWidth,
                height: CoreTestConstants.primaryRegionHeight,
                tintColor: invalidTint
            )
            let encoded = try JSONEncoder().encode(invalidRegion)
            #expect(throws: DecodingError.self) {
                _ = try JSONDecoder().decode(HitRegion.self, from: encoded)
            }
        }
    }

    /// 校验空标识、超长标识、负圆角、超上限圆角与非法玻璃样式均在解码边界被拒绝。
    private func verifyRejectedHitRegionOptionalPayloads() throws {
        let overlongId = String(
            repeating: CoreTestConstants.overlongIdCharacter,
            count: CoreTestConstants.hitRegionOverlongIdLength
        )
        let invalidPayloads = [
            """
            {"x":0,"y":0,"width":10,"height":10,"id":""}
            """,
            """
            {"x":0,"y":0,"width":10,"height":10,"id":"\(overlongId)"}
            """,
            """
            {"x":0,"y":0,"width":10,"height":10,"cornerRadius":\(CoreTestConstants.hitRegionNegativeCornerRadius)}
            """,
            """
            {"x":0,"y":0,"width":10,"height":10,"cornerRadius":\(CoreTestConstants.hitRegionOverMaxCornerRadius)}
            """,
            """
            {"x":0,"y":0,"width":10,"height":10,"glassStyle":"\(CoreTestConstants.hitRegionInvalidGlassStyle)"}
            """,
        ]
        for raw in invalidPayloads {
            #expect(throws: DecodingError.self) {
                _ = try JSONDecoder().decode(HitRegion.self, from: Data(raw.utf8))
            }
        }
    }

    /// 基于当前测试文件路径相对定位仓库内的共享桌面快照夹具地址。
    private func resolveFixtureURL() -> URL {
        var current = URL(fileURLWithPath: #filePath)
        for _ in 0 ..< CoreTestConstants.repoRootParentDepth {
            current = current.deletingLastPathComponent()
        }
        return current.appendingPathComponent(CoreTestConstants.fixtureRelativePath)
    }

    /// 核验夹具中的 12×8 网格配置、窗口模式、规划器与 ThemeState 字段值。
    private func verifyFixtureGridAndTheme(_ snapshot: StateSnapshot) {
        #expect(snapshot.grid.columns == CoreTestConstants.expectedGridColumns)
        #expect(snapshot.grid.rows == CoreTestConstants.expectedGridRows)
        #expect(snapshot.grid.cellGapPx == CoreTestConstants.expectedCellGapPx)
        #expect(snapshot.grid.safePaddingPx == CoreTestConstants.expectedSafePaddingPx)
        #expect(snapshot.grid.maxCoverageRatio == CoreTestConstants.expectedMaxCoverageRatio)
        #expect(snapshot.windowMode == .desktop)
        #expect(snapshot.plannerStatus.state == .ready)
        #expect(snapshot.generatedAt == CoreTestConstants.expectedFixtureGeneratedAt)
        #expect(snapshot.theme.appearance == .dark)
        #expect(snapshot.theme.accentColor == CoreTestConstants.expectedFixtureAccentHex)
        #expect(snapshot.theme.wallpaperTone == .dark)
        #expect(snapshot.theme.wallpaperLuminance == CoreTestConstants.expectedFixtureLuminance)
        #expect(snapshot.theme.reducedTransparency == false)
        #expect(snapshot.theme.reducedMotion == false)
    }

    /// 核验夹具中 5 个活跃组件与 2 个归档组件（含 blocks 与 sandbox）结构完整性。
    private func verifyFixtureWidgets(_ snapshot: StateSnapshot) throws {
        #expect(snapshot.widgets.count == CoreTestConstants.expectedActiveWidgetCount)
        #expect(snapshot.archivedWidgets.count == CoreTestConstants.expectedArchivedWidgetCount)

        let projectPods = try #require(snapshot.widgets.first { $0.id == CoreTestConstants.expectedProjectPodsId })
        #expect(projectPods.locked == true)
        #expect(projectPods.renderMode == .schema)
        if case let .projectPods(config) = projectPods.spec {
            #expect(config.showGitDiff == true)
        } else {
            Issue.record("Expected projectPods spec on \(CoreTestConstants.expectedProjectPodsId)")
        }

        let quickNote = try #require(snapshot.widgets.first { $0.id == CoreTestConstants.expectedQuickNoteId })
        #expect(quickNote.source == .userPrompt)
        #expect(quickNote.capabilities.storage == true)

        let archivedBlocks = try #require(
            snapshot.archivedWidgets.first { $0.id == CoreTestConstants.expectedArchivedBlocksId }
        )
        #expect(archivedBlocks.status == .archived)
        if case let .blocks(.stack(stack)) = archivedBlocks.spec {
            #expect(stack.children.count == CoreTestConstants.expectedBlocksChildCount)
            if case let .progress(progress) = stack.children[1] {
                #expect(progress.value == CoreTestConstants.sampleBlockValue)
                #expect(progress.max == CoreTestConstants.sampleBlockMax)
            } else {
                Issue.record("Expected progress block as second stack child")
            }
        } else {
            Issue.record("Expected blocks stack spec on archived blocks widget")
        }

        let archivedSandbox = try #require(
            snapshot.archivedWidgets.first { $0.id == CoreTestConstants.expectedArchivedSandboxId }
        )
        #expect(archivedSandbox.renderMode == .sandbox)
        let sandbox = try #require(archivedSandbox.sandbox)
        #expect(sandbox.cspProfile == CoreConstants.sandboxStrictCSPProfile)
        #expect(!sandbox.html.isEmpty)
    }

    /// 核验夹具中全部 6 组只读本地信号数据的数量与核心元数据。
    private func verifyFixtureSignals(_ snapshot: StateSnapshot) {
        #expect(SignalTopic.allCases.count == CoreTestConstants.expectedSignalTopicCount)
        #expect(snapshot.signals.projectsRecent.items.count == CoreTestConstants.expectedProjectsCount)
        #expect(snapshot.signals.portsListening.items.count == CoreTestConstants.expectedPortsCount)
        #expect(snapshot.signals.contextBrief.workstreams.count == CoreTestConstants.expectedWorkstreamsCount)
        #expect(snapshot.signals.contextBrief.sourceMode == .localLLM)
        #expect(snapshot.signals.inboxRecent.items.count == CoreTestConstants.expectedInboxCount)
        #expect(snapshot.signals.chromeRecent.items.count == CoreTestConstants.expectedChromeTabsCount)
        #expect(snapshot.signals.systemTime.timezone == CoreTestConstants.expectedFixtureTimezone)
        #expect(snapshot.signals.systemTime.isoDate == CoreTestConstants.expectedFixtureIsoDate)
    }

    /// 核验重编码后的快照 JSON 保留 6 组原始信号键、必填可空键与 spec/sandbox 互斥字段。
    private func verifySerializedContractInvariants(_ encodedData: Data) throws {
        let root = try JSONDecoder().decode(JSONObject.self, from: encodedData)
        let signals = try #require(root["signals"]?.objectValue)
        for topic in SignalTopic.allCases {
            #expect(signals[topic.rawValue] != nil)
        }
        let planner = try #require(root["plannerStatus"]?.objectValue)
        #expect(planner["requestId"] == .null)
        #expect(planner["errorCode"] == .null)
        if case let .array(archived) = root["archivedWidgets"] {
            let sandboxWidget = try #require(archived.last?.objectValue)
            #expect(sandboxWidget["sandbox"] != nil)
            #expect(sandboxWidget["spec"] == nil)
        } else {
            Issue.record("Expected archivedWidgets array in serialized snapshot")
        }
    }
}
