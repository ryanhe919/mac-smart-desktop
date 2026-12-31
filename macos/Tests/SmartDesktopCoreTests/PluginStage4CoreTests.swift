// 验证 Stage 4 PluginFieldValidator 六类字段校验、四项新错误码映射、pluginCommands 去重与 v2 摘要兼容。
import Foundation
import SmartDesktopCore
import Testing

/// 覆盖 Stage 4 核心领域双向插件参数校验器、新增错误码、能力指令白名单与 v2 摘要编解码的测试套件。
@Suite
struct PluginStage4CoreTests {
    /// 验证 PluginFieldValidator 对六类原子字段正例、可选省略与整数/浮点兼容的全部放行行为。
    @Test
    func pluginFieldValidatorAcceptsAllSixTypesAndOptionalOmissions() throws {
        let specs = makeAllSixFieldSpecs()
        let validValues: JSONObject = [
            CoreTestConstants.stage4FieldStrKey: .string("127.0.0.1"),
            CoreTestConstants.stage4FieldIntKey: .int(CoreTestConstants.stage4SamplePortValid),
            CoreTestConstants.stage4FieldNumKey: .double(CoreTestConstants.stage4SampleRatioValid),
            CoreTestConstants.stage4FieldBoolKey: .bool(true),
            CoreTestConstants.stage4FieldEnumKey: .string("balanced"),
            CoreTestConstants.stage4FieldPathKey: .string(CoreTestConstants.stage4SamplePathValid),
        ]
        try PluginFieldValidator.validate(values: validValues, against: specs)

        let intAsNumber: JSONObject = [
            CoreTestConstants.stage4FieldStrKey: .string("localhost"),
            CoreTestConstants.stage4FieldIntKey: .int(CoreTestConstants.stage4SamplePortValid),
            CoreTestConstants.stage4FieldNumKey: .int(1),
            CoreTestConstants.stage4FieldBoolKey: .bool(false),
            CoreTestConstants.stage4FieldEnumKey: .string("fast"),
        ]
        try PluginFieldValidator.validate(values: intAsNumber, against: specs)
    }

    /// 验证 PluginFieldValidator 精准拦截六类字段的类型错配、必填缺失、数值越界、空路径与非法枚举。
    @Test
    func pluginFieldValidatorRejectsTypeMismatchesBoundsAndMissingRequired() {
        let specs = makeAllSixFieldSpecs()
        let baseValid: JSONObject = [
            CoreTestConstants.stage4FieldStrKey: .string("127.0.0.1"),
            CoreTestConstants.stage4FieldIntKey: .int(CoreTestConstants.stage4SamplePortValid),
            CoreTestConstants.stage4FieldNumKey: .double(CoreTestConstants.stage4SampleRatioValid),
            CoreTestConstants.stage4FieldBoolKey: .bool(true),
            CoreTestConstants.stage4FieldEnumKey: .string("fast"),
            CoreTestConstants.stage4FieldPathKey: .string(CoreTestConstants.stage4SamplePathValid),
        ]

        let invalidPayloads: [JSONObject] = [
            removingKey(CoreTestConstants.stage4FieldStrKey, from: baseValid),
            replacing(CoreTestConstants.stage4FieldStrKey, with: .null, in: baseValid),
            replacing(CoreTestConstants.stage4FieldStrKey, with: .int(1), in: baseValid),
            replacing(CoreTestConstants.stage4FieldIntKey, with: .double(8080.5), in: baseValid),
            replacing(CoreTestConstants.stage4FieldIntKey, with: .int(CoreTestConstants.stage4SamplePortTooLow), in: baseValid),
            replacing(CoreTestConstants.stage4FieldIntKey, with: .int(CoreTestConstants.stage4SamplePortTooHigh), in: baseValid),
            replacing(CoreTestConstants.stage4FieldNumKey, with: .double(CoreTestConstants.stage4SampleRatioTooHigh), in: baseValid),
            replacing(CoreTestConstants.stage4FieldNumKey, with: .double(.nan), in: baseValid),
            replacing(CoreTestConstants.stage4FieldNumKey, with: .double(.infinity), in: baseValid),
            replacing(CoreTestConstants.stage4FieldBoolKey, with: .string("true"), in: baseValid),
            replacing(CoreTestConstants.stage4FieldEnumKey, with: .string("turbo"), in: baseValid),
            replacing(CoreTestConstants.stage4FieldEnumKey, with: .int(0), in: baseValid),
            replacing(CoreTestConstants.stage4FieldPathKey, with: .string(""), in: baseValid),
            replacing(CoreTestConstants.stage4FieldPathKey, with: .bool(true), in: baseValid),
        ]

        for payload in invalidPayloads {
            do {
                try PluginFieldValidator.validate(values: payload, against: specs)
                Issue.record("Expected invalidParams for payload: \(payload)")
            } catch let error as SmartDesktopError {
                #expect(error.code == .invalidParams)
            } catch {
                Issue.record("Unexpected error type: \(error)")
            }
        }
    }

