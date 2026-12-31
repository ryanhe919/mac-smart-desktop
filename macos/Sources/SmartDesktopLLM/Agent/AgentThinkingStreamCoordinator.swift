// 实现对话思考流的跨分片隐私脱敏节流推送、预算控制、取消排空与子步骤日志收集器。
import Foundation
import SmartDesktopCore

/// 封装单步流式推理结束后汇聚得到的脱敏完整思考文本与原生流式标记。
struct AgentStreamedThinkingResult: Sendable {
    let thinking: String?
    let hadNativeThinking: Bool
}

/// 在单步模型推理期间对流式思考增量执行跨分片脱敏、节流合批、总长预算与可取消保序主线程推送。
final class AgentThinkingStreamCoordinator: @unchecked Sendable {
    private let lock = NSLock()
    private let sessionId: String
    private let turnId: String
    private let stepIndex: Int
    private let redactor: PrivacyRedactor
    private let clock: any ClockProtocol
    private let onProgress: @MainActor @Sendable (AssistantProgressPayload) -> Void
    private var rawPendingBuffer = ""
    private var accumulatedRawThinking = ""
    private var emittedThinkingChars = 0
    private var lastFlushMs: Int64
    private var receivedNativeThinking = false
    private var cancelled = false
    private var lastEmitTask: Task<Void, Never>?

    /// 线程安全返回当前思考流协调器是否已进入取消态。
    var isCancelled: Bool {
        lock.withLock { cancelled }
    }

    /// 使用会话轮次标识、步骤索引、脱敏器、时钟与主线程进度回调初始化思考流协调器。
    init(
        sessionId: String,
        turnId: String,
        stepIndex: Int,
        redactor: PrivacyRedactor,
        clock: any ClockProtocol,
        onProgress: @escaping @MainActor @Sendable (AssistantProgressPayload) -> Void
    ) {
        self.sessionId = sessionId
        self.turnId = turnId
        self.stepIndex = min(max(0, stepIndex), CoreConstants.assistantMaxStepIndex)
        self.redactor = redactor
        self.clock = clock
        self.onProgress = onProgress
        lastFlushMs = clock.nowTimestampMs()
    }

    /// 处理单条模型底层流式事件，经跨分片隐私脱敏后按节流与总长预算推送至主线程回调。
    func handle(_ event: LLMStreamEvent) {
        switch event {
        case let .thinkingDelta(rawDelta):
            ingestThinkingDelta(rawDelta)
        case let .toolActivity(rawActivity):
            emitToolActivity(rawActivity)
        case .contentDelta:
            return
        }
    }

    /// 冲刷剩余思考尾部、全量二次脱敏收敛思考文本并等待全部主线程推送按序落稳。
    func finishAndCollect() async -> AgentStreamedThinkingResult {
        let (finalTask, result) = lock.withLock { () -> (Task<Void, Never>?, AgentStreamedThinkingResult) in
            if !cancelled, !rawPendingBuffer.isEmpty {
                let rawTail = rawPendingBuffer
                rawPendingBuffer = ""
                let redactedTail = redactor.redactText(rawTail)
                enqueueBoundedThinkingDeltaLocked(redactedTail)
            }
            let redactedFull = redactor.redactText(accumulatedRawThinking)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let bounded = redactedFull.isEmpty
                ? nil
                : String(redactedFull.prefix(CoreConstants.assistantMaxThinkingLength))
            let task = lastEmitTask
            return (task, AgentStreamedThinkingResult(thinking: bounded, hadNativeThinking: receivedNativeThinking))
        }
        await finalTask?.value
        return result
    }

    /// 标记取消、丢弃未发思考缓冲并等待所有在途主线程进度任务安全收敛，防止错误态后乱序回调。
    func cancelAndDrain() async {
        let pendingTask = lock.withLock { () -> Task<Void, Never>? in
            cancelled = true
            rawPendingBuffer = ""
            let task = lastEmitTask
            lastEmitTask = nil
            return task
        }
        await pendingTask?.value
    }

