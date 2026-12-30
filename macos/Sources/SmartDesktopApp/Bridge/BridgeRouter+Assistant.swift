// 扩展 BridgeRouter 在单一信任边界校验并异步路由三条 assistant.* 对话助手 RPC 方法。
import Foundation
import SmartDesktopCore

/// 为 BridgeRouter 扩展对话式桌面助手 RPC 的入口参数校验、异步执行与实时进度推送能力。
extension BridgeRouter {
    /// 识别并异步分发三条 assistant.* 对话助手方法，命中时返回 true 避免同步路由阻塞主线程。
    func handleAssistantMethodAsync(_ request: BridgeRequest, startMs: Int64) -> Bool {
        switch request.method {
        case BridgeMethod.assistantSendMessage.rawValue:
            dispatchSendMessageRPC(request, startMs: startMs)
            return true
        case BridgeMethod.assistantUndoTurn.rawValue:
            dispatchUndoTurnRPC(request, startMs: startMs)
            return true
        case BridgeMethod.assistantResetSession.rawValue:
            dispatchAssistantRequest(
                request,
                startMs: startMs,
                decode: decodeAndValidateResetSession
            ) { handler, params in
                try await handler.resetSession(params: params)
            }
            return true
        default:
            return false
        }
    }

    /// 异步调度 assistant.sendMessage 对话轮次并实时转发进度与画布快照推送。
    private func dispatchSendMessageRPC(_ request: BridgeRequest, startMs: Int64) {
        dispatchAssistantRequest(
            request,
            startMs: startMs,
            decode: decodeAndValidateSendMessage
        ) { [weak self] handler, params in
            let result = try await handler.handleMessage(
                requestId: request.id,
                params: params,
                onProgress: { progress in
                    self?.pushAssistantProgress(progress)
                },
                onSnapshotChanged: { snapshot in
                    self?.pushStateSnapshot(snapshot)
                }
            )
            let isPureFailure = !result.toolCalls.isEmpty
                && result.toolCalls.allSatisfy { $0.status == .failed }
            if !isPureFailure {
                self?.performHapticFeedback(.levelChange)
            }
            return result
        }
    }

    /// 异步调度 assistant.undoTurn 检查点撤销并在恢复完成后立即广播权威状态快照。
    private func dispatchUndoTurnRPC(_ request: BridgeRequest, startMs: Int64) {
        dispatchAssistantRequest(
            request,
            startMs: startMs,
            decode: decodeAndValidateUndoTurn
        ) { [weak self] handler, params in
            let result = try await handler.undoTurn(params: params)
            self?.pushStateSnapshot(result.snapshot)
            self?.performHapticFeedback(.generic)
            return result
        }
    }

    /// 在单一信任边界解码参数、校验助手服务就绪态并启动非阻塞异步执行任务。
    private func dispatchAssistantRequest<Params: Sendable, ResultPayload: Encodable & Sendable>(
        _ request: BridgeRequest,
        startMs: Int64,
        decode: (JSONObject?) throws -> Params,
        execute: @escaping @MainActor (any DesktopAssistantHandling, Params) async throws -> ResultPayload
    ) {
        let params: Params
        do {
            params = try decode(request.params)
        } catch let domainError as SmartDesktopError {
            sendResponse(
                .failure(id: request.id, error: domainError.bridgeError),
                methodName: request.method,
                startMs: startMs
            )
            return
        } catch {
            let invalid = SmartDesktopError.invalidParams("Invalid assistant RPC params").bridgeError
            sendResponse(.failure(id: request.id, error: invalid), methodName: request.method, startMs: startMs)
            return
        }
        guard let handler = assistantHandler else {
            let unavailable = SmartDesktopError.llmUnavailable(AppConstants.bridgeAssistantUnavailableMessage)
            sendResponse(
                .failure(id: request.id, error: unavailable.bridgeError),
                methodName: request.method,
                startMs: startMs
            )
            return
        }
        runAssistantTask(
            requestId: request.id,
            methodName: request.method,
            startMs: startMs,
            handler: handler,
            params: params,
            execute: execute
        )
    }

