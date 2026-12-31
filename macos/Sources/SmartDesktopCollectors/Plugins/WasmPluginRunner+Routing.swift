// 扩展 WasmPluginRunner 实现输出 NDJSON 帧路由、周期采样定时器、优雅关停与 Trap 熔断清理。
import Foundation
import OSLog
import SmartDesktopCore

/// 为 WasmPluginRunner 扩展单步输出帧解析路由、周期 tick 调度与沙箱资源回收逻辑。
extension WasmPluginRunner {
    /// 逐行通过单一信任边界解析单步输出的多行 NDJSON 帧并按类型路由至宿主事件流。
    @discardableResult
    func routeOutputFrames(
        _ outputData: Data,
        expectedCommandReqId: String?
    ) -> (ok: Bool, data: JSONValue?, errorCode: String?, errorMessage: String?)? {
        guard !outputData.isEmpty else {
            return nil
        }
        var matchedResponse: (ok: Bool, data: JSONValue?, errorCode: String?, errorMessage: String?)?
        var becameReady = false
        for rawLine in outputData.split(separator: CollectorsConstants.pluginNewlineByte) {
            let lineData = trimCarriageReturn(Data(rawLine))
            if lineData.isEmpty {
                continue
            }
            guard let inbound = PluginNDJSONBoundaryParser.parseInboundFrame(
                lineData,
                pluginId: pluginId,
                allowedTopics: allowedTopics
            ) else {
                let preview = String(data: lineData.prefix(120), encoding: .utf8) ?? "<binary>"
                emitRateLimitedDropWarning("Dropped malformed or unauthorized WASM NDJSON frame: \(preview)")
                continue
            }
            handleParsedInboundFrame(
                inbound,
                expectedCommandReqId: expectedCommandReqId,
                becameReady: &becameReady,
                matchedResponse: &matchedResponse
            )
        }
        if becameReady {
            onReadyBecameActive()
        }
        return matchedResponse
    }

    /// 使用当前采样间隔重建并启动驱动 WASM Reactor 的周期 tick 定时器。
    func restartTickTimer() {
        let intervalMs = lock.withLock { currentIntervalMs }
        let timer = DispatchSource.makeTimerSource(queue: executionQueue)
        let intervalSec = Double(max(CoreConstants.pluginMinIntervalMs, intervalMs))
            / CoreConstants.millisecondsPerSecond
        timer.schedule(deadline: .now() + intervalSec, repeating: intervalSec)
        timer.setEventHandler { [weak self] in
            guard let self else {
                return
            }
            if let tickLine = try? PluginOutboundFrame.tick(ts: self.clock.nowTimestampMs()).encodeNDJSONLine() {
                self.runBackgroundStep(lineData: tickLine)
            }
        }
        let previous: DispatchSourceTimer? = lock.withLock {
            guard isRunningState else {
                return nil
            }
            let old = tickTimer
            tickTimer = timer
            return old
        }
        previous?.cancel()
        if lock.withLock({ tickTimer === timer }) {
            timer.resume()
        } else {
            timer.cancel()
        }
    }

    /// 取消并清空当前周期采样定时器。
    func cancelTickTimer() {
        let existing: DispatchSourceTimer? = lock.withLock {
            let old = tickTimer
            tickTimer = nil
            return old
        }
        existing?.cancel()
    }

    /// 在专有串行线程上执行末次 shutdown 帧、关闭 WASI 句柄并上报主动退出事件。
    func performShutdownOnExecutionQueue(shouldRunShutdown: Bool, shutdownLine: Data?) {
        if shouldRunShutdown, let handle = runtimeHandle, let shutdownLine, let out = try? executeStep(
            handle: handle,
            inputData: shutdownLine,
            timeoutSeconds: CollectorsConstants.pluginShutdownFlushSeconds
        ) {
            routeOutputFrames(out, expectedCommandReqId: nil)
        }
        teardownHandleOnExecutionQueue()
        emitExitOnce(exitCode: 0, errorMessage: nil, wasIntentional: true)
    }

    /// 在执行阶段发生不可恢复的 Wasm Trap 后清理沙箱资源并上报异常退出触发宿主熔断。
    func handleRuntimeTrap(error: Error) {
        cancelTickTimer()
        let wasIntentional: Bool = lock.withLock {
            isRunningState = false
            v2ReadyState = false
            return stoppedIntentionally
        }
        teardownHandleOnExecutionQueue()
        let message = describeTrap(error)
        emitExitOnce(exitCode: 1, errorMessage: message, wasIntentional: wasIntentional)
    }