    /// 验证 Stage 4 新增四个插件领域错误码的枚举原始值、领域映射与 BridgeErrorPayload 一致性。
    @Test
    func stage4ErrorCodesMapAccuratelyToBridgeErrorPayloads() {
        let msg = CoreTestConstants.stage4ErrorSampleMsg
        let cases: [(SmartDesktopError, BridgeErrorCode, String)] = [
            (.pluginNotRunning(msg), .pluginNotRunning, "PLUGIN_NOT_RUNNING"),
            (.pluginCommandTimeout(msg), .pluginCommandTimeout, "PLUGIN_COMMAND_TIMEOUT"),
            (.pluginCommandFailed(msg), .pluginCommandFailed, "PLUGIN_COMMAND_FAILED"),
            (.pluginRollbackFailed(msg), .pluginRollbackFailed, "PLUGIN_ROLLBACK_FAILED"),
        ]
        for (domainError, expectedCode, expectedRaw) in cases {
            #expect(expectedCode.rawValue == expectedRaw)
            #expect(domainError.code == expectedCode)
            #expect(domainError.userMessage == msg)
            #expect(domainError.errorDescription == msg)
            #expect(domainError.bridgeError == BridgeErrorPayload(code: expectedCode, message: msg))
        }
    }

    /// 验证 WidgetCapabilities.pluginCommands 的初始化过滤去重、解码去重、非法指令拒绝与空键省略兼容。
    @Test
    func widgetCapabilitiesValidatesAndDeduplicatesPluginCommands() throws {
        let initialized = WidgetCapabilities(
            subscriptions: [],
            pluginSubscriptions: [CoreTestConstants.pluginSampleTopic],
            pluginCommands: [
                CoreTestConstants.stage4CmdPrimary,
                CoreTestConstants.stage4CmdInvalidUpper,
                CoreTestConstants.stage4CmdPrimary,
                CoreTestConstants.stage4CmdSecondary,
                CoreTestConstants.stage4CmdInvalidLong,
            ],
            actions: [],
            storage: false
        )
        #expect(initialized.pluginCommands == [CoreTestConstants.stage4CmdPrimary, CoreTestConstants.stage4CmdSecondary])

        let dupJSON = """
        {"subscriptions":[],"pluginCommands":["\(CoreTestConstants.stage4CmdPrimary)","\(CoreTestConstants.stage4CmdSecondary)","\(CoreTestConstants.stage4CmdPrimary)"],"actions":[],"storage":false}
        """
        let decodedDup = try JSONDecoder().decode(WidgetCapabilities.self, from: Data(dupJSON.utf8))
        #expect(decodedDup.pluginCommands == [CoreTestConstants.stage4CmdPrimary, CoreTestConstants.stage4CmdSecondary])

        let badJSON = """
        {"subscriptions":[],"pluginCommands":["\(CoreTestConstants.stage4CmdInvalidUpper)"],"actions":[],"storage":false}
        """
        #expect(throws: DecodingError.self) {
            _ = try JSONDecoder().decode(WidgetCapabilities.self, from: Data(badJSON.utf8))
        }

