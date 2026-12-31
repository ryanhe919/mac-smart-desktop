// 扩展 AgentToolExecutor 实现第 15 号本地脱敏用户偏好记忆读写清空原子工具。
import Foundation
import SmartDesktopCore

/// 为 AgentToolExecutor 扩展经 PrivacyRedactor 双向脱敏的本地偏好记忆工具执行逻辑。
extension AgentToolExecutor {
    /// 识别并执行 save_user_preference 偏好记忆维护工具，未命中时返回空值交由后续分组。
    func executeMemoryToolIfMatched(
        call: AgentPlannedToolCall,
        context _: inout AgentTurnExecutionContext
    ) async -> AgentToolExecutionOutput? {
        guard case let .saveUserPreference(action, rawKey, rawValue) = call.arguments else {
            return nil
        }
        return await executeSaveUserPreference(call: call, action: action, rawKey: rawKey, rawValue: rawValue)
    }

    /// 按动作类型对偏好键值脱敏后写入、删除或清空本地 SQLite 偏好记忆表。
    private func executeSaveUserPreference(
        call: AgentPlannedToolCall,
        action: UserMemoryMutationAction,
        rawKey: String?,
        rawValue: String?
    ) async -> AgentToolExecutionOutput {
        switch action {
        case .upsert:
            await executeUpsertPreference(call: call, rawKey: rawKey, rawValue: rawValue)
        case .delete:
            await executeDeletePreference(call: call, rawKey: rawKey)
        case .clear:
            await executeClearPreferences(call: call)
        }
    }

    /// 脱敏并持久化写入或覆盖单条本地用户偏好记忆。
    private func executeUpsertPreference(
        call: AgentPlannedToolCall,
        rawKey: String?,
        rawValue: String?
    ) async -> AgentToolExecutionOutput {
        let safeKey = sanitizedMemoryField(rawKey, maxLength: CoreConstants.userMemoryMaxKeyLength)
        let safeValue = sanitizedMemoryField(rawValue, maxLength: CoreConstants.userMemoryMaxValueLength)
        guard !safeKey.isEmpty, !safeValue.isEmpty else {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindStoreFailed,
                summary: "偏好键或值在隐私脱敏后为空，未写入本地记忆"
            )
        }
        do {
            let items = try await upsertUserMemoryOnMain(key: safeKey, value: safeValue)
            let summaryText = "已记住本地偏好「\(safeKey)」"
            let obs = "[\(call.callId) save_user_preference OK] action=upsert key=\"\(safeKey)\" "
                + "value=\"\(safeValue)\" totalMemories=\(items.count)"
            return AgentToolExecutionOutput(
                summary: makeSummary(
                    callId: call.callId,
                    tool: call.tool,
                    status: .completed,
                    summary: summaryText,
                    affectedWidgetIds: []
                ),
                observationForModel: obs
            )
        } catch {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindStoreFailed,
                summary: "保存本地偏好记忆失败：\(error.localizedDescription)"
            )
        }
    }

    /// 脱敏并按语义键名删除单条本地用户偏好记忆。
    private func executeDeletePreference(
        call: AgentPlannedToolCall,
        rawKey: String?
    ) async -> AgentToolExecutionOutput {
        let safeKey = sanitizedMemoryField(rawKey, maxLength: CoreConstants.userMemoryMaxKeyLength)
        guard !safeKey.isEmpty else {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindStoreFailed,
                summary: "缺少有效的待删除偏好键名"
            )
        }
        do {
            let items = try await deleteUserMemoryOnMain(key: safeKey)
            let obs = "[\(call.callId) save_user_preference OK] action=delete key=\"\(safeKey)\" "
                + "totalMemories=\(items.count)"
            return AgentToolExecutionOutput(
                summary: makeSummary(
                    callId: call.callId,
                    tool: call.tool,
                    status: .completed,
                    summary: "已删除本地偏好「\(safeKey)」",
                    affectedWidgetIds: []
                ),
                observationForModel: obs
            )
        } catch {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindStoreFailed,
                summary: "删除本地偏好记忆失败：\(error.localizedDescription)"
            )
        }
    }

    /// 清空全部本地存储的用户偏好记忆。
    private func executeClearPreferences(call: AgentPlannedToolCall) async -> AgentToolExecutionOutput {
        do {
            _ = try await clearUserMemoriesOnMain()
            return AgentToolExecutionOutput(
                summary: makeSummary(
                    callId: call.callId,
                    tool: call.tool,
                    status: .completed,
                    summary: "已清空全部本地偏好记忆",
                    affectedWidgetIds: []
                ),
                observationForModel: "[\(call.callId) save_user_preference OK] action=clear totalMemories=0"
            )
        } catch {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindStoreFailed,
                summary: "清空本地偏好记忆失败：\(error.localizedDescription)"
            )
        }
    }

    /// 对偏好键或值依次执行隐私脱敏、空白折叠与协议上限裁剪。
    private func sanitizedMemoryField(_ raw: String?, maxLength: Int) -> String {
        guard let raw else {
            return ""
        }
        let redacted = redactor.redactText(raw)
        let collapsed = redacted
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return String(collapsed.prefix(maxLength))
    }

    /// 在主线程写入单条本地用户偏好记忆并返回最新记忆集合。
    @MainActor
    private func upsertUserMemoryOnMain(key: String, value: String) throws -> [UserMemoryItem] {
        try store.upsertUserMemory(key: key, value: value)
    }

    /// 在主线程删除单条本地用户偏好记忆并返回最新记忆集合。
    @MainActor
    private func deleteUserMemoryOnMain(key: String) throws -> [UserMemoryItem] {
        try store.deleteUserMemory(key: key)
    }

    /// 在主线程清空全部本地用户偏好记忆并返回空集合。
    @MainActor
    private func clearUserMemoriesOnMain() throws -> [UserMemoryItem] {
        try store.clearUserMemories()
    }
}