    /// 若运行器仍处于活跃态则返回当前串行线程独享的运行时句柄。
    func activeHandleIfRunning() -> WasmPluginRuntimeHandle? {
        lock.withLock {
            isRunningState ? runtimeHandle : nil
        }
    }

    /// 在每分钟最多三条的限流保护下同时向日志系统与插件日志输出丢帧告警。
    func emitRateLimitedDropWarning(_ message: String) {
        let nowSeconds = Date().timeIntervalSince1970
        let shouldWarn = lock.withLock { dropWarningLimiter.allow(at: nowSeconds) }
        guard shouldWarn else {
            return
        }
        logger.warning("WASM plugin '\(self.pluginId, privacy: .public)': \(message, privacy: .public)")
        onDropWarning?(message)
    }

    /// 判断捕获错误是否源于 WasmKit Epoch 超时中断。
    func isEpochTimeoutError(_ error: Error) -> Bool {
        String(describing: error).lowercased().contains("epoch")
    }

    /// 生成脱敏并截断至协议上限的 Wasm 沙箱 Trap 诊断消息。
    func describeTrap(_ error: Error) -> String {
        let raw = "WASM sandbox trap: \(error)"
        return RustPluginCompiler.sanitizeCompilerError(raw, homeDirectoryPath: homeDirectoryPath)
    }

    /// 将可选响应载荷统一规范为 JSON 对象字典。
    func normalizeResponseObject(_ data: JSONValue?) -> JSONObject {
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
    func formatCommandError(code: String?, message: String?) -> String {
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

    /// 分派单条已过边界校验的入站帧，信号帧走按主题令牌桶限流，控制帧直通宿主。
    private func handleParsedInboundFrame(
        _ inbound: PluginInboundFrame,
        expectedCommandReqId: String?,
        becameReady: inout Bool,
        matchedResponse: inout (ok: Bool, data: JSONValue?, errorCode: String?, errorMessage: String?)?
    ) {
        switch inbound {
        case let .signal(frame):
            if allowSignal(topic: frame.topic) {
                onSignal(frame)
            }
        case .ready:
            let transitioned: Bool = lock.withLock {
                guard isRunningState, !v2ReadyState else {
                    return false
                }
                v2ReadyState = true
                return true
            }
            if transitioned {
                becameReady = true
            }
            onFrame?(inbound)
        case let .response(reqId, ok, data, errorCode, errorMessage):
            if reqId == expectedCommandReqId {
                matchedResponse = (ok, data, errorCode, errorMessage)
            }
            onFrame?(inbound)
        case .kvSet, .kvDelete, .log, .pong:
            onFrame?(inbound)
        }
    }

    /// 首次收到 ready 握手后立即触发首轮采样并启动周期 tick 定时器。
    private func onReadyBecameActive() {
        restartTickTimer()
        if let tickLine = try? PluginOutboundFrame.tick(ts: clock.nowTimestampMs()).encodeNDJSONLine() {
            runBackgroundStep(lineData: tickLine)
        }
    }

    /// 释放当前持有的 WasmKit 运行时句柄并确保 WASI 预打开目录安全关闭。
    private func teardownHandleOnExecutionQueue() {
        let handle = lock.withLock { () -> WasmPluginRuntimeHandle? in
            let current = runtimeHandle
            runtimeHandle = nil
            return current
        }
        handle?.closeWASI()
    }

    /// 保证单次生命周期内至多触发一次 onExit 退出回调。
    private func emitExitOnce(exitCode: Int32, errorMessage: String?, wasIntentional: Bool) {
        let shouldEmit: Bool = lock.withLock {
            guard !exitEmitted else {
                return false
            }
            exitEmitted = true
            return true
        }
        guard shouldEmit else {
            return
        }
        onExit(generation, exitCode, errorMessage, wasIntentional)
    }

    /// 按主题令牌桶限流校验是否允许放行当前信号帧。
    private func allowSignal(topic: String) -> Bool {
        let nowSeconds = Date().timeIntervalSince1970
        return lock.withLock {
            var limiter = topicRateLimiters[topic]
                ?? PluginSignalRateLimiter(intervalMs: currentIntervalMs, nowSeconds: nowSeconds)
            let pass = limiter.allow(at: nowSeconds)
            topicRateLimiters[topic] = limiter
            return pass
        }
    }

    /// 移除行尾可能残留的回车符字节。
    private func trimCarriageReturn(_ data: Data) -> Data {
        if data.last == CollectorsConstants.pluginCarriageReturnByte {
            return data.dropLast()
        }
        return data
    }
}