    /// 缓存原始思考增量并在满足节流条件时仅对安全前缀批次执行隐私脱敏与预算内下发。
    private func ingestThinkingDelta(_ rawDelta: String) {
        guard !rawDelta.isEmpty else {
            return
        }
        let nowMs = clock.nowTimestampMs()
        lock.withLock {
            guard !cancelled else {
                return
            }
            if !rawDelta.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                receivedNativeThinking = true
            }
            appendBoundedRawThinkingLocked(rawDelta)
            guard emittedThinkingChars < CoreConstants.assistantMaxThinkingLength else {
                rawPendingBuffer = ""
                return
            }
            rawPendingBuffer.append(rawDelta)
            let elapsed = nowMs - lastFlushMs
            let reachedWindow = elapsed >= LLMConstants.thinkingStreamThrottleIntervalMs
            let reachedSize = rawPendingBuffer.count >= LLMConstants.thinkingStreamFlushCharThreshold
            guard reachedWindow || reachedSize else {
                return
            }
            flushSafePrefixLocked(nowMs: nowMs)
        }
    }

    /// 脱敏并推送 CLI 工具活动实时提示事件，同时安全冲刷已闭合的思考前缀以保时序。
    private func emitToolActivity(_ rawActivity: String) {
        let cleaned = redactor.redactText(rawActivity).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else {
            return
        }
        let bounded = String(cleaned.prefix(CoreConstants.assistantMaxProgressMessageLength))
        let payload = AssistantProgressPayload(
            sessionId: sessionId,
            turnId: turnId,
            phase: .thinking,
            stepIndex: stepIndex,
            message: bounded
        )
        let nowMs = clock.nowTimestampMs()
        lock.withLock {
            guard !cancelled else {
                return
            }
            flushSafePrefixLocked(nowMs: nowMs)
            enqueuePayloadLocked(payload)
        }
    }

    /// 在锁内截取不含未闭合敏感尾部的安全前缀批次、执行脱敏并按总长预算入队。
    private func flushSafePrefixLocked(nowMs: Int64) {
        guard !rawPendingBuffer.isEmpty, emittedThinkingChars < CoreConstants.assistantMaxThinkingLength else {
            return
        }
        let splitIndex = safeRedactionSplitIndex(in: rawPendingBuffer)
        guard splitIndex > rawPendingBuffer.startIndex else {
            return
        }
        let rawBatch = String(rawPendingBuffer[..<splitIndex])
        rawPendingBuffer.removeSubrange(..<splitIndex)
        lastFlushMs = nowMs
        let redactedBatch = redactor.redactText(rawBatch)
        enqueueBoundedThinkingDeltaLocked(redactedBatch)
    }

    /// 计算原始缓冲中可安全脱敏下发的前缀切分位置，暂留尾部可能跨分片截断的敏感令牌。
    private func safeRedactionSplitIndex(in buffer: String) -> String.Index {
        var tokenStart = buffer.endIndex
        var trailingCount = 0
        while tokenStart > buffer.startIndex {
            let prev = buffer.index(before: tokenStart)
            guard Self.isPotentialSecretTokenChar(buffer[prev]) else {
                break
            }
            tokenStart = prev
            trailingCount += 1
        }
        if trailingCount > LLMConstants.thinkingStreamRedactionTailHoldbackChars {
            return buffer.endIndex
        }
        return rewindPastSecretIntroducer(in: buffer, before: tokenStart, currentTailCount: trailingCount)
    }

    /// 若安全前缀末尾恰以敏感键值引导词及分隔空白结尾，则一并纳入暂留尾部以防跨分片漏脱敏。
    private func rewindPastSecretIntroducer(
        in buffer: String,
        before splitIndex: String.Index,
        currentTailCount: Int
    ) -> String.Index {
        var cursor = splitIndex
        while cursor > buffer.startIndex {
            let prev = buffer.index(before: cursor)
            let char = buffer[prev]
            guard char.isWhitespace || LLMConstants.thinkingStreamIntroducerSeparators.contains(char) else {
                break
            }
            cursor = prev
        }
        guard cursor < splitIndex else {
            return splitIndex
        }
        var wordStart = cursor
        while wordStart > buffer.startIndex {
            let prev = buffer.index(before: wordStart)
            guard Self.isPotentialSecretTokenChar(buffer[prev]) else {
                break
            }
            wordStart = prev
        }
        let word = buffer[wordStart ..< cursor].lowercased()
        let extraCount = buffer.distance(from: wordStart, to: splitIndex)
        let withinHoldback = currentTailCount + extraCount <= LLMConstants.thinkingStreamRedactionTailHoldbackChars
        guard LLMConstants.thinkingStreamSecretIntroducers.contains(word), withinHoldback else {
            return splitIndex
        }
        return wordStart
    }

    /// 判断字符是否可能属于 API Key、路径、域名或凭据令牌的连续非空白 ASCII 组成部分。
    private static func isPotentialSecretTokenChar(_ character: Character) -> Bool {
        character.isASCII && !character.isWhitespace
    }

    /// 将原始思考片段截断追加至内存上限保护的完整思考缓冲以供终态统一脱敏。
    private func appendBoundedRawThinkingLocked(_ chunk: String) {
        let remaining = LLMConstants.thinkingStreamMaxBufferChars - accumulatedRawThinking.count
        guard remaining > 0 else {
            return
        }
        accumulatedRawThinking.append(contentsOf: chunk.prefix(remaining))
    }

    /// 在锁内按单步 4000 字符总下发预算截断思考增量并构造 thinking_delta 进度负载入队。
    private func enqueueBoundedThinkingDeltaLocked(_ chunk: String) {
        guard !cancelled, !chunk.isEmpty else {
            return
        }
        let remaining = CoreConstants.assistantMaxThinkingLength - emittedThinkingChars
        guard remaining > 0 else {
            rawPendingBuffer = ""
            return
        }
        let bounded = String(chunk.prefix(remaining))
        emittedThinkingChars += bounded.count
        if emittedThinkingChars >= CoreConstants.assistantMaxThinkingLength {
            rawPendingBuffer = ""
        }
        let payload = AssistantProgressPayload(
            sessionId: sessionId,
            turnId: turnId,
            phase: .thinkingDelta,
            stepIndex: stepIndex,
            message: LLMConstants.agentThinkingStreamMessage,
            thinking: bounded
        )
        enqueuePayloadLocked(payload)
    }

    /// 在锁内按严格 FIFO 链式任务顺序将单条进度负载投递至主线程回调并在回调前复核取消态。
    private func enqueuePayloadLocked(_ payload: AssistantProgressPayload) {
        guard !cancelled else {
            return
        }
        let previous = lastEmitTask
        let callback = onProgress
        lastEmitTask = Task { @MainActor [weak self] in
            await previous?.value
            guard let self, !self.isCancelled else {
                return
            }
            callback(payload)
        }
    }
}

