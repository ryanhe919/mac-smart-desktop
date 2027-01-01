// 验证 AssistantProgressPayload 在初始化、编码与解码再编码路径中均严格钳制 stepIndex 边界。
import Foundation
import SmartDesktopCore
import Testing

/// 覆盖 AssistantProgressPayload 越界步骤索引在直接构造与解码重编码场景下边界钳制的测试套件。
@Suite
struct AssistantBridgeAndCheckpointStepClampTests {
    /// 验证 stepIndex 为 25 与 -1 时在属性、编码 JSON 及解码再编码链路中均钳制到 0...20。
    @Test
    func assistantProgressPayloadClampsStepIndexOnInitEncodeAndDecodeReencode() throws {
        let overMax = AssistantProgressPayload(
            sessionId: CoreTestConstants.assistantSessionId,
            turnId: CoreTestConstants.assistantTurnId,
            phase: .thinking,
            stepIndex: CoreTestConstants.assistantProgressOverMaxStepIndex,
            message: CoreTestConstants.assistantProgressText
        )
        #expect(overMax.stepIndex == CoreConstants.assistantMaxStepIndex)
        try assertEncodedStepIndex(overMax, expected: CoreConstants.assistantMaxStepIndex)

        let negative = AssistantProgressPayload(
            sessionId: CoreTestConstants.assistantSessionId,
            turnId: CoreTestConstants.assistantTurnId,
            phase: .thinking,
            stepIndex: CoreTestConstants.assistantProgressNegativeStepIndex,
            message: CoreTestConstants.assistantProgressText
        )
        #expect(negative.stepIndex == CoreTestConstants.assistantProgressMinStepIndex)
        try assertEncodedStepIndex(negative, expected: CoreTestConstants.assistantProgressMinStepIndex)

        let decodedOverMax = try JSONDecoder().decode(
            AssistantProgressPayload.self,
            from: Data(CoreTestConstants.assistantProgressRawStep25JSON.utf8)
        )
        try assertEncodedStepIndex(decodedOverMax, expected: CoreConstants.assistantMaxStepIndex)

        let decodedNegative = try JSONDecoder().decode(
            AssistantProgressPayload.self,
            from: Data(CoreTestConstants.assistantProgressRawStepNeg1JSON.utf8)
        )
        try assertEncodedStepIndex(decodedNegative, expected: CoreTestConstants.assistantProgressMinStepIndex)
    }

    /// 校验进度负载编码后的 JSON 字段与往返解码后的 stepIndex 均等于预期钳制值。
    private func assertEncodedStepIndex(_ payload: AssistantProgressPayload, expected: Int) throws {
        let encodedData = try JSONEncoder().encode(payload)
        let jsonObject = try JSONDecoder().decode(JSONObject.self, from: encodedData)
        #expect(jsonObject[CoreTestConstants.assistantProgressStepIndexKey] == .int(Int64(expected)))
        let roundTripped = try JSONDecoder().decode(AssistantProgressPayload.self, from: encodedData)
        #expect(roundTripped.stepIndex == expected)
    }
}
