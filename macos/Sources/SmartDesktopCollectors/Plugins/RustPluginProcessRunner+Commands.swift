// 扩展 RustPluginProcessRunner 实现 v2 双向命令调度、并发与超时取消、热配置下发及周期心跳保活。
import Foundation
import OSLog
import SmartDesktopCore

/// 记录单条在途双向命令的起始时间戳、挂起续体与关联超时任务句柄。
struct PendingCommandEntry {
    let startedAtMs: Int64
    let continuation: CheckedContinuation<(data: JSONObject, durationMs: Int), any Error>
    var timeoutTask: Task<Void, Never>?
}

/// 为 RustPluginProcessRunner 扩展双向 NDJSON-RPC v2 命令派发、旁路响应回填、热调参与心跳探测能力。
extension RustPluginProcessRunner {
    /// 向已进入 v2 就绪态的插件子进程发送命令帧并在超时或退出时保证单次唤醒续体。
    func sendCommand(
        command: String,
        params: JSONObject,
        timeoutMs: Int
    ) async throws -> (data: JSONObject, durationMs: Int) {
        let clampedTimeoutMs = max(
            CollectorsConstants.pluginCommandTimeoutMinMs,
            min(timeoutMs, CollectorsConstants.pluginCommandTimeoutMaxMs)
        )
        let reqId = UUID().uuidString
        let startedAtMs = clock.nowTimestampMs()
        let frame = PluginOutboundFrame.command(
            reqId: reqId,
            command: command,
            params: params,
            timeoutMs: clampedTimeoutMs,
            ts: startedAtMs
        )
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                registerAndDispatchCommand(
                    reqId: reqId,
                    frame: frame,
                    startedAtMs: startedAtMs,
                    timeoutMs: clampedTimeoutMs,
                    continuation: continuation
                )
            }
        } onCancel: { [weak self] in
            self?.cancelPendingCommand(reqId: reqId)
        }
    }

    /// 向已进入 v2 就绪态的运行中插件热推送最新配置与可选采样间隔覆盖帧。
    @discardableResult
    func sendConfigUpdate(config: JSONObject, intervalMs: Int?) -> Bool {
        guard isV2Ready else {
            return false
        }
        return sendFrame(.configUpdated(config: config, intervalMs: intervalMs))
    }

    /// 收到插件 stdout 的 v2 response 帧后旁路信号限流直接唤醒对应在途命令续体。
    func completePendingCommand(
        reqId: String,
        ok: Bool,
        data: JSONValue?,
        errorCode: String?,
        errorMessage: String?
    ) {
        guard let entry = takePendingCommand(reqId: reqId) else {
            return
        }
        entry.timeoutTask?.cancel()
        let durationMs = max(0, Int(clock.nowTimestampMs() - entry.startedAtMs))
        if ok {
            entry.continuation.resume(returning: (data: normalizeResponseObject(data), durationMs: durationMs))
            return
        }
        let reason = formatCommandError(code: errorCode, message: errorMessage)
        entry.continuation.resume(throwing: SmartDesktopError.pluginCommandFailed(reason))
    }

    /// 在子进程提前退出或主动停用时以 pluginNotRunning 立即唤醒并清空全部挂起命令防止续体泄漏。
    func failAllPendingCommands(reason: String) {
        let entries: [PendingCommandEntry] = lock.withLock {
            let drained = Array(pendingCommands.values)
            pendingCommands.removeAll()
            return drained
        }
        let error = SmartDesktopError.pluginNotRunning(reason)
        for entry in entries {
            entry.timeoutTask?.cancel()
            entry.continuation.resume(throwing: error)
        }
    }

    /// 收到 v2 ready 握手帧后标记进程进入双向就绪态并启动 30s 周期心跳探测循环。
    func markV2ReadyAndStartHeartbeat() {
        let shouldStart = lock.withLock { () -> Bool in
            v2ReadyState = true
            guard heartbeatTask == nil, heartbeatIntervalSeconds > 0 else {
                return false
            }
            return true
        }
        guard shouldStart else {
            return
        }
        let task = Task<Void, Never> { [weak self] in
            await self?.runHeartbeatLoop()
        }
        let kept = lock.withLock { () -> Bool in
            guard v2ReadyState, heartbeatTask == nil else {
                return false
            }
            heartbeatTask = task
            return true
        }
        if !kept {
            task.cancel()
        }
    }

    /// 记录插件回传的心跳 pong 序号并清零连续缺失计数。
    func recordPong(seq: Int64) {
        lock.withLock {
            if seq > lastAckedPongSeq {
                lastAckedPongSeq = seq
            }
            missedPongCount = 0
        }
    }

    /// 停止并清理当前运行器的周期心跳探测任务。
    func stopHeartbeat() {
        let existing: Task<Void, Never>? = lock.withLock {
            let task = heartbeatTask
            heartbeatTask = nil
            return task
        }
        existing?.cancel()
    }

    /// 在串行 I/O 锁保护下读取当前可读标准输出块并同步解析投递，防止与退出排空交错乱序。
    func drainAvailableStdout(from handle: FileHandle) {
        stdoutIOLock.withLock {
            guard !stdoutDrained else {
                return
            }
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                stdoutDrained = true
                return
            }
            ingestStdoutChunk(chunk)
        }
    }

    /// 在串行 I/O 锁保护下读取当前可读标准错误块并追加至脱敏尾摘要缓冲。
    func drainAvailableStderr(from handle: FileHandle) {
        stderrIOLock.withLock {
            guard !stderrDrained else {
                return
            }
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                stderrDrained = true
                return
            }
            ingestStderrChunk(chunk)
        }
    }

    /// 在退出阶段摘除标准输出回调并同步排空至 EOF，确保快退进程末帧零丢失。
    func drainRemainingStdout(from handle: FileHandle) {
        stdoutIOLock.withLock {
            handle.readabilityHandler = nil
            guard !stdoutDrained else {
                return
            }
            stdoutDrained = true
            if let remaining = try? handle.readToEnd(), !remaining.isEmpty {
                ingestStdoutChunk(remaining)
            }
        }
    }

    /// 在退出阶段摘除标准错误回调并同步排空至 EOF，确保快退进程末条错误日志零丢失。
    func drainRemainingStderr(from handle: FileHandle) {
        stderrIOLock.withLock {
            handle.readabilityHandler = nil
            guard !stderrDrained else {
                return
            }
            stderrDrained = true
            if let remaining = try? handle.readToEnd(), !remaining.isEmpty {
                ingestStderrChunk(remaining)
            }
        }
    }

    /// 在锁保护下校验运行状态与 8 并发硬上限、登记在途表、写入命令帧并启动超时定时器。
    private func registerAndDispatchCommand(
        reqId: String,
        frame: PluginOutboundFrame,
        startedAtMs: Int64,
        timeoutMs: Int,
        continuation: CheckedContinuation<(data: JSONObject, durationMs: Int), any Error>
    ) {
        let rejectError: SmartDesktopError? = lock.withLock {
            guard process?.isRunning == true, v2ReadyState else {
                return .pluginNotRunning("Plugin '\(pluginId)' is not running or not v2 ready")
            }
            guard pendingCommands.count < CollectorsConstants.pluginMaxConcurrentCommands else {
                return .pluginCommandFailed(CollectorsConstants.pluginCommandBusyErrorCode)
            }
            pendingCommands[reqId] = PendingCommandEntry(
                startedAtMs: startedAtMs,
                continuation: continuation,
                timeoutTask: nil
            )
            return nil
        }
        if let rejectError {
            continuation.resume(throwing: rejectError)
            return
        }
        guard sendFrame(frame) else {
            if let failed = takePendingCommand(reqId: reqId) {
                failed.timeoutTask?.cancel()
                failed.continuation.resume(
                    throwing: SmartDesktopError.pluginNotRunning("Failed writing command frame to plugin '\(pluginId)'")
                )
            }
            return
        }
        attachCommandTimeoutTask(reqId: reqId, timeoutMs: timeoutMs)
    }

    /// 为已成功入队的在途命令挂载毫秒级超时任务，若命令已提前完成则立刻取消定时器。
    private func attachCommandTimeoutTask(reqId: String, timeoutMs: Int) {
        let timeoutNanos = UInt64(timeoutMs) * CollectorsConstants.nanosecondsPerMillisecond
        let timeoutTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: timeoutNanos)
            guard !Task.isCancelled else {
                return
            }
            self?.handleCommandTimeout(reqId: reqId, timeoutMs: timeoutMs)
        }
        let attached = lock.withLock { () -> Bool in
            guard pendingCommands[reqId] != nil else {
                return false
            }
            pendingCommands[reqId]?.timeoutTask = timeoutTask
            return true
        }
        if !attached {
            timeoutTask.cancel()
        }
    }

    /// 在命令超时后原子摘除在途条目、向子进程下发 cancel 帧并抛出超时领域错误。
    private func handleCommandTimeout(reqId: String, timeoutMs: Int) {
        guard let entry = takePendingCommand(reqId: reqId) else {
            return
        }
        _ = sendFrame(.cancel(reqId: reqId))
        let error = SmartDesktopError.pluginCommandTimeout(
            "Plugin '\(pluginId)' command timed out after \(timeoutMs)ms"
        )
        entry.continuation.resume(throwing: error)
    }

    /// 在调用方协程取消时原子摘除在途条目、向子进程发送 cancel 帧并安全唤醒续体。
    private func cancelPendingCommand(reqId: String) {
        guard let entry = takePendingCommand(reqId: reqId) else {
            return
        }
        entry.timeoutTask?.cancel()
        _ = sendFrame(.cancel(reqId: reqId))
        entry.continuation.resume(throwing: SmartDesktopError.pluginCommandFailed("Plugin command cancelled"))
    }

    /// 周期向 v2 插件发送 ping 心跳帧并在连续两次缺失 pong 响应时触发假死重启诊断回调。
    private func runHeartbeatLoop() async {
        let intervalNanos = UInt64(heartbeatIntervalSeconds * Double(CollectorsConstants.nanosecondsPerSecond))
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: intervalNanos)
            guard !Task.isCancelled else {
                return
            }
            let step = advanceHeartbeatState()
            if let stalledCount = step.stalledCount {
                logger.warning(
                    "Plugin '\(self.pluginId, privacy: .public)' missed \(stalledCount) consecutive heartbeat pongs"
                )
                onHeartbeatStall?(generation, stalledCount)
                return
            }
            guard let nextSeq = step.nextSeq else {
                return
            }
            _ = sendFrame(.ping(seq: nextSeq, ts: clock.nowTimestampMs()))
        }
    }

    /// 在锁保护下推进单轮心跳状态机并返回是否达到连续缺失 pong 假死阈值或下一 ping 序号。
    private func advanceHeartbeatState() -> (nextSeq: Int64?, stalledCount: Int?) {
        lock.withLock {
            guard process?.isRunning == true, v2ReadyState else {
                return (nil, nil)
            }
            if heartbeatSeq > 0, lastAckedPongSeq < heartbeatSeq {
                missedPongCount += 1
                if missedPongCount >= CollectorsConstants.pluginHeartbeatMaxMissedPongs {
                    return (nil, missedPongCount)
                }
            }
            heartbeatSeq += 1
            return (heartbeatSeq, nil)
        }
    }

    /// 在锁保护下按 reqId 原子取出并移除单条在途命令记录以确保续体仅被唤醒一次。
    private func takePendingCommand(reqId: String) -> PendingCommandEntry? {
        lock.withLock {
            pendingCommands.removeValue(forKey: reqId)
        }
    }

    /// 将可选响应载荷统一规范为 JSON 对象字典。
    private func normalizeResponseObject(_ data: JSONValue?) -> JSONObject {
        switch data {
        case let .object(object)?:
            return object
        case nil, .null?:
            return [:]
        case let value?:
            return ["value": value]
        }
    }

    /// 格式化插件 response 帧返回的业务错误码与提示文案。
    private func formatCommandError(code: String?, message: String?) -> String {
        switch (code, message) {
        case let (code?, message?) where !code.isEmpty && !message.isEmpty:
            return "\(code): \(message)"
        case let (_, message?) where !message.isEmpty:
            return message
        case let (code?, _) where !code.isEmpty:
            return code
        default:
            return "Plugin command failed"
        }
    }
}