/// 线程安全收集单步长耗时工具执行期间产生的去重、脱敏子步骤进度日志（上限 20 条）。
final class AgentStepLogCollector: @unchecked Sendable {
    private let lock = NSLock()
    private let redactor: PrivacyRedactor
    private var logs: [String] = []
    private var seen: Set<String> = []

    /// 使用隐私脱敏器初始化单步子步骤日志收集器。
    init(redactor: PrivacyRedactor = PrivacyRedactor()) {
        self.redactor = redactor
    }

    /// 脱敏、截断并去重记录单条工具子步骤进度文案，返回安全可推送的规范文案。
    func record(_ rawMessage: String) -> String {
        let cleaned = redactor.redactText(rawMessage).trimmingCharacters(in: .whitespacesAndNewlines)
        let bounded = String(cleaned.prefix(CoreConstants.assistantMaxProgressMessageLength))
        guard !bounded.isEmpty else {
            return ""
        }
        lock.withLock {
            guard logs.count < CoreConstants.assistantMaxStepLogs, seen.insert(bounded).inserted else {
                return
            }
            logs.append(bounded)
        }
        return bounded
    }

    /// 返回当前步骤已收集的全部有序去重子步骤日志快照。
    func snapshot() -> [String] {
        lock.withLock { logs }
    }
}