    /// 在主线程异步协程中执行助手请求并将成功或领域错误结果封装回传给画布。
    private func runAssistantTask<Params: Sendable, ResultPayload: Encodable & Sendable>(
        requestId: String,
        methodName: String,
        startMs: Int64,
        handler: any DesktopAssistantHandling,
        params: Params,
        execute: @escaping @MainActor (any DesktopAssistantHandling, Params) async throws -> ResultPayload
    ) {
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            do {
                let result = try await execute(handler, params)
                try sendResponse(
                    BridgeResponse.success(id: requestId, payload: result),
                    methodName: methodName,
                    startMs: startMs
                )
            } catch let domainError as SmartDesktopError {
                self.sendResponse(
                    .failure(id: requestId, error: domainError.bridgeError),
                    methodName: methodName,
                    startMs: startMs
                )
            } catch {
                let fallback = SmartDesktopError.internalError("Assistant request failed")
                sendResponse(
                    .failure(id: requestId, error: fallback.bridgeError),
                    methodName: methodName,
                    startMs: startMs
                )
            }
        }
    }

    /// 在单一信任边界解码并校验 assistant.sendMessage 的会话、消息、聚焦组件与确认项约束。
    private func decodeAndValidateSendMessage(_ rawParams: JSONObject?) throws -> AssistantSendMessageParams {
        let params: AssistantSendMessageParams = try decodeRequiredParams(rawParams)
        try validateBoundedIdentifier(params.sessionId, fieldName: "sessionId")
        let trimmedMessage = params.message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedMessage.isEmpty, trimmedMessage.count <= CoreConstants.assistantMaxMessageLength else {
            throw SmartDesktopError.invalidParams("message length must be between 1 and 1000 characters")
        }
        if let focusedId = params.focusedWidgetId {
            try validateBoundedIdentifier(focusedId, fieldName: "focusedWidgetId")
        }
        let validatedConfirmIds = try validateOptionalConfirmLockedIds(params.confirmLockedIds)
        return AssistantSendMessageParams(
            sessionId: params.sessionId,
            message: trimmedMessage,
            focusedWidgetId: params.focusedWidgetId,
            confirmLockedIds: validatedConfirmIds
        )
    }

    /// 在单一信任边界解码并校验 assistant.undoTurn 的会话标识与可选轮次标识。
    private func decodeAndValidateUndoTurn(_ rawParams: JSONObject?) throws -> AssistantUndoTurnParams {
        let params: AssistantUndoTurnParams = try decodeRequiredParams(rawParams)
        try validateBoundedIdentifier(params.sessionId, fieldName: "sessionId")
        if let turnId = params.turnId {
            try validateBoundedIdentifier(turnId, fieldName: "turnId")
        }
        return params
    }

    /// 在单一信任边界解码并校验 assistant.resetSession 的会话标识。
    private func decodeAndValidateResetSession(_ rawParams: JSONObject?) throws -> AssistantResetSessionParams {
        let params: AssistantResetSessionParams = try decodeRequiredParams(rawParams)
        try validateBoundedIdentifier(params.sessionId, fieldName: "sessionId")
        return params
    }

    /// 校验可选 confirmLockedIds 数组非空、单项长度合法并按序去重。
    private func validateOptionalConfirmLockedIds(_ rawIds: [String]?) throws -> [String]? {
        guard let rawIds else {
            return nil
        }
        guard !rawIds.isEmpty else {
            throw SmartDesktopError.invalidParams("confirmLockedIds must contain at least one item when provided")
        }
        var seen: Set<String> = []
        var unique: [String] = []
        for id in rawIds {
            try validateBoundedIdentifier(id, fieldName: "confirmLockedIds item")
            if seen.insert(id).inserted {
                unique.append(id)
            }
        }
        return unique
    }

    /// 校验协议字符串标识非空白且长度不超过 128 字符。
    private func validateBoundedIdentifier(_ value: String, fieldName: String) throws {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, value.count <= CoreConstants.assistantMaxSessionIdLength else {
            throw SmartDesktopError.invalidParams("\(fieldName) length must be between 1 and 128 characters")
        }
    }
}