        let emptyCaps = WidgetCapabilities(subscriptions: [.systemTime], actions: [], storage: false)
        let encodedEmpty = try JSONEncoder().encode(emptyCaps)
        let emptyObj = try JSONDecoder().decode(JSONObject.self, from: encodedEmpty)
        #expect(emptyObj["pluginCommands"] == nil)
    }

    /// 验证 RustPluginSummary 六项 v2 可选字段完整往返编解码以及全缺省时的向后兼容省略语义。
    @Test
    func rustPluginSummaryRoundTripsV2OptionalFieldsAndOmitsWhenNil() throws {
        let v1Summary = makeSummary(withV2Extensions: false)
        let v1Data = try JSONEncoder().encode(v1Summary)
        let v1Obj = try JSONDecoder().decode(JSONObject.self, from: v1Data)
        for key in ["protocolVersion", "commands", "configSchema", "config", "snapshotCount", "samplePayloads"] {
            #expect(v1Obj[key] == nil)
        }
        #expect(try JSONDecoder().decode(RustPluginSummary.self, from: v1Data) == v1Summary)

        let v2Summary = makeSummary(withV2Extensions: true)
        let v2Data = try JSONEncoder().encode(v2Summary)
        let v2Obj = try JSONDecoder().decode(JSONObject.self, from: v2Data)
        #expect(v2Obj["protocolVersion"] == .int(Int64(CoreTestConstants.stage4ProtocolVersionV2)))
        #expect(v2Obj["snapshotCount"] == .int(Int64(CoreTestConstants.stage4SnapshotCount)))
        #expect(v2Obj["commands"] != nil)
        #expect(v2Obj["configSchema"] != nil)
        #expect(v2Obj["config"] != nil)
        #expect(v2Obj["samplePayloads"] != nil)
        #expect(try JSONDecoder().decode(RustPluginSummary.self, from: v2Data) == v2Summary)
    }

    /// 构造覆盖六类原子类型的声明式 PluginFieldSpec 规格数组。
    private func makeAllSixFieldSpecs() -> [PluginFieldSpec] {
        [
            PluginFieldSpec(key: CoreTestConstants.stage4FieldStrKey, label: "主机", type: .string, required: true),
            PluginFieldSpec(
                key: CoreTestConstants.stage4FieldIntKey,
                label: "端口",
                type: .integer,
                required: true,
                min: CoreTestConstants.stage4IntMin,
                max: CoreTestConstants.stage4IntMax
            ),
            PluginFieldSpec(
                key: CoreTestConstants.stage4FieldNumKey,
                label: "比例",
                type: .number,
                required: true,
                min: CoreTestConstants.stage4NumMin,
                max: CoreTestConstants.stage4NumMax
            ),
            PluginFieldSpec(key: CoreTestConstants.stage4FieldBoolKey, label: "启用", type: .boolean, required: true),
            PluginFieldSpec(
                key: CoreTestConstants.stage4FieldEnumKey,
                label: "模式",
                type: .enum,
                required: true,
                options: CoreTestConstants.stage4EnumOptions
            ),
            PluginFieldSpec(key: CoreTestConstants.stage4FieldPathKey, label: "路径", type: .path, required: false),
        ]
    }

    /// 返回替换单个键后的 JSONObject 副本。
    private func replacing(_ key: String, with value: JSONValue, in base: JSONObject) -> JSONObject {
        var copy = base
        copy[key] = value
        return copy
    }

    /// 返回移除单个键后的 JSONObject 副本。
    private func removingKey(_ key: String, from base: JSONObject) -> JSONObject {
        var copy = base
        copy.removeValue(forKey: key)
        return copy
    }

    /// 构造可选携带全部六项 Stage 4 v2 字段的 RustPluginSummary 夹具。
    private func makeSummary(withV2Extensions: Bool) -> RustPluginSummary {
        let specs = makeAllSixFieldSpecs()
        let commands = [
            PluginCommandSpec(
                name: CoreTestConstants.stage4CmdPrimary,
                label: "立即刷新",
                description: "触发即时采样",
                mutating: false,
                paramsSchema: [specs[0]],
                timeoutMs: CoreTestConstants.stage4CommandTimeoutMs
            ),
        ]
        let config: JSONObject = [CoreTestConstants.stage4FieldIntKey: .int(CoreTestConstants.stage4SamplePortValid)]
        let samples: [String: JSONObject] = [CoreTestConstants.pluginSampleTopic: ["tempC": .double(51.5)]]
        return RustPluginSummary(
            id: CoreTestConstants.pluginSampleId,
            name: CoreTestConstants.pluginSampleName,
            description: CoreTestConstants.pluginSampleDesc,
            version: CoreTestConstants.pluginSampleVersion,
            buildKind: .rustcSingle,
            source: .aiGenerated,
            topics: [CoreTestConstants.pluginSampleTopic],
            permissions: PluginPermissions(readSystemMetrics: true),
            intervalMs: CoreTestConstants.pluginSampleIntervalMs,
            approvalState: .approved,
            enabled: true,
            status: .running,
            sourceHash: CoreTestConstants.pluginSampleHash,
            sourcePreview: "fn main() {}",
            lastError: nil,
            lastSignalAt: CoreTestConstants.pluginSampleTsMs,
            createdAt: CoreTestConstants.pluginSampleTsMs,
            updatedAt: CoreTestConstants.pluginSampleTsMs,
            protocolVersion: withV2Extensions ? CoreTestConstants.stage4ProtocolVersionV2 : nil,
            commands: withV2Extensions ? commands : nil,
            configSchema: withV2Extensions ? specs : nil,
            config: withV2Extensions ? config : nil,
            snapshotCount: withV2Extensions ? CoreTestConstants.stage4SnapshotCount : nil,
            samplePayloads: withV2Extensions ? samples : nil
        )
    }
}
